pragma Singleton
import QtQuick

QtObject {
    // Catppuccin Mocha — Obsidian Neo-Minimal Glass palette (Style A)
    readonly property color crust: "#0d0f18"
    readonly property color mantle: "#141622"
    readonly property color base: "#181b2a"
    readonly property color surface0: "#24283a"
    readonly property color surface1: "#363b52"
    readonly property color surface2: "#4a516c"
    readonly property color overlay0: "#636c85"
    readonly property color subtext0: "#8792ad"
    readonly property color subtext1: "#aeb8d2"
    readonly property color text: "#dce3f7"
    readonly property color textBright: "#f4f7ff"
    readonly property color lavender: "#b4befe"
    readonly property color blue: "#89b4fa"
    readonly property color sky: "#89dceb"
    readonly property color teal: "#94e2d5"
    readonly property color green: "#a6e3a1"
    readonly property color yellow: "#f9e2af"
    readonly property color peach: "#fab387"
    readonly property color red: "#f38ba8"
    readonly property color mauve: "#cba6f7"

    // Translucent obsidian-slate glass surfaces (matched with Niri layer-rule blur)
    readonly property color barBg: Qt.rgba(13 / 255, 15 / 255, 24 / 255, 0.84)
    readonly property color barBgHover: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.08)
    readonly property color popupBg: Qt.rgba(14 / 255, 16 / 255, 26 / 255, 0.86)
    readonly property color toastBg: Qt.rgba(14 / 255, 16 / 255, 26 / 255, 0.82)
    readonly property color cardBg: Qt.rgba(24 / 255, 27 / 255, 42 / 255, 0.62)
    readonly property color tileBg: Qt.rgba(36 / 255, 40 / 255, 58 / 255, 0.56)
    readonly property color tileHoverBg: Qt.rgba(54 / 255, 59 / 255, 82 / 255, 0.72)
    readonly property color tileActiveBg: Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.18)
    readonly property color tileMauveBg: Qt.rgba(203 / 255, 166 / 255, 247 / 255, 0.18)
    readonly property color pillBg: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.08)
    readonly property color borderGlass: Qt.rgba(180 / 255, 196 / 255, 255 / 255, 0.16)
    readonly property color borderPopup: Qt.rgba(180 / 255, 196 / 255, 255 / 255, 0.20)
    readonly property color borderInner: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.07)
    readonly property color borderStrong: Qt.rgba(180 / 255, 196 / 255, 255 / 255, 0.30)
    readonly property color borderBlue: Qt.rgba(137 / 255, 180 / 255, 250 / 255, 0.48)
    readonly property color borderMauve: Qt.rgba(203 / 255, 166 / 255, 247 / 255, 0.44)
    readonly property color borderDanger: Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.28)
    readonly property color dangerBg: Qt.rgba(243 / 255, 139 / 255, 168 / 255, 0.11)
    readonly property color specularTop: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.09)
    readonly property color divider: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.09)
    readonly property color trackBg: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.12)

    // Geometry (32px flush bottom slim bar + crisp 12/9/6 corner hierarchy)
    readonly property int barHeight: 32
    readonly property int barTopMargin: 0
    readonly property int barBottomMargin: 0
    readonly property int barSideMargin: 10
    readonly property int barIslandHeight: 32
    readonly property int barWindowHeight: 32
    readonly property int barExclusiveZone: 32
    readonly property int popupGap: 10
    readonly property int barRadius: 0
    readonly property int popupRadius: 12
    readonly property int cardRadius: 9
    readonly property int pillRadius: 6

    // Typography
    readonly property string fontSans: "Noto Sans CJK SC"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Motion (high-refresh-rate 120-240Hz tuned, critically damped & crisp)
    readonly property int animInstant: 85
    readonly property int animFast: 130
    readonly property int animNormal: 190
    readonly property int animSlow: 260
    readonly property real springStiff: 5.5
    readonly property real springDamp: 0.42
}
