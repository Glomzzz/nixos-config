use regex::Regex;
use socket2::{Domain, SockAddr, Socket, Type};
use std::collections::BTreeSet;
use std::env;
use std::ffi::OsStr;
use std::io::{self, Read, Write};
use std::os::fd::{AsRawFd, OwnedFd, RawFd};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Child, ChildStdin, ChildStdout, Command, ExitCode, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::LazyLock;
use std::thread;
use std::time::{Duration, Instant};
use unicode_segmentation::UnicodeSegmentation;

const SOCKET: &str = "MOTION_WORD_SOCKET";
const MAX_BYTES: usize = 4096;
const MAX_REPLY: usize = MAX_BYTES * 6;
const BOOT: Duration = Duration::from_secs(2);
const REQUEST: Duration = Duration::from_millis(90);
static STOP: AtomicBool = AtomicBool::new(false);
static HAN: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\p{Unified_Ideograph}+").unwrap());

fn invalid() -> io::Error {
    io::ErrorKind::InvalidData.into()
}

fn nonblocking(fd: RawFd) -> io::Result<()> {
    let flags = unsafe { libc::fcntl(fd, libc::F_GETFL) };
    if flags < 0 || unsafe { libc::fcntl(fd, libc::F_SETFL, flags | libc::O_NONBLOCK) } < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

fn wait(fd: RawFd, events: i16, until: Instant) -> io::Result<()> {
    loop {
        if STOP.load(Ordering::Relaxed) {
            return Err(io::ErrorKind::Interrupted.into());
        }
        let left = until.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return Err(io::ErrorKind::TimedOut.into());
        }
        let mut pfd = libc::pollfd {
            fd,
            events,
            revents: 0,
        };
        match unsafe { libc::poll(&mut pfd, 1, left.as_millis().clamp(1, 50) as i32) } {
            n if n > 0 => return Ok(()),
            0 => continue,
            _ => {
                let error = io::Error::last_os_error();
                if error.kind() != io::ErrorKind::Interrupted {
                    return Err(error);
                }
            }
        }
    }
}

// A peer sends exactly one LF-terminated frame at a time. No unbounded read,
// even if it trickles bytes or returns output without a terminator.
fn read_frame(
    input: &mut (impl Read + AsRawFd),
    limit: usize,
    until: Instant,
) -> io::Result<String> {
    let mut data = Vec::new();
    let mut chunk = [0; 1024];
    loop {
        wait(input.as_raw_fd(), libc::POLLIN, until)?;
        match input.read(&mut chunk) {
            Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
            Ok(n) => {
                if let Some(nl) = chunk[..n].iter().position(|b| *b == b'\n') {
                    if nl + 1 != n || data.len() + nl > limit {
                        return Err(invalid());
                    }
                    data.extend_from_slice(&chunk[..nl]);
                    return String::from_utf8(data).map_err(|_| invalid());
                }
                if data.len() + n > limit {
                    return Err(invalid());
                }
                data.extend_from_slice(&chunk[..n]);
            }
            Err(e)
                if matches!(
                    e.kind(),
                    io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
                ) =>
            {
                continue
            }
            Err(e) => return Err(e),
        }
    }
}

fn write_until(
    out: &mut (impl Write + AsRawFd),
    mut data: &[u8],
    until: Instant,
) -> io::Result<()> {
    while !data.is_empty() {
        wait(out.as_raw_fd(), libc::POLLOUT, until)?;
        match out.write(data) {
            Ok(0) => return Err(io::ErrorKind::WriteZero.into()),
            Ok(n) => data = &data[n..],
            Err(e)
                if matches!(
                    e.kind(),
                    io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
                ) =>
            {
                continue
            }
            Err(e) => return Err(e),
        }
    }
    Ok(())
}

