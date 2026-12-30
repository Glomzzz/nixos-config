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
    property real slideOffsetY: 10
    property real startScale: 0.975
    property int popupAlign: Qt.AlignRight | Qt.AlignBottom
    property int cardWidth: 368
    property int cardHeight: 300
    property int topOffset: Theme.popupGap
    property int bottomOffset: Theme.barHeight + Theme.popupGap
    property int sideOffset: Theme.barSideMargin
    property bool dimBackdrop: false
    property real progress: 0.0
    property bool shown: false

    default property alias contentData: cardContainer.data

    signal requestClose()

    readonly property bool isTop: (popupAlign & Qt.AlignTop) !== 0
    readonly property bool isBottom: (popupAlign & Qt.AlignBottom) !== 0
    readonly property bool isLeft: (popupAlign & Qt.AlignLeft) !== 0
    readonly property bool isRight: (popupAlign & Qt.AlignRight) !== 0
    readonly property bool isCenteredV: (popupAlign & Qt.AlignVCenter) !== 0
    readonly property bool isCenteredH: (popupAlign & Qt.AlignHCenter) !== 0

    function playOpen() {
        exitAnim.stop();
        shown = true;
        enterAnim.from = progress;
        enterAnim.to = 1.0;
        enterAnim.restart();
        Qt.callLater(() => {
            if (root.open)
                cardContainer.forceActiveFocus();
        });
    }

    function playClose() {
        enterAnim.stop();
        if (!shown) {
            progress = 0.0;
            return;
        }
        exitAnim.from = progress;
        exitAnim.to = 0.0;
        exitAnim.restart();
    }

    onOpenChanged: {
        if (open)
            playOpen();
        else
            playClose();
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
        duration: 175
        easing.type: Easing.OutQuint
    }

    NumberAnimation {
        id: exitAnim
        target: root
        property: "progress"
        from: 1.0
        to: 0.0
        duration: 105
        easing.type: Easing.InCubic
        onFinished: {
            if (!root.open)
                root.shown = false;
        }
    }

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: root.shown

    implicitWidth: root.cardWidth
    implicitHeight: root.cardHeight

    anchors {
        top: root.isTop
        bottom: root.isBottom
        left: root.isLeft
        right: root.isRight
    }
    margins {
        top: root.isTop ? root.topOffset : 0
        bottom: root.isBottom ? root.bottomOffset : 0
        left: root.isLeft ? root.sideOffset : 0
        right: root.isRight ? root.sideOffset : 0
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
        border.color: Theme.borderPopup
        // Stay translucent-grounded during brief exit so hardware blur never shows an empty slab
        opacity: 0.25 + 0.75 * root.progress
        clip: true

        // Crisp 1px top specular highlight rim
        Rectangle {
            z: 2
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.blurRadius
            anchors.rightMargin: root.blurRadius
            height: 1
            color: Theme.specularTop
            opacity: root.progress
        }

        // FocusScope forwards focus to child TextInputs while bubbling Escape
        FocusScope {
            id: cardContainer
            anchors.fill: parent
            focus: root.open
            opacity: root.progress
            Keys.onEscapePressed: root.requestClose()

            transform: [
                Translate {
                    y: (1.0 - root.progress) * root.slideOffsetY
                },
                Scale {
                    origin.x: cardContainer.width * 0.5
                    origin.y: root.isBottom ? cardContainer.height : cardContainer.height * 0.5
                    xScale: root.startScale + (1.0 - root.startScale) * root.progress
                    yScale: root.startScale + (1.0 - root.startScale) * root.progress
                }
            ]
        }
    }
}
