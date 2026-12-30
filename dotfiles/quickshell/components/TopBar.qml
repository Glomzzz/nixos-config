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
            bottom: true
            left: true
            right: true
        }
        implicitHeight: Theme.barHeight
        exclusiveZone: Theme.barExclusiveZone
        color: "transparent"

        WlrLayershell.namespace: "quickshell-bar"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        property bool trayExpanded: false
        readonly property string outputName: modelData ? (modelData.name || "") : ""
        readonly property var outputWorkspaces: root.niri.workspacesForOutput(outputName)
        readonly property string activeTitle: root.niri.truncateTitle(root.niri.activeWindowTitleForOutput(outputName), 52)
        readonly property int activeWsIndex: {
            let fallback = -1;
            for (let i = 0; i < outputWorkspaces.length; i++) {
                const ws = outputWorkspaces[i];
                if (ws && ws.is_focused)
                    return i;
                if (ws && ws.is_active && fallback === -1)
                    fallback = i;
            }
            return fallback;
        }
        readonly property bool activeWsFocused: activeWsIndex >= 0
            && activeWsIndex < outputWorkspaces.length
            && !!outputWorkspaces[activeWsIndex].is_focused

        // Minute precision avoids needless 1Hz full-bar redraws across every monitor.
        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }

        // Full-width flush bottom obsidian glass bar (Style A)
        Rectangle {
            id: barSurface
            anchors.fill: parent
            color: Theme.barBg

            // Crisp 1px top hairline border
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.borderGlass
            }

            // Subtle 1px inner specular top highlight
            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.specularTop
                opacity: 0.7
            }

            // Left section: Launcher + Sliding Workspaces + keyd badge + Window title
            RowLayout {
                id: leftRow
                anchors.left: parent.left
                anchors.leftMargin: Theme.barSideMargin
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // NixOS launcher button -> Spotlight Launcher
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Theme.pillRadius
                    color: launcherMouse.containsMouse ? Theme.pillBg : "transparent"
                    scale: launcherMouse.pressed ? 0.92 : 1.0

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
                        size: 16
                    }

                    MouseArea {
                        id: launcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleLauncher(barWin.modelData)
                    }
                }

                // Niri workspaces with smooth sliding active capsule (zero layout jitter)
                Rectangle {
                    visible: barWin.outputWorkspaces.length > 0
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: wsTrackRow.implicitWidth + 4
                    radius: 7
                    color: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.04)
                    border.width: 1
                    border.color: Theme.borderInner

                    Item {
                        anchors.fill: parent
                        anchors.margins: 2

                        // Sliding highlight capsule behind active workspace
                        Rectangle {
                            id: wsSlider
                            readonly property Item targetItem: (barWin.activeWsIndex >= 0 && barWin.activeWsIndex < wsRepeater.count)
                                ? wsRepeater.itemAt(barWin.activeWsIndex)
                                : null
                            visible: targetItem !== null
                            x: targetItem ? targetItem.x : 0
                            y: 0
                            width: targetItem ? targetItem.width : 24
                            height: parent.height
                            radius: 5
                            color: barWin.activeWsFocused ? Theme.blue : Theme.tileActiveBg
                            border.width: barWin.activeWsFocused ? 0 : 1
                            border.color: Theme.borderBlue

                            Behavior on x {
                                NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                            }
                            Behavior on width {
                                NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }
                        }

                        Row {
                            id: wsTrackRow
                            spacing: 2
                            height: parent.height

                            Repeater {
                                id: wsRepeater
                                model: barWin.outputWorkspaces

                                delegate: Item {
                                    required property var modelData
                                    readonly property bool isFocused: !!modelData.is_focused
                                    readonly property bool isActive: !!modelData.is_active
                                    readonly property bool isUrgent: !!modelData.is_urgent
                                    readonly property bool isEmpty: modelData.active_window_id === null || modelData.active_window_id === undefined

                                    width: modelData.name ? Math.max(24, wsTxt.implicitWidth + 12) : 24
                                    height: parent.height

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 5
                                        scale: wsMouse.pressed ? 0.92 : 1.0
                                        color: {
                                            if (parent.isFocused || parent.isActive)
                                                return "transparent";
                                            if (wsMouse.containsMouse)
                                                return Theme.pillBg;
                                            return "transparent";
                                        }

                                        Behavior on color {
                                            ColorAnimation { duration: Theme.animInstant }
                                        }
                                        Behavior on scale {
                                            NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                        }
                                    }

                                    Text {
                                        id: wsTxt
                                        anchors.centerIn: parent
                                        text: modelData.name ? String(modelData.name) : String(modelData.idx)
                                        font.family: Theme.fontMono
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: {
                                            if (parent.isFocused)
                                                return Theme.crust;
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
                    }
                }

                // keyd toggled layer badge (NAV / SEL)
                Rectangle {
                    visible: root.system.keydLayerText !== ""
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: keydTxt.implicitWidth + 10
                    radius: 5
                    color: root.system.keydLayerText.includes("SEL")
                        ? Qt.rgba(249 / 255, 226 / 255, 175 / 255, 0.20)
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
                    Layout.preferredHeight: 14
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

            // Center section: Clock (HH:mm) + Weather + Live Music Capsule
            RowLayout {
                id: centerCluster
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: clockWeatherRow.implicitWidth + 16
                    radius: Theme.pillRadius
                    scale: centerMouse.pressed ? 0.96 : 1.0
                    color: (centerMouse.containsMouse || root.calendarOpen) ? Theme.pillBg : "transparent"
                    border.width: root.calendarOpen ? 1 : 0
                    border.color: Theme.borderBlue

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: clockWeatherRow
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            font.bold: true
                            color: Theme.textBright
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 12
                            color: Theme.divider
                        }

                        RowLayout {
                            spacing: 4

                            SvgIcon {
                                name: root.system.weatherAvailable ? root.system.weatherIcon : "cloud-off"
                                color: Theme.yellow
                                opacity: root.system.weatherAvailable ? 0.95 : 0.60
                                size: 13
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

                // Live Music Capsule (directly visible on bar whenever a player is active)
                Rectangle {
                    id: musicPill
                    visible: root.media.hasPlayer && root.media.title !== ""
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: Math.min(186, musicRow.implicitWidth + 16)
                    radius: Theme.pillRadius
                    scale: musicMouse.pressed ? 0.96 : 1.0
                    color: root.media.isPlaying
                        ? (musicMouse.containsMouse ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.16) : Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.10))
                        : (musicMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: root.media.isPlaying
                        ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.26)
                        : Theme.borderInner

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: musicRow
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        // 3-bar mini equalizer (animates only while playing)
                        Row {
                            spacing: 1.5
                            Layout.alignment: Qt.AlignVCenter
                            height: 10

                            Repeater {
                                model: [
                                    { minH: 3, maxH: 10, restH: 4, dur: 460 },
                                    { minH: 4, maxH: 9, restH: 7, dur: 380 },
                                    { minH: 2, maxH: 8, restH: 3, dur: 520 }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    width: 2
                                    radius: 1
                                    color: root.media.isPlaying ? Theme.green : Theme.subtext0
                                    anchors.bottom: parent.bottom
                                    height: root.media.isPlaying ? modelData.maxH : modelData.restH

                                    SequentialAnimation on height {
                                        running: root.media.isPlaying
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
                            Layout.fillWidth: true
                            text: root.media.artist !== ""
                                ? (root.media.title + " · " + root.media.artist)
                                : root.media.title
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: root.media.isPlaying ? Theme.text : Theme.subtext0
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: musicMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.media.next();
                            else if (mouse.button === Qt.MiddleButton)
                                root.media.previous();
                            else
                                root.media.togglePlaying();
                        }
                    }
                }
            }

            // Right section: Tray Drawer + 2-line Netspeed + CPU/Temp + Audio/BT/Notif/Battery
            RowLayout {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: Theme.barSideMargin
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                // Smooth clip-reveal tray drawer (no competing outer bar width animation)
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
                        spacing: 5

                        // SystemTray SNI icons (context menu opens cleanly above bottom bar)
                        Repeater {
                            model: SystemTray.items

                            delegate: Rectangle {
                                required property var modelData
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 5
                                color: trayItemMouse.containsMouse ? Theme.pillBg : "transparent"

                                IconImage {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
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
                                                const pt = mapToItem(null, 0, -4);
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

                        // Clipboard history button
                        Rectangle {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 5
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
                    radius: 5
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
                    radius: Theme.pillRadius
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
                            size: 11
                            rotation: barWin.trayExpanded ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuint }
                            }
                        }

                        Rectangle {
                            visible: SystemTray.items.values && SystemTray.items.values.length > 0 && !barWin.trayExpanded
                            width: 5
                            height: 5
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

                // Clickable Sensor pill (2-line fixed-width Netspeed + fixed-width CPU & Temp -> SystemMonitorPopup)
                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: sensorRow.implicitWidth + 10
                    radius: Theme.pillRadius
                    scale: sensorMouse.pressed ? 0.96 : 1.0
                    color: (sensorMouse.containsMouse || root.monitorOpen) ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: sensorRow
                        anchors.centerIn: parent
                        spacing: 7

                        // 2-line stacked fixed-width monospaced netspeed (down on top, up on bottom)
                        Item {
                            Layout.preferredWidth: 64
                            Layout.preferredHeight: 24

                            Column {
                                anchors.centerIn: parent
                                spacing: -1

                                Row {
                                    spacing: 3
                                    SvgIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "arrow-down"
                                        color: Theme.sky
                                        size: 8
                                    }
                                    Text {
                                        text: root.system.netDown
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: Theme.text
                                        width: 51
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                Row {
                                    spacing: 3
                                    SvgIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "arrow-up"
                                        color: Theme.mauve
                                        size: 8
                                    }
                                    Text {
                                        text: root.system.netUp
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: Theme.subtext1
                                        width: 51
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: Theme.divider
                        }

                        // CPU usage (fixed width prevents horizontal shift)
                        RowLayout {
                            spacing: 3
                            SvgIcon {
                                name: "cpu"
                                color: Theme.subtext0
                                size: 12
                            }
                            Text {
                                text: root.system.cpuPercent + "%"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: Theme.text
                                Layout.preferredWidth: 28
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        // Package temperature (fixed width prevents horizontal shift)
                        RowLayout {
                            visible: root.system.hasTempSensor
                            spacing: 2
                            SvgIcon {
                                name: "temp"
                                color: root.system.cpuTempC >= 105 ? Theme.red : (root.system.cpuTempC >= 95 ? Theme.yellow : Theme.subtext0)
                                size: 12
                            }
                            Text {
                                text: root.system.cpuTempC + "°C"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: root.system.cpuTempC >= 105 ? Theme.red : (root.system.cpuTempC >= 95 ? Theme.yellow : Theme.text)
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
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
                    Layout.preferredHeight: 14
                    color: Theme.divider
                }

                // Audio volume (fixed-width text prevents bar jitter on 9%->10%->100%)
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: volRow.implicitWidth + 8
                    radius: Theme.pillRadius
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
                            color: root.audio.muted ? Theme.overlay0 : (volMouse.containsMouse ? Theme.blue : Theme.subtext1)
                            size: 13
                        }

                        Text {
                            text: root.audio.muted ? "M" : (root.audio.volumePercent + "%")
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: root.audio.muted ? Theme.overlay0 : Theme.text
                            Layout.preferredWidth: 30
                            horizontalAlignment: Text.AlignRight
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
                    radius: Theme.pillRadius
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
                            size: 13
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
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.system.openBluetoothManager();
                            else
                                root.toggleControlCenter(barWin.modelData);
                        }
                    }
                }

                // Notification bell
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: bellRow.implicitWidth + 8
                    radius: Theme.pillRadius
                    scale: bellMouse.pressed ? 0.92 : 1.0
                    color: (bellMouse.containsMouse || root.notificationsOpen) ? Theme.pillBg : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    RowLayout {
                        id: bellRow
                        anchors.centerIn: parent
                        spacing: 3

                        Item {
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.notifications.dnd ? "bell-off" : "bell"
                                color: root.notifications.dnd
                                    ? Theme.overlay0
                                    : (root.notifications.inhibited
                                        ? Theme.yellow
                                        : (root.notifications.hasUnread ? Theme.textBright : Theme.subtext1))
                                size: 13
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
                                border.color: Theme.crust
                            }
                        }

                        Text {
                            visible: root.notifications.hasUnread && !root.notifications.dnd
                            text: String(root.notifications.unreadCount)
                            font.family: Theme.fontMono
                            font.pixelSize: 11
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
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: ccRow.implicitWidth + 12
                    radius: Theme.pillRadius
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
                                : Theme.tileHoverBg;
                        if (root.system.hasBattery)
                            return Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.11);
                        return Theme.tileBg;
                    }
                    border.width: 1
                    border.color: {
                        if (root.controlCenterOpen)
                            return Theme.borderBlue;
                        if (root.system.hasBattery)
                            return Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.22);
                        return Theme.borderInner;
                    }

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animInstant } }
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
                            size: 14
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
