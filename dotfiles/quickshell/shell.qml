import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "services"
import "components"

ShellRoot {
    id: root

    property bool controlCenterOpen: false
    property bool calendarOpen: false
    property bool notificationsOpen: false
    property bool monitorOpen: false
    property bool launcherOpen: false
    property bool clipboardOpen: false
    property bool powerOpen: false
    property var activeScreen: null

    function closeAllPopups() {
        controlCenterOpen = false;
        calendarOpen = false;
        notificationsOpen = false;
        monitorOpen = false;
        launcherOpen = false;
        clipboardOpen = false;
        powerOpen = false;
    }

    function closeAll() {
        closeAllPopups();
    }

    function openExclusive(name, screen) {
        const target = screen || activeScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        const alreadyOpen = (name === "controlCenter" && controlCenterOpen)
            || (name === "calendar" && calendarOpen)
            || (name === "notifications" && notificationsOpen)
            || (name === "monitor" && monitorOpen)
            || (name === "launcher" && launcherOpen)
            || (name === "clipboard" && clipboardOpen)
            || (name === "power" && powerOpen);

        const sameScreen = (!screen || activeScreen === screen);
        closeAllPopups();
        if (alreadyOpen && sameScreen)
            return;

        activeScreen = target;
        if (name === "controlCenter")
            controlCenterOpen = true;
        else if (name === "calendar")
            calendarOpen = true;
        else if (name === "notifications")
            notificationsOpen = true;
        else if (name === "monitor")
            monitorOpen = true;
        else if (name === "launcher")
            launcherOpen = true;
        else if (name === "clipboard")
            clipboardOpen = true;
        else if (name === "power")
            powerOpen = true;
    }

    NiriService {
        id: niriService
    }

    SystemService {
        id: systemService
    }

    AudioService {
        id: audioService
    }

    MediaService {
        id: mediaService
    }

    NotificationService {
        id: notificationService
        niri: niriService
        centerOpen: root.notificationsOpen
    }

    LauncherService {
        id: launcherService
    }

    ClipboardService {
        id: clipboardService
    }

    TopBar {
        niri: niriService
        system: systemService
        audio: audioService
        media: mediaService
        notifications: notificationService
        controlCenterOpen: root.controlCenterOpen
        calendarOpen: root.calendarOpen
        notificationsOpen: root.notificationsOpen
        monitorOpen: root.monitorOpen

        onToggleControlCenter: screen => root.openExclusive("controlCenter", screen)
        onToggleCalendar: screen => root.openExclusive("calendar", screen)
        onToggleNotifications: screen => root.openExclusive("notifications", screen)
        onToggleMonitor: screen => root.openExclusive("monitor", screen)
        onToggleLauncher: screen => root.openExclusive("launcher", screen)
        onToggleClipboard: screen => root.openExclusive("clipboard", screen)
    }

    // Single lightweight click-catcher for compact AnimatedPopup surfaces (no blur)
    PanelWindow {
        id: backdropCatcher
        screen: root.activeScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
        visible: root.controlCenterOpen || root.calendarOpen || root.notificationsOpen || root.monitorOpen || root.launcherOpen || root.clipboardOpen

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: -1
        color: (root.launcherOpen || root.clipboardOpen) ? Qt.rgba(11 / 255, 13 / 255, 23 / 255, 0.36) : "transparent"

        WlrLayershell.namespace: "quickshell-backdrop"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeAll()
        }
    }

    ControlCenter {
        open: root.controlCenterOpen
        targetScreen: root.activeScreen
        niri: niriService
        system: systemService
        audio: audioService
        media: mediaService
        notifications: notificationService
        onRequestClose: root.controlCenterOpen = false
        onToggleClipboard: root.openExclusive("clipboard", root.activeScreen)
        onToggleMonitor: root.openExclusive("monitor", root.activeScreen)
        onTogglePower: root.openExclusive("power", root.activeScreen)
    }

    CalendarPopup {
        open: root.calendarOpen
        targetScreen: root.activeScreen
        system: systemService
        onRequestClose: root.calendarOpen = false
    }

    NotificationCenter {
        open: root.notificationsOpen
        targetScreen: root.activeScreen
        notifications: notificationService
        onRequestClose: root.notificationsOpen = false
    }

    SystemMonitorPopup {
        open: root.monitorOpen
        targetScreen: root.activeScreen
        system: systemService
        onRequestClose: root.monitorOpen = false
    }

    LauncherPopup {
        open: root.launcherOpen
        targetScreen: root.activeScreen
        launcher: launcherService
        onRequestClose: root.launcherOpen = false
    }

    ClipboardPopup {
        open: root.clipboardOpen
        targetScreen: root.activeScreen
        clipboard: clipboardService
        onRequestClose: root.clipboardOpen = false
    }

    PowerOverlay {
        open: root.powerOpen
        targetScreen: root.activeScreen
        onRequestClose: root.powerOpen = false
    }

    NotificationPopups {
        notifications: notificationService
        centerOpen: root.notificationsOpen
    }

    OsdPopup {
        id: osdPopup
        audio: audioService
        system: systemService
    }

    IpcHandler {
        target: "osd"

        function showBrightness(): void {
            osdPopup.showBrightness();
        }

        function showVolume(): void {
            osdPopup.showVolume();
        }

        function showMic(): void {
            osdPopup.showMic();
        }
    }

    IpcHandler {
        target: "notifications"

        function toggle(): void {
            root.openExclusive("notifications", null);
        }

        function toggleDnd(): void {
            notificationService.toggleDnd();
        }

        function clearAll(): void {
            notificationService.clearAll();
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.openExclusive("launcher", null);
        }

        function open(): void {
            root.closeAllPopups();
            if (!root.activeScreen && Quickshell.screens.length > 0)
                root.activeScreen = Quickshell.screens[0];
            root.launcherOpen = true;
        }

        function close(): void {
            root.launcherOpen = false;
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.openExclusive("clipboard", null);
        }

        function open(): void {
            root.closeAllPopups();
            if (!root.activeScreen && Quickshell.screens.length > 0)
                root.activeScreen = Quickshell.screens[0];
            root.clipboardOpen = true;
        }

        function close(): void {
            root.clipboardOpen = false;
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            root.openExclusive("power", null);
        }

        function open(): void {
            root.closeAllPopups();
            if (!root.activeScreen && Quickshell.screens.length > 0)
                root.activeScreen = Quickshell.screens[0];
            root.powerOpen = true;
        }

        function close(): void {
            root.powerOpen = false;
        }
    }

    IpcHandler {
        target: "monitor"

        function toggle(): void {
            root.openExclusive("monitor", null);
        }
    }

    IpcHandler {
        target: "controlCenter"

        function toggle(): void {
            root.openExclusive("controlCenter", null);
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void {
            root.openExclusive("calendar", null);
        }
    }
}
