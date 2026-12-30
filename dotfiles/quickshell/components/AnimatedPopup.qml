import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    property bool open: false
    property var targetScreen: null
    property string layerNamespace: "quickshell-popup"
    property int layerLevel: WlrLayer.Overlay
    property int keyboardMode: WlrKeyboardFocus.OnDemand
    property int blurRadius: Theme.popupRadius
    property real slideOffsetY: -12
    property real startScale: 0.96
    property int popupAlign: Qt.AlignRight | Qt.AlignTop
    property int cardWidth: 368
    property int cardHeight: 300
    property int topOffset: Theme.barTopMargin + Theme.barIslandHeight + 10
    property int sideOffset: Theme.barSideMargin + 2
    property bool dimBackdrop: false
    property real progress: 0.0

    default property alias contentData: cardContainer.data

    signal requestClose()

    readonly property bool isCenteredV: (popupAlign & Qt.AlignVCenter) !== 0
    readonly property bool isCenteredH: (popupAlign & Qt.AlignHCenter) !== 0

    function playOpen() {
        enterAnim.restart();
        Qt.callLater(() => {
            if (root.open)
                cardContainer.forceActiveFocus();
        });
    }

    onOpenChanged: {
        if (open) {
            playOpen();
        } else {
            enterAnim.stop();
            progress = 0.0;
        }
    }

    Component.onCompleted: {
        if (open)
            playOpen();
    }

    NumberAnimation {
        id: enterAnim
        target: root
        property: "progress"
        from: 0.0
        to: 1.0
        duration: 180
        easing.type: Easing.OutQuint
    }

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: root.open

    implicitWidth: root.cardWidth
    implicitHeight: root.cardHeight

    anchors {
        top: !root.isCenteredV
        right: !root.isCenteredH && !root.isCenteredV
        bottom: false
        left: false
    }
    margins {
        top: !root.isCenteredV ? root.topOffset : 0
        right: (!root.isCenteredH && !root.isCenteredV) ? root.sideOffset : 0
    }

    exclusiveZone: -1
    color: "transparent"

    WlrLayershell.namespace: root.layerNamespace
    WlrLayershell.layer: root.layerLevel
    WlrLayershell.keyboardFocus: root.open ? root.keyboardMode : WlrKeyboardFocus.None

    // Exact card-sized surface; Niri layer-rule handles crisp rounded hardware blur
    Rectangle {
        id: cardFrame
        anchors.fill: parent
        radius: root.blurRadius
        color: Theme.popupBg
        border.width: 1
        border.color: Theme.borderGlass
        clip: true

        // FocusScope forwards focus to child TextInputs while bubbling Escape
        FocusScope {
            id: cardContainer
            anchors.fill: parent
            focus: root.open
            opacity: root.progress
            Keys.onEscapePressed: root.requestClose()

            transform: Translate {
                y: (1.0 - root.progress) * root.slideOffsetY
            }
        }
    }
}
