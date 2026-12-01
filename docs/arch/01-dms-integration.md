# 方案：用 DMS 后台插件绘制 niri 壁纸视差

**状态：首版保守路线已完成[单屏隔离实测](../features/01-wallpaper-parallax.md#隔离实测)和本机单屏接管检查，整体验收未完成；概览模糊开关已修正、重新验收并更新现用安装。**

## 现状与证据

源码核对基线：`DMS v2.1.0-323-g98a936dfa`；桌面验证目标沿用 `Quickshell 0.3.2`、`niri 26.04-shorin`。BgPicker `17bb9de` 仅作行为参考。

| 已核实 | 对方案的影响 |
| --- | --- |
| [DMS 插件加载器][plugin] 支持在 DMS 进程内实例化[后台插件][daemon]，没有可注册的原生壁纸渲染入口。 | 可以扩展自己的背景层，不能通过普通插件修改原生壁纸取景。后台插件不是独立进程，也没有进程级隔离。 |
| [`Use external manager`][external] 将 `screenPreferences.wallpaper` 设为空列表；[屏幕筛选][screens] 随即返回零个输出，[主壁纸][main]与[独立模糊背景][blur]都使用这份结果。 | 一次关闭所有输出上的 DMS 原生壁纸绘制和相关效果，不能按屏混用。关闭外部模式会写入 `["all"]`，不会自动恢复原先的自定义输出范围。 |
| [DMS 主界面][cycle-init]独立初始化轮换服务；[服务][cycle]在锁屏或有活动全屏窗口时跳过收到的轮换事件，否则[把选好的路径写入 `SessionData`][cycle-apply]。[后端][schedule]支持间隔和每日定时。 | 源码显示轮换不依赖原生壁纸层。插件读取最终路径，不订阅后端轮换事件或自行计时；外部模式下的实际表现仍须实测。 |
| DMS 原生绘制从 [`SessionData` 的按屏接口][wallpaper-state]读取有效路径与填充模式。[全局][pick-global]和[按屏][pick-monitor]路径写入分别沿用 DMS 的取色触发规则。 | 复用 DMS 的全局与按屏回退和原有取色规则。插件不维护壁纸列表，不另存路径，也不调用取色。 |
| [`NiriService`][niri] 已同步窗口列布局与[各工作区的活动窗口][niri-active]。 | 先复用 DMS 内已有的 niri 事件流；后台插件能否可靠访问并收到这些更新，是首个验证门槛。 |
| niri 的[桌面菜单点击区][desktop-input] 也挂在 DMS 主壁纸组件下。 | 主壁纸停绘后，本方案不补做依赖该点击区的桌面菜单入口。 |

已核查的插件未覆盖活动列视差和 DMS 按屏选图链路；对照实现见[方案参考](#方案参考)。

## 接入方向与取舍

| 方向 | 优势 | 代价与判断 |
| --- | --- | --- |
| **保守（已选）：普通后台插件自绘，用户手动开启外部管理器模式** | 不改 DMS 本体、不加独立进程，选图和轮换仍由 DMS 管理；概览始终保留图片背板，模糊分支复用 DMS 组件，清晰分支复用插件图片组件，主壁纸默认清晰，可独立开启概览时模糊。 | 主壁纸失去原生转场和纵向滚动；复用组件增加了对 DMS 内部接口的依赖，关闭模糊后仍需持有清晰背板的图片资源。全输出一起切换，出错时需要显式回退。 |
| 平衡：版本锁定的窄范围 DMS 本地补丁 | 可沿用原生绘制链路，有机会兼得视差与原生效果。 | 不能按普通插件安装，升级后需维护补丁和回归；本期不实施。 |
| 长期：上游提供壁纸取景扩展点，再编写普通插件 | 不改本机的 DMS，也有机会保留原生效果。 | 若既要求普通插件又要求保留原生效果，需要上游先提供接口；时间不受本项目控制。 |

本期只做保守路线。2026-11-27 用户明确要求仅模糊概览背景，主壁纸保持清晰；2026-11-29 进一步纠正：关闭模糊仍须显示同图的清晰概览背板。本次保留背板加载入口并切换模糊、清晰组件，不修改 DMS 或 niri 本体及现用规则。此前版本的安装与验证历史、本次修正状态见[功能记录](../features/01-wallpaper-parallax.md#概览模糊开关)。

## 架构与职责

以下包含主壁纸、模糊/清晰背板及可选概览双向视差的仓库架构；各功能的隔离验收与现用部署状态以对应功能记录为准。

`0.6.0` 增加视频媒体容器：封面继续经原图片组件预检和显示，视频通过独立 URL 加载的 Qt Multimedia 组件覆盖在相同取景区域。复用 DMS 的 `VideoWallpaperService`、`WallpaperCyclingService` 与暂停状态；没有复制上游播放器，因为其接口未提供首帧和解码错误状态，不能满足插件的可诊断降级。视频固定每屏共享，静态图继续支持工作区独立模式；概览暂停视频并展示封面，退出续播。取舍、验证与阶段状态以[视频壁纸记录](../features/06-video-wallpaper.md)为准。

```text
niri EventStream -> DMS NiriService -> 每屏活动列 ----┐
                                                     v
DMS 选图 / 定时 -> SessionData -> 每屏静态图片 -> 插件取景 -> 每屏背景层
                         └-> DMS 原有主题取色
```

- **后台入口和图层：** 通过 [DMS 后台插件入口][daemon]加载。只有插件已启用、当前是 niri 且外部模式开启，才显示背景层。复用 [`ShellLayout.realScreens`][real-screens]，按屏创建 Quickshell `PanelWindow`，使用 `Background` 层、独立命名空间、`ExclusionMode.Ignore`、无键盘焦点和空输入区域。热插拔重建对应屏的背景层；主壁纸层不使用 `dms:blurwallpaper`。
- **每屏列进度：** 按输出名称找各自的 `is_active` 工作区，以该工作区的 `active_window_id` 而非全局焦点为准。从平铺窗口的 `layout.pos_in_scrolling_layout` 取列号，去重并排序，用从零开始的排名计算 `clamp(排名 / 5, 0, 1)`，第六列起到达右端。浮动焦点沿用该工作区上次平铺列；原列消失时取最近的剩余列，无历史时取左端，无平铺列时居中。
- **可选滚动门禁：** `scrollOnly` 默认关闭。开启后通过 niri 补丁提供的 `layout.scrolling_view` 读取滚动序号和目标列，经 DMS 已有 `WindowLayoutsChanged` 链路传递；不新增 IPC 连接、轮询或 DMS 补丁。按工作区记忆取景，只有滚动序号变化才采用目标列，避免焦点与布局事件顺序不同造成误判。接口、补丁基线和验收状态以[功能记录](../features/02-scroll-only-parallax.md)为准。
- **可选工作区背景：** `currentWorkspaceOnly` 默认关闭，共用每屏原背景。开启且收到 `background_namespace` 能力后，由每屏 `WallpaperOutput` 差量创建各工作区图层，只有活动工作区更新取景；切换预检通过后销毁旧模式图层。niri 配套补丁负责命名空间过滤及按需模糊缓存，接口与资源策略以[功能记录](../features/03-current-workspace-parallax.md)为准。
- **取景和切列：** 等比覆盖屏幕；普通图在覆盖基础上再放大 `1.12` 倍，图片长宽比超过屏幕的 `1.1` 倍时不额外放大。横坐标为 `-(绘制宽度 - 屏幕宽度) × 当前进度`，纵向居中。切列采用 `350 ms` 先快后慢的动画，快速切列从当前显示位置继续；静止时不主动请求帧。首版不暴露调节项。
- **可选主壁纸模糊：** `WallpaperContent` 默认只绘制当前视差图片，不创建效果层。`overviewWallpaperBlur` 默认关闭；用户开启且后台已接管 niri 概览时，向可见主壁纸传入 `blurEnabled`，按需在视口尺寸的内容上使用 Qt `MultiEffect`，退出概览或关闭开关后撤销效果和离屏层。图片和取景不重建，背板 `overviewBlur` 与 DMS 的[原生主壁纸概览模糊][overview-blur]保持独立。实现、资源取舍和验证状态见[功能记录](../features/05-overview-wallpaper-blur.md)。
- **独立概览背板：** 保留 `ParallaxDaemon` 的背板 `Loader`，加载生命周期由接管条件控制；`sourceComponent` 依据 `overviewBlur` 选择 DMS 原生 `BlurredWallpaperBackground` 或插件 `SharpOverviewBackground.qml`。默认 `true` 选择模糊分支，`false` 选择清晰分支，背板仍然存在；退出接管条件、退出外部模式或离开 niri 时才卸载。两种分支使用同一 `dms:blurwallpaper` 命名空间和[原有 niri 背板规则][blur-rule]，默认不跟随活动列。
- **可选概览双向视差：** `overviewParallax` 默认关闭；启用且至少选中一个方向时，用 `Instantiator` 向现有背板窗口的内容根对象附加 `OverviewTransform`，统一缩放、平移最终显示内容。关闭后销毁自己的变换，保留原有绑定；不新增模糊链、背板窗口或 IPC。按屏横向进度复用主壁纸，纵向进度按同屏工作区排名计算；默认只在概览打开时计算和动画，关闭时立即停止位移动画。配置语义、资源边界及验证结果见[功能记录](../features/04-overview-parallax.md)。
- **模糊分支：** 直接实例化 DMS 自带的 `BlurredWallpaperBackground`，仅将输出模型覆盖为当前实际屏幕。该组件自行选图、模糊及冻结纹理，资源开销、换图策略和错误处理独立于插件主壁纸；不复制上游实现。此接口并非公开插件 API，DMS 升级后需重新核验。
- **清晰分支：** `SharpOverviewBackground.qml` 为每个输出创建一个 `PanelWindow`，沿用 `dms:blurwallpaper` 命名空间及 niri 背板规则，复用 `WallpaperContent` 读取 DMS 为该屏选择的同一张图片。内容内部固定 `overscanEnabled: false`、`targetProgress: 0.5`，以居中 `Fill` 显示；启用概览视差时由外层统一变换，不改变图片组件本身。换图成功后替换、失败保留已显示图片，尺寸变化后重新铺满。配置语义、取舍与验收记录见[概览模糊开关](../features/01-wallpaper-parallax.md#概览模糊开关)。
- **选图和显示：** 手动选图与定时轮换共用每屏的加载流程。解码时保持已显示的图并继续响应切列；只在最新请求成功时换图，用当时的视差位置直接显示，忽略迟到的结果。若路径不可读或解码失败，保留已显示的图并记录屏幕及原因。若某屏没有可显示的图（包括热插拔），或切换到不支持的来源、模式，应提示更正设置或整体回退；已显示的旧图只作临时保留，不按屏恢复 DMS，也不自动写入设置。

| 数据 | 归属与存储 |
| --- | --- |
| 壁纸路径、按屏设置、取色和轮换设置 | DMS 原有状态；插件只读，不迁移、不复制。 |
| 插件开关、外部管理器模式 | DMS 原有的两个开关，由用户分别操作。 |
| `scrollOnly` | 通过 DMS 原生插件设置组件保存，默认 `false`；只写本插件设置，不修改 niri 聚焦规则或壁纸配置。 |
| `currentWorkspaceOnly` | 通过同一设置链路保存，默认 `false`；只在有效开启时创建工作区背景。关闭后的稳定状态不保留工作区图片及专属模糊缓存。 |
| `overviewBlur` | 通过同一设置链路保存，默认 `true`；只切换概览背板是否模糊。`false` 保留同图清晰背板，默认居中 `Fill`，重新开启恢复 DMS 模糊背板；不影响主壁纸。 |
| `overviewWallpaperBlur` | 通过同一设置链路保存，默认 `false`；只有布尔值 `true` 启用概览时主壁纸模糊，退出概览恢复清晰，与背板开关独立。 |
| 概览视差配置 | 四项键及默认值以[独立 PRD](../prd/02-overview-parallax.md#设置与行为)为准；同样由 DMS 原生插件设置保存，不修改上游设置。 |
| 每屏当前图、待加载图、视差进度及每工作区列／滚动历史 | 临时内存状态；输出移除时销毁对应图层和图片，工作区移除时清除其历史，不落盘、不建立换图队列。 |

## 阶段门禁与回滚

1. **仓库实现（已批准）：** 方案与 [PRD](../prd/01-wallpaper-parallax.md)对齐；核对目标版本接口，检查列进度、取景和异步换图。只运行不连接桌面的检查，不安装或修改现用配置。本次模糊开关修正的实现版本及检查结果待主线程填写。
2. **隔离接入验证（首版单屏历史通过，本次修正待重验）：** 使用独立用户会话或虚拟机，先确认配置、状态及缓存、Wayland/niri 连接、DMS 前后端通信和会话 D-Bus 均与现用桌面分离；仅更换配置目录不算隔离。记录三方版本和原生恢复入口。在原生壁纸仍显示时，验证试验插件加载、读取每屏活动列和壁纸状态、预解码；再手动接管，验证按屏绘制、点击穿透和故障回退。无法隔离、接口不可用、回退失败，均须停止，不改 DMS 本体，也不加第二套监听或调度。
3. **首版整体验收与本次修正门禁：** 通过隔离接入门禁后，在同一隔离环境记录原生 DMS 基线，再跑 [PRD 验收矩阵](../prd/01-wallpaper-parallax.md#整体验收)。本次须重新验证同图关闭后仍可见且边缘清晰、重新启用模糊、换图及失败保留、尺寸变化、重启恢复和主壁纸不受影响；前次错误语义下的 `44` 项检查不能作为通过依据。源码和命令检查不能代替桌面验收；即使隔离环境通过，启用到在用桌面仍需单独授权。

### 回退步骤

以下两种回退路径已在单屏隔离会话演练；尚未在现用桌面执行：

1. **接管前：** 记录 `screenPreferences.wallpaper` 原值（包括键未设）、实际配置来源及原生启动入口。记录隔离环境的[默认设置文件][settings-file]、可能参与加载的[配置片段][settings-fragments]和[插件启用记录][plugin-settings]，确认都可离线恢复。从原生绘制的基线开始，且没有其他壁纸管理器在同时绘制。先启用插件并等待“所有屏幕的壁纸预检通过”，期间不显示插件背景；全部通过才手动开启 `Use external manager`。
2. **正常退出：** 先关闭 `Use external manager`，确认插件停止绘制、原生壁纸出现，再停用插件。最后核对原来的输出范围和原值；关闭开关写入的 `["all"]` 不是原自定义列表，原先未设键则恢复未设。只恢复绘制相关设置，不覆盖壁纸路径、轮换或取色设置。
3. **加载失败或崩溃：** 设置页可用时按正常退出处理；不可用时，先停止隔离的试验实例，再通过已确认的配置来源离线恢复原壁纸输出值，并在插件启用记录中只停用试验插件。检查配置有效后，用原入口启动 DMS，确认原生壁纸恢复。必须演练这条不依赖插件或设置页的路径。

## 主要风险与待确认

- **外部模式没有自动兜底。** 它会保存在 DMS 设置中；仅卸载插件或重启不保证原生壁纸回来。现用桌面试用须单独授权、完成当前输出预检并准备回退；单屏试用不代表整体验收。
- **插件入口与数据的稳定性不同。** 后台插件是 DMS 支持的入口；所用会话和 niri 状态依赖该版本的 QML 接口，不承诺跨版本稳定。升级后先重验入口、状态更新和轮换，失败则继续使用原生壁纸。
- **换图性能未测。** 解码或持有大图会增加内存/显存占用；逐屏只保留当前与候选图，先验证高分辨率换图峰值及切列结束后无持续额外重绘，不预设优化方案。

## 方案参考

### 项目与对照实现

| 项目 | 参考内容及适用范围 |
| --- | --- |
| [DMS `98a936dfa`](https://github.com/AvengeMedia/DankMaterialShell/tree/98a936dfae2f1c43f64e024403b497f88d2408df) | 本机对应的实现基线。插件接口、转场、模糊与定时链路的结论以[固定版本源码](#现状与证据)为准。 |
| [BgPicker `17bb9de`](https://github.com/lightwall35/bgpicker/tree/17bb9de7c0fafca0588f0d1377afb0b92016380b) | [活动列进度][bgpicker-progress]和[壁纸取景几何][bgpicker-geometry]是行为参考，不复制源码。整仓未核实到许可，仅 [gfx 子包声明 MIT][bgpicker-gfx-license]。 |
| [DMS 官方插件](https://github.com/duxlabs-dev/dux-plugins)与[社区注册表快照](https://github.com/duxlabs-dev/dux-plugin-registry/tree/cf767c0b6d85d6e8bc17bd30d8ae01e91a53c818) | 用于查找可复用插件；在已核查范围内未找到同时覆盖活动列视差和 DMS 按屏选图链路的实现。 |
| [Wallpaper by Workspace](https://github.com/3DTreeDee/wallpaperByWorkspace#features) | 对照 DMS 插件的按工作区换图行为；不跟踪同一工作区内的窗口列。 |
| [Depthscape v0.5.0](https://github.com/Tz-slayer/depthscape/tree/v0.5.0#features) | 对照鼠标视差，与本方案的活动列视差不同。 |
| [parra](https://github.com/Uyanide/parra/blob/master/docs/config.md#compositor)、[niripaper](https://github.com/harukizmoe/niripaper#features) | 对照 niri 的横向列视差。两者都自行绘制，不能直接复用整套 DMS 原生效果。 |

### 上游资料与官方文档

| 资料 | 用途 |
| --- | --- |
| [DMS 上游 PR #1802：Scrolling 壁纸](https://github.com/duxlabs-dev/dux-shell/pull/1802) | 原生纵向滚动的对照；本期不复用该绘制路径。 |
| [DMS 插件开发文档](https://duxlabs.dev/docs/dms/plugin-development) | 核对公开插件类型和加载方式；与[本机版本插件加载器][plugin]交叉确认接入限制。 |
| [DMS Keybinds & IPC](https://duxlabs.dev/docs/dms/keybinds-ipc) | 查阅全局和按屏壁纸命令；定时能力以[后端调度源码][schedule]为准。 |
| [niri IPC](https://niri-wm.github.io/niri/IPC.html) | 核对事件流先发送初始状态、再推送更新的机制；方案复用 DMS 已建立的连接。 |
| [niri Layer Rules：`place-within-backdrop`](https://niri-wm.github.io/niri/Configuration%3A-Layer-Rules.html#place-within-backdrop) | 区分普通背景层与概览背板；[DMS 原生层规则][blur-rule]只匹配它自己的模糊背景层。 |
| [Quickshell `WlrLayershell`](https://quickshell.org/docs/v0.3.0/types/Quickshell.Wayland/WlrLayershell/) · [`ExclusionMode.Ignore`](https://quickshell.org/docs/v0.3.0/types/Quickshell/ExclusionMode/#Ignore) · [`QsWindow.mask`](https://quickshell.org/docs/v0.3.0/types/Quickshell/QsWindow/#mask) | 核对背景层、工作区占位和指针穿透；也可对照 [DMS 原生背景层的窗口配置][native-layer]。 |

[plugin]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/PluginService.qml#L244
[daemon]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/PluginService.qml#L632-L648
[external]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/Settings/WallpaperColorsTab.qml#L1795-L1809
[screens]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SettingsData.qml#L3193-L3205
[main]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L31
[overview-blur]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L1295-L1309
[blur]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/BlurredWallpaperBackground.qml#L8
[cycle-init]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/DMSShell.qml#L289-L308
[cycle]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/WallpaperCyclingService.qml#L19-L55
[cycle-apply]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/WallpaperCyclingService.qml#L362-L370
[schedule]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/core/internal/server/wallpaper/manager.go#L285-L305
[wallpaper-state]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SessionData.qml#L1968-L1986
[pick-global]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SessionData.qml#L982-L995
[pick-monitor]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SessionData.qml#L1258-L1281
[niri]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/NiriService.qml#L690-L710
[niri-active]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/NiriService.qml#L612-L619
[desktop-input]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L80-L98
[real-screens]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/ShellLayout.qml#L86-L99
[native-layer]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Modules/WallpaperBackground.qml#L33-L61
[settings-file]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SettingsData.qml#L4492-L4498
[settings-fragments]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SettingsData.qml#L4545-L4553
[plugin-settings]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Common/SettingsData.qml#L73-L78
[blur-rule]: https://github.com/AvengeMedia/DankMaterialShell/blob/98a936dfae2f1c43f64e024403b497f88d2408df/quickshell/Services/niri-wpblur.kdl#L6
[bgpicker-progress]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-core/src/niri.rs#L348
[bgpicker-geometry]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-gfx/src/math.rs#L231
[bgpicker-gfx-license]: https://github.com/lightwall35/bgpicker/blob/17bb9de7c0fafca0588f0d1377afb0b92016380b/crates/bgpicker-gfx/Cargo.toml#L5
