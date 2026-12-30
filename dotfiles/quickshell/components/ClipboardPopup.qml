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
    cardWidth: 620
    cardHeight: 540
    dimBackdrop: true
    blurRadius: Theme.popupRadius
    slideOffsetY: -10
    startScale: 0.975

    property string query: ""
    property string filterMode: "all" // "all" | "text" | "image"
    property int selectedIndex: 0

    readonly property int rowHeight: 52
    readonly property int rowSpacing: 2
    readonly property int rowStride: rowHeight + rowSpacing

    readonly property var items: {
        const base = root.clipboard ? root.clipboard.filter(root.query) : [];
        if (filterMode === "all")
            return base;
        const wantImg = filterMode === "image";
        const out = [];
        for (let i = 0; i < base.length; i++) {
            if (!!base[i].isImage === wantImg)
                out.push(base[i]);
        }
        return out;
    }

    readonly property var selectedEntry: (selectedIndex >= 0 && selectedIndex < items.length)
        ? items[selectedIndex]
        : null
    readonly property bool selectedThumbReady: !!(selectedEntry
        && selectedEntry.isImage
        && root.clipboard
        && root.clipboard.isThumbReady(selectedEntry.id))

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

    onFilterModeChanged: {
        selectedIndex = 0;
        listView.contentY = 0;
    }

    onItemsChanged: clampSelection()

    onSelectedEntryChanged: {
        if (selectedEntry && selectedEntry.isImage && root.clipboard)
            root.clipboard.ensureThumbnail(selectedEntry.id);
    }

    onOpenChanged: {
        if (open) {
            query = "";
            filterMode = "all";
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
        anchors.margins: 14
        spacing: 9

        // Search + Clear All row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: Theme.cardRadius
                color: Theme.cardBg
                border.width: 1
                border.color: searchInput.activeFocus ? Theme.borderBlue : Theme.borderInner

                Behavior on border.color {
                    ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 9

                    SvgIcon {
                        name: "search"
                        color: searchInput.activeFocus ? Theme.blue : Theme.subtext0
                        size: 15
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
                                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                                    root.filterMode = "all";
                                    event.accepted = true;
                                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                                    root.filterMode = "text";
                                    event.accepted = true;
                                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_3) {
                                    root.filterMode = "image";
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
                        color: clrSearchM.containsMouse ? Theme.tileHoverBg : Theme.tileBg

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
                Layout.preferredHeight: 40
                Layout.preferredWidth: wipeRow.implicitWidth + 20
                radius: Theme.cardRadius
                enabled: root.clipboard && root.clipboard.entries.length > 0
                opacity: enabled ? 1.0 : 0.45
                color: wipeMouse.containsMouse ? Theme.dangerBg : Theme.cardBg
                border.width: 1
                border.color: wipeMouse.containsMouse ? Theme.borderDanger : Theme.borderInner
                scale: wipeMouse.pressed ? 0.96 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                RowLayout {
                    id: wipeRow
                    anchors.centerIn: parent
                    spacing: 6

                    SvgIcon {
                        name: "trash"
                        color: wipeMouse.containsMouse ? Theme.red : Theme.subtext1
                        size: 13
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

        // Filter pills row (All / Text / Images)
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { key: "all", label: "All" },
                    { key: "text", label: "Text" },
                    { key: "image", label: "Images" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: root.filterMode === modelData.key
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: tabTxt.implicitWidth + 18
                    radius: Theme.pillRadius
                    color: active ? Theme.tileActiveBg : (tabM.containsMouse ? Theme.tileHoverBg : Theme.tileBg)
                    border.width: 1
                    border.color: active ? Theme.borderBlue : Theme.borderInner
                    scale: tabM.pressed ? 0.95 : 1.0

                    Behavior on color { ColorAnimation { duration: Theme.animInstant } }
                    Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                    Text {
                        id: tabTxt
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.bold: parent.active
                        color: parent.active ? Theme.blue : Theme.subtext1
                    }

                    MouseArea {
                        id: tabM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.filterMode = modelData.key;
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "Ctrl+1/2/3"
                font.family: Theme.fontMono
                font.pixelSize: 10
                color: Theme.overlay0
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.divider
        }

        // Clipboard items list
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Column {
                visible: root.items.length === 0
                anchors.centerIn: parent
                spacing: 7

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 42
                    height: 42
                    radius: 10
                    color: Theme.cardBg
                    border.width: 1
                    border.color: Theme.borderInner

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "clipboard"
                        color: Theme.overlay0
                        size: 18
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.query !== "" || root.filterMode !== "all" ? "No matching entries" : "Clipboard history is empty"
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
                flickDeceleration: 3200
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
                            spring: 6.0
                            damping: 0.42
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
                        NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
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
                        property real lastX: -1
                        property real lastY: -1
                        onEntered: {
                            lastX = mouseX;
                            lastY = mouseY;
                        }
                        onPositionChanged: (mouse) => {
                            if (Math.abs(mouse.x - lastX) > 2 || Math.abs(mouse.y - lastY) > 2) {
                                lastX = mouse.x;
                                lastY = mouse.y;
                                root.selectedIndex = rowItem.index;
                            }
                        }
                        onClicked: root.activateIndex(rowItem.index)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        ClippingRectangle {
                            visible: rowItem.modelData.isImage
                            Layout.preferredWidth: 68
                            Layout.preferredHeight: 38
                            radius: Theme.pillRadius
                            color: Theme.cardBg
                            border.width: 1
                            border.color: rowItem.isSelected ? Theme.borderBlue : Theme.borderInner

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
                                size: 16
                                visible: !rowItem.thumbReady || thumbImg.status !== Image.Ready
                            }
                        }

                        Rectangle {
                            visible: !rowItem.modelData.isImage
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: Theme.pillRadius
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

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                visible: rowItem.modelData.isImage
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: fmtTxt.implicitWidth + 10
                                    radius: 4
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
                                    text: "Image"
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

                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: Theme.pillRadius
                            opacity: (rowItem.isSelected || delMouse.containsMouse) ? 1.0 : 0.30
                            color: delMouse.containsMouse ? Theme.dangerBg : "transparent"
                            border.width: delMouse.containsMouse ? 1 : 0
                            border.color: Theme.borderDanger
                            scale: delMouse.pressed ? 0.92 : 1.0

                            Behavior on opacity { NumberAnimation { duration: Theme.animInstant } }
                            Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                            SvgIcon {
                                anchors.centerIn: parent
                                name: "trash"
                                color: delMouse.containsMouse ? Theme.red : Theme.subtext0
                                size: 12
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

            Rectangle {
                visible: listView.visible && listView.contentHeight > listView.height
                anchors.right: parent.right
                width: 3
                radius: 2
                color: Theme.borderStrong
                opacity: 0.65
                y: listView.contentHeight > 0 ? (listView.contentY / listView.contentHeight) * parent.height : 0
                height: listView.contentHeight > 0 ? Math.max(24, (listView.height / listView.contentHeight) * parent.height) : 0
            }
        }

        // Live preview pane for the selected item (large image or full wrapped text snippet)
        Rectangle {
            visible: root.selectedEntry !== null
            Layout.fillWidth: true
            Layout.preferredHeight: (root.selectedEntry && root.selectedEntry.isImage) ? 116 : 68
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderInner
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.margins: 9
                spacing: 10

                ClippingRectangle {
                    visible: !!(root.selectedEntry && root.selectedEntry.isImage)
                    Layout.preferredWidth: 164
                    Layout.fillHeight: true
                    radius: Theme.pillRadius
                    color: Theme.crust
                    border.width: 1
                    border.color: Theme.borderInner

                    Image {
                        id: bigPreviewImg
                        anchors.fill: parent
                        source: root.selectedThumbReady ? ("file://" + root.selectedEntry.thumbPath) : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: root.selectedThumbReady && status === Image.Ready
                    }

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "image"
                        color: Theme.overlay0
                        size: 22
                        visible: !root.selectedThumbReady || bigPreviewImg.status !== Image.Ready
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 3

                    Text {
                        text: (root.selectedEntry && root.selectedEntry.isImage)
                            ? ("PREVIEW · " + (root.selectedEntry.imageFormat || "IMAGE"))
                            : "PREVIEW"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                        color: Theme.overlay0
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: root.selectedEntry ? root.selectedEntry.preview : ""
                        textFormat: Text.PlainText
                        font.family: (root.selectedEntry && root.selectedEntry.isImage) ? Theme.fontMono : Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.subtext1
                        wrapMode: Text.Wrap
                        maximumLineCount: (root.selectedEntry && root.selectedEntry.isImage) ? 4 : 3
                        elide: Text.ElideRight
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
