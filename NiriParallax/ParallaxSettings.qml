import QtQuick
import qs.Modules.Plugins
import qs.DCommon.Widgets

PluginSettings {
    pluginId: "niriParallax"

    component OverviewToggleSetting: ToggleSetting {
        id: setting

        readonly property DToggle nativeToggle: Array.from(children).find(
            child => child instanceof DToggle) ?? null

        Component.onCompleted: {
            if (!nativeToggle || !nativeToggle.focusTarget)
                console.warn("NiriParallax: " + settingKey
                    + " 缺少预期的原生 DToggle/focusTarget，无法保证无障碍。");
        }

        Binding {
            target: setting.nativeToggle ? setting.nativeToggle.Accessible : null
            property: "name"
            value: setting.label
        }

        Binding {
            target: setting.nativeToggle ? setting.nativeToggle.Accessible : null
            property: "description"
            value: setting.description
        }
    }

    ToggleSetting {
        settingKey: "scrollOnly"
        label: qsTr("仅屏幕滚动时视差")
        description: qsTr("切换焦点未引起屏幕横向滚动时保持壁纸位置。需要支持滚动信号的 niri。")
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "currentWorkspaceOnly"
        label: qsTr("仅当前工作区视差")
        description: qsTr("静态壁纸开启后各工作区独立取景；关闭后释放额外资源。视频始终共用每屏背景。需要配套 niri 补丁。")
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "overviewBlur"
        label: qsTr("概览背景模糊")
        description: qsTr("仅切换概览背板的模糊效果；关闭后仍显示清晰背板，不影响主壁纸。")
        defaultValue: true
    }

    OverviewToggleSetting {
        settingKey: "overviewWallpaperBlur"
        label: qsTr("概览时主壁纸模糊")
        description: qsTr("打开概览时模糊工作区主壁纸，退出后恢复清晰。")
        defaultValue: false
    }

    OverviewToggleSetting {
        id: overviewParallaxToggle

        settingKey: "overviewParallax"
        label: qsTr("概览背景视差滚动")
        description: qsTr("关闭后停止概览背景视差并居中，壁纸仍正常显示。")
        defaultValue: false
    }

    OverviewToggleSetting {
        settingKey: "overviewParallaxHorizontal"
        label: qsTr("横向跟随窗口列")
        description: qsTr("随本屏窗口列横向移动。")
        defaultValue: true
        enabled: overviewParallaxToggle.value
        opacity: enabled ? 1 : 0.5
    }

    OverviewToggleSetting {
        settingKey: "overviewParallaxVertical"
        label: qsTr("纵向跟随工作区")
        description: qsTr("随本屏工作区切换纵向移动。")
        defaultValue: true
        enabled: overviewParallaxToggle.value
        opacity: enabled ? 1 : 0.5
    }

    OverviewToggleSetting {
        settingKey: "overviewParallaxOnlyInOverview"
        label: qsTr("仅在概览打开时更新")
        description: qsTr("退出概览时暂停视差，壁纸仍正常显示；打开概览时同步位置。")
        defaultValue: true
        enabled: overviewParallaxToggle.value
        opacity: enabled ? 1 : 0.5
    }
}
