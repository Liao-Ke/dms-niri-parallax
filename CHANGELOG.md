# 变更记录

版本号对应插件清单与功能记录，不表示已发布 GitHub Release，也不代表已完成所有硬件和多屏验收。

## Unreleased

- 整理面向使用者的 README、测试说明与补丁入口，补齐许可证、贡献指南、Issue / PR 模板和 GitHub Actions。
- 排除本机缓存、恢复资料、开发工具状态和临时文件，保留公开验收摘要。详见[仓库整理记录](docs/features/07-repository-maintenance.md)。
- 补充真实隔离验收截图，准备提交 DMS 插件市场注册；上架状态以官方注册表合并结果为准。详见[市场提交记录](docs/features/08-plugin-marketplace.md)。

## 0.6.0

- 支持每屏共享的静音视频壁纸、封面回退、暂停恢复及 DMS 轮换；静态图仍支持工作区独立取景。
- [实现与验证](docs/features/06-video-wallpaper.md)。

## 0.5.0

- 增加默认关闭的“概览时主壁纸模糊”，与概览背板独立控制。
- [实现与验证](docs/features/05-overview-wallpaper-blur.md)。

## 0.4.0

- 增加概览背景横向、纵向视差及仅概览时更新选项。
- [实现与验证](docs/features/04-overview-parallax.md)。

## 早期功能

- [基础壁纸视差、概览模糊与启动恢复](docs/features/01-wallpaper-parallax.md)。
- [仅屏幕滚动时视差](docs/features/02-scroll-only-parallax.md)。
- [工作区独立背景与资源释放](docs/features/03-current-workspace-parallax.md)。
