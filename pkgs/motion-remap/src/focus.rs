use std::collections::BTreeMap;

use serde::Deserialize;

#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
pub struct Window {
    pub id: u64,
    pub app_id: Option<String>,
    pub pid: Option<i32>,
    pub is_focused: bool,
}

#[derive(Default, Debug)]
pub struct FocusState {
    windows: BTreeMap<u64, Window>,
    focused: Option<u64>,
    initialized: bool,
    overview_open: Option<bool>,
    connected: bool,
    generation: u64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Focused {
    pub id: u64,
    pub app_id: Option<String>,
    pub pid: Option<i32>,
    pub generation: u64,
}

impl FocusState {
    pub fn connected(&mut self) {
        self.connected = true;
        self.initialized = false;
        self.overview_open = None;
        self.focused = None;
        self.windows.clear();
        self.bump();
    }
    pub fn disconnected(&mut self) {
        self.connected = false;
        self.initialized = false;
        self.overview_open = None;
        self.focused = None;
        self.windows.clear();
        self.bump();
    }
    fn bump(&mut self) {
        self.generation = self.generation.wrapping_add(1);
    }

    /// Apply one serde externally tagged Niri 26.04 event. Unknown events fail
    /// closed. Known updates outside window focus preserve the current snapshot.
    pub fn apply_line(&mut self, line: &str) -> bool {
        let Ok(value) = serde_json::from_str::<serde_json::Value>(line) else {
            self.disconnected();
            return false;
        };
        let Some(object) = value.as_object() else {
            self.disconnected();
            return false;
        };
        if let Some(snapshot) = object
            .get("WindowsChanged")
            .and_then(|v| v.get("windows"))
            .and_then(|v| v.as_array())
        {
            let mut next = BTreeMap::new();
            let mut focused = None;
            for raw in snapshot {
                let Ok(window) = serde_json::from_value::<Window>(raw.clone()) else {
                    self.disconnected();
                    return false;
                };
                if window.is_focused {
                    if focused.replace(window.id).is_some() {
                        self.disconnected();
                        return false;
                    }
                }
                if next.insert(window.id, window).is_some() {
                    self.disconnected();
                    return false;
                }
            }
            self.windows = next;
            self.focused = focused;
            self.initialized = true;
            self.connected = true;
            self.bump();
            return true;
        }
        const KNOWN_NONFOCUS: [&str; 13] = [
            "WorkspacesChanged",
            "WorkspaceUrgencyChanged",
            "WorkspaceActivated",
            "WorkspaceActiveWindowChanged",
            "WindowFocusTimestampChanged",
            "WindowUrgencyChanged",
            "WindowLayoutsChanged",
            "KeyboardLayoutsChanged",
            "KeyboardLayoutSwitched",
            "ConfigLoaded",
            "ScreenshotCaptured",
            "CastsChanged",
            "CastStopped",
        ];
        if object
            .keys()
            .any(|key| KNOWN_NONFOCUS.contains(&key.as_str()) || key == "CastStartedOrChanged")
        {
            return true;
        }
        if !self.connected || !self.initialized {
            return false;
        }
        if let Some(raw) = object
            .get("WindowOpenedOrChanged")
            .and_then(|v| v.get("window"))
        {
            let Ok(window) = serde_json::from_value::<Window>(raw.clone()) else {
                self.disconnected();
                return false;
            };
            let id = window.id;
            let is_focused = window.is_focused;
            self.windows.insert(id, window);
            if !is_focused && self.focused == Some(id) {
                self.focused = None;
            }
            if is_focused {
                for win in self.windows.values_mut() {
                    win.is_focused = win.id == id;
                }
                self.focused = Some(id);
            }
            self.bump();
            return true;
        }
        if let Some(id) = object
            .get("WindowClosed")
            .and_then(|v| v.get("id"))
            .and_then(|v| v.as_u64())
        {
            self.windows.remove(&id);
            if self.focused == Some(id) {
                self.focused = None;
            }
            self.bump();
            return true;
        }
        if let Some(id) = object.get("WindowFocusChanged").and_then(|v| v.get("id")) {
            self.focused = id.as_u64();
            for win in self.windows.values_mut() {
                win.is_focused = Some(win.id) == self.focused;
            }
            self.bump();
            return true;
        }
        if let Some(overview) = object.get("OverviewOpenedOrClosed") {
            let Some(open) = overview.get("is_open").and_then(|value| value.as_bool()) else {
                self.disconnected();
                return false;
            };
            // The initial closed-overview replay follows the window snapshot.
            // Opening the overview blocks routing but does not erase the layout focus.
            if self.overview_open.replace(open) != Some(open) {
                self.bump();
            }
            return true;
        }
        self.disconnected();
        false
    }

