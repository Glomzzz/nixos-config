//! Transient physical/virtual ownership. No events are saved or reported.
use std::collections::BTreeSet;

use evdev::KeyCode as K;

use crate::{target, Binding, Modifiers, Profile, Target};

#[derive(Clone, Copy)]
struct Hold {
    source: u16,
    target: u16,
}

#[derive(Default)]
pub struct Relay {
    physical: BTreeSet<u16>,
    forwarded: BTreeSet<u16>,
    suppressed: BTreeSet<u16>,
    hold: Option<Hold>,
}

fn modifier(code: u16) -> Option<Modifiers> {
    Some(match K::new(code) {
        K::KEY_LEFTCTRL | K::KEY_RIGHTCTRL | K::KEY_CAPSLOCK => Modifiers::CTRL,
        K::KEY_LEFTALT => Modifiers::ALT,
        K::KEY_LEFTSHIFT | K::KEY_RIGHTSHIFT => Modifiers::SHIFT,
        K::KEY_LEFTMETA | K::KEY_RIGHTMETA | K::KEY_RIGHTALT | K::KEY_FN | K::KEY_COMPOSE => {
            Modifiers::SUPER
        }
        _ => return None,
    })
}

impl Relay {
    fn output(&mut self, code: u16, value: i32, emit: &mut impl FnMut(u16, i32)) {
        match value {
            0 if self.forwarded.remove(&code) => emit(code, 0),
            1 if self.forwarded.insert(code) => emit(code, 1),
            2 if self.forwarded.contains(&code) => emit(code, 2),
            _ => (),
        }
    }

    // Release unwanted instances first, then restore the physically held
    // instances. Synthesize a left modifier only when neither side is held.
    fn set_modifiers(&mut self, target: Option<Modifiers>, emit: &mut impl FnMut(u16, i32)) {
        let mut desired = BTreeSet::new();
        for &code in &self.physical {
            if let Some(group) = modifier(code) {
                if target.is_none_or(|mods| mods.bits() & group.bits() != 0) {
                    desired.insert(code);
                }
            }
        }
        if let Some(mods) = target {
            for (group, fallback) in [
                (Modifiers::CTRL, K::KEY_LEFTCTRL),
                (Modifiers::SHIFT, K::KEY_LEFTSHIFT),
            ] {
                if mods.bits() & group.bits() != 0
                    && !desired.iter().any(|&code| modifier(code) == Some(group))
                {
                    desired.insert(fallback.code());
                }
            }
        }
        let unwanted: Vec<_> = self
            .forwarded
            .iter()
            .copied()
            .filter(|code| modifier(*code).is_some() && !desired.contains(code))
            .collect();
        for code in unwanted {
            self.output(code, 0, emit);
        }
        for code in desired {
            self.output(code, 1, emit);
        }
    }

    pub fn revoke(&mut self, mut emit: impl FnMut(u16, i32)) {
        if let Some(hold) = self.hold.take() {
            self.output(hold.target, 0, &mut emit);
            self.set_modifiers(None, &mut emit);
        }
    }

    pub fn event(
        &mut self,
        code: u16,
        value: i32,
        bindings: &[Binding],
        profile: Option<&Profile>,
        mut emit: impl FnMut(u16, i32),
    ) {
        match value {
            1 if !self.physical.contains(&code) => {
                self.revoke(&mut emit);
                self.physical.insert(code);
                let mods = Modifiers(
                    self.physical
                        .iter()
                        .filter_map(|&key| modifier(key))
                        .fold(0, |bits, group| bits | group.bits()),
                );
                if let Some(p) = profile.filter(|p| p.enabled) {
                    if let Some(binding) = bindings.iter().find(|b| {
                        b.chord.key == code
                            && b.chord.modifiers == mods
                            && p.actions.contains(&b.action)
                    }) {
                        let Target { key, modifiers } =
                            target(binding.action, mods.bits() & Modifiers::SHIFT.bits() != 0);
                        if !self.forwarded.contains(&key) {
                            self.suppressed.insert(code);
                            self.set_modifiers(Some(modifiers), &mut emit);
                            self.output(key, 1, &mut emit);
                            self.hold = Some(Hold {
                                source: code,
                                target: key,
                            });
                            return;
                        }
                    }
                }
                self.output(code, 1, &mut emit);
            }
            0 => {
                self.physical.remove(&code);
                if modifier(code).is_some() || self.hold.is_some_and(|hold| hold.source == code) {
                    self.revoke(&mut emit);
                }
                if !self.suppressed.remove(&code) {
                    self.output(code, 0, &mut emit);
                }
            }
            2 if !self.suppressed.contains(&code) => self.output(code, 2, &mut emit),
            _ => (),
        }
    }

