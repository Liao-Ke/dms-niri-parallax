# 项目索引

面向 niri 上的 DMS，普通后台插件自绘活动列视差。`0.6.0` 视频壁纸已通过 43 项单屏隔离验收并安装；DMS 重启加载与原设置核验通过，现用静态壁纸保持不变，物理多屏和硬件性能等整体验收未完成。

| 当前要做的事 | 优先查看 |
| --- | --- |
| 安装、贡献、测试或整理公开仓库 | [README](../../README.md) · [贡献指南](../../CONTRIBUTING.md) · [测试说明](../../tests/README.md) · [整理记录](../features/07-repository-maintenance.md) |
| 发布到 DMS 插件市场、核对注册元数据 | [市场提交记录](../features/08-plugin-marketplace.md) |
| 核对功能边界或用户验收 | [PRD](../prd/01-wallpaper-parallax.md) |
| 动态视频、每屏共享和当前验收边界 | [视频 PRD](../prd/03-video-wallpaper.md) · [43 项隔离验收及现用安装/回退](../features/06-video-wallpaper.md)（已实装，视频不支持工作区独立取景；现用视频视觉及硬件资源待确认） |
| 定位插件入口、实测结果与试用说明 | [功能记录](../features/01-wallpaper-parallax.md) · [插件清单](../../NiriParallax/plugin.json) |
| 启动后纯色、重新选图才恢复 | [缩放重载根因、验证与现用安装](../features/01-wallpaper-parallax.md#启动时沿用原壁纸)（已实装并通过视觉确认） |
| 概览背景模糊及默认开启的配置开关 | [修正、48 项隔离验收及现用安装](../features/01-wallpaper-parallax.md#概览模糊开关) · [验收标准](../prd/01-wallpaper-parallax.md#整体验收) · [主壁纸与背板接入](../arch/01-dms-integration.md#架构与职责)（关闭仍显示同图清晰背景；已实装，现用清晰／模糊截图及重启恢复检查通过，最终保持开启） |
| 概览背景双向视差与仅概览时更新 | [四个开关及验收门禁](../prd/02-overview-parallax.md) · [实现、54 项隔离验收和现用安装](../features/04-overview-parallax.md)（`0.4.0` 已安装；总开关默认关闭，双向可选，仅概览时更新默认开启；原设置保持） |
| 概览时主壁纸模糊、默认关闭且与背板独立 | [开关、42 项隔离验收及现用安装/回退](../features/05-overview-wallpaper-blur.md)（`0.5.0` 已实装，DMS 重启后加载和原设置恢复核验通过，新开关保持关闭） |
| 仅屏幕滚动时视差、默认关闭的开关及 niri 补丁 | [滚动门禁](../features/02-scroll-only-parallax.md) · [首轮验收与安装](../features/02-scroll-only-parallax.md#验收与安装) · [现用核验](../features/02-scroll-only-parallax.md#重启后恢复设置)（插件与系统补丁均已启用） |
| 重启后“仅屏幕滚动时视差”失效，重新开关才恢复 | [设置加载顺序、修复与验证](../features/02-scroll-only-parallax.md#重启后恢复设置)（现用修复已安装，电脑重启验收待用户确认） |
| 仅当前工作区视差、默认共享及关闭时释放资源 | [工作区背景与阶段门禁](../features/03-current-workspace-parallax.md) · [32 项隔离验收](../features/03-current-workspace-parallax.md#隔离验收与安装产物) · [资源占用测试](../features/03-current-workspace-parallax-resource-test.md) · [部署状态](../features/03-current-workspace-parallax.md#现用部署状态)（客户端内存已测；硬件显存待测；2026-12-01 已核验现用 niri `1.2` 和工作区独立模式生效） |
| 定位接入取舍与版本证据 | [接入方案](../arch/01-dms-integration.md) |
| 继续隔离验证或恢复原生壁纸 | [阶段门禁](../arch/01-dms-integration.md#阶段门禁与回滚) · [回退步骤](../arch/01-dms-integration.md#回退步骤) |
| 确认本轮授权和工程边界 | [项目规则](../../AGENTS.md) |
