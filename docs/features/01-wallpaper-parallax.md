# 首版：niri 壁纸视差

**日期：** 2026-11-27 · **关联需求：** [PRD](../prd/01-wallpaper-parallax.md)

## 目标与改动

- [插件清单](../../NiriParallax/plugin.json)注册普通后台插件，[后台入口](../../NiriParallax/ParallaxDaemon.qml)负责按屏预检查、控制背景层和提示故障。
- [视差计算](../../NiriParallax/Parallax.js)使用各输出活动工作区的平铺列；[图片组件](../../NiriParallax/WallpaperContent.qml)等比铺满屏幕、平滑切列，并在候选图解码失败时保留旧图。
- 继续由 DMS 决定壁纸路径、取色和定时轮换。插件不写配置，不启动独立进程；新增概览模糊的范围与验证状态见[概览背景模糊](#概览背景模糊)。

## 验证方式

- **离屏自动测试：** 在仓库根目录运行下列命令。使用 Qt 6 的 `qmltestrunner`，不连接 DMS、niri 或桌面 D-Bus。

  ```sh
  scratch=$(mktemp -d)
  env -i PATH="$PATH" HOME="$scratch" XDG_RUNTIME_DIR="$scratch" \
    GSETTINGS_BACKEND=memory QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    /usr/lib/qt6/bin/qmltestrunner -input "$PWD/tests"
  ```

- [列进度与来源测试](../../tests/tst_Parallax.qml)覆盖多屏预检、浮动焦点、空工作区、填充计算及来源限制；[离屏图片测试](../../tests/tst_WallpaperContent.qml)覆盖隐藏预解码、尺寸变化、快速切列、最新请求失败，以及概览模糊开关和模糊期间的切列、换图、尺寸变化。像素验证需支持着色器的图形后端，软件后端会明确跳过。另用 Quickshell 离屏虚拟屏确认了按输出创建和移除委托的行为，不涉及真实图层。
- **隔离桌面验收（未执行）：** 获批并通过[隔离门禁](../arch/01-dms-integration.md#阶段门禁与回滚)后，将 `NiriParallax/` 整个目录放入隔离会话的 `$XDG_CONFIG_HOME/dms/plugins/`（未设置时为 `~/.config/dms/plugins/`）。先记录原壁纸输出设置，启用 **Niri Parallax**，保持原生绘制并等待全屏预检通过；再手动开启 `Use external manager`，运行 [PRD 验收矩阵](../prd/01-wallpaper-parallax.md#整体验收)。

## 概览背景模糊

**日期：** 2026-11-27 · **状态：** 仓库实现与逻辑、像素验证完成，尚未安装到现用 DMS，未做桌面验收。

- **目标与修改范围：** [后台入口](../../NiriParallax/ParallaxDaemon.qml)读取 DMS 概览状态和现有模糊设置，接管后加载 DMS 自带的 `BlurredWallpaperBackground`；[图片组件](../../NiriParallax/WallpaperContent.qml)对当前视差取景启用 `MultiEffect`。测试增加模糊生命周期、失败保留、尺寸与切列回归及双色图片像素检查；同步更新 PRD、接入方案与 README。
- **核心实现：** 主壁纸沿用 DMS 参数 `blur: 0.8`、`blurMax: 75`、`autoPaddingEnabled: false`，仅在实际绘制、进入概览、模糊设置开启且已有图片时分配效果，退出后释放。独立背板直接复用 DMS 组件及 `dms:blurwallpaper` 规则，不复制上游源码，不新增监听、进程或 niri 配置。
- **影响范围与取舍：** 每屏仍只解码一套插件主壁纸，当前取景和错误保留策略不变；背板额外加载 DMS 原有模糊资源，按 DMS 的取景和换图策略独立工作，不跟随活动列。依赖 `qs.Modules` 内部组件，需与 DMS `v2.1.0-323-g98a936dfa` 核对；升级后须重新验证。
- **阶段验收：** 先通过离屏逻辑、渲染与加载生命周期检查，再经单独授权执行隔离桌面验收，观察概览内外背景、设置开关、退出外部模式、按屏换图和缩放。现用桌面的启用另需授权。
- **本轮验证：** Qt `6.12.1` 软件离屏测试 `37` 项通过、`0` 失败、`1` 项像素检查按后端能力跳过；独立 Xvfb 显示服务器配合 Mesa llvmpipe OpenGL 运行同一套测试，`38` 项通过、`0` 失败、`0` 跳过，实际验证双色边缘模糊及退出后的逐像素恢复。`qmllint` 通过图片组件与测试检查；`git diff --check` 通过。Xvfb 仅解包到 `/tmp` 并在测试后停止，没有安装系统包或连接现用桌面。该环境不验证 DMS/niri 接入及真实显卡性能。
- **背板加载检查：** 另在 Qt `6.12.1` 离屏测试中用非可视 `QtObject` 模拟背板根对象，`4` 项通过，确认 `Loader` 在接管后创建、退出外部模式或离开 niri 后销毁，输出列表变化更新模型且不重复创建。后台入口使用模拟 DMS 模块通过 `qmllint`，屏蔽既有 Quickshell `PanelWindow` 动态类型的不可创建误报。此项验证 Loader 机制与静态绑定，不代表 DMS 真实组件已运行验收。
- **已知限制：** 背板要求 niri 已加载 DMS 的 `place-within-backdrop` 规则，本轮只读核验，不修改规则；DMS 内部组件的实际运行、多屏、真实显卡表现及静止时的重绘情况须在隔离桌面验证。

## 已知限制

- 版本基线见[接入方案](../arch/01-dms-integration.md#现状与证据)，当前没有跨版本兼容承诺。真实图层、输入穿透、热插拔、取色、两种定时轮换和回退仍须在隔离桌面验证。
- 本机 Quickshell 离屏启动时报告编译用 Qt `6.12.0` 与当前 Qt `6.12.1` 不一致；隔离桌面验收前应先确认使用版本匹配的构建。轮换目录应只放支持的静态图片，因为 DMS 也可能选到视频。
- 若开启外部模式后出现不支持的壁纸、某屏没有可用旧图，或 Quickshell 报告背景层被关闭，插件会提示，但**不会替用户恢复 DMS 设置**。按[回退步骤](../arch/01-dms-integration.md#回退步骤)先恢复原生绘制，再停用插件。
