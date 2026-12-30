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

    property bool audioExpanded: false
    property bool btExpanded: false

    layerNamespace: "quickshell-popup"
    popupAlign: Qt.AlignRight | Qt.AlignTop
    cardWidth: 372
    cardHeight: contentCol.implicitHeight + 28
    blurRadius: Theme.popupRadius

    onOpenChanged: {
        if (open) {
            system.refreshNetwork();
            system.refreshInhibitStatus();
            system.refreshBrightness();
        } else {
            audioExpanded = false;
            btExpanded = false;
        }
    }

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: 14
        spacing: 11

        // Header: Host badge + Lock + Close
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 10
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
                        ? ("NixOS · " + root.system.batteryPercent + "%" + (root.system.batteryCharging ? " · Charging" : ""))
                        : "NixOS · AC Power"
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    color: Theme.subtext0
                }
            }

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 9
                scale: hdrLockMouse.pressed ? 0.94 : 1.0
                color: hdrLockMouse.containsMouse ? Theme.surface1 : Theme.tileBg
                border.width: 1
                border.color: Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                SvgIcon {
                    anchors.centerIn: parent
                    name: "lock"
                    color: Theme.text
                    size: 14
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
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 9
                scale: hdrCloseMouse.pressed ? 0.94 : 1.0
                color: hdrCloseMouse.containsMouse ? Theme.surface1 : Theme.tileBg
                border.width: 1
                border.color: Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                SvgIcon {
                    anchors.centerIn: parent
                    name: "close"
                    color: Theme.subtext1
                    size: 14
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
            rowSpacing: 8
            columnSpacing: 8

            // Wi-Fi / Network
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                radius: Theme.cardRadius
                scale: netTileM.pressed ? 0.96 : 1.0
                color: root.system.wifiConnected ? Theme.tileActiveBg : Theme.tileBg
                border.width: 1
                border.color: root.system.wifiConnected ? Theme.borderBlue : Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 9

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: root.system.wifiConnected ? Theme.blue : Theme.cardBg

                        SvgIcon {
                            anchors.centerIn: parent
                            name: root.system.wifiConnected ? "wifi" : "wifi-off"
                            color: root.system.wifiConnected ? Theme.crust : Theme.subtext0
                            size: 15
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
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.requestClose();
                        root.system.openNetworkEditor();
                    }
                }
            }

            // Bluetooth (left toggles radio, right chevron expands inline paired devices)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                radius: Theme.cardRadius
                scale: btTileM.pressed ? 0.96 : 1.0
                color: root.system.btEnabled ? Theme.tileActiveBg : Theme.tileBg
                border.width: 1
                border.color: (root.system.btEnabled || root.btExpanded) ? Theme.borderBlue : Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                MouseArea {
                    id: btTileM
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.system.toggleBluetooth()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 4
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: root.system.btEnabled ? Theme.blue : Theme.cardBg

                        SvgIcon {
                            anchors.centerIn: parent
                            name: root.system.btEnabled ? "bluetooth" : "bluetooth-off"
                            color: root.system.btEnabled ? Theme.crust : Theme.subtext0
                            size: 15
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
                        radius: 7
                        color: btExpM.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                        SvgIcon {
                            anchors.centerIn: parent
                            name: "chevron-right"
                            color: Theme.subtext1
                            size: 13
                            rotation: root.btExpanded ? 90 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuint }
                            }
                        }

                        MouseArea {
                            id: btExpM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.btExpanded = !root.btExpanded
                        }
                    }
                }
            }

            // Prevent Lock
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                radius: Theme.cardRadius
                scale: lockTileM.pressed ? 0.96 : 1.0
                color: root.system.preventLockActive ? Theme.tileActiveBg : Theme.tileBg
                border.width: 1
                border.color: root.system.preventLockActive ? Theme.borderBlue : Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 9

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: root.system.preventLockActive ? Theme.blue : Theme.cardBg

                        SvgIcon {
                            anchors.centerIn: parent
                            name: "coffee"
                            color: root.system.preventLockActive ? Theme.crust : Theme.subtext0
                            size: 15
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
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.system.togglePreventLock()
                }
            }

            // Do Not Disturb
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                radius: Theme.cardRadius
                scale: dndTileM.pressed ? 0.96 : 1.0
                color: root.notifications.dnd ? Theme.tileMauveBg : Theme.tileBg
                border.width: 1
                border.color: root.notifications.dnd ? Theme.borderMauve : Theme.borderGlass

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 9

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: root.notifications.dnd ? Theme.mauve : Theme.cardBg

                        SvgIcon {
                            anchors.centerIn: parent
                            name: root.notifications.dnd ? "bell-off" : "bell"
                            color: root.notifications.dnd ? Theme.crust : Theme.subtext0
                            size: 15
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
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.notifications.toggleDnd()
                }
            }
        }

        // Expandable inline Bluetooth paired devices list
        Rectangle {
            visible: root.btExpanded
            Layout.fillWidth: true
            clip: true
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderGlass
            Layout.preferredHeight: btListCol.implicitHeight + 16

            ColumnLayout {
                id: btListCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "BLUETOOTH DEVICES"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                        color: Theme.overlay0
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "Manager"
                        font.family: Theme.fontSans
                        font.pixelSize: 10
                        color: Theme.blue
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.requestClose();
                                root.system.openBluetoothManager();
                            }
                        }
                    }
                }

                Repeater {
                    model: root.system.btDevices

                    delegate: Rectangle {
                        id: btDevItem
                        required property var modelData
                        readonly property bool isConnected: !!(modelData && modelData.connected)
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        color: isConnected ? Theme.tileActiveBg : (btDevM.containsMouse ? Theme.surface0 : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 7

                            SvgIcon {
                                name: "headphones"
                                color: btDevItem.isConnected ? Theme.blue : Theme.subtext0
                                size: 13
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (btDevItem.modelData && (btDevItem.modelData.name || btDevItem.modelData.deviceName)) || "Device"
                                font.family: Theme.fontSans
                                font.pixelSize: 11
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
                                font.pixelSize: 9
                                color: btDevItem.isConnected ? Theme.blue : Theme.overlay0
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
                }

                Text {
                    visible: root.system.btDevices.length === 0
                    text: "No paired devices"
                    font.family: Theme.fontSans
                    font.pixelSize: 10
                    color: Theme.overlay0
                }
            }
        }

        // Quick Tools Row: Screenshot, Clipboard, Monitor, Power Overlay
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
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 10
                    scale: qtM.pressed ? 0.94 : 1.0
                    color: qtM.containsMouse ? Theme.surface1 : Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderGlass

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5
                        SvgIcon {
                            name: modelData.icon
                            color: modelData.action === "pwr" ? Theme.red : Theme.subtext1
                            size: 13
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: modelData.action === "pwr" ? Theme.red : Theme.text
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

        // Asus Power Profile 3-segment switcher (runtime detection)
        ColumnLayout {
            visible: root.system.hasAsusProfile
            Layout.fillWidth: true
            spacing: 6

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
                Layout.preferredHeight: 34
                radius: 10
                color: Theme.cardBg
                border.width: 1
                border.color: Theme.borderGlass

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 3

                    Repeater {
                        model: ["Quiet", "Balanced", "Performance"]

                        delegate: Rectangle {
                            required property string modelData
                            readonly property bool active: root.system.powerProfile === modelData

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            scale: segMouse.pressed ? 0.95 : 1.0
                            color: active ? Theme.blue : (segMouse.containsMouse ? Theme.surface0 : "transparent")

                            Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                            Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                font.bold: parent.active
                                color: parent.active ? Theme.crust : Theme.subtext0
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

        // Volume + Mic + Audio Output switcher + Brightness
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: slidersCol.implicitHeight + 20
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderGlass

            ColumnLayout {
                id: slidersCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                // Volume row + Mic mute + Output switcher chevron
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    SvgIcon {
                        name: root.audio.muted ? "volume-mute" : (root.audio.volumePercent < 35 ? "volume-low" : "volume")
                        color: root.audio.muted ? Theme.overlay0 : Theme.blue
                        size: 16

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

                            Rectangle {
                                width: Math.max(0, Math.min(parent.width, parent.width * volTrackArea.ratio))
                                height: parent.height
                                radius: 3
                                color: root.audio.muted ? Theme.overlay0 : Theme.blue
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
                        }

                        MouseArea {
                            anchors.fill: parent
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
                        Layout.preferredWidth: 34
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
                        radius: 7
                        scale: micM.pressed ? 0.90 : 1.0
                        color: root.audio.micMuted ? Theme.dangerBg : (micM.containsMouse ? Theme.surface0 : Theme.tileBg)
                        border.width: 1
                        border.color: root.audio.micMuted ? Theme.borderDanger : Theme.borderGlass

                        Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                        SvgIcon {
                            anchors.centerIn: parent
                            name: root.audio.micMuted ? "mic-off" : "mic"
                            color: root.audio.micMuted ? Theme.red : Theme.teal
                            size: 13
                        }

                        MouseArea {
                            id: micM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.audio.toggleMicMute()
                        }
                    }

                    // Output sink switcher toggle
                    Rectangle {
                        visible: root.audio.outputSinks.length > 0
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: 7
                        color: (root.audioExpanded || sinkExpM.containsMouse) ? Theme.surface0 : Theme.tileBg
                        border.width: 1
                        border.color: root.audioExpanded ? Theme.borderBlue : Theme.borderGlass

                        SvgIcon {
                            anchors.centerIn: parent
                            name: "chevron-right"
                            color: Theme.subtext1
                            size: 12
                            rotation: root.audioExpanded ? 90 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuint }
                            }
                        }

                        MouseArea {
                            id: sinkExpM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.audioExpanded = !root.audioExpanded
                        }
                    }
                }

                // Expandable inline audio output sink list
                ColumnLayout {
                    id: sinkListCol
                    visible: root.audioExpanded && root.audio.outputSinks.length > 0
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: root.audio.outputSinks

                        delegate: Rectangle {
                            id: sinkItem
                            required property var modelData
                            readonly property bool isCur: !!(root && root.audio && modelData && root.audio.isDefaultSink(modelData))
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 7
                            color: isCur ? Theme.tileActiveBg : (skM.containsMouse ? Theme.surface0 : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                SvgIcon {
                                    name: "speaker"
                                    color: sinkItem.isCur ? Theme.blue : Theme.subtext0
                                    size: 12
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: (root && root.audio && sinkItem.modelData) ? root.audio.sinkDisplayName(sinkItem.modelData) : "Output"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    color: sinkItem.isCur ? Theme.textBright : Theme.text
                                    elide: Text.ElideRight
                                }

                                SvgIcon {
                                    visible: sinkItem.isCur
                                    name: "check"
                                    color: Theme.blue
                                    size: 12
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

                // Brightness row (visible only when /sys/class/backlight exists)
                RowLayout {
                    visible: root.system.hasBacklight
                    Layout.fillWidth: true
                    spacing: 8

                    SvgIcon {
                        name: "brightness"
                        color: Theme.yellow
                        size: 16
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

                            Rectangle {
                                width: Math.max(0, Math.min(parent.width, parent.width * briTrackArea.ratio))
                                height: parent.height
                                radius: 3
                                color: Theme.yellow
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
                        }

                        MouseArea {
                            anchors.fill: parent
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
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: root.system.brightnessPercent + "%"
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.text
                    }
                }
            }
        }

        // MPRIS Media Card with seekable bar + player switcher pills
        Rectangle {
            visible: root.media.hasPlayer
            Layout.fillWidth: true
            Layout.preferredHeight: mediaCol.implicitHeight + 18
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderGlass

            ColumnLayout {
                id: mediaCol
                anchors.fill: parent
                anchors.margins: 9
                spacing: 7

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
                        radius: 9
                        color: Theme.surface0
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

                        // Seekable progress bar
                        Item {
                            visible: root.media.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 12

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 4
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
                    }

                    RowLayout {
                        spacing: 3

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 7
                            color: prevM.containsMouse ? Theme.surface0 : "transparent"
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
                            radius: 8
                            color: Theme.tileActiveBg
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
                            radius: 7
                            color: nextM.containsMouse ? Theme.surface0 : "transparent"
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

        // Footer Power Row (Lock -> lock-screen, Logout, Suspend, Hibernate, Reboot, Shutdown)
        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: [
                    { label: "Lock", icon: "lock", action: "lock", danger: false },
                    { label: "Logout", icon: "logout", action: "logout", danger: false },
                    { label: "Suspend", icon: "suspend", action: "suspend", danger: false },
                    { label: "Hibernate", icon: "hibernate", action: "hibernate", danger: false },
                    { label: "Reboot", icon: "reboot", action: "reboot", danger: false },
                    { label: "Shutdown", icon: "power", action: "shutdown", danger: true }
                ]

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    scale: pwrMouse.pressed ? 0.94 : 1.0
                    color: {
                        if (modelData.danger)
                            return pwrMouse.containsMouse ? Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.24) : Theme.dangerBg;
                        return pwrMouse.containsMouse ? Theme.surface1 : Theme.tileBg;
                    }
                    border.width: 1
                    border.color: modelData.danger ? Theme.borderDanger : Theme.borderGlass

                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 3

                        SvgIcon {
                            Layout.alignment: Qt.AlignHCenter
                            name: modelData.icon
                            color: modelData.danger ? Theme.red : Theme.subtext1
                            size: 14
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.label
                            font.family: Theme.fontSans
                            font.pixelSize: 9
                            color: modelData.danger ? Theme.red : Theme.subtext1
                        }
                    }

                    MouseArea {
                        id: pwrMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.requestClose();
                            if (modelData.action === "lock") {
                                Quickshell.execDetached(["lock-screen"]);
                            } else if (modelData.action === "logout") {
                                root.niri.quitSession();
                            } else if (modelData.action === "suspend") {
                                Quickshell.execDetached(["systemctl", "suspend"]);
                            } else if (modelData.action === "hibernate") {
                                Quickshell.execDetached(["systemctl", "hibernate"]);
                            } else if (modelData.action === "reboot") {
                                Quickshell.execDetached(["systemctl", "reboot"]);
                            } else if (modelData.action === "shutdown") {
                                Quickshell.execDetached(["systemctl", "poweroff"]);
                            }
                        }
                    }
                }
            }
        }
    }
}
