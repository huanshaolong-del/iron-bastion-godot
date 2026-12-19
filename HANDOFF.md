# 开发入口更新 · 2026-12-12

角色分支现已使用 **Blender 5.2 LTS + MPFB 2.0.18** 和 Godot 4.8 DX12。接手先读 [须知](AGENTS.md)、[最新交接](HANDOFF_TO_GPT_NORD.md) 和 [Nord52 验收记录](docs/NORD_52.md)。从上一级 [CharacterGym.bat](../CharacterGym.bat) 进入，主游戏发布包仍保留原样。以下 1.4.0 为此前主游戏记录。

---

# 《铁壁孤城 3D》本机交接 · 1.4.0

2026-12-12 已部署至上级目录的 `IronBastion3D.pck`。继续使用原版 4.8 的 `IronBastion3D.exe`。默认 DX12、流畅模式、300 守 3000「坚守」。本地工作区含上一轮未提交内容，本次未提交或推送。旧的 1.3.0 成品包、脚本和部分配置备份在 `D:\AGY_Workspace\_backups\IronBastion3D-v130-20261212-074522`。

优先读 [玩法、测试与素材来源](docs/1.4.0.md)。下方 1.3.0 内容保留为历史资料。旧版启动说明、兵力和截图张数以 1.4.0 为准。

### 后续方向（2026-12-12 讨论，尚未实施）

- 玩家重视《上古卷轴 5》式第一人称沉浸感和《骑马与砍杀》式大规模守城。优先打磨双臂、手指骨骼以及动作、镜头、呼吸和脚步的衔接，保留城头齐射、梯口逐人受击、敌众我寡且难度可调的体验。
- 当前建议先用 Godot 4.8、Blender 和 AnimationTree 做可操作的第一人称样段。Cascadeur 可用于辅助全身动画，UE5 留作对比候选。尚未决定换引擎。
- RX 590 保留作本地兼容性基线，画质与规模可以向上探索。用户愿考虑按需租云端 GPU，包括 RTX PRO 6000 Blackwell 96 GB。租用前核对 Windows 图形桌面、DX12、串流延迟、CPU 单核表现及实际分配显存。分开测画质与近场人数，记录 CPU、GPU 帧耗时和显存峰值。目前未租机或上传项目。

### 1.4.0 实现与验证

- 战役规则与结算统计在 `scripts/siege_rules.gd`。部署人数只在 `_spawn_enemy` 扣一次。状态变化、战斗和齐射队列在 `scripts/main_siege.gd`。后排齐射使用预备队数量限制，生命和命中按实际模拟结算。远景 `marching_host.gd` 负责显示剩余兵力。
- 默认不写游戏目录启动日志。需要检查时显式传入本地 `--log-file` 及 `--qa-shots` 输出路径。保留 `push_log` 先移除节点再释放的处理。两张木桶粗糙度图已补上 VRAM 压缩，天空 HDR 保持原有设置。纹理工具现按脚本位置定位项目。
- 以下命令在源码目录执行。模拟脚本后两个参数分别是难度 0/1/2 和观战 watch 或指挥 support。固定步长模拟用于回归，实际帧率用 DX12 基准脚本核验。

```powershell
$godot = 'D:\Games\godot4\godot_console.exe'
$run = 'D:\AGY_Workspace\_runtime\iron_bastion_bench\v14'
New-Item -ItemType Directory -Force -Path $run | Out-Null
& $godot --path . --headless --log-file "$run\sim.log" -s res://tools/siege_test.gd -- 920 1 watch
& $godot --path . --rendering-driver d3d12 --log-file "$run\controls.log" --fixed-fps 60 -s res://tools/controls_test.gd
& $godot --path . --rendering-driver d3d12 --log-file "$run\bench.log" -s res://tools/field_bench.gd -- $run
& $godot --path . --rendering-driver d3d12 --log-file "$run\shots.log" --fixed-fps 60 -- --qa-shots "$run\shots"
& $godot --headless --path . --log-file "$run\pack.log" --export-pack "Windows Desktop" "$run\IronBastion3D.pck"
```

导出后将同名 EXE 复制到临时包旁运行验收。确认日志无错误、八张截图齐全，再保留原包备份并更新上级目录成品。

---

## 下方为 1.3.0 历史记录

