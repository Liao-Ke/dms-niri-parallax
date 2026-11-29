pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../NiriParallax" as Plugin

// 用真实图片组件验证资源寿命，替换的仅是依赖 Wayland 的窗口外壳。
TestCase {
    id: suite

    name: "WallpaperOutput"
    visible: true
    property int liveLayers: 0
    property string failedNamespace: ""
    property var outputInstance: null

    Component {
        id: layerComponent

        Item {
            id: background

            required property var wallpaperOutput
            required property var workspaceId
            required property string layerNamespace
            readonly property bool preflightReady: image.preflightReady
                && suite.failedNamespace !== layerNamespace
            readonly property string preflightError: suite.failedNamespace === layerNamespace
                ? "模拟图层失败" : image.preflightError
            property alias wallpaper: image

            visible: wallpaperOutput.drawAllowed && image.hasWallpaper
                && wallpaperOutput.activeWorkspaceOnly === (workspaceId !== null)
            Component.onCompleted: ++suite.liveLayers
            Component.onDestruction: --suite.liveLayers

            Plugin.WallpaperContent {
                id: image

                width: 400
                height: 200
                wallpaperPath: background.wallpaperOutput.wallpaperPath
                fillMode: background.wallpaperOutput.fillMode
                animate: false
                targetProgress: background.workspaceId === null ? background.wallpaperOutput.sharedProgress
                    : background.wallpaperOutput.workspaceProgress?.get(background.workspaceId) ?? 0.5
            }
        }
    }

    Component {
        id: outputComponent

        Plugin.WallpaperOutput {
            modelData: ({ name: "DP-1" })
            layerComponent: suite.layerComponentForTest
            wallpaperPath: String(Qt.resolvedUrl("fixtures/split.xpm"))
            fillMode: "Fill"
            drawAllowed: true
            workspaceProgress: new Map([[10, 0], [20, 0.4], [30, 0.8]])
            workspaces: [10, 20, 30].map(workspaceId => ({
                id: workspaceId, background_namespace: "dms-niri-parallax-workspace-" + workspaceId
            }))
        }
    }

    readonly property Component layerComponentForTest: layerComponent

    function init() {
        failOnWarning(/ReferenceError|TypeError|Binding loop/);
        failedNamespace = "";
        compare(liveLayers, 0);
        outputInstance = outputComponent.createObject(suite);
        verify(outputInstance);
        tryCompare(outputInstance, "preflightReady", true);
    }

    function cleanup() {
        if (outputInstance)
            outputInstance.destroy();
        outputInstance = null;
        tryCompare(suite, "liveLayers", 0);
    }

    function test_defaultSharesOneImageForAllWorkspaces() {
        compare(outputInstance.currentWorkspaceOnly, false);
        compare(outputInstance.layers.length, 1);
        compare(liveLayers, 1);
        compare(outputInstance.layers[0].layerNamespace, "dms-niri-parallax");
        verify(outputInstance.layers[0].wallpaper.hasWallpaper);
    }

    function test_toggleAllocatesThenDestroysCopies() {
        for (let iteration = 0; iteration < 3; ++iteration) {
            outputInstance.currentWorkspaceOnly = true;
            tryCompare(outputInstance, "activeWorkspaceOnly", true);
            tryCompare(suite, "liveLayers", 3);
            compare(outputInstance.layers.length, 3);
            compare(outputInstance.layers.map(layer => layer.wallpaper.targetProgress), [0, 0.4, 0.8]);
            outputInstance.currentWorkspaceOnly = false;
            tryCompare(outputInstance, "activeWorkspaceOnly", false);
            tryCompare(suite, "liveLayers", 1);
            compare(outputInstance.layers.length, 1);
        }
    }

    function test_workspaceUpdatesPreserveExistingLayers() {
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        tryCompare(suite, "liveLayers", 3);
        const first = outputInstance.layers[0];
        outputInstance.workspaces = outputInstance.workspaces.map(workspace =>
            Object.assign({}, workspace, { is_active: workspace.id === 20 }));
        wait(0);
        compare(outputInstance.layers[0], first);
        outputInstance.workspaces = outputInstance.workspaces.slice(0, 2);
        tryCompare(suite, "liveLayers", 2);
        compare(outputInstance.layers[0], first);
    }

    function test_progressChangeDoesNotAllocateAndKeepsInactiveImage() {
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        tryCompare(suite, "liveLayers", 3);
        const originalLayers = outputInstance.layers.slice();
        const inactive = originalLayers[1].wallpaper._displayedImage;
        const inactivePosition = inactive.x;
        outputInstance.workspaceProgress = new Map([[10, 0.8], [20, 0.4], [30, 0.8]]);
        compare(outputInstance.layers[0].wallpaper.targetProgress, 0.8);
        compare(outputInstance.layers[1].wallpaper._displayedImage, inactive);
        compare(inactive.x, inactivePosition);
        compare(outputInstance.layers, originalLayers);
        compare(liveLayers, 3);
    }

    function test_workspaceCreationOnlyAllocatesNewLayer() {
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        tryCompare(suite, "liveLayers", 3);
        const originals = outputInstance.layers.slice();
        outputInstance.workspaces = outputInstance.workspaces.concat([{
            id: 40, background_namespace: "dms-niri-parallax-workspace-40"
        }]);
        tryCompare(suite, "liveLayers", 4);
        tryCompare(outputInstance, "preflightReady", true);
        compare(outputInstance.layers.slice(0, 3), originals);
        compare(outputInstance.layers[3].workspaceId, 40);
    }

    function test_quickToggleCancelsPendingCopies() {
        failedNamespace = "dms-niri-parallax-workspace-20";
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(suite, "liveLayers", 4);
        outputInstance.currentWorkspaceOnly = false;
        outputInstance.currentWorkspaceOnly = true;
        outputInstance.currentWorkspaceOnly = false;
        tryCompare(suite, "liveLayers", 1);
        verify(!outputInstance.activeWorkspaceOnly);
        compare(outputInstance.layers[0].workspaceId, null);
    }

    function test_outputsDoNotShareWorkspaceObjectsAndRemovalReleasesThem() {
        const second = outputComponent.createObject(suite, {
            modelData: { name: "DP-2" },
            workspaces: [{
                id: 40, background_namespace: "dms-niri-parallax-workspace-40"
            }]
        }) as Plugin.WallpaperOutput;
        verify(second);
        tryCompare(second, "preflightReady", true);
        tryCompare(suite, "liveLayers", 2);
        outputInstance.currentWorkspaceOnly = true;
        second.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        tryCompare(second, "activeWorkspaceOnly", true);
        tryCompare(suite, "liveLayers", 4);
        const retained = second.layers[0].wallpaper._displayedImage;
        outputInstance.destroy();
        outputInstance = null;
        tryCompare(suite, "liveLayers", 1);
        compare(second.layers[0].workspaceId, 40);
        compare(second.layers[0].wallpaper._displayedImage, retained);
        second.destroy();
        tryCompare(suite, "liveLayers", 0);
    }

    function test_failedEnableKeepsSharedBackground() {
        failedNamespace = "dms-niri-parallax-workspace-20";
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(suite, "liveLayers", 4);
        verify(!outputInstance.activeWorkspaceOnly);
        verify(!outputInstance.preflightReady);
        compare(outputInstance.preflightError, "模拟图层失败");
        verify(outputInstance._layers.get("shared").visible);
        outputInstance.currentWorkspaceOnly = false;
        tryCompare(suite, "liveLayers", 1);
        verify(outputInstance.preflightReady);
    }

    function test_failedDisableKeepsWorkspaceBackgroundsUntilReady() {
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        tryCompare(suite, "liveLayers", 3);
        failedNamespace = "dms-niri-parallax";
        outputInstance.currentWorkspaceOnly = false;
        tryCompare(suite, "liveLayers", 4);
        verify(outputInstance.activeWorkspaceOnly);
        verify(!outputInstance.preflightReady);
        failedNamespace = "";
        tryCompare(outputInstance, "activeWorkspaceOnly", false);
        tryCompare(suite, "liveLayers", 1);
    }

    function test_failedImageKeepsOldPixels() {
        const original = outputInstance.layers[0].wallpaper._displayedImage;
        ignoreWarning(/Cannot open: .*missing-parallax-workspace-image.png/);
        outputInstance.wallpaperPath = "/missing-parallax-workspace-image.png";
        tryVerify(() => outputInstance.preflightError.length > 0);
        compare(outputInstance.layers[0].wallpaper._displayedImage, original);
        verify(outputInstance.layers[0].wallpaper.hasWallpaper);
        compare(liveLayers, 1);
    }

    function test_disappearingWorkspacesReturnToShared() {
        outputInstance.currentWorkspaceOnly = true;
        tryCompare(outputInstance, "activeWorkspaceOnly", true);
        outputInstance.workspaces = [];
        tryCompare(outputInstance, "activeWorkspaceOnly", false);
        tryCompare(suite, "liveLayers", 1);
        compare(outputInstance.layers[0].workspaceId, null);
    }
}
