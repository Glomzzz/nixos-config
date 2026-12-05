use std::collections::HashMap;
use std::fs;
use std::io::{self, BufRead, BufReader, Read, Write};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver};
use std::thread;
use std::time::Duration;

use serde::Deserialize;

use crate::focus::Window;

#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
pub struct Stat {
    pub pid: i32,
    pub pgrp: i32,
    pub session: i32,
    pub tty_nr: i64,
    pub tpgid: i32,
    pub start_time: u64,
}

pub fn parse_stat(line: &str) -> Option<Stat> {
    let open = line.find('(')?;
    let close = line.rfind(')')?;
    let pid = line[..open].trim().parse().ok()?;
    if close <= open {
        return None;
    }
    let fields: Vec<&str> = line[close + 1..].split_whitespace().collect();
    if fields.len() <= 19 {
        return None;
    }
    Some(Stat {
        pid,
        pgrp: fields[2].parse().ok()?,
        session: fields[3].parse().ok()?,
        tty_nr: fields[4].parse().ok()?,
        tpgid: fields[5].parse().ok()?,
        start_time: fields[19].parse().ok()?,
    })
}
pub fn read_stat(root: &Path, pid: i32) -> Option<Stat> {
    parse_stat(&fs::read_to_string(root.join(pid.to_string()).join("stat")).ok()?)
}
pub fn executable(root: &Path, pid: i32) -> Option<PathBuf> {
    fs::read_link(root.join(pid.to_string()).join("exe")).ok()
}

/// Only an exact, stable executable shared by every member of the foreground
/// process group can select a profile. Reads stat and exe only; any ambiguity passes.
pub fn classify_foreground(
    root: &Path,
    root_pid: i32,
    expected_pgrp: i32,
    allowed: &[String],
) -> Option<String> {
    let root_before = read_stat(root, root_pid)?;
    if root_before.tty_nr == 0 || root_before.tpgid != expected_pgrp || expected_pgrp <= 0 {
        return None;
    }
    let mut leader_seen = false;
    let mut selected: Option<String> = None;
    let mut members = 0usize;
    let deadline = std::time::Instant::now() + Duration::from_millis(20);
    for (index, entry) in fs::read_dir(root).ok()?.enumerate() {
        if index >= 8192 || std::time::Instant::now() >= deadline {
            return None;
        }
        let entry = entry.ok()?;
        let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
            continue;
        };
        let Ok(pid) = name.parse::<i32>() else {
            continue;
        };
        let before = read_stat(root, pid)?;
        if before.pid != pid {
            return None;
        }
        if before.pgrp != expected_pgrp {
            continue;
        }
        members += 1;
        if before.session != root_before.session
            || before.tty_nr != root_before.tty_nr
            || before.tpgid != expected_pgrp
        {
            return None;
        }
        if pid == expected_pgrp {
            leader_seen = true;
        }
        let exe = executable(root, pid)?.to_str()?.to_owned();
        let after = read_stat(root, pid)?;
        if before != after
            || executable(root, pid)?.to_str()? != exe
            || !allowed.iter().any(|path| path == &exe)
        {
            return None;
        }
        if selected.as_ref().is_some_and(|old| old != &exe) {
            return None;
        }
        selected = Some(exe);
    }
    let root_after = read_stat(root, root_pid)?;
    if root_after != root_before || !leader_seen || members == 0 {
        return None;
    }
    selected
}

fn read_line_bounded(reader: &mut BufReader<UnixStream>, limit: usize) -> io::Result<String> {
    let mut bytes = Vec::with_capacity(limit.min(4096));
    loop {
        let available = reader.fill_buf()?;
        if available.is_empty() {
            return Err(io::Error::new(
                io::ErrorKind::UnexpectedEof,
                "incomplete IPC frame",
            ));
        }
        let amount = available
            .iter()
            .position(|byte| *byte == b'\n')
            .map_or(available.len(), |index| index + 1);
        if bytes.len().saturating_add(amount) > limit {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "oversize IPC frame",
            ));
        }
        let complete = available.get(amount - 1) == Some(&b'\n');
        bytes.extend_from_slice(&available[..amount]);
        reader.consume(amount);
        if complete {
            return String::from_utf8(bytes).map_err(|_| io::ErrorKind::InvalidData.into());
        }
    }
}

