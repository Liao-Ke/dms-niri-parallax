# 仅屏幕滚动时触发视差

**日期：** 2026-11-29 · **状态：** 仓库实现、niri 补丁与不连接桌面的验证已完成；尚未安装或进行桌面验收。

## 目标与范围

增加默认关闭的 `scrollOnly` 开关，入口为 DMS 的 Niri Parallax 插件设置。开启后，切换窗口焦点而横向视口未移动时保持壁纸位置；焦点切换带动横向视口滚动时，才按此次滚动的目标列更新视差。原有取景幅度和动画不变。

灵感来自 niri 的 `focus-follows-mouse max-scroll-amount`：niri 内部已经区分聚焦和滚动。这不是壁纸的百分比阈值，不修改用户的鼠标聚焦规则。关闭开关立即恢复原有活动列行为。

本轮只修改仓库及独立临时源码并做不连接桌面的验证。安装插件、替换现用 niri、重启桌面及隔离桌面验收须另行确认。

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

补丁位于 [`patches/niri-c5c36de4-scrolling-view.patch`](../../patches/niri-c5c36de4-scrolling-view.patch)，仅改动 niri 的六个 Rust 源码与测试文件；`.gitattributes` 将统一 diff 中必要的空白上下文与代码空白检查分开，补丁自身仍执行应用检查。当前不将准备好的补丁等同于现用 niri 已支持接口。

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

**剩余门禁：** 尚未完成真实 niri → DMS → 插件的隔离桌面验收、现用部署或用户视觉确认；不能将离屏测试视为这些步骤已完成。
