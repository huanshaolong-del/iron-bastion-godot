# 铁壁孤城 3D 开发须知（v2.8.4 Demo · 48 / 64默认 / 80 人）

- 本轮 [第一人称、飞箭与士兵动作记录](docs/V2_8_4_MOTION.md) 附带实机回放、版本校验和性能对照。动作改动复测入口为 tools/qa_siege_motion.gd 和 tools/qa_siege_impacts.gd。

- 先读 [当前角色交接](HANDOFF_TO_GPT_NORD.md)、[大规模守城计划](docs/V2_7_SIEGE_SCALE.md) 与 [Steam 上架资料包](../Steam_Store_Kit/STEAM_DEMO_LAUNCH_KIT.md)，再查 [主游戏历史](HANDOFF.md)。优先保证大规模攻守的流畅度、同场人数、商业合规（零第三方商标词、SIL OFL 1.1 `NotoSansSC-Medium.otf` 字体、原创 PCM16 BGM）和双语（ZH/EN）体验。所有造型、场景、配乐和动作须原创或有明确商用许可。
- 统一使用便携 **Blender 5.2 LTS**（`D:\Games\blender-5.2.5-windows-x64\blender.exe`，MPFB 2.0.18），禁止回退 4.2。
- 角色重建用 `tools\nord52\build.ps1 -Review`，单改动作加 `-MotionOnly`，单改造型加 `-ReuseBody`；生成战场多级蒙皮 LOD（`*_lod1.glb` / `*_lod2.glb`）运行 `blender.exe --background --python tools\nord52\build_lods.py` 并执行 `--headless --import`。Godot 4.8，Windows DX12，新贴图须核验导入后的 VRAM 压缩（`compress/mode=2`）和 mipmaps。
- 核心架构为模块化城墙战场 `scripts/siege/`（`nord_menu.gd` / `nord_siege.gd` / `siege_director.gd` / `siege_unit.gd` / `siege_player.gd` / `siege_arrows.gd` / `siege_loot.gd` / `spatial_grid.gd` / `world_navigation.gd` / `game_settings.gd`）+ 共享状态机与 MultiMesh/LOD 底座（`combat_action.gd` / `bow_action.gd` / `benchmark_soldier.gd` / `nord_motion.gd` / `nord_fp_rig.gd` / `nord_weapons.gd` / `nord_fire.gd` / `vfx_mgr.gd`）。重新打包桌面版使用 `Godot_v4.8-stable_win64_console.exe --headless --path . --export-pack "Windows Desktop" ..\IronBastion3D.pck`。
- 所有临时文件、录屏、日志用 `D:\AGY_Workspace\_runtime\iron_bastion_bench\`（严禁写入 `D:\GoogleDrive`）。可恢复基线快照存于 `D:\AGY_Workspace\_backups\v262_baseline_20261213\` 与 `v250_baseline_20261213\`。每次迭代更新交接中的实测、版本、缺陷与下一步。
