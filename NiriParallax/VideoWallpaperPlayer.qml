pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia

// 按 URL 加载以隔离可选的 Qt Multimedia；没有音频输出，暂停保留播放位置。
Item {
    id: video

    property url source: ""
    property bool shouldPlay: false
    property bool advanceOnEnd: false
    property bool frameReady: false
    readonly property bool _missingVideo: !player.hasVideo
        && (player.mediaStatus === MediaPlayer.LoadedMedia
            || player.mediaStatus === MediaPlayer.BufferingMedia
            || player.mediaStatus === MediaPlayer.BufferedMedia
            || player.mediaStatus === MediaPlayer.StalledMedia
            || player.mediaStatus === MediaPlayer.EndOfMedia)
    readonly property string errorString: _missingVideo ? "文件没有可播放的视频轨道" : player.errorString
    readonly property int position: player.position
    readonly property bool playing: player.playing
    signal ended()

    onSourceChanged: frameReady = false
    on_MissingVideoChanged: Qt.callLater(video._syncPlayback)
    onShouldPlayChanged: Qt.callLater(video._syncPlayback)
    Component.onCompleted: Qt.callLater(video._syncPlayback)

    function _syncPlayback(): void {
        if (video.shouldPlay && !video.errorString)
            player.play();
        else
            player.pause();
    }

    VideoOutput {
        id: output

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        endOfStreamPolicy: VideoOutput.KeepLastFrame
    }

    // 首帧前保持封面；收到首帧后断开 JS 回调，不增加逐帧脚本工作。
    Connections {
        target: video.frameReady ? null : output.videoSink

        function onVideoFrameChanged(): void {
            if (player.hasVideo && output.videoSink.videoSize.width > 0
                    && output.videoSink.videoSize.height > 0)
                video.frameReady = true;
        }
    }

    MediaPlayer {
        id: player

        source: video.source
        loops: video.advanceOnEnd ? 1 : MediaPlayer.Infinite
        videoOutput: output
        audioOutput: null
        activeSubtitleTrack: -1

        onSourceChanged: Qt.callLater(video._syncPlayback)
        onMediaStatusChanged: {
            if (mediaStatus !== MediaPlayer.EndOfMedia)
                return;
            video.ended();
            // 轮换可能暂停或仍选中同一文件；沿用 DMS 的重新播放语义。
            Qt.callLater(video._syncPlayback);
        }
    }
}
