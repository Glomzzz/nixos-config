//! Unit tests: the service state machine, parsers, the replay guard and the socket-activation check.

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::UnixStream;
use std::path::PathBuf;

use crate::assuan;
use crate::attempt;
use crate::card::{self, Device};
use crate::files;
use crate::service::{listen_env_ok, peer_uid, Config, Service};

const SERIAL: &str = "12345678";
const PIN: &str = "123456";

struct Fixture {
    root: PathBuf,
    runtime: PathBuf,
    pin_file: PathBuf,
    usb: PathBuf,
}

impl Fixture {
    fn new(name: &str) -> Fixture {
        let root = std::env::temp_dir().join(format!("yprelay-{}-{}", std::process::id(), name));
        let _ = fs::remove_dir_all(&root);
        let runtime = root.join("runtime");
        let usb = root.join("usb");
        let secret = root.join("secret");
        fs::create_dir_all(&runtime).unwrap();
        fs::create_dir_all(&usb).unwrap();
        fs::create_dir_all(&secret).unwrap();
        fs::set_permissions(&runtime, fs::Permissions::from_mode(0o700)).unwrap();
        let pin_file = secret.join("openpgp-user-pin");
        fs::write(&pin_file, PIN).unwrap();
        fs::set_permissions(&pin_file, fs::Permissions::from_mode(0o400)).unwrap();
        let device = usb.join("1-2");
        fs::create_dir_all(&device).unwrap();
        fs::write(device.join("idVendor"), "1050\n").unwrap();
        fs::write(device.join("busnum"), "1\n").unwrap();
        fs::write(device.join("devnum"), "2\n").unwrap();
        Fixture {
            root,
            runtime,
            pin_file,
            usb,
        }
    }

    fn service(&self) -> Service {
        Service::new(Config {
            card_serial: SERIAL.to_string(),
            pin_file: self.pin_file.clone(),
            usb_root: self.usb.clone(),
            runtime: self.runtime.clone(),
        })
    }

    fn attempt(&self) -> Option<Vec<u8>> {
        fs::read(self.runtime.join("yubikey-pin").join("attempt.json")).ok()
    }

    fn state_file(&self) -> String {
        fs::read_to_string(self.runtime.join("yubikey-pin").join("state"))
            .unwrap_or_default()
            .trim()
            .to_string()
    }

    fn write_state(&self, word: &str) {
        let directory = self.runtime.join("yubikey-pin");
        fs::create_dir_all(&directory).unwrap();
        fs::write(directory.join("state"), format!("{word}\n")).unwrap();
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.root);
    }
}

fn desc(counter: Option<&str>, serial: &str) -> String {
    let mut text = format!("Please unlock the card\n\nNumber: {serial}\nHolder: Glom");
    if let Some(counter) = counter {
        text.push_str(&format!("\nCounter: {counter}"));
    }
    text
}

fn getpin(counter: Option<&str>) -> String {
    format!(
        "GETPIN d={} p=PIN k=--clear m=0",
        assuan::quote(desc(counter, "1234 5678").as_bytes())
    )
}

fn confirm(pin: &str) -> String {
    format!(
        "CONFIRM d={} p=PIN k=--clear v={}",
        assuan::quote(desc(Some("5"), "1234 5678").as_bytes()),
        assuan::quote(pin.as_bytes())
    )
}

#[test]
fn fresh_getpin_arms_and_persists_state() {
    let fx = Fixture::new("arm");
    let mut svc = fx.service();
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "OK 123456");
    assert_eq!(fx.state_file(), "armed");
    assert!(fx.attempt().is_some());
}

#[test]
fn restart_while_armed_needs_manual_entry() {
    let fx = Fixture::new("restart");
    fx.service().handle(getpin(Some("5")).as_bytes());
    let mut again = fx.service();
    assert_eq!(again.handle(getpin(Some("6")).as_bytes()), "NONE locked");
}

#[test]
fn reset_locks_and_keeps_attempt_bytes() {
    let fx = Fixture::new("reset");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    let before = fx.attempt();
    assert_eq!(svc.handle(b"RESET"), "OK");
    assert_eq!(fx.attempt(), before);
    assert_eq!(svc.handle(getpin(Some("6")).as_bytes()), "NONE locked");
    assert_eq!(fx.state_file(), "locked");
}

