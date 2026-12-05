//! The pinentry program gpg-agent starts. It relays Assuan to the Qt fallback like pinentry.py and
//! asks the user service for the saved PIN on GETPIN (plans/pinentry-service-design.md, sections 4, 5, 8).

use std::io::{self, BufRead, BufReader, Write};
use std::path::Path;
use std::process::{Child, Command, Stdio};
use std::thread::sleep;
use std::time::Duration;

use crate::assuan::{self, Fail};
use crate::service;

const ERR_LINE: &[u8] = b"ERR 83886179 PIN entry unavailable\n";

pub fn run(args: &[String]) -> i32 {
    let mut fallback: Option<String> = None;
    let mut extra: Vec<String> = Vec::new();
    let mut i = 0;
    while i < args.len() {
        if args[i] == "--fallback" && i + 1 < args.len() {
            fallback = Some(args[i + 1].clone());
            i += 2;
        } else if let Some(value) = args[i].strip_prefix("--fallback=") {
            fallback = Some(value.to_string());
            i += 1;
        } else {
            extra.push(args[i].clone());
            i += 1;
        }
    }
    let Some(fallback) = fallback else {
        eprintln!("usage: yubikey-pin-relay pinentry --fallback PATH [ARGS...]");
        return 2;
    };
    disable_core_dumps();
    let socket = service::socket_path(&service::runtime_dir(&crate::option(args, "--runtime-dir")));
    let stdin = io::stdin();
    let mut input = BufReader::new(stdin.lock());
    let stdout = io::stdout();
    let mut output = stdout.lock();
    match serve(&fallback, &extra, &socket, &mut input, &mut output) {
        Ok(()) => 0,
        Err(Fail::Io(_)) => report_unavailable(&mut output),
        Err(Fail::Uncaught) => 1,
    }
}

/// main() in pinentry.py: answer ERR and exit 1. When that write fails too (the client closed its
/// end), point stdout at /dev/null so nothing else is written.
fn report_unavailable(output: &mut impl Write) -> i32 {
    if output
        .write_all(ERR_LINE)
        .and_then(|()| output.flush())
        .is_err()
    {
        // SAFETY: plain libc calls on descriptors opened and closed here.
        unsafe {
            let null = libc::open(c"/dev/null".as_ptr(), libc::O_WRONLY);
            if null >= 0 {
                libc::dup2(null, 1);
                libc::close(null);
            }
        }
    }
    1
}

fn disable_core_dumps() {
    let zero = libc::rlimit {
        rlim_cur: 0,
        rlim_max: 0,
    };
    // SAFETY: setrlimit only reads the struct.
    unsafe {
        libc::setrlimit(libc::RLIMIT_CORE, &zero);
    }
}

fn serve(
    fallback: &str,
    extra: &[String],
    socket: &Path,
    input: &mut impl BufRead,
    output: &mut impl Write,
) -> Result<(), Fail> {
    let mut child = Command::new(fallback)
        .args(extra)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let result = session(&mut child, socket, input, output);
    terminate(&mut child);
    result
}

fn session(
    child: &mut Child,
    socket: &Path,
    input: &mut impl BufRead,
    output: &mut impl Write,
) -> Result<(), Fail> {
    let mut backend_in = child
        .stdin
        .take()
        .ok_or_else(|| Fail::Io(assuan::invalid("backend stdin")))?;
    let mut backend_out = BufReader::new(
        child
            .stdout
            .take()
            .ok_or_else(|| Fail::Io(assuan::invalid("backend stdout")))?,
    );
    relay_response(&mut backend_out, &mut backend_in, input, output)?;

    let mut request = Request::default();
    loop {
        let line = assuan::read_line(input)?;
        if line.is_empty() {
            return Ok(());
        }
        let (command, argument) = assuan::partition(assuan::strip_eol(&line));
        let command = command.to_ascii_uppercase();

        if command == b"GETINFO" && argument == b"pid" {
            // GPG monitors this process, so report our own pid rather than the Qt child's.
            output.write_all(format!("D {}\nOK\n", std::process::id()).as_bytes())?;
            output.flush()?;
            continue;
        }
        let mut locked_reply = false;
        if command == b"GETPIN" {
            match ask_service(&request, socket) {
                Answer::Saved(escaped) => {
                    output.write_all(b"D ")?;
                    output.write_all(&escaped)?;
                    output.write_all(b"\nOK\n")?;
                    output.flush()?;
                    request.sent = true;
                    continue;
                }
                Answer::Qt { locked } => locked_reply = locked,
            }
        }
        if command == b"OPTION" && argument == b"allow-external-password-cache" {
            output.write_all(b"OK\n")?;
            output.flush()?;
            continue;
        }

        backend_in.write_all(&line)?;
        backend_in.flush()?;
        let (ok, data) = relay_response(&mut backend_out, &mut backend_in, input, output)?;
        if ok {
            request.observe(&command, argument);
        }
        if ok && locked_reply {
            if let Some(escaped) = data {
                confirm(&request, socket, &escaped);
            }
        }
        if command == b"BYE" {
            return Ok(());
        }
    }
}