fn token_offsets(reply: &str, text: &str) -> io::Result<Vec<usize>> {
    let mut offsets = Vec::new();
    for field in reply.split(' ') {
        if field.is_empty() || field.len() > 4 || !field.bytes().all(|b| b.is_ascii_digit()) {
            return Err(invalid());
        }
        let n: usize = field.parse().map_err(|_| invalid())?;
        if !text.is_char_boundary(n) || offsets.last().is_some_and(|last| n <= *last) {
            return Err(invalid());
        }
        offsets.push(n);
    }
    if offsets.first() != Some(&0) || offsets.last() != Some(&text.len()) {
        return Err(invalid());
    }
    Ok(offsets)
}

fn line_cuts(
    text: &str,
    mut segment: impl FnMut(&str) -> io::Result<Vec<usize>>,
) -> io::Result<BTreeSet<usize>> {
    let allowed: BTreeSet<_> = text.grapheme_indices(true).map(|(i, _)| i).collect();
    let mut cuts = BTreeSet::new();
    for run in HAN.find_iter(text) {
        for byte in segment(run.as_str())? {
            let at = run.start() + byte;
            if at > 0 && allowed.contains(&at) {
                cuts.insert(at);
            }
        }
    }
    Ok(cuts)
}

// Both subprocesses belong to this invocation. In particular, closing the
// Kitty window or SIGKILLing the supervisor cannot orphan the Jieba helper.
fn owned(command: &mut Command) -> &mut Command {
    let parent = std::process::id();
    unsafe {
        command.pre_exec(move || {
            if libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL) < 0 {
                return Err(io::Error::last_os_error());
            }
            if libc::getppid() as u32 != parent {
                return Err(io::ErrorKind::Interrupted.into());
            }
            Ok(())
        })
    }
}

struct ChildGuard(Child);
impl Drop for ChildGuard {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

struct Helper {
    _child: ChildGuard,
    input: ChildStdin,
    output: ChildStdout,
}
impl Helper {
    fn start() -> io::Result<Self> {
        let mut child = ChildGuard(
            owned(&mut Command::new(
                env::var_os("MOTION_CNWS").unwrap_or_else(|| "cnws-offsets".into()),
            ))
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()?,
        );
        let input = child.0.stdin.take().ok_or_else(invalid)?;
        let output = child.0.stdout.take().ok_or_else(invalid)?;
        nonblocking(input.as_raw_fd())?;
        nonblocking(output.as_raw_fd())?;
        let mut helper = Self {
            _child: child,
            input,
            output,
        };
        if read_frame(&mut helper.output, 32, Instant::now() + BOOT)? != "cnws-offsets-v1" {
            return Err(invalid());
        }
        Ok(helper)
    }

