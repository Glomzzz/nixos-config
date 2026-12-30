import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    required property var audio
    required property var system
    property var targetScreen: null

    property bool osdVisible: false
    property bool shown: false
    property string osdMode: "volume" // "volume" | "brightness" | "mic"
    property real progress: 0.0

    readonly property bool micMuted: (root.audio !== null && root.audio.micMuted !== undefined)
        ? !!root.audio.micMuted
        : false

    readonly property int displayValue: {
        if (osdMode === "brightness")
            return system.brightnessPercent;
        if (osdMode === "mic")
            return micMuted ? 0 : 100;
        return audio.muted ? 0 : audio.volumePercent;
    }

    readonly property string displayIcon: {
        if (osdMode === "brightness")
            return "brightness";
        if (osdMode === "mic")
            return micMuted ? "mic-off" : "mic";
        if (audio.muted)
            return "volume-mute";
        if (audio.volumePercent < 35)
            return "volume-low";
        return "volume";
    }

    readonly property color accentColor: {
        if (osdMode === "brightness")
            return Theme.yellow;
        if (osdMode === "mic")
            return micMuted ? Theme.red : Theme.teal;
        return audio.muted ? Theme.overlay0 : Theme.blue;
    }

    readonly property color accentStartColor: {
        if (osdMode === "brightness")
            return Theme.peach;
        if (osdMode === "mic")
            return micMuted ? Theme.red : Theme.sky;
        return audio.muted ? Theme.overlay0 : Theme.sky;
    }

    readonly property string displayLabel: {
        if (osdMode === "mic")
            return micMuted ? "Off" : "On";
        if (osdMode === "volume" && audio.muted)
            return "Mute";
        return displayValue + "%";
    }

    function triggerIconPop() {
        if (osdVisible)
            iconPopAnim.restart();
    }

    function present(mode) {
        const wasHidden = !osdVisible;
        osdMode = mode;
        osdVisible = true;
        if (wasHidden) {
            exitAnim.stop();
            shown = true;
            enterAnim.from = progress;
            enterAnim.to = 1.0;
            enterAnim.restart();
        }
        iconPopAnim.restart();
        hideTimer.restart();
    }

    function showVolume() {
        present("volume");
    }

    function showBrightness() {
        system.refreshBrightness();
        present("brightness");
    }

    function showMic() {
        present("mic");
    }

    onDisplayValueChanged: triggerIconPop()
    onOsdModeChanged: triggerIconPop()
    onMicMutedChanged: {
        if (osdMode === "mic")
            triggerIconPop();
    }

    onOsdVisibleChanged: {
        if (!osdVisible) {
            enterAnim.stop();
            if (shown) {
                exitAnim.from = progress;
                exitAnim.to = 0.0;
                exitAnim.restart();
            } else {
                progress = 0.0;
            }
        }
    }

    NumberAnimation {
        id: enterAnim
        target: root
        property: "progress"
        from: 0.0
        to: 1.0
        duration: 165
        easing.type: Easing.OutQuint
    }

    NumberAnimation {
        id: exitAnim
        target: root
        property: "progress"
        from: 1.0
        to: 0.0
        duration: 110
        easing.type: Easing.InCubic
        onFinished: {
            if (!root.osdVisible)
                root.shown = false;
        }
    }

    screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: root.shown

    anchors {
        bottom: true
    }
    margins {
        bottom: Theme.barHeight + 14
    }
    implicitWidth: 260
    implicitHeight: 42
    exclusiveZone: -1
    color: "transparent"

    // Click-through overlay OSD
    mask: Region {}

    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        id: hideTimer
        interval: 1700
        repeat: false
        onTriggered: root.osdVisible = false
    }

    Connections {
        target: root.audio
        ignoreUnknownSignals: true
        function onVolumeActivity() {
            root.showVolume();
        }
        function onMicActivity() {
            root.showMic();
        }
    }

    // Exact sleek Style A rounded bar surface (matched by Niri layer-rule corner radius 12)
    Rectangle {
        id: pill
        anchors.fill: parent
        radius: Theme.popupRadius
        color: Theme.popupBg
        border.width: 1
        border.color: Theme.borderPopup
        opacity: 0.25 + 0.75 * root.progress
        clip: true

        // Crisp 1px top specular highlight
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Theme.popupRadius
            anchors.rightMargin: Theme.popupRadius
            height: 1
            color: Theme.specularTop
            opacity: root.progress
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 11
            opacity: root.progress

            transform: Translate {
                y: (1.0 - root.progress) * 8
            }

            Item {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20

                SvgIcon {
                    id: osdIcon
                    anchors.centerIn: parent
                    name: root.displayIcon
                    color: root.accentColor
                    size: 16

                    transform: Scale {
                        id: iconScale
                        origin.x: osdIcon.width / 2
                        origin.y: osdIcon.height / 2
                        xScale: 1.0
                        yScale: 1.0
                    }

                    SequentialAnimation {
                        id: iconPopAnim
                        ParallelAnimation {
                            NumberAnimation {
                                target: iconScale
                                property: "xScale"
                                to: 1.20
                                duration: Theme.animInstant
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: iconScale
                                property: "yScale"
                                to: 1.20
                                duration: Theme.animInstant
                                easing.type: Easing.OutCubic
                            }
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: iconScale
                                property: "xScale"
                                to: 1.0
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: iconScale
                                property: "yScale"
                                to: 1.0
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: Theme.trackBg
                clip: true

                Rectangle {
                    height: parent.height
                    width: Math.max(0, Math.min(parent.width, parent.width * (root.displayValue / 100.0)))
                    radius: 3
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: root.accentStartColor }
                        GradientStop { position: 1.0; color: root.accentColor }
                    }

                    Behavior on width {
                        SpringAnimation {
                            spring: Theme.springStiff
                            damping: 0.56
                            epsilon: 0.5
                        }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 36
                horizontalAlignment: Text.AlignRight
                text: root.displayLabel
                font.family: Theme.fontMono
                font.pixelSize: 12
                font.bold: true
                color: Theme.textBright
            }
        }
    }
}
