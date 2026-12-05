//! The user service that holds the saved PIN in memory (plans/pinentry-service-design.md, sections 5 to 9),
//! and the reset command the lock screen runs.

use std::io::{self, BufReader, Write};
use std::os::unix::io::{AsRawFd, FromRawFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::time::Duration;

use crate::assuan::{self, Fail};
use crate::attempt;
use crate::card;
use crate::files;

const IO_TIMEOUT: Duration = Duration::from_secs(5);
const QUERY_TIMEOUT: Duration = Duration::from_secs(2);
const DEFAULT_PIN_FILE: &str = "/run/secrets/yubikey/openpgp-user-pin";
const DEFAULT_USB_ROOT: &str = "/sys/bus/usb/devices";

/// Fresh: no state file, so the first GETPIN may submit. Armed: saved PIN enabled; the file is read per
/// request. Locked: after a
/// reset; only CONFIRM leaves it. NeedsManual: the service restarted while armed; only CONFIRM leaves it.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum State {
    Fresh,
    Armed,
    Locked,
    NeedsManual,
}

pub struct Config {
    pub card_serial: String,
    pub pin_file: PathBuf,
    pub usb_root: PathBuf,
    pub runtime: PathBuf,
}

pub struct Service {
    config: Config,
    state: State,
}

/// --runtime-dir, else XDG_RUNTIME_DIR, else the default pinentry.py uses.
pub fn runtime_dir(override_dir: &Option<String>) -> PathBuf {
    if let Some(dir) = override_dir {
        return PathBuf::from(dir);
    }
    match std::env::var_os("XDG_RUNTIME_DIR") {
        Some(dir) if !dir.is_empty() => PathBuf::from(dir),
        _ => PathBuf::from(format!("/run/user/{}", files::current_uid())),
    }
}

pub fn socket_path(runtime: &Path) -> PathBuf {
    runtime.join("yubikey-pin").join("relay.sock")
}

/// One request line, one reply line. Used by the client and by reset.
pub fn query(socket: &Path, line: &str) -> io::Result<String> {
    let mut stream = UnixStream::connect(socket)?;
    stream.set_read_timeout(Some(QUERY_TIMEOUT))?;
    stream.set_write_timeout(Some(QUERY_TIMEOUT))?;
    stream.write_all(format!("{line}\n").as_bytes())?;
    let mut reader = BufReader::new(stream);
    let reply = assuan::read_line(&mut reader).map_err(into_io)?;
    Ok(String::from_utf8_lossy(assuan::strip_eol(&reply)).into_owned())
}

fn into_io(failure: Fail) -> io::Error {
    match failure {
        Fail::Io(error) => error,
        Fail::Uncaught => assuan::invalid("unexpected reply"),
    }
}

impl Service {
    pub fn new(config: Config) -> Service {
        let state = match read_state(&config.runtime) {
            Ok(None) => State::Fresh,
            Ok(Some(word)) if word == "armed" => State::NeedsManual,
            Ok(Some(word)) if word == "locked" => State::Locked,
            // Unknown or unreadable state: fail closed.
            _ => State::Locked,
        };
        Service { config, state }
    }

    /// Handles one request line and returns the reply without its newline.
    pub fn handle(&mut self, line: &[u8]) -> String {
        let (command, argument) = assuan::partition(assuan::strip_eol(line));
        let fields = Fields::parse(argument);
        match command {
            b"GETPIN" => self.getpin(&fields),
            b"CONFIRM" => self.confirm(&fields),
            b"RESET" => self.reset(),
            _ => "ERR unknown command".to_string(),
        }
    }

