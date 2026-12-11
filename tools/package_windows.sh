#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/antigravity/iron-bastion-godot"
GODOT="/home/antigravity/tools/godot4/godot"
OUT_DIR="$PROJECT_DIR/build/windows"
ZIP_PATH="$PROJECT_DIR/build/IronBastion3D-Windows-v1.0.zip"

echo "=== 1. Exporting Standalone Windows x86_64 Release ==="
rm -rf "$OUT_DIR" "$ZIP_PATH"
mkdir -p "$OUT_DIR"

"$GODOT" --headless --path "$PROJECT_DIR" --export-release "Windows Desktop" "$OUT_DIR/IronBastion3D.exe"

echo "=== 2. Verifying Exported PE32+ Windows Binary & PCK ==="
ls -lh "$OUT_DIR"
file "$OUT_DIR/IronBastion3D.exe"
test -s "$OUT_DIR/IronBastion3D.exe"
test -s "$OUT_DIR/IronBastion3D.pck"

echo "=== 3. Adding 960 Safe-Mode OpenGL3 Launcher & Chinese README ==="
python3 - <<'PY'
import os

out_dir = "/home/antigravity/iron-bastion-godot/build/windows"

bat = (
    "@echo off\r\n"
    "chcp 65001 >nul\r\n"
    "echo Starting Iron Bastion 3D in OpenGL3 Safe Mode (for older GPU drivers)...\r\n"
    'start "" "%~dp0IronBastion3D.exe" --rendering-driver opengl3\r\n'
)
with open(os.path.join(out_dir, "Play_SafeMode_OpenGL.bat"), "wb") as f:
    f.write(bat.encode("utf-8"))

readme = (
    "============================================================\r\n"
    "      铁壁孤城 3D · 骑砍守城（Windows 原生桌面单机版 v1.0）\r\n"
    "============================================================\r\n\r\n"
    "【如何开始游戏】\r\n"
    "1. 请务必将整个压缩包【全部解压】到电脑硬盘后再运行，不要在压缩包内直接双击。\r\n"
    "2. 直接双击 IronBastion3D.exe 启动游戏（默认 Vulkan 电影级画质）。\r\n"
    "3. 如果你的电脑显卡驱动较老（例如旧版 GTX/RX 960 驱动）弹窗提示 Vulkan 不可用或黑屏：\r\n"
    "   直接双击同目录下的 Play_SafeMode_OpenGL.bat 即可完美运行！\r\n"
    "4. 进游戏后，点击左上角「✨ 电影画质(高)」可一键切换为「⚡ 960流畅模式」，帧率飙升。\r\n\r\n"
    "【核心按键】\r\n"
    "  按住左键 / 松手 ：第一人称拉满战弓（金色准星最精准）/ 放箭爆头\r\n"
    "  按住右键拖动    ：狙击拉近视角 / 环顾四周（拉弓时点右键取消收箭）\r\n"
    "  W / A / S / D   ：沿城墙女墙与双侧箭楼走动选点\r\n"
    "  1 / 2 / 3 / 4   ：切换 4 大机位（1拉弓 / 2梯口绞肉机 / 3箭楼侧射 / 4城下仰拍）\r\n"
    "  Q / E           ：发动军令「全军齐射」/「倾倒滚油」\r\n"
    "  H               ：一键开启/退出「纯净看戏模式」（隐藏所有UI，挂机摸鱼神器）\r\n"
    "  Space / F11     ：暂停战斗 / 切换全屏\r\n"
    "  ESC             ：解除锁鼠FPS模式\r\n\r\n"
    "祝领主大人死守孤城、万箭齐发、爆头解压！\r\n"
)
# UTF-8 with BOM so Windows Notepad renders Chinese cleanly on all Windows versions!
with open(os.path.join(out_dir, "开始游戏说明.txt"), "wb") as f:
    f.write(b"\xef\xbb\xbf" + readme.encode("utf-8"))
PY

echo "=== 4. Packaging Clean ZIP Archive ==="
(cd "$PROJECT_DIR/build" && rm -rf IronBastion3D && cp -a windows IronBastion3D && zip -r -9 "$ZIP_PATH" IronBastion3D && rm -rf IronBastion3D)
ls -lh "$ZIP_PATH"
unzip -l "$ZIP_PATH"
echo "=== DONE: $ZIP_PATH ==="
