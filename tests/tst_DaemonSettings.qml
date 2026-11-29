import QtQuick
import QtTest

TestCase {
    id: suite

    name: "DaemonSettings"
    property var daemonInstance: null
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
        settingsState.pluginSettings = {};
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
        const renderingStart = request.responseText.indexOf("\n    Loader {");
        verify(renderingStart > 0);
        // 只隔离桌面服务和图层，设置同步与进度计算直接运行仓库当前源码。
        let source = request.responseText.slice(0, renderingStart);
        source = source.replace(/^import (Quickshell|qs\.).*$/gm, "");
        source = source.replace("required property string pluginId",
            'property string pluginId: "niriParallax"');
        source = source.replace("required property var pluginService",
            "property var pluginService: suite.currentPluginService");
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
        tryVerify(() => daemonInstance._outputProgress.has("DP-1"));
        return daemonInstance;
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
}
