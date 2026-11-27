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

    function test_overviewBlurTogglesWithoutReloading() {
        const wallpaper = loadWallpaper();
        const image = wallpaper._displayedImage;
        verify(!wallpaper.layer.enabled);

        for (let toggle = 0; toggle < 3; toggle++) {
            wallpaper.overviewBlur = true;
            verify(wallpaper.layer.enabled);
            compare(wallpaper._displayedImage, image);
            compare(wallpaper._candidateImage, null);
            fuzzyCompare(wallpaper._displayProgress, 0.4, 0.00001);

            wallpaper.overviewBlur = false;
            verify(!wallpaper.layer.enabled);
            compare(wallpaper._displayedImage, image);
            verify(wallpaper.preflightReady);
        }
    }

    function test_overviewBlurWaitsForWallpaper() {
        const wallpaper = createTemporaryObject(wallpaperComponent, suite, {
            overviewBlur: true,
            fillMode: "Fit"
        });
        verify(wallpaper);
        tryVerify(() => wallpaper.preflightError !== "");
        verify(!wallpaper.hasWallpaper);
        verify(!wallpaper.layer.enabled);

        wallpaper.fillMode = "Fill";
        tryCompare(wallpaper, "preflightReady", true);
        verify(wallpaper.layer.enabled);
    }

    function test_overviewBlurKeepsOldImageOnFailureThenRecovers() {
        const wallpaper = loadWallpaper({ overviewBlur: true });
        const image = wallpaper._displayedImage;
        ignoreWarning(new RegExp("Cannot open: .*does-not-exist.xpm"));
        wallpaper.wallpaperPath = fixture("does-not-exist.xpm");
        tryVerify(() => wallpaper.preflightError !== "");
        verify(wallpaper.layer.enabled);
        compare(wallpaper._displayedImage, image);

        wallpaper.wallpaperPath = fixture("panorama.xpm");
        wallpaper.targetProgress = 0.8;
        tryCompare(wallpaper, "preflightReady", true);
        verify(wallpaper.layer.enabled);
        compare(String(wallpaper._displayedImage.source), fixture("panorama.xpm"));
        verifyCoverage(wallpaper, 4);
        fuzzyCompare(wallpaper._displayedImage.x, -(wallpaper._displayedImage.width - wallpaper.width) * 0.8, 0.00001);
    }

    function test_overviewBlurFollowsResizeAndAnimatedProgress() {
        const wallpaper = loadWallpaper({ overviewBlur: true });
        wallpaper.width = 200;
        wallpaper.height = 400;
        verifyCoverage(wallpaper, 2);
        verify(wallpaper.layer.enabled);

        wallpaper.animate = true;
        wallpaper.targetProgress = 1;
        tryVerify(() => wallpaper._displayProgress > 0.4 && wallpaper._displayProgress < 1);
        const currentProgress = wallpaper._displayProgress;
        wallpaper.targetProgress = 0;
        fuzzyCompare(wallpaper._displayProgress, currentProgress, 0.00001);
        tryVerify(() => wallpaper._displayProgress === 0);
        verifyCoverage(wallpaper, 2);

        wallpaper.overviewBlur = false;
        verify(!wallpaper.layer.enabled);
        fuzzyCompare(wallpaper._displayedImage.x, 0, 0.00001);
    }

    function test_overviewBlurRendersAndRestoresSharpImage() {
        if (GraphicsInfo.api === GraphicsInfo.Software)
            skip("Qt Quick 软件后端不支持 MultiEffect；需用隔离 OpenGL 运行像素验证");

        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            targetProgress: 0.5
        });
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

        wallpaper.overviewBlur = true;
        verify(waitForRendering(wallpaper));
        const blurred = grabImage(wallpaper);
        verify(blurred.blue(leftSample, sampleHeight) > sharp.blue(leftSample, sampleHeight) + 15);
        verify(blurred.red(rightSample, sampleHeight) > sharp.red(rightSample, sampleHeight) + 15);
        for (const edge of [[0, 0], [blurred.width - 1, 0], [0, blurred.height - 1], [blurred.width - 1, blurred.height - 1]])
            compare(blurred.alpha(edge[0], edge[1]), 255);

        wallpaper.overviewBlur = false;
        verify(waitForRendering(wallpaper));
        const restored = grabImage(wallpaper);
        verify(restored.equals(sharp));
    }
}
