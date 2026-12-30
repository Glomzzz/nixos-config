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

    readonly property bool anyPopupOpen: controlCenterOpen
        || calendarOpen
        || notificationsOpen
        || monitorOpen
        || launcherOpen
        || clipboardOpen
    readonly property bool dimModalOpen: launcherOpen || clipboardOpen

    readonly property var focusedScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        const focusedName = niriService ? niriService.focusedOutputName : "";
        if (focusedName !== "") {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === focusedName)
                    return screens[i];
            }
        }
        return root.activeScreen || screens[0];
    }

    function resolveScreen(explicitScreen) {
        if (explicitScreen)
            return explicitScreen;
        return focusedScreen;
    }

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
        const target = resolveScreen(screen);
        const alreadyOpen = (name === "controlCenter" && controlCenterOpen)
            || (name === "calendar" && calendarOpen)
            || (name === "notifications" && notificationsOpen)
            || (name === "monitor" && monitorOpen)
            || (name === "launcher" && launcherOpen)
            || (name === "clipboard" && clipboardOpen)
            || (name === "power" && powerOpen);

        const sameScreen = (!target || activeScreen === target);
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
        screen: root.activeScreen || root.focusedScreen
        visible: root.anyPopupOpen

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: -1
        color: "transparent"

        WlrLayershell.namespace: "quickshell-backdrop"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(9 / 255, 11 / 255, 19 / 255, 0.38)
            opacity: root.dimModalOpen ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeAll()
        }
    }

    ControlCenter {
        open: root.controlCenterOpen
        targetScreen: root.activeScreen || root.focusedScreen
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
        targetScreen: root.activeScreen || root.focusedScreen
        system: systemService
        onRequestClose: root.calendarOpen = false
    }

    NotificationCenter {
        open: root.notificationsOpen
        targetScreen: root.activeScreen || root.focusedScreen
        notifications: notificationService
        onRequestClose: root.notificationsOpen = false
    }

    SystemMonitorPopup {
        open: root.monitorOpen
        targetScreen: root.activeScreen || root.focusedScreen
        system: systemService
        onRequestClose: root.monitorOpen = false
    }

    LauncherPopup {
        open: root.launcherOpen
        targetScreen: root.activeScreen || root.focusedScreen
        launcher: launcherService
        onRequestClose: root.launcherOpen = false
    }

    ClipboardPopup {
        open: root.clipboardOpen
        targetScreen: root.activeScreen || root.focusedScreen
        clipboard: clipboardService
        onRequestClose: root.clipboardOpen = false
    }

    PowerOverlay {
        open: root.powerOpen
        targetScreen: root.activeScreen || root.focusedScreen
        onRequestClose: root.powerOpen = false
    }

    NotificationPopups {
        notifications: notificationService
        centerOpen: root.notificationsOpen
        targetScreen: root.focusedScreen
        osdActive: osdPopup.shown
    }

    OsdPopup {
        id: osdPopup
        targetScreen: root.focusedScreen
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
            root.activeScreen = root.resolveScreen(null);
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
            root.activeScreen = root.resolveScreen(null);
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
            root.activeScreen = root.resolveScreen(null);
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