# 🤝 铁壁孤城 3D (`Iron Bastion 3D`) · 本地开发无缝交接手册（`v1.3.0`）

> **给接手的下一位 AI Agent（GPT 6.3 / Codex / Antigravity 通用）**：请先完整通读本文件再行动。本项目已从云端 `v1.1.0` 完整落地到本地 Windows 硬盘，并完成了 **致命卡死根治 + 4K 全屏 DX12 适配 + 视觉/手感/军令重做 + 敌军弓弩手与真实攻防伤亡系统**（当前本地版本 **`v1.3.0`**，尚未提交/推送至 GitHub，本地改动均在工作区中清晰可见）。

---

## 1. 用户目标与协作规范（务必严格遵守）

1. **核心游戏体验**：致敬《骑马与砍杀：战团 / 霸主》的硬核中世纪守城解压模拟器：
   - 守军弓箭无限、诺德皇家盾墙死守云梯缺口、左右箭楼交叉火力万箭齐发；
   - 敌军拥有**帝国神射手 / 重弩手**依托中场盾车还射压制，重甲步兵与攻城督军攀梯猛攻，攻防双方都有真实飙血、倒地阵亡与预备队补位；
   - 支持**挂机摸鱼看戏**（机位 `2` 梯口绞肉机 + `H` 纯净看戏）与**随时亲自下场拉弓爆头/火箭点杀**（机位 `1` 中门左肩开阔制高点、`F` 点燃火箭、`Q` 三轮火箭齐射、`E` 炼狱滚油瀑布）。
2. **协作风格**：用户是玩家/创意总监（不写代码/不操作 Godot 编辑器），希望 **AI 全权自主完成代码修改、实机验证、截图目检与重新打包**，仅在请用户试玩或需要决策时简洁中文汇报。
3. **硬件与目录红线**：
   - **实测本机真实配置**：**AMD Radeon RX 590（8 GB 显存）** + **Ryzen 5 2600X（6C12T）** + **32 GB 内存** + **3840×2160 4K 显示器（200% Windows DPI 缩放，59/60 Hz）**。（原文档写的“960 4GB”是早期误称，但仍请**保持显存克制规范**：贴图 VRAM 压缩 + Mipmap、默认流畅模式、一键切换电影高画质，保证老卡也能流畅）。
   - **严禁把项目、日志或任何大素材放进 `D:\GoogleDrive\`**（那是用户的工作云盘）。临时日志/截图一律放 `D:\AGY_Workspace\_runtime\` 或 `D:\AGY_Workspace\03_草稿与临时产出\`。
   - **本机代理**：Clash Verge Rev 运行在 `http://127.0.0.1:7897`（新加坡自建节点，访问 GitHub 实测 15–17 MB/s；严禁擅自关闭 Clash）。

---

## 2. 本地目录与工具链清单（全部已就位，无需重装）

| 路径 | 用途 |
|---|---|
| `D:\Games\IronBastion3D\iron-bastion-godot\` | **Godot 4.8 源码 Git 仓库**（已配好本机 Clash 代理与 `core.autocrlf=false`） |
| `D:\Games\godot4\godot.exe` | 绿色便携版 **Godot `4.8.stable.official.6b1d9928d`**（GUI 版） |
| `D:\Games\godot4\godot_console.exe` | Godot `4.8.stable` 控制台版（跑 `--headless` / `--print-fps` / `--qa-shots` / `--export-pack` 必用） |
| `D:\AGY_Workspace\01_工具与自动化\MinGit\cmd\git.exe` | 便携版 Git `2.56.1`（系统 PATH 无全局 git，直接调此路径即可） |
| `D:\Games\IronBastion3D\IronBastion3D.exe` + `IronBastion3D.pck` | **独立主程序成品**（`.pck` 已同步更新至最新 `v1.3.0`，改完源码后 3 秒重导即可同步） |
| `D:\Games\IronBastion3D\Dev_1秒启动_DX12推荐.bat` | **推荐日常 1 秒直跑源码**（DirectX 12 Forward+，4K 全屏完美） |
| `D:\Games\IronBastion3D\Dev_1秒启动_Vulkan.bat` | Vulkan 启动脚本（备选） |
| `D:\Games\IronBastion3D\Dev_打开Godot编辑器.bat` | 打开 Godot 4.8 可视化编辑器 |

### 常用一线开发/验证/打包命令（PowerShell 5.1）
```powershell
# 1. 1秒直接运行最新源码（DX12，推荐）
& "D:\Games\godot4\godot.exe" --path "d:\Games\IronBastion3D\iron-bastion-godot" --rendering-driver d3d12

