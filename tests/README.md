# 测试

测试在仓库根目录运行。以下命令不安装插件、不修改 DMS / niri 配置、不连接现用桌面；真实桌面验收另见[阶段门禁](../docs/arch/01-dms-integration.md#阶段门禁与回滚)。

## 依赖

| 检查 | 所需工具 |
| --- | --- |
| QML 离屏回归 | Qt 6 的 `qmltestrunner`、Qt Quick、Qt Quick Effects 与 Qt Test QML 模块。 |
| 视频实际解码 | 上述 Qt 环境、Python 3、Qt Multimedia 的 FFmpeg 后端、FFmpeg，以及 H.264 / VP9 编码器。 |
| 视频软件图形检查 | 视频解码依赖，以及 Xvfb、Mesa llvmpipe、GLX / XCB 平台支持。 |

已记录的本地 Qt 基线为 `6.12.1`，不代表全部 Qt 6 版本均兼容。视频脚本使用 `/usr/lib/qt6/bin/qmltestrunner` 和 `/usr/bin/ffmpeg`，图形模式使用 Mesa 的 Linux 路径；这也是 CI 使用 Arch Linux 容器的原因。

Arch Linux 对应包为 `qt6-declarative`、`qt6-multimedia`、`qt6-multimedia-ffmpeg`、`python`、`ffmpeg`；图形检查另需 `mesa`、`xorg-server-xvfb`、`xcb-util-cursor` 和 `libxkbcommon-x11`。这些是依赖说明，不要求升级或替换现用桌面运行时。

## QML 离屏回归

在独立 shell 中执行，退出时删除本次创建的临时目录：

```sh
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
env -i PATH="/usr/bin:/bin" LANG=C.UTF-8 \
  HOME="$scratch" XDG_RUNTIME_DIR="$scratch" \
  XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=$scratch/no-session-bus" \
  DBUS_SYSTEM_BUS_ADDRESS="unix:path=$scratch/no-system-bus" \
  WAYLAND_DISPLAY="$scratch/no-wayland" NIRI_SOCKET="$scratch/no-niri" \
  GSETTINGS_BACKEND=memory QT_QPA_PLATFORM=offscreen \
  QT_QUICK_BACKEND=software QML_XHR_ALLOW_FILE_READ=1 \
  /usr/lib/qt6/bin/qmltestrunner -input "$PWD/tests"
```

覆盖视差计算、工作区和滚动门禁、概览变换、设置同步、图片加载与视频媒体状态。DMS 服务和图层外壳使用测试替身；不需要运行 DMS、niri 或 Quickshell 会话。

软件场景图无法执行的模糊像素检查会明确跳过。应同时检查退出码和 Qt Test 的失败、跳过计数；初始化与清理也计入总数，不要把套件计数解释为全部独立功能场景。

## 视频实际解码

```sh
python3 tests/run-video-tests.py
```

脚本生成带声音的合成 H.264/MP4、VP9/WebM 及错误输入，在私有目录、清空继承环境后运行，强制软件解码，不读取用户视频。检查首帧、静音、循环、暂停恢复、错误与资源卸载。软件场景图下的视频像素检查会跳过。

## 视频软件图形检查

```sh
python3 tests/run-video-tests.py --graphics \
  --evidence-dir .local-build/video-runtime-check
```

脚本自动查找 `Xvfb`，也可用 `--xvfb /absolute/path/to/Xvfb` 指定。它创建私有显示服务器，使用 Mesa llvmpipe；检查真实视频像素、封面与概览模糊，不连接现用 X11 / Wayland。

截图写入指定证据目录；默认日志为 `/tmp/parallax-video-runtime.txt`，可用环境变量 `PARALLAX_VIDEO_TEST_LOG` 指定不同文件。多个视频测试进程应各自指定日志路径。未设置 `--evidence-dir` 时，临时截图随测试目录清理。

## CI 与验证边界

[GitHub Actions](../.github/workflows/tests.yml)在 Arch Linux 容器内依次运行以上三组检查。容器使用滚动发行版包，Qt 或 FFmpeg 升级后需重新确认结果；CI 输出记录包版本。

上述测试不证明真实 DMS 内部模块兼容、niri 补丁可应用，也不覆盖物理多屏热插拔、GPU 硬解、显存和功耗。需要真实桌面验收时，按项目阶段门禁单独取得授权并准备隔离、恢复路径，明确记录已执行与未覆盖项。
