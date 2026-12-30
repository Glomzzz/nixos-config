pragma Singleton
import QtQuick

QtObject {
    // Catppuccin Mocha — Aurora Glass palette
    readonly property color crust: "#11111b"
    readonly property color mantle: "#181825"
    readonly property color base: "#1e1e2e"
    readonly property color surface0: "#313244"
    readonly property color surface1: "#45475a"
    readonly property color surface2: "#585b70"
    readonly property color overlay0: "#6c7086"
    readonly property color subtext0: "#a6adc8"
    readonly property color subtext1: "#bac2de"
    readonly property color text: "#cdd6f4"
    readonly property color textBright: "#e6ecff"
    readonly property color lavender: "#b4befe"
    readonly property color blue: "#89b4fa"
    readonly property color sky: "#89dceb"
    readonly property color teal: "#94e2d5"
    readonly property color green: "#a6e3a1"
    readonly property color yellow: "#f9e2af"
    readonly property color peach: "#fab387"
    readonly property color red: "#f38ba8"
    readonly property color mauve: "#cba6f7"

    // Translucent glass surfaces (matched with Niri layer-rule blur)
    readonly property color barBg: Qt.rgba(24 / 255, 24 / 255, 37 / 255, 0.68)
    readonly property color barBgHover: Qt.rgba(30 / 255, 30 / 255, 46 / 255, 0.78)
    readonly property color popupBg: Qt.rgba(17 / 255, 17 / 255, 27 / 255, 0.78)
    readonly property color cardBg: Qt.rgba(24 / 255, 24 / 255, 37 / 255, 0.56)
    readonly property color tileBg: Qt.rgba(49 / 255, 50 / 255, 68 / 255, 0.50)
    readonly property color tileActiveBg: Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.22)
    readonly property color tileMauveBg: Qt.rgba(203 / 255, 166 / 255, 247 / 255, 0.22)
    readonly property color pillBg: Qt.rgba(69 / 255, 71 / 255, 90 / 255, 0.54)
    readonly property color borderGlass: Qt.rgba(180 / 255, 190 / 255, 254 / 255, 0.16)
    readonly property color borderStrong: Qt.rgba(180 / 255, 190 / 255, 254 / 255, 0.26)
    readonly property color borderBlue: Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.44)
    readonly property color borderMauve: Qt.rgba(203 / 255, 166 / 255, 247 / 255, 0.42)
    readonly property color borderDanger: Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.28)
    readonly property color dangerBg: Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.12)
    readonly property color divider: Qt.rgba(180 / 255, 190 / 255, 254 / 255, 0.14)
    readonly property color trackBg: Qt.rgba(69 / 255, 71 / 255, 90 / 255, 0.72)

    // Geometry
    readonly property int barTopMargin: 8
    readonly property int barSideMargin: 10
    readonly property int barIslandHeight: 36
    readonly property int barWindowHeight: 44
    readonly property int barExclusiveZone: 42
    readonly property int barRadius: 12
    readonly property int popupRadius: 16
    readonly property int cardRadius: 12

    // Typography
    readonly property string fontSans: "Noto Sans CJK SC"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Motion (high-refresh-rate 120-240Hz tuned)
    readonly property int animInstant: 90
    readonly property int animFast: 140
    readonly property int animNormal: 220
    readonly property int animSlow: 300
    readonly property real springStiff: 5.0
    readonly property real springDamp: 0.36
}
