import QtQuick
import QtTest

TestCase {
    id: suite

    name: "OverviewSettings"
    property var settingsPage: null
    property string settingsSource: ""
    readonly property var childKeys: [
        "overviewParallaxHorizontal",
        "overviewParallaxVertical",
        "overviewParallaxOnlyInOverview"
    ]

    function init() {
        failOnWarning(/ReferenceError|TypeError|QML Binding|Binding loop|Unable to assign|Cannot assign|无法保证无障碍/);
        const request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../NiriParallax/ParallaxSettings.qml"), false);
        request.send();
        verify(request.status === 0 || request.status === 200);
        verify(request.responseText.includes("import qs.Modules.Plugins"));
        verify(request.responseText.includes("PluginSettings {"));
        let source = request.responseText.replace(
            /^import qs\.(Modules\.Plugins|DCommon\.Widgets)\s*$/gm, "");
        source = source.replace(/\bDToggle\b/g, "FocusScope");
        source = source.replace("PluginSettings {", `Item {
            property string pluginId

            component ToggleSetting: Item {
                required property string settingKey
                required property string label
                property string description
                property bool defaultValue: false
                property bool value: defaultValue

                FocusScope {
                    id: nativeToggle
                    readonly property Item focusTarget: input

                    Item {
                        id: input
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: nativeToggle.Accessible.name
                        Accessible.description: nativeToggle.Accessible.description
                    }
                }
            }
        `);
        settingsSource = source;
        settingsPage = Qt.createQmlObject(source, suite,
            Qt.resolvedUrl("../NiriParallax/OverviewSettingsTest.qml"));
        verify(settingsPage);
    }

    function cleanup() {
        if (settingsPage)
            settingsPage.destroy();
        settingsPage = null;
    }

    function toggle(key) {
        const setting = Array.from(settingsPage.children).find(child => child.settingKey === key);
        verify(setting !== undefined, key);
        return setting;
    }

    function focusTarget(key) {
        const control = Array.from(toggle(key).children).find(
            child => child.focusTarget !== undefined);
        verify(control !== undefined, key);
        return control.focusTarget;
    }

    function test_defaultsAndLabels() {
        compare(settingsPage.pluginId, "niriParallax");
        compare(settingsPage.children.length, 8);
        const expected = [
            ["scrollOnly", false, "仅屏幕滚动时视差"],
            ["currentWorkspaceOnly", false, "仅当前工作区视差"],
            ["overviewBlur", true, "概览背景模糊"],
            ["overviewWallpaperBlur", false, "概览时主壁纸模糊"],
            ["overviewParallax", false, "概览背景视差滚动"],
            ["overviewParallaxHorizontal", true, "横向跟随窗口列"],
            ["overviewParallaxVertical", true, "纵向跟随工作区"],
            ["overviewParallaxOnlyInOverview", true, "仅在概览打开时更新"]
        ];
        for (const [key, defaultValue, label] of expected) {
            const setting = toggle(key);
            compare(setting.defaultValue, defaultValue, key);
            compare(setting.value, defaultValue, key);
            compare(setting.label, label, key);
            verify(setting.description.length > 0, key);
        }
        verify(!toggle("overviewBlur").description.includes("工作区壁纸始终清晰"));
    }

    function test_masterDisablesAndDimsOnlyOverviewChildren() {
        const master = toggle("overviewParallax");
        for (const enabled of [false, true, false]) {
            master.value = enabled;
            for (const key of childKeys) {
                compare(toggle(key).enabled, enabled, key);
                compare(toggle(key).opacity, enabled ? 1 : 0.5, key);
            }
            for (const key of ["scrollOnly", "currentWorkspaceOnly", "overviewBlur",
                "overviewWallpaperBlur", "overviewParallax"]) {
                compare(toggle(key).enabled, true, key);
                compare(toggle(key).opacity, 1, key);
            }
        }
    }

    function test_focusTargetsHaveAccessibleLabels_data() {
        return ["overviewWallpaperBlur", "overviewParallax"].concat(childKeys)
            .map(key => ({ tag: key, key: key }));
    }

    function test_focusTargetsHaveAccessibleLabels(row) {
        const setting = toggle(row.key);
        const input = focusTarget(row.key);
        for (const enabled of [false, true, false]) {
            toggle("overviewParallax").value = enabled;
            compare(input.Accessible.name, setting.label, row.key);
            compare(input.Accessible.description, setting.description, row.key);
            compare(input.Accessible.role, Accessible.CheckBox, row.key);
        }
        setting.label = "更新后的标签";
        setting.description = "更新后的说明";
        compare(input.Accessible.name, setting.label);
        compare(input.Accessible.description, setting.description);
    }

    function test_existingSettingsAccessibilityUnchanged() {
        for (const key of ["scrollOnly", "currentWorkspaceOnly", "overviewBlur"]) {
            compare(focusTarget(key).Accessible.name, "", key);
            compare(focusTarget(key).Accessible.description, "", key);
        }
    }

    function test_missingNativeStructureWarns_data() {
        return [
            { tag: "directToggle", original: "FocusScope {", replacement: "Item {" },
            { tag: "focusTarget", original: "readonly property Item focusTarget: input",
                replacement: "" }
        ];
    }

    function test_missingNativeStructureWarns(row) {
        for (const key of ["overviewWallpaperBlur", "overviewParallax"].concat(childKeys))
            ignoreWarning(new RegExp("NiriParallax: " + key + " .*无法保证无障碍"));
        const brokenPage = Qt.createQmlObject(
            settingsSource.replace(row.original, row.replacement), suite,
            Qt.resolvedUrl("../NiriParallax/MissingOverviewSettingsTest.qml"));
        verify(brokenPage);
        brokenPage.destroy();
    }

    function test_masterPreservesEveryChildCombination_data() {
        return Array.from({ length: 16 }, (unused, mask) => ({
            tag: String(mask),
            wallpaperBlur: Boolean(mask & 8),
            values: childKeys.map((key, index) => Boolean(mask & (1 << index)))
        }));
    }

    function test_masterPreservesEveryChildCombination(row) {
        const master = toggle("overviewParallax");
        master.value = true;
        toggle("overviewWallpaperBlur").value = row.wallpaperBlur;
        childKeys.forEach((key, index) => toggle(key).value = row.values[index]);
        for (const enabled of [false, true, false, true]) {
            master.value = enabled;
            childKeys.forEach((key, index) => {
                compare(toggle(key).value, row.values[index], key);
                compare(toggle(key).enabled, enabled, key);
            });
            compare(toggle("overviewBlur").value, true);
            compare(toggle("overviewWallpaperBlur").value, row.wallpaperBlur);
        }
    }

    function test_childChangesLeaveOtherSettingsIndependent_data() {
        return childKeys.map(key => ({ tag: key, key: key }));
    }

    function test_childChangesLeaveOtherSettingsIndependent(row) {
        toggle("overviewParallax").value = true;
        toggle("overviewWallpaperBlur").value = true;
        for (const value of [false, true]) {
            toggle(row.key).value = value;
            for (const key of childKeys)
                compare(toggle(key).value, key === row.key ? value : true, key);
            compare(toggle("overviewParallax").value, true);
            compare(toggle("overviewBlur").value, true);
            compare(toggle("overviewWallpaperBlur").value, true);
            compare(toggle("scrollOnly").value, false);
            compare(toggle("currentWorkspaceOnly").value, false);
        }
    }

    function test_wallpaperBlurChangesLeaveOtherSettingsIndependent_data() {
        return Array.from({ length: 16 }, (unused, mask) => ({
            tag: String(mask),
            overviewBlur: Boolean(mask & 1),
            overviewParallax: Boolean(mask & 2),
            scrollOnly: Boolean(mask & 4),
            currentWorkspaceOnly: Boolean(mask & 8)
        }));
    }

    function test_wallpaperBlurChangesLeaveOtherSettingsIndependent(row) {
        const otherValues = {
            overviewBlur: row.overviewBlur,
            overviewParallax: row.overviewParallax,
            scrollOnly: row.scrollOnly,
            currentWorkspaceOnly: row.currentWorkspaceOnly,
            overviewParallaxHorizontal: false,
            overviewParallaxVertical: true,
            overviewParallaxOnlyInOverview: false
        };
        for (const key of Object.keys(otherValues))
            toggle(key).value = otherValues[key];
        const setting = toggle("overviewWallpaperBlur");
        for (const enabled of [true, false, true]) {
            setting.value = enabled;
            compare(setting.value, enabled);
            compare(setting.enabled, true);
            compare(setting.opacity, 1);
            for (const key of Object.keys(otherValues))
                compare(toggle(key).value, otherValues[key], key);
            for (const key of childKeys) {
                compare(toggle(key).enabled, row.overviewParallax, key);
                compare(toggle(key).opacity, row.overviewParallax ? 1 : 0.5, key);
            }
        }
    }
}