    pub fn release_all(&mut self, mut emit: impl FnMut(u16, i32)) {
        if let Some(hold) = self.hold.take() {
            self.output(hold.target, 0, &mut emit);
        }
        for code in std::mem::take(&mut self.forwarded) {
            emit(code, 0);
        }
        *self = Self::default();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{bindings_from_json, Action};

    fn run(input: &[(K, i32)], output: &[(K, i32)]) {
        let bindings =
            bindings_from_json(include_bytes!("../../../dotfiles/motion/keys.json")).unwrap();
        let profile = Profile {
            enabled: true,
            actions: Action::ALL.to_vec(),
        };
        let mut relay = Relay::default();
        let mut actual = Vec::new();
        for &(key, value) in input {
            if value == -1 {
                relay.revoke(|code, val| actual.push((K::new(code), val)));
            } else {
                relay.event(key.code(), value, &bindings, Some(&profile), |code, val| {
                    actual.push((K::new(code), val))
                });
            }
        }
        assert_eq!(actual, output);
    }

    #[test]
    fn revocation_releases_before_restoration_and_suppresses_source_repeat() {
        let (caps, h, left) = (K::KEY_CAPSLOCK, K::KEY_H, K::KEY_LEFT);
        run(
            &[
                (caps, 1),
                (h, 1),
                (h, 2),
                (h, -1),
                (h, 2),
                (h, 0),
                (caps, 0),
            ],
            &[
                (caps, 1),
                (caps, 0),
                (left, 1),
                (left, 0),
                (caps, 1),
                (caps, 0),
            ],
        );
    }

    #[test]
    fn rollover_restores_physical_alt_and_shift_and_releases_synthetic_ctrl() {
        let (alt, shift, h, left, ctrl, a) = (
            K::KEY_LEFTALT,
            K::KEY_RIGHTSHIFT,
            K::KEY_H,
            K::KEY_LEFT,
            K::KEY_LEFTCTRL,
            K::KEY_A,
        );
        run(
            &[
                (alt, 1),
                (shift, 1),
                (h, 1),
                (a, 1),
                (h, 0),
                (a, 0),
                (alt, 0),
                (shift, 0),
            ],
            &[
                (alt, 1),
                (shift, 1),
                (alt, 0),
                (ctrl, 1),
                (left, 1),
                (left, 0),
                (ctrl, 0),
                (alt, 1),
                (a, 1),
                (a, 0),
                (alt, 0),
                (shift, 0),
            ],
        );
    }

    #[test]
    fn modifier_release_does_not_repress_it_and_altgr_passes() {
        let (ctrl, h, left, altgr) = (K::KEY_RIGHTCTRL, K::KEY_H, K::KEY_LEFT, K::KEY_RIGHTALT);
        run(
            &[
                (ctrl, 1),
                (h, 1),
                (ctrl, 0),
                (h, 0),
                (altgr, 1),
                (h, 1),
                (h, 0),
                (altgr, 0),
            ],
            &[
                (ctrl, 1),
                (ctrl, 0),
                (left, 1),
                (left, 0),
                (altgr, 1),
                (h, 1),
                (h, 0),
                (altgr, 0),
            ],
        );
    }

    #[test]
    fn target_held_passes_through() {
        let (ctrl, h, left) = (K::KEY_LEFTCTRL, K::KEY_H, K::KEY_LEFT);
        run(
            &[(left, 1), (ctrl, 1), (h, 1), (h, 0), (ctrl, 0), (left, 0)],
            &[(left, 1), (ctrl, 1), (h, 1), (h, 0), (ctrl, 0), (left, 0)],
        );
    }
}