pub fn query_focused(path: &Path) -> io::Result<Option<Window>> {
    let mut stream = UnixStream::connect(path)?;
    stream.set_read_timeout(Some(Duration::from_millis(250)))?;
    stream.set_write_timeout(Some(Duration::from_millis(250)))?;
    stream.write_all(b"\"FocusedWindow\"\n")?;
    let mut reader = BufReader::new(stream);
    let line = read_line_bounded(&mut reader, 1024 * 1024)?;
    let value: serde_json::Value =
        serde_json::from_str(&line).map_err(|_| io::ErrorKind::InvalidData)?;
    let raw = value
        .get("Ok")
        .and_then(|v| v.get("FocusedWindow"))
        .ok_or(io::ErrorKind::InvalidData)?;
    if raw.is_null() {
        return Ok(None);
    }
    serde_json::from_value(raw.clone())
        .map(Some)
        .map_err(|_| io::ErrorKind::InvalidData.into())
}

pub fn event_stream(path: PathBuf) -> Receiver<io::Result<String>> {
    let (tx, rx) = mpsc::sync_channel(16);
    thread::spawn(move || {
        let result = (|| {
            let mut stream = UnixStream::connect(path)?;
            stream.write_all(b"\"EventStream\"\n")?;
            let mut reader = BufReader::new(stream);
            let reply = read_line_bounded(&mut reader, 4096)?;
            let value: serde_json::Value = serde_json::from_str(&reply)
                .map_err(|_| io::Error::new(io::ErrorKind::InvalidData, "invalid IPC reply"))?;
            if value.get("Ok").and_then(|ok| ok.as_str()) != Some("Handled") {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidData,
                    "unexpected IPC reply",
                ));
            }
            loop {
                match read_line_bounded(&mut reader, 1024 * 1024) {
                    Ok(line) => {
                        if tx.send(Ok(line)).is_err() {
                            return Ok(());
                        }
                    }
                    Err(error)
                        if matches!(
                            error.kind(),
                            io::ErrorKind::WouldBlock | io::ErrorKind::TimedOut
                        ) =>
                    {
                        continue
                    }
                    Err(error) => return Err(error),
                }
            }
        })();
        if let Err(error) = result {
            let _ = tx.send(Err(error));
        }
    });
    rx
}

#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub struct PaneReport {
    pub window_id: u64,
    pub root_pid: Option<i32>,
    pub root_start: u64,
    pub foreground_pgrp: Option<i32>,
}
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct WatcherReport {
    pub version: u8,
    pub kitty_pid: i32,
    pub kitty_start: u64,
    pub generation: u64,
    pub heartbeat_ns: u64,
    pub focused: Option<PaneReport>,
}
pub fn route_profile(
    window: &Window,
    reports: &HashMap<i32, ReceivedReport>,
    proc_root: &Path,
    now_ns: u64,
    policy: &crate::Policy,
) -> Option<String> {
    if !window.is_focused {
        return None;
    }
    let app_id = window.app_id.as_deref()?;
    if policy.pass.gui_app_ids.iter().any(|id| id == app_id) {
        return None;
    }
    if policy.kitty.app_ids.iter().any(|id| id == app_id) {
        let kitty_pid = window.pid?;
        let kitty = read_stat(proc_root, kitty_pid)?;
        let received = reports.get(&kitty_pid)?;
        let max_age_ns = policy.kitty.max_age_ms.checked_mul(1_000_000)?;
        if received.peer_pid != kitty_pid
            || received.peer_uid != unsafe { libc::geteuid() }
            || received.report.kitty_pid != kitty_pid
            || received.report.kitty_start != kitty.start_time
            || now_ns < received.report.heartbeat_ns
            || now_ns - received.report.heartbeat_ns > max_age_ns
        {
            return None;
        }
        let pane = received.report.focused.as_ref()?;
        if pane.window_id == 0 {
            return None;
        }
        let root_pid = pane.root_pid?;
        let expected_group = pane.foreground_pgrp?;
        let root = read_stat(proc_root, root_pid)?;
        if root.start_time != pane.root_start || root.tpgid != expected_group {
            return None;
        }
        let mut allowed = policy.pass.terminal_exes.clone();
        for path in policy.enable.terminal.keys() {
            if !allowed.contains(path) {
                allowed.push(path.clone());
            }
        }
        let exe = classify_foreground(proc_root, root_pid, expected_group, &allowed)?;
        return policy
            .profile_for_terminal(&exe)
            .and_then(|_| policy.enable.terminal.get(&exe).cloned());
    }
    policy
        .profile_for_gui(app_id)
        .and_then(|_| policy.enable.gui.get(app_id).cloned())
}

