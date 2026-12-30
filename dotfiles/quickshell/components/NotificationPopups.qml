import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    required property var notifications
    required property bool centerOpen

    readonly property int cardWidth: 360
    readonly property int sidePad: 20

    property var entryMap: ({})
    property int gcRevision: 0

    function findRowIndex(id) {
        for (let i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).notifId === id)
                return i;
        }
        return -1;
    }

    function syncPopups() {
        const incoming = (root.notifications && root.notifications.popups) ? root.notifications.popups : [];
        const activeIds = {};
        const nextMap = Object.assign({}, entryMap);
        const now = Date.now();
        let mapDirty = false;

        for (let i = 0; i < incoming.length; i++) {
            const e = incoming[i];
            activeIds[e.id] = true;
            const prev = nextMap[e.id];

            const existingIdx = findRowIndex(e.id);
            if (existingIdx === -1) {
                nextMap[e.id] = e;
                mapDirty = true;
                toastModel.insert(Math.min(i, toastModel.count), {
                    notifId: e.id,
                    exiting: false,
                    exitAt: 0,
                    revision: 1,
                    dataTimestamp: e.timestamp
                });
            } else {
                const row = toastModel.get(existingIdx);
                if (row.exiting) {
                    toastModel.setProperty(existingIdx, "exiting", false);
                    toastModel.setProperty(existingIdx, "exitAt", 0);
                }
                const targetIdx = (existingIdx !== i && i < toastModel.count) ? i : existingIdx;
                if (targetIdx !== existingIdx)
                    toastModel.move(existingIdx, targetIdx, 1);
                const contentChanged = !prev
                    || prev.timestamp !== e.timestamp
                    || prev.summary !== e.summary
                    || prev.body !== e.body
                    || prev.timeoutMs !== e.timeoutMs
                    || prev.urgency !== e.urgency
                    || prev.otpCode !== e.otpCode
                    || prev.appName !== e.appName
                    || prev.appIcon !== e.appIcon
                    || prev.image !== e.image
                    || ((prev.actions ? prev.actions.length : 0) !== (e.actions ? e.actions.length : 0));
                if (contentChanged) {
                    nextMap[e.id] = e;
                    mapDirty = true;
                    toastModel.setProperty(targetIdx, "revision", row.revision + 1);
                    toastModel.setProperty(targetIdx, "dataTimestamp", e.timestamp);
                }
            }
        }

        // Mark removed popups as exiting so they animate out smoothly
        let hasExiting = false;
        for (let j = 0; j < toastModel.count; j++) {
            const item = toastModel.get(j);
            if (!activeIds[item.notifId]) {
                if (!item.exiting) {
                    toastModel.setProperty(j, "exiting", true);
                    toastModel.setProperty(j, "exitAt", now + Theme.animFast + 40);
                }
                hasExiting = true;
            }
        }

        if (mapDirty)
            entryMap = nextMap;
        if (hasExiting)
            gcTimer.restart();
    }

    function clearAllToasts() {
        toastModel.clear();
        entryMap = ({});
    }

    Connections {
        target: root.notifications
        function onPopupsChanged() {
            if (root.centerOpen) {
                root.clearAllToasts();
                return;
            }
            root.syncPopups();
        }
    }

    onCenterOpenChanged: {
        if (centerOpen)
            clearAllToasts();
        else
            syncPopups();
    }

    Component.onCompleted: {
        if (!centerOpen)
            syncPopups();
    }

    ListModel {
        id: toastModel
    }

    Timer {
        id: gcTimer
        interval: 40
        repeat: true
        onTriggered: {
            const now = Date.now();
            const nextMap = Object.assign({}, root.entryMap);
            let stillExiting = false;
            let removedAny = false;
            for (let i = toastModel.count - 1; i >= 0; i--) {
                const row = toastModel.get(i);
                if (row.exiting) {
                    if (now >= row.exitAt) {
                        delete nextMap[row.notifId];
                        toastModel.remove(i);
                        removedAny = true;
                    } else {
                        stillExiting = true;
                    }
                }
            }
            if (removedAny) {
                root.entryMap = nextMap;
                root.gcRevision += 1;
            }
            if (!stillExiting)
                stop();
        }
    }

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: toastModel.count > 0 && !centerOpen

    anchors {
        top: true
        right: true
    }
    margins {
        top: 52
        right: 12
    }
    implicitWidth: cardWidth + sidePad
    implicitHeight: screen ? Math.min(720, Math.max(360, screen.height - 96)) : 640
    exclusiveZone: -1
    color: "transparent"

    mask: Region {
        Region {
            item: stackCol
        }
    }

    WlrLayershell.namespace: "quickshell-notif"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Column {
        id: stackCol
        x: root.sidePad
        y: 4
        width: root.cardWidth
        spacing: 10

        move: Transition {
            NumberAnimation {
                properties: "y"
                duration: Theme.animNormal
                easing.type: Easing.OutQuint
            }
        }

        Repeater {
            model: toastModel

            delegate: Item {
                id: toastSlot
                required property int notifId
                required property bool exiting
                required property int revision
                required property double dataTimestamp

                readonly property var entry: {
                    const _rev = revision;
                    const _map = root.entryMap;
                    return _map[notifId] || null;
                }
                readonly property color accent: entry ? root.notifications.urgencyColor(entry.urgency) : Theme.blue
                readonly property string iconUrl: entry ? root.notifications.resolveIconSource(entry) : ""
                readonly property int timeoutMs: entry ? Number(entry.timeoutMs || 0) : 0
                readonly property bool isHovered: cardHover.hovered

                property bool entered: false
                property bool countdownResetting: false
                property real slideX: 40
                property real cardOpacity: 0.0

                function restartCountdown() {
                    countdownFill.progress = 1.0;
                    countdownResetting = true;
                    Qt.callLater(() => {
                        countdownResetting = false;
                    });
                }

                width: root.cardWidth
                height: entry ? (cardInner.implicitHeight + 22 + (timeoutMs > 0 ? 3 : 0)) : 0

                Component.onCompleted: {
                    entered = true;
                    slideX = 0;
                    cardOpacity = 1.0;
                }

                onIsHoveredChanged: {
                    if (countdownAnim.running) {
                        if (isHovered && !countdownAnim.paused)
                            countdownAnim.pause();
                        else if (!isHovered && countdownAnim.paused)
                            countdownAnim.resume();
                    }
                }

                onExitingChanged: {
                    if (exiting) {
                        cardOpacity = 0.0;
                    } else {
                        slideX = 0;
                        cardOpacity = 1.0;
                        if (timeoutMs > 0)
                            restartCountdown();
                    }
                }

                onDataTimestampChanged: {
                    if (entered && !exiting && timeoutMs > 0)
                        restartCountdown();
                }

                onTimeoutMsChanged: {
                    if (entered && !exiting && timeoutMs > 0)
                        restartCountdown();
                }

                Behavior on slideX {
                    enabled: !toastSlot.exiting
                    NumberAnimation {
                        duration: 190
                        easing.type: Easing.OutQuint
                    }
                }

                Behavior on cardOpacity {
                    NumberAnimation {
                        duration: toastSlot.exiting ? Theme.animFast : Theme.animFast
                        easing.type: toastSlot.exiting ? Easing.InCubic : Easing.OutCubic
                    }
                }

                // Exit slide animation (faster, no bounce on dismiss)
                NumberAnimation {
                    id: exitSlideAnim
                    target: toastSlot
                    property: "slideX"
                    to: 48
                    duration: Theme.animFast
                    easing.type: Easing.InCubic
                    running: toastSlot.exiting
                }

                Rectangle {
                    id: cardSurface
                    width: parent.width
                    height: parent.height
                    radius: Theme.popupRadius
                    color: Qt.rgba(17 / 255, 17 / 255, 27 / 255, 0.92)
                    border.width: 1
                    border.color: (toastSlot.entry && toastSlot.entry.urgency === 2)
                        ? Theme.borderDanger
                        : (toastSlot.isHovered ? Theme.borderStrong : Theme.borderGlass)
                    opacity: Math.max(0.0, Math.min(1.0, toastSlot.cardOpacity))
                    clip: true

                    Behavior on border.color {
                        ColorAnimation { duration: Theme.animInstant }
                    }

                    transform: Translate {
                        x: toastSlot.slideX
                    }

                    // Left urgency accent strip
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 3
                        color: toastSlot.accent
                    }

                    // Hover pauses both GPU countdown bar and service auto-expire timer
                    HoverHandler {
                        id: cardHover
                        onHoveredChanged: {
                            if (!toastSlot.exiting && toastSlot.entry)
                                root.notifications.setPopupHovered(toastSlot.notifId, hovered);
                        }
                    }

                    ColumnLayout {
                        id: cardInner
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 11
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 6

                        // App header row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 7
                                color: Theme.cardBg
                                border.width: 1
                                border.color: Theme.borderGlass
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: (toastSlot.entry && toastSlot.entry.image) ? 0 : 4
                                    source: toastSlot.iconUrl
                                    fillMode: (toastSlot.entry && toastSlot.entry.image) ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    visible: toastSlot.iconUrl !== "" && status !== Image.Error
                                    asynchronous: true
                                }

                                SvgIcon {
                                    anchors.centerIn: parent
                                    name: "bell"
                                    color: toastSlot.accent
                                    size: 13
                                    visible: toastSlot.iconUrl === ""
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: toastSlot.entry ? toastSlot.entry.appName : ""
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                font.bold: true
                                color: Theme.subtext1
                                elide: Text.ElideRight
                            }

                            Text {
                                text: toastSlot.entry ? root.notifications.relativeTime(toastSlot.entry.timestamp) : ""
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                color: Theme.overlay0
                            }

                            Rectangle {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 10
                                color: closeM.containsMouse ? Theme.surface1 : Theme.tileBg
                                scale: closeM.pressed ? 0.92 : 1.0

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }
                                Behavior on color {
                                    ColorAnimation { duration: Theme.animInstant }
                                }

                                SvgIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    color: Theme.subtext1
                                    size: 10
                                }

                                MouseArea {
                                    id: closeM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!toastSlot.exiting)
                                            root.notifications.dismiss(toastSlot.notifId);
                                    }
                                }
                            }
                        }

                        // Summary
                        Text {
                            visible: toastSlot.entry !== null && toastSlot.entry.summary !== ""
                            Layout.fillWidth: true
                            text: toastSlot.entry ? toastSlot.entry.summary : ""
                            textFormat: Text.PlainText
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.bold: true
                            color: Theme.textBright
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        // Body
                        Text {
                            visible: toastSlot.entry !== null && toastSlot.entry.body !== ""
                            Layout.fillWidth: true
                            text: toastSlot.entry ? toastSlot.entry.body : ""
                            textFormat: Text.PlainText
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.subtext1
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }

                        // Actions + optional OTP quick-copy pill
                        Flow {
                            visible: toastSlot.entry !== null
                                && (toastSlot.entry.otpCode !== "" || (toastSlot.entry.actions && toastSlot.entry.actions.length > 0))
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6

                            Rectangle {
                                visible: toastSlot.entry !== null && toastSlot.entry.otpCode !== ""
                                readonly property bool copied: root.notifications.copiedOtpId === toastSlot.notifId
                                height: 24
                                width: otpRow.implicitWidth + 16
                                radius: 7
                                color: copied ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.22) : Theme.tileActiveBg
                                border.width: 1
                                border.color: copied ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.45) : Theme.borderBlue
                                scale: otpM.pressed ? 0.95 : 1.0

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }

                                RowLayout {
                                    id: otpRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    SvgIcon {
                                        name: parent.parent.copied ? "check" : "copy"
                                        color: parent.parent.copied ? Theme.green : Theme.blue
                                        size: 11
                                    }
                                    Text {
                                        text: parent.parent.copied
                                            ? "Copied"
                                            : ("Copy " + (toastSlot.entry ? toastSlot.entry.otpCode : ""))
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: parent.parent.copied ? Theme.green : Theme.blue
                                    }
                                }

                                MouseArea {
                                    id: otpM
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (toastSlot.entry)
                                            root.notifications.copyOtp(toastSlot.notifId, toastSlot.entry.otpCode);
                                    }
                                }
                            }

                            Repeater {
                                model: toastSlot.entry ? toastSlot.entry.actions : []

                                delegate: Rectangle {
                                    required property var modelData
                                    height: 24
                                    width: actTxt.implicitWidth + 16
                                    radius: 7
                                    color: actM.containsMouse ? Theme.surface1 : Theme.tileBg
                                    border.width: 1
                                    border.color: Theme.borderGlass
                                    scale: actM.pressed ? 0.95 : 1.0

                                    Behavior on scale {
                                        NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on color {
                                        ColorAnimation { duration: Theme.animInstant }
                                    }

                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: modelData.text
                                        font.family: Theme.fontSans
                                        font.pixelSize: 10
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        id: actM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (toastSlot.entry)
                                                root.notifications.invokeAction(toastSlot.notifId, modelData.actionObj, toastSlot.entry.resident);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // GPU-driven smooth countdown bar (120-240Hz, pauses cleanly on hover)
                    Rectangle {
                        visible: toastSlot.timeoutMs > 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 3
                        color: Theme.trackBg

                        Rectangle {
                            id: countdownFill
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width
                            color: toastSlot.accent
                            opacity: toastSlot.isHovered ? 0.45 : 0.85

                            property real progress: 1.0

                            Behavior on opacity {
                                NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                            }

                            transform: Scale {
                                origin.x: 0
                                xScale: Math.max(0.0, Math.min(1.0, countdownFill.progress))
                            }

                            NumberAnimation {
                                id: countdownAnim
                                target: countdownFill
                                property: "progress"
                                from: 1.0
                                to: 0.0
                                duration: Math.max(100, toastSlot.timeoutMs)
                                easing.type: Easing.Linear
                                running: toastSlot.timeoutMs > 0 && toastSlot.entered && !toastSlot.exiting && !root.centerOpen && !toastSlot.countdownResetting
                                onRunningChanged: {
                                    if (running && toastSlot.isHovered)
                                        pause();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
