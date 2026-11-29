import QtQuick
import QtTest

TestCase {
    id: suite

    name: "DaemonSettings"
    property var daemonInstance: null
    property var backdropLoader: null
    property var currentPluginService: pluginServiceState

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

        signal pluginDataChanged(string changedPluginId)

        function loadPluginData(pluginId, key, defaultValue) {
            return settingsState.getPluginSetting(pluginId, key, defaultValue);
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

    function init() {
        currentPluginService = pluginServiceState;
        settingsState.screenPreferences = {};
        settingsState.pluginSettings = {};
        compositorState.isNiri = true;
        toastState.errors = 0;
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
            "QtObject {\n            readonly property bool blurred: true\n            property var model");
        source = source.replace("SharpOverviewBackground {",
            "QtObject {\n            readonly property bool blurred: false\n            property var model");
        const services = {
            SettingsData: "settingsState",
            CompositorService: "compositorState",
            NiriService: "niriState",
            ShellLayout: "shellLayoutState",
            ToastService: "toastState"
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
}