    /// The checks pinentry.py makes before any PIN is considered. Returns the signature counter.
    fn scope(&self, fields: &Fields) -> Result<Option<u128>, &'static str> {
        if fields.manual {
            return Err("manual");
        }
        if fields.prompt != b"PIN" && fields.prompt != b"PIN:" {
            return Err("prompt");
        }
        if fields.keyinfo != b"--clear" {
            return Err("keyinfo");
        }
        let (number, counter) = card::parse_card_prompt(&fields.description).ok_or("card")?;
        if number != self.config.card_serial {
            return Err("card");
        }
        Ok(counter)
    }

    fn getpin(&mut self, fields: &Fields) -> String {
        let counter = match self.scope(fields) {
            Ok(counter) => counter,
            Err(reason) => return format!("NONE {reason}"),
        };
        if matches!(self.state, State::Locked | State::NeedsManual) {
            return "NONE locked".to_string();
        }
        // Like pinentry.py saved_pin: the file is read on every request, so a replaced secret is
        // claimed under its new version and a removed one falls back to Qt.
        let (pin, version) = match files::private_file(&self.config.pin_file, 127) {
            Ok((data, version)) if card::valid_pin(&data) => (data, version),
            Ok(_) => return "NONE unsafe".to_string(),
            Err(error) if error.kind() == io::ErrorKind::NotFound => {
                return "NONE missing".to_string();
            }
            Err(_) => return "NONE unsafe".to_string(),
        };
        let Some(device) = card::device_generation(&self.config.usb_root, &self.config.card_serial)
        else {
            return "NONE card".to_string();
        };
        if !attempt::claim(
            &self.config.runtime,
            &self.config.card_serial,
            &device,
            version,
            counter,
        ) {
            return "NONE claim".to_string();
        }
        if self.state == State::Fresh {
            if write_state(&self.config.runtime, "armed").is_err() {
                return "NONE unsafe".to_string();
            }
            self.state = State::Armed;
        }
        format!("OK {}", String::from_utf8_lossy(&assuan::escape_data(&pin)))
    }

    /// CONFIRM: the user typed the PIN after a locked reply. The saved PIN is re-enabled only when the
    /// typed value equals the file's PIN (constant-time comparison). The typed copy is cleared afterwards.
    fn confirm(&mut self, fields: &Fields) -> String {
        if let Err(reason) = self.scope(fields) {
            return format!("NONE {reason}");
        }
        if !matches!(self.state, State::Locked | State::NeedsManual) {
            return "NONE state".to_string();
        }
        let stored = match files::private_file(&self.config.pin_file, 127) {
            Ok((data, _)) => data,
            Err(error) if error.kind() == io::ErrorKind::NotFound => {
                return "NONE missing".to_string();
            }
            Err(_) => return "NONE unsafe".to_string(),
        };
        if !card::valid_pin(&stored) {
            return "NONE unsafe".to_string();
        }
        let mut typed = fields.value.clone();
        let matches = constant_time_eq(&typed, &stored);
        typed.iter_mut().for_each(|byte| *byte = 0);
        if !matches {
            return "NONE mismatch".to_string();
        }
        if write_state(&self.config.runtime, "armed").is_err() {
            return "NONE unsafe".to_string();
        }
        self.state = State::Armed;
        "OK".to_string()
    }

    /// RESET from any state: disable the saved PIN and lock. attempt.json is left as it is.
    fn reset(&mut self) -> String {
        self.state = State::Locked;
        match write_state(&self.config.runtime, "locked") {
            Ok(()) => "OK".to_string(),
            Err(_) => "ERR state".to_string(),
        }
    }
}

struct Fields {
    description: Vec<u8>,
    prompt: Vec<u8>,
    keyinfo: Vec<u8>,
    manual: bool,
    value: Vec<u8>,
}

impl Fields {
    fn parse(argument: &[u8]) -> Fields {
        let mut fields = Fields {
            description: Vec::new(),
            prompt: Vec::new(),
            keyinfo: Vec::new(),
            manual: false,
            value: Vec::new(),
        };
        for token in argument.split(|&b| b == b' ') {
            let Some(position) = token.iter().position(|&b| b == b'=') else {
                continue;
            };
            let key = &token[..position];
            let value = assuan::unquote(&token[position + 1..]);
            match key {
                b"d" => fields.description = value,
                b"p" => fields.prompt = value,
                b"k" => fields.keyinfo = value,
                b"m" => fields.manual = value == b"1",
                b"v" => fields.value = value,
                _ => {}
            }
        }
        fields
    }
}

fn constant_time_eq(left: &[u8], right: &[u8]) -> bool {
    left.len() == right.len()
        && left
            .iter()
            .zip(right)
            .fold(0u8, |acc, (a, b)| acc | (a ^ b))
            == 0
}

/// systemd socket activation: exactly one descriptor, and it is meant for this process.
pub(crate) fn listen_env_ok(pid: Option<&str>, fds: Option<&str>, me: u32) -> bool {
    pid.and_then(|value| value.parse::<u32>().ok()) == Some(me) && fds == Some("1")
}

fn read_state(runtime: &Path) -> io::Result<Option<String>> {
    match files::private_file(&runtime.join("yubikey-pin").join("state"), 64) {
        Ok((data, _)) => Ok(Some(String::from_utf8_lossy(&data).trim().to_string())),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(error) => Err(error),
    }
}

fn write_state(runtime: &Path, word: &str) -> io::Result<()> {
    let directory = runtime.join("yubikey-pin");
    files::create_private_dir(&directory)?;
    files::private_directory(&directory)?;
    files::write_private_atomic(&directory.join("state"), format!("{word}\n").as_bytes())
}

