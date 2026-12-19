# 霜境卫士 · 近景角色与动作验收

**2026-12-12，开发基线 Nord52，独立验收版。** 主游戏仍为原来的发布包。本次延续 Godot 4.8 项目，不另建游戏工程。优先把一段城头的近景人物、移动、第一人称体验做扎实，再决定近景人数与分批进场的总人数。《上古卷轴 5》原版是美术和手感参考。目前尚未达到完整游戏的质量目标。

## 先看效果

- 在 `D:\Games\IronBastion3D` 双击 [CharacterGym.bat](../../CharacterGym.bat) 进入独立庭院。加载源工程，显式指定 DirectX 12 和 1600×900 窗口。原 exe 仍进入旧主战场。
- [15 秒无声预览](../../Nord52-preview.mp4) 从引擎视口按固定步长取 450 帧，1280×720，30 fps，跳跃段使用 0.65 倍速。实时性能另测。
- [暮光全身](nord52/dusk.png) · [脸部](nord52/face.png) · [慢跑](nord52/jog.png) · [屈膝](nord52/jump.png) · [弓姿](nord52/bow.png) · [附着](nord52/marks.png) · [第一人称](nord52/fp.png) · [24 人队列](nord52/rank24.png)

| 体验 | 操作 |
| --- | --- |
| 看造型 | 初始环绕，拖动鼠标，滚轮缩放。F 看脸，H 隐藏或恢复面板，L 换日光、正午和火光。上方可切换新角色、旧诺德、旧维京、旧狂战。 |
| 看动作 | 选择走、跑、跳、举盾、挥击、拉弓。可降为 0.5× 或 0.25×，P 暂停后拖动视角。动作演示会原地循环。 |
| 亲自操作 | 点「手操」。V 在环绕、右肩、第一人称间循环。WASD 移动，空格跳，Shift 冲刺，Caps Lock 切换走路。肩视和第一人称按住右键转向。X 换装备，左键触发动作。 |
| 检查附着 | 先按 R 重置，选「举盾待机」再按 1 测正面，2 测侧面。按 3 演示全身 24 支，切换跑跳检查跟随。3 会切换到环绕、单手持剑并重置附着，本身不扣血。 |

## 接手时的约束

