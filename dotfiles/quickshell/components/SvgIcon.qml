import QtQuick
import Quickshell.Io
import ".."
import "IconCache.js" as IconCache

Item {
    id: root

    property string name: ""
    property color color: Theme.text
    property int size: 16
    property string tintedSource: ""

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    function updateSource() {
        if (!name) {
            tintedSource = "";
            return;
        }
        if (IconCache.getRaw(name) === undefined) {
            const urlStr = Qt.resolvedUrl("../assets/icons/" + name + ".svg").toString();
            const fsPath = urlStr.startsWith("file://") ? decodeURIComponent(urlStr.slice(7)) : urlStr;
            iconFile.path = fsPath;
            IconCache.setRaw(name, iconFile.text() || "");
            iconFile.path = "";
        }
        tintedSource = IconCache.getTintedUri(name, Qt.color(color));
    }

    onNameChanged: updateSource()
    onColorChanged: updateSource()
    Component.onCompleted: updateSource()

    FileView {
        id: iconFile
        blockLoading: true
        preload: false
        watchChanges: false
        printErrors: false
    }

    Image {
        id: iconImg
        anchors.fill: parent
        source: root.tintedSource
        sourceSize.width: Math.max(24, Math.round(root.width * 2))
        sourceSize.height: Math.max(24, Math.round(root.height * 2))
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        cache: true
        asynchronous: false
        visible: root.name !== "" && root.tintedSource !== ""
    }
}