/// The listening socket systemd passed in (LISTEN_FDS=1 for LISTEN_PID=us), which is fd 3.
fn listener_from_systemd() -> io::Result<UnixListener> {
    let pid = std::env::var("LISTEN_PID").ok();
    let fds = std::env::var("LISTEN_FDS").ok();
    if !listen_env_ok(pid.as_deref(), fds.as_deref(), std::process::id()) {
        return Err(io::Error::other(
            "serve needs exactly one socket from systemd (LISTEN_FDS=1, LISTEN_PID)",
        ));
    }
    std::env::remove_var("LISTEN_FDS");
    std::env::remove_var("LISTEN_PID");
    // SAFETY: systemd passed fd 3 to this process alone, and the environment was checked above.
    Ok(unsafe { UnixListener::from_raw_fd(3) })
}

pub(crate) fn peer_uid(stream: &UnixStream) -> Option<u32> {
    let mut credentials = libc::ucred {
        pid: 0,
        uid: 0,
        gid: 0,
    };
    let mut length = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: the buffer is a ucred and the length is set to its size.
    let status = unsafe {
        libc::getsockopt(
            stream.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            (&mut credentials as *mut libc::ucred).cast(),
            &mut length,
        )
    };
    (status == 0).then_some(credentials.uid)
}

fn serve_loop(mut service: Service, listener: UnixListener) -> io::Result<()> {
    for stream in listener.incoming() {
        let Ok(mut stream) = stream else {
            continue;
        };
        if peer_uid(&stream) != Some(files::current_uid()) {
            continue;
        }
        let _ = stream.set_read_timeout(Some(IO_TIMEOUT));
        let _ = stream.set_write_timeout(Some(IO_TIMEOUT));
        handle_connection(&mut service, &mut stream);
    }
    Ok(())
}

fn handle_connection(service: &mut Service, stream: &mut UnixStream) {
    let Ok(reader_stream) = stream.try_clone() else {
        return;
    };
    let mut reader = BufReader::new(reader_stream);
    loop {
        let line = match assuan::read_line(&mut reader) {
            Ok(line) if line.is_empty() => break,
            Ok(line) => line,
            Err(_) => {
                let _ = stream.write_all(b"ERR line\n");
                break;
            }
        };
        let reply = service.handle(&line);
        if stream.write_all(format!("{reply}\n").as_bytes()).is_err() {
            break;
        }
    }
}

pub fn serve_main(args: &[String]) -> i32 {
    let Some(card_serial) = crate::option(args, "--card-serial") else {
        eprintln!("usage: yubikey-pin-relay serve --card-serial SERIAL [--pin-file PATH] [--usb-root PATH] [--runtime-dir PATH]");
        return 2;
    };
    let config = Config {
        card_serial,
        pin_file: PathBuf::from(
            crate::option(args, "--pin-file").unwrap_or_else(|| DEFAULT_PIN_FILE.to_string()),
        ),
        usb_root: PathBuf::from(
            crate::option(args, "--usb-root").unwrap_or_else(|| DEFAULT_USB_ROOT.to_string()),
        ),
        runtime: runtime_dir(&crate::option(args, "--runtime-dir")),
    };
    let listener = match listener_from_systemd() {
        Ok(listener) => listener,
        Err(error) => {
            eprintln!("yubikey-pin-relay: {error}");
            return 1;
        }
    };
    let zero = libc::rlimit {
        rlim_cur: 0,
        rlim_max: 0,
    };
    // SAFETY: setrlimit only reads the struct.
    unsafe {
        libc::setrlimit(libc::RLIMIT_CORE, &zero);
    }
    match serve_loop(Service::new(config), listener) {
        Ok(()) => 0,
        Err(error) => {
            eprintln!("yubikey-pin-relay: {error}");
            1
        }
    }
}

/// Lock-screen hook. Success means no saved PIN can be used any more: the running service reset, or no
/// service is listening and the state file now says locked. Otherwise the caller restarts the service.
pub fn reset_main(args: &[String]) -> i32 {
    let runtime = runtime_dir(&crate::option(args, "--runtime-dir"));
    let socket = socket_path(&runtime);
    match query(&socket, "RESET") {
        Ok(reply) if reply == "OK" => 0,
        Ok(_) => fail_locked(&runtime),
        Err(error) if error.kind() == io::ErrorKind::NotFound => {
            match write_state(&runtime, "locked") {
                Ok(()) => 0,
                Err(_) => 2,
            }
        }
        Err(_) => fail_locked(&runtime),
    }
}

fn fail_locked(runtime: &Path) -> i32 {
    let _ = write_state(runtime, "locked");
    2
}