    fn cuts(&mut self, text: &str, until: Instant) -> io::Result<BTreeSet<usize>> {
        line_cuts(text, |run| {
            let request = format!("{run}\n");
            write_until(&mut self.input, request.as_bytes(), until)?;
            let reply = read_frame(&mut self.output, MAX_REPLY, until)?;
            token_offsets(&reply, run)
        })
    }
}

fn serve(mut socket: UnixStream, helper: &mut Option<Helper>) -> io::Result<()> {
    socket.set_nonblocking(true)?;
    let until = Instant::now() + REQUEST;
    let text = read_frame(&mut socket, MAX_BYTES, until)?;
    if text.is_empty() || !HAN.is_match(&text) {
        return Err(invalid());
    }
    let cuts = match helper.as_mut().ok_or_else(invalid)?.cuts(&text, until) {
        Ok(cuts) => cuts,
        Err(e) => {
            *helper = None;
            return Err(e);
        }
    };
    let mut json = String::from("[");
    for (index, offset) in cuts.into_iter().enumerate() {
        if index > 0 {
            json.push(',');
        }
        json.push_str(&offset.to_string());
    }
    json.push_str("]\n");
    write_until(&mut socket, json.as_bytes(), until)
}

fn listen() -> io::Result<(tempfile::TempDir, UnixListener)> {
    // TempDir is mode 0700; only this user can connect to the socket.
    let runtime = env::var_os("XDG_RUNTIME_DIR").ok_or_else(invalid)?;
    let dir = tempfile::Builder::new()
        .prefix("motion-word-")
        .permissions(std::fs::Permissions::from_mode(0o700))
        .tempdir_in(runtime)?;
    let listener = UnixListener::bind(dir.path().join("segment"))?;
    listener.set_nonblocking(true)?;
    Ok((dir, listener))
}

extern "C" fn stop(_: libc::c_int) {
    STOP.store(true, Ordering::Relaxed);
}

fn run_viewer(program: &OsStr, args: &[std::ffi::OsString]) -> io::Result<u8> {
    let mut viewer = Command::new(program);
    viewer.args(args);
    for signal in [libc::SIGHUP, libc::SIGTERM, libc::SIGINT] {
        if unsafe { libc::signal(signal, stop as *const () as libc::sighandler_t) } == libc::SIG_ERR
        {
            return Err(io::Error::last_os_error());
        }
    }
    let (dir, listener) = match listen() {
        Ok(sockets) => sockets,
        Err(_) => return Err(viewer.env(SOCKET, "").exec()),
    };
    let mut viewer = ChildGuard(owned(viewer.env(SOCKET, dir.path().join("segment"))).spawn()?);
    // Start asynchronously relative to the viewer's drawing/input path. A cold
    // miss bounds the wait and keeps existing whitespace motion.
    let mut helper = Helper::start().ok();
    let mut retry = Instant::now() + Duration::from_millis(500);
    while !STOP.load(Ordering::Relaxed) {
        if let Some(status) = viewer.0.try_wait()? {
            return Ok(status
                .code()
                .filter(|code| (0..=255).contains(code))
                .unwrap_or(1) as u8);
        }
        match listener.accept() {
            Ok((socket, _)) => {
                let _ = serve(socket, &mut helper);
                // Leave the first miss on the old motion while the helper restarts.
                if helper.is_none() && Instant::now() >= retry {
                    helper = Helper::start().ok();
                    retry = Instant::now() + Duration::from_millis(500);
                }
            }
            Err(e) if e.kind() == io::ErrorKind::WouldBlock => {
                thread::sleep(Duration::from_millis(5))
            }
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(e),
        }
    }
    Ok(1)
}

fn request_cuts(path: &Path, text: &str) -> io::Result<String> {
    if text.is_empty() || text.len() > MAX_BYTES || text.contains('\n') {
        return Err(invalid());
    }
    let mut input = text.as_bytes().to_vec();
    input.push(b'\n');
    let deadline = Instant::now() + REQUEST;
    // A full AF_UNIX accept queue must not stall a viewer keypress.
    let socket = Socket::new(Domain::UNIX, Type::STREAM, None)?;
    socket.set_nonblocking(true)?;
    socket.connect(&SockAddr::unix(path)?)?;
    let mut socket = UnixStream::from(OwnedFd::from(socket));
    write_until(&mut socket, &input, deadline)?;
    let reply = read_frame(&mut socket, MAX_REPLY, deadline)?;
    // The broker emits JSON offsets only; do not pass through arbitrary text.
    let contents = reply
        .strip_prefix('[')
        .and_then(|s| s.strip_suffix(']'))
        .ok_or_else(invalid)?;
    if !contents.is_empty()
        && !contents.split(',').all(|field| {
            !field.is_empty() && field.len() <= 4 && field.bytes().all(|b| b.is_ascii_digit())
        })
    {
        return Err(invalid());
    }
    Ok(reply)
}

fn request(path: &Path) -> io::Result<()> {
    let mut text = String::new();
    io::stdin()
        .take((MAX_BYTES + 1) as u64)
        .read_to_string(&mut text)?;
    writeln!(io::stdout().lock(), "{}", request_cuts(path, &text)?)
}

// A stop must lie on a grapheme boundary, even when a Han ideograph has a
// variation selector or a word ends in a decomposed letter.
fn word_spans(text: &str, cuts: &BTreeSet<usize>) -> Vec<(usize, usize, usize)> {
    let mut spans = Vec::new();
    let mut word = None;
    for (at, grapheme) in text.grapheme_indices(true) {
        let is_word = grapheme.chars().any(char::is_alphanumeric);
        let is_han = is_word && HAN.is_match(grapheme);
        if let Some((start, last, was_han)) = word {
            if !is_word || cuts.contains(&at) || was_han != is_han {
                spans.push((start, last, at));
                word = None;
            }
        }
        if is_word {
            let start = word.map_or(at, |(start, _, _)| start);
            word = Some((start, at, is_han));
        }
    }
    if let Some((start, last, _)) = word {
        spans.push((start, last, text.len()));
    }
    spans
}

fn print_word_spans(text: &str) -> io::Result<()> {
    if text.len() > MAX_BYTES || text.contains('\n') {
        return Err(invalid());
    }
    let mut cuts = BTreeSet::new();
    if HAN.is_match(text) {
        if let Some(reply) =
            env::var_os(SOCKET).and_then(|path| request_cuts(Path::new(&path), text).ok())
        {
            cuts = reply[1..reply.len() - 1]
                .split_terminator(',')
                .map(str::parse)
                .collect::<Result<_, _>>()
                .map_err(|_| invalid())?;
        }
    }
    let out = io::stdout();
    let mut out = out.lock();
    write!(out, "[")?;
    for (index, (start, last, end)) in word_spans(text, &cuts).into_iter().enumerate() {
        if index > 0 {
            write!(out, ",")?;
        }
        write!(out, "[{start},{last},{end}]")?;
    }
    writeln!(out, "]")
}

fn main() -> ExitCode {
    let args: Vec<_> = env::args_os().skip(1).collect();
    let result = match args.as_slice() {
        [cmd, program, args @ ..] if cmd == "run" && !args.is_empty() => run_viewer(program, args),
        [cmd] if cmd == "cuts" => env::var_os(SOCKET)
            .ok_or_else(invalid)
            .and_then(|path| request(Path::new(&path)))
            .map(|()| 0),
        [cmd, text] if cmd == "word-spans" => text
            .to_str()
            .ok_or_else(invalid)
            .and_then(print_word_spans)
            .map(|()| 0),
        _ => Err(invalid()),
    };
    // No diagnostics from scrollback or helper I/O reach the overlay.
    result.map(ExitCode::from).unwrap_or(ExitCode::FAILURE)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn offsets_reject_partial_reordered_and_incomplete_replies() {
        let word = "𠮷中";
        assert_eq!(token_offsets("0 4 7", word).unwrap(), [0, 4, 7]);
        for bad in ["0 3 7", "0 4 4 7", "0 7 4", "0 4", "0 4 7 x", "0 4 8"] {
            assert!(token_offsets(bad, word).is_err());
        }
    }

    #[test]
    fn spans_skip_punctuation_and_preserve_final_graphemes() {
        let text = "cafe\u{301},中文𠮷\u{fe00}👩‍💻dog";
        let spans = word_spans(text, &BTreeSet::from([13]));
        assert_eq!(spans, [(0, 3, 6), (7, 10, 13), (13, 13, 20), (31, 33, 34)]);
    }

    #[test]
    fn han_runs_are_separate_and_respect_graphemes() {
        let text = "a𠮷中\u{fe00}e\u{301}👩‍💻文";
        let mut observed = Vec::new();
        let cuts = line_cuts(text, |run| {
            observed.push(run.to_string());
            Ok(run
                .char_indices()
                .map(|(i, _)| i)
                .chain([run.len()])
                .collect())
        })
        .unwrap();
        assert_eq!(observed, ["𠮷中", "文"]);
        assert_eq!(cuts.into_iter().collect::<Vec<_>>(), [1, 5, text.len() - 3]);
    }
}
