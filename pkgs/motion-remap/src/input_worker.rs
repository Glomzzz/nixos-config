use evdev::{
    raw_stream::RawDevice, uinput::VirtualDevice, AttributeSet, BusType, EventType, InputEvent,
    InputId, KeyCode, SynchronizationCode,
};
use motion_remap::{
    bindings_from_json,
    lease::{self, Lease, FRAME_LEN},
    relay::Relay,
    Policy,
};
use std::{
    env,
    ffi::{c_char, c_int, CStr, CString},
    fs,
    io::{self, Read},
    os::{
        fd::AsRawFd,
        unix::{
            fs::{FileTypeExt, MetadataExt, OpenOptionsExt},
            net::UnixStream,
        },
    },
    path::{Path, PathBuf},
    process::ExitCode,
    ptr,
    sync::atomic::{AtomicBool, Ordering},
    thread,
    time::{Duration, Instant},
};

const NAME: &str = "Motion Remap Keyboard";
const DEVICE: &str = "/dev/input/motion-remap-keyboard";
const SOCKET: &str = "/run/motion-remap-session/lease.sock";
static STOP: AtomicBool = AtomicBool::new(false);

#[link(name = "systemd")]
extern "C" {
    fn sd_uid_get_display(uid: libc::uid_t, session: *mut *mut c_char) -> c_int;
    fn sd_session_is_active(session: *const c_char) -> c_int;
    fn sd_session_is_remote(session: *const c_char) -> c_int;
    fn sd_session_get_type(session: *const c_char, result: *mut *mut c_char) -> c_int;
    fn sd_session_get_seat(session: *const c_char, result: *mut *mut c_char) -> c_int;
    fn sd_notify(unset: c_int, message: *const c_char) -> c_int;
}

fn systemd_string(get: impl FnOnce(*mut *mut c_char) -> c_int) -> Option<CString> {
    let mut data = ptr::null_mut();
    let result = get(&mut data);
    if result < 0 || data.is_null() {
        return None;
    }
    let value = unsafe { CStr::from_ptr(data) }.to_owned();
    unsafe {
        libc::free(data.cast());
    }
    Some(value)
}

fn active_session(uid: u32, seat: &CStr) -> Option<CString> {
    let id = systemd_string(|out| unsafe { sd_uid_get_display(uid, out) })?;
    if unsafe { sd_session_is_active(id.as_ptr()) } != 1
        || unsafe { sd_session_is_remote(id.as_ptr()) } != 0
    {
        return None;
    }
    let kind = systemd_string(|out| unsafe { sd_session_get_type(id.as_ptr(), out) })?;
    let actual_seat = systemd_string(|out| unsafe { sd_session_get_seat(id.as_ptr(), out) })?;
    (kind.as_bytes() == b"wayland" && actual_seat.as_c_str() == seat).then_some(id)
}

extern "C" fn stop(_: c_int) {
    STOP.store(true, Ordering::Relaxed);
}

fn setup_process() -> io::Result<()> {
    let limits = libc::rlimit {
        rlim_cur: 0,
        rlim_max: 0,
    };
    if unsafe { libc::setrlimit(libc::RLIMIT_CORE, &limits) } != 0
        || unsafe { libc::prctl(libc::PR_SET_DUMPABLE, 0, 0, 0, 0) } != 0
    {
        return Err(io::Error::last_os_error());
    }
    std::panic::set_hook(Box::new(|_| {
        eprintln!("motion-input-worker: unexpected failure")
    }));
    let mut action: libc::sigaction = unsafe { std::mem::zeroed() };
    action.sa_sigaction = stop as *const () as usize;
    unsafe {
        libc::sigemptyset(&mut action.sa_mask);
    }
    for signal in [libc::SIGTERM, libc::SIGINT] {
        if unsafe { libc::sigaction(signal, &action, ptr::null_mut()) } != 0 {
            return Err(io::Error::last_os_error());
        }
    }
    Ok(())
}

struct Feed {
    socket: UnixStream,
    buf: [u8; FRAME_LEN],
    used: usize,
    lease: Option<Lease>,
}

impl Feed {
    fn connect(uid: u32) -> io::Result<Self> {
        let socket = UnixStream::connect(SOCKET)?;
        if lease::peer_credentials(&socket)?.uid != uid {
            return Err(io::ErrorKind::PermissionDenied.into());
        }
        socket.set_nonblocking(true)?;
        Ok(Self {
            socket,
            buf: [0; FRAME_LEN],
            used: 0,
            lease: None,
        })
    }

