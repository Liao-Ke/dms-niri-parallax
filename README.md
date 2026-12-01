# DMS Niri Parallax

在 niri 上用普通 DMS 后台插件绘制随活动窗口列横移的图片和视频壁纸，不改 DMS 本体。继续用 DMS 选壁纸和定时轮换，概览背板按设置显示模糊或清晰的静态画面；工作区主壁纸默认清晰，可单独开启概览时模糊。主壁纸的原生换图转场不生效。完整取舍见[功能范围](docs/prd/01-wallpaper-parallax.md#范围)。

**当前阶段：`0.6.0` 已通过 43 项真实单屏隔离验收并安装到本机 DMS；重启后加载与原设置恢复核验通过，原静态壁纸保持不变。** 插件目录为 [`NiriParallax/`](NiriParallax/plugin.json)；仅支持 niri、本地文件和 `Fill`。物理多屏、硬件解码和功耗仍未实测，证据及回退见[视频壁纸记录](docs/features/06-video-wallpaper.md)。

视频始终每屏共享一个播放器，不受“仅当前工作区视差”影响；切回静态图恢复原设置。概览显示视频封面，退出后继续播放。视频和静态图可按屏混用，锁屏、关屏、全屏与电池暂停沿用 DMS 状态。继续从 DMS 壁纸入口选择本地视频即可；验证范围见[视频验收门禁](docs/prd/03-video-wallpaper.md#阶段门禁)。

插件设置提供默认关闭的“仅屏幕滚动时视差”开关；开启后需要支持滚动信号的 niri。接口依赖、补丁与验证状态见[功能记录](docs/features/02-scroll-only-parallax.md)。

“概览背景模糊”（`overviewBlur`）默认 `true`；设为 `false` 后，概览仍显示同一张壁纸，在概览视差关闭时以居中 `Fill` 呈现清晰背板；重新开启后恢复模糊。此开关不影响主壁纸。配置、验收及现用安装记录见[概览模糊开关](docs/features/01-wallpaper-parallax.md#概览模糊开关)。

`0.5.0` 新增“概览时主壁纸模糊”（`overviewWallpaperBlur`），**默认关闭**。开启后，打开概览会模糊工作区主壁纸，退出概览恢复清晰；与背板模糊和概览视差分别独立。**已验收并安装，保留原有设置和壁纸。** [实现、验收与回退记录](docs/features/05-overview-wallpaper-blur.md)。

新增默认关闭的“仅当前工作区视差”：关闭时每屏共用背景，开启且配套接口可用时才创建各工作区背景，关闭后释放额外资源。与滚动开关独立，补丁及验证状态见[工作区视差](docs/features/03-current-workspace-parallax.md)。

`0.4.0` 新增默认关闭的“概览背景视差滚动”：横向跟随窗口列、纵向跟随工作区分别可选，默认都选；“仅在概览打开时更新”默认开启，关闭概览会暂停视差动画，再次打开同步当前位置。适用于模糊和清晰背板。[配置与边界](docs/prd/02-overview-parallax.md#设置与行为) · [实现、54 项隔离验收及现用安装](docs/features/04-overview-parallax.md)。**已安装到本机 DMS，保持新功能默认关闭；物理多屏与硬件性能不在本次验收范围。**

**不要直接在现用桌面开启 `Use external manager`。** 它会关闭所有屏幕的原生壁纸；若插件未能接管，只停用插件不会恢复。先在[隔离环境](docs/arch/01-dms-integration.md#阶段门禁与回滚)记录原设置并演练恢复。

- [插件目录、离屏检查与隔离试用](docs/features/01-wallpaper-parallax.md)
- [需求和整体验收](docs/prd/01-wallpaper-parallax.md)
- [插件接入方案、风险和回退](docs/arch/01-dms-integration.md)
- [方案参考：项目、上游资料与官方文档](docs/arch/01-dms-integration.md#方案参考)
- [接手索引](docs/context/PROJECT_INDEX.md)
