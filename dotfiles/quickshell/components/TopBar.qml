import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import ".."

Variants {
    id: root
    model: Quickshell.screens

    required property var niri
    required property var system
    required property var audio
    required property var media
    required property var notifications
    required property bool controlCenterOpen
    required property bool calendarOpen
    required property bool notificationsOpen
    required property bool monitorOpen

    signal toggleControlCenter(var screen)
    signal toggleCalendar(var screen)
    signal toggleNotifications(var screen)
    signal toggleMonitor(var screen)
    signal toggleLauncher(var screen)
    signal toggleClipboard(var screen)

    PanelWindow {
        id: barWin
        required property var modelData
        screen: modelData

        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Theme.barWindowHeight
        exclusiveZone: Theme.barExclusiveZone
        color: "transparent"

        WlrLayershell.namespace: "quickshell-bar"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        BackgroundEffect.blurRegion: Region {
            Region {
                item: leftIsland
                radius: Theme.barRadius
            }
            Region {
                item: centerIsland
                radius: Theme.barRadius
            }
            Region {
                item: rightIsland
                radius: Theme.barRadius
            }
        }

        property bool trayExpanded: false
        readonly property string outputName: modelData ? (modelData.name || "") : ""
        readonly property var outputWorkspaces: root.niri.workspacesForOutput(outputName)
        readonly property string activeTitle: root.niri.truncateTitle(root.niri.activeWindowTitleForOutput(outputName), 50)

        SystemClock {
            id: clock
            precision: SystemClock.Seconds
        }

        // Left floating glass island
        Rectangle {
            id: leftIsland
            anchors.left: parent.left
            anchors.leftMargin: Theme.barSideMargin
            anchors.top: parent.top
            anchors.topMargin: Theme.barTopMargin
            height: Theme.barIslandHeight
            width: leftRow.implicitWidth + 20
            radius: Theme.barRadius
            color: Theme.barBg
            border.width: 1
            border.color: Theme.borderGlass

            RowLayout {
                id: leftRow
                anchors.centerIn: parent
                spacing: 8

                // NixOS launcher button -> Spotlight Launcher
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 7
                    color: launcherMouse.containsMouse ? Theme.pillBg : "transparent"
                    scale: launcherMouse.pressed ? 0.92 : (launcherMouse.containsMouse ? 1.04 : 1.0)

                    Behavior on scale {
                        NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: Theme.animInstant }
                    }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "nixos"
                        color: Theme.blue
                        size: 18
                    }

                    MouseArea {
                        id: launcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleLauncher(barWin.modelData)
                    }
                }

                // Niri workspaces (per-output, sorted by idx)
                RowLayout {
                    spacing: 3

                    Repeater {
                        model: barWin.outputWorkspaces

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isFocused: !!modelData.is_focused
                            readonly property bool isActive: !!modelData.is_active
                            readonly property bool isUrgent: !!modelData.is_urgent
                            readonly property bool isEmpty: modelData.active_window_id === null || modelData.active_window_id === undefined

                            // Constant width prevents sibling pills, keyd badge, and window title from jittering on focus switch
                            Layout.preferredWidth: modelData.name ? Math.max(26, wsTxt.implicitWidth + 12) : 26
                            Layout.preferredHeight: 22
                            radius: 7
                            scale: wsMouse.pressed ? 0.93 : 1.0
                            color: {
                                if (isFocused)
                                    return Theme.blue;
                                if (wsMouse.containsMouse)
                                    return Theme.surface2;
                                if (isEmpty)
                                    return "transparent";
                                return Theme.pillBg;
                            }

                            Behavior on color {
                                ColorAnimation { duration: Theme.animInstant }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: wsTxt
                                anchors.centerIn: parent
                                text: modelData.name ? String(modelData.name) : String(modelData.idx)
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: {
                                    if (parent.isFocused)
                                        return Theme.base;
                                    if (parent.isUrgent)
                                        return Theme.red;
                                    if (parent.isActive)
                                        return Theme.blue;
                                    if (parent.isEmpty)
                                        return Theme.overlay0;
                                    return Theme.text;
                                }

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animInstant }
                                }
                            }

                            // Active-not-focused blue underline for secondary monitor
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 12
                                height: 2
                                radius: 1
                                color: Theme.blue
                                visible: parent.isActive && !parent.isFocused
                            }

                            MouseArea {
                                id: wsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.niri.focusWorkspace(modelData.idx)
                            }
                        }
                    }
                }

                // keyd toggled layer badge (NAV / SEL)
                Rectangle {
                    visible: root.system.keydLayerText !== ""
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: keydTxt.implicitWidth + 12
                    radius: 6
                    color: root.system.keydLayerText.includes("SEL")
                        ? Qt.rgba(249 / 255, 226 / 255, 175 / 255, 0.22)
                        : Theme.tileMauveBg
                    border.width: 1
                    border.color: root.system.keydLayerText.includes("SEL")
                        ? Qt.rgba(249 / 255, 226 / 255, 175 / 255, 0.45)
                        : Theme.borderMauve

                    Text {
                        id: keydTxt
                        anchors.centerIn: parent
                        text: root.system.keydLayerText
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        color: root.system.keydLayerText.includes("SEL") ? Theme.yellow : Theme.mauve
                    }
                }

                // Divider + active window title
                Rectangle {
                    visible: barWin.activeTitle !== ""
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Theme.divider
                }

                Text {
                    visible: barWin.activeTitle !== ""
                    text: barWin.activeTitle
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    color: Theme.subtext1
                    elide: Text.ElideRight
                    Layout.maximumWidth: 260
                }
            }
        }

        // Center floating glass island (clock + weather -> toggles CalendarPopup)
        Rectangle {
            id: centerIsland
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Theme.barTopMargin
            height: Theme.barIslandHeight
            width: centerRow.implicitWidth + 24
            radius: Theme.barRadius
            scale: centerMouse.pressed ? 0.96 : 1.0
            color: (centerMouse.containsMouse || root.calendarOpen) ? Theme.barBgHover : Theme.barBg
            border.width: 1
            border.color: root.calendarOpen ? Theme.borderBlue : Theme.borderGlass

            Behavior on color {
                ColorAnimation { duration: Theme.animInstant }
            }
            Behavior on border.color {
                ColorAnimation { duration: Theme.animInstant }
            }
            Behavior on scale {
                NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
            }

            RowLayout {
                id: centerRow
                anchors.centerIn: parent
                spacing: 9

                Text {
                    text: Qt.formatDateTime(clock.date, "HH:mm:ss")
                    font.family: Theme.fontMono
                    font.pixelSize: 14
                    font.bold: true
                    color: Theme.textBright
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Theme.divider
                }

                RowLayout {
                    spacing: 5

                    SvgIcon {
                        name: root.system.weatherAvailable ? root.system.weatherIcon : "cloud-off"
                        color: Theme.yellow
                        opacity: root.system.weatherAvailable ? 1.0 : 0.65
                        size: 15
                    }

                    Text {
                        text: root.system.weatherAvailable ? root.system.weatherTempText : "--°C"
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        color: root.system.weatherAvailable ? Theme.text : Theme.yellow
                        opacity: root.system.weatherAvailable ? 1.0 : 0.72
                    }

                    Text {
                        visible: root.system.weatherAvailable
                        text: "KL"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.subtext0
                    }
                }
            }

            MouseArea {
                id: centerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleCalendar(barWin.modelData)
            }
        }

        // Right floating glass island
        Rectangle {
            id: rightIsland
            anchors.right: parent.right
            anchors.rightMargin: Theme.barSideMargin
            anchors.top: parent.top
            anchors.topMargin: Theme.barTopMargin
            height: Theme.barIslandHeight
            width: rightRow.implicitWidth + 18
            radius: Theme.barRadius
            color: Theme.barBg
            border.width: 1
            border.color: (root.controlCenterOpen || root.monitorOpen || root.notificationsOpen) ? Theme.borderBlue : Theme.borderGlass

            Behavior on width {
                NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
            }
            Behavior on border.color {
                ColorAnimation { duration: Theme.animInstant }
            }

            RowLayout {
                id: rightRow
                anchors.centerIn: parent
                spacing: 8

                // Smooth animated horizontal clip-reveal tray drawer
                Item {
                    id: trayReveal
                    clip: true
                    readonly property real targetW: barWin.trayExpanded ? trayInner.implicitWidth : 0
                    Layout.preferredWidth: targetW
                    Layout.preferredHeight: 24
                    opacity: barWin.trayExpanded ? 1.0 : 0.0
                    visible: Layout.preferredWidth > 0.5 || barWin.trayExpanded

                    Behavior on Layout.preferredWidth {
                        NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: trayInner
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        // SystemTray SNI icons
                        Repeater {
                            model: SystemTray.items

                            delegate: Rectangle {
                                required property var modelData
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 6
                                color: trayItemMouse.containsMouse ? Theme.pillBg : "transparent"

                                IconImage {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    source: modelData.icon
                                    mipmap: true
                                }

                                MouseArea {
                                    id: trayItemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton || modelData.onlyMenu) {
                                            if (modelData.hasMenu) {
                                                const pt = mapToItem(null, 0, height + 6);
                                                modelData.display(barWin, Math.round(pt.x), Math.round(pt.y));
                                            } else {
                                                modelData.secondaryActivate();
                                            }
                                        } else {
                                            modelData.activate();
                                        }
                                    }
                                }
                            }
                        }

                        // Compact MPRIS playing chip with 3-bar mini equalizer
                        Rectangle {
                            visible: root.media.hasPlayer && root.media.isPlaying
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: Math.min(140, mprisTxt.implicitWidth + 30)
                            radius: 6
                            color: Theme.tileActiveBg

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 5

                                // Animated 3-bar mini equalizer
                                Row {
                                    spacing: 1.5
                                    Layout.alignment: Qt.AlignVCenter
                                    height: 10

                                    Repeater {
                                        model: [
                                            { minH: 3, maxH: 10, dur: 460 },
                                            { minH: 4, maxH: 9, dur: 380 },
                                            { minH: 2, maxH: 8, dur: 520 }
                                        ]

                                        delegate: Rectangle {
                                            required property var modelData
                                            width: 2
                                            radius: 1
                                            color: Theme.green
                                            anchors.bottom: parent.bottom
                                            height: modelData.maxH

                                            SequentialAnimation on height {
                                                running: root.media.isPlaying && barWin.trayExpanded
                                                loops: Animation.Infinite
                                                NumberAnimation {
                                                    to: modelData.minH
                                                    duration: modelData.dur
                                                    easing.type: Easing.InOutSine
                                                }
                                                NumberAnimation {
                                                    to: modelData.maxH
                                                    duration: modelData.dur
                                                    easing.type: Easing.InOutSine
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    id: mprisTxt
                                    Layout.fillWidth: true
                                    text: root.media.title
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    color: Theme.green
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.media.togglePlaying()
                            }
                        }

                        // Keyboard layout short indicator
                        Rectangle {
                            visible: root.niri.keyboardLayoutShort !== ""
                            Layout.preferredHeight: 20
                            Layout.preferredWidth: kbdTxt.implicitWidth + 10
                            radius: 5
                            color: Theme.tileBg

                            Text {
                                id: kbdTxt
                                anchors.centerIn: parent
                                text: root.niri.keyboardLayoutShort
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                color: Theme.subtext1
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.niri.switchLayout()
                            }
                        }

                        // Clipboard history button -> Quickshell ClipboardPopup
                        Rectangle {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 6
                            color: clipMouse.containsMouse ? Theme.pillBg : "transparent"
                            scale: clipMouse.pressed ? 0.90 : 1.0

                            Behavior on scale {
                                NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                            }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "clipboard"
                                color: Theme.subtext1
                                size: 13
                            }

                            MouseArea {
                                id: clipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleClipboard(barWin.modelData)
                            }
                        }
                    }
                }

                // Screenshare privacy indicator (always visible when active)
                Rectangle {
                    visible: root.niri.isScreensharing
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    radius: 6
                    color: Theme.dangerBg
                    border.width: 1
                    border.color: Theme.borderDanger

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "monitor-share"
                        color: Theme.red
                        size: 13
                    }
                }

                // Tray drawer toggle chip
                Rectangle {
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: drawerChipRow.implicitWidth + 12
                    radius: 7
                    scale: drawerMouse.pressed ? 0.92 : 1.0
                    color: (drawerMouse.containsMouse || barWin.trayExpanded) ? Theme.pillBg : Theme.tileBg

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: drawerChipRow
                        anchors.centerIn: parent
                        spacing: 4

                        SvgIcon {
                            name: "chevron-left"
                            color: Theme.subtext0
                            size: 12
                            rotation: barWin.trayExpanded ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuint }
                            }
                        }

                        Rectangle {
                            visible: SystemTray.items.values && SystemTray.items.values.length > 0 && !barWin.trayExpanded
                            width: 6
                            height: 6
                            radius: 3
                            color: Theme.blue
                        }

                        Text {
                            visible: SystemTray.items.values && SystemTray.items.values.length > 0 && !barWin.trayExpanded
                            text: String(SystemTray.items.values.length)
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.subtext1
                        }
                    }

                    MouseArea {
                        id: drawerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barWin.trayExpanded = !barWin.trayExpanded
                    }
                }

                // Combined clickable Sensor pill (Netspeed + CPU + Temp -> SystemMonitorPopup)
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: sensorRow.implicitWidth + 12
                    radius: 8
                    scale: sensorMouse.pressed ? 0.96 : 1.0
                    color: (sensorMouse.containsMouse || root.monitorOpen) ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: sensorRow
                        anchors.centerIn: parent
                        spacing: 8

                        // 2-line fixed-width monospaced netspeed
                        Item {
                            Layout.preferredWidth: 66
                            Layout.preferredHeight: 26

                            Column {
                                anchors.centerIn: parent
                                spacing: 0

                                Row {
                                    spacing: 3
                                    SvgIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "arrow-down"
                                        color: Theme.sky
                                        size: 9
                                    }
                                    Text {
                                        text: root.system.netDown
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: Theme.text
                                        width: 52
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                Row {
                                    spacing: 3
                                    SvgIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "arrow-up"
                                        color: Theme.mauve
                                        size: 9
                                    }
                                    Text {
                                        text: root.system.netUp
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: Theme.text
                                        width: 52
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: Theme.divider
                        }

                        // CPU usage
                        RowLayout {
                            spacing: 4
                            SvgIcon {
                                name: "cpu"
                                color: Theme.subtext0
                                size: 13
                            }
                            Text {
                                text: root.system.cpuPercent + "%"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: Theme.text
                                Layout.preferredWidth: 28
                            }
                        }

                        // Package temperature
                        RowLayout {
                            visible: root.system.hasTempSensor
                            spacing: 3
                            SvgIcon {
                                name: "temp"
                                color: root.system.cpuTempC >= 105 ? Theme.red : (root.system.cpuTempC >= 95 ? Theme.yellow : Theme.subtext0)
                                size: 13
                            }
                            Text {
                                text: root.system.cpuTempC + "°C"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: root.system.cpuTempC >= 105 ? Theme.red : (root.system.cpuTempC >= 95 ? Theme.yellow : Theme.text)
                            }
                        }
                    }

                    MouseArea {
                        id: sensorMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.system.openNetworkEditor();
                            else
                                root.toggleMonitor(barWin.modelData);
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Theme.divider
                }

                // Audio volume (scroll adjusts, left-click mutes, right-click opens pwvucontrol)
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: volRow.implicitWidth + 8
                    radius: 7
                    scale: volMouse.pressed ? 0.92 : 1.0
                    color: volMouse.containsMouse ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: volRow
                        anchors.centerIn: parent
                        spacing: 4

                        SvgIcon {
                            name: root.audio.muted ? "volume-mute" : (root.audio.volumePercent < 35 ? "volume-low" : "volume")
                            color: root.audio.muted ? Theme.overlay0 : Theme.blue
                            size: 14
                        }

                        Text {
                            text: root.audio.muted ? "M" : (root.audio.volumePercent + "%")
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: root.audio.muted ? Theme.overlay0 : Theme.text
                        }
                    }

                    MouseArea {
                        id: volMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.audio.openMixer();
                            else
                                root.audio.toggleMute();
                        }
                        onWheel: wheel => {
                            root.audio.adjustVolume(wheel.angleDelta.y > 0 ? 5 : -5);
                        }
                    }
                }

                // Bluetooth
                Rectangle {
                    visible: root.system.btAvailable
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: btRow.implicitWidth + 8
                    radius: 7
                    scale: btMouse.pressed ? 0.92 : 1.0
                    color: btMouse.containsMouse ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: btRow
                        anchors.centerIn: parent
                        spacing: 3

                        SvgIcon {
                            name: root.system.btEnabled ? "bluetooth" : "bluetooth-off"
                            color: root.system.btConnectedCount > 0 ? Theme.blue : (root.system.btEnabled ? Theme.subtext0 : Theme.overlay0)
                            size: 14
                        }

                        Text {
                            visible: root.system.btConnectedCount > 0
                            text: String(root.system.btConnectedCount)
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: true
                            color: Theme.blue
                        }
                    }

                    MouseArea {
                        id: btMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.system.openBluetoothManager()
                    }
                }

                // Notification bell (native Quickshell.Services.Notifications)
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: bellRow.implicitWidth + 10
                    radius: 7
                    scale: bellMouse.pressed ? 0.92 : 1.0
                    color: (bellMouse.containsMouse || root.notificationsOpen) ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: bellRow
                        anchors.centerIn: parent
                        spacing: 3

                        Item {
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.notifications.dnd ? "bell-off" : "bell"
                                color: root.notifications.dnd
                                    ? Theme.overlay0
                                    : (root.notifications.inhibited
                                        ? Theme.yellow
                                        : (root.notifications.hasUnread ? Theme.textBright : Theme.subtext0))
                                size: 14
                            }

                            Rectangle {
                                visible: root.notifications.hasUnread && !root.notifications.dnd
                                anchors.top: parent.top
                                anchors.right: parent.right
                                width: 6
                                height: 6
                                radius: 3
                                color: root.notifications.inhibited ? Theme.yellow : Theme.red
                                border.width: 1
                                border.color: Theme.mantle
                            }
                        }

                        Text {
                            visible: root.notifications.hasUnread && !root.notifications.dnd
                            text: String(root.notifications.unreadCount)
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
                            color: root.notifications.inhibited ? Theme.yellow : Theme.textBright
                        }
                    }

                    MouseArea {
                        id: bellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.notifications.toggleDnd();
                            else
                                root.toggleNotifications(barWin.modelData);
                        }
                    }
                }

                // Battery (laptop) or Power button (desktop) -> toggles Control Center
                Rectangle {
                    id: ccTrigger
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: ccRow.implicitWidth + 12
                    radius: 8
                    scale: ccMouse.pressed ? 0.92 : 1.0

                    property bool blinkAlt: false

                    Timer {
                        interval: 900
                        running: root.system.batteryCritical
                        repeat: true
                        onTriggered: ccTrigger.blinkAlt = !ccTrigger.blinkAlt
                    }

                    color: {
                        if (root.system.batteryCritical && ccTrigger.blinkAlt)
                            return Theme.red;
                        if (root.controlCenterOpen || ccMouse.containsMouse)
                            return root.system.hasBattery
                                ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.22)
                                : Theme.surface1;
                        if (root.system.hasBattery)
                            return Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.10);
                        return Theme.tileBg;
                    }

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: ccRow
                        anchors.centerIn: parent
                        spacing: 4

                        SvgIcon {
                            name: {
                                if (!root.system.hasBattery)
                                    return "power";
                                if (root.system.batteryCharging)
                                    return "battery-charging";
                                if (root.system.batteryCritical || root.system.batteryWarning)
                                    return "battery-low";
                                return "battery";
                            }
                            color: {
                                if (!root.system.hasBattery)
                                    return Theme.red;
                                if (root.system.batteryCritical && ccTrigger.blinkAlt)
                                    return Theme.crust;
                                if (root.system.batteryCritical)
                                    return Theme.red;
                                if (root.system.batteryWarning)
                                    return Theme.yellow;
                                return Theme.green;
                            }
                            size: 15
                        }

                        Text {
                            visible: root.system.hasBattery
                            text: root.system.batteryPercent + "%"
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: true
                            color: {
                                if (root.system.batteryCritical && ccTrigger.blinkAlt)
                                    return Theme.crust;
                                if (root.system.batteryCritical)
                                    return Theme.red;
                                if (root.system.batteryWarning)
                                    return Theme.yellow;
                                return Theme.green;
                            }
                        }
                    }

                    MouseArea {
                        id: ccMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleControlCenter(barWin.modelData)
                    }
                }
            }
        }
    }
}
