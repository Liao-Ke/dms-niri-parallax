# 仅当前工作区视差

**状态：** 本功能及配套补丁已通过离屏验证与 `32` 项单屏隔离验收。2026-12-01 已核验现用 niri CLI/compositor 均为 `1.2`，工作区独立模式已开启；插件随后更新至 `0.4.0`，见[现用部署状态](#现用部署状态)。开关的产品默认值仍为关闭。

## 目标与范围

新增 `currentWorkspaceOnly`，默认 `false`，设置页名称为“仅当前工作区视差”。开启后，每块屏幕的活动工作区更新自己的壁纸取景，其他工作区保持各自位置；与 `scrollOnly` 独立组合。没有改动 DMS 选图、轮换或概览模糊背板。

2026-11-29 用户明确要求：**只有开启时才创建各工作区背景；关闭后继续每屏复用，减少壁纸资源占用。** 随后明确授权“继续，验收、提交、实装”，本轮据此执行隔离验收、提交及现用安装。新开关继续保持默认关闭，现有 `scrollOnly` 设置不变；不会自动退出当前图形会话。

## 核心实现与影响

- 关闭时维持每屏一个主壁纸层，不预建隐藏工作区背景。开启且接口可用时，按输出及工作区的稳定 ID 创建背景，非活动工作区保留自己的取景。
- 开关切换先准备目标背景，预检通过后交接并销毁旧层；短暂交接允许两组资源同时存在。失败时保留能显示的旧图并提示，不以黑屏换取立即释放。
- niri 通过工作区 IPC 的可选 `background_namespace` 字段发布对应背景命名空间；插件只在收到正确接口时创建工作区层。旧 niri 保持共享背景并提示需要补丁，不假装已隔离。
- niri 的普通背景绘制、概览、全屏和模糊背景采样必须使用正确工作区；工作区专属缓存只在存在专属背景时创建，关闭后清理。通用背景和 DMS 独立概览背板继续复用。
- 优势：关闭时保留共享资源路径，开启后工作区取景互不影响。代价：开启时增加窗口缓冲与按需模糊缓存；切换有短暂资源重叠，且需维护对应 niri 版本的补丁。已在提交 `49abc301` 完成软件离屏客户端内存测试，实际显存仍未测量；见[资源占用测试](03-current-workspace-parallax-resource-test.md#结论)。

## 阶段验收

1. **接口与逻辑：** 默认关闭，旧 IPC 兼容，工作区命名空间校验，独立取景及 `scrollOnly` 组合正确。
2. **生命周期与配置：** 保存和冷启动同步；开关反复切换、工作区增删及输出变更正确；关闭后只剩每屏主壁纸层，旧对象被销毁；无效图片保留旧图。
3. **niri：** 补丁可在指定基线应用，相关单测与编译通过；共享模式不分配工作区专属缓存。
4. **桌面门禁：** 单屏私有 Wayland 会话中的图层、概览、切换、透明窗口、截图及关闭释放已通过；物理多屏、实际显存及电脑重启仍为后续验收范围。

## 配置与接口

- 入口：DMS → 插件 → Niri Parallax → “仅当前工作区视差”。
- 保存键为 `niriParallax.currentWorkspaceOnly`，缺省或非布尔值继续关闭；通过 DMS 设置服务保存，兼容设置文件在后台实例创建后才加载的顺序。没有新增配置文件。
- `scrollOnly: false` 时，活动工作区继续跟随活动列；`scrollOnly: true` 时，活动工作区只在有效滚动序号变化后移动。工作区切换不创建第二套滚动监听。
- `background_namespace` 来自 niri 的 `Workspace` IPC 对象，可缺省；配套版本发布 `dms-niri-parallax-workspace-<稳定ID>`。插件核对 ID 和完整命名空间，不能用工作区排列序号代替 ID。
- 关闭时，`WallpaperOutput` 保留每屏共享图层；开启时为该屏的工作区建立图层，焦点或布局更新不重建已有图层。工作区删除和输出移除销毁对应图片。
- 新模式切换只改变主壁纸实例。DMS 的 `BlurredWallpaperBackground` 概览背板仍为每屏一份，不随工作区复制。
- 后续安装必须部署完整 `NiriParallax/`，包含新增 `WallpaperOutput.qml`；沿用只复制旧版五个文件的安装清单会缺少该组件。

## niri 补丁

新增[补丁](../../patches/niri-4109fc7c-workspace-background.patch)面向 `SHORiN-KiWATA/niri 4109fc7cdade18ce9d066fdca80e9e76a6948e83` **加现有滚动信号补丁后的源码**；它不会自动安装或修改现用 compositor。使用 niri 源码，许可继续为 `GPL-3.0-or-later`。SHA-256：`b39ee867ddd958ff5835cd5a5264ccdfa01ebb6f4bd2d87cc04dd3d2ef0eb2ec`。

在独立源码副本确认基线、已有补丁及干净状态后，先检查再应用：

```sh
git apply --check /home/Lsk/Documents/Code/Projects/dms-niri-parallax/patches/niri-4109fc7c-workspace-background.patch
git apply /home/Lsk/Documents/Code/Projects/dms-niri-parallax/patches/niri-4109fc7c-workspace-background.patch
```

不要重复应用滚动补丁，也不要把只修改插件文件当作 niri 已支持工作区隔离。上述命令是复用说明，不代表已在现用源码或桌面执行。留存源码的 Git alternates 已失效，本轮重新下载 GitHub 固定提交归档，依次应用两份仓库补丁，与已测试源码全树逐字节一致，补齐基线证据。

## 验证记录

**2026-11-29，已执行且通过：**

- Qt `6.12.1` 软件离屏完整 `tests/`：`130` 项通过，`0` 失败、`0` 跳过。覆盖原有图片、滚动门禁、配置初始化与新增工作区隔离、资源寿命。工作区模式连续开关三次，每次关闭都回到一份共享图层；还覆盖快速撤销、工作区增删、输出移除及失败保留旧图。
- `qmllint -W 0` 检查图片组件、`WallpaperOutput.qml` 和全部仓库测试，零警告；`git diff --check` 通过。
- 对补丁改动的七个 Rust 文件运行 stable `rustfmt --check --edition 2021 --config skip_children=true`，通过；上游的四项 nightly 专属格式选项由 stable 忽略。
- 独立集成验证合计 `26` 项通过，含后台 `15` 项、设置页 `11` 项，数量含 `4` 项初始化／清理计数。保留后台、图片和生命周期组件原样，仅替换 DMS 服务及平台图层类型；固定 DMS `b9298fe07` 原生 `PluginSettings`、`ToggleSetting` 及底层开关在隔离服务下验证默认关闭、独立保存、晚到恢复、`240/480/960` 宽度、键盘和可访问性角色。证据为 `.local-build/workspace-plugin-check/logs/all.log`，复现入口为该目录的 `run.py all`。
- 独立 niri 源码副本中，默认特性的完整快速库测试 `551` 项通过。其中布局回归 `309` 项、图层回归 `5` 项（原有 `4` 项和新增真实协议 fixture `1` 项）、工作区背景专项 `9` 项，均包含在完整结果中，不重复相加。实际软件 EGL 无窗口渲染覆盖不同颜色背景、模糊、缩放、概览、透明全屏、截图／录屏渲染目标隔离及关闭后的缓存释放。
- `niri-ipc` 普通与 `json-schema` 两种模式分别 `5` 项单测和 `1` 项文档测试通过；覆盖可选字段缺省、空值、序列化与事件流保留。
- `cargo check --locked --offline -p niri --all-targets` 默认特性全目标编译检查通过；没有设置 `RUN_SLOW_TESTS`，不宣称执行过完整慢速随机压力测试。
- 新补丁 `patch --dry-run --fuzz=0` 通过，实际应用至独立基线副本后与测试源码全树逐字节一致；重新从 GitHub 固定提交下载后按顺序应用两份补丁也与测试源码一致，证据见 `.local-build/workspace-background-niri/evidence/upstream-verification.md`。补丁未写入无关构建产物。

离屏测试沿用[现有运行命令](01-wallpaper-parallax.md#验证方式)。niri 独立验证目录为 `.local-build/workspace-background-niri/`，源码位于 `source/`，依赖和构建缓存均在该目录内，日志为 `evidence/workspace-background-tests.log`、`layout-tests.log`、`layer-shell-tests.log`、`ipc-serde.log`、`ipc-schema.log` 和 `cargo-check.log`。没有改动现用 niri 源码或原构建缓存。

**离屏阶段的剩余缺口：** 该阶段未覆盖真实 Wayland 图层、概览动画、多屏实体显示器和实际显存峰值。后续单屏桌面验证见[隔离验收与安装产物](#隔离验收与安装产物)；客户端内存已另行测试，硬件显存节省比例仍未计量。

系统 Quickshell 的原样离屏启动返回 `No PanelWindow backend loaded`，其 offscreen 平台本来不注册相应窗口后端；同时存在构建 Qt `6.12.0`、运行 Qt `6.12.1` 的版本警告，不能将此警告直接认定为后端缺失的原因。插件集成验证使用平台边界替身，不声称原样 Quickshell 或真实 Wayland 加载验收通过；没有修改系统包。

固定上游 `ToggleSetting` 未将外部标题传给内部开关的 `Accessible.name`，两个开关的读屏名称均为空；键盘操作及角色测试通过不代表完整读屏验收。未修改上游控件，此项保留为已知限制。

准备验证环境时，子任务曾以继承环境执行一次 `qmltestrunner -help`，出现宿主 dconf 路径的只读错误；没有证据证明该帮助命令未尝试显示连接，故不能声称整个准备过程完全隔离。之后所有实际加载、测试均使用清空环境及私有路径，未启动 compositor 或修改现用服务。

### 资源占用测试

**2026-12-01，基于提交 `49abc3012e6de6840186b0d90c0742c034fce48f` 的只读测试：** 完成 40 个软件离屏资源矩阵进程（20 个条件组）和 1 个连续十轮开关进程。开启后，图片及窗口缓冲随每屏工作区数近似线性增长；4K 原图配 4K 输出时，4、8、16 个工作区相对共享模式分别增加约 `190`、`444`、`951 MiB`。关闭后均恢复一份图片、一层背景，仍在使用的分配接近共享模式；分配器保留的空闲驻留内存不保证立即下降。

本轮同时重跑 `tests/tst_WallpaperOutput.qml`，`13` 项通过；niri 工作区缓存测试 `9` 项通过。测试没有连接桌面或现用服务，也没有修改产品代码。测试环境无 `/dev/dri`，因此结果仅代表客户端内存，不代表硬件显存。完整方法、表格、限制与证据见[资源占用测试](03-current-workspace-parallax-resource-test.md)。

## 隔离验收与安装产物

2026-11-29，用户授权后，在 bubblewrap 独立挂载、进程、网络及会话 D-Bus 环境运行 headless Weston → 新 niri release → 真实 DMS。宿主 `/run` 和用户目录不可见，配置、状态、缓存和套接字全部私有；Weston `15.0.1-3` 从 Arch 镜像下载并核对签名，仅解压使用，没有安装到系统。

- **版本：** niri `4109fc7c` 加两份补丁、`pkgrel 1.2`；DMS `v2.1.0-379-gb9298fe07`、内置 `dux-qt-base 0.4.73`；单个 `1280 × 800` 的 `winit` 输出，Mesa 软件渲染。
- **32 项检查通过：** 缺省共享且只有一个后台图层；开启后按工作区创建图层且删除共享层；各工作区独立取景；概览中当前工作区采样像素改变、非活动工作区采样像素保持；两个开关组合正确；保存后插件重载恢复；连续关闭三次均释放工作区图层和历史；默认关闭重载不创建隐藏副本；退出外部模式后原生图层及壁纸采样像素恢复。
- **视觉核验：** 检查概览前后、透明窗口截图，独立概览背板仍只有一份，主壁纸无额外模糊、无露边；所有插件背景层键盘交互均为 `None`。透明窗口仅做画面及无错误检查，完整 PipeWire 录屏没有验收。
- **测试脚本调整：** 首次概览补充检查错误地等待 `is_focused`，而概览中窗口不持有键盘焦点，导致超时；改为退出概览后切窗、再打开概览比较同位置像素。没有修改产品代码或删除失败断言，完整重跑 `32` 项通过。测试会话关闭初始快捷键提示及通知弹出以免遮挡采样。
- **证据：** `.local-build/workspace-acceptance/evidence/acceptance.json`、`runner.log`、`08a-overview-before.png`、`08c-overview-after.png`、`09-transparent.png`；入口为 `.local-build/workspace-acceptance/run.py --binary <已验收二进制>`。
- **安装包：** `.local-build/workspace-package-4109fc7c/niri-shorin-fork-git-26.04.r493.g4109fc7-1.2-x86_64.pkg.tar.zst`，SHA-256 为 `7bc188fedb75dcb92a35a111af9822ea698c59770da3813c858db70c969e6432`。包内二进制 SHA-256 为 `ef393df8b0214216033f72ad03e692f125401cc6f447037bfef3c850b4ccb44b`，与隔离验收完全一致。
- **包审核：** 默认特性 release 构建完成；包中 `8` 个文件，仅 niri 二进制变化，其他 `7` 个文件、所有者、权限与现用 `1.1` 包一致；依赖、provides、conflicts 保留，动态库全部解析。namcap 无错误；未剥离符号、隐含基础库、portal 依赖等警告与旧包一致，本地 PKGBUILD 另有未填写 Maintainer 的警告。证据为打包目录 `VERIFIED.json`、`PROVENANCE.json` 及构建目录 `evidence/` 的 release/package/namcap 日志。
- **尚未覆盖：** 物理多屏热插拔、真实显卡显存峰值、完整 PipeWire 最终画面和电脑重启。单屏隔离验收通过不代表这些项目已完成。

## 现用部署状态

**2026-12-01 更新：** 概览双向视差安装预检与重启核验已确认，现用 CLI 和 compositor 均为 `4109fc7c + scrolling-view + workspace-background patches / pkgrel 1.2`，`currentWorkspaceOnly: true` 已有效运行，`HDMI-A-1` 有四份对应工作区主背景。本轮没有安装或替换 niri；插件已更新为 `0.4.0`，证据及备份以[最新安装记录](04-overview-parallax.md#现用安装与回退)为准。下列内容保留 2026-11-29 当时的部署历史。

当时安装预检已确认：现用插件 `0.2.0` 与旧提交一致；现用 CLI 和 compositor 均为 `4109fc7c + scrolling-view patch / pkgrel 1.1`；旧 `1.1` 包的二进制哈希与 `/usr/bin/niri` 一致，可作为该次回退包。插件设置为 `enabled: true, scrollOnly: true`，新键未设置。

系统安装的权限探测及实际 `sudo -n pacman -U` 提权执行均被 `no-new-privileges` 阻止，没有取得 root、没有修改系统包。插件已独立完成部署；niri 系统包须在本机普通终端安装，随后重新登录图形会话或重启才会替换正在运行的 compositor。

- **功能提交：** `922af64e3c0c56fc064a930e3714f6e39fd88a30`，使用 `codex-agent <codex@agent.local>` 身份；没有新建分支或推送。
- **插件安装：** `2026-11-29 20:49 +08:00`，完整六个插件文件部署到 `/home/Lsk/.config/dms/plugins/NiriParallax/`，包括新增 `WallpaperOutput.qml`，逐文件 SHA-256 与验收版本一致。执行 `dms restart` 后 IPC 返回 `loaded`，新日志确认后台加载，无相关运行时错误。
- **现用核验：** `enabled: true, scrollOnly: true` 保持原值，`currentWorkspaceOnly` 键仍未设置，有效值 `false`；插件设置文件哈希、壁纸路径、输出范围和 `Fill` 保持不变。`HDMI-A-1` 上仍有一层共享主壁纸和一层概览背板，均不占键盘焦点，无工作区专属层。
- **持久备份：** `/home/Lsk/.local/state/dms-niri-parallax-workspace-1h1k_6cx/`，包括旧插件、原设置、新 `1.2` 包、现用 `1.1` 回退包、隔离验收证据和 `before.json`／`installed.json`。仓库证据入口为 `.local-build/workspace-installation.json`；新 DMS 日志为 `/run/user/1000/quickshell/by-id/o992ryk9pt/log.log`。
- **当时现用状态：** 只安装了插件，运行中的 niri 尚不提供 `background_namespace`；开启新开关会提示并保留共享背景。此限制在 2026-12-01 核验时已解除。

### 完成系统安装

以下为当时未能提权完成的安装步骤，保留供复现；2026-12-01 已核验系统与会话运行 `1.2`，无需重复执行：

```sh
sudo pacman -U /home/Lsk/.local/state/dms-niri-parallax-workspace-1h1k_6cx/niri-shorin-fork-git-26.04.r493.g4109fc7-1.2-x86_64.pkg.tar.zst
```

保存工作后重新登录或重启，运行 `niri msg --json version`，CLI 和 compositor 都应包含 `workspace-background patches; pkgrel 1.2`；再开启 DMS 插件设置中的“仅当前工作区视差”。新开关不会由安装程序自动启用。

### 回退

先关闭“仅当前工作区视差”并确认每屏恢复共享。若只回退插件，恢复备份 `NiriParallax/` 中五个原文件并移除新增 `WallpaperOutput.qml`，然后重启 DMS；不要用整个旧设置文件覆盖后续用户修改。旧 `0.2.0` 插件不读取新开关。

需要回退 niri 时，在本机普通终端安装同一备份目录中的 `niri-shorin-fork-git-26.04.r493.g4109fc7-1.1-x86_64.pkg.tar.zst`，保存工作后重新登录。该旧包的二进制在备份前已与现用 `/usr/bin/niri` 校验一致；它保留现有滚动信号能力。
