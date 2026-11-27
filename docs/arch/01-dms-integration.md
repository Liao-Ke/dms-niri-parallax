# 方案：在 DMS 原生壁纸链路中加入横向视差

**状态：提案，接入方式待用户确认，未开展实现或装机验证。**

## 现状与证据

核对基线：本机 `DMS v2.1.0-323-g98a936dfa`、`Quickshell 0.3.2`、`niri 26.04-shorin`；BgPicker 参考版本 `17bb9de`。

| 已核实 | 对方案的影响 |
| --- | --- |
| [DMS 插件加载器][plugin] 没有可注册的原生壁纸渲染入口；[主壁纸和独立模糊层][shell] 由 DMS 主界面加载。 | 可写普通后台插件，但不能通过公开插件接口修改原生壁纸的取景。 |
| [Use external manager][external] 将原生壁纸输出列表设为空；[主壁纸][main] 与[独立模糊背景][blur] 都使用该列表。 | 外置自绘会失去原生绘制侧的转场和模糊，不能靠叠一层壁纸满足保留要求。 |
| [DMS 原生 Scrolling][scroll] 在 niri 下按工作区沿纵向滚动；[换图分支][bypass] 在滚动生效时直接换图。 | 不能仅把现有 `Scrolling` 换成横向或改它的进度来源，否则换图仍绕过转场。 |
| [DMS 已处理 niri 窗口布局事件][niri]；[WallpaperCyclingService][cycle] 从后端接收轮换事件，并[更新原生壁纸状态][cycle-apply]；后端[已有间隔与每日定时][schedule]。 | 复用现有窗口状态、选图和调度，不需要第二个 niri 连接或定时器。 |
| [主壁纸的概览模糊][overview] 使用 DMS 当前画面；[独立层的 niri 规则][blur-rule] 将 `dms:blurwallpaper` 放到模糊背景。 | 保留两条原生路径、图层和规则，不把它们合并或重做。 |

