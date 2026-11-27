pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Modules as DmsModules
import qs.Services
import "Parallax.js" as Parallax

Item {
    id: daemon

    required property string pluginId
    required property var pluginService

    readonly property bool _isNiri: CompositorService.isNiri
    readonly property bool _isExternal: Parallax.externalMode(SettingsData.screenPreferences)
    readonly property var _outputs: _isNiri ? ShellLayout.realScreens : []
    readonly property string _noticeCategory: "dms-niri-parallax"
    readonly property var _lastColumns: new Map()
    property var _outputProgress: new Map()
    property bool _hasTakenOver: false
    property bool _announcedReady: false
    property string _announcedProblems: ""

    on_IsExternalChanged: {
        if (!daemon._isExternal)
            daemon._hasTakenOver = false;
        Qt.callLater(daemon._checkOutputs);
    }
    on_OutputsChanged: {
        daemon._announcedReady = false;
        if (daemon._outputs.length === 0)
            daemon._hasTakenOver = false;
        Qt.callLater(daemon._checkOutputs);
    }
    on_IsNiriChanged: Qt.callLater(daemon._updateProgress)
    Component.onCompleted: {
        Qt.callLater(daemon._updateProgress);
        Qt.callLater(daemon._checkOutputs);
    }

    Connections {
        target: daemon._isNiri ? NiriService : null

        function onAllWorkspacesChanged(): void {
            Qt.callLater(daemon._updateProgress);
        }

        function onWindowsChanged(): void {
            if (!NiriService.titleOnlyWindowsUpdate)
                Qt.callLater(daemon._updateProgress);
        }
    }

    // 工作区焦点和窗口布局来自不同事件，合并本轮更新再计算每屏进度。
    function _updateProgress(): void {
        const workspaces = daemon._isNiri ? NiriService.allWorkspaces : [];
        const windows = daemon._isNiri ? NiriService.windows : [];
        daemon._outputProgress = Parallax.progressByOutput(workspaces, windows, daemon._lastColumns);
    }

    // 首次接管必须全屏通过；接管后保留能显示的旧图，不写任何 DMS 设置。
    function _checkOutputs(): void {
        const preflight = Parallax.checkPreflight(daemon._outputs, wallpaperLayers.instances);
        const report = preflight.problems.join("\n");
        if (report && report !== daemon._announcedProblems) {
            daemon._announcedProblems = report;
            daemon._announcedReady = false;
            const action = "请更正壁纸设置，或关闭 Use external manager 恢复原生壁纸。";
            console.warn("Niri Parallax：", report);
            const details = report + "\n" + action;
            ToastService.showError("Niri Parallax 无法显示壁纸", details, "", daemon._noticeCategory);
        }

        if (preflight.allReady || daemon._outputs.length === 0) {
            if (daemon._announcedProblems)
                ToastService.dismissCategory(daemon._noticeCategory);
            daemon._announcedProblems = "";
        }

        if (!preflight.allReady)
            return;
        if (daemon._isExternal) {
            daemon._hasTakenOver = true;
        } else if (!daemon._announcedReady) {
            daemon._announcedReady = true;
            const message = "Niri Parallax：所有屏幕的壁纸预检通过";
            console.info(message);
            ToastService.showInfo(message);
        }
    }

    Loader {
        active: daemon._isNiri && daemon._isExternal && daemon._hasTakenOver

        sourceComponent: DmsModules.BlurredWallpaperBackground {
            model: daemon._outputs
        }
    }

    Variants {
        id: wallpaperLayers

        model: daemon._outputs
        onInstancesChanged: Qt.callLater(daemon._checkOutputs)

        PanelWindow {
            id: backgroundWindow

            required property ShellScreen modelData
            readonly property string outputName: modelData?.name ?? ""
            readonly property bool preflightReady: wallpaper.preflightReady && !_surfaceFailed
            readonly property string preflightError: {
                return _surfaceFailed ? "背景图层被关闭或无法绘制" : wallpaper.preflightError;
            }
            readonly property bool _shouldDraw: {
                const canDraw = daemon._isExternal && daemon._hasTakenOver && wallpaper.hasWallpaper;
                return canDraw && daemon._outputs.includes(modelData);
            }
            property bool _surfaceFailed: false

            screen: modelData
            visible: _shouldDraw && !_surfaceFailed
            color: SettingsData.effectiveWallpaperBackgroundColor

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "dms-niri-parallax"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            // 单独的空掩码让指针输入穿透，不依赖 niri 图层规则。
            mask: Region {}

            onPreflightReadyChanged: Qt.callLater(daemon._checkOutputs)
            onPreflightErrorChanged: Qt.callLater(daemon._checkOutputs)
            onClosed: Qt.callLater(backgroundWindow._markSurfaceFailed)
            onResourcesLost: Qt.callLater(backgroundWindow._markSurfaceFailed)
            on_ShouldDrawChanged: {
                if (!backgroundWindow._shouldDraw)
                    backgroundWindow._surfaceFailed = false;
            }

            // 等窗口关闭后再记录故障，避免在 Quickshell 正销毁窗口时改变可见性。
            function _markSurfaceFailed(): void {
                if (backgroundWindow._shouldDraw)
                    backgroundWindow._surfaceFailed = true;
            }

            WallpaperContent {
                id: wallpaper

                anchors.fill: parent
                wallpaperPath: {
                    const output = backgroundWindow.outputName;
                    return output ? SessionData.getMonitorWallpaper(output) || "" : "";
                }
                fillMode: {
                    const output = backgroundWindow.outputName;
                    return output ? SessionData.getMonitorWallpaperFillMode(output) : "";
                }
                isVideoSource: VideoWallpaperService.isVideo(wallpaper.wallpaperPath)
                targetProgress: {
                    const progress = daemon._outputProgress.get(backgroundWindow.outputName);
                    return progress ?? Parallax.centerProgress;
                }
                animate: backgroundWindow.visible
                overviewBlur: backgroundWindow.visible && SettingsData.blurWallpaperOnOverview && NiriService.inOverview
            }
        }
    }
}
