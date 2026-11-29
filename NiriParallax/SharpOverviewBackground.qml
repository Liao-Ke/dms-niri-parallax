pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common

Variants {
    PanelWindow {
        id: background

        required property var modelData

        screen: modelData
        visible: wallpaper.hasWallpaper
        color: SettingsData.effectiveWallpaperBackgroundColor

        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "dms:blurwallpaper"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        mask: Region {}

        // 与 DMS 模糊背板使用同一规则和居中取景，关闭模糊仍保留原图。
        WallpaperContent {
            id: wallpaper

            anchors.fill: parent
            wallpaperPath: SessionData.getMonitorWallpaperImage(background.modelData.name) || ""
            fillMode: SessionData.getMonitorWallpaperFillMode(background.modelData.name)
            targetProgress: 0.5
            animate: false
            overscanEnabled: false
        }
    }
}
