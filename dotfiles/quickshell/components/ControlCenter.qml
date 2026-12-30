import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

AnimatedPopup {
    id: root

    required property var niri
    required property var system
    required property var audio
    required property var media
    required property var notifications

    signal toggleClipboard()
    signal toggleMonitor()
    signal togglePower()

    // In-place subpage ("", "bluetooth", "audio") avoids Wayland window resize jank
    property string activeSubpage: ""

    layerNamespace: "quickshell-popup"
    popupAlign: Qt.AlignRight | Qt.AlignBottom
    cardWidth: 368
    cardHeight: contentCol.implicitHeight + 26
    blurRadius: Theme.popupRadius

    onOpenChanged: {
        if (open) {
            activeSubpage = "";
            system.refreshNetwork();
            system.refreshInhibitStatus();
            system.refreshBrightness();
        } else {
            activeSubpage = "";
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: 13
        clip: true

        // Main Control Center View
        ColumnLayout {
            id: contentCol
            width: parent.width
            spacing: 9
            opacity: root.activeSubpage === "" ? 1.0 : 0.0
            enabled: root.activeSubpage === ""

            transform: Translate {
                x: root.activeSubpage === "" ? 0 : -18
                Behavior on x {
                    NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
            }

            // Header: Host badge + Lock + Close
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Theme.cardRadius
                    color: Theme.tileActiveBg
                    border.width: 1
                    border.color: Theme.borderBlue

                    SvgIcon {
                        anchors.centerIn: parent
                        name: root.system.hasBattery ? "laptop" : "desktop"
                        color: Theme.blue
                        size: 16
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: root.system.hostname
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.bold: true
                        color: Theme.textBright
                    }

                    Text {
                        text: root.system.hasBattery
                            ? ("NixOS · " + root.system.batteryPercent + "%" + (root.system.batteryCharging ? " · Charging" : (root.system.hasAsusProfile ? (" · " + root.system.powerProfile) : "")))
                            : "NixOS · AC Power"
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.subtext0
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 8
                    scale: hdrLockMouse.pressed ? 0.94 : 1.0
                    color: hdrLockMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "lock"
                        color: Theme.text
                        size: 13
                    }

                    MouseArea {
                        id: hdrLockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.requestClose();
                            Quickshell.execDetached(["lock-screen"]);
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 8
                    scale: hdrCloseMouse.pressed ? 0.94 : 1.0
                    color: hdrCloseMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "close"
                        color: Theme.subtext1
                        size: 13
                    }

                    MouseArea {
                        id: hdrCloseMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.requestClose()
                    }
                }
            }

            // 2x2 Quick Toggles
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 7
                columnSpacing: 7

                // Wi-Fi / Network
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: Theme.cardRadius
                    scale: netTileM.pressed ? 0.96 : 1.0
                    color: root.system.wifiConnected
                        ? Theme.tileActiveBg
                        : (netTileM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: root.system.wifiConnected ? Theme.borderBlue : Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: root.system.wifiConnected ? Theme.blue : Theme.cardBg

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.system.wifiConnected ? "wifi" : "wifi-off"
                                color: root.system.wifiConnected ? Theme.crust : Theme.subtext0
                                size: 14
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Network"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textBright
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.system.wifiLabel
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.subtext0
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: netTileM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.requestClose();
                            root.system.openNetworkEditor();
                        }
                    }
                }

                // Bluetooth (left toggles radio, right chevron opens Bluetooth subpage)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: Theme.cardRadius
                    scale: btTileM.pressed ? 0.96 : 1.0
                    color: root.system.btEnabled
                        ? Theme.tileActiveBg
                        : (btTileM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: root.system.btEnabled ? Theme.borderBlue : Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    MouseArea {
                        id: btTileM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.system.toggleBluetooth()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 4
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: root.system.btEnabled ? Theme.blue : Theme.cardBg

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.system.btEnabled ? "bluetooth" : "bluetooth-off"
                                color: root.system.btEnabled ? Theme.crust : Theme.subtext0
                                size: 14
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Bluetooth"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textBright
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.system.btAvailable ? root.system.btPrimaryName : "Unavailable"
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.subtext0
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            visible: root.system.btAvailable
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 34
                            radius: 6
                            color: btExpM.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent"

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "chevron-right"
                                color: Theme.subtext1
                                size: 12
                            }

                            MouseArea {
                                id: btExpM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activeSubpage = "bluetooth"
                            }
                        }
                    }
                }

                // Prevent Lock
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: Theme.cardRadius
                    scale: lockTileM.pressed ? 0.96 : 1.0
                    color: root.system.preventLockActive
                        ? Theme.tileActiveBg
                        : (lockTileM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: root.system.preventLockActive ? Theme.borderBlue : Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: root.system.preventLockActive ? Theme.blue : Theme.cardBg

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "coffee"
                                color: root.system.preventLockActive ? Theme.crust : Theme.subtext0
                                size: 14
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Prevent Lock"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textBright
                            }
                            Text {
                                text: root.system.preventLockActive ? "Awake" : "Idle active"
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.subtext0
                            }
                        }
                    }

                    MouseArea {
                        id: lockTileM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.system.togglePreventLock()
                    }
                }

                // Do Not Disturb
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: Theme.cardRadius
                    scale: dndTileM.pressed ? 0.96 : 1.0
                    color: root.notifications.dnd
                        ? Theme.tileMauveBg
                        : (dndTileM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: root.notifications.dnd ? Theme.borderMauve : Theme.borderInner

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: root.notifications.dnd ? Theme.mauve : Theme.cardBg

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.notifications.dnd ? "bell-off" : "bell"
                                color: root.notifications.dnd ? Theme.crust : Theme.subtext0
                                size: 14
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "DND"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textBright
                            }
                            Text {
                                text: root.notifications.dnd ? "Silenced" : (root.notifications.unreadCount > 0 ? root.notifications.unreadCount + " waiting" : "Alerts on")
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.subtext0
                            }
                        }
                    }

                    MouseArea {
                        id: dndTileM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notifications.toggleDnd()
                    }
                }
            }

            // Quick Tools Row: Screenshot, Clipboard, Monitor, Full-screen Power Overlay
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: "Shot", icon: "camera", action: "shot" },
                        { label: "Clip", icon: "clipboard", action: "clip" },
                        { label: "Monitor", icon: "activity", action: "mon" },
                        { label: "Power", icon: "power", action: "pwr" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isPwr: modelData.action === "pwr"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 33
                        radius: Theme.cardRadius
                        scale: qtM.pressed ? 0.94 : 1.0
                        color: isPwr
                            ? (qtM.containsMouse ? Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.20) : Theme.dangerBg)
                            : (qtM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                        border.width: 1
                        border.color: isPwr ? Theme.borderDanger : Theme.borderInner

                        Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 5
                            SvgIcon {
                                name: modelData.icon
                                color: parent.parent.isPwr ? Theme.red : Theme.subtext1
                                size: 13
                            }
                            Text {
                                text: modelData.label
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                color: parent.parent.isPwr ? Theme.red : Theme.text
                            }
                        }

                        MouseArea {
                            id: qtM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "shot") {
                                    root.requestClose();
                                    root.system.openScreenshot();
                                } else if (modelData.action === "clip") {
                                    root.toggleClipboard();
                                } else if (modelData.action === "mon") {
                                    root.toggleMonitor();
                                } else if (modelData.action === "pwr") {
                                    root.togglePower();
                                }
                            }
                        }
                    }
                }
            }

            // Asus Power Profile 3-segment switcher with sliding pill highlight
            ColumnLayout {
                visible: root.system.hasAsusProfile
                Layout.fillWidth: true
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Asus Power Profile"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.bold: true
                        color: Theme.subtext0
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.system.powerProfile
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.blue
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: Theme.cardRadius
                    color: Theme.cardBg
                    border.width: 1
                    border.color: Theme.borderInner

                    Item {
                        id: segInner
                        anchors.fill: parent
                        anchors.margins: 3

                        readonly property var profiles: ["Quiet", "Balanced", "Performance"]
                        readonly property int activeIdx: Math.max(0, profiles.indexOf(root.system.powerProfile))
                        readonly property real slotW: (width - 6) / 3

                        Rectangle {
                            x: segInner.activeIdx * (segInner.slotW + 3)
                            y: 0
                            width: segInner.slotW
                            height: parent.height
                            radius: Theme.pillRadius
                            color: Theme.blue

                            Behavior on x {
                                NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            spacing: 3

                            Repeater {
                                model: segInner.profiles

                                delegate: Item {
                                    required property string modelData
                                    required property int index
                                    readonly property bool active: root.system.powerProfile === modelData

                                    width: segInner.slotW
                                    height: parent.height

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Theme.pillRadius
                                        color: (!parent.active && segMouse.containsMouse) ? Theme.pillBg : "transparent"
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.bold: parent.active
                                        color: parent.active ? Theme.crust : Theme.subtext0

                                        Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                                    }

                                    MouseArea {
                                        id: segMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.system.setPowerProfile(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Volume + Mic + Audio Output subpage trigger + Brightness
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: slidersCol.implicitHeight + 20
                radius: Theme.cardRadius
                color: Theme.cardBg
                border.width: 1
                border.color: Theme.borderInner

                ColumnLayout {
                    id: slidersCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    // Volume row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        SvgIcon {
                            name: root.audio.muted ? "volume-mute" : (root.audio.volumePercent < 35 ? "volume-low" : "volume")
                            color: root.audio.muted ? Theme.overlay0 : Theme.blue
                            size: 15

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.audio.toggleMute()
                            }
                        }

                        Item {
                            id: volTrackArea
                            Layout.fillWidth: true
                            Layout.preferredHeight: 18
                            readonly property real ratio: Math.max(0, Math.min(1, root.audio.volumePercent / 100.0))

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 6
                                radius: 3
                                color: Theme.trackBg
                                clip: true

                                Rectangle {
                                    width: Math.max(0, Math.min(parent.width, parent.width * volTrackArea.ratio))
                                    height: parent.height
                                    radius: 3
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: root.audio.muted ? Theme.overlay0 : Theme.sky }
                                        GradientStop { position: 1.0; color: root.audio.muted ? Theme.overlay0 : Theme.blue }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * volTrackArea.ratio - width / 2))
                                width: 14
                                height: 14
                                radius: 7
                                color: Theme.textBright
                                border.width: 2
                                border.color: root.audio.muted ? Theme.overlay0 : Theme.blue
                                scale: volDrag.pressed ? 1.20 : (volDrag.containsMouse ? 1.12 : 1.0)

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                id: volDrag
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                function apply(mx) {
                                    const p = Math.max(0, Math.min(100, Math.round((mx / width) * 100)));
                                    root.audio.setVolume(p);
                                }
                                onPressed: mouse => apply(mouse.x)
                                onPositionChanged: mouse => { if (pressed) apply(mouse.x); }
                            }
                        }

                        Text {
                            Layout.preferredWidth: 32
                            horizontalAlignment: Text.AlignRight
                            text: root.audio.muted ? "Mute" : (root.audio.volumePercent + "%")
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: Theme.text
                        }

                        // Mic mute button
                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: Theme.pillRadius
                            scale: micM.pressed ? 0.90 : 1.0
                            color: root.audio.micMuted ? Theme.dangerBg : (micM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                            border.width: 1
                            border.color: root.audio.micMuted ? Theme.borderDanger : Theme.borderInner

                            Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: root.audio.micMuted ? "mic-off" : "mic"
                                color: root.audio.micMuted ? Theme.red : Theme.teal
                                size: 12
                            }

                            MouseArea {
                                id: micM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.audio.toggleMicMute()
                            }
                        }

                        // Audio output sink subpage button
                        Rectangle {
                            visible: root.audio.outputSinks.length > 0
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: Theme.pillRadius
                            color: sinkExpM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                            border.width: 1
                            border.color: Theme.borderInner

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "chevron-right"
                                color: Theme.subtext1
                                size: 12
                            }

                            MouseArea {
                                id: sinkExpM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activeSubpage = "audio"
                            }
                        }
                    }

                    // Brightness row (visible only when /sys/class/backlight exists)
                    RowLayout {
                        visible: root.system.hasBacklight
                        Layout.fillWidth: true
                        spacing: 8

                        SvgIcon {
                            name: "brightness"
                            color: Theme.yellow
                            size: 15
                        }

                        Item {
                            id: briTrackArea
                            Layout.fillWidth: true
                            Layout.preferredHeight: 18
                            readonly property real ratio: Math.max(0, Math.min(1, root.system.brightnessPercent / 100.0))

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 6
                                radius: 3
                                color: Theme.trackBg
                                clip: true

                                Rectangle {
                                    width: Math.max(0, Math.min(parent.width, parent.width * briTrackArea.ratio))
                                    height: parent.height
                                    radius: 3
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Theme.peach }
                                        GradientStop { position: 1.0; color: Theme.yellow }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * briTrackArea.ratio - width / 2))
                                width: 14
                                height: 14
                                radius: 7
                                color: Theme.textBright
                                border.width: 2
                                border.color: Theme.yellow
                                scale: briDrag.pressed ? 1.20 : (briDrag.containsMouse ? 1.12 : 1.0)

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                id: briDrag
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                function apply(mx) {
                                    const p = Math.max(1, Math.min(100, Math.round((mx / width) * 100)));
                                    root.system.setBrightness(p);
                                }
                                onPressed: mouse => apply(mouse.x)
                                onPositionChanged: mouse => { if (pressed) apply(mouse.x); }
                            }
                        }

                        Text {
                            Layout.preferredWidth: 32
                            horizontalAlignment: Text.AlignRight
                            text: root.system.brightnessPercent + "%"
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: Theme.text
                        }
                    }
                }
            }

            // MPRIS Media Card with atmospheric tint, seek bar & timestamps
            Rectangle {
                visible: root.media.hasPlayer
                Layout.fillWidth: true
                Layout.preferredHeight: mediaCol.implicitHeight + 18
                radius: Theme.cardRadius
                border.width: 1
                border.color: Theme.borderInner
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(35 / 255, 54 / 255, 88 / 255, 0.44) }
                    GradientStop { position: 1.0; color: Qt.rgba(20 / 255, 23 / 255, 38 / 255, 0.66) }
                }

                ColumnLayout {
                    id: mediaCol
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    // Player switcher pills (shown only when >1 player)
                    RowLayout {
                        visible: root.media.players.length > 1
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.media.players

                            delegate: Rectangle {
                                id: playerPill
                                required property var modelData
                                required property int index
                                readonly property bool active: !!(root && root.media && index === root.media.effectiveIndex)
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: pTxt.implicitWidth + 12
                                radius: 9
                                color: active ? Theme.blue : Theme.tileBg

                                Text {
                                    id: pTxt
                                    anchors.centerIn: parent
                                    text: (playerPill.modelData && playerPill.modelData.identity) || ("Player " + (playerPill.index + 1))
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: playerPill.active
                                    color: playerPill.active ? Theme.crust : Theme.subtext0
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root && root.media)
                                            root.media.selectPlayer(playerPill.index);
                                    }
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            radius: 8
                            color: Theme.surface0
                            border.width: 1
                            border.color: Theme.borderInner
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: root.media.artUrl
                                fillMode: Image.PreserveAspectCrop
                                visible: root.media.artUrl !== ""
                            }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "music"
                                color: Theme.blue
                                size: 20
                                visible: root.media.artUrl === ""
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: root.media.title
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textBright
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.media.artist
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.subtext0
                                elide: Text.ElideRight
                            }

                            // Seekable progress bar + elapsed/total timestamps
                            RowLayout {
                                visible: root.media.length > 0
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: root.media.formatTime(root.media.position)
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    color: Theme.subtext0
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 12

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        height: 3.5
                                        radius: 2
                                        color: Theme.trackBg
                                        clip: true

                                        Rectangle {
                                            width: parent.width * root.media.progress
                                            height: parent.height
                                            radius: 2
                                            color: Theme.blue
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: root.media.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: mouse => {
                                            if (root.media.canSeek) {
                                                const ratio = Math.max(0, Math.min(1, mouse.x / width));
                                                root.media.seek(ratio * root.media.length);
                                            }
                                        }
                                    }
                                }

                                Text {
                                    text: root.media.formatTime(root.media.length)
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    color: Theme.subtext0
                                }
                            }
                        }

                        RowLayout {
                            spacing: 3

                            Rectangle {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 6
                                color: prevM.containsMouse ? Theme.pillBg : "transparent"
                                SvgIcon { anchors.centerIn: parent; name: "prev"; color: Theme.text; size: 12 }
                                MouseArea {
                                    id: prevM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.media.previous()
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 7
                                color: Theme.tileActiveBg
                                border.width: 1
                                border.color: Theme.borderBlue
                                SvgIcon { anchors.centerIn: parent; name: root.media.isPlaying ? "pause" : "play"; color: Theme.blue; size: 12 }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.media.togglePlaying()
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 6
                                color: nextM.containsMouse ? Theme.pillBg : "transparent"
                                SvgIcon { anchors.centerIn: parent; name: "next"; color: Theme.text; size: 12 }
                                MouseArea {
                                    id: nextM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.media.next()
                                }
                            }
                        }
                    }
                }
            }
        }

        // In-place Bluetooth / Audio Output subpage (zero window resize!)
        ColumnLayout {
            id: subpageCol
            anchors.fill: parent
            spacing: 10
            opacity: root.activeSubpage !== "" ? 1.0 : 0.0
            visible: opacity > 0.01
            enabled: root.activeSubpage !== ""

            transform: Translate {
                x: root.activeSubpage !== "" ? 0 : 20
                Behavior on x {
                    NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuint }
                }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 8
                    color: backM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderInner
                    scale: backM.pressed ? 0.92 : 1.0

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "chevron-left"
                        color: Theme.text
                        size: 13
                    }

                    MouseArea {
                        id: backM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeSubpage = ""
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.activeSubpage === "bluetooth" ? "Bluetooth Devices" : "Audio Output"
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.textBright
                }

                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: extBtnTxt.implicitWidth + 14
                    radius: 7
                    color: extBtnM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderInner

                    Text {
                        id: extBtnTxt
                        anchors.centerIn: parent
                        text: root.activeSubpage === "bluetooth" ? "Manager" : "Mixer"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.blue
                    }

                    MouseArea {
                        id: extBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const target = root.activeSubpage;
                            root.requestClose();
                            if (target === "bluetooth")
                                root.system.openBluetoothManager();
                            else
                                root.audio.openMixer();
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.divider
            }

            // Bluetooth devices list
            ListView {
                visible: root.activeSubpage === "bluetooth"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.system.btDevices

                delegate: Rectangle {
                    id: btDevItem
                    required property var modelData
                    readonly property bool isConnected: !!(modelData && modelData.connected)
                    width: ListView.view ? ListView.view.width : 340
                    height: 38
                    radius: Theme.cardRadius
                    color: isConnected ? Theme.tileActiveBg : (btDevM.containsMouse ? Theme.tileHoverBg : Theme.cardBg)
                    border.width: 1
                    border.color: isConnected ? Theme.borderBlue : Theme.borderInner

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        SvgIcon {
                            name: "headphones"
                            color: btDevItem.isConnected ? Theme.blue : Theme.subtext0
                            size: 14
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (btDevItem.modelData && (btDevItem.modelData.name || btDevItem.modelData.deviceName)) || "Device"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.bold: btDevItem.isConnected
                            color: btDevItem.isConnected ? Theme.textBright : Theme.text
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: btDevItem.isConnected && !!(btDevItem.modelData && btDevItem.modelData.batteryAvailable)
                            text: btDevItem.modelData ? (Math.round(btDevItem.modelData.battery * 100) + "%") : ""
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.green
                        }

                        Text {
                            text: btDevItem.isConnected ? "Disconnect" : "Connect"
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: btDevItem.isConnected ? Theme.blue : Theme.subtext0
                        }
                    }

                    MouseArea {
                        id: btDevM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root && root.system && btDevItem.modelData)
                                root.system.toggleBluetoothDevice(btDevItem.modelData);
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.system.btDevices.length === 0
                    text: "No paired Bluetooth devices"
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    color: Theme.overlay0
                }
            }

            // PipeWire output sinks list
            ListView {
                visible: root.activeSubpage === "audio"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.audio.outputSinks

                delegate: Rectangle {
                    id: sinkItem
                    required property var modelData
                    readonly property bool isCur: !!(root && root.audio && modelData && root.audio.isDefaultSink(modelData))
                    width: ListView.view ? ListView.view.width : 340
                    height: 38
                    radius: Theme.cardRadius
                    color: isCur ? Theme.tileActiveBg : (skM.containsMouse ? Theme.tileHoverBg : Theme.cardBg)
                    border.width: 1
                    border.color: isCur ? Theme.borderBlue : Theme.borderInner

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        SvgIcon {
                            name: "speaker"
                            color: sinkItem.isCur ? Theme.blue : Theme.subtext0
                            size: 14
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (root && root.audio && sinkItem.modelData) ? root.audio.sinkDisplayName(sinkItem.modelData) : "Output"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.bold: sinkItem.isCur
                            color: sinkItem.isCur ? Theme.textBright : Theme.text
                            elide: Text.ElideRight
                        }

                        SvgIcon {
                            visible: sinkItem.isCur
                            name: "check"
                            color: Theme.blue
                            size: 13
                        }
                    }

                    MouseArea {
                        id: skM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root && root.audio && sinkItem.modelData)
                                root.audio.setDefaultSink(sinkItem.modelData);
                        }
                    }
                }
            }
        }
    }
}
