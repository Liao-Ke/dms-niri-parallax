pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../NiriParallax" as Plugin

TestCase {
    id: suite

    name: "WallpaperContent"
    when: windowShown
    width: 400
    height: 200
    visible: true

    Component {
        id: wallpaperComponent

        Plugin.WallpaperContent {
            width: 400
            height: 200
            wallpaperPath: suite.fixture("normal%20%23%25.xpm")
            fillMode: "Fill"
            animate: false
            targetProgress: 0.4
        }
    }

    Component {
        id: startupWindowComponent

        Window {
            id: startupWindow

            property alias wallpaper: startupWallpaper

            width: 400
            height: 200
            color: "green"
            visible: startupWallpaper.preflightReady

            Plugin.WallpaperContent {
                id: startupWallpaper

                anchors.fill: parent
                wallpaperPath: suite.fixture("split.xpm")
                fillMode: "Fill"
                animate: startupWindow.visible
                targetProgress: 0.5
            }
        }
    }

    function fixture(name) {
        return String(Qt.resolvedUrl("fixtures/" + name));
    }

    function loadWallpaper(properties = {}) {
        const wallpaper = createTemporaryObject(wallpaperComponent, suite, properties);
        verify(wallpaper);
        tryCompare(wallpaper, "preflightReady", true);
        return wallpaper;
    }

    function verifyCoverage(wallpaper, imageRatio) {
        const image = wallpaper._displayedImage;
        verify(image.width >= wallpaper.width);
        verify(image.height >= wallpaper.height);
        verify(image.x <= 0 && image.x + image.width >= wallpaper.width);
        verify(image.y <= 0 && image.y + image.height >= wallpaper.height);
        fuzzyCompare(image.width / image.height, imageRatio, 0.00001);
    }

    function test_hiddenWallpaperPreflightAndResize() {
        const wallpaper = createTemporaryObject(wallpaperComponent, suite, {
            visible: false,
            width: 0,
            height: 0
        });
        verify(wallpaper);
        tryCompare(wallpaper, "preflightReady", true);
        verify(wallpaper.hasWallpaper);

        wallpaper.width = 400;
        wallpaper.height = 200;
        verifyCoverage(wallpaper, 2);

        wallpaper.width = 200;
        wallpaper.height = 400;
        verifyCoverage(wallpaper, 2);
    }

    function test_startupWindowDisplaysExistingWallpaperWithoutReselection() {
        const startup = createTemporaryObject(startupWindowComponent, suite);
        verify(startup);
        tryCompare(startup.wallpaper, "preflightReady", true);
        tryCompare(startup, "visible", true);
        startup.wallpaper._displayedImage.smooth = false;
        verify(waitForRendering(startup.wallpaper));

        const pixels = grabImage(startup.wallpaper);
        const sampleHeight = Math.floor(pixels.height / 2);
        verify(pixels.red(Math.floor(pixels.width * 0.45), sampleHeight) > 240);
        verify(pixels.blue(Math.floor(pixels.width * 0.55), sampleHeight) > 240);
    }

    function test_resizeDuringSameImageReloadRestoresCoverage() {
        const wallpaper = loadWallpaper();
        const image = wallpaper._displayedImage;

        // 复用 Qt 的同图重载路径，模拟缩放变化与视口初始化交错。
        image.cache = true;
        tryCompare(image, "status", Image.Ready);
        image.cache = false;
        compare(image.status, Image.Loading);
        wallpaper.width = 320;
        wallpaper.height = 240;
        verifyCoverage(wallpaper, 2);
        tryCompare(image, "status", Image.Ready);

        compare(wallpaper._displayedImage, image);
        verifyCoverage(wallpaper, 2);
    }

    function test_latestImageReplacesAtCurrentProgress() {
        const wallpaper = loadWallpaper();
        const oldImage = wallpaper._displayedImage;
        wallpaper.wallpaperPath = fixture("portrait.xpm");
        wallpaper._startLoad();
        verify(wallpaper._candidateImage);
        compare(wallpaper._displayedImage, oldImage);

        wallpaper.wallpaperPath = fixture("panorama.xpm");
        wallpaper.targetProgress = 0.8;
        tryCompare(wallpaper, "preflightReady", true);

        const image = wallpaper._displayedImage;
        compare(String(image.source), fixture("panorama.xpm"));
        verifyCoverage(wallpaper, 4);
        fuzzyCompare(image.x, -(image.width - wallpaper.width) * 0.8, 0.00001);
    }

    function test_failedLatestRequestDoesNotPromoteAnOlderSuccess() {
        const wallpaper = loadWallpaper();
        const oldImage = wallpaper._displayedImage;
        wallpaper.wallpaperPath = fixture("portrait.xpm");
        wallpaper._startLoad();
        verify(wallpaper._candidateImage);

        const missing = fixture("does-not-exist.xpm");
        failOnWarning(/ReferenceError|TypeError|Binding loop/);
        ignoreWarning(new RegExp("Cannot open: .*does-not-exist.xpm"));
        wallpaper.wallpaperPath = missing;
        tryVerify(() => wallpaper.preflightError !== "");

        verify(wallpaper.hasWallpaper);
        verify(!wallpaper.preflightReady);
        compare(wallpaper._displayedImage, oldImage);
    }

    function test_unsupportedModeKeepsOldImageThenRecovers() {
        const wallpaper = loadWallpaper();
        const oldImage = wallpaper._displayedImage;

        wallpaper.fillMode = "Scrolling";
        tryVerify(() => wallpaper.preflightError !== "");
        verify(!wallpaper.preflightReady);
        compare(wallpaper._displayedImage, oldImage);

        wallpaper.fillMode = "Fill";
        wallpaper.wallpaperPath = fixture("portrait.xpm");
        tryCompare(wallpaper, "preflightReady", true);
        compare(wallpaper.preflightError, "");
        verifyCoverage(wallpaper, 0.5);
    }

    function test_rapidRetargetStartsFromCurrentPosition() {
        const wallpaper = loadWallpaper();
        wallpaper.animate = true;
        wallpaper.targetProgress = 1;
        tryVerify(() => wallpaper._displayProgress > 0.4 && wallpaper._displayProgress < 1);

        const currentProgress = wallpaper._displayProgress;
        wallpaper.targetProgress = 0;
        fuzzyCompare(wallpaper._displayProgress, currentProgress, 0.00001);
        tryCompare(wallpaper, "_displayProgress", 0);
    }

    function test_wallpaperStaysSharpWithoutEffectLayer() {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            targetProgress: 0.5
        });
        verify(!wallpaper.layer.enabled);
        compare(wallpaper.layer.effect, null);
        wallpaper._displayedImage.smooth = false;
        verify(waitForRendering(wallpaper));
        const sharp = grabImage(wallpaper);
        const leftSample = Math.floor(sharp.width * 0.45);
        const rightSample = Math.floor(sharp.width * 0.55);
        const sampleHeight = Math.floor(sharp.height / 2);
        verify(sharp.red(leftSample, sampleHeight) > 240);
        verify(sharp.blue(leftSample, sampleHeight) < 15);
        verify(sharp.blue(rightSample, sampleHeight) > 240);
        verify(sharp.red(rightSample, sampleHeight) < 15);

        for (const edge of [[0, 0], [sharp.width - 1, 0], [0, sharp.height - 1], [sharp.width - 1, sharp.height - 1]])
            compare(sharp.alpha(edge[0], edge[1]), 255);

        wallpaper.targetProgress = 0.8;
        verify(waitForRendering(wallpaper));
        verify(!wallpaper.layer.enabled);
        verify(!grabImage(wallpaper).equals(sharp));

        wallpaper.targetProgress = 0.5;
        verify(waitForRendering(wallpaper));
        verify(grabImage(wallpaper).equals(sharp));
    }
}