#[test]
fn reset_from_fresh_never_submits() {
    let fx = Fixture::new("fresh-reset");
    let mut svc = fx.service();
    assert_eq!(svc.handle(b"RESET"), "OK");
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "NONE locked");
    assert!(fx.attempt().is_none());
}

#[test]
fn confirm_mismatch_stays_locked() {
    let fx = Fixture::new("confirm-bad");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    svc.handle(b"RESET");
    assert_eq!(svc.handle(confirm("654321").as_bytes()), "NONE mismatch");
    assert_eq!(svc.handle(getpin(Some("7")).as_bytes()), "NONE locked");
}

#[test]
fn confirm_match_reenables_and_claim_still_applies() {
    let fx = Fixture::new("confirm-ok");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    svc.handle(b"RESET");
    assert_eq!(svc.handle(confirm(PIN).as_bytes()), "OK");
    assert_eq!(fx.state_file(), "armed");
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "NONE claim");
    assert_eq!(svc.handle(getpin(Some("6")).as_bytes()), "OK 123456");
}

#[test]
fn confirm_is_refused_when_not_locked() {
    let fx = Fixture::new("confirm-armed");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    assert_eq!(svc.handle(confirm(PIN).as_bytes()), "NONE state");
}

#[test]
fn same_counter_is_refused_after_arming() {
    let fx = Fixture::new("replay");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "NONE claim");
    assert_eq!(svc.handle(getpin(None).as_bytes()), "NONE claim");
}

#[test]
fn unknown_state_file_fails_closed() {
    let fx = Fixture::new("state-garbage");
    fx.write_state("weird");
    let mut svc = fx.service();
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "NONE locked");
}

#[test]
fn manual_or_foreign_prompt_is_never_answered() {
    let fx = Fixture::new("scope");
    let mut svc = fx.service();
    let admin = format!(
        "GETPIN d={} p=Admin%20PIN k=--clear m=0",
        assuan::quote(desc(Some("5"), "1234 5678").as_bytes())
    );
    assert_eq!(svc.handle(admin.as_bytes()), "NONE prompt");
    let manual = format!(
        "GETPIN d={} p=PIN k=--clear m=1",
        assuan::quote(desc(Some("5"), "1234 5678").as_bytes())
    );
    assert_eq!(svc.handle(manual.as_bytes()), "NONE manual");
    let wrong_serial = format!(
        "GETPIN d={} p=PIN k=--clear m=0",
        assuan::quote(desc(Some("5"), "9999 9999").as_bytes())
    );
    assert_eq!(svc.handle(wrong_serial.as_bytes()), "NONE card");
    assert!(fx.attempt().is_none());
}

#[test]
fn parse_card_prompt_follows_the_regex_shape() {
    assert_eq!(
        card::parse_card_prompt(
            b"Please unlock the card\n\nNumber: 1234 5678\nHolder: X\nCounter: 9"
        ),
        Some(("12345678".to_string(), Some(9)))
    );
    assert_eq!(
        card::parse_card_prompt(b"Please unlock the card\n\nNumber: 1234 5678\nHolder: X"),
        Some(("12345678".to_string(), None))
    );
    assert_eq!(
        card::parse_card_prompt(b"x\n\nPlease unlock the card\n\nNumber: 1\nHolder: X"),
        Some(("1".to_string(), None))
    );
    assert_eq!(
        card::parse_card_prompt(b"Please unlock the card\n\nNumber\x1f: 1234\nHolder\x1f: X"),
        Some(("1234".to_string(), None))
    );
    assert_eq!(
        card::parse_card_prompt(b"xPlease unlock the card\n\nNumber: 1\nHolder: X"),
        None
    );
    assert_eq!(
        card::parse_card_prompt(b"Please unlock the card\n\nNumber: 1234\nHolder: X\r\nCounter: 9"),
        None
    );
    assert_eq!(
        card::parse_card_prompt(b"Please unlock the card\n\nNumber: 1234\nHolder: X\nCounter: 9x"),
        None
    );
    assert_eq!(
        card::parse_card_prompt(b"Please unlock the card\n\nNumber: 1234\nHolder: X\nCounter: "),
        None
    );
}

#[test]
fn valid_pin_matches_the_python_rules() {
    assert!(!card::valid_pin(b"12345"));
    assert!(card::valid_pin(b"123456"));
    assert!(card::valid_pin(&[b'1'; 127]));
    assert!(!card::valid_pin(&[b'1'; 128]));
    assert!(!card::valid_pin(b"12345\n"));
    assert!(!card::valid_pin(b"12345\r"));
    assert!(!card::valid_pin(b"12345\x7f"));
    assert!(!card::valid_pin(b"12345\xff"));
    assert!(card::valid_pin(b"12 3%4"));
    assert!(card::valid_pin("\u{5bc6}\u{7801}123".as_bytes()));
}