    fn drain(&mut self) -> io::Result<Option<Lease>> {
        for _ in 0..32 {
            match self.socket.read(&mut self.buf[self.used..]) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(n) => self.used += n,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(self.lease),
                Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                Err(e) => return Err(e),
            }
            if self.used == FRAME_LEN {
                self.lease = Some(
                    Lease::decode(&self.buf, lease::monotonic_ns()?, self.lease)
                        .ok_or(io::ErrorKind::InvalidData)?,
                );
                self.used = 0;
            }
        }
        Err(io::ErrorKind::InvalidData.into())
    }

    fn fresh(&mut self) -> io::Result<Lease> {
        let current = self.drain()?.ok_or(io::ErrorKind::WouldBlock)?;
        if current.expires <= lease::monotonic_ns()? {
            return Err(io::ErrorKind::TimedOut.into());
        }
        Ok(current)
    }
}

fn sys_path(dev: u64) -> io::Result<PathBuf> {
    fs::canonicalize(format!(
        "/sys/dev/char/{}:{}",
        libc::major(dev),
        libc::minor(dev)
    ))
}

fn event_node(path: &Path) -> bool {
    path.parent() == Some(Path::new("/dev/input"))
        && path
            .file_name()
            .and_then(|s| s.to_str())
            .and_then(|s| s.strip_prefix("event"))
            .is_some_and(|s| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()))
}

#[derive(Clone, Copy)]
enum Check {
    Setup,
    Configuration,
    Session,
    LeaseConnect,
    LeaseFreshness,
    KeyboardIdentity,
    KeyboardOpen,
    KeyboardCapabilities,
    VirtualOpen,
    VirtualCapabilities,
    VirtualCreate,
    VirtualReadiness,
    KeyboardState,
    Grab,
    Notify,
    Relay,
}

impl Check {
    fn label(self) -> &'static str {
        match self {
            Self::Setup => "process setup",
            Self::Configuration => "configuration",
            Self::Session => "active session",
            Self::LeaseConnect => "lease connection",
            Self::LeaseFreshness => "lease freshness",
            Self::KeyboardIdentity => "keyboard identity",
            Self::KeyboardOpen => "keyboard open",
            Self::KeyboardCapabilities => "keyboard capabilities",
            Self::VirtualOpen => "virtual device open",
            Self::VirtualCapabilities => "virtual device capabilities",
            Self::VirtualCreate => "virtual device creation",
            Self::VirtualReadiness => "virtual device readiness",
            Self::KeyboardState => "keyboard readiness",
            Self::Grab => "keyboard grab",
            Self::Notify => "systemd readiness",
            Self::Relay => "input relay",
        }
    }
}

fn open_keyboard(check: &mut Check) -> io::Result<(RawDevice, u64)> {
    *check = Check::KeyboardIdentity;
    let path = fs::canonicalize(DEVICE)?;
    if !event_node(&path) {
        return Err(io::ErrorKind::InvalidInput.into());
    }
    *check = Check::KeyboardOpen;
    let file = fs::OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NONBLOCK | libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .open(path)?;
    *check = Check::KeyboardIdentity;
    let meta = file.metadata()?;
    if !meta.file_type().is_char_device()
        || meta.uid() != 0
        || fs::metadata(DEVICE)?.rdev() != meta.rdev()
    {
        return Err(io::ErrorKind::PermissionDenied.into());
    }
    let syspath = sys_path(meta.rdev())?;
    if !syspath.starts_with("/sys/devices") || syspath.starts_with("/sys/devices/virtual") {
        return Err(io::ErrorKind::PermissionDenied.into());
    }
    *check = Check::KeyboardCapabilities;
    let input = RawDevice::from_fd(file.into())?;
    if input.name() == Some(NAME)
        || input.input_id().bus_type() == BusType::BUS_VIRTUAL
        || input.supported_events().iter().any(|kind| {
            !matches!(
                kind,
                EventType::SYNCHRONIZATION
                    | EventType::KEY
                    | EventType::MISC
                    | EventType::LED
                    | EventType::REPEAT
            )
        })
        || !input.supported_keys().is_some_and(|keys| {
            [
                KeyCode::KEY_A,
                KeyCode::KEY_Z,
                KeyCode::KEY_ENTER,
                KeyCode::KEY_SPACE,
            ]
            .iter()
            .all(|key| keys.contains(*key))
        })
    {
        return Err(io::ErrorKind::InvalidInput.into());
    }
    Ok((input, meta.rdev()))
}

