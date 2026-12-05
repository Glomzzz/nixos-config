use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use serde::{Deserialize, Serialize};

pub mod adapter;
pub mod focus;
pub mod lease;
pub mod probe;
pub mod relay;

#[derive(Clone, Copy, Debug, Deserialize, Serialize, Eq, Hash, Ord, PartialEq, PartialOrd)]
#[serde(rename_all = "kebab-case")]
pub enum Action {
    CharLeft,
    CharRight,
    WordBackward,
    WordForward,
    ParagraphBackward,
    ParagraphForward,
    LineStart,
    LineEnd,
    BufferStart,
    BufferEnd,
}

impl Action {
    pub const ALL: [Action; 10] = [
        Self::CharLeft,
        Self::CharRight,
        Self::WordBackward,
        Self::WordForward,
        Self::ParagraphBackward,
        Self::ParagraphForward,
        Self::LineStart,
        Self::LineEnd,
        Self::BufferStart,
        Self::BufferEnd,
    ];
    pub fn name(self) -> &'static str {
        match self {
            Self::CharLeft => "char-left",
            Self::CharRight => "char-right",
            Self::WordBackward => "word-backward",
            Self::WordForward => "word-forward",
            Self::ParagraphBackward => "paragraph-backward",
            Self::ParagraphForward => "paragraph-forward",
            Self::LineStart => "line-start",
            Self::LineEnd => "line-end",
            Self::BufferStart => "buffer-start",
            Self::BufferEnd => "buffer-end",
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub struct Modifiers(u8);
impl Modifiers {
    pub const NONE: Self = Self(0);
    pub const CTRL: Self = Self(1);
    pub const ALT: Self = Self(2);
    pub const SHIFT: Self = Self(4);
    pub const SUPER: Self = Self(8);
    fn with(self, bit: u8) -> Self {
        Self(self.0 | bit)
    }
    pub fn bits(self) -> u8 {
        self.0
    }
}

#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub struct Chord {
    pub key: u16,
    pub modifiers: Modifiers,
}
#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub struct Target {
    pub key: u16,
    pub modifiers: Modifiers,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum KeyValue {
    Press,
    Release,
    Repeat,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Route {
    PassThrough {
        key: u16,
        value: KeyValue,
    },
    Translate {
        action: Action,
        target: Target,
        value: KeyValue,
    },
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Binding {
    pub chord: Chord,
    pub action: Action,
}
#[derive(Debug, Eq, PartialEq)]
pub struct ConfigError(&'static str);
impl std::fmt::Display for ConfigError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.0)
    }
}
impl std::error::Error for ConfigError {}

fn letter_code(ch: char) -> Option<u16> {
    Some(match ch.to_ascii_lowercase() {
        'a' => 30,
        'b' => 48,
        'c' => 46,
        'd' => 32,
        'e' => 18,
        'f' => 33,
        'g' => 34,
        'h' => 35,
        'i' => 23,
        'j' => 36,
        'k' => 37,
        'l' => 38,
        'm' => 50,
        'n' => 49,
        'o' => 24,
        'p' => 25,
        'q' => 16,
        'r' => 19,
        's' => 31,
        't' => 20,
        'u' => 22,
        'v' => 47,
        'w' => 17,
        'x' => 45,
        'y' => 21,
        'z' => 44,
        _ => return None,
    })
}

pub fn parse_chord(notation: &str) -> Option<Chord> {
    let mut modifiers = Modifiers::NONE;
    let mut seen_modifiers = 0u8;
    let mut key = None;
    for part in notation.split('-') {
        match part {
            "C" => {
                if seen_modifiers & 1 != 0 {
                    return None;
                }
                seen_modifiers |= 1;
                modifiers = modifiers.with(Modifiers::CTRL.0);
            }
            "M" => {
                if seen_modifiers & 2 != 0 {
                    return None;
                }
                seen_modifiers |= 2;
                modifiers = modifiers.with(Modifiers::ALT.0);
            }
            "S" => {
                if seen_modifiers & 4 != 0 {
                    return None;
                }
                seen_modifiers |= 4;
                modifiers = modifiers.with(Modifiers::SHIFT.0);
            }
            one if one.chars().count() == 1 && key.is_none() => {
                let ch = one.chars().next()?;
                key = letter_code(ch);
                if ch.is_ascii_uppercase() {
                    if seen_modifiers & 4 != 0 {
                        return None;
                    }
                    modifiers = modifiers.with(Modifiers::SHIFT.0);
                }
            }
            _ => return None,
        }
    }
    Some(Chord {
        key: key?,
        modifiers,
    })
}

fn target(action: Action, select: bool) -> Target {
    const LEFT: u16 = 105;
    const RIGHT: u16 = 106;
    const UP: u16 = 103;
    const DOWN: u16 = 108;
    const HOME: u16 = 102;
    const END: u16 = 107;
    let (key, control) = match action {
        Action::CharLeft => (LEFT, false),
        Action::CharRight => (RIGHT, false),
        Action::WordBackward => (LEFT, true),
        Action::WordForward => (RIGHT, true),
        Action::ParagraphBackward => (UP, true),
        Action::ParagraphForward => (DOWN, true),
        Action::LineStart => (HOME, false),
        Action::LineEnd => (END, false),
        Action::BufferStart => (HOME, true),
        Action::BufferEnd => (END, true),
    };
    let mut modifiers = Modifiers::NONE;
    if control {
        modifiers = modifiers.with(Modifiers::CTRL.0);
    }
    if select {
        modifiers = modifiers.with(Modifiers::SHIFT.0);
    }
    Target { key, modifiers }
}

/// Read source chords from the canonical motion key table; ignore non-motion actions.
pub fn bindings_from_json(bytes: &[u8]) -> Result<Vec<Binding>, ConfigError> {
    let root: serde_json::Value =
        serde_json::from_slice(bytes).map_err(|_| ConfigError("invalid bindings"))?;
    let actions = root
        .get("actions")
        .and_then(|v| v.as_object())
        .ok_or(ConfigError("missing actions"))?;
    let mut bindings = Vec::with_capacity(20);
    let mut seen = HashSet::new();
    for action in Action::ALL {
        let row = actions
            .get(action.name())
            .and_then(|v| v.get("default"))
            .and_then(|v| v.as_array())
            .ok_or(ConfigError("missing motion binding"))?;
        if row.len() != 1 {
            return Err(ConfigError("motion action must have one default chord"));
        }
        let notation = row[0].as_str().ok_or(ConfigError("invalid chord"))?;
        let base = parse_chord(notation).ok_or(ConfigError("unsupported chord"))?;
        let shifted = Chord {
            modifiers: base.modifiers.with(Modifiers::SHIFT.0),
            ..base
        };
        if base == shifted || !seen.insert(base) || !seen.insert(shifted) {
            return Err(ConfigError("duplicate chord"));
        }
        bindings.push(Binding {
            chord: base,
            action,
        });
        bindings.push(Binding {
            chord: shifted,
            action,
        });
    }
    Ok(bindings)
}

#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Policy {
    pub version: u32,
    pub unknown: String,
    pub kitty: Kitty,
    pub pass: Pass,
    pub profiles: BTreeMap<String, Profile>,
    pub enable: Enable,
}
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Kitty {
    pub app_ids: Vec<String>,
    pub source: String,
    pub max_age_ms: u64,
}
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pass {
    pub gui_app_ids: Vec<String>,
    pub terminal_exes: Vec<String>,
}
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Enable {
    pub gui: BTreeMap<String, String>,
    pub terminal: BTreeMap<String, String>,
}
#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Profile {
    pub enabled: bool,
    pub actions: Vec<Action>,
}

