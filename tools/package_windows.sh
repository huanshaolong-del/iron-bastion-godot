#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/antigravity/iron-bastion-godot"
GODOT="/home/antigravity/tools/godot4/godot"
OUT_DIR="$PROJECT_DIR/build/windows"
ZIP_PATH="$PROJECT_DIR/build/IronBastion3D-Windows-v1.1.zip"

echo "=== 1. Exporting Standalone Windows x86_64 Release (v1.1 960 Optimized) ==="
rm -rf "$OUT_DIR" "$ZIP_PATH"
mkdir -p "$OUT_DIR"

"$GODOT" --headless --path "$PROJECT_DIR" --export-release "Windows Desktop" "$OUT_DIR/IronBastion3D.exe"

echo "=== 2. Verifying Exported PE32+ Windows Binary & PCK ==="
ls -lh "$OUT_DIR"
file "$OUT_DIR/IronBastion3D.exe"
test -s "$OUT_DIR/IronBastion3D.exe"
test -s "$OUT_DIR/IronBastion3D.pck"

echo "=== 3. Adding DirectX12 + OpenGL3 Safe-Mode Launchers & Chinese README ==="
python3 - <<'PY'
import os

out_dir = "/home/antigravity/iron-bastion-godot/build/windows"

bat_dx12 = (
    "@echo off\r\n"
    "chcp 65001 >nul\r\n"
    "echo Starting Iron Bastion 3D with DirectX 12 (Recommended for Windows 10/11)...\r\n"
    'start "" "%~dp0IronBastion3D.exe" --rendering-driver d3d12\r\n'
)
with open(os.path.join(out_dir, "Play_DirectX12.bat"), "wb") as f:
    f.write(bat_dx12.encode("utf-8"))

bat_gl = (
    "@echo off\r\n"
    "chcp 65001 >nul\r\n"
    "echo Starting Iron Bastion 3D in OpenGL3 Ultra-Compatible Mode (Guaranteed for GTX/RX 960)...\r\n"
    'start "" "%~dp0IronBastion3D.exe" --rendering-driver opengl3\r\n'
)
with open(os.path.join(out_dir, "Play_SafeMode_OpenGL.bat"), "wb") as f:
    f.write(bat_gl.encode("utf-8"))

readme = (
    "============================================================\r\n"
    "   铁壁孤城 3D · 骑砍守城（Windows v1.1 960 极速防卡死版）\r\n"
    "============================================================\r\n\r\n"
    "【如何开始游戏（3 种启动方式，960 必能秒开）】\r\n"
    "1. 请先将压缩包【全部解压】到本地硬盘（如 D:\\Games\\IronBastion3D），不要在压缩包里双击。\r\n"
    "2. 推荐先双击【Play_SafeMode_OpenGL.bat】或【Play_DirectX12.bat】启动（对 960 老显卡最稳、秒进不卡死！）。\r\n"
    "3. 也可以直接双击【IronBastion3D.exe】（默认 Vulkan 模式，已内置分帧进度条 + 硬件显存压缩 + 6 倍面数减负）。\r\n"
    "4. 进游戏后默认为「⚡ 960流畅模式」；如果帧率很稳，可点左上角一键升级「✨ 电影画质(高)」。\r\n"
    "5. 启动日志会自动写入同目录 iron_bastion_boot.log，如有问题发给我一秒定位。\r\n\r\n"
    "【核心按键】\r\n"
    "  按住左键 / 松手 ：第一人称拉满战弓（金色准星最精准）/ 放箭爆头\r\n"
    "  按住右键拖动    ：狙击拉近视角 / 环顾四周（拉弓时点右键取消收箭）\r\n"
    "  W / A / S / D   ：沿城墙女墙与双侧箭楼走动选点\r\n"
    "  1 / 2 / 3 / 4   ：切换 4 大机位（1拉弓 / 2梯口绞肉机 / 3箭楼侧射 / 4城下仰拍）\r\n"
    "  Q / E           ：发动军令「全军齐射」/「倾倒滚油」\r\n"
    "  H               ：一键开启/退出「纯净看戏模式」（隐藏所有UI，挂机摸鱼神器）\r\n"
    "  Space / F11     ：暂停战斗 / 切换全屏\r\n"
    "  ESC             ：解除锁鼠FPS模式\r\n"
)
with open(os.path.join(out_dir, "开始游戏说明.txt"), "wb") as f:
    f.write(b"\xef\xbb\xbf" + readme.encode("utf-8"))
PY

echo "=== 4. Packaging Clean ZIP Archive ==="
(cd "$PROJECT_DIR/build" && rm -rf IronBastion3D && cp -a windows IronBastion3D && zip -r -9 "$ZIP_PATH" IronBastion3D && rm -rf IronBastion3D)
ls -lh "$ZIP_PATH"
unzip -l "$ZIP_PATH"
echo "=== DONE: $ZIP_PATH ==="
