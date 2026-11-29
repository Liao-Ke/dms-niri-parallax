import QtQuick
import qs.Modules.Plugins

PluginSettings {
    pluginId: "niriParallax"

    ToggleSetting {
        settingKey: "scrollOnly"
        label: qsTr("仅屏幕滚动时视差")
        description: qsTr("切换焦点未引起屏幕横向滚动时保持壁纸位置。需要支持滚动信号的 niri。")
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "currentWorkspaceOnly"
        label: qsTr("仅当前工作区视差")
        description: qsTr("开启后各工作区独立取景；关闭后共用每屏背景并释放额外资源。需要配套 niri 补丁。")
        defaultValue: false
    }
}