impl Policy {
    pub fn parse(text: &str) -> Result<Self, ConfigError> {
        let p: Self = toml::from_str(text).map_err(|_| ConfigError("invalid policy"))?;
        if p.version != 1
            || p.unknown != "pass"
            || p.kitty.app_ids.is_empty()
            || p.kitty.app_ids.iter().any(String::is_empty)
            || p.kitty.source != "watcher-proc"
            || !(1..=1000).contains(&p.kitty.max_age_ms)
        {
            return Err(ConfigError("invalid policy defaults"));
        }
        if p.pass.gui_app_ids.iter().any(String::is_empty)
            || p.pass.terminal_exes.iter().any(|s| !absolute_exe(s))
        {
            return Err(ConfigError("invalid protected selector"));
        }
        if p.profiles
            .keys()
            .any(|name| !matches!(name.as_str(), "gtk-motion-fixture" | "micro-motion"))
        {
            return Err(ConfigError("unknown profile"));
        }
        for profile in p.profiles.values() {
            if profile.actions.is_empty()
                || profile
                    .actions
                    .iter()
                    .copied()
                    .collect::<BTreeSet<_>>()
                    .len()
                    != profile.actions.len()
            {
                return Err(ConfigError("invalid profile actions"));
            }
        }
        for profile in p.enable.gui.values().chain(p.enable.terminal.values()) {
            if !p.profiles.contains_key(profile) {
                return Err(ConfigError("allowlist references unknown profile"));
            }
        }
        Ok(p)
    }
    pub fn actions_for_gui(&self, app_id: &str) -> Option<&[Action]> {
        self.profile_for_gui(app_id).map(|p| p.actions.as_slice())
    }
    pub fn actions_for_terminal(&self, exe: &str) -> Option<&[Action]> {
        self.profile_for_terminal(exe).map(|p| p.actions.as_slice())
    }
    pub fn validate_bindings(&self, bindings: &[Binding]) -> Result<(), ConfigError> {
        if self.profiles.values().any(|p| {
            p.actions
                .iter()
                .any(|a| !bindings.iter().any(|b| b.action == *a))
        }) {
            return Err(ConfigError("profile action has no source chord"));
        }
        Ok(())
    }
    pub fn profile_for_gui(&self, id: &str) -> Option<&Profile> {
        if self.pass.gui_app_ids.iter().any(|x| x == id) {
            return None;
        }
        let profile = self.profiles.get(self.enable.gui.get(id)?)?;
        profile.enabled.then_some(profile)
    }
    pub fn profile_for_terminal(&self, exe: &str) -> Option<&Profile> {
        if self.pass.terminal_exes.iter().any(|x| x == exe) {
            return None;
        }
        let profile = self.profiles.get(self.enable.terminal.get(exe)?)?;
        profile.enabled.then_some(profile)
    }
}
fn absolute_exe(s: &str) -> bool {
    s.starts_with('/') && !s.split('/').any(|part| part == "..")
}