#[derive(Clone, Debug)]
pub struct ReceivedReport {
    pub report: WatcherReport,
    pub peer_pid: i32,
    pub peer_uid: u32,
    pub received_ns: u64,
}

pub fn peer_credentials(fd: RawFd) -> io::Result<(i32, u32)> {
    let mut cred: libc::ucred = unsafe { std::mem::zeroed() };
    let mut len = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    let rc = unsafe {
        libc::getsockopt(
            fd,
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            &mut cred as *mut _ as *mut libc::c_void,
            &mut len,
        )
    };
    if rc != 0 {
        return Err(io::Error::last_os_error());
    }
    Ok((cred.pid, cred.uid))
}

pub fn socket_path(runtime: &Path) -> PathBuf {
    runtime.join("motion-remap").join("focus.sock")
}
pub struct SocketCleanup(pub PathBuf);
impl Drop for SocketCleanup {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.0);
    }
}

pub fn bind_watcher_socket(runtime: &Path) -> io::Result<UnixListener> {
    let dir = runtime.join("motion-remap");
    fs::create_dir_all(&dir)?;
    fs::set_permissions(&dir, fs::Permissions::from_mode(0o700))?;
    let path = socket_path(runtime);
    let listener = UnixListener::bind(&path)?;
    fs::set_permissions(&path, fs::Permissions::from_mode(0o600))?;
    listener.set_nonblocking(true)?;
    Ok(listener)
}

pub fn accept_reports(
    listener: &UnixListener,
    reports: &mut HashMap<i32, ReceivedReport>,
    now_ns: u64,
) -> io::Result<usize> {
    let mut accepted = 0;
    for _ in 0..8 {
        match listener.accept() {
            Ok((stream, _)) => {
                stream.set_read_timeout(Some(Duration::from_millis(30)))?;
                let (peer_pid, peer_uid) = peer_credentials(stream.as_raw_fd())?;
                let mut bytes = Vec::new();
                if stream.take(4097).read_to_end(&mut bytes).is_err() {
                    reports.remove(&peer_pid);
                    continue;
                }
                if bytes.len() > 4096 || bytes.last() != Some(&b'\n') {
                    continue;
                }
                let Ok(report) = serde_json::from_slice::<WatcherReport>(&bytes[..bytes.len() - 1])
                else {
                    continue;
                };
                if report.version != 1
                    || report.kitty_pid != peer_pid
                    || peer_uid != unsafe { libc::geteuid() }
                {
                    continue;
                }
                if report.heartbeat_ns > now_ns || now_ns - report.heartbeat_ns > 1_000_000_000 {
                    continue;
                }
                if report.generation == 0
                    || reports.get(&peer_pid).is_some_and(|old| {
                        report.heartbeat_ns <= old.report.heartbeat_ns
                            || (old.report.kitty_start == report.kitty_start
                                && (report.generation < old.report.generation
                                    || (report.generation == old.report.generation
                                        && report.focused != old.report.focused)))
                    })
                {
                    continue;
                }
                reports.insert(
                    peer_pid,
                    ReceivedReport {
                        report,
                        peer_pid,
                        peer_uid,
                        received_ns: now_ns,
                    },
                );
                accepted += 1;
            }
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => break,
            Err(error) => return Err(error),
        }
    }
    Ok(accepted)
}

pub fn monotonic_ns() -> Option<u64> {
    let mut time: libc::timespec = unsafe { std::mem::zeroed() };
    if unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut time) } != 0 {
        return None;
    }
    Some((time.tv_sec as u64) * 1_000_000_000 + time.tv_nsec as u64)
}

