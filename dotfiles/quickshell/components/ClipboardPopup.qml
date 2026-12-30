import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import ".."

AnimatedPopup {
    id: root

    required property var clipboard

    layerNamespace: "quickshell-clipboard"
    layerLevel: WlrLayer.Overlay
    keyboardMode: WlrKeyboardFocus.Exclusive
    popupAlign: Qt.AlignCenter
    cardWidth: 580
    cardHeight: 500
    dimBackdrop: true
    blurRadius: Theme.popupRadius
    slideOffsetY: -12
    startScale: 0.96

    property string query: ""
    property int selectedIndex: 0

    readonly property int rowHeight: 58
    readonly property int rowSpacing: 2
    readonly property int rowStride: rowHeight + rowSpacing

    readonly property var items: root.clipboard ? root.clipboard.filter(root.query) : []

    function clampSelection() {
        if (items.length <= 0)
            selectedIndex = 0;
        else if (selectedIndex >= items.length)
            selectedIndex = items.length - 1;
        else if (selectedIndex < 0)
            selectedIndex = 0;
    }

    function moveSelection(delta) {
        if (items.length <= 0)
            return;
        selectedIndex = (selectedIndex + delta + items.length) % items.length;
        listView.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function activateIndex(idx) {
        if (idx < 0 || idx >= items.length)
            return;
        root.clipboard.copyEntry(items[idx].id);
        root.requestClose();
    }

    function deleteSelected() {
        if (selectedIndex < 0 || selectedIndex >= items.length)
            return;
        root.clipboard.deleteEntry(items[selectedIndex].id);
    }

    onQueryChanged: {
        selectedIndex = 0;
        listView.contentY = 0;
    }

    onItemsChanged: clampSelection()

    onOpenChanged: {
        if (open) {
            query = "";
            selectedIndex = 0;
            searchInput.text = "";
            listView.contentY = 0;
            if (root.clipboard)
                root.clipboard.refresh();
            Qt.callLater(() => searchInput.forceActiveFocus());
            focusTimer.restart();
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (root.open)
                searchInput.forceActiveFocus();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 11

        // Search + Clear All row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                radius: Theme.cardRadius
                color: Theme.cardBg
                border.width: 1
                border.color: searchInput.activeFocus ? Theme.borderBlue : Theme.borderGlass

                Behavior on border.color {
                    ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 13
                    anchors.rightMargin: 10
                    spacing: 10

                    SvgIcon {
                        name: "search"
                        color: searchInput.activeFocus ? Theme.blue : Theme.subtext0
                        size: 16
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            visible: searchInput.text === ""
                            text: "Filter clipboard history..."
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            color: Theme.overlay0
                            elide: Text.ElideRight
                        }

                        TextInput {
                            id: searchInput
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            color: Theme.textBright
                            selectionColor: Theme.tileActiveBg
                            selectedTextColor: Theme.textBright
                            clip: true
                            focus: root.open
                            onTextChanged: root.query = text

                            Keys.onPressed: (event) => {
                                if (event.key === Qt.Key_Escape) {
                                    root.requestClose();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.activateIndex(root.selectedIndex);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Delete) {
                                    root.deleteSelected();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab
                                    || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N)) {
                                    root.moveSelection(1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab
                                    || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P)) {
                                    root.moveSelection(-1);
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: root.query !== ""
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 6
                        color: clrSearchM.containsMouse ? Theme.surface1 : Theme.tileBg

                        SvgIcon {
                            anchors.centerIn: parent
                            name: "close"
                            color: Theme.subtext1
                            size: 11
                        }

                        MouseArea {
                            id: clrSearchM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = "";
                                searchInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 44
                Layout.preferredWidth: wipeRow.implicitWidth + 22
                radius: Theme.cardRadius
                enabled: root.clipboard && root.clipboard.entries.length > 0
                opacity: enabled ? 1.0 : 0.45
                color: wipeMouse.containsMouse ? Theme.dangerBg : Theme.cardBg
                border.width: 1
                border.color: wipeMouse.containsMouse ? Theme.borderDanger : Theme.borderGlass
                scale: wipeMouse.pressed ? 0.96 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    id: wipeRow
                    anchors.centerIn: parent
                    spacing: 6

                    SvgIcon {
                        name: "trash"
                        color: wipeMouse.containsMouse ? Theme.red : Theme.subtext1
                        size: 14
                    }

                    Text {
                        text: "Clear All"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.bold: true
                        color: wipeMouse.containsMouse ? Theme.red : Theme.text
                    }
                }

                MouseArea {
                    id: wipeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.clipboard)
                            root.clipboard.wipe();
                        searchInput.forceActiveFocus();
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.divider
        }

        // Clipboard items list with smooth sliding highlight bar
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Column {
                visible: root.items.length === 0
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 44
                    radius: 14
                    color: Theme.cardBg
                    border.width: 1
                    border.color: Theme.borderGlass

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "clipboard"
                        color: Theme.overlay0
                        size: 20
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.query !== "" ? "No matching entries" : "Clipboard history is empty"
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.subtext1
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.query !== "" ? "Try a different filter term" : "Copy text or images to see them here"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    color: Theme.overlay0
                }
            }

            ListView {
                id: listView
                visible: root.items.length > 0
                anchors.fill: parent
                model: root.items
                spacing: root.rowSpacing
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                highlightFollowsCurrentItem: false

                Rectangle {
                    id: highlightBar
                    parent: listView.contentItem
                    z: -1
                    x: 0
                    width: listView.width
                    height: root.rowHeight
                    radius: Theme.cardRadius
                    color: Theme.tileActiveBg
                    border.width: 1
                    border.color: Theme.borderBlue
                    visible: root.items.length > 0
                    y: Math.max(0, Math.min(root.selectedIndex, root.items.length - 1)) * root.rowStride

                    Behavior on y {
                        SpringAnimation {
                            spring: 5.5
                            damping: 0.38
                        }
                    }
                }

                delegate: Item {
                    id: rowItem
                    required property var modelData
                    required property int index

                    readonly property bool isSelected: root.selectedIndex === index
                    readonly property bool thumbReady: modelData.isImage
                        && root.clipboard
                        && root.clipboard.isThumbReady(modelData.id)

                    width: listView.width
                    height: root.rowHeight
                    scale: rowMouse.pressed ? 0.988 : 1.0

                    Behavior on scale {
                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                    }

                    Component.onCompleted: {
                        if (modelData.isImage && root.clipboard)
                            root.clipboard.ensureThumbnail(modelData.id);
                    }

                    onModelDataChanged: {
                        if (modelData && modelData.isImage && root.clipboard)
                            root.clipboard.ensureThumbnail(modelData.id);
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = rowItem.index
                        onClicked: root.activateIndex(rowItem.index)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 11

                        // Thumbnail for images, index badge for text
                        ClippingRectangle {
                            visible: rowItem.modelData.isImage
                            Layout.preferredWidth: 74
                            Layout.preferredHeight: 42
                            radius: 8
                            color: Theme.cardBg
                            border.width: 1
                            border.color: rowItem.isSelected ? Theme.borderBlue : Theme.borderGlass

                            Image {
                                id: thumbImg
                                anchors.fill: parent
                                source: rowItem.thumbReady ? ("file://" + rowItem.modelData.thumbPath) : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: rowItem.thumbReady && status === Image.Ready
                            }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "image"
                                color: Theme.overlay0
                                size: 17
                                visible: !rowItem.thumbReady || thumbImg.status !== Image.Ready
                            }
                        }

                        Rectangle {
                            visible: !rowItem.modelData.isImage
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: rowItem.isSelected ? Theme.pillBg : Theme.tileBg

                            Text {
                                anchors.centerIn: parent
                                text: String(rowItem.index + 1)
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.bold: rowItem.isSelected
                                color: rowItem.isSelected ? Theme.blue : Theme.overlay0
                            }
                        }

                        // Entry text / image metadata
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                visible: rowItem.modelData.isImage
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.preferredHeight: 17
                                    Layout.preferredWidth: fmtTxt.implicitWidth + 10
                                    radius: 5
                                    color: Theme.tileMauveBg
                                    border.width: 1
                                    border.color: Theme.borderMauve

                                    Text {
                                        id: fmtTxt
                                        anchors.centerIn: parent
                                        text: rowItem.modelData.imageFormat || "IMG"
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: Theme.mauve
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: "Image preview"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.bold: rowItem.isSelected
                                    color: rowItem.isSelected ? Theme.textBright : Theme.text
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: rowItem.modelData.displayText
                                textFormat: Text.PlainText
                                font.family: rowItem.modelData.isImage ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: rowItem.modelData.isImage ? 10 : 12
                                color: rowItem.modelData.isImage
                                    ? Theme.subtext0
                                    : (rowItem.isSelected ? Theme.textBright : Theme.text)
                                wrapMode: Text.Wrap
                                maximumLineCount: rowItem.modelData.isImage ? 1 : 2
                                elide: Text.ElideRight
                            }
                        }

                        // Per-item delete button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            opacity: (rowItem.isSelected || delMouse.containsMouse) ? 1.0 : 0.32
                            color: delMouse.containsMouse ? Theme.dangerBg : "transparent"
                            border.width: delMouse.containsMouse ? 1 : 0
                            border.color: Theme.borderDanger
                            scale: delMouse.pressed ? 0.92 : 1.0

                            Behavior on opacity {
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                            }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "trash"
                                color: delMouse.containsMouse ? Theme.red : Theme.subtext0
                                size: 13
                            }

                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true;
                                    if (root.clipboard)
                                        root.clipboard.deleteEntry(rowItem.modelData.id);
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }
        }

        // Compact footer
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "↑↓ Navigate   ·   ↵ Copy   ·   Del Remove   ·   Esc Close"
                font.family: Theme.fontMono
                font.pixelSize: 10
                color: Theme.overlay0
            }

            Item { Layout.fillWidth: true }

            Text {
                text: root.items.length + " items"
                font.family: Theme.fontMono
                font.pixelSize: 10
                color: Theme.subtext0
            }
        }
    }
}
