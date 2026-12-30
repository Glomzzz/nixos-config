import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

AnimatedPopup {
    id: root

    required property var system

    layerNamespace: "quickshell-popup"
    popupAlign: Qt.AlignRight | Qt.AlignBottom
    cardWidth: 376
    cardHeight: monCol.implicitHeight + 26
    blurRadius: Theme.popupRadius

    onOpenChanged: {
        if (open)
            system.refreshTopProcesses();
    }

    Timer {
        interval: 2000
        running: root.open
        repeat: true
        onTriggered: root.system.refreshTopProcesses()
    }

    ColumnLayout {
        id: monCol
        anchors.fill: parent
        anchors.margins: 13
        spacing: 9

        // Header + Uptime & Load Average
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: Theme.cardRadius
                color: Theme.tileActiveBg
                border.width: 1
                border.color: Theme.borderBlue

                SvgIcon {
                    anchors.centerIn: parent
                    name: "activity"
                    color: Theme.blue
                    size: 15
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "System Monitor"
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.textBright
                }

                Text {
                    text: (root.system.uptimeText !== "" ? ("Up " + root.system.uptimeText) : root.system.hostname)
                        + (root.system.loadAvg !== "" ? ("  ·  Load " + root.system.loadAvg) : "")
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    color: Theme.subtext0
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 8
                color: clsM.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                border.width: 1
                border.color: Theme.borderInner
                scale: clsM.pressed ? 0.92 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.animInstant; easing.type: Easing.OutCubic } }

                SvgIcon {
                    anchors.centerIn: parent
                    name: "close"
                    color: Theme.subtext1
                    size: 13
                }

                MouseArea {
                    id: clsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.requestClose()
                }
            }
        }

        // CPU Sparkline card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderInner

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    SvgIcon { name: "cpu"; color: Theme.blue; size: 13 }
                    Text {
                        text: "CPU"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.textBright
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: root.system.hasTempSensor
                        text: root.system.cpuTempC + "°C"
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: root.system.cpuTempC >= 105 ? Theme.red : (root.system.cpuTempC >= 95 ? Theme.yellow : Theme.peach)
                    }
                    Text {
                        text: root.system.cpuPercent + "%"
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.blue
                    }
                }

                Sparkline {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.shown
                    values: root.system.cpuHistory
                    maxValue: 100
                    lineColor: Theme.blue
                    fillOpacity: 0.22
                    lineWidth: 2.0
                }
            }
        }

        // Memory + Swap Sparkline card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 100
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderInner

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    SvgIcon { name: "memory"; color: Theme.green; size: 13 }
                    Text {
                        text: "Memory"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.textBright
                    }
                    Text {
                        visible: root.system.ramTotalGb > 0
                        text: root.system.ramUsedGb.toFixed(1) + " / " + root.system.ramTotalGb.toFixed(1) + " GiB"
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.subtext0
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.system.ramPercent + "%"
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.green
                    }
                }

                Sparkline {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.shown
                    values: root.system.ramHistory
                    maxValue: 100
                    lineColor: Theme.green
                    fillOpacity: 0.20
                    lineWidth: 2.0
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "Swap"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        color: Theme.overlay0
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Theme.trackBg
                        clip: true

                        Rectangle {
                            width: parent.width * (root.system.swapPercent / 100.0)
                            height: parent.height
                            radius: 2
                            color: Theme.teal

                            Behavior on width {
                                NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                    Text {
                        text: root.system.swapPercent + "%"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        color: Theme.subtext0
                    }
                }
            }
        }

        // Network RX / TX dual Sparkline card (auto-scale)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderInner

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "Network"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.textBright
                    }
                    Item { Layout.fillWidth: true }
                    RowLayout {
                        spacing: 3
                        SvgIcon { name: "arrow-down"; color: Theme.sky; size: 10 }
                        Text {
                            text: root.system.formatSpeedKib(root.system.netDownKib)
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.sky
                        }
                    }
                    RowLayout {
                        spacing: 3
                        SvgIcon { name: "arrow-up"; color: Theme.mauve; size: 10 }
                        Text {
                            text: root.system.formatSpeedKib(root.system.netUpKib)
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.mauve
                        }
                    }
                }

                Sparkline {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.shown
                    values: root.system.netRxHistory
                    secondaryValues: root.system.netTxHistory
                    maxValue: 0
                    lineColor: Theme.sky
                    secondaryColor: Theme.mauve
                    fillOpacity: 0.18
                    lineWidth: 1.8
                }
            }
        }

        // Top 5 CPU processes with subtle utilization bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: procCol.implicitHeight + 18
            radius: Theme.cardRadius
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.borderInner

            ColumnLayout {
                id: procCol
                anchors.fill: parent
                anchors.margins: 9
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "TOP PROCESSES"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                        color: Theme.overlay0
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text: "CPU"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        color: Theme.overlay0
                    }
                    Text {
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text: "MEM"
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        color: Theme.overlay0
                    }
                }

                Repeater {
                    model: root.system.topProcesses

                    delegate: Item {
                        required property var modelData
                        readonly property real cpuVal: Math.max(0, Math.min(100, parseFloat(modelData.cpu) || 0))
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(0, parent.width * (parent.cpuVal / 100.0))
                            radius: 4
                            color: parent.cpuVal >= 25
                                ? Qt.rgba(250 / 255, 179 / 255, 135 / 255, 0.12)
                                : Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.09)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 2
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: Theme.text
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.preferredWidth: 44
                                horizontalAlignment: Text.AlignRight
                                text: modelData.cpu + "%"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: parseFloat(modelData.cpu) >= 25 ? Theme.peach : Theme.blue
                            }

                            Text {
                                Layout.preferredWidth: 44
                                horizontalAlignment: Text.AlignRight
                                text: modelData.mem + "%"
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: Theme.subtext0
                            }
                        }
                    }
                }

                Text {
                    visible: root.system.topProcesses.length === 0
                    text: "Sampling processes…"
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    color: Theme.overlay0
                }
            }
        }
    }
}
