pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../NiriParallax" as Plugin

TestCase {
    id: suite

    name: "WallpaperMedia"
    when: windowShown
    width: 400
    height: 200
    visible: true

    Component {
        id: endedSpy

        SignalSpy {}
    }

    Component {
        id: mediaComponent

        Plugin.WallpaperMedia {
            width: 400
            height: 200
            wallpaperPath: String(Qt.resolvedUrl("fixtures/split.xpm"))
            fillMode: "Fill"
            targetProgress: 0.4
            animate: false
            playerComponentUrl: Qt.resolvedUrl("fixtures/FakeVideoPlayer.qml")
        }
    }

    function init() {
        failOnWarning(/ReferenceError|TypeError|Binding loop|Unable to assign|Cannot assign/);
    }

    function createMedia(properties = {}) {
        const media = createTemporaryObject(mediaComponent, suite, properties);
        verify(media);
        return media;
    }

    function videoProperties() {
        return {
            wallpaperPath: "/tmp/视频 #%?.mp4",
            isVideoSource: true,
            posterPath: String(Qt.resolvedUrl("fixtures/split.xpm")),
            playbackEnabled: true,
            shouldPlay: true
        };
    }

    function test_staticDoesNotCreatePlayer() {
        const media = createMedia();
        tryCompare(media, "preflightReady", true);
        verify(media.hasWallpaper);
        compare(media.player, null);
        media.playbackEnabled = true;
        media.shouldPlay = true;
        wait(0);
        compare(media.player, null);
    }

    function test_preflightLoadsPosterWithoutPlayer() {
        const properties = videoProperties();
        properties.playbackEnabled = false;
        const media = createMedia(properties);
        tryCompare(media, "preflightReady", true);
        verify(media.hasWallpaper);
        compare(media.player, null);
        media.playbackEnabled = true;
        tryVerify(() => media.player !== null);
        compare(media.player.source,
            Qt.resolvedUrl("file:///tmp/%E8%A7%86%E9%A2%91%20%23%25%3F.mp4"));
    }

    function test_videoSharesPosterGeometryAndSurvivesProgressChanges() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        const player = media.player;
        compare(player.parent.visible, false);
        player.frameReady = true;
        compare(player.parent.visible, true);
        media.targetProgress = 0.8;
        media.width = 270;
        media.height = 400;
        compare(media.player, player);
        compare(player.playing, true);
        verify(player.width >= media.width && player.height >= media.height);
        fuzzyCompare(player.parent.x, -(player.width - media.width) * 0.8, 0.001);
    }

    function test_overviewPausesHidesAndResumesSamePlayer() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        const player = media.player;
        player.frameReady = true;
        media.showPoster = true;
        media.blurEnabled = true;
        compare(player.shouldPlay, false);
        compare(player.parent.visible, false);
        verify(media.hasWallpaper);
        media.showPoster = false;
        media.blurEnabled = false;
        compare(media.player, player);
        compare(player.shouldPlay, true);
        compare(player.parent.visible, true);
    }

    function test_otherPauseKeepsLastFrameAndPlayer() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        const player = media.player;
        player.frameReady = true;
        media.shouldPlay = false;
        compare(player.shouldPlay, false);
        compare(player.parent.visible, true);
        media.shouldPlay = true;
        compare(media.player, player);
        compare(player.shouldPlay, true);
    }

    function test_unloadOnDisabledAndReturnToImage() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        media.playbackEnabled = false;
        tryCompare(media, "player", null);
        verify(media.hasWallpaper);
        media.playbackEnabled = true;
        tryVerify(() => media.player !== null);
        media.isVideoSource = false;
        media.wallpaperPath = String(Qt.resolvedUrl("fixtures/portrait.xpm"));
        tryCompare(media, "preflightReady", true);
        tryCompare(media, "player", null);
        verify(media.hasWallpaper);
    }

    function test_pendingAndFailedPosterKeepOldImage() {
        const media = createMedia();
        tryCompare(media, "preflightReady", true);
        media.isVideoSource = true;
        media.wallpaperPath = "/tmp/movie.mp4";
        media.posterPending = true;
        media.playbackEnabled = true;
        tryCompare(media, "preflightReady", false);
        compare(media.preflightError, "");
        verify(media.hasWallpaper);
        compare(media.player, null);
        media.posterPending = false;
        verify(media.preflightError.length > 0);
        verify(media.hasWallpaper);
        media.posterPath = String(Qt.resolvedUrl("fixtures/panorama.xpm"));
        tryCompare(media, "preflightReady", true);
        tryVerify(() => media.player !== null);
    }

    function test_invalidVideoSourceCannotUseValidPosterToBypassPreflight() {
        const properties = videoProperties();
        properties.wallpaperPath = "https://example.invalid/movie.mp4";
        const media = createMedia(properties);
        wait(0);
        verify(!media.preflightReady);
        verify(media.preflightError.length > 0);
        compare(media.player, null);
        verify(!media.hasWallpaper);
    }

    function test_decodeFailureKeepsPosterAndReportsError() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        media.player.frameReady = true;
        media.player.errorString = "模拟编码不支持";
        compare(media.playbackError, "模拟编码不支持");
        compare(media.player.parent.visible, false);
        verify(media.hasWallpaper);
        verify(media.preflightReady);
    }

    function test_optionalPlaybackModuleMissingKeepsPoster() {
        const properties = videoProperties();
        properties.playerComponentUrl = Qt.resolvedUrl("fixtures/MissingVideoPlayer.qml");
        ignoreWarning(/.*MissingVideoPlayer.qml: No such file or directory/);
        const media = createMedia(properties);
        tryCompare(media, "preflightReady", true);
        tryVerify(() => media.playbackError.length > 0);
        compare(media.player, null);
        verify(media.hasWallpaper);
    }

    function test_videoEndOnlyForwardsOneEvent() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        const spy = createTemporaryObject(endedSpy, suite, {
            target: media, signalName: "videoEnded"
        });
        verify(spy.valid);
        media.advanceOnEnd = true;
        compare(media.player.advanceOnEnd, true);
        media.player.ended();
        compare(spy.count, 1);
    }

    function test_sourceChangeDiscardsStaleEndSignal() {
        const media = createMedia(videoProperties());
        tryVerify(() => media.player !== null);
        const previous = media.player;
        const spy = createTemporaryObject(endedSpy, suite, {
            target: media, signalName: "videoEnded"
        });
        previous.ended.connect(function() {
            media.isVideoSource = false;
            media.wallpaperPath = String(Qt.resolvedUrl("fixtures/portrait.xpm"));
        });
        previous.ended();
        tryCompare(media, "preflightReady", true);
        tryCompare(media, "player", null);
        compare(spy.count, 1);
    }
}
