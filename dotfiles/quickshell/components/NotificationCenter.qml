import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import ".."

AnimatedPopup {
    id: centerRoot

    required property var notifications

    property var histEntryMap: ({})

    function findHistIndex(id) {
        for (let i = 0; i < histModel.count; i++) {
            if (histModel.get(i).notifId === id)
                return i;
        }
        return -1;
    }

    function syncHistory() {
        const incoming = (centerRoot.notifications && centerRoot.notifications.history)
            ? centerRoot.notifications.history
            : [];
        const activeIds = {};
        const nextMap = Object.assign({}, histEntryMap);
        let mapDirty = false;

        for (let i = 0; i < incoming.length; i++)
            activeIds[incoming[i].id] = true;

        for (let j = histModel.count - 1; j >= 0; j--) {
            const id = histModel.get(j).notifId;
            if (!activeIds[id]) {
                delete nextMap[id];
                histModel.remove(j);
                mapDirty = true;
            }
        }

        for (let i = 0; i < incoming.length; i++) {
            const e = incoming[i];
            const prev = nextMap[e.id];
            const existingIdx = findHistIndex(e.id);
            if (existingIdx === -1) {
                nextMap[e.id] = e;
                mapDirty = true;
                histModel.insert(Math.min(i, histModel.count), {
                    notifId: e.id,
                    revision: 1
                });
            } else {
                const targetIdx = (existingIdx !== i && i < histModel.count) ? i : existingIdx;
                if (targetIdx !== existingIdx)
                    histModel.move(existingIdx, targetIdx, 1);
                const contentChanged = !prev
                    || prev.timestamp !== e.timestamp
                    || prev.summary !== e.summary
                    || prev.body !== e.body
                    || prev.urgency !== e.urgency
                    || prev.otpCode !== e.otpCode
                    || prev.appName !== e.appName
                    || prev.appIcon !== e.appIcon
                    || prev.image !== e.image
                    || ((prev.actions ? prev.actions.length : 0) !== (e.actions ? e.actions.length : 0));
                if (contentChanged) {
                    nextMap[e.id] = e;
                    mapDirty = true;
                    const row = histModel.get(targetIdx);
                    histModel.setProperty(targetIdx, "revision", row.revision + 1);
                }
            }
        }

        if (mapDirty)
            histEntryMap = nextMap;
    }

    ListModel {
        id: histModel
    }

    Connections {
        target: centerRoot.notifications
        function onHistoryChanged() {
            centerRoot.syncHistory();
        }
    }

    Component.onCompleted: syncHistory()

    layerNamespace: "quickshell-popup"
    layerLevel: WlrLayer.Overlay
    keyboardMode: WlrKeyboardFocus.OnDemand
    popupAlign: Qt.AlignRight | Qt.AlignBottom
    cardWidth: 376
    cardHeight: (notifications && notifications.hasUnread)
        ? Math.min(500, Math.max(290, 128 + notifications.unreadCount * 114))
        : 240

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 13
        spacing: 10

        // Header: title + unread badge + Clear All + close
        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Notifications"
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.bold: true
                color: Theme.textBright
            }

            Rectangle {
                visible: centerRoot.notifications.hasUnread
                Layout.preferredHeight: 19
                Layout.preferredWidth: Math.max(22, badgeTxt.implicitWidth + 10)
                radius: Theme.pillRadius
                color: Theme.tileActiveBg
                border.width: 1
                border.color: Theme.borderBlue

                Text {
                    id: badgeTxt
                    anchors.centerIn: parent
                    text: String(centerRoot.notifications.unreadCount)
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.blue
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: centerRoot.notifications.hasUnread
                Layout.preferredHeight: 26
                Layout.preferredWidth: clearRow.implicitWidth + 14
                radius: 7
                color: clrM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                border.width: 1
                border.color: Theme.borderInner
                scale: clrM.pressed ? 0.96 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: Theme.animInstant }
                }

                RowLayout {
                    id: clearRow
                    anchors.centerIn: parent
                    spacing: 5
                    SvgIcon {
                        name: "trash"
                        color: Theme.subtext1
                        size: 12
                    }
                    Text {
                        text: "Clear All"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.text
                    }
                }

                MouseArea {
                    id: clrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: centerRoot.notifications.clearAll()
                }
            }

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 7
                color: closeHdrM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                border.width: 1
                border.color: Theme.borderInner
                scale: closeHdrM.pressed ? 0.94 : 1.0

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
                    size: 13
                }

                MouseArea {
                    id: closeHdrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: centerRoot.requestClose()
                }
            }
        }

        // DND toggle row
        Rectangle {
            id: dndRow
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            radius: Theme.cardRadius
            color: centerRoot.notifications.dnd ? Theme.tileMauveBg : Theme.cardBg
            border.width: 1
            border.color: centerRoot.notifications.dnd ? Theme.borderMauve : (dndM.containsMouse ? Theme.borderStrong : Theme.borderInner)
            scale: dndM.pressed ? 0.98 : 1.0

            Behavior on scale {
                NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }
            Behavior on border.color {
                ColorAnimation { duration: Theme.animFast }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 11
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 8
                    color: centerRoot.notifications.dnd ? Theme.mauve : Theme.tileBg

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: centerRoot.notifications.dnd ? "bell-off" : "bell"
                        color: centerRoot.notifications.dnd ? Theme.crust : Theme.subtext0
                        size: 14
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        text: "Do Not Disturb"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.textBright
                    }
                    Text {
                        text: centerRoot.notifications.dnd
                            ? "Popups silenced"
                            : (centerRoot.notifications.inhibited ? "Paused while screen sharing" : "Alerts on")
                        font.family: Theme.fontSans
                        font.pixelSize: 10
                        color: centerRoot.notifications.inhibited ? Theme.yellow : Theme.subtext0
                    }
                }

                // Spring-animated pill switch
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 20
                    radius: 10
                    color: centerRoot.notifications.dnd ? Theme.mauve : Theme.surface1

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        y: 3
                        x: centerRoot.notifications.dnd ? 19 : 3
                        color: centerRoot.notifications.dnd ? Theme.crust : Theme.text

                        Behavior on x {
                            SpringAnimation {
                                spring: Theme.springStiff
                                damping: 0.44
                                epsilon: 0.1
                            }
                        }

                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }
                    }
                }
            }

            MouseArea {
                id: dndM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: centerRoot.notifications.toggleDnd()
            }
        }

        // History list or calm empty state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Column {
                visible: !centerRoot.notifications.hasUnread
                anchors.centerIn: parent
                spacing: 7

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40
                    height: 40
                    radius: 10
                    color: Theme.cardBg
                    border.width: 1
                    border.color: Theme.borderInner

                    SvgIcon {
                        anchors.centerIn: parent
                        name: centerRoot.notifications.dnd ? "bell-off" : "bell"
                        color: Theme.overlay0
                        size: 18
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No Notifications"
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.bold: true
                    color: Theme.subtext1
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: centerRoot.notifications.dnd ? "Do Not Disturb is enabled" : "You're all caught up"
                    font.family: Theme.fontSans
                    font.pixelSize: 10
                    color: Theme.overlay0
                }
            }

            ListView {
                id: histList
                visible: centerRoot.notifications && centerRoot.notifications.hasUnread
                anchors.fill: parent
                spacing: 7
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 3200
                cacheBuffer: 240
                model: histModel

                displaced: Transition {
                    NumberAnimation {
                        properties: "y"
                        duration: Theme.animFast
                        easing.type: Easing.OutQuint
                    }
                }

                remove: Transition {
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Theme.animInstant
                        easing.type: Easing.InCubic
                    }
                }

                delegate: Rectangle {
                    id: histCard
                    required property int notifId
                    required property int revision
                    readonly property var svc: centerRoot ? centerRoot.notifications : null
                    readonly property var entry: {
                        const _r = revision;
                        return (centerRoot && centerRoot.histEntryMap)
                            ? (centerRoot.histEntryMap[notifId] || null)
                            : null;
                    }
                    readonly property color accent: (svc && entry) ? svc.urgencyColor(entry.urgency) : Theme.blue
                    readonly property string iconUrl: (svc && entry) ? svc.resolveIconSource(entry) : ""

                    width: ListView.view ? ListView.view.width : 350
                    height: histInner.implicitHeight + 18
                    radius: Theme.cardRadius
                    color: cardHover.hovered ? Theme.tileBg : Theme.cardBg
                    border.width: 1
                    border.color: (entry && entry.urgency === 2)
                        ? Theme.borderDanger
                        : (cardHover.hovered ? Theme.borderStrong : Theme.borderInner)
                    clip: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.animInstant }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Theme.animInstant }
                    }

                    HoverHandler {
                        id: cardHover
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 3
                        color: histCard.accent
                    }

                    ColumnLayout {
                        id: histInner
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 9
                        anchors.leftMargin: 13
                        anchors.rightMargin: 10
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 6
                                color: Theme.tileBg
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: (histCard.entry && histCard.entry.image) ? 0 : 3
                                    source: histCard.iconUrl
                                    fillMode: (histCard.entry && histCard.entry.image) ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    visible: histCard.iconUrl !== "" && status !== Image.Error
                                    asynchronous: true
                                }

                                SvgIcon {
                                    anchors.centerIn: parent
                                    name: "bell"
                                    color: histCard.accent
                                    size: 11
                                    visible: histCard.iconUrl === ""
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: histCard.entry ? histCard.entry.appName : ""
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                font.bold: true
                                color: Theme.subtext1
                                elide: Text.ElideRight
                            }

                            Text {
                                text: (histCard.svc && histCard.entry) ? histCard.svc.relativeTime(histCard.entry.timestamp) : ""
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                color: Theme.overlay0
                            }

                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 5
                                color: hCloseM.containsMouse ? Theme.tileHoverBg : "transparent"
                                scale: hCloseM.pressed ? 0.90 : 1.0

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }

                                SvgIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    color: Theme.subtext0
                                    size: 10
                                }

                                MouseArea {
                                    id: hCloseM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (histCard.svc && histCard.entry)
                                            histCard.svc.dismiss(histCard.entry.id);
                                    }
                                }
                            }
                        }

                        Text {
                            visible: histCard.entry !== null && histCard.entry.summary !== ""
                            Layout.fillWidth: true
                            text: histCard.entry ? histCard.entry.summary : ""
                            textFormat: Text.PlainText
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.bold: true
                            color: Theme.textBright
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: histCard.entry !== null && histCard.entry.body !== ""
                            Layout.fillWidth: true
                            text: histCard.entry ? histCard.entry.body : ""
                            textFormat: Text.PlainText
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.subtext0
                            wrapMode: Text.Wrap
                            maximumLineCount: 8
                            elide: Text.ElideRight
                        }

                        Flow {
                            visible: histCard.entry !== null
                                && (histCard.entry.otpCode !== "" || (histCard.entry.actions && histCard.entry.actions.length > 0))
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6

                            Rectangle {
                                visible: histCard.entry !== null && histCard.entry.otpCode !== ""
                                readonly property bool copied: (histCard.svc && histCard.entry) ? (histCard.svc.copiedOtpId === histCard.entry.id) : false
                                height: 22
                                width: hOtpRow.implicitWidth + 14
                                radius: Theme.pillRadius
                                color: copied ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.22) : Theme.tileActiveBg
                                border.width: 1
                                border.color: copied ? Qt.rgba(166 / 255, 227 / 255, 161 / 255, 0.45) : Theme.borderBlue
                                scale: hOtpM.pressed ? 0.95 : 1.0

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                }

                                RowLayout {
                                    id: hOtpRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    SvgIcon {
                                        name: parent.parent.copied ? "check" : "copy"
                                        color: parent.parent.copied ? Theme.green : Theme.blue
                                        size: 10
                                    }
                                    Text {
                                        text: parent.parent.copied ? "Copied" : ("Copy " + (histCard.entry ? histCard.entry.otpCode : ""))
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: parent.parent.copied ? Theme.green : Theme.blue
                                    }
                                }

                                MouseArea {
                                    id: hOtpM
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (histCard.svc && histCard.entry)
                                            histCard.svc.copyOtp(histCard.entry.id, histCard.entry.otpCode);
                                    }
                                }
                            }

                            Repeater {
                                model: histCard.entry ? histCard.entry.actions : []

                                delegate: Rectangle {
                                    required property var modelData
                                    height: 22
                                    width: hActTxt.implicitWidth + 14
                                    radius: Theme.pillRadius
                                    color: hActM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                                    border.width: 1
                                    border.color: Theme.borderInner
                                    scale: hActM.pressed ? 0.95 : 1.0

                                    Behavior on scale {
                                        NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on color {
                                        ColorAnimation { duration: Theme.animInstant }
                                    }

                                    Text {
                                        id: hActTxt
                                        anchors.centerIn: parent
                                        text: modelData.text
                                        font.family: Theme.fontSans
                                        font.pixelSize: 10
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        id: hActM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (histCard.svc && histCard.entry)
                                                histCard.svc.invokeAction(histCard.entry.id, modelData.actionObj, histCard.entry.resident);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
