pragma ComponentBehavior: Bound

import QtQuick
import QtTest

TestCase {
    id: suite

    name: "DaemonSettings"
    property var daemonInstance: null
    property var backdropLoader: null
    property var currentPluginService: pluginServiceState
    property var backdropWindows: []

    QtObject {
        id: settingsState

        property var screenPreferences: ({})
        property var pluginSettings: ({})

        function getPluginSetting(pluginId, key, defaultValue) {
            return pluginSettings[pluginId]?.[key] ?? defaultValue;
        }
    }

    QtObject {
        id: pluginServiceState

        property var savedData: null

        signal pluginDataChanged(string changedPluginId)

        function loadPluginData(pluginId, key, defaultValue) {
            return savedData === null
                ? settingsState.getPluginSetting(pluginId, key, defaultValue)
                : savedData[key] ?? defaultValue;
        }

        function savePluginData(pluginId, key, value) {
            const updated = Object.assign({}, settingsState.pluginSettings);
            updated[pluginId] = Object.assign({}, updated[pluginId], { [key]: value });
            settingsState.pluginSettings = updated;
            pluginDataChanged(pluginId);
        }
    }

    QtObject {
        id: compositorState

        property bool isNiri: true
    }

    QtObject {
        id: niriState

        property var allWorkspaces: []
        property var windows: []
        property bool titleOnlyWindowsUpdate: false
        property var inOverview: false
    }

    QtObject {
        id: shellLayoutState

        property var realScreens: []
    }

    QtObject {
        id: toastState

        property int errors: 0

        function showError(title, details, action, category) {
            ++errors;
        }

        function dismissCategory(category) {}
    }

    QtObject {
        id: videoState

        function isVideo(path) {
            return path.endsWith(".mp4");
        }
    }

    QtObject {
        id: sessionState

        property string wallpaperPath: "/tmp/wallpaper.png"
        property bool perModeWallpaper: false
        property bool isLightMode: false
        signal monitorWallpaperFillModesChanged()
        signal perMonitorWallpaperChanged()

        function getMonitorWallpaper(outputName) {
            return wallpaperPath;
        }
    }

    function init() {
        failOnWarning(/ReferenceError|TypeError|Binding loop|Unable to assign|Cannot assign/);
        currentPluginService = pluginServiceState;
        pluginServiceState.savedData = null;
        settingsState.screenPreferences = {};
        settingsState.pluginSettings = {};
        compositorState.isNiri = true;
        toastState.errors = 0;
        sessionState.wallpaperPath = "/tmp/wallpaper.png";
        sessionState.perModeWallpaper = false;
        sessionState.isLightMode = false;
        niriState.inOverview = false;
        backdropWindows = [];
        earlyBackdropSource = false;
        niriState.allWorkspaces = [
            { id: 10, output: "DP-1", active_window_id: 11, is_active: true }
        ];
        setWindows(0, 1);
    }

    function cleanup() {
        if (daemonInstance) {
            daemonInstance.destroy();
            daemonInstance = null;
        }
        backdropLoader = null;
    }

    function setWindows(revision, targetColumn) {
        niriState.windows = [1, 5, 9].map((column, index) => ({
            id: 11 + index,
            workspace_id: 10,
            is_floating: false,
            layout: {
                pos_in_scrolling_layout: [column, 1],
                scrolling_view: { revision: revision, target_column: targetColumn }
            }
        }));
    }

    function setFocus(windowId) {
        niriState.allWorkspaces = [
            { id: 10, output: "DP-1", active_window_id: windowId, is_active: true }
        ];
    }

    function createDaemon() {
        const request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../NiriParallax/ParallaxDaemon.qml"), false);
        request.send();
        verify(request.status === 0 || request.status === 200);
        const renderingStart = request.responseText.indexOf("\n    Variants {");
        verify(renderingStart > 0);
        // 只隔离桌面服务和图层，设置同步与进度计算直接运行仓库当前源码。
        let source = request.responseText.slice(0, renderingStart);
        source = source.replace(/^import (Quickshell|qs\.).*$/gm, "");
        source = source.replace("required property string pluginId",
            'property string pluginId: "niriParallax"');
        source = source.replace("required property var pluginService",
            "property var pluginService: suite.currentPluginService");
        source = source.replace("DmsModules.BlurredWallpaperBackground {",
            "QtObject {\n            readonly property bool blurred: true"
            + "\n            property var instances: suite.backdropWindows\n            property var model");
        source = source.replace("SharpOverviewBackground {",
            "QtObject {\n            readonly property bool blurred: false"
            + "\n            property var instances: suite.backdropWindows\n            property var model");
        const services = {
            SettingsData: "settingsState",
            CompositorService: "compositorState",
            NiriService: "niriState",
            ShellLayout: "shellLayoutState",
            ToastService: "toastState",
            SessionData: "sessionState",
            VideoWallpaperService: "videoState"
        };
        for (const serviceName of Object.keys(services)) {
            source = source.replace(new RegExp("\\b" + serviceName + "\\b", "g"),
                services[serviceName]);
        }
        source += "\n    property var wallpaperLayers: ({ instances: [] })\n}\n";
        daemonInstance = Qt.createQmlObject(source, suite,
            Qt.resolvedUrl("../NiriParallax/DaemonSettingsTest.qml"));
        verify(daemonInstance);
        backdropLoader = Array.from(daemonInstance.children).find(
            child => child.sourceComponent !== undefined);
        verify(backdropLoader);
        tryVerify(() => daemonInstance._outputProgress.has("DP-1"));
        return daemonInstance;
    }

    function test_overviewBlurDefaults_data() {
        return [
            { tag: "missing", value: undefined, enabled: true },
            { tag: "enabled", value: true, enabled: true },
            { tag: "disabled", value: false, enabled: false },
            { tag: "null", value: null, enabled: true },
            { tag: "string", value: "false", enabled: true },
            { tag: "zero", value: 0, enabled: true }
        ];
    }

    function test_overviewBlurDefaults(row) {
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { overviewBlur: row.value } };
        createDaemon();
        compare(daemonInstance._overviewBlur, row.enabled);
        compare(backdropLoader.item, null);
        daemonInstance._hasTakenOver = true;
        tryCompare(backdropLoader, "active", true);
        tryVerify(() => backdropLoader.item !== null);
        compare(backdropLoader.item.blurred, row.enabled);
    }

    function test_overviewSettingArrivesAfterCreationAndIsRemoved() {
        settingsState.screenPreferences = { wallpaper: [] };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        tryVerify(() => backdropLoader.item !== null);
        settingsState.pluginSettings = { niriParallax: { overviewBlur: false } };
        tryCompare(daemonInstance, "_overviewBlur", false);
        compare(backdropLoader.active, true);
        verify(backdropLoader.item !== null);
        compare(backdropLoader.item.blurred, false);
        settingsState.pluginSettings = {};
        tryVerify(() => backdropLoader.item !== null && backdropLoader.item.blurred);
        compare(daemonInstance._overviewBlur, true);
    }

    function test_overviewServiceArrivesAfterCreation() {
        currentPluginService = null;
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { overviewBlur: false } };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        tryVerify(() => backdropLoader.item !== null);
        currentPluginService = pluginServiceState;
        tryCompare(daemonInstance, "_overviewBlur", false);
        compare(backdropLoader.active, true);
        verify(backdropLoader.item !== null);
        compare(backdropLoader.item.blurred, false);
    }

    function test_overviewWallpaperBlurDefaultsAndInvalidValues_data() {
        return [
            { tag: "missing", value: undefined, enabled: false },
            { tag: "true", value: true, enabled: true },
            { tag: "false", value: false, enabled: false },
            { tag: "null", value: null, enabled: false },
            { tag: "true-string", value: "true", enabled: false },
            { tag: "false-string", value: "false", enabled: false },
            { tag: "zero", value: 0, enabled: false },
            { tag: "one", value: 1, enabled: false },
            { tag: "array", value: [], enabled: false },
            { tag: "object", value: {}, enabled: false }
        ];
    }

    function test_overviewWallpaperBlurDefaultsAndInvalidValues(row) {
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = {
            niriParallax: { overviewWallpaperBlur: row.value }
        };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        niriState.inOverview = true;
        compare(daemonInstance._overviewWallpaperBlur, row.enabled);
        compare(daemonInstance._mainWallpaperBlurActive, row.enabled);
    }

    function test_mainWallpaperBlurRequiresEveryGate_data() {
        return Array.from({ length: 16 }, (unused, mask) => ({
            tag: String(mask),
            isNiri: Boolean(mask & 1),
            isExternal: Boolean(mask & 2),
            hasTakenOver: Boolean(mask & 4),
            inOverview: Boolean(mask & 8),
            active: mask === 15
        }));
    }

    function test_mainWallpaperBlurRequiresEveryGate(row) {
        settingsState.screenPreferences = row.isExternal ? { wallpaper: [] } : {};
        settingsState.pluginSettings = { niriParallax: { overviewWallpaperBlur: true } };
        createDaemon();
        compositorState.isNiri = row.isNiri;
        daemonInstance._hasTakenOver = row.hasTakenOver;
        niriState.inOverview = row.inOverview;
        compare(daemonInstance._overviewWallpaperBlur, true);
        compare(daemonInstance._mainWallpaperBlurActive, row.active, row.tag);
    }

    function test_mainWallpaperBlurRequiresBooleanOverview_data() {
        return test_overviewWallpaperBlurDefaultsAndInvalidValues_data();
    }

    function test_mainWallpaperBlurRequiresBooleanOverview(row) {
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { overviewWallpaperBlur: true } };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        niriState.inOverview = row.value;
        compare(daemonInstance._mainWallpaperBlurActive, row.enabled);
    }

    function test_mainWallpaperBlurTracksOverviewAndTakeover() {
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { overviewWallpaperBlur: true } };
        createDaemon();
        niriState.inOverview = true;
        compare(daemonInstance._mainWallpaperBlurActive, false);
        daemonInstance._hasTakenOver = true;
        compare(daemonInstance._mainWallpaperBlurActive, true);
        niriState.inOverview = false;
        compare(daemonInstance._mainWallpaperBlurActive, false);
        niriState.inOverview = true;
        compare(daemonInstance._mainWallpaperBlurActive, true);
        daemonInstance._hasTakenOver = false;
        compare(daemonInstance._mainWallpaperBlurActive, false);
        daemonInstance._hasTakenOver = true;
        compare(daemonInstance._mainWallpaperBlurActive, true);
        settingsState.screenPreferences = {};
        compare(daemonInstance._hasTakenOver, false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
        settingsState.screenPreferences = { wallpaper: [] };
        compare(daemonInstance._mainWallpaperBlurActive, false);
        daemonInstance._hasTakenOver = true;
        compare(daemonInstance._mainWallpaperBlurActive, true);
        compositorState.isNiri = false;
        compare(daemonInstance._mainWallpaperBlurActive, false);
        compositorState.isNiri = true;
        compare(daemonInstance._mainWallpaperBlurActive, false);
        daemonInstance._hasTakenOver = true;
        compare(daemonInstance._mainWallpaperBlurActive, true);
    }

    function test_overviewWallpaperSettingArrivesLateAndRemovalDisables_data() {
        return [
            { tag: "key-removed", settings: { niriParallax: {} } },
            { tag: "plugin-removed", settings: {} }
        ];
    }

    function test_overviewWallpaperSettingArrivesLateAndRemovalDisables(row) {
        settingsState.screenPreferences = { wallpaper: [] };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        niriState.inOverview = true;
        compare(daemonInstance._overviewWallpaperBlur, false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
        settingsState.pluginSettings = { niriParallax: { overviewWallpaperBlur: true } };
        tryCompare(daemonInstance, "_overviewWallpaperBlur", true);
        compare(daemonInstance._mainWallpaperBlurActive, true);
        settingsState.pluginSettings = row.settings;
        tryCompare(daemonInstance, "_overviewWallpaperBlur", false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
    }

    function test_overviewWallpaperServiceArrivalRemovalAndRestoration() {
        currentPluginService = null;
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { overviewWallpaperBlur: true } };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        niriState.inOverview = true;
        compare(daemonInstance._overviewWallpaperBlur, false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
        currentPluginService = pluginServiceState;
        tryCompare(daemonInstance, "_overviewWallpaperBlur", true);
        compare(daemonInstance._mainWallpaperBlurActive, true);
        currentPluginService = null;
        tryCompare(daemonInstance, "_overviewWallpaperBlur", false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
        currentPluginService = pluginServiceState;
        tryCompare(daemonInstance, "_overviewWallpaperBlur", true);
        compare(daemonInstance._mainWallpaperBlurActive, true);
    }

    function test_overviewWallpaperSaveSignalReloadsOnlyMatchingPlugin() {
        settingsState.screenPreferences = { wallpaper: [] };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        niriState.inOverview = true;
        pluginServiceState.savedData = { overviewWallpaperBlur: true };
        pluginServiceState.pluginDataChanged("otherPlugin");
        wait(0);
        compare(daemonInstance._overviewWallpaperBlur, false);
        compare(daemonInstance._mainWallpaperBlurActive, false);
        for (const enabled of [true, false, true, false]) {
            pluginServiceState.savedData = { overviewWallpaperBlur: enabled };
            pluginServiceState.pluginDataChanged("niriParallax");
            tryCompare(daemonInstance, "_overviewWallpaperBlur", enabled);
            compare(daemonInstance._mainWallpaperBlurActive, enabled);
        }
        compare(settingsState.pluginSettings, {});
    }

    function test_overviewWallpaperChangesPreserveSettingsAndScrollBaseline_data() {
        return [
            { tag: "sharp-without-motion", overviewBlur: false, overviewParallax: false },
            { tag: "blurred-with-motion", overviewBlur: true, overviewParallax: true }
        ];
    }

    function test_overviewWallpaperChangesPreserveSettingsAndScrollBaseline(row) {
        enableWorkspaceCapability();
        startOverview({
            scrollOnly: true,
            currentWorkspaceOnly: true,
            overviewBlur: row.overviewBlur,
            overviewParallax: row.overviewParallax,
            overviewParallaxHorizontal: true,
            overviewParallaxVertical: false,
            overviewParallaxOnlyInOverview: true
        });
        niriState.inOverview = true;
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, { active_window_id: 12 }));
        tryVerify(() => daemonInstance._lastColumns.get(10) === 5);
        compare(daemonInstance._outputProgress.get("DP-1"), 0);
        setWindows(1, 9);
        tryVerify(() => daemonInstance._workspaceProgress.get(10) === 0.4);
        const progress = daemonInstance._outputProgress;
        const workspaceProgress = daemonInstance._workspaceProgress;
        for (const enabled of [true, false, true]) {
            pluginServiceState.savePluginData("niriParallax", "overviewWallpaperBlur", enabled);
            tryCompare(daemonInstance, "_overviewWallpaperBlur", enabled);
            wait(0);
            compare(daemonInstance._mainWallpaperBlurActive, enabled);
            compare(daemonInstance._outputProgress, progress);
            compare(daemonInstance._workspaceProgress, workspaceProgress);
            compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
            compare(daemonInstance._lastColumns.get(10), 5);
            compare(daemonInstance._scrollOnly, true);
            compare(daemonInstance._currentWorkspaceOnly, true);
            compare(daemonInstance._overviewBlur, row.overviewBlur);
            compare(backdropLoader.item.blurred, row.overviewBlur);
            compare(daemonInstance._overviewParallax, row.overviewParallax);
            compare(daemonInstance._overviewParallaxHorizontal, true);
            compare(daemonInstance._overviewParallaxVertical, false);
            compare(daemonInstance._overviewParallaxOnlyInOverview, true);
        }
        pluginServiceState.savePluginData("otherPlugin", "overviewWallpaperBlur", false);
        wait(0);
        compare(daemonInstance._overviewWallpaperBlur, true);
        compare(daemonInstance._mainWallpaperBlurActive, true);
        compare(daemonInstance._outputProgress, progress);
        compare(daemonInstance._workspaceProgress, workspaceProgress);
        compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, { active_window_id: 13 }));
        tryVerify(() => daemonInstance._lastColumns.get(10) === 9);
        compare(daemonInstance._outputProgress.get("DP-1"), 0.4);
        compare(daemonInstance._workspaceProgress.get(10), 0.4);
        setWindows(2, 1);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0);
        compare(daemonInstance._workspaceProgress.get(10), 0);
        compare(daemonInstance._lastScrolls.get(10), { revision: 2, progress: 0 });
        compare(toastState.errors, 0);
    }

    function test_overviewTogglePreservesScrollBaseline() {
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        verifyScrollGate();
        daemonInstance._hasTakenOver = true;
        tryVerify(() => backdropLoader.item !== null);
        const progress = daemonInstance._outputProgress;
        pluginServiceState.savePluginData("niriParallax", "overviewBlur", false);
        tryCompare(daemonInstance, "_overviewBlur", false);
        compare(backdropLoader.active, true);
        verify(backdropLoader.item !== null);
        compare(backdropLoader.item.blurred, false);
        pluginServiceState.savePluginData("niriParallax", "overviewBlur", true);
        tryVerify(() => backdropLoader.item !== null && backdropLoader.item.blurred);
        compare(daemonInstance._outputProgress, progress);
        compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
    }

    function test_overviewBackdropUnloadsOutsideTakeover() {
        createDaemon();
        daemonInstance._hasTakenOver = true;
        compare(backdropLoader.item, null);
        settingsState.screenPreferences = { wallpaper: [] };
        tryVerify(() => backdropLoader.item !== null);
        settingsState.screenPreferences = {};
        tryCompare(backdropLoader, "active", false);
        compare(backdropLoader.item, null);
        compare(daemonInstance._hasTakenOver, false);
        settingsState.screenPreferences = { wallpaper: [] };
        daemonInstance._hasTakenOver = true;
        tryVerify(() => backdropLoader.item !== null);
        compositorState.isNiri = false;
        tryCompare(backdropLoader, "active", false);
        compare(backdropLoader.item, null);
    }

    function verifyScrollGate() {
        tryCompare(daemonInstance, "_scrollOnly", true);
        tryVerify(() => daemonInstance._lastScrolls.get(10)?.revision === 0);
        setFocus(12);
        tryVerify(() => daemonInstance._lastColumns.get(10) === 5);
        compare(daemonInstance._outputProgress.get("DP-1"), 0);
        setWindows(1, 9);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
        compare(toastState.errors, 0);
    }

    function test_savedSettingBeforeDaemonCreation() {
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        verifyScrollGate();
    }

    function test_savedSettingArrivesAfterDaemonCreation() {
        createDaemon();
        compare(daemonInstance._scrollOnly, false);
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        verifyScrollGate();
    }

    function test_settingRemovalRestoresDefault() {
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        compare(daemonInstance._scrollOnly, true);
        settingsState.pluginSettings = {};
        tryCompare(daemonInstance, "_scrollOnly", false);
        setFocus(13);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
    }

    function test_manualToggleRestoresGate() {
        createDaemon();
        pluginServiceState.savePluginData("niriParallax", "scrollOnly", true);
        verifyScrollGate();
        pluginServiceState.savePluginData("niriParallax", "scrollOnly", false);
        setFocus(11);
        tryCompare(daemonInstance, "_scrollOnly", false);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0);
    }

    function test_unrelatedSettingReloadPreservesScrollBaseline() {
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        setFocus(12);
        tryVerify(() => daemonInstance._lastColumns.get(10) === 5);
        settingsState.pluginSettings = {
            niriParallax: { scrollOnly: true },
            otherPlugin: { enabled: true }
        };
        wait(0);
        compare(daemonInstance._lastScrolls.get(10), { revision: 0, progress: 0 });
        setFocus(13);
        tryVerify(() => daemonInstance._lastColumns.get(10) === 9);
        compare(daemonInstance._outputProgress.get("DP-1"), 0);
    }

    function test_serviceArrivesAfterDaemonCreation() {
        currentPluginService = null;
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        compare(daemonInstance._scrollOnly, false);
        currentPluginService = pluginServiceState;
        verifyScrollGate();
    }

    function test_onlyExplicitTrueEnablesGate_data() {
        return [
            { tag: "missing", value: undefined },
            { tag: "false", value: false },
            { tag: "string", value: "true" },
            { tag: "number", value: 1 },
            { tag: "null", value: null }
        ];
    }

    function test_onlyExplicitTrueEnablesGate(row) {
        settingsState.pluginSettings = { niriParallax: { scrollOnly: row.value } };
        createDaemon();
        compare(daemonInstance._scrollOnly, false);
        setFocus(13);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
    }

    function enableWorkspaceCapability() {
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, {
                background_namespace: "dms-niri-parallax-workspace-" + workspace.id
            }));
    }

    function test_workspaceSettingArrivesAfterCreationAndIsRemoved() {
        enableWorkspaceCapability();
        createDaemon();
        compare(daemonInstance._currentWorkspaceOnly, false);
        compare(daemonInstance._workspaceProgress.size, 0);
        settingsState.pluginSettings = { niriParallax: { currentWorkspaceOnly: true } };
        tryCompare(daemonInstance, "_workspaceMode", true);
        tryVerify(() => daemonInstance._workspaceProgress.has(10));
        compare(daemonInstance._workspaceProgress.get(10), 0);
        settingsState.pluginSettings = {};
        tryCompare(daemonInstance, "_currentWorkspaceOnly", false);
        tryVerify(() => daemonInstance._workspaceProgress.size === 0);
        compare(toastState.errors, 0);
    }

    function test_savedWorkspaceSettingBeforeCreation() {
        enableWorkspaceCapability();
        settingsState.pluginSettings = { niriParallax: { currentWorkspaceOnly: true } };
        createDaemon();
        compare(daemonInstance._workspaceMode, true);
        tryVerify(() => daemonInstance._workspaceProgress.has(10));
        compare(toastState.errors, 0);
    }

    function test_workspaceGateRequiresExplicitTrue_data() {
        return test_onlyExplicitTrueEnablesGate_data();
    }

    function test_workspaceGateRequiresExplicitTrue(row) {
        enableWorkspaceCapability();
        settingsState.pluginSettings = { niriParallax: { currentWorkspaceOnly: row.value } };
        createDaemon();
        compare(daemonInstance._currentWorkspaceOnly, false);
        compare(daemonInstance._workspaceMode, false);
        compare(daemonInstance._workspaceProgress.size, 0);
        compare(toastState.errors, 0);
    }

    function test_oldNiriKeepsSharedAndWarnsOnlyOnce() {
        settingsState.pluginSettings = { niriParallax: { currentWorkspaceOnly: true } };
        createDaemon();
        compare(daemonInstance._workspaceMode, false);
        compare(daemonInstance._workspaceProgress.size, 0);
        compare(toastState.errors, 1);
        setFocus(12);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.2);
        compare(toastState.errors, 1);
        enableWorkspaceCapability();
        tryCompare(daemonInstance, "_workspaceMode", true);
        tryVerify(() => daemonInstance._workspaceProgress.get(10) === 0.2);
        tryCompare(daemonInstance, "_announcedWorkspaceUnavailable", false);
    }

    function test_videoDoesNotRequireWorkspacePatch() {
        sessionState.wallpaperPath = "/tmp/wallpaper.mp4";
        settingsState.pluginSettings = { niriParallax: { currentWorkspaceOnly: true } };
        createDaemon();
        compare(daemonInstance._currentWorkspaceOnly, true);
        compare(daemonInstance._workspaceMode, false);
        compare(toastState.errors, 0);
        sessionState.wallpaperPath = "/tmp/wallpaper.png";
        daemonInstance._updateProgress();
        compare(toastState.errors, 1);
        sessionState.wallpaperPath = "/tmp/wallpaper.mp4";
        daemonInstance._updateProgress();
        compare(daemonInstance._announcedWorkspaceUnavailable, false);
    }

    function test_workspaceTogglePreservesScrollBaseline() {
        enableWorkspaceCapability();
        settingsState.pluginSettings = { niriParallax: { scrollOnly: true } };
        createDaemon();
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, { active_window_id: 12 }));
        tryVerify(() => daemonInstance._lastColumns.get(10) === 5);
        compare(daemonInstance._outputProgress.get("DP-1"), 0);
        pluginServiceState.savePluginData("niriParallax", "currentWorkspaceOnly", true);
        tryCompare(daemonInstance, "_workspaceMode", true);
        tryVerify(() => daemonInstance._workspaceProgress.has(10));
        compare(daemonInstance._workspaceProgress.get(10), 0);
        setWindows(1, 9);
        tryVerify(() => daemonInstance._workspaceProgress.get(10) === 0.4);
        pluginServiceState.savePluginData("niriParallax", "currentWorkspaceOnly", false);
        tryCompare(daemonInstance, "_workspaceMode", false);
        tryVerify(() => daemonInstance._workspaceProgress.size === 0);
        compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
        compare(toastState.errors, 0);
    }

    function test_capabilityRemovalFallsBackWithoutResettingScroll() {
        enableWorkspaceCapability();
        settingsState.pluginSettings = {
            niriParallax: { scrollOnly: true, currentWorkspaceOnly: true }
        };
        createDaemon();
        setWindows(1, 9);
        tryVerify(() => daemonInstance._workspaceProgress.get(10) === 0.4);
        setFocus(12);
        tryCompare(daemonInstance, "_workspaceMode", false);
        tryVerify(() => daemonInstance._workspaceProgress.size === 0);
        compare(daemonInstance._outputProgress.get("DP-1"), 0.4);
        compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
        compare(toastState.errors, 1);
    }

    Component {
        id: backdropSourceComponent

        Item {
            id: nativeBackdrop

            property string source: "/unready-poster.png"
            readonly property string displaySource: source
            property int regenerations: 0

            function regenerate() {
                ++regenerations;
            }

            Connections {
                target: sessionState

                function onIsLightModeChanged() {
                    if (sessionState.perModeWallpaper)
                        nativeBackdrop.source = sessionState.wallpaperPath;
                }
                function onMonitorWallpaperFillModesChanged() {
                    nativeBackdrop.regenerate();
                }
                function onPerMonitorWallpaperChanged() {
                    nativeBackdrop.regenerate();
                }
            }
        }
    }

    Component {
        id: displayedSourceComponent

        QtObject {
            property string displayedPath: "file:///tmp/previous-poster.png"
        }
    }

    function test_blurredBackdropUsesSuccessfullyDisplayedSource_data() {
        return [{ tag: "late-root", createEarly: false }, { tag: "existing-root", createEarly: true }];
    }

    function test_blurredBackdropUsesSuccessfullyDisplayedSource(row) {
        earlyBackdropSource = row.createEarly;
        const window = startOverview({ overviewBlur: true });
        const content = row.createEarly ? window.contentItem.children[0]
            : createTemporaryObject(backdropSourceComponent, window.contentItem);
        verify(content);
        const layer = createTemporaryObject(displayedSourceComponent, suite);
        daemonInstance.wallpaperLayers = { instances: [{
            outputName: "DP-1", layers: [layer]
        }] };
        tryCompare(content, "source", layer.displayedPath);
        sessionState.wallpaperPath = "/tmp/next-video.mp4";
        wait(0);
        compare(content.source, "file:///tmp/previous-poster.png");
        layer.displayedPath = "file:///tmp/new-ready-poster.png";
        tryCompare(content, "source", layer.displayedPath);
        sessionState.wallpaperPath = "";
        sessionState.perModeWallpaper = true;
        sessionState.isLightMode = true;
        compare(content.source, layer.displayedPath);
        compare(content.regenerations, 0);
        sessionState.monitorWallpaperFillModesChanged();
        sessionState.perMonitorWallpaperChanged();
        compare(content.regenerations, 2);
        backdropWindows = [];
        tryCompare(daemonInstance._overviewSources, "count", 0);
        const restored = Array.from(content.data).find(
            entry => entry instanceof Connections && entry.target === sessionState);
        verify(restored);
        tryCompare(restored, "enabled", true);
        sessionState.isLightMode = false;
        compare(content.source, "");
    }

    Component {
        id: backdropWindowComponent

        QtObject {
            property var screen: ({ name: "DP-1" })
            property Item contentItem: Item {
                width: 400
                height: 200
            }
        }
    }

    property bool earlyBackdropSource: false

    function startOverview(properties = {}) {
        const window = createTemporaryObject(backdropWindowComponent, suite);
        verify(window);
        if (earlyBackdropSource)
            verify(createTemporaryObject(backdropSourceComponent, window.contentItem));
        backdropWindows = [window];
        settingsState.screenPreferences = { wallpaper: [] };
        settingsState.pluginSettings = {
            niriParallax: Object.assign({ overviewParallax: true }, properties)
        };
        createDaemon();
        daemonInstance._hasTakenOver = true;
        tryVerify(() => backdropLoader.item !== null);
        return window;
    }

    function test_overviewParallaxDefaultsAndInvalidValues_data() {
        return [
            { tag: "missing", value: undefined, enabled: false, option: true },
            { tag: "true", value: true, enabled: true, option: true },
            { tag: "false", value: false, enabled: false, option: false },
            { tag: "null", value: null, enabled: false, option: true },
            { tag: "string", value: "true", enabled: false, option: true },
            { tag: "zero", value: 0, enabled: false, option: true },
            { tag: "one", value: 1, enabled: false, option: true }
        ];
    }

    function test_overviewParallaxDefaultsAndInvalidValues(row) {
        settingsState.pluginSettings = { niriParallax: {
            overviewParallax: row.value,
            overviewParallaxHorizontal: row.value,
            overviewParallaxVertical: row.value,
            overviewParallaxOnlyInOverview: row.value
        } };
        createDaemon();
        compare(daemonInstance._overviewParallax, row.enabled);
        compare(daemonInstance._overviewParallaxHorizontal, row.option);
        compare(daemonInstance._overviewParallaxVertical, row.option);
        compare(daemonInstance._overviewParallaxOnlyInOverview, row.option);
        compare(daemonInstance._overviewTransforms.count, 0);
        compare(daemonInstance._overviewVerticalProgress.size, 0);
    }

    function test_overviewMotionSettingsArriveLateAndRemovalRestoresDefaults() {
        currentPluginService = null;
        startOverview({
            overviewParallaxHorizontal: false,
            overviewParallaxVertical: false,
            overviewParallaxOnlyInOverview: false
        });
        compare(daemonInstance._overviewParallax, false);
        currentPluginService = pluginServiceState;
        tryCompare(daemonInstance, "_overviewParallax", true);
        compare(daemonInstance._overviewParallaxHorizontal, false);
        compare(daemonInstance._overviewParallaxVertical, false);
        compare(daemonInstance._overviewParallaxOnlyInOverview, false);
        compare(daemonInstance._overviewTransforms.count, 0);
        settingsState.pluginSettings = {};
        tryCompare(daemonInstance, "_overviewParallax", false);
        compare(daemonInstance._overviewParallaxHorizontal, true);
        compare(daemonInstance._overviewParallaxVertical, true);
        compare(daemonInstance._overviewParallaxOnlyInOverview, true);
    }

    function test_overviewClosedDoesNotTrackProgressAndReopensAtLatestTarget() {
        const window = startOverview();
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        compare(motion.updating, false);
        compare(motion.horizontalProgress, 0.5);
        compare(daemonInstance._overviewVerticalProgress.size, 0);
        setFocus(13);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
        compare(motion.horizontalTarget, 0.5);
        compare(motion.horizontalProgress, 0.5);
        compare(motion.animating, false);
        niriState.inOverview = true;
        tryCompare(motion, "horizontalProgress", 0.4);
        compare(motion.animating, false);
        niriState.inOverview = false;
        setFocus(11);
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0);
        compare(motion.horizontalProgress, 0.4);
        niriState.inOverview = true;
        tryCompare(motion, "horizontalProgress", 0);
        compare(motion.animating, false);
        compare(window.contentItem.transform.length, 1);
    }

    function test_overviewOpeningUsesCurrentPendingFocusUpdate() {
        startOverview();
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        setFocus(13);
        niriState.inOverview = true;
        tryCompare(motion, "_synchronized", true);
        compare(motion.horizontalProgress, 0.4);
        compare(motion.animating, false);
    }

    function test_overviewOpeningBeforeFocusSynchronizesSameEventTurn() {
        startOverview();
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        niriState.inOverview = true;
        setFocus(13);
        tryCompare(motion, "_synchronized", true);
        compare(motion.horizontalTarget, 0.4);
        compare(motion.horizontalProgress, 0.4);
        compare(motion.animating, false);
    }

    function test_overviewEnableDoesNotEstablishScrollBaselineBeforePendingFocus_data() {
        return [{ tag: "without-overview", enabled: false },
            { tag: "with-overview", enabled: true }];
    }

    function test_overviewEnableDoesNotEstablishScrollBaselineBeforePendingFocus(row) {
        startOverview({ overviewParallax: false });
        daemonInstance._scrollOnly = true;
        daemonInstance._overviewParallaxOnlyInOverview = false;
        daemonInstance._overviewParallax = row.enabled;
        setFocus(13);
        tryVerify(() => daemonInstance._lastColumns.get(10) === 9);
        compare(daemonInstance._lastScrolls.get(10), { revision: 0, progress: 0.4 });
        compare(daemonInstance._outputProgress.get("DP-1"), 0.4);
    }

    function test_closingOverviewStopsBothAxesWhilePrimaryKeepsUpdating() {
        startOverview({ overviewParallaxOnlyInOverview: false });
        niriState.allWorkspaces = [
            { id: 10, idx: 1, output: "DP-1", active_window_id: 11, is_active: true },
            { id: 20, idx: 2, output: "DP-1", active_window_id: null, is_active: false }
        ];
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        tryCompare(motion, "horizontalProgress", 0);
        tryCompare(motion, "verticalProgress", 0);
        niriState.inOverview = true;
        pluginServiceState.savePluginData("niriParallax", "overviewParallaxOnlyInOverview", true);
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, { is_active: workspace.id === 20 }));
        tryCompare(motion, "animating", true);
        tryVerify(() => motion.verticalProgress > 0 && motion.verticalProgress < 1);
        niriState.inOverview = false;
        compare(motion.animating, false);
        const pausedHorizontal = motion.horizontalProgress;
        const pausedVertical = motion.verticalProgress;
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, {
                is_active: workspace.id === 10,
                active_window_id: workspace.id === 10 ? 13 : null
            }));
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
        wait(400);
        compare(motion.horizontalProgress, pausedHorizontal);
        compare(motion.verticalProgress, pausedVertical);
        compare(daemonInstance._overviewVerticalProgress.size, 0);
    }

    function test_frozenOverviewDoesNotRecalculateForHiddenWorkspaces() {
        startOverview();
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const verticalMap = daemonInstance._overviewVerticalProgress;
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        niriState.allWorkspaces = [
            { id: 10, idx: 1, output: "DP-1", active_window_id: 13, is_active: true },
            { id: 20, idx: 2, output: "DP-1", active_window_id: null, is_active: false }
        ];
        tryVerify(() => daemonInstance._outputProgress.get("DP-1") === 0.4);
        compare(daemonInstance._overviewVerticalProgress, verticalMap);
        compare(motion.animating, false);
        compare(motion.horizontalTarget, 0.5);
        compare(motion.verticalTarget, 0.5);
    }

    function test_overviewOptionAllowsHiddenUpdatesAndRespectsScrollGate() {
        startOverview({ scrollOnly: true, overviewParallaxOnlyInOverview: false });
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        const motion = daemonInstance._overviewTransforms.objectAt(0);
        tryCompare(motion, "horizontalProgress", 0);
        setFocus(12);
        tryVerify(() => daemonInstance._lastColumns.get(10) === 5);
        compare(motion.horizontalTarget, 0);
        compare(motion.animating, false);
        setWindows(1, 9);
        tryCompare(motion, "horizontalProgress", 0.4);
        compare(daemonInstance._lastScrolls.get(10), { revision: 1, progress: 0.4 });
    }

    function test_overviewAxesMultiOutputAndWorkspaceReorder() {
        const firstWindow = startOverview({ overviewParallaxOnlyInOverview: false });
        const secondWindow = createTemporaryObject(backdropWindowComponent, suite,
            { screen: { name: "DP-2" } });
        backdropWindows = [firstWindow, secondWindow];
        niriState.allWorkspaces = [
            { id: 10, idx: 3, output: "DP-1", active_window_id: 13, is_active: true },
            { id: 20, idx: 1, output: "DP-1", active_window_id: null, is_active: false },
            { id: 30, idx: 2, output: "DP-1", active_window_id: null, is_active: false },
            { id: 40, idx: 1, output: "DP-2", active_window_id: null, is_active: true },
            { id: 50, idx: 2, output: "DP-2", active_window_id: null, is_active: false }
        ];
        tryCompare(daemonInstance._overviewTransforms, "count", 2);
        const first = daemonInstance._overviewTransforms.objectAt(0);
        const second = daemonInstance._overviewTransforms.objectAt(1);
        tryCompare(first, "horizontalProgress", 0.4);
        tryCompare(first, "verticalProgress", 1);
        tryCompare(second, "verticalProgress", 0);
        compare(second.horizontalProgress, 0.5);
        pluginServiceState.savePluginData("niriParallax", "overviewParallaxHorizontal", false);
        tryCompare(first, "horizontalProgress", 0.5);
        compare(first.verticalProgress, 1);
        niriState.allWorkspaces = niriState.allWorkspaces.map(workspace =>
            Object.assign({}, workspace, {
                idx: workspace.id === 10 ? 1 : workspace.id === 20 ? 3 : workspace.idx
            }));
        tryCompare(first, "verticalProgress", 0);
        compare(second.verticalProgress, 0);
        pluginServiceState.savePluginData("niriParallax", "overviewParallaxVertical", false);
        tryCompare(daemonInstance._overviewTransforms, "count", 0);
        tryVerify(() => firstWindow.contentItem.transform.length === 0);
        compare(secondWindow.contentItem.transform.length, 0);
        compare(daemonInstance._overviewVerticalProgress.size, 0);
    }

    function test_overviewDisableAndBackdropSwitchRemoveOnlyOwnedTransforms() {
        const window = startOverview({ overviewParallaxOnlyInOverview: false });
        tryVerify(() => window.contentItem.transform.length === 1);
        for (let iteration = 0; iteration < 3; ++iteration) {
            pluginServiceState.savePluginData("niriParallax", "overviewBlur", false);
            tryVerify(() => backdropLoader.item !== null && !backdropLoader.item.blurred);
            tryVerify(() => window.contentItem.transform.length === 1);
            pluginServiceState.savePluginData("niriParallax", "overviewBlur", true);
            tryVerify(() => backdropLoader.item !== null && backdropLoader.item.blurred);
            tryVerify(() => window.contentItem.transform.length === 1);
        }
        pluginServiceState.savePluginData("niriParallax", "overviewParallax", false);
        tryCompare(daemonInstance._overviewTransforms, "count", 0);
        tryVerify(() => window.contentItem.transform.length === 0);
        verify(backdropLoader.item !== null);
        pluginServiceState.savePluginData("niriParallax", "overviewParallax", true);
        tryVerify(() => window.contentItem.transform.length === 1);
        settingsState.screenPreferences = {};
        tryCompare(backdropLoader, "active", false);
        tryCompare(daemonInstance._overviewTransforms, "count", 0);
        tryVerify(() => window.contentItem.transform.length === 0);
    }

    function test_overviewOutputRemovalCleansTransformOnSurvivingWindow() {
        const first = startOverview();
        const second = createTemporaryObject(backdropWindowComponent, suite,
            { screen: { name: "DP-2" } });
        backdropWindows = [first, second];
        tryCompare(daemonInstance._overviewTransforms, "count", 2);
        backdropWindows = [second];
        tryCompare(daemonInstance._overviewTransforms, "count", 1);
        tryVerify(() => first.contentItem.transform.length === 0);
        compare(second.contentItem.transform.length, 1);
    }
}
