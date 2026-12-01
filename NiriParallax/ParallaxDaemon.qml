pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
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
    readonly property string _scrollNoticeCategory: "dms-niri-parallax-scroll"
    readonly property string _workspaceNoticeCategory: "dms-niri-parallax-workspace"
    readonly property var _lastColumns: new Map()
    readonly property var _lastScrolls: new Map()
    readonly property var _workspaces: _isNiri ? NiriService.allWorkspaces : []
    readonly property bool _workspaceMode: _currentWorkspaceOnly
        && Parallax.workspaceBackgroundsAvailable(_workspaces)
    property var _outputProgress: new Map()
    property var _workspaceProgress: new Map()
    property bool _scrollOnly: false
    property bool _currentWorkspaceOnly: false
    property bool _overviewBlur: true
    property bool _overviewWallpaperBlur: false
    readonly property bool _mainWallpaperBlurActive: _overviewWallpaperBlur
        && _isNiri && _isExternal && _hasTakenOver && NiriService.inOverview === true
    property bool _overviewParallax: false
    property bool _overviewParallaxHorizontal: true
    property bool _overviewParallaxVertical: true
    property bool _overviewParallaxOnlyInOverview: true
    readonly property bool _overviewMotionEnabled: _overviewParallax
        && (_overviewParallaxHorizontal || _overviewParallaxVertical)
    readonly property bool _overviewUpdateRequested: overviewBackground.active && _overviewMotionEnabled
        && (!_overviewParallaxOnlyInOverview || (_isNiri && NiriService.inOverview === true))
    property bool _overviewReady: false
    readonly property bool _overviewUpdating: _overviewUpdateRequested && _overviewReady
    readonly property var _overviewVerticalProgress: _overviewUpdating && _overviewParallaxVertical
        ? Parallax.verticalProgressByOutput(_workspaces) : new Map()
    property bool _announcedScrollUnavailable: false
    property bool _announcedWorkspaceUnavailable: false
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
    onPluginServiceChanged: Qt.callLater(daemon._loadSettings)
    on_ScrollOnlyChanged: {
        daemon._lastScrolls.clear();
        Qt.callLater(daemon._updateProgress);
    }
    on_WorkspaceModeChanged: {
        if (daemon._workspaceMode)
            daemon._workspaceProgress = new Map();
        Qt.callLater(daemon._updateProgress);
    }
    on_CurrentWorkspaceOnlyChanged: Qt.callLater(daemon._updateProgress)
    on_OverviewUpdateRequestedChanged: {
        daemon._overviewReady = false;
        if (daemon._overviewUpdateRequested)
            Qt.callLater(daemon._updateProgress);
    }
    Component.onCompleted: {
        daemon._loadSettings();
        Qt.callLater(daemon._updateProgress);
        Qt.callLater(daemon._checkOutputs);
    }

    Connections {
        target: daemon.pluginService

        function onPluginDataChanged(changedPluginId: string): void {
            if (changedPluginId === daemon.pluginId)
                daemon._loadSettings();
        }
    }

    // 冷启动读取设置文件只触发属性变更，不经过插件保存信号。
    Connections {
        target: SettingsData

        function onPluginSettingsChanged(): void {
            Qt.callLater(daemon._loadSettings);
        }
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

    // 滚动与工作区门禁仅显式 true 启用；概览背板仅显式 false 关闭。
    function _loadSettings(): void {
        daemon._scrollOnly = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "scrollOnly", false) === true;
        daemon._currentWorkspaceOnly = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "currentWorkspaceOnly", false) === true;
        daemon._overviewBlur = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewBlur", true) !== false;
        daemon._overviewWallpaperBlur = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewWallpaperBlur", false) === true;
        daemon._overviewParallax = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewParallax", false) === true;
        daemon._overviewParallaxHorizontal = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewParallaxHorizontal", true) !== false;
        daemon._overviewParallaxVertical = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewParallaxVertical", true) !== false;
        daemon._overviewParallaxOnlyInOverview = daemon.pluginService?.loadPluginData(
            daemon.pluginId, "overviewParallaxOnlyInOverview", true) !== false;
    }

    // 工作区焦点和窗口布局来自不同事件，合并本轮更新再计算每屏进度。
    function _updateProgress(): void {
        const workspaces = daemon._workspaces;
        const windows = daemon._isNiri ? NiriService.windows : [];
        const workspaceProgress = daemon._workspaceMode ? new Map(daemon._workspaceProgress) : null;
        daemon._outputProgress = Parallax.progressByOutput(
            workspaces, windows, daemon._lastColumns,
            daemon._scrollOnly ? daemon._lastScrolls : null, workspaceProgress);
        if (workspaceProgress)
            daemon._workspaceProgress = workspaceProgress;
        else
            daemon._clearWorkspaceProgress();

        const workspaceUnavailable = daemon._currentWorkspaceOnly
            && workspaces.length > 0 && !daemon._workspaceMode
            && workspaces.some(workspace => workspace.output && !VideoWallpaperService.isVideo(
                SessionData.getMonitorWallpaper(workspace.output) || ""));
        if (workspaceUnavailable && !daemon._announcedWorkspaceUnavailable) {
            ToastService.showError("Niri Parallax 缺少工作区背景接口",
                "当前继续共用每屏背景。安装配套 niri 工作区背景补丁后才能启用独立取景。",
                "", daemon._workspaceNoticeCategory);
        } else if (!workspaceUnavailable && daemon._announcedWorkspaceUnavailable) {
            ToastService.dismissCategory(daemon._workspaceNoticeCategory);
        }
        daemon._announcedWorkspaceUnavailable = workspaceUnavailable;

        // 旧 niri 缺少信号时保持取景并提示，不能把焦点变化当作滚动。
        const unavailable = daemon._scrollOnly && workspaces.some(workspace => {
            const scroll = daemon._lastScrolls.get(workspace.id);
            return workspace.is_active && workspace.output && scroll?.revision === null;
        });
        if (unavailable && !daemon._announcedScrollUnavailable) {
            ToastService.showError("Niri Parallax 缺少滚动信号",
                "当前 niri 尚未提供视口滚动信号，壁纸将保持位置。请安装配套补丁，或关闭“仅屏幕滚动时视差”。",
                "", daemon._scrollNoticeCategory);
        } else if (!unavailable && daemon._announcedScrollUnavailable) {
            ToastService.dismissCategory(daemon._scrollNoticeCategory);
        }
        daemon._announcedScrollUnavailable = unavailable;
        daemon._overviewReady = daemon._overviewUpdateRequested;
    }

    function _clearWorkspaceProgress(): void {
        if (!daemon._workspaceMode && daemon._workspaceProgress.size > 0
                && !Array.from(wallpaperLayers.instances).some(output => output.activeWorkspaceOnly))
            daemon._workspaceProgress = new Map();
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
        id: overviewBackground

        active: daemon._isNiri && daemon._isExternal && daemon._hasTakenOver
        sourceComponent: daemon._overviewBlur ? blurredOverviewBackground : sharpOverviewBackground
    }

    Component {
        id: blurredOverviewBackground

        DmsModules.BlurredWallpaperBackground {
            model: daemon._outputs
        }
    }

    Component {
        id: sharpOverviewBackground

        SharpOverviewBackground {
            model: daemon._outputs
        }
    }

    property Instantiator _overviewTransforms: Instantiator {
        model: daemon._overviewMotionEnabled
            ? overviewBackground.item?.instances ?? [] : []

        delegate: OverviewTransform {
            required property var modelData
            readonly property string outputName: modelData.screen.name

            contentItem: modelData.contentItem
            updating: daemon._overviewUpdating
            horizontalTarget: daemon._overviewUpdating && daemon._overviewParallaxHorizontal
                ? daemon._outputProgress.get(outputName) ?? Parallax.centerProgress
                : Parallax.centerProgress
            verticalTarget: daemon._overviewUpdating && daemon._overviewParallaxVertical
                ? daemon._overviewVerticalProgress.get(outputName) ?? Parallax.centerProgress
                : Parallax.centerProgress
        }
    }

    // 原生模糊背板遇到空封面会清空缓存，只向它提交主壁纸已成功解码的来源。
    property Instantiator _overviewSources: Instantiator {
        model: daemon._overviewBlur ? overviewBackground.item?.instances ?? [] : []

        delegate: Binding {
            id: overviewSource

            required property var modelData
            readonly property var output: Array.from(wallpaperLayers.instances).find(
                entry => entry.outputName === modelData.screen.name)
            property var sessionConnection: null

            onTargetChanged: _findSessionConnection()
            Component.onCompleted: _findSessionConnection()

            function _findSessionConnection(): void {
                sessionConnection = Array.from(target?.data ?? []).find(
                    entry => entry instanceof Connections && entry.target === SessionData) ?? null;
            }

            target: Array.from(modelData.contentItem?.children ?? []).find(
                child => typeof child.regenerate === "function") ?? null
            property: "source"
            value: output?.layers.find(layer => layer.displayedPath)?.displayedPath ?? ""
            when: target !== null
            restoreMode: Binding.RestoreBinding

            // 原生明暗模式回调会直接写空 source；来源改由已解码图片驱动，保留尺寸重算信号。
            property Binding sessionConnectionGate: Binding {
                target: overviewSource.sessionConnection
                property: "enabled"
                value: false
                when: target !== null
                restoreMode: Binding.RestoreBindingOrValue
            }
            property Connections monitorChanges: Connections {
                target: SessionData

                function onMonitorWallpaperFillModesChanged(): void {
                    overviewSource.target?.regenerate();
                }
                function onPerMonitorWallpaperChanged(): void {
                    overviewSource.target?.regenerate();
                }
            }
        }
    }

    Variants {
        id: wallpaperLayers

        model: daemon._outputs
        onInstancesChanged: {
            Qt.callLater(daemon._checkOutputs);
            Qt.callLater(daemon._clearWorkspaceProgress);
        }

        WallpaperOutput {
            id: output

            workspaces: daemon._workspaces.filter(workspace => workspace.output === output.outputName)
            currentWorkspaceOnly: daemon._workspaceMode
            workspaceProgress: daemon._workspaceProgress
            sharedProgress: daemon._outputProgress.get(outputName) ?? Parallax.centerProgress
            drawAllowed: daemon._isExternal && daemon._hasTakenOver && daemon._outputs.includes(modelData)
            wallpaperPath: outputName ? SessionData.getMonitorWallpaper(outputName) || "" : ""
            fillMode: outputName ? SessionData.getMonitorWallpaperFillMode(outputName) : ""
            isVideoSource: VideoWallpaperService.isVideo(wallpaperPath)
            readonly property string videoPoster: isVideoSource
                ? SessionData.getMonitorWallpaperImage(outputName) || "" : ""
            readonly property bool videoPosterPending: isVideoSource
                && VideoWallpaperService.framePending(wallpaperPath)
            layerComponent: backgroundLayer

            onPreflightReadyChanged: Qt.callLater(daemon._checkOutputs)
            onPreflightErrorChanged: Qt.callLater(daemon._checkOutputs)
            onActiveWorkspaceOnlyChanged: Qt.callLater(daemon._clearWorkspaceProgress)
            onWallpaperPathChanged: Qt.callLater(daemon._updateProgress)
        }
    }

    Component {
        id: backgroundLayer

        PanelWindow {
            id: backgroundWindow

            required property WallpaperOutput wallpaperOutput
            required property var workspaceId
            required property string layerNamespace
            readonly property bool preflightReady: wallpaper.preflightReady && !_surfaceFailed
            readonly property string displayedPath: wallpaper.displayedPath
            readonly property string preflightError: {
                return _surfaceFailed ? "背景图层被关闭或无法绘制" : wallpaper.preflightError;
            }
            readonly property bool _shouldDraw: {
                const scoped = backgroundWindow.workspaceId !== null;
                return wallpaperOutput.drawAllowed && wallpaper.hasWallpaper
                    && wallpaperOutput.activeWorkspaceOnly === scoped;
            }
            property bool _surfaceFailed: false

            screen: wallpaperOutput.modelData
            visible: _shouldDraw && !_surfaceFailed
            color: SettingsData.effectiveWallpaperBackgroundColor

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: layerNamespace
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            // 单独的空掩码让指针输入穿透，不依赖 niri 图层规则。
            mask: Region {}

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

            WallpaperMedia {
                id: wallpaper

                anchors.fill: parent
                wallpaperPath: backgroundWindow.wallpaperOutput.wallpaperPath
                fillMode: backgroundWindow.wallpaperOutput.fillMode
                isVideoSource: backgroundWindow.wallpaperOutput.isVideoSource
                posterPath: backgroundWindow.wallpaperOutput.videoPoster
                posterPending: backgroundWindow.wallpaperOutput.videoPosterPending
                playbackEnabled: backgroundWindow.visible && backgroundWindow.workspaceId === null
                shouldPlay: playbackEnabled && !NiriService.inOverview
                    && !IdleService.isShellLocked && !IdleService.monitorsOff
                    && !CompositorService.fullscreenToplevelOnScreen(backgroundWindow.screen)
                    && !(SettingsData.pauseVideoWallpaperOnBattery
                        && BatteryService.batteryAvailable && !BatteryService.isPluggedIn)
                showPoster: NiriService.inOverview === true
                advanceOnEnd: isVideoSource && WallpaperCyclingService.advancesOnVideoEnd(
                    backgroundWindow.wallpaperOutput.outputName)
                blurEnabled: backgroundWindow.visible && daemon._mainWallpaperBlurActive
                targetProgress: {
                    const output = backgroundWindow.wallpaperOutput;
                    return backgroundWindow.workspaceId === null ? output.sharedProgress
                        : output.workspaceProgress?.get(backgroundWindow.workspaceId) ?? Parallax.centerProgress;
                }
                animate: backgroundWindow.visible

                onVideoEnded: WallpaperCyclingService.handleVideoEnded(
                    backgroundWindow.wallpaperOutput.outputName)
                onPlaybackErrorChanged: {
                    const category = daemon._noticeCategory + "-video-"
                        + backgroundWindow.wallpaperOutput.outputName;
                    if (playbackError) {
                        console.warn("Niri Parallax 视频播放失败：", playbackError);
                        ToastService.showError("Niri Parallax 已显示视频封面",
                            backgroundWindow.wallpaperOutput.outputName + "：" + playbackError,
                            "", category);
                    } else {
                        ToastService.dismissCategory(category);
                    }
                }
            }
        }
    }
}
