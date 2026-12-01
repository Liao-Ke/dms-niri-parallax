# GitHub 仓库整理

**日期：** 2026-12-01

## 目标与范围

将开发阶段的本地项目整理为便于公开阅读、贡献和复现测试的 GitHub 仓库。原仓库已有插件、测试、补丁及验收文档，但根目录缺少忽略规则、许可证和贡献入口，README 侧重本机安装过程。

本次只调整仓库元数据、文档和 CI，不修改插件行为，不安装或替换现用 DMS / niri。

## 核心改动

- README 说明功能、已验证环境、安装和恢复顺序；历史部署细节继续由功能记录承载。
- 增加 MIT 许可证；niri 补丁沿用既有 `GPL-3.0-or-later` 声明并附上游 GPL 全文，分别说明适用范围。
- 增加贡献指南、问题与功能表单、PR 模板、变更摘要和补丁目录说明，不编造仓库地址、维护者联系方式或发布状态。
- 增加 `.gitignore`、`.editorconfig`，统一文本换行约定。本机 `.local-build/` 包含构建缓存、截图和恢复资料，忽略而不删除；保留 `docs/features/evidence/` 的已整理摘要与日志。
- `tests/README.md` 统一当前测试入口，原功能记录改为链接该入口，资源报告中的本机构建链接改为仓库补丁和固定上游源码；不删除历史验收数据。
- GitHub Actions 在 Arch Linux 容器运行已有 QML、软件解码与私有 Xvfb 视频图形检查，固定 checkout action 的提交并只授予仓库读取权限。

## 影响与取舍

使用者可从根目录找到安装、限制、测试与贡献入口；原创插件和 niri 补丁的许可边界明确。本机恢复资料保留，避免整理文件导致失去回退依据。

CI 使用 Arch Linux 滚动包，后续 Qt / FFmpeg 升级可能影响测试结果；没有把当前版本的检查结果写成长期兼容保证。GitHub 托管运行结果以对应提交的 Actions 记录为准。

## 验证

| 本轮实际检查 | 结果 |
| --- | --- |
| Qt `6.12.1` 软件离屏 QML 回归 | `371` 通过、`0` 失败、`1` 跳过；跳过软件场景图不支持的模糊像素检查。 |
| 合成视频实际软件解码 | `10` 通过、`0` 失败、`1` 跳过；视频像素由下一组验证。 |
| 私有 Xvfb / Mesa 视频图形检查 | `11` 通过、`0` 失败、`0` 跳过，使用已有的临时 Xvfb 二进制，没有安装系统包。 |
| `actionlint 1.7.12`、YAML 解析与表单字段检查 | 通过；工作流内 shell 片段通过 `bash -n`。 |
| 文档链接、JSON、忽略规则与空白检查 | 通过；原有验收日志仍保留，GPL 文本与固定上游逐字节一致。 |

测试日志保存在本机 `/tmp/parallax-repository-qml-20261201.txt`、`/tmp/parallax-repository-video-20261201.txt` 与 `/tmp/parallax-repository-video-graphics-20261201.txt`，图形证据位于 `/tmp/parallax-repository-video-graphics-20261201/`；它们不随仓库分发。以上套件计数包含初始化／清理且存在覆盖重叠，不合并为独立场景总数。

上述表格记录本机验证结果；后续 GitHub 托管结果与本机结果分开记录。

## GitHub 建仓与首次运行

2026-12-01 用户授权建仓并推送，已创建公开仓库 [Liao-Ke/dms-niri-parallax](https://github.com/Liao-Ke/dms-niri-parallax)，默认分支为 `main`。HTTPS 授权缺少 `workflow` 范围，GitHub 拒绝包含工作流的首次推送；改用已验证的现有 SSH 授权后成功，`origin` 使用 SSH 并跟踪 `origin/main`，没有增加令牌权限。

[首次 Actions](https://github.com/Liao-Ke/dms-niri-parallax/actions/runs/46638468072)已成功安装依赖、检出提交和解析插件 JSON，但 Git 空白检查报 `Not a git repository`、退出 `129`，后续测试未执行。日志确认并非 ZIP 检出或目录变化；checkout 只在自身临时配置中添加安全目录，容器后续步骤因目录归属检查无法识别仓库。

使用 `GIT_TEST_ASSUME_DIFFERENT_OWNER=1` 并清空当前命令的安全目录设置，本地复现同样的 `129`；仅为该命令添加 `-c safe.directory="$PWD"` 后通过。因此只修改工作流这条检查，不关闭全局归属校验、不修改插件或跳过测试。修复后的托管验证以 [Tests 运行记录](https://github.com/Liao-Ke/dms-niri-parallax/actions/workflows/tests.yml)中对应提交的结果为准。

## 已知限制

本次不执行真实桌面验收、不发布 Release，也不清理 Git 历史。本机历史路径仍作为部署证据记录保留，不要求外部贡献者复现该目录布局。
