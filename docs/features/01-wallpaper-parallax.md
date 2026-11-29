# 首版：niri 壁纸视差

**日期：** 2026-11-27 · **关联需求：** [PRD](../prd/01-wallpaper-parallax.md)

## 目标与改动

- [插件清单](../../NiriParallax/plugin.json)注册普通后台插件，[后台入口](../../NiriParallax/ParallaxDaemon.qml)负责按屏预检查、控制背景层和提示故障。
- [视差计算](../../NiriParallax/Parallax.js)使用各输出活动工作区的平铺列；[图片组件](../../NiriParallax/WallpaperContent.qml)等比铺满屏幕、平滑切列，并在候选图解码失败时保留旧图。
- 继续由 DMS 决定壁纸路径、取色和定时轮换。插件不改壁纸配置，不启动独立进程；概览模糊的范围与验证状态见[概览背景模糊](#概览背景模糊)，后续新增的自有开关见[仅滚动时视差](02-scroll-only-parallax.md)。

## 验证方式

- **离屏自动测试：** 在仓库根目录运行下列命令。使用 Qt 6 的 `qmltestrunner`，不连接 DMS、niri 或桌面 D-Bus。

  ```sh
  scratch=$(mktemp -d)
  env -i PATH="$PATH" HOME="$scratch" XDG_RUNTIME_DIR="$scratch" \
    GSETTINGS_BACKEND=memory QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    /usr/lib/qt6/bin/qmltestrunner -input "$PWD/tests"
  ```

- [列进度与来源测试](../../tests/tst_Parallax.qml)覆盖多屏预检、浮动焦点、空工作区、填充计算及来源限制；[离屏图片测试](../../tests/tst_WallpaperContent.qml)覆盖隐藏预解码、尺寸变化、快速切列、最新请求失败，以及主壁纸无模糊效果层、双色边缘清晰和切列后的像素恢复。另用 Quickshell 离屏虚拟屏确认了按输出创建和移除委托的行为，不涉及真实图层。
- **隔离桌面验收：** 通过[隔离门禁](../arch/01-dms-integration.md#阶段门禁与回滚)后，将 `NiriParallax/` 整个目录放入隔离会话的 `$XDG_CONFIG_HOME/dms/plugins/`（未设置时为 `~/.config/dms/plugins/`）。先记录原壁纸输出设置，启用 **Niri Parallax**，保持原生绘制并等待全屏预检通过；再手动开启 `Use external manager`，运行 [PRD 验收矩阵](../prd/01-wallpaper-parallax.md#整体验收)。

## 隔离实测

2026-11-27：在独立命名空间内，以无显示器的 Weston 为父合成器运行嵌套 niri，使用私有 Wayland、niri、DMS 套接字和会话 D-Bus，不接触现用桌面。测试栈为 DMS `v2.1.0-323-g98a936dfa`、默认 UI 运行时 `dux-qt-base 0.4.73`（Qt `6.12.1`）、niri `26.04-shorin`（`c5c36de4`），单个 `1280 × 800` 输出 `winit`。

| 实测场景 | 结果 |
| --- | --- |
| 安装与接管 | DMS 成功加载后台插件；原生绘制期间预检不新增图层，`Fit` 被拒绝。`Fill` 通过后开启外部模式，插件背景层与原生壁纸不会同时保留。 |
| 视差与图层 | 截图采样确认切列改变取景、同列和浮动焦点保持取景。输出改为 `1.25` 倍缩放后，全景、普通图和竖图均铺到屏幕边缘。Wayland 记录确认输入区域为空、无键盘焦点、不占工作区空间，静止的两秒观测内未请求新帧。 |
| 换图与取色 | 全局和按屏选图均改变画面；文件缺失时保留上一张。开启 DMS 动态取色后，换图实际生成了不同配色。 |
| 定时轮换 | 全局按间隔轮换和按输出的每日指定时间轮换均观察到真实调度事件、路径更新和画面变化。全屏时原生与插件接管两种模式均跳过到期轮换，退出全屏后恢复。 |
| 回退 | 正常回退和停止 DMS 后离线回退均恢复了原生背景与原输出范围，保留已选壁纸和轮换设置。 |

**本机首版试用（概览模糊扩展前）：** 经确认切换为 `Fill` 后通过图片预检；开启外部模式后，niri 仅报告一层插件背景，没有原生壁纸或模糊背景。原填充方式和输出范围已备份，未在现用桌面演练回退。

## 概览背景模糊

**日期：** 2026-11-27 · **状态：** 已按用户澄清修正为仅模糊概览背板、主壁纸始终清晰，更新到现用 DMS 并通过单屏加载检查；用户视觉确认和整体验收仍待完成。

- **目标与修改范围：** [后台入口](../../NiriParallax/ParallaxDaemon.qml)仅在接管后加载 DMS 自带的 `BlurredWallpaperBackground`；[图片组件](../../NiriParallax/WallpaperContent.qml)保持原有清晰视差绘制。删除先前误加的概览状态绑定、`overviewBlur` 属性和 `MultiEffect`，替换对应测试，并同步 PRD、接入方案与 README。
- **核心实现：** 独立背板直接复用 DMS 组件及 `dms:blurwallpaper` 规则，不复制上游源码，不新增监听、进程或 niri 配置。主壁纸不读取概览状态或模糊设置，不分配模糊效果层；退出外部模式或离开 niri 后卸载背板。
- **影响范围与取舍：** 每屏主壁纸的取景和错误保留策略不变，也没有额外模糊渲染开销；背板加载 DMS 原有模糊资源，按 DMS 的取景和换图策略独立工作，不跟随活动列。优势是工作区壁纸保持清晰、背板复用原有行为；代价是依赖 `qs.Modules` 内部组件，DMS 升级后须重新验证。
- **阶段验收：** 用户已明确授权“安装到现用 DMS”，并澄清“只有概览的背景模糊，但壁纸不模糊”。仓库修正、回归测试和现用更新完成；用户视觉确认、退出外部模式、按屏换图及缩放仍不视为整体验收完成。
- **本轮验证：** 先增加“主壁纸无效果层”回归测试，在原实现上观察到 `layer.effect` 非空而失败；移除错误效果后，Qt `6.12.1` 软件离屏和独立 Xvfb/Mesa llvmpipe OpenGL 两套测试各 `34` 项通过、`0` 失败、`0` 跳过，验证双色边缘保持清晰、四角不透明和切列往返恢复像素。`qmllint` 通过图片组件、测试和模拟 DMS 模块下的后台入口检查；`git diff --check` 通过。图形测试使用独立临时环境，不验证真实显卡性能。
- **背板加载检查：** 另在 Qt `6.12.1` 离屏测试中用非可视 `QtObject` 模拟背板根对象，`4` 项通过，确认 `Loader` 在接管后创建、退出外部模式或离开 niri 后销毁，输出列表变化更新模型且不重复创建。后台入口使用模拟 DMS 模块通过 `qmllint`，屏蔽既有 Quickshell `PanelWindow` 动态类型的不可创建误报。此项验证 Loader 机制与静态绑定，不代表 DMS 真实组件已运行验收。
- **现用安装：** 两个修正后的 QML 文件已部署到 `/home/Lsk/.config/dms/plugins/NiriParallax/` 并核对 SHA-256；更新前的插件及设置备份位于 `/home/Lsk/.local/state/dms-niri-parallax-sharp-26xvyw51/`，最初安装前的清晰版本备份保留于 `/home/Lsk/.local/state/dms-niri-parallax-overview-pj6hvz8u/`。经 `dms restart` 完整重启清除 Qt 子组件缓存，并将先前误开启的 `blurWallpaperOnOverview` 恢复为安装前的 `false`；独立背板不依赖该开关。
- **现用检查：** IPC 返回插件 `loaded`、模糊设置 `false`；niri 在 `HDMI-A-1` 上同时报告 `dms-niri-parallax` 与 `dms:blurwallpaper`，均为无键盘焦点的背景层。新实例日志确认背板纹理已冻结，未见本插件加载错误。普通壁纸文件哈希与最初清晰版本一致；概览保持关闭，本次未再次打开现用概览或截图。
- **已知限制：** 背板要求 niri 已加载 DMS 的 `place-within-backdrop` 规则，本机已核实。DMS 内部组件已在现用单屏实例化；用户视觉确认、多屏、真实显卡性能及静止时重绘情况仍须进一步验证。更新引用组件的属性后，单独重载插件不保证刷新 Qt 子组件缓存，应完整重启 DMS。

## 已知限制

- 多屏独立切列与按屏轮换、热插拔、锁屏暂停，以及恢复原生转场、模糊和滚动的逐项验证仍待进行。单屏回退已观察到原生背景和桌面菜单入口图层回归，但未逐项操作原生效果。
- 当前没有跨版本兼容承诺。本次桌面实测未使用与系统 Qt 版本不匹配的上游 Quickshell 包。轮换目录应只放支持的静态图片，因为 DMS 也可能选到视频。
- 若开启外部模式后出现不支持的壁纸、某屏没有可用旧图，或 Quickshell 报告背景层被关闭，插件会提示，但**不会替用户恢复 DMS 设置**。按[回退步骤](../arch/01-dms-integration.md#回退步骤)先恢复原生绘制，再停用插件。
