# DMS 插件市场提交

**日期：** 2026-12-01 · **状态：** 注册 PR 已提交，机器人复审为“ready”、检查全部通过；等待上游维护者审核合并，尚未上架。

## 目标与范围

用户已授权将公开仓库提交到 DMS 插件市场。市场以 [duxlabs-dev/dux-plugin-registry](https://github.com/duxlabs-dev/dux-plugin-registry) 为注册来源，通过 PR 审核；仅推送插件仓库不会自动上架。

本次补充公开截图、准备注册 JSON，并核对官方校验脚本。不安装插件、不修改现用 DMS / niri，也不把本次工作视为新一轮桌面验收。

## 注册信息

| 字段 | 取值与依据 |
| --- | --- |
| 文件名 | `plugins/liao-ke-niri-parallax.json`，遵循小写用户名与插件名约定。 |
| ID / 名称 | `niriParallax` / `Niri Parallax`，与插件清单完全一致。 |
| 仓库 / 子目录 | `https://github.com/Liao-Ke/dms-niri-parallax` / `NiriParallax`。DMS 安装器支持仓库子目录，无需移动插件源码。 |
| 分类 / 能力 | `appearance` / `["wallpaper"]`。 |
| compositor / 发行版 | `["niri"]` / `["any"]`；插件本身没有发行版专属代码或命令，实测环境仍是 Arch。 |
| 外部依赖 | `[]`；基础功能复用 DMS / Quickshell 运行时，视频模块要求及可选 niri 补丁继续由 README 说明。 |
| 截图 | `assets/preview.png`，来源为已有隔离验收的 `07-workspace-mode.png`，原样复制，SHA-256 为 `c0e37db11a114ceb15614dedda90edbc06c108dfb3f127119d6681e7b7db71cc`。 |

截图使用合成网格壁纸和测试窗口，展示工作区独立取景、活动窗口列及概览背板；没有采集现用个人桌面。截图的合成壁纸仅供验证，未纳入插件壁纸资源。

注册条目要求 DMS `>=2.1.0`：视频链路依赖的 `VideoWallpaperService` 在 `v2.0.0` 不存在，`v2.1.0` 已提供；设置页使用的 `qs.DCommon.Widgets` 也由该版本提供。条目描述明确“仅滚动时视差”和“工作区独立取景”需要本仓库的 niri 补丁，避免把可选能力误写成基础 niri 能力。

## 重复性核对

截至本次获取的注册表，插件 ID 与名称均未被使用；关键词检索只发现 Depthscape 的另一类视差描述。另核对 Wallpaper by Workspace、Depthscape 和 Xray Wallpaper 的注册信息及 README：分别侧重按工作区选图、深度／空间效果及指针透视，本项目侧重跟随活动窗口列的取景与视频共享。该结论基于注册信息和公开文档，不代表审计这些项目的完整源码。

## 验证与上架门禁

提交前执行官方 `python3 .github/generate.py --validate` 和 `python3 .github/validate_links.py`；链接验证仅选择本次新增 JSON，避免将其他插件的历史状态当成本次问题。

官方 `generate.py --validate` 已通过，未出现重复 ID / 名称或缺失字段。公开截图通过 PNG 格式、`1280 × 800` 尺寸、源文件 SHA-256 一致性检查；注册 ID、名称、能力及子目录与本地插件清单一致。

截图推送后执行 `CHANGED_PLUGINS=plugins/liao-ke-niri-parallax.json python3 .github/validate_links.py`，本次新增条目全部通过：公开截图、仓库、子目录和远端清单 ID / 名称匹配有效。后续文档提交的[插件 CI](https://github.com/Liao-Ke/dms-niri-parallax/actions/runs/46648839142)亦通过，不能据此扩大原有硬件与多屏验收范围。

## 可审查变更

已创建 [Liao-Ke/dux-plugin-registry](https://github.com/Liao-Ke/dux-plugin-registry) fork，并在其 `master` 提交 `bc8c27b`。与上游相比仅新增一个 `plugins/liao-ke-niri-parallax.json`，不修改注册表的其他文件。差异见[提交对比](https://github.com/duxlabs-dev/dux-plugin-registry/compare/master...Liao-Ke:master)。

## 机器人首轮审核

[PR #1244](https://github.com/duxlabs-dev/dux-plugin-registry/pull/1244)收到自动审核意见：

- **必修：** 注册条目缺少 `requires_dms`，而插件使用 DMS 2.x 的 `ShellLayout.realScreens`、`VideoWallpaperService` 和 `qs.DCommon.Widgets`。已补为 `>=2.1.0`。
- **建议：** 描述未说明“仅滚动时视差”和按工作区取景依赖本仓库 niri 补丁。已在描述中注明。
- **建议：** `distro` 不应只写 `arch`，插件没有发行版专属代码。已改为 `any`。
- **未改建议：** 把 `WallpaperContent`／`OverviewTransform` 的 `350` 动画和 `0.8` 模糊常量改为 DMS `Theme` token。该改动会改变已验收的 0.6.0 插件行为，而且本轮没有重新做桌面验收；为避免把未验证代码带入市场，保留当前实现，后续单独做版本升级与验证。

修复推送后，机器人复审将结果改为 **ready**，确认所有 DMS API 存在、注册条目与代码一致、没有重复插件或恶意行为；后续多轮复审仍保持 **ready**，剩余项都是非阻塞建议：

- `350 ms` 动画和 `0.8`／`75` 模糊常量可以改用 DMS `Theme` 值，以跟随用户的动画与模糊设置。
- 概览来源覆盖依赖 `BlurredWallpaperBackground` 的私有子对象；DMS 重构后可能失效，需要跟踪上游或改为自有背板。
- 禁用开关的透明度仍写死为 `0.5`，可改用主题禁用态值。

中文界面、`Fill` 限制和“需要开启 Use external manager”已写入注册描述。上述主题／私有实现建议留待后续插件版本；当前版本保持用户已实际使用验收的状态。PR 目前显示 `BLOCKED`，等待维护者批准或合并；机器人评论不是人工批准。

## 提交约束

上游 [CONTRIBUTING.md](https://github.com/duxlabs-dev/dux-plugin-registry/blob/master/CONTRIBUTING.md#generative-ai)允许 AI 协助实现代码，但明确要求 PR 说明、Issue 和评论由提交者本人撰写，并披露实质代码的 AI 参与情况。因此先准备可审查的注册变更与验证结果，PR 正文由用户本人提供后原文提交；不代写或改写，也不把待审核写成已上架。
