import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import ".."

AnimatedPopup {
    id: root

    required property var launcher

    layerNamespace: "quickshell-launcher"
    layerLevel: WlrLayer.Overlay
    keyboardMode: WlrKeyboardFocus.Exclusive
    popupAlign: Qt.AlignCenter
    cardWidth: 560
    cardHeight: 468
    dimBackdrop: true
    blurRadius: Theme.popupRadius
    slideOffsetY: -10
    startScale: 0.975

    property string query: ""
    property int selectedIndex: 0
    property bool keyboardNav: false

    readonly property int rowHeight: 50
    readonly property int rowSpacing: 2
    readonly property int rowStride: rowHeight + rowSpacing

    readonly property var calcResult: root.launcher ? root.launcher.evalMath(root.query) : null
    readonly property bool hasCalc: calcResult !== null && calcResult.valid
    readonly property var results: root.launcher ? root.launcher.search(root.query, 60) : []
    readonly property int totalItems: (hasCalc ? 1 : 0) + results.length
    readonly property int activeAppIndex: hasCalc ? (selectedIndex - 1) : selectedIndex

    readonly property var badgePalette: [
        Theme.blue,
        Theme.mauve,
        Theme.teal,
        Theme.peach,
        Theme.sky,
        Theme.green,
        Theme.lavender
    ]

    function badgeColor(name) {
        const s = String(name || "");
        let h = 0;
        for (let i = 0; i < s.length; i++)
            h = (h * 31 + s.charCodeAt(i)) & 0x7fffffff;
        return badgePalette[h % badgePalette.length];
    }

    function moveSelection(delta) {
        if (totalItems <= 0)
            return;
        keyboardNav = true;
        selectedIndex = (selectedIndex + delta + totalItems) % totalItems;
        if (activeAppIndex >= 0)
            listView.positionViewAtIndex(activeAppIndex, ListView.Contain);
    }

    function activateCurrent() {
        if (totalItems <= 0)
            return;
        if (hasCalc && selectedIndex === 0) {
            root.launcher.copyCalc(calcResult.result);
            root.requestClose();
            return;
        }
        const appIdx = activeAppIndex;
        if (appIdx >= 0 && appIdx < results.length) {
            root.launcher.launch(results[appIdx].entry);
            root.requestClose();
        }
    }

    function activateApp(index) {
        if (index < 0 || index >= results.length)
            return;
        root.launcher.launch(results[index].entry);
        root.requestClose();
    }

    onQueryChanged: {
        selectedIndex = 0;
        keyboardNav = false;
        listView.contentY = 0;
    }

    onOpenChanged: {
        if (open) {
            query = "";
            selectedIndex = 0;
            keyboardNav = false;
            searchInput.text = "";
            listView.contentY = 0;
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
        spacing: 10

        // Search input row
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 42
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: searchInput.activeFocus ? Theme.borderBlue : Theme.borderInner

            Behavior on border.color {
                ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 10
                spacing: 9

                SvgIcon {
                    name: root.hasCalc ? "calculator" : "search"
                    color: (root.hasCalc || searchInput.activeFocus) ? Theme.blue : Theme.subtext0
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
                        text: "Search apps or calculate (e.g. =2560/1.5)..."
                        font.family: Theme.fontSans
                        font.pixelSize: 14
                        color: Theme.overlay0
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: searchInput
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        font.family: Theme.fontSans
                        font.pixelSize: 14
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
                                root.activateCurrent();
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
                    radius: Theme.pillRadius
                    color: clearMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "close"
                        color: Theme.subtext1
                        size: 11
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            searchInput.text = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }

                Rectangle {
                    visible: root.query === ""
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: escHintTxt.implicitWidth + 10
                    radius: 5
                    color: Theme.tileBg
                    border.width: 1
                    border.color: Theme.borderInner

                    Text {
                        id: escHintTxt
                        anchors.centerIn: parent
                        text: "ESC"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                        color: Theme.overlay0
                    }
                }
            }
        }

        // Calculator highlight card
        Rectangle {
            id: calcCard
            readonly property bool selected: root.hasCalc && root.selectedIndex === 0
            visible: root.hasCalc
            Layout.fillWidth: true
            Layout.preferredHeight: root.hasCalc ? 58 : 0
            radius: Theme.cardRadius
            color: selected ? Theme.tileActiveBg : Theme.cardBg
            border.width: 1
            border.color: selected ? Theme.borderBlue : Theme.borderInner
            scale: calcMouse.pressed ? 0.985 : 1.0

            Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 11
                spacing: 11

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 8
                    color: calcCard.selected ? Theme.blue : Theme.tileActiveBg

                    SvgIcon {
                        anchors.centerIn: parent
                        name: "calculator"
                        color: calcCard.selected ? Theme.crust : Theme.blue
                        size: 17
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.hasCalc ? root.calcResult.expression : ""
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.subtext0
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.hasCalc ? ("= " + root.calcResult.result) : ""
                        font.family: Theme.fontMono
                        font.pixelSize: 17
                        font.bold: true
                        color: Theme.textBright
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: copyHintRow.implicitWidth + 12
                    radius: Theme.pillRadius
                    color: Theme.pillBg
                    border.width: 1
                    border.color: calcCard.selected ? Theme.borderBlue : Theme.borderInner

                    RowLayout {
                        id: copyHintRow
                        anchors.centerIn: parent
                        spacing: 5
                        SvgIcon {
                            name: "copy"
                            color: calcCard.selected ? Theme.blue : Theme.subtext1
                            size: 11
                        }
                        Text {
                            text: "Copy"
                            font.family: Theme.fontSans
                            font.pixelSize: 10
                            font.bold: true
                            color: calcCard.selected ? Theme.blue : Theme.subtext1
                        }
                    }
                }
            }

            MouseArea {
                id: calcMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: {
                    root.keyboardNav = false;
                    root.selectedIndex = 0;
                }
                onClicked: {
                    if (root.hasCalc) {
                        root.launcher.copyCalc(root.calcResult.result);
                        root.requestClose();
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.divider
        }

        // Application list with spring-animated sliding selection highlight
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Column {
                visible: root.totalItems === 0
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
                        name: "search"
                        color: Theme.overlay0
                        size: 18
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No matching applications"
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.subtext1
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Try another name or type =12*4"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    color: Theme.overlay0
                }
            }

            ListView {
                id: listView
                visible: root.results.length > 0
                anchors.fill: parent
                model: root.results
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
                    visible: root.activeAppIndex >= 0 && root.activeAppIndex < root.results.length
                    y: Math.max(0, root.activeAppIndex) * root.rowStride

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

                    readonly property bool isSelected: root.activeAppIndex === index
                    readonly property string iconUrl: root.launcher ? root.launcher.resolveIcon(modelData.icon) : ""
                    readonly property bool iconReady: iconImg.status === Image.Ready && iconUrl !== ""
                    readonly property color fallbackTint: root.badgeColor(modelData.name)

                    width: listView.width
                    height: root.rowHeight
                    scale: rowMouse.pressed ? 0.988 : 1.0

                    Behavior on scale {
                        NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 11
                        spacing: 11

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: 8
                            color: rowItem.iconReady
                                ? "transparent"
                                : Qt.rgba(rowItem.fallbackTint.r, rowItem.fallbackTint.g, rowItem.fallbackTint.b, 0.20)
                            border.width: rowItem.iconReady ? 0 : 1
                            border.color: Qt.rgba(rowItem.fallbackTint.r, rowItem.fallbackTint.g, rowItem.fallbackTint.b, 0.36)

                            IconImage {
                                id: iconImg
                                anchors.centerIn: parent
                                implicitSize: 30
                                width: 30
                                height: 30
                                source: rowItem.iconUrl
                                asynchronous: true
                                mipmap: true
                                visible: rowItem.iconReady
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !rowItem.iconReady
                                text: rowItem.modelData.name !== ""
                                    ? rowItem.modelData.name.charAt(0).toUpperCase()
                                    : "?"
                                font.family: Theme.fontSans
                                font.pixelSize: 14
                                font.bold: true
                                color: rowItem.fallbackTint
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: rowItem.modelData.name
                                font.family: Theme.fontSans
                                font.pixelSize: 13
                                font.bold: rowItem.isSelected
                                color: rowItem.isSelected ? Theme.textBright : Theme.text
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: rowItem.modelData.subtitle !== ""
                                Layout.fillWidth: true
                                text: rowItem.modelData.subtitle
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                color: rowItem.isSelected ? Theme.subtext1 : Theme.subtext0
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            visible: rowItem.isSelected
                            Layout.preferredHeight: 21
                            Layout.preferredWidth: launchHintTxt.implicitWidth + 10
                            radius: 5
                            color: Theme.pillBg
                            border.width: 1
                            border.color: Theme.borderBlue

                            Text {
                                id: launchHintTxt
                                anchors.centerIn: parent
                                text: "↵"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                font.bold: true
                                color: Theme.blue
                            }
                        }
                    }

                    // Pointer movement only claims focus when mouse actually moves (never fights keyboard scrolling)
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
                                root.keyboardNav = false;
                                root.selectedIndex = (root.hasCalc ? 1 : 0) + rowItem.index;
                            }
                        }
                        onClicked: root.activateApp(rowItem.index)
                    }
                }
            }

            // Minimal right-edge scroll indicator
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

        // Compact footer
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "↑↓ Navigate   ·   ↵ Launch / Copy   ·   Esc Close"
                font.family: Theme.fontMono
                font.pixelSize: 10
                color: Theme.overlay0
            }

            Item { Layout.fillWidth: true }

            Text {
                text: root.results.length + " apps"
                font.family: Theme.fontMono
                font.pixelSize: 10
                color: Theme.subtext0
            }
        }
    }
}
