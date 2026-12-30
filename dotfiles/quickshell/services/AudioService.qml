import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Item {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool hasPwAudio: sink !== null && sink.audio !== null && sink.ready
    readonly property bool hasPwSource: source !== null && source.audio !== null && source.ready

    // Filter PipeWire nodes to hardware/output sinks (excluding streams)
    readonly property var outputSinks: {
        const out = [];
        if (!Pipewire.nodes || !Pipewire.nodes.values)
            return out;
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.isSink && !n.isStream && n.audio !== null)
                out.push(n);
        }
        return out;
    }

    property int fallbackVolume: 0
    property bool fallbackMuted: false
    property bool fallbackMicMuted: false
    property bool osdArmed: false
    property int lastNotifiedVolume: -1
    property bool lastNotifiedMuted: false
    property bool lastNotifiedMicMuted: false

    readonly property int volumePercent: {
        if (hasPwAudio)
            return Math.max(0, Math.min(150, Math.round(sink.audio.volume * 100)));
        return fallbackVolume;
    }

    readonly property bool muted: hasPwAudio ? !!sink.audio.muted : fallbackMuted
    readonly property bool micMuted: hasPwSource ? !!source.audio.muted : fallbackMicMuted

    signal volumeActivity()
    signal micActivity()

    PwObjectTracker {
        objects: {
            const arr = [];
            if (root.sink)
                arr.push(root.sink);
            if (root.source)
                arr.push(root.source);
            return arr;
        }
    }

    Timer {
        id: armTimer
        interval: 1500
        running: true
        repeat: false
        onTriggered: {
            root.lastNotifiedVolume = root.volumePercent;
            root.lastNotifiedMuted = root.muted;
            root.lastNotifiedMicMuted = root.micMuted;
            root.osdArmed = true;
        }
    }

    onVolumePercentChanged: {
        if (osdArmed && volumePercent !== lastNotifiedVolume) {
            lastNotifiedVolume = volumePercent;
            volumeActivity();
        }
    }

    onMutedChanged: {
        if (osdArmed && muted !== lastNotifiedMuted) {
            lastNotifiedMuted = muted;
            volumeActivity();
        }
    }

    onMicMutedChanged: {
        if (osdArmed && micMuted !== lastNotifiedMicMuted) {
            lastNotifiedMicMuted = micMuted;
            micActivity();
        }
    }

    function sinkDisplayName(node) {
        if (!node)
            return "Output";
        return node.nickname || node.description || node.name || "Output";
    }

    function isDefaultSink(node) {
        return node !== null && sink !== null && node.id === sink.id;
    }

    function setDefaultSink(node) {
        if (!node)
            return;
        try {
            Pipewire.preferredDefaultAudioSink = node;
        } catch (e) {
            if (node.id !== undefined)
                Quickshell.execDetached(["wpctl", "set-default", String(node.id)]);
        }
    }

    function setVolume(pct) {
        const clamped = Math.max(0, Math.min(150, Math.round(pct)));
        if (hasPwAudio) {
            sink.audio.volume = clamped / 100.0;
            if (clamped > 0 && sink.audio.muted)
                sink.audio.muted = false;
        } else {
            fallbackVolume = clamped;
            Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", clamped + "%"]);
        }
    }

    function adjustVolume(deltaPct) {
        setVolume(volumePercent + deltaPct);
    }

    function toggleMute() {
        if (hasPwAudio) {
            sink.audio.muted = !sink.audio.muted;
        } else {
            fallbackMuted = !fallbackMuted;
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
        }
    }

    function toggleMicMute() {
        if (hasPwSource) {
            source.audio.muted = !source.audio.muted;
        } else {
            fallbackMicMuted = !fallbackMicMuted;
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
            if (osdArmed)
                micActivity();
        }
    }

    function openMixer() {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", "pwvucontrol"]);
    }

    function refreshFallback() {
        if (!hasPwAudio && !wpctlProc.running)
            wpctlProc.running = true;
        if (!hasPwSource && !micReadProc.running)
            micReadProc.running = true;
    }

    Process {
        id: wpctlProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const m = String(text || "").match(/Volume:\s*([0-9.]+)(\s*\[MUTED\])?/);
                if (m) {
                    root.fallbackVolume = Math.round(parseFloat(m[1]) * 100);
                    root.fallbackMuted = !!m[2];
                }
            }
        }
    }

    Process {
        id: micReadProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const m = String(text || "").match(/\[MUTED\]/);
                root.fallbackMicMuted = !!m;
            }
        }
    }

    Timer {
        interval: 3000
        running: !root.hasPwAudio || !root.hasPwSource
        repeat: true
        onTriggered: root.refreshFallback()
    }
}
