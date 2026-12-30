import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    property bool open: false
    property var targetScreen: null

    signal requestClose()

    property int selectedIndex: 0
    property real headerProgress: 0.0
    property bool shown: false

    NumberAnimation {
        id: headerEnterAnim
        target: root
        property: "headerProgress"
        from: 0.0
        to: 1.0
        duration: 210
        easing.type: Easing.OutQuint
    }

    NumberAnimation {
        id: headerExitAnim
        target: root
        property: "headerProgress"
        from: 1.0
        to: 0.0
        duration: 125
        easing.type: Easing.InCubic
        onFinished: {
            if (!root.open)
                root.shown = false;
        }
    }

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: root.shown

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    color: "transparent"

    WlrLayershell.namespace: "quickshell-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property var actions: [
        {
            key: "L",
            label: "Lock",
            icon: "lock",
            accent: Theme.blue,
            cmd: ["lock-screen"]
        },
        {
            key: "E",
            label: "Logout",
            icon: "logout",
            accent: Theme.mauve,
            cmd: ["niri", "msg", "action", "quit"]
        },
        {
            key: "S",
            label: "Suspend",
            icon: "suspend",
            accent: Theme.teal,
            cmd: ["systemctl", "suspend"]
        },
        {
            key: "H",
            label: "Hibernate",
            icon: "hibernate",
            accent: Theme.sky,
            cmd: ["systemctl", "hibernate"]
        },
        {
            key: "R",
            label: "Reboot",
            icon: "reboot",
            accent: Theme.peach,
            cmd: ["systemctl", "reboot"]
        },
        {
            key: "P",
            label: "Shutdown",
            icon: "power",
            accent: Theme.red,
            cmd: ["systemctl", "poweroff"]
        }
    ]

    function triggerAction(index) {
        if (index < 0 || index >= actions.length)
            return;
        const cmd = actions[index].cmd;
        root.requestClose();
        Quickshell.execDetached(cmd);
    }

    function triggerByKey(keyStr) {
        const upper = String(keyStr || "").toUpperCase();
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].key === upper) {
                selectedIndex = i;
                triggerAction(i);
                return true;
            }
        }
        return false;
    }

    onOpenChanged: {
        headerEnterAnim.stop();
        headerExitAnim.stop();
        if (open) {
            selectedIndex = 0;
            shown = true;
            headerEnterAnim.from = headerProgress;
            headerEnterAnim.to = 1.0;
            headerEnterAnim.start();
            Qt.callLater(() => keySurface.forceActiveFocus());
            focusTimer.restart();
        } else if (shown) {
            headerExitAnim.from = headerProgress;
            headerExitAnim.to = 0.0;
            headerExitAnim.start();
        } else {
            headerProgress = 0.0;
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (root.open)
                keySurface.forceActiveFocus();
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: root.shown
    }

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(9 / 255, 11 / 255, 19 / 255, 0.62)
        opacity: root.headerProgress

        MouseArea {
            anchors.fill: parent
            onClicked: root.requestClose()
        }
    }

    Item {
        id: keySurface
        anchors.fill: parent
        focus: root.open

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                root.requestClose();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                root.selectedIndex = (root.selectedIndex + root.actions.length - 1) % root.actions.length;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                root.selectedIndex = (root.selectedIndex + 1) % root.actions.length;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.triggerAction(root.selectedIndex);
                event.accepted = true;
                return;
            }
            if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
                if (root.triggerByKey(event.text)) {
                    event.accepted = true;
                    return;
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 26

            // Clock + Session heading
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                opacity: root.headerProgress
                transform: Translate {
                    y: (1.0 - root.headerProgress) * -12
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    font.family: Theme.fontMono
                    font.pixelSize: 52
                    font.weight: Font.DemiBold
                    color: Theme.textBright
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDate(clock.date, "dddd, d MMMM")
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        color: Theme.subtext1
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 4
                        radius: 2
                        color: Theme.overlay0
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Session"
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.bold: true
                        color: Theme.blue
                    }
                }
            }

            // 6 tactile action cards with staggered entrance & smooth exit
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14

                Repeater {
                    model: root.actions

                    delegate: Item {
                        id: cardWrap
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: root.selectedIndex === index
                        property real enterProgress: root.open ? 1.0 : 0.0
                        readonly property real effectiveProgress: root.open ? enterProgress : root.headerProgress

                        width: 122
                        height: 140

                        Connections {
                            target: root
                            function onOpenChanged() {
                                enterAnim.stop();
                                if (root.open) {
                                    cardWrap.enterProgress = 0.0;
                                    enterAnim.start();
                                }
                            }
                        }

                        Component.onCompleted: {
                            if (root.open) {
                                enterProgress = 0.0;
                                enterAnim.start();
                            }
                        }

                        SequentialAnimation {
                            id: enterAnim
                            PauseAnimation { duration: cardWrap.index * 24 }
                            NumberAnimation {
                                target: cardWrap
                                property: "enterProgress"
                                from: 0.0
                                to: 1.0
                                duration: 240
                                easing.type: Easing.OutQuint
                            }
                        }

                        opacity: effectiveProgress
                        transform: [
                            Translate {
                                y: (1.0 - cardWrap.effectiveProgress) * 20
                            },
                            Scale {
                                origin.x: cardWrap.width / 2
                                origin.y: cardWrap.height / 2
                                xScale: (0.92 + 0.08 * cardWrap.effectiveProgress) * cardRect.interactionScale
                                yScale: (0.92 + 0.08 * cardWrap.effectiveProgress) * cardRect.interactionScale
                            }
                        ]

                        Rectangle {
                            id: cardRect
                            anchors.fill: parent
                            radius: Theme.popupRadius
                            clip: true

                            property real interactionScale: cardMouse.pressed
                                ? 0.95
                                : ((cardWrap.isSelected || cardMouse.containsMouse) ? 1.04 : 1.0)

                            Behavior on interactionScale {
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }

                            color: (cardWrap.isSelected || cardMouse.containsMouse)
                                ? Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b, 0.18)
                                : Theme.popupBg
                            border.width: (cardWrap.isSelected || cardMouse.containsMouse) ? 1.5 : 1
                            border.color: (cardWrap.isSelected || cardMouse.containsMouse)
                                ? Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b, 0.72)
                                : Theme.borderPopup

                            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                            // 1px top specular highlight
                            Rectangle {
                                anchors.top: parent.top
                                anchors.topMargin: 1
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: Theme.popupRadius
                                anchors.rightMargin: Theme.popupRadius
                                height: 1
                                color: Theme.specularTop
                            }

                            // Keycap badge
                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 9
                                anchors.rightMargin: 9
                                width: 21
                                height: 21
                                radius: 5
                                color: (cardWrap.isSelected || cardMouse.containsMouse)
                                    ? Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b, 0.25)
                                    : Theme.tileBg
                                border.width: 1
                                border.color: (cardWrap.isSelected || cardMouse.containsMouse)
                                    ? Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b, 0.55)
                                    : Theme.borderInner

                                Text {
                                    anchors.centerIn: parent
                                    text: cardWrap.modelData.key
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: (cardWrap.isSelected || cardMouse.containsMouse)
                                        ? cardWrap.modelData.accent
                                        : Theme.subtext0
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: 6
                                spacing: 11

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 50
                                    height: 50
                                    radius: 12
                                    color: Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b,
                                        (cardWrap.isSelected || cardMouse.containsMouse) ? 0.28 : 0.14)
                                    border.width: 1
                                    border.color: Qt.rgba(cardWrap.modelData.accent.r, cardWrap.modelData.accent.g, cardWrap.modelData.accent.b,
                                        (cardWrap.isSelected || cardMouse.containsMouse) ? 0.55 : 0.28)

                                    SvgIcon {
                                        anchors.centerIn: parent
                                        name: cardWrap.modelData.icon
                                        color: cardWrap.modelData.accent
                                        size: 22
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: cardWrap.modelData.label
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    font.bold: cardWrap.isSelected || cardMouse.containsMouse
                                    color: (cardWrap.isSelected || cardMouse.containsMouse)
                                        ? Theme.textBright
                                        : Theme.text
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.selectedIndex = cardWrap.index
                                onClicked: (mouse) => {
                                    mouse.accepted = true;
                                    root.triggerAction(cardWrap.index);
                                }
                            }
                        }
                    }
                }
            }

            // Hint footer
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: root.headerProgress * 0.9
                text: "← → Select   ·   ↵ Confirm   ·   L/E/S/H/R/P Shortcut   ·   Esc Cancel"
                font.family: Theme.fontMono
                font.pixelSize: 11
                color: Theme.subtext0
            }
        }
    }
}