#[test]
fn assuan_codecs_match_python() {
    assert_eq!(assuan::escape_data(b"a%b\rc\nd"), b"a%25b%0Dc%0Ad".to_vec());
    assert_eq!(assuan::unquote(b"12%203%2"), b"12 3%2".to_vec());
    assert_eq!(assuan::unquote(b"%zz%41"), b"%zzA".to_vec());
    assert_eq!(
        assuan::unquote(assuan::quote(b"a b%\n").as_bytes()),
        b"a b%\n".to_vec()
    );
    assert_eq!(assuan::first_word(b"  ok x"), Some(b"OK".to_vec()));
    assert_eq!(assuan::first_word(b"\n"), None);
    assert_eq!(
        assuan::partition(b"GETPIN a b"),
        (&b"GETPIN"[..], &b"a b"[..])
    );
}

#[test]
fn read_line_enforces_the_4096_byte_limit() {
    let mut ok = vec![b'a'; 4095];
    ok.push(b'\n');
    assert_eq!(
        assuan::read_line(&mut &ok[..]).map(|l| l.len()).ok(),
        Some(4096)
    );
    let mut long = vec![b'a'; 4096];
    long.push(b'\n');
    assert!(assuan::read_line(&mut &long[..]).is_err());
    assert!(assuan::read_line(&mut &b"partial"[..]).is_err());
    assert!(matches!(assuan::read_line(&mut &b""[..]), Ok(line) if line.is_empty()));
}

#[test]
fn socket_activation_env_must_name_this_process() {
    assert!(listen_env_ok(Some("42"), Some("1"), 42));
    assert!(!listen_env_ok(Some("43"), Some("1"), 42));
    assert!(!listen_env_ok(Some("42"), Some("2"), 42));
    assert!(!listen_env_ok(None, Some("1"), 42));
    assert!(!listen_env_ok(Some("42"), None, 42));
}

#[test]
fn replaced_secret_is_reread_and_claimed() {
    let fx = Fixture::new("replace");
    let mut svc = fx.service();
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "OK 123456");
    fs::remove_file(&fx.pin_file).unwrap();
    std::thread::sleep(std::time::Duration::from_millis(20));
    fs::write(&fx.pin_file, "654321").unwrap();
    fs::set_permissions(&fx.pin_file, fs::Permissions::from_mode(0o400)).unwrap();
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "OK 654321");
    assert_eq!(svc.handle(getpin(Some("5")).as_bytes()), "NONE claim");
}

#[test]
fn removed_secret_falls_back_while_armed() {
    let fx = Fixture::new("removed");
    let mut svc = fx.service();
    svc.handle(getpin(Some("5")).as_bytes());
    fs::remove_file(&fx.pin_file).unwrap();
    assert_eq!(svc.handle(getpin(Some("6")).as_bytes()), "NONE missing");
}

#[test]
fn peer_uid_is_ours_for_a_local_pair() {
    let (ours, _theirs) = UnixStream::pair().unwrap();
    assert_eq!(peer_uid(&ours), Some(files::current_uid()));
}

#[test]
fn replay_guard_allows_identity_change_or_a_larger_counter() {
    let root = std::env::temp_dir().join(format!("yprelay-{}-claim", std::process::id()));
    let _ = fs::remove_dir_all(&root);
    fs::create_dir_all(&root).unwrap();
    fs::set_permissions(&root, fs::Permissions::from_mode(0o700)).unwrap();
    let device = Device {
        name: "1-2".to_string(),
        bus: 1,
        devnum: 2,
    };
    let version = [1, 2, 3];
    assert!(attempt::claim(&root, SERIAL, &device, version, Some(5)));
    assert!(!attempt::claim(&root, SERIAL, &device, version, Some(5)));
    assert!(!attempt::claim(&root, SERIAL, &device, version, None));
    assert!(attempt::claim(&root, SERIAL, &device, version, Some(6)));
    let renumbered = Device {
        name: "1-2".to_string(),
        bus: 1,
        devnum: 3,
    };
    assert!(attempt::claim(&root, SERIAL, &renumbered, version, Some(6)));
    let _ = fs::remove_dir_all(&root);
}
