import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick

ShellRoot {
    id: root

    readonly property bool previewMode: Quickshell.env("QS_LOCK_PREVIEW") === "1"
    readonly property string userName: Quickshell.env("USER") || "glom"
    readonly property string displayName: root.userName.length > 0
        ? root.userName.charAt(0).toUpperCase() + root.userName.slice(1)
        : "Glom"
    readonly property string idleHint: ""

    // Shared auth & UI state across every monitor's LockSurface
    property string passwordText: ""
    property string statusText: root.idleHint
    property string statusKind: "idle" // "idle" | "checking" | "howdy" | "yubikey" | "error" | "caps"
    property bool pamBusy: false
    property bool failedPulse: false
    property bool capsLock: false
    property bool showPassword: false

    function triggerFailPulse() {
        root.failedPulse = false;
        failPulseReset.restart();
        root.failedPulse = true;
    }

    function handleSubmit() {
        if (root.previewMode) {
            previewResetTimer.stop();
            previewStepTimer.stop();
            if (root.passwordText === "") {
                root.pamBusy = true;
                root.statusKind = "howdy";
                root.statusText = "Howdy 人脸识别中...";
                previewStepTimer.restart();
            } else if (root.passwordText === "wrong") {
                root.pamBusy = false;
                root.statusKind = "error";
                root.statusText = "Login failed!";
                root.passwordText = "";
                root.triggerFailPulse();
                previewResetTimer.restart();
            } else {
                root.pamBusy = true;
                root.statusKind = "checking";
                root.statusText = "正在验证密码...";
                root.passwordText = "";
                previewResetTimer.restart();
            }
            return;
        }

        if (pam.active && pam.responseRequired) {
            const entered = root.passwordText;
            root.pamBusy = true;
            root.statusKind = entered === "" ? "howdy" : "checking";
            root.statusText = entered === ""
                ? "Howdy 人脸识别中..."
                : "正在验证密码...";
            root.passwordText = "";
            pam.respond(entered);
        } else if (!pam.active) {
            root.pamBusy = false;
            pam.start();
        }
    }

    function handlePowerAction(action) {
        if (root.previewMode) {
            root.statusKind = "idle";
            root.statusText = "预览模式：已模拟 " + action;
            previewResetTimer.restart();
            return;
        }
        Quickshell.execDetached(["systemctl", action]);
    }

    function refreshCapsLock() {
        capsCheckProc.running = false;
        capsCheckProc.running = true;
    }

    Process {
        id: capsCheckProc
        command: ["sh", "-c", "grep -q 1 /sys/class/leds/*::capslock/brightness 2>/dev/null && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.capsLock = text.trim() === "1";
            }
        }
    }

    Timer {
        id: capsRefreshTimer
        interval: 60
        repeat: false
        onTriggered: root.refreshCapsLock()
    }

    Timer {
        id: failPulseReset
        interval: 600
        repeat: false
        onTriggered: root.failedPulse = false
    }

    Timer {
        id: restartTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (!root.previewMode && !pam.active)
                pam.start();
        }
    }

    Timer {
        id: previewStepTimer
        interval: 1500
        repeat: false
        onTriggered: {
            root.statusKind = "yubikey";
            root.statusText = "请触摸 YubiKey";
            previewResetTimer.restart();
        }
    }

    Timer {
        id: previewResetTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root.pamBusy = false;
            root.statusKind = "idle";
            root.statusText = root.idleHint;
        }
    }

    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "quickshell-lock"
        user: root.userName

        onPamMessage: {
            const msg = (pam.message || "").trim();
            const lower = msg.toLowerCase();

            if (pam.responseRequired) {
                root.pamBusy = false;
                if (root.statusKind !== "error") {
                    root.statusKind = "idle";
                    root.statusText = root.idleHint;
                }
                return;
            }

            if (/(touch|device|fido|u2f|key)/.test(lower)) {
                root.statusKind = "yubikey";
                root.statusText = "请触摸 YubiKey";
            } else if (/(face|howdy|identify|camera|ir)/.test(lower)) {
                root.statusKind = "howdy";
                root.statusText = "Howdy 人脸识别中...";
            } else if (msg.length > 0) {
                root.statusText = msg;
            }
        }

        onCompleted: function(result) {
            if (result === PamResult.Success) {
                if (sessionLockLoader.item)
                    sessionLockLoader.item.locked = false;
                Qt.quit();
                return;
            }

            root.pamBusy = false;
            root.statusKind = "error";
            root.statusText = "Login failed!";
            root.passwordText = "";
            root.triggerFailPulse();
            restartTimer.interval = 200;
            restartTimer.restart();
        }

        onError: function(err) {
            root.pamBusy = false;
            root.statusKind = "error";
            root.statusText = "PAM 错误: " + PamError.toString(err);
            root.passwordText = "";
            root.triggerFailPulse();
            restartTimer.interval = 500;
            restartTimer.restart();
        }
    }

    // Real session lock (only instantiated when NOT in preview mode)
    LazyLoader {
        id: sessionLockLoader
        active: !root.previewMode

        component: WlSessionLock {
            id: sessionLock
            locked: true

            WlSessionLockSurface {
                color: "#0b0d17"

                LockSurface {
                    anchors.fill: parent
                    userName: root.userName
                    displayName: root.displayName
                    passwordText: root.passwordText
                    statusText: root.statusText
                    statusKind: root.statusKind
                    pamBusy: root.pamBusy
                    failedPulse: root.failedPulse
                    capsLock: root.capsLock
                    showPassword: root.showPassword
                    previewMode: false

                    onPasswordEdited: function(value) {
                        root.passwordText = value;
                        if (value.length > 0 && root.statusKind === "error") {
                            root.statusKind = "idle";
                            root.statusText = root.idleHint;
                        }
                    }
                    onSubmitRequested: root.handleSubmit()
                    onToggleShowPassword: root.showPassword = !root.showPassword
                    onPowerAction: function(action) { root.handlePowerAction(action); }
                    onCapsLockKeyPressed: capsRefreshTimer.restart()
                }
            }
        }
    }

    // Preview window for safe verification without locking the Wayland session
    LazyLoader {
        id: previewWindowLoader
        active: root.previewMode

        component: FloatingWindow {
            title: "Quickshell Lock Preview"
            implicitWidth: 1440
            implicitHeight: 900
            minimumSize: Qt.size(960, 600)
            color: "#0b0d17"

            LockSurface {
                anchors.fill: parent
                userName: root.userName
                displayName: root.displayName
                passwordText: root.passwordText
                statusText: root.statusText
                statusKind: root.statusKind
                pamBusy: root.pamBusy
                failedPulse: root.failedPulse
                capsLock: root.capsLock
                showPassword: root.showPassword
                previewMode: true

                onPasswordEdited: function(value) {
                    root.passwordText = value;
                    if (value.length > 0 && root.statusKind === "error") {
                        root.statusKind = "idle";
                        root.statusText = root.idleHint;
                    }
                }
                onSubmitRequested: root.handleSubmit()
                onToggleShowPassword: root.showPassword = !root.showPassword
                onPowerAction: function(action) { root.handlePowerAction(action); }
                onCapsLockKeyPressed: capsRefreshTimer.restart()
            }
        }
    }

    Component.onCompleted: {
        root.refreshCapsLock();
        if (!root.previewMode)
            pam.start();
    }
}
