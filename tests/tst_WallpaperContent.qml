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
        id: contentLoaderComponent

        Item {
            id: contentHost

            property bool contentActive: false
            property int liveContents: 0
            property Loader contentLoader: Loader {
                active: contentHost.contentActive
                sourceComponent: Component {
                    Plugin.WallpaperContent {
                        width: 400
                        height: 200
                        wallpaperPath: suite.fixture("split.xpm")
                        fillMode: "Fill"
                        targetProgress: 0.5
                        animate: false

                        Component.onCompleted: ++contentHost.liveContents
                        Component.onDestruction: --contentHost.liveContents
                    }
                }
            }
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

    function test_loaderTeardownHasNoContextWarnings_data() {
        return [
            { tag: "immediate", settle: false, pending: "" },
            { tag: "after-ready", settle: true, pending: "" },
            { tag: "pending-reload", settle: true, pending: "request" },
            { tag: "pending-finish", settle: false, pending: "finish" }
        ];
    }

    function test_loaderTeardownHasNoContextWarnings(row) {
        failOnWarning(/Cannot create a component in an invalid context/);
        const host = createTemporaryObject(contentLoaderComponent, suite);
        verify(host);
        host.contentActive = true;
        verify(host.contentLoader.item);
        if (row.settle)
            tryCompare(host.contentLoader.item, "preflightReady", true, 1000);
        const wallpaper = host.contentLoader.item;
        if (row.pending === "request") {
            wallpaper.wallpaperPath = fixture("portrait.xpm");
            verify(!wallpaper.preflightReady);
        } else if (row.pending === "finish") {
            wallpaper._startLoad();
            verify(wallpaper._candidateImage);
            wallpaper._candidateImage.asynchronous = false;
            wallpaper._candidateImage.source = "";
            wallpaper._candidateImage.source = fixture("split.xpm");
            compare(wallpaper._candidateImage.status, Image.Ready);
            verify(!wallpaper.preflightReady);
        }
        host.contentActive = false;
        wait(30);
        compare(host.contentLoader.item, null);
        tryCompare(host, "liveContents", 0);
    }

    function test_loaderRapidReloadOnlyKeepsLatestContent() {
        failOnWarning(/Cannot create a component in an invalid context|ReferenceError|TypeError/);
        const host = createTemporaryObject(contentLoaderComponent, suite);
        verify(host);
        for (let iteration = 0; iteration < 3; ++iteration) {
            host.contentActive = true;
            verify(host.contentLoader.item);
            host.contentLoader.item.wallpaperPath = fixture("portrait.xpm");
            host.contentActive = false;
        }
        host.contentActive = true;
        const wallpaper = host.contentLoader.item;
        verify(wallpaper);
        wallpaper.wallpaperPath = fixture("panorama.xpm");
        tryCompare(wallpaper, "preflightReady", true);
        compare(wallpaper.displayedPath, fixture("panorama.xpm"));
        compare(host.contentLoader.item, wallpaper);
        tryCompare(host, "liveContents", 1);
        host.contentActive = false;
        tryCompare(host, "liveContents", 0);
    }

    function test_readyCandidateWaitsForDeferredFinish() {
        const wallpaper = loadWallpaper();
        const oldImage = wallpaper._displayedImage;
        const oldPath = wallpaper.displayedPath;
        const oldRect = wallpaper.imageRect;
        wallpaper.wallpaperPath = fixture("portrait.xpm");
        wallpaper._startLoad();
        const candidate = wallpaper._candidateImage;
        verify(candidate);

        // 同步完成解码，验证 statusChanged 不会在帧数更新前直接提升候选图。
        candidate.asynchronous = false;
        candidate.source = "";
        candidate.source = fixture("portrait.xpm");
        compare(candidate.status, Image.Ready);
        verify(!wallpaper.preflightReady);
        compare(wallpaper._displayedImage, oldImage);
        compare(wallpaper.displayedPath, oldPath);
        compare(wallpaper.imageRect, oldRect);
        tryCompare(wallpaper, "preflightReady", true);
        compare(wallpaper._displayedImage, candidate);
        compare(wallpaper.displayedPath, fixture("portrait.xpm"));
        compare(wallpaper.imageRect, Qt.rect(candidate.x, candidate.y, candidate.width, candidate.height));
    }

    function test_deferredFinishRejectsMultipleFramesAndKeepsOldImage() {
        const wallpaper = loadWallpaper();
        const oldImage = wallpaper._displayedImage;
        const oldPath = wallpaper.displayedPath;
        const oldRect = wallpaper.imageRect;
        wallpaper.wallpaperPath = fixture("portrait.xpm");
        wallpaper._startLoad();
        const candidate = wallpaper._candidateImage;
        verify(candidate);

        // 在候选图边界注入双帧 GIF，验证路径检查之后仍会拒绝多帧解码结果。
        candidate.source = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAAAAAAALAAAAAABAAEAAAICRAEAIfkEAAAAAAAsAAAAAAEAAQAAAgJEAQA7";
        compare(wallpaper._displayedImage, oldImage);
        tryCompare(wallpaper, "preflightError", "不支持多帧图片");
        verify(!wallpaper.preflightReady);
        compare(wallpaper._candidateImage, null);
        compare(wallpaper._displayedImage, oldImage);
        compare(wallpaper.displayedPath, oldPath);
        compare(wallpaper.imageRect, oldRect);

        wallpaper.wallpaperPath = fixture("panorama.xpm");
        tryCompare(wallpaper, "preflightReady", true);
        compare(wallpaper.preflightError, "");
        compare(wallpaper.displayedPath, fixture("panorama.xpm"));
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

    function test_disabledOverscanSameSizeImageUsesExactFill() {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            width: 8,
            height: 4,
            overscanEnabled: false,
            targetProgress: 0
        });
        const image = wallpaper._displayedImage;
        compare(image.width, image.sourceSize.width);
        compare(image.height, image.sourceSize.height);
        compare(image.x, 0);
        compare(image.y, 0);
        verifyCoverage(wallpaper, 2);
        image.smooth = false;
        verify(waitForRendering(wallpaper));

        const pixels = grabImage(wallpaper);
        compare(pixels.width, 8);
        compare(pixels.height, 4);
        for (let pixelY = 0; pixelY < pixels.height; pixelY++) {
            for (let pixelX = 0; pixelX < pixels.width; pixelX++)
                compare(pixels.pixel(pixelX, pixelY),
                    pixelX < 4 ? Qt.rgba(1, 0, 0, 1) : Qt.rgba(0, 0, 1, 1));
        }
    }

    function test_disabledOverscanResizeKeepsCenteredFill_data() {
        return [
            { tag: "same-ratio", width: 320, height: 160, imageWidth: 320, imageHeight: 160 },
            { tag: "wide", width: 320, height: 120, imageWidth: 320, imageHeight: 160 },
            { tag: "square", width: 160, height: 160, imageWidth: 320, imageHeight: 160 },
            { tag: "portrait", width: 120, height: 180, imageWidth: 360, imageHeight: 180 }
        ];
    }

    function test_disabledOverscanResizeKeepsCenteredFill(row) {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            overscanEnabled: false,
            targetProgress: 1
        });
        const image = wallpaper._displayedImage;
        wallpaper.width = row.width;
        wallpaper.height = row.height;

        compare(wallpaper._displayedImage, image);
        verifyCoverage(wallpaper, 2);
        compare(image.width, row.imageWidth);
        compare(image.height, row.imageHeight);
        compare(image.x, (row.width - row.imageWidth) / 2);
        compare(image.y, (row.height - row.imageHeight) / 2);
        verify(waitForRendering(wallpaper));
        const pixels = grabImage(wallpaper);
        for (const edge of [[0, 0], [pixels.width - 1, 0], [0, pixels.height - 1], [pixels.width - 1, pixels.height - 1]])
            compare(pixels.alpha(edge[0], edge[1]), 255);
    }

    function test_overscanToggleRestoresFramingWithoutReload() {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            targetProgress: 0.8
        });
        const image = wallpaper._displayedImage;
        const request = wallpaper._request;
        compare(wallpaper.overscanEnabled, true);
        fuzzyCompare(image.width, 448, 0.00001);
        fuzzyCompare(image.height, 224, 0.00001);
        fuzzyCompare(image.x, -38.4, 0.00001);
        image.smooth = false;
        verify(waitForRendering(wallpaper));
        const original = grabImage(wallpaper);

        wallpaper.animate = true;
        wallpaper.targetProgress = 0;
        tryVerify(() => wallpaper._displayProgress > 0 && wallpaper._displayProgress < 0.8);
        wallpaper.overscanEnabled = false;
        compare(image.width, 400);
        compare(image.height, 200);
        compare(image.x, 0);
        compare(image.y, 0);
        wallpaper.width = 320;
        compare(image.x, -40);
        wallpaper.targetProgress = 0.8;
        compare(image.x, -40);
        verifyCoverage(wallpaper, 2);
        wallpaper.width = 400;
        verify(waitForRendering(wallpaper));
        verify(!grabImage(wallpaper).equals(original));

        wallpaper.overscanEnabled = true;
        tryCompare(wallpaper, "_displayProgress", 0.8);
        compare(wallpaper._request, request);
        compare(wallpaper._displayedImage, image);
        verify(wallpaper.preflightReady);
        fuzzyCompare(image.width, 448, 0.00001);
        fuzzyCompare(image.height, 224, 0.00001);
        fuzzyCompare(image.x, -38.4, 0.00001);
        verify(waitForRendering(wallpaper));
        verify(grabImage(wallpaper).equals(original));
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

    function test_blurTogglePreservesImageAndFraming_data() {
        return [
            { tag: "overscan", overscanEnabled: true },
            { tag: "no-overscan", overscanEnabled: false }
        ];
    }

    function test_blurTogglePreservesImageAndFraming(row) {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            overscanEnabled: row.overscanEnabled
        });
        const image = wallpaper._displayedImage;
        const request = wallpaper._request;
        const geometry = [image.x, image.y, image.width, image.height];
        compare(wallpaper.blurEnabled, false);

        for (let iteration = 0; iteration < 3; ++iteration) {
            wallpaper.blurEnabled = true;
            verify(wallpaper.layer.enabled);
            verify(wallpaper.layer.effect !== null);
            compare(wallpaper._displayedImage, image);
            compare(wallpaper._request, request);
            compare(wallpaper._candidateImage, null);
            compare([image.x, image.y, image.width, image.height], geometry);
            wallpaper.blurEnabled = false;
            verify(!wallpaper.layer.enabled);
            compare(wallpaper.layer.effect, null);
        }
    }

    function test_hiddenBlurReleasesEffectAndKeepsImage() {
        const wallpaper = loadWallpaper({ blurEnabled: true });
        const image = wallpaper._displayedImage;
        verify(wallpaper.layer.enabled);
        verify(wallpaper.layer.effect !== null);
        wallpaper.visible = false;
        verify(!wallpaper.layer.enabled);
        compare(wallpaper.layer.effect, null);
        compare(wallpaper._displayedImage, image);
        wallpaper.visible = true;
        verify(wallpaper.layer.enabled);
        compare(wallpaper._displayedImage, image);
    }

    function test_blurRetainsFailedImageAndRecoversAtCurrentProgress() {
        const wallpaper = loadWallpaper({ blurEnabled: true });
        const image = wallpaper._displayedImage;
        ignoreWarning(/Cannot open: .*does-not-exist.xpm/);
        wallpaper.wallpaperPath = fixture("does-not-exist.xpm");
        tryVerify(() => wallpaper.preflightError !== "");
        compare(wallpaper._displayedImage, image);
        verify(wallpaper.layer.enabled);
        wallpaper.blurEnabled = false;
        verify(!wallpaper.layer.enabled);
        compare(wallpaper.layer.effect, null);
        wallpaper.blurEnabled = true;
        wallpaper.targetProgress = 0.8;
        wallpaper.wallpaperPath = fixture("panorama.xpm");
        tryCompare(wallpaper, "preflightReady", true);
        verify(wallpaper.layer.enabled);
        verifyCoverage(wallpaper, 4);
        fuzzyCompare(wallpaper._displayedImage.x,
            -(wallpaper._displayedImage.width - wallpaper.width) * 0.8, 0.00001);
    }

    function test_blurDoesNotAffectAnotherOutput() {
        const first = loadWallpaper();
        const second = loadWallpaper();
        const secondImage = second._displayedImage;
        first.blurEnabled = true;
        first.targetProgress = 0.8;
        verify(first.layer.enabled);
        compare(second.blurEnabled, false);
        verify(!second.layer.enabled);
        compare(second.layer.effect, null);
        compare(second._displayedImage, secondImage);
        compare(second.targetProgress, 0.4);
    }

    function test_blurPixelsAndRestoredSharpness() {
        if (GraphicsInfo.api === GraphicsInfo.Software)
            skip("模糊像素需要 OpenGL 或其他支持着色器的场景图后端");
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            targetProgress: 0.5
        });
        wallpaper._displayedImage.smooth = false;
        verify(waitForRendering(wallpaper));
        const sharp = grabImage(wallpaper);
        wallpaper.blurEnabled = true;
        verify(waitForRendering(wallpaper));
        const blurred = grabImage(wallpaper);
        const middle = Math.floor(blurred.width / 2);
        const sampleHeight = Math.floor(blurred.height / 2);
        verify(!blurred.equals(sharp));
        verify(blurred.red(middle - 2, sampleHeight) > 15);
        verify(blurred.blue(middle - 2, sampleHeight) > 15);
        verify(blurred.red(middle + 2, sampleHeight) > 15);
        verify(blurred.blue(middle + 2, sampleHeight) > 15);
        for (const edge of [[0, 0], [blurred.width - 1, 0],
            [0, blurred.height - 1], [blurred.width - 1, blurred.height - 1]])
            compare(blurred.alpha(edge[0], edge[1]), 255);
        wallpaper.width = 240;
        wallpaper.height = 320;
        verifyCoverage(wallpaper, 2);
        verify(waitForRendering(wallpaper));
        const resized = grabImage(wallpaper);
        compare(resized.alpha(0, 0), 255);
        compare(resized.alpha(resized.width - 1, resized.height - 1), 255);
        wallpaper.blurEnabled = false;
        wallpaper.width = 400;
        wallpaper.height = 200;
        verify(waitForRendering(wallpaper));
        verify(grabImage(wallpaper).equals(sharp));
    }

    function test_wallpaperStaysSharpWithoutEffectLayer_data() {
        return [
            { tag: "overscan", overscanEnabled: true },
            { tag: "no-overscan", overscanEnabled: false }
        ];
    }

    function test_wallpaperStaysSharpWithoutEffectLayer(row) {
        const wallpaper = loadWallpaper({
            wallpaperPath: fixture("split.xpm"),
            overscanEnabled: row.overscanEnabled,
            targetProgress: 0.5
        });
        verify(!wallpaper.layer.enabled);
        compare(wallpaper.layer.effect, null);
        verify(!wallpaper._displayedImage.layer.enabled);
        compare(wallpaper._displayedImage.layer.effect, null);
        wallpaper._displayedImage.smooth = false;
        verify(waitForRendering(wallpaper));
        const sharp = grabImage(wallpaper);
        const leftSample = Math.floor(sharp.width / 2) - 1;
        const rightSample = Math.floor(sharp.width / 2);
        const sampleHeight = Math.floor(sharp.height / 2);
        verify(sharp.red(leftSample, sampleHeight) > 240);
        verify(sharp.blue(leftSample, sampleHeight) < 15);
        verify(sharp.blue(rightSample, sampleHeight) > 240);
        verify(sharp.red(rightSample, sampleHeight) < 15);

        for (const edge of [[0, 0], [sharp.width - 1, 0], [0, sharp.height - 1], [sharp.width - 1, sharp.height - 1]])
            compare(sharp.alpha(edge[0], edge[1]), 255);

        wallpaper.targetProgress = 0.8;
        if (row.overscanEnabled)
            verify(waitForRendering(wallpaper));
        verify(!wallpaper.layer.enabled);
        compare(grabImage(wallpaper).equals(sharp), !row.overscanEnabled);

        wallpaper.targetProgress = 0.5;
        if (row.overscanEnabled)
            verify(waitForRendering(wallpaper));
        verify(grabImage(wallpaper).equals(sharp));
    }
}
