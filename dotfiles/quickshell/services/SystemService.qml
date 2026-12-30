import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower

Item {
    id: root

    // Host identity (runtime discovery, never hardcoded host-name branching)
    property string hostname: "NixOS"

    // Battery (UPower displayDevice)
    readonly property UPowerDevice batteryDev: UPower.displayDevice
    readonly property bool hasBattery: batteryDev !== null && batteryDev.ready && batteryDev.isLaptopBattery
    readonly property int batteryPercent: hasBattery ? Math.max(0, Math.min(100, Math.round(batteryDev.percentage * 100))) : 0
    readonly property bool batteryCharging: hasBattery && (batteryDev.state === UPowerDeviceState.Charging || batteryDev.state === UPowerDeviceState.FullyCharged || batteryDev.state === UPowerDeviceState.PendingCharge)
    readonly property bool batteryWarning: hasBattery && !batteryCharging && batteryPercent <= 30 && batteryPercent > 15
    readonly property bool batteryCritical: hasBattery && !batteryCharging && batteryPercent <= 15

    // Backlight (runtime /sys/class/backlight check)
    property bool hasBacklight: false
    property int brightnessPercent: 100

    // Asus Power Profile (runtime asusctl check)
    property bool hasAsusProfile: false
    property string powerProfile: "Balanced"

    // Prevent Lock (systemd-inhibit toggle via shell-idle-inhibit)
    property bool preventLockActive: false

    // CPU usage, temperature & memory/uptime/load telemetry
    property int cpuPercent: 0
    property int cpuTempC: 0
    property bool hasTempSensor: false
    property string tempSensorPath: ""
    property real _prevCpuTotal: 0
    property real _prevCpuIdle: 0

    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property int ramPercent: 0
    property int swapPercent: 0
    property string uptimeText: ""
    property string loadAvg: ""
    property var topProcesses: []

    // 60-sample rolling history arrays (fresh copy assigned on every update for Sparkline)
    readonly property int historyMax: 60
    property var cpuHistory: []
    property var ramHistory: []
    property var netRxHistory: []
    property var netTxHistory: []

    // Netspeed (shell-netspeed stream)
    property string netDown: " 0.0  B"
    property string netUp: " 0.0  B"
    property real netDownKib: 0
    property real netUpKib: 0
    property string netTooltip: ""
    property bool hasNetSpeed: false

    // keyd layer (shell-keyd-layer stream)
    property string keydLayerText: ""
    property string keydLayerTooltip: ""

    // Weather (shell-weather periodic)
    property bool weatherAvailable: false
    property string weatherTempText: ""
    property string weatherDesc: "Weather unavailable"
    property string weatherUpdated: ""
    property string weatherIcon: "cloud-off"
    property int weatherWmo: -1

    // Wi-Fi status (nmcli)
    property bool wifiConnected: false
    property string wifiLabel: "Disconnected"

    // Bluetooth (native Quickshell.Bluetooth)
    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: btAdapter !== null
    readonly property bool btEnabled: btAdapter !== null && btAdapter.enabled
    readonly property var btDevices: {
        const out = [];
        if (!btAdapter || !btAdapter.devices || !btAdapter.devices.values)
            return out;
        const devs = btAdapter.devices.values;
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i];
            if (d && (d.paired || d.connected))
                out.push(d);
        }
        out.sort((a, b) => {
            if (!!a.connected !== !!b.connected)
                return a.connected ? -1 : 1;
            const na = String(a.name || a.deviceName || "");
            const nb = String(b.name || b.deviceName || "");
            return na.localeCompare(nb);
        });
        return out;
    }
    readonly property var btConnectedDevices: {
        const out = [];
        for (let i = 0; i < btDevices.length; i++) {
            if (btDevices[i] && btDevices[i].connected)
                out.push(btDevices[i]);
        }
        return out;
    }
    readonly property int btConnectedCount: btConnectedDevices.length
    readonly property string btPrimaryName: {
        if (!btEnabled)
            return "Off";
        if (btConnectedCount === 0)
            return "On";
        const d = btConnectedDevices[0];
        return d.name || d.deviceName || (btConnectedCount + " connected");
    }

    function pushSample(arr, value) {
        const next = arr.slice();
        next.push(value);
        if (next.length > historyMax)
            next.splice(0, next.length - historyMax);
        return next;
    }

    function parseSpeedToKib(raw) {
        const m = String(raw || "").trim().match(/([0-9.]+)\s*(B|KB|MB|GB|TB|EB)/i);
        if (!m)
            return 0;
        const val = parseFloat(m[1]) || 0;
        const unit = m[2].toUpperCase();
        if (unit === "B")
            return val / 1024.0;
        if (unit === "KB")
            return val;
        if (unit === "MB")
            return val * 1024.0;
        if (unit === "GB")
            return val * 1024.0 * 1024.0;
        return val * 1024.0 * 1024.0 * 1024.0;
    }

    function formatSpeedKib(kib) {
        if (kib >= 1024)
            return (kib / 1024.0).toFixed(1) + " MB/s";
        return kib.toFixed(kib >= 10 ? 0 : 1) + " KB/s";
    }

    function wmoToIcon(code) {
        if (code === 0)
            return "sun";
        if (code === 1 || code === 2)
            return "cloud-sun";
        if (code === 3)
            return "cloud";
        if (code === 45 || code === 48)
            return "cloud-fog";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "cloud-rain";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "cloud-snow";
        if (code === 95 || code === 96 || code === 99)
            return "cloud-lightning";
        return "cloud";
    }

    function setPowerProfile(profile) {
        powerProfile = profile;
        Quickshell.execDetached(["sh", "-c", "command -v shell-set-profile >/dev/null 2>&1 && exec shell-set-profile '" + profile + "'"]);
        asusRefreshTimer.restart();
    }

    function togglePreventLock() {
        preventLockActive = !preventLockActive;
        Quickshell.execDetached(["sh", "-c", "command -v shell-idle-inhibit >/dev/null 2>&1 && exec shell-idle-inhibit"]);
        inhibitRefreshTimer.restart();
    }

    function refreshBrightness() {
        if (hasBacklight && !briReadProc.running)
            briReadProc.running = true;
    }

    function setBrightness(pct) {
        if (!hasBacklight)
            return;
        const clamped = Math.max(1, Math.min(100, Math.round(pct)));
        brightnessPercent = clamped;
        Quickshell.execDetached(["brightnessctl", "set", clamped + "%"]);
    }

    function toggleBluetooth() {
        if (btAdapter)
            btAdapter.enabled = !btAdapter.enabled;
        else
            openBluetoothManager();
    }

    function toggleBluetoothDevice(device) {
        if (!device)
            return;
        try {
            device.connected = !device.connected;
        } catch (e) {
            openBluetoothManager();
        }
    }

    function openNetworkEditor() {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", "nm-connection-editor"]);
    }

    function openBluetoothManager() {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", "blueman-manager"]);
    }

    function openClipboardHistory() {
        Quickshell.execDetached(["clipboard-history"]);
    }

    function openAppLauncher() {
        Quickshell.execDetached(["app-launcher"]);
    }

    function openScreenshot() {
        Quickshell.execDetached(["screenshot-annotate"]);
    }

    function refreshNetwork() {
        if (!wifiProc.running)
            wifiProc.running = true;
    }

    function refreshInhibitStatus() {
        if (!inhibitStatusProc.running)
            inhibitStatusProc.running = true;
    }

    function refreshTopProcesses() {
        if (!topProc.running)
            topProc.running = true;
    }

    // Hostname
    FileView {
        id: hostnameFile
        path: "/etc/hostname"
        blockLoading: false
        onLoaded: {
            const raw = String(text() || "").trim();
            if (raw.length > 0)
                root.hostname = raw.charAt(0).toUpperCase() + raw.slice(1);
        }
    }

    // CPU usage from /proc/stat
    FileView {
        id: cpuFile
        path: "/proc/stat"
        blockLoading: false
        onLoaded: {
            const first = String(text() || "").split("\n")[0] || "";
            const parts = first.trim().split(/\s+/);
            if (parts.length < 5 || parts[0] !== "cpu")
                return;
            let total = 0;
            for (let i = 1; i < parts.length; i++)
                total += parseInt(parts[i], 10) || 0;
            const idle = (parseInt(parts[4], 10) || 0) + (parseInt(parts[5], 10) || 0);
            if (root._prevCpuTotal > 0 && total > root._prevCpuTotal) {
                const dt = total - root._prevCpuTotal;
                const di = idle - root._prevCpuIdle;
                const pct = Math.max(0, Math.min(100, Math.round(100 * (dt - di) / dt)));
                root.cpuPercent = pct;
                root.cpuHistory = root.pushSample(root.cpuHistory, pct);
            }
            root._prevCpuTotal = total;
            root._prevCpuIdle = idle;
        }
    }

    // Memory / Swap from /proc/meminfo
    FileView {
        id: memFile
        path: "/proc/meminfo"
        blockLoading: false
        onLoaded: {
            const lines = String(text() || "").split("\n");
            let memTotal = 0;
            let memAvail = 0;
            let swapTotal = 0;
            let swapFree = 0;
            for (let i = 0; i < lines.length; i++) {
                const m = lines[i].match(/^(\w+):\s+(\d+)/);
                if (!m)
                    continue;
                const kb = parseInt(m[2], 10) || 0;
                if (m[1] === "MemTotal")
                    memTotal = kb;
                else if (m[1] === "MemAvailable")
                    memAvail = kb;
                else if (m[1] === "SwapTotal")
                    swapTotal = kb;
                else if (m[1] === "SwapFree")
                    swapFree = kb;
            }
            if (memTotal > 0) {
                const usedKb = Math.max(0, memTotal - memAvail);
                const pct = Math.max(0, Math.min(100, Math.round((usedKb / memTotal) * 100)));
                root.ramTotalGb = Math.round((memTotal / 1048576.0) * 10) / 10;
                root.ramUsedGb = Math.round((usedKb / 1048576.0) * 10) / 10;
                root.ramPercent = pct;
                root.ramHistory = root.pushSample(root.ramHistory, pct);
            }
            if (swapTotal > 0)
                root.swapPercent = Math.max(0, Math.min(100, Math.round(((swapTotal - swapFree) / swapTotal) * 100)));
            else
                root.swapPercent = 0;
        }
    }

    // Uptime
    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        blockLoading: false
        onLoaded: {
            const secs = Math.floor(parseFloat(String(text() || "").trim().split(/\s+/)[0]) || 0);
            const days = Math.floor(secs / 86400);
            const hrs = Math.floor((secs % 86400) / 3600);
            const mins = Math.floor((secs % 3600) / 60);
            if (days > 0)
                root.uptimeText = days + "d " + hrs + "h " + mins + "m";
            else if (hrs > 0)
                root.uptimeText = hrs + "h " + mins + "m";
            else
                root.uptimeText = mins + "m";
        }
    }

    // Load average
    FileView {
        id: loadFile
        path: "/proc/loadavg"
        blockLoading: false
        onLoaded: {
            const parts = String(text() || "").trim().split(/\s+/);
            if (parts.length >= 3)
                root.loadAvg = parts[0] + " · " + parts[1] + " · " + parts[2];
        }
    }

    // CPU temperature sensor file (discovered dynamically below)
    FileView {
        id: tempFile
        path: root.tempSensorPath
        blockLoading: false
        onLoaded: {
            if (!root.tempSensorPath)
                return;
            const raw = parseInt(String(text() || "").trim(), 10);
            if (!isNaN(raw)) {
                root.cpuTempC = raw > 1000 ? Math.round(raw / 1000) : raw;
                root.hasTempSensor = true;
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            cpuFile.reload();
            memFile.reload();
            uptimeFile.reload();
            loadFile.reload();
            if (root.tempSensorPath)
                tempFile.reload();
        }
    }

    // Top 5 CPU processes (invoked on demand by SystemMonitorPopup)
    Process {
        id: topProc
        command: ["sh", "-c", "ps -eo pid,comm,%cpu,%mem --sort=-%cpu --no-headers | head -n 5"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line)
                        continue;
                    const m = line.match(/^(\d+)\s+(.+?)\s+([0-9.]+)\s+([0-9.]+)$/);
                    if (m) {
                        list.push({
                            pid: m[1],
                            name: m[2],
                            cpu: m[3],
                            mem: m[4]
                        });
                    }
                }
                root.topProcesses = list;
            }
        }
    }

    // Probe CPU temperature sensor once at startup
    Process {
        command: [
            "sh", "-c",
            "for f in /sys/devices/platform/coretemp.0/hwmon/hwmon*/temp1_input; do [ -r \"$f\" ] && echo \"$f\" && exit 0; done; "
            + "for d in /sys/class/hwmon/hwmon*; do "
            + "  n=$(cat \"$d/name\" 2>/dev/null); "
            + "  if [ \"$n\" = coretemp ] || [ \"$n\" = k10temp ] || [ \"$n\" = zenpower ]; then "
            + "    [ -r \"$d/temp1_input\" ] && echo \"$d/temp1_input\" && exit 0; "
            + "  fi; "
            + "done; "
            + "for z in /sys/class/thermal/thermal_zone*; do "
            + "  [ \"$(cat \"$z/type\" 2>/dev/null)\" = x86_pkg_temp ] && [ -r \"$z/temp\" ] && echo \"$z/temp\" && exit 0; "
            + "done; exit 0"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p) {
                    root.tempSensorPath = p;
                    tempFile.reload();
                }
            }
        }
    }

    // Probe backlight presence once at startup
    Process {
        command: ["sh", "-c", "ls -A /sys/class/backlight 2>/dev/null | head -n1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").trim() !== "") {
                    root.hasBacklight = true;
                    root.refreshBrightness();
                }
            }
        }
    }

    Process {
        id: briReadProc
        command: ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 && brightnessctl -m || true"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").trim().split(",");
                if (parts.length >= 4) {
                    const v = parseInt(parts[3].replace("%", ""), 10);
                    if (!isNaN(v))
                        root.brightnessPercent = Math.max(0, Math.min(100, v));
                }
            }
        }
    }

    // Probe Asus power profile
    Process {
        id: asusProbeProc
        command: ["sh", "-c", "command -v asusctl >/dev/null 2>&1 && asusctl profile get || exit 1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const out = String(text || "").trim();
                const m = out.match(/(Quiet|Balanced|Performance)/i);
                if (m) {
                    const raw = m[1].toLowerCase();
                    root.powerProfile = raw.charAt(0).toUpperCase() + raw.slice(1);
                }
            }
        }
        onExited: (code, status) => {
            root.hasAsusProfile = (code === 0);
        }
    }

    Timer {
        id: asusRefreshTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.hasAsusProfile && !asusProbeProc.running)
                asusProbeProc.running = true;
        }
    }

    // Prevent lock status
    Process {
        id: inhibitStatusProc
        command: ["sh", "-c", "systemctl --user --quiet is-active quickshell-prevent-lock.service && echo active || echo inactive"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.preventLockActive = String(text || "").trim() === "active";
            }
        }
    }

    Timer {
        id: inhibitRefreshTimer
        interval: 350
        repeat: false
        onTriggered: root.refreshInhibitStatus()
    }

    // Wi-Fi / primary link status via nmcli
    Process {
        id: wifiProc
        command: ["sh", "-c", "command -v nmcli >/dev/null 2>&1 && nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status || true"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                let connected = false;
                let label = "Disconnected";
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split(":");
                    if (parts.length >= 4 && parts[2] === "connected" && parts[1] !== "loopback" && parts[1] !== "wifi-p2p") {
                        if (parts[1] === "wifi") {
                            connected = true;
                            label = parts.slice(3).join(":") || "Connected";
                            break;
                        } else if (!connected && parts[1] === "ethernet") {
                            connected = true;
                            label = "Ethernet";
                        }
                    }
                }
                root.wifiConnected = connected;
                root.wifiLabel = label;
            }
        }
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: root.refreshNetwork()
    }

    // keyd layer stream (graceful no-op if shell-keyd-layer is not yet deployed)
    Process {
        id: keydProc
        command: ["sh", "-c", "command -v shell-keyd-layer >/dev/null 2>&1 && exec shell-keyd-layer || exit 0"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const obj = JSON.parse(String(line).trim());
                    root.keydLayerText = obj.text || "";
                    root.keydLayerTooltip = obj.tooltip || "";
                } catch (e) {}
            }
        }
        onExited: (code, status) => keydRetryTimer.restart()
    }

    Timer {
        id: keydRetryTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!keydProc.running)
                keydProc.running = true;
        }
    }

    // Netspeed stream (graceful no-op if shell-netspeed is not yet deployed)
    Process {
        id: netProc
        command: ["sh", "-c", "command -v shell-netspeed >/dev/null 2>&1 && exec shell-netspeed || exit 0"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const obj = JSON.parse(String(line).trim());
                    const rows = String(obj.text || "").split("\n");
                    if (rows.length >= 2) {
                        const downStr = rows[0].replace(/^[↓\s]+/, "");
                        const upStr = rows[1].replace(/^[↑\s]+/, "");
                        root.netDown = downStr;
                        root.netUp = upStr;
                        root.netDownKib = root.parseSpeedToKib(downStr);
                        root.netUpKib = root.parseSpeedToKib(upStr);
                        root.netRxHistory = root.pushSample(root.netRxHistory, root.netDownKib);
                        root.netTxHistory = root.pushSample(root.netTxHistory, root.netUpKib);
                        root.hasNetSpeed = true;
                    }
                    root.netTooltip = obj.tooltip || "";
                } catch (e) {}
            }
        }
        onExited: (code, status) => netRetryTimer.restart()
    }

    Timer {
        id: netRetryTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!netProc.running)
                netProc.running = true;
        }
    }

    // Weather periodic fetch (graceful if shell-weather is not yet deployed)
    Process {
        id: weatherProc
        command: ["sh", "-c", "command -v shell-weather >/dev/null 2>&1 && exec shell-weather || exit 0"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (!raw)
                    return;
                try {
                    const obj = JSON.parse(raw);
                    if (obj.class === "unavailable" || !obj.text) {
                        root.weatherAvailable = false;
                        root.weatherTempText = "";
                        root.weatherDesc = obj.tooltip || "Weather unavailable";
                        root.weatherIcon = "cloud-off";
                        return;
                    }
                    const tempMatch = String(obj.text).match(/(-?\d+°C)/);
                    root.weatherTempText = tempMatch ? tempMatch[1] : String(obj.text).trim();
                    const tipLines = String(obj.tooltip || "").split("\n");
                    root.weatherDesc = tipLines[0] || "Kuala Lumpur";
                    root.weatherUpdated = tipLines.length >= 3 ? tipLines[2] : "";
                    const wmoMatch = String(obj.tooltip || "").match(/WMO\s+(\d+)/);
                    root.weatherWmo = wmoMatch ? parseInt(wmoMatch[1], 10) : -1;
                    root.weatherIcon = root.wmoToIcon(root.weatherWmo);
                    root.weatherAvailable = true;
                } catch (e) {
                    root.weatherAvailable = false;
                }
            }
        }
    }

    Timer {
        interval: 900000
        running: true
        repeat: true
        onTriggered: {
            if (!weatherProc.running)
                weatherProc.running = true;
        }
    }
}
