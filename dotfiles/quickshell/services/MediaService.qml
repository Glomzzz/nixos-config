import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Item {
    id: root

    property int activeIndex: -1
    property int posTick: 0

    readonly property var players: {
        const list = Mpris.players.values;
        return list ? list : [];
    }

    readonly property MprisPlayer player: {
        if (!players || players.length === 0)
            return null;
        if (activeIndex >= 0 && activeIndex < players.length && players[activeIndex])
            return players[activeIndex];
        for (let i = 0; i < players.length; i++) {
            if (players[i] && players[i].playbackState === MprisPlaybackState.Playing)
                return players[i];
        }
        return players[0];
    }

    readonly property int effectiveIndex: {
        if (!player)
            return -1;
        for (let i = 0; i < players.length; i++) {
            if (players[i] === player)
                return i;
        }
        return -1;
    }

    readonly property bool hasPlayer: player !== null && (player.trackTitle !== "" || player.isPlaying)
    readonly property bool isPlaying: player !== null && player.playbackState === MprisPlaybackState.Playing
    readonly property string title: player ? (player.trackTitle || "Unknown title") : ""
    readonly property string artist: player ? (player.trackArtist || player.identity || "") : ""
    readonly property string album: player ? (player.trackAlbum || "") : ""
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    readonly property string identity: player ? (player.identity || "Media") : ""
    readonly property double position: {
        const _t = posTick;
        return player ? Number(player.position || 0) : 0;
    }
    readonly property double length: player ? Number(player.length || 0) : 0
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0
    readonly property bool canGoNext: player !== null && player.canGoNext
    readonly property bool canGoPrevious: player !== null && player.canGoPrevious
    readonly property bool canTogglePlaying: player !== null && player.canTogglePlaying
    readonly property bool canSeek: player !== null && player.canSeek && length > 0

    // Live 1s position refresh while playing
    Timer {
        interval: 1000
        running: root.isPlaying
        repeat: true
        onTriggered: {
            root.posTick += 1;
            if (root.player && root.player.positionChanged)
                root.player.positionChanged();
        }
    }

    function selectPlayer(index) {
        if (index >= 0 && index < players.length)
            activeIndex = index;
    }

    function seek(seconds) {
        if (!player || !canSeek)
            return;
        const clamped = Math.max(0, Math.min(length, Number(seconds || 0)));
        try {
            player.position = clamped;
            posTick += 1;
        } catch (e) {}
    }

    function togglePlaying() {
        if (player && player.canTogglePlaying)
            player.togglePlaying();
    }

    function next() {
        if (player && player.canGoNext)
            player.next();
    }

    function previous() {
        if (player && player.canGoPrevious)
            player.previous();
    }

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(secs || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + (r < 10 ? "0" + r : String(r));
    }
}
