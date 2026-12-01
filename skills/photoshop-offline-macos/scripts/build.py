#!/usr/bin/env python3
"""在用户选择的位置生成本机专用的 macOS 离线启动器。"""
import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

ASSETS = Path(__file__).resolve().parent.parent / "assets"
APP_NAME = "Photoshop 离线启动.app"
BUNDLE_ID = "local.codex.photoshop-offline"
TYPES = ["com.adobe.photoshop-image", "com.adobe.photoshop-large-image"]


def build(target, output):
    if sys.platform != "darwin":
        raise ValueError("需要在 macOS 上构建。")
    target = target.expanduser().resolve(strict=True)
    with (target / "Contents/Info.plist").open("rb") as file:
        info = plistlib.load(file)
    if info.get("CFBundleIdentifier", "").lower() != "com.adobe.photoshop":
        raise ValueError("请选择正式版 Adobe Photoshop.app。")
    name = info["CFBundleExecutable"]
    if not name or Path(name).name != name:
        raise ValueError("Photoshop 的可执行文件名无效。")
    executable = (target / "Contents/MacOS" / name).resolve(strict=True)
    if target not in executable.parents or not os.access(executable, os.X_OK):
        raise ValueError("无法使用此 Photoshop 可执行文件。")
    parent = output.expanduser().resolve()
    app = parent / APP_NAME
    if os.path.lexists(app):
        raise ValueError(f"目标已存在：{app}。请先移走旧启动器，或换一个输出目录。")
    subprocess.run(["/usr/bin/sandbox-exec", "-f", str(ASSETS / "offline.sb"), "/usr/bin/true"], check=True)
    parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="ps-offline-build-") as stage:
        bundle = Path(stage) / APP_NAME
        contents = bundle / "Contents"
        (contents / "MacOS").mkdir(parents=True)
        (contents / "Resources").mkdir()
        shutil.copyfile(ASSETS / "offline.sb", contents / "Resources/offline.sb")
        meta = dict(CFBundleIdentifier=BUNDLE_ID, CFBundleName=APP_NAME[:-4],
                    CFBundleExecutable="OfflineLauncher", CFBundlePackageType="APPL",
                    CFBundleVersion="1", CFBundleShortVersionString="1.0", LSUIElement=True,
                    OfflineTargetExecutable=str(executable),
                    CFBundleDocumentTypes=[dict(CFBundleTypeRole="Editor", LSHandlerRank="Alternate",
                                                LSItemContentTypes=[uti], CFBundleTypeName=label)
                                           for uti, label in zip(TYPES, ["Photoshop 文档", "Photoshop 大型文档"])])
        with (contents / "Info.plist").open("wb") as file:
            plistlib.dump(meta, file)
        subprocess.run(["/usr/bin/xcrun", "clang", "-fobjc-arc", "-Wall", "-Wextra",
                        "-Wno-deprecated-declarations", str(ASSETS / "Launcher.m"), "-framework", "Cocoa",
                        "-framework", "Carbon", "-o", str(contents / "MacOS/OfflineLauncher")], check=True)
        subprocess.run(["/usr/bin/codesign", "-s", "-", str(bundle)], check=True)
        subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(bundle)], check=True)
        with tempfile.TemporaryDirectory(dir=parent, prefix=".ps-offline-install-") as install:
            staged = Path(install) / APP_NAME
            shutil.copytree(bundle, staged, copy_function=shutil.copy)
            subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(staged)], check=True)
            staged.rename(app)
    print(app)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--photoshop", required=True, type=Path, help="本机 Photoshop.app 的路径")
    parser.add_argument("--output-dir", default=Path("~/Applications"), type=Path, help="安装目录")
    args = parser.parse_args()
    try:
        build(args.photoshop, args.output_dir)
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