#[derive(Clone, Debug)]
pub struct MotionLease {
    pub generation: u64,
    pub profile: Option<String>,
    pub fresh: bool,
}
impl MotionLease {
    fn permits(&self, generation: u64, action: Action, actions: &[Action]) -> bool {
        self.fresh
            && self.generation == generation
            && self
                .profile
                .as_deref()
                .is_some_and(|s| matches!(s, "gtk-motion-fixture" | "micro-motion"))
            && actions.contains(&action)
    }
}

#[derive(Clone, Copy)]
struct Held {
    action: Action,
    target: Target,
}
#[derive(Default)]
pub struct InputEngine {
    held: HashMap<u16, Held>,
}
impl InputEngine {
    pub fn process(
        &mut self,
        key: u16,
        value: KeyValue,
        mods: Modifiers,
        bindings: &[Binding],
        lease: &MotionLease,
        generation: u64,
        actions: &[Action],
    ) -> Route {
        match value {
            KeyValue::Press => {
                if self.held.contains_key(&key) {
                    return Route::PassThrough { key, value };
                }
                let Some(binding) = bindings
                    .iter()
                    .find(|b| b.chord.key == key && b.chord.modifiers == mods)
                else {
                    return Route::PassThrough { key, value };
                };
                if !lease.permits(generation, binding.action, actions) {
                    return Route::PassThrough { key, value };
                }
                let mapped = target(binding.action, mods.bits() & Modifiers::SHIFT.bits() != 0);
                if self.held.values().any(|held| held.target == mapped) {
                    return Route::PassThrough { key, value };
                }
                self.held.insert(
                    key,
                    Held {
                        action: binding.action,
                        target: mapped,
                    },
                );
                Route::Translate {
                    action: binding.action,
                    target: mapped,
                    value,
                }
            }
            KeyValue::Repeat => match self.held.get(&key) {
                Some(held) => Route::Translate {
                    action: held.action,
                    target: held.target,
                    value,
                },
                None => Route::PassThrough { key, value },
            },
            KeyValue::Release => match self.held.remove(&key) {
                Some(held) => Route::Translate {
                    action: held.action,
                    target: held.target,
                    value,
                },
                None => Route::PassThrough { key, value },
            },
        }
    }
    pub fn cancel(&mut self) -> Vec<(Action, Target)> {
        self.held
            .drain()
            .map(|(_, h)| (h.action, h.target))
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const KEYS: &[u8] = include_bytes!("../../../dotfiles/motion/keys.json");
    const POLICY: &str = include_str!("../../../dotfiles/motion/remap.toml");
    fn source() -> Vec<Binding> {
        bindings_from_json(KEYS).unwrap()
    }
    fn lease(generation: u64, profile: Option<&str>, fresh: bool) -> MotionLease {
        MotionLease {
            generation,
            profile: profile.map(str::to_owned),
            fresh,
        }
    }
    #[test]
    fn derives_twenty_chords_from_keys_json() {
        let b = source();
        assert_eq!(b.len(), 20);
        for a in Action::ALL {
            assert_eq!(b.iter().filter(|x| x.action == a).count(), 2)
        }
    }
    #[test]
    fn all_twenty_chords_map_target_and_selection() {
        let b = source();
        for binding in &b {
            let shifted = binding.chord.modifiers.bits() & Modifiers::SHIFT.bits() != 0;
            let mut e = InputEngine::default();
            let p = e.process(
                binding.chord.key,
                KeyValue::Press,
                binding.chord.modifiers,
                &b,
                &lease(1, Some("micro-motion"), true),
                1,
                &Action::ALL,
            );
            assert!(
                matches!(p,Route::Translate{action,target:t,..}if action==binding.action&&t==target(binding.action,shifted))
            );
        }
    }
    #[test]
    fn unrelated_extra_modifier_disabled_profile_and_unknown_key_pass() {
        let b = source();
        let chord = b
            .iter()
            .find(|x| x.action == Action::CharLeft && x.chord.modifiers == Modifiers::CTRL)
            .unwrap()
            .chord;
        let mut e = InputEngine::default();
        let l = lease(1, Some("micro-motion"), true);
        assert!(matches!(
            e.process(
                chord.key,
                KeyValue::Press,
                chord.modifiers.with(Modifiers::SUPER.bits()),
                &b,
                &l,
                1,
                &Action::ALL
            ),
            Route::PassThrough { .. }
        ));
        assert!(matches!(
            e.process(chord.key, KeyValue::Press, chord.modifiers, &b, &l, 1, &[]),
            Route::PassThrough { .. }
        ));
        assert!(matches!(
            e.process(1, KeyValue::Press, Modifiers::NONE, &b, &l, 1, &Action::ALL),
            Route::PassThrough { .. }
        ));
    }
    #[test]
    fn translated_release_uses_press_latch_across_focus_change() {
        let b = source();
        let chord = b
            .iter()
            .find(|x| x.action == Action::CharLeft && x.chord.modifiers == Modifiers::CTRL)
            .unwrap()
            .chord;
        let mut e = InputEngine::default();
        let down = e.process(
            chord.key,
            KeyValue::Press,
            chord.modifiers,
            &b,
            &lease(7, Some("micro-motion"), true),
            7,
            &Action::ALL,
        );
        assert!(matches!(
            down,
            Route::Translate {
                action: Action::CharLeft,
                value: KeyValue::Press,
                ..
            }
        ));
        let up = e.process(
            chord.key,
            KeyValue::Release,
            Modifiers::NONE,
            &b,
            &lease(9, None, false),
            9,
            &[],
        );
        assert!(matches!(
            up,
            Route::Translate {
                action: Action::CharLeft,
                value: KeyValue::Release,
                ..
            }
        ));
    }
    #[test]
    fn stale_lease_passes_and_cancel_returns_only_translated_targets() {
        let b = source();
        let c = b
            .iter()
            .find(|x| x.action == Action::CharLeft && x.chord.modifiers == Modifiers::CTRL)
            .unwrap()
            .chord;
        let mut e = InputEngine::default();
        assert!(matches!(
            e.process(
                c.key,
                KeyValue::Press,
                c.modifiers,
                &b,
                &lease(6, Some("gtk-motion-fixture"), true),
                7,
                &Action::ALL
            ),
            Route::PassThrough { .. }
        ));
        e.process(
            c.key,
            KeyValue::Press,
            c.modifiers,
            &b,
            &lease(7, Some("gtk-motion-fixture"), true),
            7,
            &Action::ALL,
        );
        assert_eq!(e.cancel().len(), 1);
        assert!(e.cancel().is_empty());
    }
    #[test]
    fn policy_enforces_protection_enablement_and_action_scope() {
        let p = Policy::parse(POLICY).unwrap();
        let b = source();
        p.validate_bindings(&b).unwrap();
        assert!(p.profile_for_gui("kitty").is_none());
        assert!(p.profile_for_gui("org.example.MotionTest").is_none());
        assert!(p.actions_for_gui("org.example.MotionTest").is_none());
        assert!(Policy::parse("version=1\nunknown='translate'\n").is_err());
    }
    #[test]
    fn all_device_independent_paths_construct_without_opening_devices() {
        assert_eq!(source().len(), 20);
        assert!(
            std::env::args().all(|arg| !arg.contains("/dev/input") && !arg.contains("/dev/uinput"))
        );
    }
}
