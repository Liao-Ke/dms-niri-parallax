# niri 可选补丁

基础图片和视频视差不需要这些补丁。只有以下两个可选设置依赖新增的 niri IPC / 图层能力：

| 补丁 | 提供的能力 | 已验证基线 |
| --- | --- | --- |
| [scrolling-view](niri-c5c36de4-scrolling-view.patch) | `layout.scrolling_view`，用于“仅屏幕滚动时视差”。 | `SHORiN-KiWATA/niri c5c36de4`；后续组合验证也使用了 `4109fc7c`。 |
| [workspace-background](niri-4109fc7c-workspace-background.patch) | `background_namespace` 及工作区专属背景层，用于“仅当前工作区视差”。 | `SHORiN-KiWATA/niri 4109fc7cdade18ce9d066fdca80e9e76a6948e83`，已应用 scrolling-view 补丁。 |

补丁不能直接安装到 DMS，也不承诺适用于其他 niri 分支、提交或发行包。

## 检查与应用

只在独立、干净的 niri 源码副本中操作，先确认提交基线，保留原二进制和配置的恢复路径。使用 `4109fc7c` 组合时先检查、应用 scrolling-view，再检查、应用 workspace-background；不要重复应用已有补丁。

在该 niri 源码目录中运行，路径替换为本仓库的绝对位置：

```sh
git apply --check /path/to/dms-niri-parallax/patches/niri-c5c36de4-scrolling-view.patch
git apply /path/to/dms-niri-parallax/patches/niri-c5c36de4-scrolling-view.patch
git apply --check /path/to/dms-niri-parallax/patches/niri-4109fc7c-workspace-background.patch
git apply /path/to/dms-niri-parallax/patches/niri-4109fc7c-workspace-background.patch
```

任一检查失败就停止，不强行套用或忽略冲突。应用成功仍需编译、相关单元测试和隔离桌面验收；这里不执行安装或替换正在运行的 compositor。

实现、验证和回退记录分别见[滚动门禁](../docs/features/02-scroll-only-parallax.md)与[工作区背景](../docs/features/03-current-workspace-parallax.md)。

## 许可证

这些补丁包含 niri 源码上下文，沿用上游 `GPL-3.0-or-later`（GNU GPL 第 3 版或更高版本）；完整条款见 [LICENSE](LICENSE)。上游固定提交的许可声明见其 `Cargo.toml`，已有版权声明归原作者所有。

本目录的说明文档沿用仓库根目录 MIT 许可；`.patch` 文件适用本节的 GPL 许可。插件的 MIT 许可不改变补丁及 niri 的许可要求。
