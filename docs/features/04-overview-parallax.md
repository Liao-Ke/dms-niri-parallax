# 概览背景双向视差

**日期：** 2026-12-01

**状态：** 插件 `0.4.0` 已完成仓库回归、54 项单屏隔离桌面检查和现用安装；新功能保持默认关闭。

## 目标与范围

用户要求概览背景随左右窗口列和上下工作区移动，方向分别可选；功能默认关闭，另有默认开启的“仅在概览打开时更新”。用户查看交互预览后，明确选择复用现有背板的保守路线。

四项配置、缺省与非法值策略、运动和暂停语义以 [PRD](../prd/02-overview-parallax.md#设置与行为)为权威来源。该功能只处理整屏概览背板；工作区内的主壁纸继续沿用现有逻辑，DMS 仍负责选图与轮换。

## 实现与影响

| 文件 | 修改范围 |
| --- | --- |
| `NiriParallax/ParallaxSettings.qml` | 原生设置页增加四个开关，总开关关闭时子项置灰并保留选择；为新开关的实际焦点节点补齐可访问名称和说明。 |
| `NiriParallax/ParallaxDaemon.qml` | 同步设置及概览状态，向现有背板每屏实例附加一个变换；默认关闭及两个方向均关闭时不创建变换。 |
| `NiriParallax/OverviewTransform.qml` | 以 Qt 原生矩阵统一实现等比放大与双向平移；显式控制两个可停止的动画，恢复时直接同步目标。 |
| `NiriParallax/Parallax.js` | 增加按输出分组的纵向进度计算，不改变原有主壁纸函数。 |
| `NiriParallax/plugin.json` | 版本更新至 `0.4.0`，部署时需要包含新 QML 文件。 |
| `tests/` | 增加双向取景、暂停恢复、设置、生命周期与纵向边界测试，扩展后台设置回归。 |

复用上游背景而不重写模糊链，是为了保留其冻结缓存与换图行为。视差只变换最终显示内容，不修改窗口尺寸、背景命名空间或 niri 规则。关闭功能后销毁插件自己的变换，原有内容绑定及已有变换仍保留。

“仅在概览打开时更新”开启时，关闭概览立即停止正在运行的位移动画，后续窗口或工作区事件不会继续更新概览进度。重新打开时先沿用现有 `Qt.callLater` 合并同轮事件，进度计算完成后才打开更新门禁并同步当前位置，避免补播隐藏期间的历史或提前改变主壁纸的滚动基线。主壁纸进度仍更新，壁纸图片变化也继续由原有链路处理。

优势是沿用现有事件、每屏背板和模糊缓存，不增加轮询、IPC 连接或每工作区概览图片。代价是 `1.12` 倍放大造成的额外裁剪与采样变化，并继续依赖 DMS 内部组件。该开关减少概览位移更新，不能解释为关闭概览后零 GPU 使用或释放所有纹理。

## 本轮验证

以下均为 2026-12-01 当前工作树执行结果；数量包含 Qt 初始化和清理条目，各组不相加为独立功能数。

| 检查 | 结果与边界 |
| --- | --- |
| 仓库完整 Qt 软件离屏回归 | **266 通过、0 失败、0 跳过**。包括所有原有测试及新功能测试。 |
| 原样后台与两类背板集成 | **9 通过、0 失败**。插件和固定 DMS `BlurredWallpaperBackground`、`BlurredWallpaperLive` 原样加载，仅替换服务和 Wayland 窗口边界。 |
| 原生 Quickshell 实例列表 | **13 条断言通过**。实际 `Variants.instances` 可供 `Instantiator` 使用，输出移除、背板替换、动画中替换及退出均无残留。没有创建 Wayland 窗口。 |
| 原生设置控件 | **45 通过、0 失败**。默认值、独立保存、内存服务重建恢复、晚到加载、移除、禁用、实际焦点节点的名称/描述/角色和键盘操作、`240/320/480/960` 宽度。 |
| 设置页截图 | **3 通过**；检查窄屏启用/禁用及宽屏布局。 |
| `qmllint -W 0` | 新变换组件及仓库测试零警告；后台、设置及背板使用隔离 DMS 类型，屏蔽既有 Quickshell `PanelWindow` 的 `uncreatable-type` 提示后通过。 |
| 空白与补丁检查 | `git diff --check` 通过。 |

仓库回归覆盖正常/异常配置、方向组合、多屏独立取景、工作区增删重排、已移除输出、滚动门禁、动画中途暂停、隐藏期间目标冻结、重新打开与待处理事件同时到达、快速反向、关闭后释放变换。图像测试用像素及几何检查边缘覆盖，确认已有变换和绑定保留。

集成测试覆盖默认关闭的原始背板、两种模糊状态的移动、尺寸变化、反复切换、输出移除重加，以及清晰背景换图失败保留旧图。冻结缓存测试显式调用上游冻结完成入口，确认移动变换不会重新启用已卸载的实时模糊链，换图仍会启用；**软件渲染不能验证实际 shader 像素或纹理上传**。

独立审查复现了两个事件顺序缺口：打开概览先于同轮焦点变化时补播动画，以及开启概览更新过早建立 `scrollOnly` 基线。先加测试观察到 `2` 个失败，再以“请求更新/进度就绪”分离门禁修复；相关正反顺序测试均已通过。失败前证据为 `logs/order-before.txt`，后台最终回归为 `logs/daemon-final.txt`。

### 复现与证据

仓库测试沿用[既有离屏命令](01-wallpaper-parallax.md#验证方式)。本轮所有 Qt 测试使用清空的环境、私有 HOME/runtime、offscreen/software 渲染；不连接现用 Wayland、niri 或会话 D-Bus。

- 完整回归日志：`.local-build/overview-plugin-check/logs/regression.txt`。
- 背板集成：`.local-build/overview-plugin-check/prepare.py`、`testcases/tst_backdrops.qml`；日志 `logs/backdrops.txt`，插件与上游文件散列见 `logs/source-manifest.json`。
- 原生实例列表：同目录 `native/shell.qml`、`logs/native-quickshell.txt`。系统 Quickshell 启动提示其编译 Qt 为 `6.12.0`、运行 Qt 为 `6.12.1`；本次逻辑断言通过不等于该组合已完成真实窗口兼容验收。
- 原生设置验证：`/tmp/dms-overview-settings-20261201-01/REPORT.md`、`validate.py`、`logs/native-command.txt`、`logs/native.log`。该目录为临时证据，清理后需重新准备原生控件环境；默认仓库回归不依赖它。
- 设置截图：同一临时目录的 `narrow-disabled.png`、`narrow-enabled.png`、`wide-enabled.png`。

仓库阶段的原生 EGL 可以创建无表面上下文，但 Qt offscreen 后端无法将其导入成有效 Qt OpenGL 上下文，因此当时没有宣称模糊像素验证成功；探测源码在 `.local-build/overview-plugin-check/probe-context.cpp`。随后用户授权“继续，验收、实装”，按下节开展实际 Wayland 隔离验收及安装。

## 隔离桌面验收

2026-12-01，使用现用 DMS `v2.1.0-392-g737fe9bff`、内置运行时 `dux-qt-base 0.4.75`、niri `4109fc7c + scrolling-view + workspace-background patches / pkgrel 1.2`。关键 DMS 背景与设置组件和此前已验证版本逐字节一致。测试为 headless Weston → 嵌套 niri → 真实 DMS，单个 `1280 × 800` 输出；Qt 使用 OpenGL，Mesa llvmpipe 执行着色器，不是 Qt 软件场景图替身。

通过 bubblewrap 隔离挂载、进程、网络和会话 D-Bus；宿主 `/run`、用户目录、Wayland/niri/DMS 套接字不可见，所有配置、状态与缓存均在私有目录。首先记录原生壁纸，最后关闭外部模式并停用插件，核对原生壁纸像素恢复。

**54 项自动检查通过**，覆盖四项默认值、两种模糊状态下的双轴移动及单轴关闭、进出概览、隐藏期间冻结、解除限制后更新、原生模糊缓存冻结后不重新加载、两个方向都关闭时释放变换、反复开关、工作区独立背景及滚动门禁组合、换图、完整 DMS 重启恢复开启/关闭配置、原生回退和相关日志。11 张截图留存；已人工查看关键清晰/模糊及重启画面，背景铺满且工作区壁纸清晰。标记线的截图坐标分别变化约 `153 px`（横向）和 `48 px`（纵向），与测试取景一致。

### 隐藏时的背景提交对照

使用同样的“第一工作区首列 → 末列 → 第二工作区”操作，统计概览背板窗口的 `frameSwapped`。每组均等待位置稳定后计数：

| 条件 | 背板提交帧数 |
| --- | --- |
| 概览视差总开关关闭 | `3、3` |
| 视差开启，仅概览时更新开启，概览关闭 | 稳态 `3、3`；首次退出后的测量为 `4` |
| 视差开启，仅概览时更新关闭，概览关闭 | `9、9` |

该对照说明默认门禁减少了本次操作中的背景提交，且稳态与关闭视差的基线相同。它不等于背板完全零提交，也不能换算为 CPU、GPU、耗电或显存节省比例。

验收早期分别修正了探针漏读非可视对象、把窗口键盘焦点当作概览活动窗口，以及错误要求整个背板零提交的测试假设；未改动已提交的插件代码。前述失败记录保留在验收目录 `attempts/`，没有当作通过结果。

### 证据与复现入口

- 验收目录：`.local-build/overview-parallax-acceptance/`，入口 `run.py --binary /usr/bin/niri`，隔离内测试为 `accept.py`，观察插件为 `Probe/Probe.qml`。
- 结果：`evidence/acceptance.json`（54 项、插件散列、版本、提交帧数及图像复核）、`evidence/checks.json`、`evidence/plugin-log.txt`。
- 关键截图：`02-blurred-right.png`、`04-sharp-left-top.png`、`05-sharp-right-top.png`、`06-sharp-center-down.png`、`09-restarted.png`、`10-native-restored.png`。
- 本轮所有验收文件已随实装复制到下节的持久私有备份；后续复跑仍须明确目标环境和授权，不能直接复用现用套接字。

## 现用安装与回退

同日按用户授权完成安装。预检确认旧插件完整文件集匹配仓库提交 `49abc301`，验收与现用 DMS/niri 版本一致；现用 niri CLI 和 compositor 均已运行 `pkgrel 1.2`，`currentWorkspaceOnly: true` 已有效启用，无须安装系统包。

- 安装目录：`/home/Lsk/.config/dms/plugins/NiriParallax/`；版本 `0.4.0`，完整文件 SHA-256 与验收版本一致。
- 私有备份：`/home/Lsk/.local/state/dms-niri-parallax-overview-motion-mlpihowj/`，权限 `0700`，含旧插件、已验收插件副本、相关设置副本、验收证据、前后状态和运行日志。
- 执行逐文件原子替换及 `dms restart`，重启后插件 `loaded`；实际启用的 `HDMI-A-1` 上有一份概览背板和四份对应工作区主背景，键盘交互均为 `None`，相关日志没有加载错误。
- 插件设置、DMS 设置和会话文件的散列，运行中的壁纸、填充方式和输出设置，均与安装前相同。保留原有 `scrollOnly: true`、`currentWorkspaceOnly: true`、`overviewBlur: true`。
- 四个新键未写入设置，有效默认值仍为 `false / true / true / true`；新功能没有在现用桌面自动开启。
- 安装器：`.local-build/install-overview-parallax.py`；记录 `.local-build/overview-parallax-installation.json` 和备份内 `installation.json`。安装器的只读预检、默认值保持、工作区背景计数、中断回退及并发改动保护通过离线模拟；实际安装核验通过，无需触发回退。

入口为 DMS → 插件 → Niri Parallax → “概览背景视差滚动”。若后续需要回退，先关闭总开关；恢复备份中的旧插件，并仅在文件仍匹配本次安装散列时移除新增的 `OverviewTransform.qml`，再重启 DMS。不要用整个备份设置文件覆盖之后的用户修改。若需完全恢复原生 DMS，仍须先退出外部管理器模式，再停用插件。

## 已知限制与下一阶段

- 活动工作区事件驱动 `350 ms` 动画，不追踪触控板手势的逐帧位移；隔离单屏中的进出概览及恢复已检查。
- 真实 OpenGL 模糊链和完整 DMS 重启已在隔离环境验证；物理显卡性能、真实多屏缩放、电脑重启及硬件显存峰值仍未测试。现用安装确认加载和图层恢复，没有把它当作完整硬件性能验收。
- 新增四个开关已在插件内绑定原生 `DToggle` 的可访问名称与描述，其实际焦点节点的名称、描述和 CheckBox 角色均通过离屏断言；没有修改上游组件或现有三项。该适配依赖当前控件结构，结构缺失时会明确警告。实际读屏器体验仍需桌面验收。
- 本轮已按授权更新现用插件，未更改 DMS/niri 配置；后续用户可按需开启总开关，两个方向及省资源选项独立选择。