# 2. 自动截取 4 大机位 QA 截图 + 校验零脚本报错（约 2 秒自动退出）
& "D:\Games\godot4\godot_console.exe" --path "d:\Games\IronBastion3D\iron-bastion-godot" --rendering-driver d3d12 -- --qa-shots "D:\AGY_Workspace\_runtime\iron_bastion_bench\qa_check"

# 3. 3秒重新打包更新根目录独立主程序 IronBastion3D.pck（无需下载 1.2GB 导出模板！）
& "D:\Games\godot4\godot_console.exe" --headless --path "d:\Games\IronBastion3D\iron-bastion-godot" --export-pack "Windows Desktop" "D:\AGY_Workspace\03_草稿与临时产出\IronBastion3D.pck"
Move-Item "D:\AGY_Workspace\03_草稿与临时产出\IronBastion3D.pck" "d:\Games\IronBastion3D\IronBastion3D.pck" -Force
```

---

## 3. 已解决的致命坑与实机验证记录（切勿回退！）

### 🔥 坑 1：游玩 5 秒必现的主线程永久死锁（已根治）
- **原 Bug**：`scripts/hud_controller.gd` 的 `push_log()` 原本写了 `while log_box.get_child_count() > 9: log_box.get_child(0).queue_free()`。因为 `queue_free()` 本帧末才移除子节点，第 10 条战报弹出瞬间 `while` 死循环锁死主线程，连窗口关闭 `×` 都无响应只能任务管理器强杀。
- **现行铁律**：必须先 `log_box.remove_child(oldest)` 再 `oldest.queue_free()`，并且淡出动画必须用 `lbl.create_tween()` 绑定在节点自身上，避免提前删除节点后 Tween 报已释放对象错。

### 🔥 坑 2：AMD RX 590 + 4K 200% DPI 下的 Vulkan 全屏/最大化错位（已解决）
- **实测现象**：在这台 4K（3840×2160，200% DPI）+ RX 590 机器上，Vulkan 驱动点击窗口最大化后画面会缩在左上角 1/9，按 `F11` 全屏会 300% 放大裁切。
- **现行方案**：`project.godot` 已设为 `rendering_device/driver.windows="d3d12"`。实测 **DirectX 12 Forward+** 在原生 4K 全屏下：
  - 流畅模式：**稳锁 60 FPS**（去锁帧实测 **133–157 FPS**）；
  - **`✨ 电影画质(高)`**（SSAO + 体积雾 + 4 级联阴影 + Bloom + 滚油烈焰 + 三轮齐射同屏）：**44–60 FPS**；
  - 内存占用稳态约 **154 MB 静态内存**（进程工作集 ~540–567 MB），22–30 秒连续压测 **0 卡顿、0 报错**。

### 🔥 坑 3：其他已修隐患
- `scripts/main_siege.gd`：远程守军 `d["target"]["unit"]` 已全面加 `is_instance_valid()` 防访问已回收尸体崩溃；`NOTIFICATION_APPLICATION_FOCUS_OUT` 自动释放鼠标锁定防 `Alt+Tab` 卡指针；`F11` 兼容最大化状态切全屏；高分屏鼠标灵敏度按 `720.0 / viewport_height` 归一化。
- `scripts/vfx_mgr.gd`：火花垂直飞溅 `look_at()` 已加共线 `up` 向量保护。
- **贴图显存铁律**：`assets/` 内 93 张贴图全部为 S3TC/BC7 VRAM 压缩 + Mipmap，未来若新增贴图务必同步跑 `tools/enable_vram_compression.py` 或在导入器开启 VRAM Compressed + Mipmaps。

---

## 4. 当前代码架构与 `v1.3.0` 已实现功能总览

| 文件 | 行数 | 当前职责与 `v1.2–v1.3` 新增亮点 |
|---|---:|---|
| `project.godot` | 40 | Windows 默认 `d3d12`、1280×720 拉伸 `canvas_items/expand`、Jolt Physics、Noto CJK、S3TC/BPTC |
| `scripts/main_siege.gd` | 1618 | 战场主循环、分帧异步加载、**中门左肩开阔出生点**（`X=-2.65, Y=11.65, Z=-0.40`）、右键纯拖视角 + `Shift`/滚轮狙击、**`F` 点燃火箭**、**`Q` 三轮火箭齐射**、**`E` 4.6 秒持续滚油灼烧+击退**、箭矢飞行尾迹（白金/烈焰/敌军赤红）、**帝国神射手 & 重弩手**依托木盾车高抛仰射、梯顶 `3.25m` 真实近战互砍、守军真实飙血/阵亡/5.5s 预备队补位、**领主 100 HP + 掩体回血 + 重伤 5.5s 疗伤**、守军上限 68 人 + **精钢箭头 Lv1–5 升级** |
| `scripts/hud_controller.gd` | 663 | 零重叠顶部状态栏与 4 机位栏、顶部居中 **👑 攻城督军 Boss 血条**、事件/连杀/连爆大横幅、准星下方 **💀 爆头伤害与射程跳字**、左下角 **❤ 领主生命条 + 受击红屏闪光**、右下角**随行数自适应高度的半透明战报框**、升级/招兵金币可买高亮 |
| `scripts/vfx_mgr.gd` | 394 | 血雾/动脉血滴/刀剑火花/挥砍弧光/地面血渍、**大型公告板滚油烈焰瀑布 + 黑烟 + 动态城墙点光源**、火箭命中爆燃火花、攻城冲车撞击烟尘火花 |
| `scripts/world_builder.gd` | 468 | 32-bit Poly Haven HDRI 天空盒与 ACES 调色、默认流畅光照 + 一键电影高画质、4 层山谷 PBR Shader、哥特城塞、320 棵冷杉林、火盆战旗、**周期性蓄力撞击城门的攻城冲车** |
| `scripts/warrior_unit.gd` | 367 | 9 套全 PBR 骨骼战士 + 16 组骨骼动作、武器/盾牌挂点、真实钉箭、**敌军神射手/重弩手红甲配色与武器装配**、提亮箭楼黑袍神射轮廓、`revive_for_reinforcement()` 阵亡后替补复活 |
| `scripts/fp_bow.gd` | 199 | 第一人称复合反曲战弓（动态 V 弦、颤弦、钢护腕、红羽战箭）+ **`set_fire_arrows()` 箭尖实时跳动火焰** |
| `scripts/pbr_materials.gd` | 172 | 10 套 Poly Haven 1K PBR 材质库 + 4 层山谷混合 Shader + 飘扬战旗 Shader |
| `scripts/audio_mgr.gd` | 95 | 25 段 CC0 中世纪冷兵器音效池 + 战场环境声 |

---

## 5. 待办与推荐下一步迭代方向（供接手 AI 参考）

- **版本管理**：当前 `v1.2 + v1.3` 本地改动（7 个文件 + 本 `HANDOFF.md`）尚未 `git commit / push`。若用户满意现状，可协助打本地 commit 并推送 GitHub 触发 `.github/workflows/release-windows.yml` 自动发 `v1.3.0` Release。
- **高爽感新玩法方向**：
  1. **近战武器切换（滚轮 / `R` 键）**：战弓 ↔ 单手剑盾 / 双手丹麦大斧，支持玩家亲自冲进梯口缺口砍翻爬上来的敌军骑士；
  2. **动态攻城塔与投石机**：让左侧 11.5m 轮式攻城塔在后期波次真正推抵城墙放下跳板开辟第 4 个突破口；敌方后排投石机抛射燃烧石弹轰击城垛并炸裂碎石烟尘；
  3. **天气与时段一键切换**：黄昏血阳 / 夜战火把（火箭与滚油在夜战下视觉拉满！）/ 北境暴雪；
  4. **战役胜负闭环 & 战后战绩面板**：在 `300守3000` 模式下完善“孤城沦陷 / 守城大捷”结算统计面板（亲射数、爆头率、最远爆头距离、最高连杀）；
  5. **自定义布阵 / 守军 AI 走位**：允许城墙守军在缺口失守时主动向被突破的云梯增援合围。