1. 所有新角色工作使用便携 **Blender 5.2 LTS**，本机为 `D:\Games\blender-5.2.5-windows-x64\blender.exe` 和 MPFB 2.0.18。保留原 4.2 供查旧文件。脚本拒绝回退。不要按下面历史文档里的 4.2 路径重建。
2. 本轮使用 [Blender 官方发布目录](https://download.blender.org/release/Blender5.2/) 的 Windows x64 便携包，已核对 ZIP 的 SHA-256 为 `1fad54a676c3bb08fdcb5a2ae1eaaf02f8c492af02bd5ca292bcdbb28b6bb29a`。MPFB 及既有资产已装在该版的 `portable\extensions\user_default\mpfb`，检查其 data 下系统包、skins01、hair01、eyebrows01。仅安装 Blender 不足以重建人体。
3. Godot 用 `D:\Games\godot4\godot_console.exe`。Windows 图形测试显式带 `--rendering-driver d3d12`。公司或个人同步盘不参与。所有构建中间件、日志和截图进入 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52`。不要往 D:\GoogleDrive 写入。
4. 当前角色仍在独立场景中验收。保留原版主战场、共用运行脚本和发布 PCK，继续保留 push_log 的 remove_child 修复。已有大量交接前未提交文件，不清理或批量覆盖。旧脚本和旧角色 GLB 的局部备份在 `D:\AGY_Workspace\_backups\IronBastion3D-pre-nord52-20261212-144548`。这份备份不含整套游戏和发布包。

## 复现

在 PowerShell 7 进入 `D:\Games\IronBastion3D\iron-bastion-godot`，按目的选择一条命令。测试会打开临时 DX12 窗口并自动退出。请顺序运行，尤其是性能测试。

```powershell
# 从 MPFB 全量重建，Godot 导入，再跑 34 项检查
.\tools\nord52\build.ps1 -Review

# 只改造型，使用已有 body52.blend
.\tools\nord52\build.ps1 -ReuseBody -Review

# 只改动作，使用已有 atelier.glb 和皮肤贴图
.\tools\nord52\build.ps1 -MotionOnly -Review

# 不改资产，直接测试已导入版本
.\tools\nord52\verify.ps1 -Mode Review
.\tools\nord52\verify.ps1 -Mode Performance
.\tools\nord52\verify.ps1 -Mode Reel
```

录制需要本地 FFmpeg。本机从运行目录 `encoding\imageio_ffmpeg\binaries` 读取，也可传 `-FFmpegPath`。预览和帧序列写到运行目录。发布给用户的那份视频和 docs 下截图为验收快照，确认后再手动更新。导入出错看 import.log，角色检查以 review.log 里的 `DONE failures=0` 且无 ERROR 为准。不要用 `Select-Object -First` 截断长命令的输出，以免进程被提前终止。

## 资产与运行逻辑

| 文件 | 负责内容 |
| --- | --- |
| `tools/build_nord_benchmark_blender.py` | MPFB 人体与初始衣物，15 个脸部目标，皮肤颜色、法线和粗糙度。生成运行区的 body52.blend。 |
| `tools/nord52/atelier.py` | 独立肩片、胸甲叠片、金属包边、铆钉、腰带、分片裙甲、靴子、胡须和毛领，眨眼形变。裙甲和装饰件按高度逐步绑定到对应大腿。输出 nord_master52.blend 和 atelier.glb。 |
| `tools/nord52/motion.py` | 读取 [CMU 16 号动捕](https://mocap.cs.cmu.edu/search.php?subjectnumber=16)，按骨轴和目标肢长离线转换腿、骨盆和躯干，修正落脚高度与跳姿。掌心插槽、上肢动作和分指姿势由项目单独制作。 |
| `assets/nord52/vanguard.gltf`、`vanguard.bin` | 19 个网格，基础几何共 78,380 三角形，52 骨，20 段动画或姿势，1 个眨眼形变。Godot 自动 LOD 开启，动画导入 60 fps。新贴图 7 张，全部确认 VRAM 压缩模式 2 和 mipmaps，另共享既有贴图。不要单独移动 glTF。 |
| `scripts/nord_motion.gd` | AnimationTree 手动时钟。下身与躯干、双臂、手指按骨骼路径过滤，叠加单次动作。起跳准备约 0.20 秒，腾空约 0.50 秒，落地缓冲约 0.29 秒。 |
| `scripts/benchmark_soldier.gd`、`nord_marks.gd` | 新角色走分层动画。旧的逐帧骨骼覆盖仅用于对照角色。附着用运动线段和 12 处骨骼区域采样，身体上限 24、盾面上限 30，超出淘汰最早实例。前臂、小腿等跟随自身骨骼。展示模式跳过头部。 |
| `scripts/character_gym.gd`、`nord_court.gd` | 实验场、三视角、转向惯性、落地视角缓冲、第一人称盾面同步、放弦与回位表现、三套光照。pile.gdshader 和 embers.gdshader 分别用于毛发与动态火光。 |
| `tests/nord52_review.gd`、`nord52_perf.gd`、`nord52_reel.gd` | 分别用于确定性回归、帧间隔抽样和逐帧预览。旧版 nord_benchmark_verify.gd 仅为历史参考。 |

完整动作以 glTF 输出为准，nord_master52.blend 保存的是动作烘焙前的造型。需手工雕修时另存工作副本，避免重建覆盖。数据来源、用途与署名保留在 [CMU 素材说明](../tools/nord52/cmu/README.md)，入正式版时同步署名，不单独销售动作素材。项目没有拆取《上古卷轴 5》的模型、录音或动画。

## 本轮验证记录

Godot 4.8.stable.official.6b1d9928d，Forward+，DX12，AMD Radeon RX 590。全量构建已跑通，增量外观重建亦已使用。34 项自动检查均通过，包括 11 张视口截图写入、姿势切换、跳跃、盾与身体附着、清理和新旧角色切换。固定采样下，腾空时脚部根节点高度约 0.613 米，两膝中较弯一侧约 102°，随后进入落地态并恢复。正面 5 次均显示在盾面，侧面 2 次均显示在身体。检查验证状态和数据，观感仍需人工看连续动作。Blender 提示的 6.0 API 弃用、材质采样及蒙皮权重截断应在后续改版时复查。

性能测试窗口为 1600×900，垂直同步开启。Godot 的 root.get_texture().get_size() 返回 2000×1125，保存出的队列 PNG 为 1600×900。这里记录窗口和视口两个读数，不推算内部光栅分辨率。每组先热身 2.8 秒，再用实际时钟测 4.6 秒，每组 276 个渲染帧。P95 指 95% 的帧间隔不超过表中数值。

| 训练场场景 | 平均 FPS | P95 帧间隔 |
| --- | ---: | ---: |
| 单人慢跑 | 59.95 | 17.07 ms |
| 单人附着 24 支 | 59.94 | 16.83 ms |
| 8 人各自播放跑步动画 | 59.94 | 16.90 ms |
| 24 人各自播放跑步动画 | 59.94 | 16.79 ms |

队列用同一角色资源，姿势和起始帧有差异，镜头固定，未接入战场 AI、碰撞寻路、敌我交互、音频人群或齐射。垂直同步限制上限。此结果不能外推主战场稳定帧率或最大人数。不要拿自动截图时 HUD 的 FPS 判断性能。原始抽样可查运行区的 perf.log 和 formation.log。

## 下一阶段按体验排序

1. **第一人称和全身动作配合。** 当前近景手臂仍沿用独立简化模型。第三人称上肢和手指为离线关键姿势，肩背转动、重心和手指接触仍有误差。优先补有明确许可的全身动作、接触与恢复片段，检查急停、侧移、转身和落地的脚滑，给第一人称新做同服饰手臂和单独的过渡。按帧检查旁观视角和玩家视角，减少切换时的断裂感。
2. **一小段城墙上的可玩验证。** 先在独立场景安排一处梯口、少量差异化角色、分批登城和一轮齐射。每一段都要能看清动作、声音、受击和后续变化。当前按 3 是外观演示，手操远程动作也只有表现，不能当作攻城 AI 或命中平衡已验收。主战场攻方路线、攻击力、群体喊声这轮未动。
3. **美术。** 近看胡须与毛领仍有硬片感，靴口、裙甲、手套与护具的极限姿势还要排查穿插。皮革需要独立 UV 和磨损烘焙。为守军、攻方和领主做不同的脸、身材、材质和轮廓，避免队列里出现相同的脸。
4. **规模。** 测试 8 至 24 个近景精细角色和简化中远景的组合，之后逐步加上 AI、音效、箭雨和倒地表现，记录帧耗、输入延迟、占用与低帧。以视距和实际预算决定同时模拟的人数，用分波与补位保留攻方人数优势。现阶段没有云端租卡需求或费用。
5. **集成。** 用户确认角色方向后再接入主游戏。现有 Windows 导出预设为 all_resources，正式发布前先检查试衣间、测试、旧模型和新资源的打包范围，用临时目标验证后再替换正式包。不要直接全量导出覆盖当前包。仓库保留原有未提交改动，本轮未提交或推送。

### 本轮前后相同的 SHA-256

- `scripts/main_siege.gd` 为 `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`
- `..\IronBastion3D.pck` 为 `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`

