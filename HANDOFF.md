# 🤝 铁壁孤城 3D (`Iron Bastion 3D`) · 云端转本地无缝交接手册

> **给接手的本地 Antigravity Agent**：请先完整通读本文件再行动。本项目已由云端从 0 到 1 搭完可运行的 **Godot 4.8 Desktop Edition (`v1.1.0`)**，全部源码、精雕 3D 模型、PBR 贴图、骨骼动画与实录音效均已在当前仓库中就绪。

---

## 1. 用户目标与协作规范（务必严格遵守）

1. **核心游戏体验**：致敬《骑马与砍杀：战团 / 霸主》的硬核中世纪守城解压模拟器：
   - 守军弓箭无限、诺德皇家盾墙卡死云梯缺口、左右箭楼交叉火力万箭齐发；
   - 支持**挂机摸鱼看戏**（机位 `2` 梯口绞肉机 + `H` 纯净看戏隐藏 UI）与**随时亲自下场拉弓爆头**（机位 `1` 拟真拉弓、蓄力金准星、爆头血雾喷溅、箭矢真实钉穿头盔/盾牌与清脆音效）。
2. **协作风格**：用户是玩家/创意总监（不会代码/引擎操作），明确要求 **AI 全权自主完成环境安装、代码改动、素材迭代、实机验证与调试**，仅在必须人工操作或请用户上手试玩反馈手感时再开口。回复保持简洁中文。
3. **硬件与目录红线**：
   - 用户本地为 **Windows + 老款 960 级独显（约 4GB 显存）**。必须维持显存克制（保持贴图 VRAM 压缩 + Mipmap、默认启动为 `⚡ 960流畅模式`，保留一键切换 `✨ 电影画质(高)`）。
   - **严禁把项目或任何大素材放进用户的 Google 云盘镜像目录**（那是用户的工作盘）。请确保工作目录位于纯本地硬盘（如 `D:\Games\iron-bastion-godot`）。

---

## 2. 当前项目状态（`v1.1.0` 已完成 & 实测通过）

- **引擎版本**：Godot **`4.8.stable`**（Windows 64位免安装便携版官方直链：`https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip`）
- **GitHub 仓库**：`https://github.com/huanshaolong-del/iron-bastion-godot`（含自动打包发布 Windows `.zip` 的 GitHub Actions：`.github/workflows/release-windows.yml`）
- **历史网页版留档**（无需修改）：`https://huanshaolong-del.github.io/citadel-bastion-3d/`

### 核心代码结构
| 文件 | 职责 |
|---|---|
| `project.godot` | 1280×720 初始窗口、Jolt Physics、Noto CJK 字体、S3TC/BPTC 硬件显存压缩 |
| `scenes/main.tscn` | 主场景入口（挂载 `scripts/main_siege.gd`） |
| `scripts/main_siege.gd` | 战场主循环、分帧异步加载进度条（`_boot_async`）、启动诊断日志（`iron_bastion_boot.log`）、4 大机位、骑砍拉弓弹道、全军齐射/滚油、招募与 `-- --qa-shots <dir>` 自动截 4 图工具 |
| `scripts/world_builder.gd` | 32-bit Poly Haven HDRI 天空盒与 IBL、ACES 调色、默认 960 流畅光照（可一键切换 SSAO + 体积雾 + 4 级联阴影）、4 层 PBR 山谷、哥特石砌城塞、320 棵实例化冷杉林、多舌火焰火盆与飘扬战旗 |
| `scripts/warrior_unit.gd` | 9 套全 PBR 骨骼战士、16 组内置动作（含侧身满弓拉射、肩扛重弩、云梯攀爬、受击/倒地）、解剖学握点挂载剑/斧/戟/弓/弩/纹章盾、头/胸/盾真实钉箭 |
| `scripts/fp_bow.gd` | 第一人称复合反曲战弓（动态 V 型拉弦、回弹颤弦、钢护腕+皮质握把、红羽战箭） |
| `scripts/pbr_materials.gd` | 10 套 Poly Haven 1K PBR 材质库 + 4 层山谷混合 Shader + 飘扬战旗 Shader |
| `scripts/vfx_mgr.gd` | 爆头血雾喷溅、细碎动脉血滴、刀剑火花、柔光挥砍轨迹、地面血渍贴花、滚油烈焰 |
| `scripts/audio_mgr.gd` | 25 段实录 CC0 中世纪冷兵器音效（2D/3D 音频池 + 战场环境声） |
| `scripts/hud_controller.gd` | 顶部状态/画质/机位栏、底部军令/招兵栏、动态缩放骑砍准星、击杀战报与启动加载遮罩 |
| `tools/` | Blender 4.0 建模/减面脚本（`sculpt_fortress.py`、`sculpt_siege_and_weapons.py`、`decimate_props_blender.py`）、人物重烘焙脚本（`bake_characters_godot.mjs`）、VRAM 贴图批量压缩脚本（`enable_vram_compression.py`） |

### 已解决的关键坑（切勿回退）
- **显存与防卡死**：`assets/` 内 93 张 3D 贴图已全部设为 `compress/mode=2`（S3TC/BC7）+ `mipmaps/generate=true`，静态内存压至 **~140–153 MB**。若未来新增贴图，务必同步运行 `python3 tools/enable_vram_compression.py` 或在 Godot 导入器里开启 VRAM Compressed + Mipmaps。
- **960 兼容性**：老款 960 驱动在部分 Windows 环境下跑 Vulkan Forward+ 容易首帧驱动超时；本项目已实测 **`--rendering-driver opengl3`** 画面与 Vulkan 几乎一致且极稳，也可测 `--rendering-driver d3d12`。

---

## 3. 本地接手后的标准初始化步骤（本地 Agent 收到交接指令后立即自动执行）

1. **确保便携版 Godot 4.8 就位**：
   - 检查本机是否已有 Godot 4.8；若没有，直接下载解压官方便携版 `Godot_v4.8-stable_win64.exe` 到项目外同级目录（如 `D:\Games\godot4\godot.exe`），确认 `godot.exe --version` 为 `4.8.stable`。
   - 若从 GitHub 下载 Godot 4.8 较慢，可提醒用户或优先检查本地现有包。
2. **首次实机拉起并核验 960 帧率与驱动**：
   - 先运行 `godot.exe --path <项目目录> --rendering-driver opengl3` 拉起游戏让用户亲眼看到画面秒开、听真实 3D 音效；
   - 再帮用户测一次 `--rendering-driver d3d12`（DirectX 12）与默认 Vulkan，记下本机 960 跑得最稳、帧率最高的驱动模式，设为本地一键启动脚本（以后每次改完代码 **1 秒启动直接试玩**）。
3. **进入“边玩边改”爽快迭代**：
   - 后续可按用户喜好随时迭代的方向包括但不限于：
     - 攻城塔真正推抵城墙放下跳板破阵、投石机轰城炸裂碎石与烟尘；
     - 火箭/火矢齐射、黄昏/夜战火把/暴雪天气一键切换；
     - 第一人称可按滚轮切单手剑/双手大斧近战劈砍守缺口；
     - 自定义战前排兵布阵（拖放盾墙/长戟/神射手位置）与更多中世纪特色兵种/督军 Boss；
     - 960 实测下的 LOD / 阴影 / 粒子微调，把帧率死死锁在丝滑 60 FPS。
