pragma ComponentBehavior: Bound

import QtQuick
import "Parallax.js" as Parallax

// 静态图和视频共用封面取景；预检只依赖可显示的图片，播放器失败不破坏背景。
Item {
    id: media

    required property string wallpaperPath
    required property string fillMode
    required property real targetProgress
    required property bool animate
    property bool isVideoSource: false
    property string posterPath: ""
    property bool posterPending: false
    property bool playbackEnabled: false
    property bool shouldPlay: false
    property bool showPoster: false
    property bool advanceOnEnd: false
    property bool blurEnabled: false
    property url playerComponentUrl: Qt.resolvedUrl("VideoWallpaperPlayer.qml")

    readonly property bool hasWallpaper: poster.hasWallpaper
    readonly property string displayedPath: poster.displayedPath
    readonly property bool preflightReady: !!_request.url && poster.preflightReady
        && (!isVideoSource || !!posterPath)
    readonly property string preflightError: {
        if (_request.error)
            return _request.error;
        if (isVideoSource && !posterPath)
            return posterPending ? "" : "视频封面无法提取，无法预检或显示概览";
        return poster.preflightError;
    }
    readonly property string playbackError: !videoLoader.active ? ""
        : videoLoader.status === Loader.Error ? "视频播放模块无法加载，已保留封面"
        : player?.errorString ?? ""
    readonly property var _request: Parallax.localFileRequest(wallpaperPath, fillMode)
    readonly property var player: videoLoader.item
    signal videoEnded()

    clip: true

    WallpaperContent {
        id: poster

        anchors.fill: parent
        wallpaperPath: media.isVideoSource ? (media._request.url ? media.posterPath : "")
            : media.wallpaperPath
        fillMode: media.fillMode
        targetProgress: media.targetProgress
        animate: media.animate
        blurEnabled: media.blurEnabled
    }

    Loader {
        id: videoLoader

        active: media.isVideoSource && media.playbackEnabled && media.preflightReady
        source: media.playerComponentUrl
        visible: media.player?.frameReady === true && !media.showPoster && !media.playbackError
        x: poster.imageRect.x
        y: poster.imageRect.y
        width: poster.imageRect.width
        height: poster.imageRect.height
    }

    Binding {
        target: videoLoader.item
        property: "source"
        value: media._request.url ?? ""
        when: videoLoader.item !== null
    }
    Binding {
        target: videoLoader.item
        property: "shouldPlay"
        value: media.shouldPlay && !media.showPoster
        when: videoLoader.item !== null
    }
    Binding {
        target: videoLoader.item
        property: "advanceOnEnd"
        value: media.advanceOnEnd
        when: videoLoader.item !== null
    }
    Connections {
        target: videoLoader.item

        function onEnded(): void {
            media.videoEnded();
        }
    }
}
