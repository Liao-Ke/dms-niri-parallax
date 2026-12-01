# DMS Niri Parallax

为 niri 上的 DankMaterialShell（DMS）提供随活动窗口列横移的图片和视频壁纸。

插件沿用 DMS 的壁纸选择、取色和定时轮换，通过普通后台插件绘制背景，无需修改 DMS 本体。基础视差不需要本仓库的 niri 补丁；滚动门禁和工作区独立背景需要对应接口。

**当前版本：`0.6.0`，处于实验阶段。** 已有真实单屏隔离验收记录；物理多屏、显卡硬件解码、功耗及硬件显存尚未完成实测，不承诺跨版本兼容。

## 功能

| 功能 | 行为与默认设置 |
| --- | --- |
| 图片视差 | 跟随各屏活动工作区的窗口列，保持等比铺满；加载失败保留旧图。 |
| 视频壁纸 | 每屏共享一个静音播放器；概览显示封面，退出概览继续播放；暂停和轮换沿用 DMS 状态。 |
| 仅屏幕滚动时视差 | 默认关闭；需要 niri 提供 `scrolling_view`。 |
| 仅当前工作区视差 | 默认关闭；静态图按工作区独立取景，需要 `background_namespace`；视频仍每屏共享。 |
| 概览背景模糊 | 默认开启；关闭后仍显示同图的清晰背板，不影响主壁纸。 |
| 概览时主壁纸模糊 | 默认关闭；与概览背板的模糊开关独立。 |
| 概览背景视差 | 默认关闭；横向跟随窗口列、纵向跟随工作区可分别选择，默认仅在概览打开时更新。 |

![隔离验收中的 niri 概览与工作区背景](assets/preview.png)

上图使用隔离环境中的合成壁纸与测试窗口，展示工作区取景和概览背板；未使用个人桌面内容。

## 环境与限制

- Linux、niri 和支持后台插件的 DMS / Quickshell。插件使用 `qs.Common`、`qs.Services` 等 DMS 内部模块，升级 DMS 后需要重新验证。
- 最新一轮已记录的单屏验收组合是 DMS `v2.1.0-392-g737fe9bff`、内置 `dux-qt-base 0.4.75` 和带本仓库两份补丁的 niri `4109fc7c / pkgrel 1.2`。这是测试基线，不是最低版本要求；详见[验收记录](docs/features/06-video-wallpaper.md#隔离桌面验收)。
- 仅支持本地文件和 `Fill` 填充方式；不支持多帧图片、网页或 Wallpaper Engine 场景。视频需要 DMS 运行时具备 Qt Multimedia 及相应解码器。
- 接管后不使用 DMS 原生主壁纸换图转场。概览背板与工作区主壁纸分别绘制；完整取舍见[功能范围](docs/prd/01-wallpaper-parallax.md#范围)。
- 工作区独立背景会增加图片、窗口缓冲与缓存占用；关闭时释放额外背景。已测客户端内存及测量边界见[资源报告](docs/features/03-current-workspace-parallax-resource-test.md)。

## 安装与启用

先在隔离会话或测试环境中验证；在现用桌面安装前，备份已有插件以及 DMS 的壁纸、输出范围和插件设置。

1. 下载本仓库源码，在仓库根目录将完整的 `NiriParallax/` 目录复制到 DMS 插件目录。默认位置为 `~/.config/dms/plugins/NiriParallax/`，设置了 `XDG_CONFIG_HOME` 时使用该目录下的 `dms/plugins/NiriParallax/`。更新时先另存已有目录，避免丢失可用版本；不要只复制部分 QML 文件。
2. 在 DMS 中启用 **Niri Parallax**，先保持原生壁纸绘制，选择支持的本地壁纸与 `Fill`，等待插件的全屏预检通过。
3. 确认所有输出就绪后，再开启 DMS 的 **Use external manager**。继续通过 DMS 选择壁纸或视频，并按需调整插件设置。
4. 需要“仅屏幕滚动时视差”或“仅当前工作区视差”时，先阅读 [niri 补丁说明](patches/README.md)。不要把插件已安装视为 niri 已具备对应接口。

**`Use external manager` 会关闭所有屏幕的原生壁纸。** 若插件未能接管，单独停用插件不会恢复背景。请先了解下一节的恢复顺序。

## 恢复原生壁纸

先关闭 DMS 的 **Use external manager**，恢复之前记录的输出范围，确认原生壁纸恢复，再停用或移除插件。若 DMS 无法启动，按[离线回退步骤](docs/arch/01-dms-integration.md#回退步骤)恢复相应设置，不要直接覆盖完整配置。

## 开发与测试

插件源码位于 [`NiriParallax/`](NiriParallax/)，无需 Node.js 或打包步骤。离屏回归、真实视频解码及私有 Xvfb 图形检查的依赖和命令见 [tests/README.md](tests/README.md)。

[GitHub Actions 工作流](.github/workflows/tests.yml)在独立 Arch Linux 容器中执行测试，不安装插件或连接使用者桌面。离屏和软件图形检查通过不能代替真实 DMS / niri 桌面验收。

提交问题、功能建议或 PR 前请阅读[贡献指南](CONTRIBUTING.md)。

## 文档

- [需求与验收标准](docs/prd/01-wallpaper-parallax.md)
- [DMS 接入方式、依赖与回退](docs/arch/01-dms-integration.md)
- [视频壁纸实现与验证边界](docs/features/06-video-wallpaper.md)
- [niri 补丁及许可](patches/README.md)
- [变更记录](CHANGELOG.md)
- [开发文档索引](docs/context/PROJECT_INDEX.md)

`docs/features/` 中的现用安装、备份目录及 `.local-build/` 路径是开发环境的历史记录，不是通用安装前提；本机缓存和恢复资料不随 Git 仓库分发。保留的验收摘要位于 `docs/features/evidence/`。

## 许可证与参考

插件及本仓库原创文档采用 [MIT 许可证](LICENSE)。`patches/` 中的 niri 补丁包含上游代码上下文，按 [GPL-3.0-or-later](patches/LICENSE) 提供，不能按插件的 MIT 许可重新分发。

DMS、niri、Quickshell 及其他参考项目保留各自许可。BgPicker 仅作为行为参考，未复制其源码；固定版本与来源见[方案参考](docs/arch/01-dms-integration.md#方案参考)。
