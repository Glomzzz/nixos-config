import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

AnimatedPopup {
    id: root

    required property var system

    layerNamespace: "quickshell-popup"
    layerLevel: WlrLayer.Overlay
    keyboardMode: WlrKeyboardFocus.OnDemand
    popupAlign: Qt.AlignHCenter | Qt.AlignBottom
    cardWidth: 324
    cardHeight: contentCol.implicitHeight + 26

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth() // 0..11
    property int navDir: 1

    readonly property bool isCurrentMonth: viewYear === today.getFullYear() && viewMonth === today.getMonth()

    // Live seconds clock runs ONLY while CalendarPopup is open
    SystemClock {
        id: liveClock
        precision: SystemClock.Seconds
        enabled: root.shown
    }

    function monthName(year, month) {
        return Qt.formatDate(new Date(year, month, 1), "MMMM yyyy");
    }

    function switchMonth(targetYear, targetMonth, dir) {
        if (targetYear === viewYear && targetMonth === viewMonth)
            return;
        navDir = dir;
        viewYear = targetYear;
        viewMonth = targetMonth;
        monthTransition.restart();
    }

    function prevMonth() {
        if (viewMonth === 0)
            switchMonth(viewYear - 1, 11, -1);
        else
            switchMonth(viewYear, viewMonth - 1, -1);
    }

    function nextMonth() {
        if (viewMonth === 11)
            switchMonth(viewYear + 1, 0, 1);
        else
            switchMonth(viewYear, viewMonth + 1, 1);
    }

    function jumpToToday() {
        const now = new Date();
        today = now;
        const curKey = viewYear * 12 + viewMonth;
        const targetKey = now.getFullYear() * 12 + now.getMonth();
        if (curKey === targetKey)
            return;
        switchMonth(now.getFullYear(), now.getMonth(), targetKey > curKey ? 1 : -1);
    }

    readonly property var calendarDays: {
        const first = new Date(viewYear, viewMonth, 1);
        const startOffset = (first.getDay() + 6) % 7;
        const startDate = new Date(viewYear, viewMonth, 1 - startOffset);
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + i);
            const isToday = d.getFullYear() === today.getFullYear()
                && d.getMonth() === today.getMonth()
                && d.getDate() === today.getDate();
            const dow = d.getDay();
            cells.push({
                day: d.getDate(),
                inMonth: d.getMonth() === viewMonth,
                isToday: isToday,
                isWeekend: dow === 0 || dow === 6
            });
        }
        return cells;
    }

    onOpenChanged: {
        if (open) {
            const now = new Date();
            today = now;
            viewYear = now.getFullYear();
            viewMonth = now.getMonth();
            monthTitle.opacity = 1.0;
            monthTitleSlide.x = 0;
            daysGrid.opacity = 1.0;
            daysGridSlide.x = 0;
        }
    }

    ParallelAnimation {
        id: monthTransition

        NumberAnimation {
            target: monthTitleSlide
            property: "x"
            from: root.navDir * 12
            to: 0
            duration: Theme.animNormal
            easing.type: Easing.OutQuint
        }
        NumberAnimation {
            target: monthTitle
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: daysGridSlide
            property: "x"
            from: root.navDir * 18
            to: 0
            duration: Theme.animNormal
            easing.type: Easing.OutQuint
        }
        NumberAnimation {
            target: daysGrid
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
    }

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: 13
        spacing: 9

        // Live HH:mm:ss clock & full date headline
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: Qt.formatDateTime(liveClock.date, "HH:mm:ss")
                font.family: Theme.fontMono
                font.pixelSize: 20
                font.bold: true
                color: Theme.textBright
            }

            Item { Layout.fillWidth: true }

            Text {
                text: Qt.formatDate(root.today, "ddd, d MMM")
                font.family: Theme.fontSans
                font.pixelSize: 12
                color: Theme.subtext0
            }
        }

        // Month navigation header with clickable Today jump pill
        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: monthTitle.implicitHeight
                clip: true

                Text {
                    id: monthTitle
                    text: root.monthName(root.viewYear, root.viewMonth)
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    font.bold: true
                    color: Theme.blue

                    transform: Translate {
                        id: monthTitleSlide
                        x: 0
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 24
                Layout.preferredWidth: todayTxt.implicitWidth + 14
                radius: Theme.pillRadius
                color: todayMouse.containsMouse
                    ? (root.isCurrentMonth ? Theme.tileHoverBg : Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.28))
                    : (root.isCurrentMonth ? Theme.tileBg : Theme.tileActiveBg)
                border.width: 1
                border.color: root.isCurrentMonth ? Theme.borderInner : Theme.borderBlue
                opacity: root.isCurrentMonth ? 0.65 : 1.0
                scale: todayMouse.pressed ? 0.94 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }
                Behavior on opacity {
                    NumberAnimation { duration: Theme.animFast }
                }

                Text {
                    id: todayTxt
                    anchors.centerIn: parent
                    text: "Today"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    font.bold: !root.isCurrentMonth
                    color: root.isCurrentMonth ? Theme.subtext0 : Theme.blue
                }

                MouseArea {
                    id: todayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToToday()
                }
            }

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: Theme.pillRadius
                color: pmMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                border.width: 1
                border.color: Theme.borderInner
                scale: pmMouse.pressed ? 0.92 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                SvgIcon { anchors.centerIn: parent; name: "chevron-left"; color: Theme.text; size: 12 }
                MouseArea {
                    id: pmMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.prevMonth()
                }
            }

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: Theme.pillRadius
                color: nmMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                border.width: 1
                border.color: Theme.borderInner
                scale: nmMouse.pressed ? 0.92 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animInstant } }

                SvgIcon { anchors.centerIn: parent; name: "chevron-right"; color: Theme.text; size: 12 }
                MouseArea {
                    id: nmMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextMonth()
                }
            }
        }

        // Weekday headers
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 4

            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                delegate: Text {
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    color: index >= 5 ? Theme.lavender : Theme.overlay0
                    opacity: index >= 5 ? 0.72 : 1.0
                }
            }
        }

        // Animated Mon-Sun day grid
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: daysGrid.implicitHeight
            clip: true

            GridLayout {
                id: daysGrid
                width: parent.width
                columns: 7
                rowSpacing: 3
                columnSpacing: 4

                transform: Translate {
                    id: daysGridSlide
                    x: 0
                }

                Repeater {
                    model: root.calendarDays
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 27
                        radius: Theme.pillRadius
                        color: modelData.isToday
                            ? Theme.blue
                            : (dayHover.hovered ? Theme.tileBg : "transparent")

                        Behavior on color {
                            ColorAnimation { duration: Theme.animInstant }
                        }

                        HoverHandler {
                            id: dayHover
                        }

                        Text {
                            anchors.centerIn: parent
                            text: String(modelData.day)
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: modelData.isToday
                            color: {
                                if (modelData.isToday)
                                    return Theme.crust;
                                if (!modelData.inMonth)
                                    return Theme.surface2;
                                return modelData.isWeekend ? Theme.subtext1 : Theme.text;
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.divider
        }

        // Kuala Lumpur weather details card
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: Theme.cardRadius
                color: Theme.cardBg
                border.width: 1
                border.color: Theme.borderInner

                SvgIcon {
                    anchors.centerIn: parent
                    name: root.system.weatherAvailable ? root.system.weatherIcon : "cloud-off"
                    color: Theme.yellow
                    size: 18
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: root.system.weatherAvailable
                        ? ("Kuala Lumpur · " + root.system.weatherTempText)
                        : "Weather unavailable"
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.bold: true
                    color: root.system.weatherAvailable ? Theme.textBright : Theme.yellow
                }

                Text {
                    Layout.fillWidth: true
                    text: root.system.weatherAvailable
                        ? root.system.weatherDesc.replace(/^Kuala Lumpur:\s*/i, "")
                        : "Waiting for shell-weather"
                    font.family: Theme.fontSans
                    font.pixelSize: 10
                    color: Theme.subtext0
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.system.weatherUpdated !== ""
                    text: root.system.weatherUpdated
                    font.family: Theme.fontMono
                    font.pixelSize: 9
                    color: Theme.overlay0
                }
            }
        }
    }
}