复用调研未在已核查的插件中找到覆盖全部需求的实现；对照项目及其功能差异见[方案参考](#方案参考)。

## 接入方向与取舍

| 方向 | 优势 | 代价与判断 |
| --- | --- | --- |
| 保守：普通后台插件自绘，开启外部管理器模式 | 不改 DMS 源码，易安装和停用。 | 轮换仍可复用，但原生转场和模糊不再生效；重做相似效果也不等于保留原有行为。**不满足本期要求。** |
| 平衡：版本锁定的窄范围 DMS 本地补丁 | 保持原有壁纸层、转场、概览、轮换和取色；无需新增进程。 | 不是可直接安装的普通插件；DMS 更新后要重新核对补丁和回归。**推荐，待审批。** |
| 长期：上游提供壁纸取景扩展点，再编写普通插件 | 用户无需维护本地补丁，可走正常插件安装方式。 | 要先定义并获得上游接受的接口，时间不受本项目控制；若必须是标准插件，这是前置条件。 |

建议先做独立、默认关闭的横向视差选项，不复用 `Scrolling` 开关，不自动启用 `Use external manager`。本地方案选择 DMS 已支持的[自定义界面目录][custom-ui]：在匹配版本的完整界面副本加载小补丁，不覆盖系统文件或 DMS 解包缓存。兼容性未核验的 DMS 版本不自动套用；当前仓库只保留自有文档，后续若审批通过再保存补丁，不维护长期的整库分叉。

## 架构与职责

```text
niri EventStream -> DMS NiriService -> 当前屏列进度 -> 横向取景
                                                        |
DMS 选图 / 原生定时 -> SessionData -> 旧图与新图（分别取景）
                                                        |
                                         DMS 原生转场 -> 壁纸
                                                        |
                                          DMS 原生概览模糊

SessionData -> DMS 原生独立模糊背景层（不接管、不改图层规则）
```

- **输入：** 从 `NiriService` 的工作区和窗口数据计算每屏目标。按实际存在的平铺列去重、排序得到零起始排名；沿用 BgPicker 的取景语义，默认跨度 `6`，即 `clamp(排名 / 5, 0, 1)`，第六列起到达右端。按工作区记上次平铺列，关闭列后取最近的剩余列；无平铺列返回 `0.5`。后续有需求再开放跨度、缩放和时长设置。
- **取景：** 先等比覆盖屏幕；初始设计沿用 BgPicker 的普通图 `1.12` 倍、足够宽的图不额外放大（长宽比超过屏幕的 `1.1` 倍）。横坐标为 `-(绘制宽度 - 屏幕宽度) × 当前进度`，纵向居中。普通切列采用 `350 ms` 的先快后慢动画，快速切列从当前位置继续；动画停止后不主动请求帧。
- **合成接入：** 让旧图和新图按各自尺寸套用同一屏幕进度，输入为与屏幕等比例的画面；复用 DMS 现有两路纹理、效果选择、着色器与加载生命周期。取景只执行一次，不让原生着色器再次裁剪已取景的输入。不新增一个与原生转场互斥的视差渲染层。
- **并发与交接：** 新图加载期间旧图正常响应切列；原生转场开始时固定当时已显示的进度，旧、新图以该进度进入转场；期间只更新最新目标，完成后从固定位置滑向目标。首尾和普通显示共用取景定义。加载失败保留最后已成功显示的前景；复用 DMS 原有等待下一张的逻辑，不新建换图队列。
- **模糊与轮换：** 主壁纸概览模糊继续取 DMS 的可见输出；独立 `dms:blurwallpaper` 层继续读原生壁纸状态。手动选图、定时轮换和主题取色不改调用方，不把视差进度写入 DMS 的壁纸路径、轮换设置或锁屏滚动状态。

| 数据 | 归属与存储 |
| --- | --- |
| 壁纸路径、每屏设置、转场、模糊、轮换 | DMS 原生设置与 `SessionData`；不迁移、不复制。 |
| 是否开启横向视差 | 建议由 DMS 专用设置管理，默认关闭，包含在用户评审范围。 |
| 每屏当前位置、目标、每工作区上次平铺列、转场期间固定的进度 | 本次会话的内存状态；屏幕或工作区移除后清理，不落盘。 |

## 阶段门禁与回滚

1. **本轮：** 交付此提案和 [PRD](../prd/01-wallpaper-parallax.md)。用户确认能否接受本地 DMS 补丁；若只接受标准插件，停止在上游扩展点调研，不绕到替换原生壁纸层。
2. **验证接入点（获批后）：** 先取得与本机后端匹配、含完整资源的界面副本，确认临时设置与 IPC 不影响现用会话。用淡入淡出、擦除两种原生效果验证新旧图片比例不同、切列与换图相撞时首尾不跳，也验证原生概览采样。若做不到，停下来重评接入方案，不改动现用桌面。
3. **完整回归（获批后）：** 覆盖 [整体验收矩阵](../prd/01-wallpaper-parallax.md#整体验收)，包含其余原生转场、随机/无转场、两种定时、双屏/热插拔、两条模糊路径、锁屏/全屏原生轮换行为，以及空闲对照。先用原生 DMS 跑同样场景作基线，再确认无持续额外重绘；仅通过命令检查不算桌面验收。
4. **使用与回滚（另行确认）：** 固定并记录 DMS 版本；验证本地补丁能脱离在用配置启动。恢复时撤销试验启动入口中的自定义目录，改回该机器原有 DMS 启动方式；不删除或覆盖壁纸与定时设置。此轮不执行这些操作。

## 主要风险与待确认

- **真正需要验证的是纹理交接。** DMS 的普通模式会冻结渲染纹理并释放源图；新增横向取景必须让已显示的图能重新取景而不每次切列重解码。优先检查现有纹理生命周期，避免常驻多余的屏幕级缓存。两张 `2560×1440` RGBA8 屏幕纹理的理论像素数据约 `28 MiB`，尚不含原图、缓冲与模糊开销；这不是实测值，双屏与高分屏先看峰值显存与空闲重绘。
- **上游变动会影响 QML 接入。** 方案只核对了上述版本；匹配的完整界面资源、隔离启动和回滚尚未实测。升级时先在隔离环境检查补丁、着色器依赖与转场，再决定是否启用；失败时保留原生版本。
- **首要决策：** 是否接受可撤销的本地 DMS 界面补丁（而非可直接在插件商店安装的普通插件）？在确认前不实现。

## 方案参考

### 项目与对照实现

| 项目 | 参考内容及适用范围 |
| --- | --- |
| [DMS `98a936dfa`](https://github.com/AvengeMedia/DankMaterialShell/tree/98a936dfae2f1c43f64e024403b497f88d2408df) | 本机对应的实现基线。插件接口、转场、模糊与定时链路的结论以[固定版本源码](#现状与证据)为准。 |
| [BgPicker `17bb9de`](https://github.com/lightwall35/bgpicker/tree/17bb9de7c0fafca0588f0d1377afb0b92016380b) | [活动列进度][bgpicker-progress]和[壁纸取景几何][bgpicker-geometry]是行为参考，不复制源码。整仓未核实到许可，仅 [gfx 子包声明 MIT][bgpicker-gfx-license]。 |
| [DMS 官方插件](https://github.com/duxlabs-dev/dux-plugins)与[社区注册表快照](https://github.com/duxlabs-dev/dux-plugin-registry/tree/cf767c0b6d85d6e8bc17bd30d8ae01e91a53c818) | 用于查找可复用插件；在已核查范围内未找到同时满足四项要求的实现。 |
| [Wallpaper by Workspace](https://github.com/3DTreeDee/wallpaperByWorkspace#features) | 对照 DMS 插件的按工作区换图行为；不跟踪同一工作区内的窗口列。 |
| [Depthscape v0.5.0](https://github.com/Tz-slayer/depthscape/tree/v0.5.0#features) | 对照鼠标视差，与本方案的活动列视差不同。 |
| [parra](https://github.com/Uyanide/parra/blob/master/docs/config.md#compositor)、[niripaper](https://github.com/harukizmoe/niripaper#features) | 对照 niri 的横向列视差。两者都自行绘制，不能直接复用整套 DMS 原生效果。 |

### 上游资料与官方文档

| 资料 | 用途 |
| --- | --- |
| [DMS 上游 PR #1802：Scrolling 壁纸](https://github.com/duxlabs-dev/dux-shell/pull/1802) | 追溯 DMS 原生滚动功能；当前版本跳过转场的行为以[换图分支][bypass]为准。 |
| [DMS 插件开发文档](https://duxlabs.dev/docs/dms/plugin-development) | 核对公开插件类型和加载方式；与[本机版本插件加载器][plugin]交叉确认接入限制。 |
| [DMS Keybinds & IPC](https://duxlabs.dev/docs/dms/keybinds-ipc) | 查阅全局和按屏壁纸命令；定时能力以[后端调度源码][schedule]为准。 |
| [niri IPC](https://niri-wm.github.io/niri/IPC.html) | 核对事件流先发送初始状态、再推送更新的机制；方案复用 DMS 已建立的连接。 |
| [niri Layer Rules：`place-within-backdrop`](https://niri-wm.github.io/niri/Configuration%3A-Layer-Rules.html#place-within-backdrop) | 核对概览背景层的作用，与 [DMS 原生层规则][blur-rule]对照。 |
| [Qt Quick `ShaderEffectSource`](https://doc.qt.io/qt-6/qml-qtquick-shadereffectsource.html) | 后续验证两路转场纹理时，查阅 `live`、`scheduleUpdate()` 和缓存刷新行为。 |

[plugin]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/PluginService.qml#L244
[shell]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/shell.qml#L58
[external]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/Settings/WallpaperColorsTab.qml#L1795
[main]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L31
[blur]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/BlurredWallpaperBackground.qml#L8
[scroll]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L442
[bypass]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L754
[niri]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/NiriService.qml#L690
[cycle]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/WallpaperCyclingService.qml#L33
[cycle-apply]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/WallpaperCyclingService.qml#L362
[schedule]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/core/internal/server/wallpaper/manager.go#L285
[overview]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L1295
[blur-rule]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/niri-wpblur.kdl#L6
[custom-ui]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/core/cmd/dms/commands_root.go#L14
[bgpicker-progress]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-core/src/niri.rs#L348
[bgpicker-geometry]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-gfx/src/math.rs#L231
[bgpicker-gfx-license]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-gfx/Cargo.toml#L5