fn known_to_udev(output: &mut VirtualDevice) -> io::Result<bool> {
    for path in output.enumerate_dev_nodes_blocking()? {
        let Ok(path) = path else { continue };
        let Ok(meta) = fs::metadata(path) else {
            continue;
        };
        let path = format!(
            "/run/udev/data/c{}:{}",
            libc::major(meta.rdev()),
            libc::minor(meta.rdev())
        );
        if let Ok(properties) = fs::read_to_string(path) {
            if properties
                .lines()
                .any(|line| line == "E:ID_INPUT_KEYBOARD=1")
            {
                return Ok(true);
            }
        }
    }
    Ok(false)
}

fn notify(state: &CStr) -> io::Result<()> {
    if unsafe { sd_notify(0, state.as_ptr()) } < 0 {
        return Err(io::ErrorKind::Other.into());
    }
    Ok(())
}

fn run(check: &mut Check) -> io::Result<()> {
    setup_process()?;
    *check = Check::Configuration;
    let mut args = env::args_os().skip(1);
    let policy_path = args.next().ok_or(io::ErrorKind::InvalidInput)?;
    let keys_path = args.next().ok_or(io::ErrorKind::InvalidInput)?;
    let uid = args
        .next()
        .and_then(|s| s.to_str()?.parse::<u32>().ok())
        .filter(|&uid| uid > 0)
        .ok_or(io::ErrorKind::InvalidInput)?;
    let seat = CString::new(
        args.next()
            .ok_or(io::ErrorKind::InvalidInput)?
            .as_encoded_bytes(),
    )
    .map_err(|_| io::ErrorKind::InvalidInput)?;
    let preflight = match args.next() {
        None => false,
        Some(mode) if mode == "--check-ready" && args.next().is_none() => true,
        _ => return Err(io::ErrorKind::InvalidInput.into()),
    };
    let policy =
        Policy::parse(&fs::read_to_string(policy_path)?).map_err(|_| io::ErrorKind::InvalidData)?;
    let bindings =
        bindings_from_json(&fs::read(keys_path)?).map_err(|_| io::ErrorKind::InvalidData)?;
    policy
        .validate_bindings(&bindings)
        .map_err(|_| io::ErrorKind::InvalidData)?;
    *check = Check::Session;
    let session = active_session(uid, &seat).ok_or(io::ErrorKind::PermissionDenied)?;
    *check = Check::LeaseConnect;
    let mut feed = Feed::connect(uid)?;
    *check = Check::LeaseFreshness;
    let mut current = None;
    let deadline = Instant::now() + Duration::from_secs(4);
    while current.is_none() && !STOP.load(Ordering::Relaxed) && Instant::now() < deadline {
        current = feed.drain()?;
        if current.is_none() {
            thread::sleep(Duration::from_millis(5));
        }
    }
    if STOP.load(Ordering::Relaxed) {
        return Ok(());
    }
    feed.fresh()?;
    let (mut input, rdev) = open_keyboard(check)?;
    let mut keys = AttributeSet::<KeyCode>::new();
    for key in input
        .supported_keys()
        .ok_or(io::ErrorKind::InvalidInput)?
        .iter()
    {
        keys.insert(key);
    }
    for key in [
        KeyCode::KEY_LEFT,
        KeyCode::KEY_RIGHT,
        KeyCode::KEY_UP,
        KeyCode::KEY_DOWN,
        KeyCode::KEY_HOME,
        KeyCode::KEY_END,
        KeyCode::KEY_LEFTCTRL,
        KeyCode::KEY_LEFTSHIFT,
    ] {
        keys.insert(key);
    }
    *check = Check::VirtualOpen;
    let builder = VirtualDevice::builder()?;
    *check = Check::VirtualCapabilities;
    let builder = builder
        .name(NAME)
        .input_id(InputId::new(BusType::BUS_VIRTUAL, 0, 0, 1))
        .with_keys(&keys)?;
    *check = Check::VirtualCreate;
    let mut output = builder.build()?;
    loop {
        if STOP.load(Ordering::Relaxed) {
            return Ok(());
        }
        *check = Check::LeaseFreshness;
        feed.fresh()?;
        *check = Check::Session;
        if active_session(uid, &seat).as_ref() != Some(&session) {
            return Err(io::ErrorKind::PermissionDenied.into());
        }
        *check = Check::VirtualReadiness;
        let virtual_ready = known_to_udev(&mut output)?;
        if virtual_ready {
            if preflight {
                // This mode never reads an input event, grabs a device or emits a key.
                return Ok(());
            }
            *check = Check::KeyboardState;
            // Discard events produced before grabbing. They already reached the seat.
            match input.fetch_events() {
                Ok(events) => events.for_each(drop),
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => (),
                Err(e) => return Err(e),
            }
            if input.get_key_state()?.iter().next().is_none() {
                break;
            }
        }
        if Instant::now() >= deadline {
            return Err(io::ErrorKind::TimedOut.into());
        }
        thread::sleep(Duration::from_millis(10));
    }
    *check = Check::Grab;
    input.grab()?;
    match input.fetch_events() {
        Ok(mut events) => {
            if events.any(|event| {
                event.event_type() == EventType::KEY
                    || (event.event_type() == EventType::SYNCHRONIZATION
                        && event.code() == SynchronizationCode::SYN_DROPPED.0)
            }) {
                return Err(io::ErrorKind::Interrupted.into());
            }
        }
        Err(e) if e.kind() == io::ErrorKind::WouldBlock => (),
        Err(e) => return Err(e),
    }
    if input.get_key_state()?.iter().next().is_some() {
        return Err(io::ErrorKind::WouldBlock.into());
    }
    *check = Check::Notify;
    notify(c"READY=1")?;
    *check = Check::Relay;
    let mut relay = Relay::default();
    let result = (|| {
        let mut generation = 0;
        let mut next_check = Instant::now();
        while !STOP.load(Ordering::Relaxed) {
            if Instant::now() >= next_check {
                if active_session(uid, &seat).as_ref() != Some(&session)
                    || fs::metadata(DEVICE)?.rdev() != rdev
                {
                    return Err(io::ErrorKind::PermissionDenied.into());
                }
                notify(c"WATCHDOG=1")?;
                next_check = Instant::now() + Duration::from_millis(25);
            }
            let mut status = Ok(());
            let mut emit = |code, val| {
                if status.is_ok() {
                    status = output.emit(&[InputEvent::new(EventType::KEY.0, code, val)]);
                }
            };
            let lease = feed.fresh()?;
            if generation != lease.generation {
                relay.revoke(&mut emit);
                generation = lease.generation;
            }
            let mut poll = libc::pollfd {
                fd: input.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            };
            let ready = unsafe { libc::poll(&mut poll, 1, 5) };
            if ready < 0 {
                let e = io::Error::last_os_error();
                if e.kind() == io::ErrorKind::Interrupted {
                    continue;
                }
                return Err(e);
            }
            if poll.revents & (libc::POLLHUP | libc::POLLERR | libc::POLLNVAL) != 0 {
                return Err(io::ErrorKind::NotConnected.into());
            }
            if ready > 0 {
                let events = match input.fetch_events() {
                    Ok(events) => events,
                    Err(e) if e.kind() == io::ErrorKind::WouldBlock => continue,
                    Err(e) => return Err(e),
                };
                for event in events {
                    if event.event_type() == EventType::SYNCHRONIZATION
                        && event.code() == SynchronizationCode::SYN_DROPPED.0
                    {
                        return Err(io::ErrorKind::InvalidData.into());
                    }
                    if event.event_type() != EventType::KEY {
                        continue;
                    }
                    let lease = feed.fresh()?;
                    if generation != lease.generation {
                        relay.revoke(&mut emit);
                        generation = lease.generation;
                    }
                    let profile = policy.profiles.get(lease.profile.name());
                    relay.event(event.code(), event.value(), &bindings, profile, &mut emit);
                }
            }
            status?;
        }
        Ok(())
    })();
    relay.release_all(|code, val| {
        let _ = output.emit(&[InputEvent::new(EventType::KEY.0, code, val)]);
    });
    let _ = input.ungrab();
    result
}

fn main() -> ExitCode {
    let mut check = Check::Setup;
    match run(&mut check) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            // Never format the underlying error or any event/device data.
            let reason = match error.kind() {
                io::ErrorKind::PermissionDenied => "denied",
                io::ErrorKind::NotFound => "unavailable",
                io::ErrorKind::InvalidData | io::ErrorKind::InvalidInput => "invalid",
                io::ErrorKind::WouldBlock | io::ErrorKind::TimedOut => "not ready",
                _ => "failed",
            };
            eprintln!(
                "motion-input-worker: disarmed: {} ({reason})",
                check.label()
            );
            ExitCode::FAILURE
        }
    }
}