#[cfg(test)]
mod route_tests {
    use super::*;
    use crate::focus::Window;
    use std::{
        os::unix::fs::symlink,
        time::{SystemTime, UNIX_EPOCH},
    };
    fn policy() -> crate::Policy {
        crate::Policy::parse(
            r#"version=1
unknown="pass"
[kitty]
app_ids=["kitty"]
source="watcher-proc"
max_age_ms=100
[pass]
gui_app_ids=["protected"]
terminal_exes=[]
[profiles.gtk-motion-fixture]
enabled=false
actions=["char-left"]
[profiles.micro-motion]
enabled=true
actions=["char-left"]
[enable.gui]
"fixture"="gtk-motion-fixture"
[enable.terminal]
"/nix/store/micro-motion/bin/micro-motion"="micro-motion"
"#,
        )
        .unwrap()
    }
    fn temp_dir() -> PathBuf {
        let n = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let p = std::env::temp_dir().join(format!("motion-probe-{n}"));
        fs::create_dir(&p).unwrap();
        p
    }
    fn put_process(
        root: &Path,
        pid: i32,
        pgrp: i32,
        session: i32,
        tty: i64,
        tpgid: i32,
        start: u64,
        exe: &str,
    ) {
        let d = root.join(pid.to_string());
        fs::create_dir_all(&d).unwrap();
        let fields =
            format!("S 0 {pgrp} {session} {tty} {tpgid} 0 0 0 0 0 0 0 0 0 0 0 20 0 {start}");
        fs::write(d.join("stat"), format!("{pid} (fixture) {fields}")).unwrap();
        symlink(exe, d.join("exe")).unwrap();
    }
    #[test]
    fn protected_unknown_and_disabled_gui_routes_pass() {
        let p = policy();
        for id in ["protected", "missing", "fixture"] {
            let w = Window {
                id: 1,
                app_id: Some(id.into()),
                pid: None,
                is_focused: true,
            };
            assert_eq!(
                route_profile(&w, &HashMap::new(), Path::new("/missing"), 1, &p),
                None
            );
        }
    }
    #[test]
    fn terminal_profile_requires_exact_fresh_identity() {
        let p = policy();
        let root = temp_dir();
        let now = 5_000_000_000;
        put_process(
            &root,
            42,
            42,
            40,
            34816,
            42,
            9,
            "/nix/store/kitty/bin/kitty",
        );
        put_process(
            &root,
            77,
            77,
            40,
            34816,
            77,
            10,
            "/nix/store/micro-motion/bin/micro-motion",
        );
        let report = WatcherReport {
            version: 1,
            kitty_pid: 42,
            kitty_start: 9,
            generation: 3,
            heartbeat_ns: now - 5,
            focused: Some(PaneReport {
                window_id: 2,
                root_pid: Some(77),
                root_start: 10,
                foreground_pgrp: Some(77),
            }),
        };
        let reports = HashMap::from([(
            42,
            ReceivedReport {
                report,
                peer_pid: 42,
                peer_uid: unsafe { libc::geteuid() },
                received_ns: now,
            },
        )]);
        let window = Window {
            id: 1,
            app_id: Some("kitty".into()),
            pid: Some(42),
            is_focused: true,
        };
        assert_eq!(
            route_profile(&window, &reports, &root, now, &p),
            Some("micro-motion".into())
        );
        let mut stale = reports.clone();
        stale.get_mut(&42).unwrap().report.kitty_start = 8;
        assert_eq!(route_profile(&window, &stale, &root, now, &p), None);
        let _ = fs::remove_dir_all(root);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn parses_stat_with_right_paren_in_discarded_comm() {
        let fields = "R 0 11 10 34816 11 0 0 0 0 0 0 0 0 0 0 0 20 0 99";
        let stat = parse_stat(&format!("10 (weird ) comm) {fields}")).unwrap();
        assert_eq!(
            (
                stat.pid,
                stat.pgrp,
                stat.session,
                stat.tpgid,
                stat.start_time
            ),
            (10, 11, 10, 11, 99)
        );
    }
    #[test]
    fn incomplete_or_malformed_stat_passes() {
        assert!(parse_stat("10 (bad) R").is_none());
        assert!(parse_stat("x (bad) R").is_none());
    }
    #[test]
    fn watcher_fields_reject_unexpected_payload() {
        assert!(serde_json::from_str::<WatcherReport>(r#"{"version":1,"kitty_pid":4,"generation":1,"heartbeat_ns":1,"focused":null,"title":"bad"}"#).is_err());
    }
}
