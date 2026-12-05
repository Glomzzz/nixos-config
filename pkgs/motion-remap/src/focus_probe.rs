//! Device-free Niri/Kitty routing probe. Emits only a fixed profile identifier or `pass`.
use motion_remap::{
    focus::{FocusState, Window},
    lease::{self, Lease, ProfileId, LIFETIME_NS},
    probe::{self, ReceivedReport},
    Policy,
};
use std::{
    collections::HashMap,
    env, fs,
    io::{self, Write},
    os::unix::{
        fs::{FileTypeExt, MetadataExt, PermissionsExt},
        net::{UnixListener, UnixStream},
    },
    path::{Path, PathBuf},
    process::ExitCode,
    sync::mpsc::TryRecvError,
    time::{Duration, Instant},
};

struct Publisher {
    listener: UnixListener,
    _cleanup: probe::SocketCleanup,
    client: Option<UnixStream>,
    expected_uid: u32,
}

impl Publisher {
    fn new(expected_uid: u32) -> io::Result<Self> {
        let path = PathBuf::from("/run/motion-remap-session/lease.sock");
        if let Ok(meta) = fs::symlink_metadata(&path) {
            if !meta.file_type().is_socket() || meta.uid() != unsafe { libc::geteuid() } {
                return Err(io::ErrorKind::PermissionDenied.into());
            }
            match UnixStream::connect(&path) {
                Err(e) if e.kind() == io::ErrorKind::ConnectionRefused => fs::remove_file(&path)?,
                _ => return Err(io::ErrorKind::AddrInUse.into()),
            }
        }
        let listener = UnixListener::bind(&path)?;
        let cleanup = probe::SocketCleanup(path.clone());
        fs::set_permissions(&path, fs::Permissions::from_mode(0o660))?;
        listener.set_nonblocking(true)?;
        Ok(Self {
            listener,
            _cleanup: cleanup,
            client: None,
            expected_uid,
        })
    }

    fn publish(&mut self, lease: Lease) -> io::Result<()> {
        let frame = lease.encode();
        // Clear a disconnected preflight before accepting the next connection.
        if let Some(stream) = &mut self.client {
            if stream.write_all(&frame).is_ok() {
                return Ok(());
            }
            self.client = None;
        }
        for _ in 0..4 {
            match self.listener.accept() {
                Ok((stream, _))
                    if lease::peer_credentials(&stream)
                        .is_ok_and(|cred| cred.uid == self.expected_uid) =>
                {
                    stream.set_nonblocking(true)?;
                    let mut stream = stream;
                    if stream.write_all(&frame).is_ok() {
                        self.client = Some(stream);
                        break;
                    }
                }
                Ok(_) => (),
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => break,
                Err(e) => return Err(e),
            }
        }
        Ok(())
    }
}

fn run(runtime: &Path, policy_path: &Path, worker_uid: Option<u32>) -> io::Result<()> {
    let policy =
        Policy::parse(&fs::read_to_string(policy_path).map_err(|_| io::ErrorKind::InvalidInput)?)
            .map_err(|_| io::ErrorKind::InvalidInput)?;
    let niri = PathBuf::from(env::var_os("NIRI_SOCKET").ok_or(io::ErrorKind::NotFound)?);
    let listener = probe::bind_watcher_socket(runtime)?;
    let _cleanup = probe::SocketCleanup(probe::socket_path(runtime));
    let mut publisher = worker_uid.map(Publisher::new).transpose()?;
    let events = probe::event_stream(niri.clone());
    let mut focus = FocusState::default();
    focus.connected();
    let mut corroborated = false;
    let mut session_healthy = false;
    let mut next_query = Instant::now();
    let mut reports: HashMap<i32, ReceivedReport> = HashMap::new();
    let mut previous = String::new();
    let mut previous_identity = None;
    let mut generation = 0_u64;
    loop {
        let mut event_changed = false;
        for _ in 0..64 {
            match events.try_recv() {
                Ok(Ok(line)) => {
                    if !focus.apply_line(&line) {
                        println!("pass");
                        io::stdout().flush()?;
                        return Err(io::ErrorKind::ConnectionAborted.into());
                    }
                    corroborated = false;
                    event_changed = true;
                }
                Err(TryRecvError::Empty) => break,
                _ => {
                    focus.disconnected();
                    println!("pass");
                    io::stdout().flush()?;
                    return Err(io::ErrorKind::ConnectionAborted.into());
                }
            }
        }
        if event_changed || Instant::now() >= next_query {
            let reply = probe::query_focused(&niri);
            session_healthy = reply.is_ok() && focus.has_snapshot();
            corroborated = focus.corroborate(reply.ok().flatten());
            next_query = Instant::now() + Duration::from_millis(50);
        }
        let now = probe::monotonic_ns().ok_or(io::ErrorKind::Other)?;
        reports.retain(|_, r| now >= r.received_ns && now - r.received_ns <= 1_000_000_000);
        probe::accept_reports(&listener, &mut reports, now)?;
        let profile = if corroborated {
            focus.focused().and_then(|f| {
                let w = Window {
                    id: f.id,
                    app_id: f.app_id,
                    pid: f.pid,
                    is_focused: true,
                };
                probe::route_profile(&w, &reports, Path::new("/proc"), now, &policy)
            })
        } else {
            None
        };
        let label = profile.unwrap_or_else(|| "pass".into());
        if let Some(publisher) = &mut publisher {
            if !session_healthy {
                // With no niri snapshot or a failed query, withhold the lease.
                std::thread::sleep(Duration::from_millis(10));
                continue;
            }
            let focused = focus.focused();
            let pane = focused
                .as_ref()
                .and_then(|f| f.pid)
                .and_then(|pid| reports.get(&pid));
            let identity = (
                focused.map(|f| f.generation),
                pane.map(|r| (r.report.kitty_start, r.report.generation)),
                ProfileId::from_name(&label),
            );
            if previous_identity != Some(identity) {
                generation = generation
                    .checked_add(1)
                    .ok_or(io::ErrorKind::InvalidData)?;
                previous_identity = Some(identity);
            }
            // Do not make a new permission outlive the evidence supporting it.
            let expires = now + LIFETIME_NS;
            let expires = if identity.2 == ProfileId::Micro {
                expires.min(
                    pane.ok_or(io::ErrorKind::InvalidData)?.report.heartbeat_ns
                        + policy.kitty.max_age_ms * 1_000_000,
                )
            } else {
                expires
            };
            if expires <= lease::monotonic_ns()? {
                return Err(io::ErrorKind::TimedOut.into());
            }
            publisher.publish(Lease {
                profile: identity.2,
                generation,
                expires,
            })?;
        } else if label != previous {
            println!("{label}");
            io::stdout().flush()?;
            previous = label;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
}
fn main() -> ExitCode {
    let mut a = env::args_os();
    let _ = a.next();
    let runtime = a.next().map(PathBuf::from);
    let policy = a.next().map(PathBuf::from);
    let worker = a
        .next()
        .map(|uid| uid.to_str()?.parse::<u32>().ok().filter(|&n| n > 0));
    let r = match (runtime, policy, worker, a.next()) {
        (Some(r), Some(p), None, None) => run(&r, &p, None),
        (Some(r), Some(p), Some(Some(uid)), None) => run(&r, &p, Some(uid)),
        _ => Err(io::ErrorKind::InvalidInput.into()),
    };
    if r.is_ok() {
        ExitCode::SUCCESS
    } else {
        eprintln!("motion-focus-probe: routing unavailable");
        ExitCode::FAILURE
    }
}