    pub fn corroborate(&self, focused: Option<Window>) -> bool {
        let Some(window) = focused.filter(|window| window.is_focused) else {
            return false;
        };
        self.focused().is_some_and(|cached| {
            cached.id == window.id && cached.app_id == window.app_id && cached.pid == window.pid
        })
    }
    pub fn focused(&self) -> Option<Focused> {
        if !self.has_snapshot() || self.overview_open != Some(false) {
            return None;
        }
        let window = self.windows.get(&self.focused?)?;
        Some(Focused {
            id: window.id,
            app_id: window.app_id.clone(),
            pid: window.pid,
            generation: self.generation,
        })
    }

    pub fn has_snapshot(&self) -> bool {
        self.connected && self.initialized && self.overview_open.is_some()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const INITIAL: &str = r#"{"WindowsChanged":{"windows":[{"id":7,"app_id":"kitty","pid":314,"is_focused":true},{"id":9,"app_id":"editor","pid":271,"is_focused":false}]}}"#;
    const OVERVIEW_CLOSED: &str = r#"{"OverviewOpenedOrClosed":{"is_open":false}}"#;

    #[test]
    fn closed_overview_replay_keeps_focus_and_open_overview_passes() {
        let mut s = FocusState::default();
        s.connected();
        assert!(s.apply_line(INITIAL));
        assert!(!s.has_snapshot());
        assert!(s.focused().is_none());
        assert!(s.apply_line(OVERVIEW_CLOSED));
        assert!(s.has_snapshot());
        let before = s.focused().unwrap();
        assert!(s.apply_line(r#"{"OverviewOpenedOrClosed":{"is_open":true}}"#));
        assert!(s.focused().is_none());
        assert!(s.apply_line(OVERVIEW_CLOSED));
        let after = s.focused().unwrap();
        assert_eq!(before.id, after.id);
        assert_ne!(before.generation, after.generation);
        assert!(s.apply_line(r#"{"WindowFocusChanged":{"id":null}}"#));
        assert!(s.apply_line(OVERVIEW_CLOSED));
        assert!(s.focused().is_none());
    }

    #[test]
    fn requires_replay_and_tracks_focused_pid() {
        let mut s = FocusState::default();
        s.connected();
        assert!(s.focused().is_none());
        assert!(s.apply_line(INITIAL));
        assert!(s.apply_line(OVERVIEW_CLOSED));
        let f = s.focused().unwrap();
        assert_eq!(
            (f.id, f.app_id.as_deref(), f.pid),
            (7, Some("kitty"), Some(314))
        );
    }
    #[test]
    fn updates_and_none_focus_clear_route() {
        let mut s = FocusState::default();
        s.connected();
        s.apply_line(INITIAL);
        assert!(s.apply_line(OVERVIEW_CLOSED));
        assert!(s.apply_line(r#"{"WindowFocusChanged":{"id":9}}"#));
        assert_eq!(s.focused().unwrap().id, 9);
        assert!(s.apply_line(r#"{"WindowFocusChanged":{"id":null}}"#));
        assert!(s.focused().is_none());
    }
    #[test]
    fn known_irrelevant_events_keep_snapshot_unknown_disconnects() {
        let mut s = FocusState::default();
        s.connected();
        s.apply_line(INITIAL);
        assert!(s.apply_line(OVERVIEW_CLOSED));
        assert!(s.apply_line(r#"{"WorkspacesChanged":{"workspaces":[]}}"#));
        assert!(s.focused().is_some());
        assert!(!s.apply_line(r#"{"future-event":{}}"#));
        assert!(s.focused().is_none());
    }
    #[test]
    fn snapshot_close_and_pid_corroboration_fail_open() {
        let mut s = FocusState::default();
        s.connected();
        s.apply_line(INITIAL);
        assert!(s.apply_line(OVERVIEW_CLOSED));
        assert!(s.apply_line(r#"{"WindowClosed":{"id":7}}"#));
        assert!(s.focused().is_none());
        s.apply_line(INITIAL);
        assert!(!s.corroborate(Some(Window {
            id: 7,
            app_id: Some("kitty".into()),
            pid: Some(315),
            is_focused: true
        })));
        // A query cannot promote any other window or overwrite the stream.
        assert_eq!(s.focused().unwrap().pid, Some(314));
    }
    #[test]
    fn ambiguous_focused_snapshot_is_rejected() {
        let mut s = FocusState::default();
        s.connected();
        assert!(!s.apply_line(r#"{"WindowsChanged":{"windows":[{"id":7,"app_id":"kitty","pid":314,"is_focused":true},{"id":9,"app_id":"kitty","pid":315,"is_focused":true}]}}"#));
        assert!(s.focused().is_none());
    }
}
