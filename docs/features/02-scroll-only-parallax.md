# 仅屏幕滚动时触发视差

**日期：** 2026-11-29 · **状态：** 仓库实现、niri 补丁和单屏隔离验收完成；现用 niri 已确认运行配套补丁，重启后的设置同步修复已安装并通过 DMS 重启加载检查。电脑重启后的行为仍待用户验收，详见[重启后恢复设置](#重启后恢复设置)。

## 目标与范围

增加默认关闭的 `scrollOnly` 开关，入口为 DMS 的 Niri Parallax 插件设置。开启后，切换窗口焦点而横向视口未移动时保持壁纸位置；焦点切换带动横向视口滚动时，才按此次滚动的目标列更新视差。原有取景幅度和动画不变。

灵感来自 niri 的 `focus-follows-mouse max-scroll-amount`：niri 内部已经区分聚焦和滚动。这不是壁纸的百分比阈值，不修改用户的鼠标聚焦规则。关闭开关立即恢复原有活动列行为。

实现阶段仅修改仓库及独立临时源码并做不连接桌面的验证。2026-11-29 用户随后明确授权“进行验收与现用安装”，据此开始准备隔离验收、回退备份和安装包；实际执行状态见[验收与安装](#验收与安装)。不主动结束现用 niri 会话，避免关闭用户窗口。

## 核心实现与影响

- 插件复用 DMS 原生 `PluginSettings`、`ToggleSetting` 和设置变更信号，保存键为 `scrollOnly`，默认值为 `false`。
- niri 补丁面向 `SHORiN-KiWATA/niri c5c36de4`，在现有窗口布局中提供可选 `scrolling_view` 对象，包含 `revision` 和从 1 开始的 `target_column`。同一工作区的平铺窗口共享滚动记录。目标列随信号传递，避免依赖工作区焦点事件先到或后到。
- 序号只在需要横向滚动时更新；活动列切换引起的坐标基准调整不算滚动。不增加每帧窗口坐标广播；DMS 已有布局事件原样转发新字段，无须修改 DMS。
- 平铺窗口从首份快照起提供序号 `0`，首次真正滚动变为 `1`；序号 `0` 下的目标列可以随焦点变化，插件仍保持取景。滚动判断沿用 niri 的一个物理像素精度。手势在结束吸附到新视口时更新，不逐帧跟随。
- 插件按工作区保留滚动序号和显示进度。同一序号下切换焦点或重排列不改变进度；空工作区沿用居中策略，删除工作区清理历史。目标列尚未到达时不提前消费序号。
- 混合快照选择有效的最大序号，忽略已消费序号之前的旧记录；显式切换模式、重建后台实例或信号恢复时重新建立基线。首次开启以当前活动列取景建立基线，即使信号中的历史目标列已经被删除，也不会漏掉接下来的第一次滚动。
- 未提供有效滚动信号的 niri 上，开启后建立初始取景并保持，提示需要支持该接口的 niri；关闭开关即可恢复原行为。

优势是复用现有事件和设置链路、不增加轮询；代价是此模式依赖额外的 niri 接口。默认关闭的旧行为不依赖该接口。

## 补丁与许可

niri 的 `Cargo.toml` 声明 `GPL-3.0-or-later`，本功能涉及 niri 的补丁按同一许可提供；没有复制 BgPicker 源码。补丁仅用于指定提交，后续升级必须重新检查应用结果及测试。

补丁位于 [`patches/niri-c5c36de4-scrolling-view.patch`](../../patches/niri-c5c36de4-scrolling-view.patch)，仅改动 niri 的六个 Rust 源码与测试文件；`.gitattributes` 将统一 diff 中必要的空白上下文与代码空白检查分开，补丁自身仍执行应用检查。准备好的补丁不等同于现用 niri 已支持接口；现用版本及信号核验见[重启后恢复设置](#重启后恢复设置)。

在对应 niri 源码根目录确认基线与工作区干净后，使用以下步骤。它们是复用说明，**未在现用 niri 源码或桌面执行**：

```sh
git apply --check /home/Lsk/Documents/Code/Projects/dms-niri-parallax/patches/niri-c5c36de4-scrolling-view.patch
git apply /home/Lsk/Documents/Code/Projects/dms-niri-parallax/patches/niri-c5c36de4-scrolling-view.patch
cargo test --locked -p niri-ipc
cargo test --locked -p niri --no-default-features --lib layout::tests
cargo check --locked -p niri
```

本次已应用、验证的独立源码位于 `/tmp/niri-parallax-scroll-work-VPyAwj`；构建缓存为该目录的 `.build/target`，依赖缓存为 `.build/cargo-home`。没有修改发行包或系统二进制。

## 验证与阶段门禁

1. **接口门禁：** niri 源码测试覆盖无滚动的焦点切换、真实滚动、坐标基准调整及新旧 JSON 兼容；补丁可在指定基线上干净应用。
2. **插件门禁：** 离屏测试覆盖默认关闭、滚动门禁、乱序事件、多屏、工作区历史、无效信号和设置即时生效；现有图片与视差测试回归通过。
3. **整体门禁：** 在单独授权的隔离桌面确认 niri 事件经真实 DMS 到达插件，验证鼠标和快捷键切焦点、真实滚动及关闭开关后的恢复。通过后再单独决定是否更新现用桌面。

**已执行的插件验证：**

- Qt `6.12.1` 软件离屏运行仓库 `tests/`：`78` 项通过，`0` 失败、`0` 跳过，包括新增滚动门禁测试和全部既有图片、列进度测试。结果位于 `/tmp/niri-parallax-settings-check/qml-regression.txt`。
- 独立临时环境使用固定 DMS `98a936dfa` 的真实 `PluginSettings` 与 `ToggleSetting`，模拟其服务及底层控件：`13` 项通过。覆盖默认关闭、保存恢复、即时切换、消息次序、无信号只提示一次、退出模式恢复，以及 `240/480/960` 宽度下的控件尺寸。测试入口为 `/tmp/niri-parallax-settings-check/tests/tst_DaemonSettings.qml`。
- 后台测试副本仅去除 Quickshell 图层附加属性和屏幕锚点，保留原后台逻辑；因此验证设置与事件链，不代表真实图层、键盘交互或 DMS 桌面视觉验收。
- `qmllint -W 0` 通过设置页、图片组件和全部仓库测试；后台入口使用模拟 DMS 模块及系统 Quickshell 类型检查通过，只屏蔽既有 `PanelWindow` 的 `uncreatable-type` 误报。`plugin.json` 入口及权限校验通过。
- 独立审查发现的两个边界已用精确序列修复并回归：较低版本的旧消息不能降低已消费版本；首次基线中的历史目标列消失不能吞掉下一次真实滚动。

**已执行的 niri 验证：**

- `cargo test --locked --offline -p niri --no-default-features --lib layout::tests`：`309` 项通过，`0` 失败，包含 `12` 项滚动专项测试。未设置 `RUN_SLOW_TESTS`，三个受其门控的测试未执行穷举／完整慢测分支。
- `cargo test --locked --offline -p niri-ipc` 及加 `--features json-schema` 的两种运行分别 `4` 项单测与 `1` 项文档测试通过，覆盖旧字段缺省、跳过空值序列化、新字段往返及旧结构读取新 JSON。
- `cargo check --locked --offline -p niri` 默认特性编译检查通过；没有构建 release 或运行 compositor。stable rustfmt 检查通过，上游的四项 nightly 格式配置由 stable 忽略。
- 补丁与已测试的统一 diff 逐字节一致；在指定未修改基线上通过 `patch --dry-run --fuzz=0`，子任务另在干净副本应用后逐文件比对通过。
- 日志位于独立源码的 `.build/layout-tests.log`、`.build/ipc-tests.log`、`.build/ipc-schema-tests.log` 和 `.build/default-check.log`。本次验证设置 `CARGO_HOME`、`CARGO_TARGET_DIR` 指向上述缓存，并设置 `CARGO_PROFILE_DEV_DEBUG=0`、`CARGO_PROFILE_TEST_DEBUG=0` 和 `CARGO_BUILD_JOBS=2`。

**剩余门禁：** 单屏隔离验收与首次安装记录见[验收与安装](#验收与安装)，后续现用修复与版本核验见[重启后恢复设置](#重启后恢复设置)。电脑重启后的现用新模式验证、多屏及用户视觉确认尚未完成。

## 重启后恢复设置

**日期：** 2026-11-29 · **状态：** 仓库修复、离屏回归与现用安装完成；DMS 重启后加载正常，电脑重启验收待用户确认。

- **目标与范围：** 修复用户报告的电脑重启后“仅屏幕滚动时视差”失效、手动重新开关才恢复的问题。排查时现用 `plugin_settings.json` 中 `scrollOnly` 已保存为 `true`，后台源码与修复前仓库一致。用户在修复完成后回复“继续”，授权备份、更新现用插件及重启 DMS；本次只替换后台文件。
- **复现与根因：** 现用 DMS `v2.1.0-379-gb9298fe07` 的 `SettingsData.parsePluginSettings()` 读取文件时更新 `pluginSettings`，不发出 `PluginService.pluginDataChanged`；后者由 `savePluginData()` 等插件保存操作发出。后台原先只在创建、服务替换或插件保存通知时读取设置。离屏测试复现：后台先创建、保存设置随后到达时，`_scrollOnly` 仍为 `false`；设置先到或手动开关则正常。设置被移除时也无法同步默认值。
- **核心实现：** [`ParallaxDaemon.qml`](../../NiriParallax/ParallaxDaemon.qml) 补充监听 `SettingsData.pluginSettingsChanged`，经 `Qt.callLater()` 合并后重新读取设置。复用现有加载函数、严格布尔校验和模式切换处理，不增加定时器、轮询、IPC 连接或设置写入。
- **影响与取舍：** 冷启动和文件重载都能同步开关；其他插件设置变更也会触发一次读取，但值不变时不会清空滚动历史。仍依赖现用 DMS 的 `SettingsData.pluginSettings` 接口，未改动 niri 补丁、壁纸渲染、图层或设置界面。
- **验证：** 新增 [`tst_DaemonSettings.qml`](../../tests/tst_DaemonSettings.qml)，直接读取仓库后台源码，仅隔离桌面服务和图层。修复前得到 `10` 项通过、`2` 项失败，失败项为设置晚到及移除设置；修复后增加无关设置重载不重置取景的用例，启动设置专项 `13` 项全部通过。完整 `tests/` 在 Qt `6.12.1` 软件离屏环境运行：`93` 项通过，`0` 失败、`0` 跳过；`qmllint -W 0` 检查全部测试和图片组件通过。运行命令见[离屏自动测试](01-wallpaper-parallax.md#验证方式)，新增环境变量允许测试读取本地后台源码。
- **现用安装与恢复：** `2026-11-29 18:31 +08:00` 完成安装。备份位于 `/home/Lsk/.local/state/dms-niri-parallax-scroll-settings-dz4f20_k/`，包含旧插件、插件设置及安装前后校验记录。原子替换 `/home/Lsk/.config/dms/plugins/NiriParallax/ParallaxDaemon.qml`，SHA-256 为 `dfe1a1eda976b0dc73cf7dce281658dbe4b64e20313772ee0dfe854eaa247c85`；其余插件文件与仓库一致。执行 `dms restart` 后，IPC 返回 `loaded`，新实例日志确认后台加载，没有相关错误。回退时仅恢复备份中的同名后台文件并重启 DMS，不以整个设置备份覆盖后续修改。
- **现用核验：** DMS 运行时 `pluginSettings.niriParallax` 仍为 `enabled: true, scrollOnly: true`，插件设置文件哈希不变；壁纸路径、外部管理器模式和 `Fill` 保持原值，`HDMI-A-1` 上主壁纸与模糊背板各一层且不抢键盘焦点。`niri msg --json version` 确认 CLI 与 compositor 均为 `4109fc7c; scrolling-view patch; pkgrel 1.1`；当前 `5` 个平铺窗口均带有效滚动信号。证据位于 `.local-build/scroll-settings-fix-installation.json` 及备份目录的 `installed.json`，新日志为 `/run/user/1000/quickshell/by-id/g3gsje9pt/log.log`。
- **已知限制：** 当前证据证明上述初始化顺序会丢失设置同步；现用检查确认代码加载及 DMS 运行时设置，未直接读取后台私有 `_scrollOnly`，也未在真实开机过程中观测事件顺序。本轮没有执行隔离桌面或电脑重启验收；DMS 重启检查通过不等于电脑重启后的用户验收完成。

## 验收与安装

**2026-11-29，28 项隔离检查通过，插件 `0.2.0` 已更新至现用 DMS；系统 niri 安装待用户在本机终端完成。**

- 隔离环境使用 headless Weston → 嵌套 niri → 真实 DMS，独立显示套接字、会话 D-Bus、配置和运行目录，并用挂载命名空间隔离宿主 `/run` 与用户目录。
- 验收使用 `niri 4109fc7c + scrolling-view patch`、DMS `v2.1.0-379-gb9298fe07`、`dux-qt-base 0.4.73`，单个 `1280 × 800` 输出 `winit`、Mesa 软件渲染。系统 DMS 在本次验收前已更新，实际验收版本以此记录为准。
- 验收脚本和证据位于仓库忽略目录 `.local-build/acceptance/`，沙箱内映射为短路径 `/test`，避免 Unix 套接字长度限制。早期 `/tmp` 配额不足及两次审批超时均已解除；临时测试壁纸重新生成。没有为测试修改插件源码或 DMS 内嵌界面。
- **28 项检查全部通过：** 默认关闭保持原行为；屏内 IPC 聚焦命令及虚拟鼠标触发的 `focus-follows-mouse max-scroll-amount="10%"` 不改变滚动序号、取景进度或采样像素；真实横移改变序号并按目标列移动壁纸；可见相邻列和浮动焦点保持取景；设置保存及插件重载后恢复；关闭模式恢复原有活动列行为；退出外部模式后原生壁纸图层及采样像素恢复接管前基线。
- 新 DMS 使用 `blurredWallpaperLayer` 控制原生独立背板，隔离基线中该开关关闭。回退按接管前真实图层集合验证；插件接管期间仍有一层主壁纸和一层 `dms:blurwallpaper`。不要求回退后额外保留插件背板。
- 成功记录为 `.local-build/acceptance/evidence/acceptance.json`，包含完整通过项、测试二进制 SHA-256 与插件文件哈希；`runner.log`、`scroll-state.json`、原生前后图层 JSON 和 PNG 截图提供证据。没有跳过失败断言来生成成功记录。
- 执行期间，另一个操作于 `2026-11-29 13:16:33 +08:00` 将系统包从 `26.04.r458.gc5c36de-1` 更新到 `26.04.r493.g4109fc7-1`。当前运行的 compositor 仍报告 `c5c36de4`；安装目标随之调整到 `4109fc7c`，不以旧基线覆盖新升级。
- 现有补丁在新基线 `4109fc7cdade18ce9d066fdca80e9e76a6948e83` 上干净应用，仅有上下文行号偏移，没有修改补丁或锁文件。该基线的默认特性布局回归 `309` 项通过，包含 `12` 项滚动专项；IPC 普通及 `json-schema` 模式各 `4` 项单测和 `1` 项文档测试通过。慢测仍未启用。日志位于 `.local-build/niri-package-4109fc7c/`。
- 默认特性的 release 安装包已构建完成：`.local-build/niri-package-4109fc7c/niri-shorin-fork-git-26.04.r493.g4109fc7-1.1-x86_64.pkg.tar.zst`，SHA-256 为 `2f086149c48eb16f911186c1feea64713a8db920aff3dad94f1f523cc24093c1`。包内保留原有 8 个文件，仅 niri 二进制变化，其他 7 个文件与现装原包完全一致；依赖、provides、conflicts 等元数据保留，agent CLI 可用，动态库解析通过。审核记录见同目录 `package-audit.json`。
- 原包、插件和设置的持久备份位于 `/home/Lsk/.local/state/dms-niri-parallax-scroll-72h7thux/`，同时存放待安装补丁包、`acceptance/` 验收证据及 `verification.json` 现用检查结果。备份前核对 `4109fc7c` 原包中的 `/usr/bin/niri` 与现装二进制 SHA-256 一致；现用回退包是该目录的 `niri-shorin-fork-git-26.04.r493.g4109fc7-1-x86_64.pkg.tar.zst`。
- `.local-build/install.py` 在实际写入前校验完整隔离验收成功、验收二进制与包内二进制哈希一致、插件文件一致、现装版本未变化、回退包哈希匹配；检查全部通过。系统包安装两次均被执行环境的 `no-new-privileges` 阻止，`sudo` 未取得 root，系统包没有变化。
- 随后执行只安装插件的分支：备份后原子替换 `/home/Lsk/.config/dms/plugins/NiriParallax/` 中五个文件并执行 `dms restart`。IPC 报告插件 `loaded`，日志确认后台加载；插件目录哈希与已验收源码一致，版本 `0.2.0`。`HDMI-A-1` 上仍有且仅有一层 `dms-niri-parallax` 主壁纸和一层 `dms:blurwallpaper`，均无键盘焦点；外部模式 `wallpaper: []` 与 `Fill` 保持原值。`scrollOnly` 键仍未设置，因此有效值为 `false`。

### 系统安装与回退

首轮安装时以下命令因管理员权限限制未执行成功，随后交给用户在本机终端执行。后续排查已只读确认当前 compositor 正运行配套补丁，见[现用核验](#重启后恢复设置)，无需重复安装。此处保留安装与回退入口。

```sh
sudo pacman -U /home/Lsk/.local/state/dms-niri-parallax-scroll-72h7thux/niri-shorin-fork-git-26.04.r493.g4109fc7-1.1-x86_64.pkg.tar.zst
```

重新登录后用 `niri msg --json version` 确认 compositor 版本包含 `scrolling-view patch`，再用 `niri msg --json windows` 确认平铺窗口带有 `layout.scrolling_view`。只更新磁盘二进制、未重新登录的旧会话仍不支持该模式。

如需撤回系统补丁，先关闭插件新开关，再用同目录 `-1` 原包执行 `sudo pacman -U`，下次重新登录生效。插件回退可从同目录 `NiriParallax/` 恢复后重启 DMS；不要用整个设置备份覆盖后续无关修改。恢复原生壁纸仍按[原生回退步骤](../arch/01-dms-integration.md#回退步骤)操作。
