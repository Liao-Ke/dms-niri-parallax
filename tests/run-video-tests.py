from pathlib import Path
import argparse
import os
import selectors
import shutil
import subprocess
import sys
import tempfile


REPO = Path(__file__).resolve().parent.parent


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--graphics", action="store_true")
    parser.add_argument("--xvfb", default=shutil.which("Xvfb"))
    parser.add_argument("--evidence-dir", type=Path)
    arguments, qml_arguments = parser.parse_known_args()
    if arguments.graphics and not arguments.xvfb:
        parser.error("--graphics requires Xvfb or --xvfb /absolute/path")
    with tempfile.TemporaryDirectory(prefix="parallax-video-runtime-") as directory:
        scratch = Path(directory)
        runtime = scratch / "runtime"
        runtime.mkdir(mode=0o700)
        environment = {
            "PATH": "/usr/bin:/bin",
            "LANG": "C.UTF-8",
            "HOME": str(scratch),
            "XDG_RUNTIME_DIR": str(runtime),
            "XDG_CONFIG_HOME": str(scratch / "config"),
            "XDG_CACHE_HOME": str(scratch / "cache"),
            "DBUS_SESSION_BUS_ADDRESS": "unix:path=" + str(runtime / "no-session"),
            "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=" + str(runtime / "no-system"),
            "WAYLAND_DISPLAY": str(runtime / "no-wayland"),
            "NIRI_SOCKET": str(runtime / "no-niri"),
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "software",
            "QT_MEDIA_BACKEND": "ffmpeg",
            "QT_FFMPEG_DECODING_HW_DEVICE_TYPES": ",",
            "GSETTINGS_BACKEND": "memory",
            "QML_XHR_ALLOW_FILE_READ": "1",
        }
        for suffix, codec in (("mp4", "libx264"), ("webm", "libvpx-vp9")):
            subprocess.run(
                [
                    "/usr/bin/ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi",
                    "-i", "testsrc2=size=320x180:rate=15", "-f", "lavfi",
                    "-i", "sine=frequency=440:sample_rate=48000",
                    "-t", "2", "-c:v", codec, "-pix_fmt", "yuv420p",
                    "-c:a", "aac" if suffix == "mp4" else "libopus",
                    str(scratch / ("sample." + suffix)),
                ],
                env=environment,
                check=True,
                timeout=20,
            )
        subprocess.run(
            [
                "/usr/bin/ffmpeg", "-nostdin", "-v", "error",
                "-i", str(scratch / "sample.mp4"), "-vn", "-c:a", "copy",
                str(scratch / "audio-only.mp4"),
            ],
            env=environment,
            check=True,
            timeout=10,
        )
        subprocess.run(
            [
                "/usr/bin/ffmpeg", "-nostdin", "-v", "error",
                "-i", str(scratch / "sample.mp4"), "-frames:v", "1",
                str(scratch / "poster.png"),
            ],
            env=environment,
            check=True,
            timeout=10,
        )
        template = (REPO / "tests/tst_VideoRuntime.qml.in").read_text()
        evidence = arguments.evidence_dir.resolve() if arguments.evidence_dir else scratch
        evidence.mkdir(parents=True, exist_ok=True)
        source = template.replace("@PLUGIN_URL@", (REPO / "NiriParallax").as_uri())
        source = source.replace("@EVIDENCE_DIR@", evidence.as_posix())
        target = scratch / "tst_VideoRuntime.qml"
        target.write_text(source)
        log_path = Path(os.environ.get("PARALLAX_VIDEO_TEST_LOG", "/tmp/parallax-video-runtime.txt"))
        server = None
        try:
            if arguments.graphics:
                environment.pop("QT_QUICK_BACKEND")
                environment.update({
                    "QT_QPA_PLATFORM": "xcb",
                    "QT_XCB_GL_INTEGRATION": "xcb_glx",
                    "QSG_RHI_BACKEND": "opengl",
                    "LIBGL_ALWAYS_SOFTWARE": "1",
                    "GALLIUM_DRIVER": "llvmpipe",
                    "__EGL_VENDOR_LIBRARY_FILENAMES": "/usr/share/glvnd/egl_vendor.d/50_mesa.json",
                    "__GLX_VENDOR_LIBRARY_NAME": "mesa",
                })
                server = subprocess.Popen(
                    [arguments.xvfb, "-displayfd", "1", "-screen", "0", "1280x960x24",
                     "-nolisten", "tcp", "-noreset"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    env=environment,
                )
                with selectors.DefaultSelector() as ready:
                    ready.register(server.stdout, selectors.EVENT_READ)
                    if not ready.select(timeout=10):
                        raise RuntimeError("私有 Xvfb 未就绪")
                display = server.stdout.readline().decode().strip()
                if not display.isdigit():
                    raise RuntimeError("私有 Xvfb 没有返回显示编号")
                environment["DISPLAY"] = ":" + display
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(target), *qml_arguments],
                env=environment,
                cwd=REPO,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=55,
            )
        finally:
            if server is not None:
                server.terminate()
                try:
                    server.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()
        log_path.write_text(result.stdout)
        print(result.stdout, end="")
        print("运行时日志：" + str(log_path))
        return result.returncode


if __name__ == "__main__":
    sys.exit(main())