enum Answer {
    Saved(Vec<u8>),
    Qt { locked: bool },
}

/// The saved-PIN decision. The conditions are pinentry.py's saved_pin checks, made before any service
/// request; the service checks the card prompt, the serial and the rest.
fn ask_service(request: &Request, socket: &Path) -> Answer {
    let prompt_ok = request.prompt == b"PIN" || request.prompt == b"PIN:";
    if request.manual
        || request.sent
        || !prompt_ok
        || request.keyinfo.as_deref() != Some(&b"--clear"[..])
    {
        return Answer::Qt { locked: false };
    }
    let keyinfo = request.keyinfo.as_deref().unwrap_or_default();
    let line = format!(
        "GETPIN d={} p={} k={} m=0",
        assuan::quote(&request.description),
        assuan::quote(&request.prompt),
        assuan::quote(keyinfo),
    );
    match service::query(socket, &line) {
        Ok(reply) => {
            if let Some(payload) = reply.strip_prefix("OK ") {
                if !payload.is_empty() {
                    return Answer::Saved(payload.as_bytes().to_vec());
                }
            }
            Answer::Qt {
                locked: reply == "NONE locked",
            }
        }
        Err(_) => Answer::Qt { locked: false },
    }
}

/// After a manual entry that the service reported as locked, hand the typed PIN to the service so it
/// can re-enable the saved PIN when it matches the file (plan section 6, CONFIRM).
fn confirm(request: &Request, socket: &Path, escaped: &[u8]) {
    let mut typed = assuan::unquote(escaped);
    let keyinfo = request.keyinfo.as_deref().unwrap_or_default();
    let line = format!(
        "CONFIRM d={} p={} k={} v={}",
        assuan::quote(&request.description),
        assuan::quote(&request.prompt),
        assuan::quote(keyinfo),
        assuan::quote(&typed),
    );
    let _ = service::query(socket, &line);
    typed.iter_mut().for_each(|byte| *byte = 0);
}

#[derive(Default)]
struct Request {
    description: Vec<u8>,
    prompt: Vec<u8>,
    keyinfo: Option<Vec<u8>>,
    manual: bool,
    sent: bool,
}

impl Request {
    fn observe(&mut self, command: &[u8], argument: &[u8]) {
        match command {
            b"RESET" => *self = Request::default(),
            b"SETDESC" => self.description = assuan::unquote(argument),
            b"SETPROMPT" => self.prompt = assuan::unquote(argument),
            b"SETKEYINFO" => self.keyinfo = Some(argument.to_vec()),
            b"SETERROR" | b"SETREPEAT" | b"SETQUALITYBAR" | b"SETGENPIN" => self.manual = true,
            b"OPTION" if argument.starts_with(b"pinentry-user-data=") => self.manual = true,
            _ => {}
        }
    }
}

/// relay_response in pinentry.py. Returns whether the answer was OK, and the last D payload seen
/// (still percent-escaped, as the backend sent it).
fn relay_response(
    backend_out: &mut impl BufRead,
    backend_in: &mut impl Write,
    client_in: &mut impl BufRead,
    client_out: &mut impl Write,
) -> Result<(bool, Option<Vec<u8>>), Fail> {
    let mut data = None;
    loop {
        let line = assuan::read_line(backend_out)?;
        if line.is_empty() {
            return Err(Fail::Io(io::Error::new(
                io::ErrorKind::UnexpectedEof,
                "Pinentry closed",
            )));
        }
        client_out.write_all(&line)?;
        client_out.flush()?;
        let keyword = assuan::first_word(&line).ok_or(Fail::Uncaught)?;
        match keyword.as_slice() {
            b"OK" => return Ok((true, data)),
            b"ERR" => return Ok((false, data)),
            b"INQUIRE" => relay_inquiry(client_in, backend_in)?,
            b"D" => data = Some(assuan::partition(assuan::strip_eol(&line)).1.to_vec()),
            _ => {}
        }
    }
}

fn relay_inquiry(client_in: &mut impl BufRead, backend_in: &mut impl Write) -> Result<(), Fail> {
    loop {
        let reply = assuan::read_line(client_in)?;
        if reply.is_empty() {
            return Err(Fail::Io(io::Error::new(
                io::ErrorKind::UnexpectedEof,
                "Client closed",
            )));
        }
        backend_in.write_all(&reply)?;
        backend_in.flush()?;
        let word = assuan::first_word(&reply).ok_or(Fail::Uncaught)?;
        if word == b"END" || word == b"CAN" {
            return Ok(());
        }
    }
}

/// Popen context in pinentry.py: SIGTERM, wait up to two seconds, then kill.
fn terminate(child: &mut Child) {
    if matches!(child.try_wait(), Ok(None)) {
        // SAFETY: the pid is our own child, not yet reaped.
        unsafe {
            libc::kill(child.id() as libc::pid_t, libc::SIGTERM);
        }
    }
    for _ in 0..200 {
        if matches!(child.try_wait(), Ok(Some(_))) {
            return;
        }
        sleep(Duration::from_millis(10));
    }
    let _ = child.kill();
    let _ = child.wait();
}
