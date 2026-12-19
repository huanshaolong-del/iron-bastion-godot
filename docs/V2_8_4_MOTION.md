# v2.8.4 Demo · 城头动作与飞箭复核

2026-12-17 · 本地 Windows DX12 · Godot 4.8 · Blender 5.2.5 LTS

## 这轮改动

- 第一人称剑盾与单剑共用新持剑姿势。重新烘焙握指、三段连斩、重击的动作。按导入后剑刃的局部 +Y 轴和握点摆姿势，剑尖待机时保留在画内。修改 [烘焙源文件](../tools/nord52/bake_fp_anims.py) 后须重新烘焙并导入第一人称手臂。
- [CombatAction](../scripts/combat_action.gd) 保留招式时间和结算规则，get_fp_u() 将首次判定帧对齐到烘焙接触姿势。冲刺斩共享第一刀的姿势。长按转重击从上一帧手臂姿势混合，避免手臂跳位。
- [第一人称模型](../scripts/nord_fp_rig.gd) 近战缩放 0.24，弓 0.40。近战残影跟随最近几帧的实际剑刃，第一人称关闭独立悬空弧光。空挥无反冲，击中与盾挡分别回弹，盾挡准星为浅蓝色。第三人称仍使用原有弧光。
- [战场](../scripts/siege/siege_arrows.gd) 与 [演武场](../scripts/character_gym.gd) 共享 [飞箭表现](../scripts/nord_weapons.gd)。箭杆跟随当前运动方向，拖尾从短到长，靠近箭杆一端较宽，末端沿已经飞过的弧线收细。远近射程、重力、伤害表、齐射兵力保持原设定。战场的近似碰撞改用接触表面放置箭痕，玩家打中场景有短促反馈。
- [人物动作](../scripts/benchmark_soldier.gd) 依据双手间箭杆朝向，用角色坐标校正侧身瞄准。AI 姿势使用和实际飞行相同的基础弧度，保留散布。[单位脚本](../scripts/siege/siege_unit.gd) 按位移调节走、跑和登梯步频。轻微受击不再把仍会结算的挥击替换成整段后仰，强打断取消攻击。复用士兵时清空残留拉弓、举盾、受击姿势。

## 复测入口

在源码目录下用项目 Godot 控制台执行。以当前正式包为准，截图和日志保存在本地工作坊。

~~~powershell
$engine = 'D:\Games\godot4\Godot_v4.8-stable_win64_console.exe'
$bench = 'D:\AGY_Workspace\_runtime\iron_bastion_bench\motion284'
& $engine --path . --main-pack ..\IronBastion3D.pck --rendering-driver d3d12 --resolution 1600x900 --log-file "$bench\check_motion.log" --script "$PWD\tools\qa_siege_motion.gd" -- review
& $engine --path . --main-pack ..\IronBastion3D.pck --rendering-driver d3d12 --resolution 1600x900 --log-file "$bench\check_impacts.log" --script "$PWD\tools\qa_siege_impacts.gd"
~~~

[逐帧图](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final.png) 上四行依次是第一刀、反手、上挑、重劈，每行第三格为接触姿势。末行是战场取景。测试以脚本回放为主，主观手感还需玩家体验。

| 按键回放 · 首次结算帧 | v2.8.3 | v2.8.4 |
| --- | ---: | ---: |
| 第一刀 | 411.0 px | 1.3 px |
| 反手 | 479.6 px | 4.1 px |
| 上挑 | 501.5 px | 2.3 px |
| 长按重击 | 132.7 px | 5.8 px |

数值为 1600×900 下画面中心到剑刃投影线段的最短距离。固定站姿，不代表所有运动或命中距离。实测见 [旧包回放](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/old.log) 和 [新包回放](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/motion.log)。静止满弓弓手测试覆盖俯仰 0、−0.38、+0.28 弧度，三个样本偏差均小于 0.001 弧度。[冲击与轨迹用例](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/impacts.log) 20/20 通过。

## 包与回归

- 根目录 IronBastion3D.pck 共 343,910,644 字节，SHA-256 为 `24038251F79C3A690A11A2F63505C957C97B051357A8935052E6FE1514BEEF7D`。与候选包最终文件一致。[启动记录](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/exe.log) 为 RX 590 DX12，原 EXE 直接运行 90 帧退出码 0。公开 ZIP、商店资料及外部发布保持原状。
- 最终 PCK 的 [第一人称回放](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/playtest_1p_live_session.log) 12/12、[箭矢准星、塔楼和防卡波](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/test_v286_user_fixes.log) 11/11、[三场景切换](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/test_v280_packed_smoke.log) 8/8 通过。测试音频驱动为 Dummy，实际音色未试听。首个候选包切场景退出时报告 4 个对象和 2 个资源未释放，最终版详细日志与 EXE 启动退出未复现。测试前后 settings.cfg 文件哈希一致。
- 初版候选包 [三波守城与内院](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/test_v272_breach_and_volley.log) 18 项玩法通过，三波 129.6 秒、220 人，内城 33.5 秒。连续齐射 64/80 档分别 38.56/41.34 FPS，未达旧脚本 65/55 的目标。初版 [无尽与齐射](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/test_v283_custom_and_arrows.log) 11 项功能通过，79 人挂机 49.92 FPS 未达到 55。随后修正近战与弓的缩放常量区分，并跳过无须校正的弓手计算。最终包重测核心动作、射箭、切场景及下表项目，未在最终包重复全部长测。

## 同机性能对照

RX 590，1600 × 900，DX12，关闭垂直同步，使用同一份 test_v284_visual_quality.gd，每档约 10 秒。每格为平均 FPS 和第 95 百分位帧耗时。档位为人数上限，实战有伤亡和补位。

| 档位 | [旧包](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/v283/bench.log) | [新包](D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/final/v284/bench.log) | 该脚本目标 |
| --- | --- | --- | --- |
| 64 | 61.84 / 25.82 ms | 62.18 / 20.81 ms | ≥ 60 FPS |
| 80 | 45.53 / 35.42 ms | 49.65 / 31.34 ms | ≥ 52 FPS，未通过 |
| 79 无尽 | 44.03 / 34.68 ms | 52.86 / 29.07 ms | ≥ 52 FPS |

单轮成绩有波动。保留 64 人默认档，下一次先做 80 人齐射与登梯密集区连续帧采样。旧包及本次涉及的主要脚本和第一人称资产保存在 [v2.8.3 备份目录](D:/AGY_Workspace/_backups/ib283_pre_motion_1217)。恢复旧版游玩只需在游戏退出后将该目录的 IronBastion3D.pck 复制回游戏根目录。
