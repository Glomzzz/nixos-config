import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    required property var audio
    required property var system

    property bool osdVisible: false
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

    function showVolume() {
        const wasHidden = !osdVisible;
        osdMode = "volume";
        osdVisible = true;
        if (wasHidden)
            contentEnterAnim.restart();
        iconPopAnim.restart();
        hideTimer.restart();
    }

    function showBrightness() {
        const wasHidden = !osdVisible;
        system.refreshBrightness();
        osdMode = "brightness";
        osdVisible = true;
        if (wasHidden)
            contentEnterAnim.restart();
        iconPopAnim.restart();
        hideTimer.restart();
    }

    function showMic() {
        const wasHidden = !osdVisible;
        osdMode = "mic";
        osdVisible = true;
        if (wasHidden)
            contentEnterAnim.restart();
        iconPopAnim.restart();
        hideTimer.restart();
    }

    onDisplayValueChanged: triggerIconPop()
    onOsdModeChanged: triggerIconPop()
    onMicMutedChanged: {
        if (osdMode === "mic")
            triggerIconPop();
    }

    onOsdVisibleChanged: {
        if (!osdVisible) {
            contentEnterAnim.stop();
            progress = 0.0;
        }
    }

    NumberAnimation {
        id: contentEnterAnim
        target: root
        property: "progress"
        from: 0.0
        to: 1.0
        duration: Theme.animNormal
        easing.type: Easing.OutQuint
    }

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: root.osdVisible

    anchors {
        bottom: true
    }
    margins {
        bottom: 42
    }
    implicitWidth: 256
    implicitHeight: 48
    exclusiveZone: -1
    color: "transparent"

    // Click-through overlay OSD
    mask: Region {}

    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        id: hideTimer
        interval: 1800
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

    // Exact pill surface; Niri layer-rule handles rounded hardware blur
    Rectangle {
        id: pill
        anchors.fill: parent
        radius: 24
        color: Theme.popupBg
        border.width: 1
        border.color: Theme.borderGlass
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12
            opacity: root.progress

            transform: Translate {
                y: (1.0 - root.progress) * 10
            }

            Item {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20

                SvgIcon {
                    id: osdIcon
                    anchors.centerIn: parent
                    name: root.displayIcon
                    color: root.accentColor
                    size: 18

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
                                to: 1.24
                                duration: Theme.animInstant
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: iconScale
                                property: "yScale"
                                to: 1.24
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
                                easing.type: Easing.OutBack
                            }
                            NumberAnimation {
                                target: iconScale
                                property: "yScale"
                                to: 1.0
                                duration: Theme.animFast
                                easing.type: Easing.OutBack
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 7
                radius: 4
                color: Theme.trackBg
                clip: true

                Rectangle {
                    height: parent.height
                    width: Math.max(0, Math.min(parent.width, parent.width * (root.displayValue / 100.0)))
                    radius: 4
                    color: root.accentColor

                    Behavior on width {
                        SpringAnimation {
                            spring: Theme.springStiff
                            damping: 0.55
                            epsilon: 0.5
                        }
                    }

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 38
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
