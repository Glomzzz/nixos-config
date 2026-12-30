import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string userName: "glom"
    property string displayName: "Glom"
    property string passwordText: ""
    property string statusText: ""
    property string statusKind: "idle" // "idle" | "checking" | "howdy" | "yubikey" | "error" | "caps"
    property bool pamBusy: false
    property bool failedPulse: false
    property bool capsLock: false
    property bool showPassword: false
    property bool previewMode: false

    signal passwordEdited(string value)
    signal submitRequested()
    signal toggleShowPassword()
    signal powerAction(string action)
    signal capsLockKeyPressed()

    readonly property string primaryWallpaper: "file://" + Quickshell.env("HOME") + "/.local/share/quickshell/lock-wallpaper.jpg"
    readonly property string fallbackWallpaper: "file://" + Quickshell.env("HOME") + "/nixos-config/assets/e022.jpg"
    property bool wallpaperReady: false
    property bool usedFallback: false

    readonly property string fontFamily: "Noto Sans CJK SC"
    readonly property color headerColor: "#b4befe"
    readonly property color timeColor: "#e6ecff"
    readonly property color dateColor: "#a6adc8"
    readonly property color formBgColor: "#0b0d17"
    readonly property color fieldBgColor: Qt.rgba(17 / 255, 17 / 255, 27 / 255, 0.55)
    readonly property color fieldTextColor: "#cdd6f4"
    readonly property color accentBlue: "#89b4fa"
    readonly property color accentLavender: "#b4befe"
    readonly property color accentGreen: "#a6e3a1"
    readonly property color accentYellow: "#f9e2af"
    readonly property color accentRed: "#f38ba8"
    readonly property color buttonTextColor: "#11111b"

    readonly property int fieldWidth: Math.min(340, Math.max(260, Math.round(formArea.width * 0.56)))
    readonly property int fieldHeight: 46
    readonly property int fieldRadius: 20

    readonly property color activeBorderColor: {
        if (root.failedPulse || root.statusKind === "error")
            return root.accentRed;
        if (root.statusKind === "checking")
            return root.accentGreen;
        if (root.statusKind === "howdy" || root.statusKind === "yubikey" || root.statusKind === "caps" || root.capsLock)
            return root.accentYellow;
        return root.accentBlue;
    }

    readonly property color statusColor: {
        if (root.failedPulse || root.statusKind === "error")
            return root.accentRed;
        if (root.statusKind === "checking")
            return root.accentGreen;
        if (root.statusKind === "howdy" || root.statusKind === "yubikey" || root.statusKind === "caps")
            return root.accentYellow;
        return root.dateColor;
    }

    readonly property bool statusBannerActive: root.statusKind !== "idle" || root.capsLock || root.statusText.length > 0
    readonly property string computedStatusText: root.statusKind === "idle" && root.capsLock
        ? "Caps Lock is on"
        : root.statusText
    readonly property color computedStatusColor: root.statusKind === "idle" && root.capsLock
        ? root.accentYellow
        : root.statusColor
    readonly property bool computedStatusItalic: root.statusKind === "error" || (root.statusKind === "idle" && root.capsLock)

    // Preserve last active banner content across the exit fade/slide so it never blanks out mid-transition.
    property string cachedStatusText: ""
    property color cachedStatusColor: root.dateColor
    property string cachedStatusKind: "idle"
    property bool cachedStatusItalic: false

    // High-refresh entrance animation properties (compositor-friendly opacity + Translate only).
    property real sidebarOpacity: 0.0
    property real sidebarSlideX: -28
    property real clockOpacity: 0.0
    property real clockSlideY: 14
    property real inputOpacity: 0.0
    property real inputSlideY: 16
    property real powerOpacity: 0.0
    property real powerSlideY: 12

    function syncStatusBanner() {
        if (root.statusBannerActive) {
            root.cachedStatusText = root.computedStatusText;
            root.cachedStatusColor = root.computedStatusColor;
            root.cachedStatusKind = root.statusKind;
            root.cachedStatusItalic = root.computedStatusItalic;
        }
    }

    onStatusBannerActiveChanged: syncStatusBanner()
    onStatusTextChanged: syncStatusBanner()
    onStatusKindChanged: syncStatusBanner()
    onCapsLockChanged: syncStatusBanner()

    readonly property string placeholderText: {
        if (root.statusKind === "howdy")
            return "Scanning face...";
        if (root.statusKind === "yubikey")
            return "Touch YubiKey...";
        if (root.statusKind === "checking")
            return "Verifying...";
        return "Password";
    }

    component TintedIcon: Item {
        id: iconRoot
        property url source
        property color color: "#cdd6f4"

        Behavior on color {
            ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        Image {
            id: rawImg
            anchors.fill: parent
            source: iconRoot.source
            sourceSize.width: Math.max(32, Math.round(iconRoot.width * 2))
            sourceSize.height: Math.max(32, Math.round(iconRoot.height * 2))
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            visible: false
        }

        MultiEffect {
            anchors.fill: rawImg
            source: rawImg
            colorization: 1.0
            colorizationColor: iconRoot.color
        }
    }

    component PowerActionButton: Item {
        id: pBtn
        property string iconSource
        property string label
        property string action
        signal clicked()

        width: 68
        height: 70
        scale: pArea.pressed ? 0.96 : (pArea.containsMouse ? 1.05 : 1.0)
        transform: Translate {
            y: pArea.containsMouse && !pArea.pressed ? -2 : 0
            Behavior on y {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
        }

        Behavior on scale {
            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
        }

        MouseArea {
            id: pArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pBtn.clicked()
        }

        Column {
            anchors.centerIn: parent
            spacing: 8

            TintedIcon {
                width: 42
                height: 42
                anchors.horizontalCenter: parent.horizontalCenter
                source: pBtn.iconSource
                color: pArea.containsMouse ? root.accentLavender : root.fieldTextColor
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: pBtn.label
                color: pArea.containsMouse ? root.accentLavender : root.fieldTextColor
                font.family: root.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium

                Behavior on color {
                    ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    ParallelAnimation {
        id: enterAnim

        NumberAnimation {
            target: root
            property: "sidebarOpacity"
            from: 0.0
            to: 1.0
            duration: 280
            easing.type: Easing.OutQuint
        }
        NumberAnimation {
            target: root
            property: "sidebarSlideX"
            from: -28
            to: 0
            duration: 280
            easing.type: Easing.OutQuint
        }

        SequentialAnimation {
            PauseAnimation { duration: 45 }
            ParallelAnimation {
                NumberAnimation { target: root; property: "clockOpacity"; from: 0.0; to: 1.0; duration: 280; easing.type: Easing.OutQuint }
                NumberAnimation { target: root; property: "clockSlideY"; from: 14; to: 0; duration: 280; easing.type: Easing.OutQuint }
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 95 }
            ParallelAnimation {
                NumberAnimation { target: root; property: "inputOpacity"; from: 0.0; to: 1.0; duration: 280; easing.type: Easing.OutQuint }
                NumberAnimation { target: root; property: "inputSlideY"; from: 16; to: 0; duration: 280; easing.type: Easing.OutQuint }
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 140 }
            ParallelAnimation {
                NumberAnimation { target: root; property: "powerOpacity"; from: 0.0; to: 1.0; duration: 260; easing.type: Easing.OutQuint }
                NumberAnimation { target: root; property: "powerSlideY"; from: 12; to: 0; duration: 260; easing.type: Easing.OutQuint }
            }
        }
    }

    property real shakeOffset: 0

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: root; property: "shakeOffset"; to: -9; duration: 48; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 9; duration: 64; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: -6; duration: 56; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 6; duration: 56; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: 48; easing.type: Easing.OutQuad }
    }

    onFailedPulseChanged: {
        if (root.failedPulse)
            shakeAnim.restart();
    }

    Connections {
        target: root
        function onPasswordTextChanged() {
            if (passwordInput.text !== root.passwordText)
                passwordInput.text = root.passwordText;
        }
        function onStatusKindChanged() {
            if (root.statusKind === "idle" || root.statusKind === "error")
                passwordInput.forceActiveFocus();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.formBgColor
    }

    Process {
        id: wallpaperProbe
        command: ["sh", "-c", "test -f \"$HOME/.local/share/quickshell/lock-wallpaper.jpg\" && echo primary || echo fallback"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.usedFallback = text.trim() !== "primary";
                root.wallpaperReady = true;
            }
        }
    }

    // Fullscreen sharp wallpaper (right 60% shows the glowing blue planet edge unblurred)
    Image {
        id: backgroundImage
        anchors.fill: parent
        source: root.wallpaperReady ? (root.usedFallback ? root.fallbackWallpaper : root.primaryWallpaper) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        mipmap: true
        onStatusChanged: {
            if (status === Image.Error && !root.usedFallback)
                root.usedFallback = true;
            else if (status === Image.Ready)
                blurMask.scheduleUpdate();
        }
    }

    // Left 40% frosted-glass column mirroring sddm-astronaut-theme Main.qml
    Item {
        id: formArea
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width / 2.5
        clip: true
        opacity: root.sidebarOpacity
        transform: Translate { x: root.sidebarSlideX }

        onWidthChanged: blurMask.scheduleUpdate()
        onHeightChanged: blurMask.scheduleUpdate()

        // Wallpaper is static, so capturing once instead of live-blurring every frame avoids continuous 48px blur passes
        ShaderEffectSource {
            id: blurMask
            anchors.fill: parent
            sourceItem: backgroundImage
            sourceRect: Qt.rect(0, 0, formArea.width, formArea.height)
            live: false
        }

        MultiEffect {
            id: frostedBlur
            anchors.fill: parent
            source: blurMask
            blurEnabled: true
            autoPaddingEnabled: false
            blur: 1.0
            blurMax: 48
        }

        Rectangle {
            anchors.fill: parent
            color: root.formBgColor
            opacity: 0.30
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: root.accentLavender
            opacity: 0.08
        }

        MouseArea {
            anchors.fill: parent
            onClicked: passwordInput.forceActiveFocus()
        }

        SystemClock {
            id: sysClock
            precision: SystemClock.Minutes
        }

        Column {
            id: mainColumn
            anchors.centerIn: parent
            width: parent.width
            spacing: 0

            // Clock block (Clock.qml parity)
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4
                opacity: root.clockOpacity
                transform: Translate { y: root.clockSlideY }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Welcome back, " + root.displayName
                    color: root.headerColor
                    font.family: root.fontFamily
                    font.pixelSize: Math.max(26, Math.min(38, Math.round(root.height * 0.035)))
                    font.weight: Font.Medium
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(sysClock.date, "HH:mm")
                    color: root.timeColor
                    font.family: root.fontFamily
                    font.pixelSize: Math.max(84, Math.min(120, Math.round(root.height * 0.114)))
                    font.weight: Font.Bold
                    font.letterSpacing: -2
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: sysClock.date.toLocaleDateString(Qt.locale("en_US"), "dddd d MMMM")
                    color: root.dateColor
                    font.family: root.fontFamily
                    font.pixelSize: Math.max(18, Math.min(24, Math.round(root.height * 0.022)))
                    font.weight: Font.Bold
                }
            }

            Item { width: 1; height: Math.max(28, Math.round(root.height * 0.044)) }

            // Input stack (Input.qml parity)
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.fieldWidth
                spacing: 0
                opacity: root.inputOpacity
                transform: Translate { y: root.inputSlideY }

                // Subtle transient status / Caps Lock / error slot mirroring errorMessageField.
                // Completely hidden in resting idle state so the lock screen stays spotless.
                Item {
                    width: parent.width
                    height: 22

                    Row {
                        id: statusBanner
                        anchors.centerIn: parent
                        spacing: 6
                        property real showProgress: root.statusBannerActive ? 1.0 : 0.0
                        opacity: showProgress
                        visible: showProgress > 0.002
                        transform: Translate { y: (1.0 - statusBanner.showProgress) * 6 }

                        Behavior on showProgress {
                            NumberAnimation {
                                duration: root.statusBannerActive ? 180 : 140
                                easing.type: root.statusBannerActive ? Easing.OutQuint : Easing.InCubic
                            }
                        }

                        TintedIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            visible: root.cachedStatusKind === "howdy"
                            source: Qt.resolvedUrl("icons/face-id.svg")
                            color: root.cachedStatusColor
                            SequentialAnimation on opacity {
                                running: root.statusBannerActive && root.cachedStatusKind === "howdy"
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.45; duration: 550; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 550; easing.type: Easing.InOutSine }
                            }
                            onVisibleChanged: if (!visible) opacity = 0.92
                        }

                        TintedIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            visible: root.cachedStatusKind === "yubikey"
                            source: Qt.resolvedUrl("icons/yubikey.svg")
                            color: root.cachedStatusColor
                            SequentialAnimation on opacity {
                                running: root.statusBannerActive && root.cachedStatusKind === "yubikey"
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.45; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                            }
                            onVisibleChanged: if (!visible) opacity = 0.92
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.cachedStatusText
                            color: root.cachedStatusColor
                            font.family: root.fontFamily
                            font.pixelSize: 12
                            font.italic: root.cachedStatusItalic
                            font.weight: Font.Medium

                            Behavior on color {
                                ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }

                Item { width: 1; height: 8 }

                // User pill
                Rectangle {
                    width: parent.width
                    height: root.fieldHeight
                    radius: root.fieldRadius
                    color: root.fieldBgColor
                    border.width: 1
                    border.color: Qt.rgba(180 / 255, 190 / 255, 254 / 255, 0.14)

                    TintedIcon {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 15
                        height: 15
                        source: Qt.resolvedUrl("icons/user.svg")
                        color: root.accentBlue
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.displayName
                        color: root.fieldTextColor
                        font.family: root.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                }

                Item { width: 1; height: 14 }

                // Password input pill (with horizontal shake transform on failure)
                Rectangle {
                    id: passwordPill
                    width: parent.width
                    height: root.fieldHeight
                    radius: root.fieldRadius
                    color: root.fieldBgColor
                    border.width: 2
                    border.color: root.activeBorderColor
                    transform: Translate { x: root.shakeOffset }

                    Behavior on border.color {
                        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    // Soft outer focus halo with smooth glow/scale transition
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: root.fieldRadius + 3
                        color: "transparent"
                        border.width: 3
                        border.color: Qt.rgba(
                            root.activeBorderColor.r,
                            root.activeBorderColor.g,
                            root.activeBorderColor.b,
                            0.18
                        )
                        property bool active: passwordInput.activeFocus || root.statusKind !== "idle"
                        opacity: active ? 1.0 : 0.0
                        scale: active ? 1.0 : 0.985
                        visible: opacity > 0.002

                        Behavior on opacity {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                    }

                    // Clickable eye / eye-off toggle
                    Item {
                        id: eyeToggle
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34
                        z: 2
                        scale: eyeMouse.pressed ? 0.92 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 17
                            color: Qt.rgba(180 / 255, 190 / 255, 254 / 255, eyeMouse.containsMouse ? 0.12 : 0.0)

                            Behavior on color {
                                ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Qt.resolvedUrl(root.showPassword ? "icons/eye.svg" : "icons/eye-off.svg")
                            color: eyeMouse.containsMouse ? root.accentLavender : root.accentBlue
                        }

                        MouseArea {
                            id: eyeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.toggleShowPassword();
                                passwordInput.forceActiveFocus();
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.placeholderText
                        color: root.dateColor
                        font.family: root.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        opacity: passwordInput.text.length === 0 ? 0.92 : 0.0
                        visible: opacity > 0.002

                        Behavior on opacity {
                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                        }
                    }

                    TextInput {
                        id: passwordInput
                        anchors.fill: parent
                        anchors.leftMargin: 44
                        anchors.rightMargin: 44
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        color: root.fieldTextColor
                        font.family: root.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        passwordMaskDelay: 0
                        clip: true
                        focus: true
                        cursorVisible: text.length > 0 && activeFocus
                        selectionColor: root.accentBlue
                        selectedTextColor: root.buttonTextColor

                        onTextEdited: root.passwordEdited(text)
                        onAccepted: root.submitRequested()
                        Keys.onPressed: function(event) {
                            if (event.key === Qt.Key_CapsLock)
                                root.capsLockKeyPressed();
                        }
                    }
                }

                Item { width: 1; height: 24 }

                // Unlock pill button (clickable even when empty -> Howdy/YubiKey)
                Rectangle {
                    id: unlockButton
                    width: parent.width
                    height: root.fieldHeight
                    radius: root.fieldRadius
                    scale: unlockMouse.pressed ? 0.96 : (unlockMouse.containsMouse ? 1.015 : 1.0)
                    color: {
                        if (root.statusKind === "checking")
                            return root.accentGreen;
                        if (unlockMouse.pressed)
                            return Qt.darker(root.accentBlue, 1.08);
                        if (unlockMouse.containsMouse)
                            return Qt.lighter(root.accentBlue, 1.12);
                        return root.accentBlue;
                    }

                    Behavior on scale {
                        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                    }

                    Behavior on color {
                        ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    // Soft hover glow halo around the pill button
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: root.fieldRadius + 3
                        color: "transparent"
                        border.width: 3
                        border.color: Qt.rgba(
                            unlockButton.color.r,
                            unlockButton.color.g,
                            unlockButton.color.b,
                            0.22
                        )
                        opacity: unlockMouse.containsMouse || root.statusKind === "checking" ? 1.0 : 0.0
                        Behavior on opacity {
                            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.statusKind === "checking" ? "Unlocking..." : "Unlock"
                        color: root.buttonTextColor
                        font.family: root.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        id: unlockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.submitRequested();
                            passwordInput.forceActiveFocus();
                        }
                    }
                }
            }

            Item { width: 1; height: Math.max(46, Math.round(root.height * 0.068)) }

            // Bottom SystemButtons row (SystemButtons.qml parity)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 24
                opacity: root.powerOpacity
                transform: Translate { y: root.powerSlideY }

                PowerActionButton {
                    iconSource: Qt.resolvedUrl("icons/shutdown.svg")
                    label: "Shutdown"
                    action: "poweroff"
                    onClicked: root.powerAction(action)
                }

                PowerActionButton {
                    iconSource: Qt.resolvedUrl("icons/reboot.svg")
                    label: "Reboot"
                    action: "reboot"
                    onClicked: root.powerAction(action)
                }

                PowerActionButton {
                    iconSource: Qt.resolvedUrl("icons/suspend.svg")
                    label: "Suspend"
                    action: "suspend"
                    onClicked: root.powerAction(action)
                }

                PowerActionButton {
                    iconSource: Qt.resolvedUrl("icons/hibernate.svg")
                    label: "Hibernate"
                    action: "hibernate"
                    onClicked: root.powerAction(action)
                }
            }
        }
    }

    Component.onCompleted: {
        wallpaperProbe.running = true;
        root.syncStatusBanner();
        passwordInput.text = root.passwordText;
        passwordInput.forceActiveFocus();
        enterAnim.start();
    }
}
