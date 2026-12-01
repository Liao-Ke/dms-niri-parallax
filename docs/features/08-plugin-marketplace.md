# DMS 插件市场提交

**日期：** 2026-12-01 · **状态：** 注册变更已推送到 fork，官方两项校验及插件 CI 均通过；等待用户本人撰写 PR 说明，尚未提交 PR 或上架。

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
| compositor / 发行版 | `["niri"]` / `["arch"]`；只声明已经记录的环境，不承诺其他发行版。 |
| 外部依赖 | `[]`；基础功能复用 DMS / Quickshell 运行时，视频模块要求及可选 niri 补丁继续由 README 说明。 |
| 截图 | `assets/preview.png`，来源为已有隔离验收的 `07-workspace-mode.png`，原样复制，SHA-256 为 `c0e37db11a114ceb15614dedda90edbc06c108dfb3f127119d6681e7b7db71cc`。 |

截图使用合成网格壁纸和测试窗口，展示工作区独立取景、活动窗口列及概览背板；没有采集现用个人桌面。截图的合成壁纸仅供验证，未纳入插件壁纸资源。

## 重复性核对

截至本次获取的注册表，插件 ID 与名称均未被使用；关键词检索只发现 Depthscape 的另一类视差描述。另核对 Wallpaper by Workspace、Depthscape 和 Xray Wallpaper 的注册信息及 README：分别侧重按工作区选图、深度／空间效果及指针透视，本项目侧重跟随活动窗口列的取景与视频共享。该结论基于注册信息和公开文档，不代表审计这些项目的完整源码。

## 验证与上架门禁

提交前执行官方 `python3 .github/generate.py --validate` 和 `python3 .github/validate_links.py`；链接验证仅选择本次新增 JSON，避免将其他插件的历史状态当成本次问题。

官方 `generate.py --validate` 已通过，未出现重复 ID / 名称或缺失字段。公开截图通过 PNG 格式、`1280 × 800` 尺寸、源文件 SHA-256 一致性检查；注册 ID、名称、能力及子目录与本地插件清单一致。

截图推送后执行 `CHANGED_PLUGINS=plugins/liao-ke-niri-parallax.json python3 .github/validate_links.py`，本次新增条目全部通过：公开截图、仓库、子目录和远端清单 ID / 名称匹配有效。[插件 CI](https://github.com/Liao-Ke/dms-niri-parallax/actions/runs/46641321531)亦通过，不能据此扩大原有硬件与多屏验收范围。

## 可审查变更

已创建 [Liao-Ke/dux-plugin-registry](https://github.com/Liao-Ke/dux-plugin-registry) fork，并在其 `master` 提交 `3598ec9`。与上游相比仅新增一个 `plugins/liao-ke-niri-parallax.json`，不修改注册表的其他文件。差异见[提交对比](https://github.com/duxlabs-dev/dux-plugin-registry/compare/master...Liao-Ke:master)。

## 提交约束

上游 [CONTRIBUTING.md](https://github.com/duxlabs-dev/dux-plugin-registry/blob/master/CONTRIBUTING.md#generative-ai)允许 AI 协助实现代码，但明确要求 PR 说明、Issue 和评论由提交者本人撰写，并披露实质代码的 AI 参与情况。因此先准备可审查的注册变更与验证结果，PR 正文由用户本人提供后原文提交；不代写或改写，也不把待审核写成已上架。
