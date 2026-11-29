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
}
