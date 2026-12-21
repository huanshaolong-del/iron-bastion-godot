# 铁壁孤城 3D · 当前角色交接（2026-12-20 · v3.0.0 Demo 骑砍万箭音效与 Focus Mix 清晰混音 + MultiMesh 万箭天幕 + 箭雨死守与口字形双面环形城墙）

> **2026-12-20 · v3.0.0 Demo 重大玩法与视听架构升级交付（100% 向下兼容标准 48/64/80 单面守城；旧箭矢音效备份于 `D:\AGY_Workspace\_backups\v290_pre_arrow_sfx_20261219\`，v3.0.2 近战/环境音备份于 `D:\AGY_Workspace\_backups\v302_pre_melee_clean_20261220\`，v3.0.3 箭矢备份于 `D:\AGY_Workspace\_backups\v303_pre_bannerlord_arrows_20261220\`）**：
> 1. **P0 历史静音修复 + 对标《骑马与砍杀 2》28 条真实拟音弓箭/落面音效 + 三区物理 3D 空间声场（`tools/audio/remaster_real_arrows.py` + `tools/audio/remaster_g4_sfx_clean.py` + `scripts/audio_mgr.gd`）**：
>    - 查明并彻底修复 v2.8.6/v2.9.0 41/42 条 SFX/foley 因旧版 2016 FFmpeg 滤镜 Bug 导致的 `-91.0 dB` 静音隐患；抢救 26 条非箭矢战斗/拟音，并从真实神经声学 G4 EzAudio 24kHz 实录精修 **28 条**弓箭与落面音效（对标 YouTube 实机《骑马与砍杀 2》攻城箭矢声学特征精修 16 条 `flesh_hit_0..3`、`shield_thunk_0..3`、`headshot_0..3`、`bow_release_0..3`，外加 `bow_draw_0..1`、`arrow_flyby_0..3`、`arrow_stone_0..2` 与 `arrow_dirt_0..2`，零版权素材、零合成噗声、彻底移除虚假 `arrow_rain_impact` 循环床），全库 **`TOTAL_AUDIO_FILES=138, SILENT_OR_QUIET=0, HARD_CLIP=0`** 且经独立多模态盲听终审 PASS；
>    - `audio_mgr.gd` 消除双重衰减并校准 28 声道 `arrow_pool_3d`（`INVERSE_DISTANCE`, `unit_size=5.5`, `max_distance=36.0`, `max_db=0.0`, `3200Hz/-24dB` 空气吸收：`0–12m` 厚实 / `12–25m` `-2..-7 dB` / `25–30m` `-12 dB` / AI `>30m` 静音；主控 `0–100m` 全距离命中必响骑砍前景确认 `-0.8..-5.8 dB`；新增 `play_player_arrow_struck(blocked)` 强化被射中/举盾挡箭临场感；AI 放箭 `>24m` / 落面 `>16m` / 掠空 `>5.5m` 精准裁切），全量接入 `siege_arrows.gd` / `siege_unit.gd` / `siege_player.gd` / `siege_director.gd`；12 秒实机弓箭+近战混合实录 `after_bannerlord_arrows_live_mix.wav` 盲听验收通过（`RMS -17.25 dB`, `Peak -1.52 dB`, `Crest 15.73 dB`, `avg_3d 5.67`）。
> 2. **GPU MultiMesh 万箭天幕 + 豪猪盾 + 铁壁绞肉机（`siege_arrows.gd` + `benchmark_soldier.gd` + `siege_unit.gd` + `siege_player.gd`）**：
>    - `siege_arrows.gd` 将 AI/齐射飞箭重构为 5 个预分配 `MultiMeshInstance3D` 批渲染（`MAX_ACTIVE = 420 → 700`，保留主控直射 Hero `Node3D`），对接 `play_arrow_impact` 与 `<4.8m` `play_arrow_flyby`；
>    - `benchmark_soldier.gd` 提升 AI 盾牌插箭上限至 `14`（Arrow-Storm 专属 3D 前盾兜捕与防穿盾烧死，实测单盾高达 `4–7` 支、全场 `26–34` 支插盾羽箭）；`siege_unit.gd` 新增 `iron_wall_defender`、`rapid_archer_mul`、通用前后双向云梯爬梯及 `set_off_front_dormant(dormant)`（LOD2 / 关阴影 / `phys_stride=6` / `anim_every=3` / 0.25× 箭率 / 即时唤醒）；`siege_player.gd` 在箭雨死守下扩充箭袋至 `60` 发。
> 3. **「口字形」环形城墙 + 动态背侧省电 + 两大一级新模式（`world_builder.gd` + `world_navigation.gd` + `siege_director.gd` + `nord_siege.gd` + `nord_menu.gd` + `game_settings.gd`）**：
>    - 主菜单与自定义面板新增中英双语一键切换：**【箭雨死守 · 骑砍绞肉机】**（6 铁壁盾卫 + 24 速射弓 `1.45×` vs 48 红潮，`[F]` 3 波错拍烈焰齐射 `peak_airborne=88`）与 **【双面夹击 · 环形城墙】**（`80 稳帧`: 前 52[16v36]+后 28[10v18]；`104 压测`: 前 64[20v44]+后 40[14v26]）；
>    - `world_builder.gd` 在 `dual_front` 按需构建 3 Draw Call 世界 UV PBR 环形城墙（彻底剥离旧内城主堡与侧墙残片、`x=±20.4` 东西双高架石廊 `y=9.50m` 零台阶差直通 `z=-28.0` 北墙与北侧云梯 `foot_z=-41.6 → top_z=-30.6`、后方营地与旋转 200 人 `RearMarchingHost`）；`siege_director.gd` 实施相机滞回 + 石廊行进方向提前唤醒的背侧省电调度与实时 `南墙 [激战] | 北墙 [省电后台]` 双面 HUD。
> 4. **分层火箭视觉纪律与 `[F]` 全员+主控联动点燃（`siege_unit.gd` + `siege_player.gd` + `siege_director.gd`）**：
>    - 常态交战下仅东西角楼**黑帽精锐神射手**固定射出 100% 烈焰火箭，常规蓝军弓手与全部红军攻城弓手均射普通羽箭（兼具精英辨识度与 RX 590 显著降耗）；按下 `[F]` 万箭齐发瞬间全军守弓发射 100% 烈焰箭雨并同步调用 `player.ignite_fire_arrows_for_volley()` 点亮主控战弓（不自动发箭，保留 `[B]` 开关），齐射后常规弓手自动恢复普通箭矢。
> 5. **Focus Mix 焦点混音近战降噪清混 + 实机 DX12 混音 A/B 验收（`tools/audio/clean_melee_sfx.py` + `audio_mgr.gd` + `siege_unit.gd` + `siege_player.gd` + `nord_siege.gd`）**：
>    - 精切 10 份单响干脆近战音频（`sword_clash_0..3.mp3` `310–370ms` 削 `4.4/6.2kHz`、`sword_swing_0..3.mp3` `240–260ms`、`foley/parry_ring.wav` `560ms`、`battle_ambience.ogg` `>1.8kHz -9.5 dB`）；`audio_mgr.gd` 新建 8 声道 `melee_pool_3d`（AI 并发硬限 `≤3`、`>18m/16m/7.5m` 裁切）+ 收紧 `voice_pool`（并发 `≤2`、`max_distance=26m`）+ `knock`（`>15m` 静音）+ `flyby` 240ms 防刷屏，主控挥剑/格挡/破盾/弹反直通清晰前景 2D；
>    - 实机 10 秒 64 人梯口混战 Master 总线录制 A/B 验收：`RMS -12.57 → -21.54 dB`、`Peak -1.50 → -3.01 dB`（`0.000%` 触限幅）、`Crest 11.06 → 18.51 dB (+7.45 dB)`、刺耳 `2.5–8kHz` `-58%`（`8.3% → 3.5%`）、平均并发 3D 声道 `13.33 → 5.89`。
> - **v3.0.0 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`359.10 MB`** / `376,546,444` bytes，SHA-256：**`2DFBC98F4034B366EC210516BE53300046BB8601476741A5AA5D93549DC31F81`**）；
> - **v3.0.0 正式包全量 17 套 DX12 验收（`TOTAL_ENGINE_ERRORS=0`）**：`IronBastion3D.exe` Exit 0；`--main-pack` 跑通 `test_v303_melee_mix_clean.gd`（**15/15 PASS**）+ `test_v302_spatial_arrow_audio.gd`（**29/29 PASS**：`INVERSE_DISTANCE / 5.5 / 36.0 / 3200Hz / 0-12-25-30m` 三区衰减、全距离主控确认、`played_rain_bed=0`）+ `test_v301_fire_arrow_policy.gd`（**25/25 PASS**：常态仅黑帽塔弓火箭、`red_fire=0`、`[F]` 全火箭 `vol_nonfire=0` + 主控联动点亮不抢射）+ `test_v300_arrowstorm_dualfront.gd`（**17/17 PASS**：`ArrowStorm_79u` **`73.98 FPS` / `peak_airborne=83–88` / `max_stuck_shield=4–7`**；`DF80_FrontActive` **`83.67 FPS`** / `DF80_RearActive` **`114.72 FPS`**；`DF104_FrontActive` **`49.11 FPS`** / `DF104_RearActive` **`63.79 FPS`**；360° 环形城墙实走 `min_y=9.500 / max_y=9.501`；北梯 `foot=0.17 / mid=4.91 / top=9.50`）+ 全部 13 套既有回归（`v286_g4_packed`、`v280_packed_smoke`、`v287_walls` **16/16**、`v287_gym_precision` **13/13**、`qa_siege_motion` **0 fail**、`qa_siege_impacts` **20/20**、`playtest_1p_live` **12/12**、`v286_user_fixes` **11/11**、`v285_freecam` **3/3**、`v282_crash_choke` **7/7**、`v283_custom_arrows` **12/12** `59.03 FPS`、`v272_breach_volley` **18/18 全部玩法通关**，全程 0 引擎报错）。

---

> **2026-12-17 · v2.9.0 Demo Colab G4 第二轮电影级 PBR 画面重制交付（完整保留 v2.8.6 交响音效/双语口令、v2.8.5 实体城墙/1P 精准砍射与 GPT v2.8.4 动作底座）**：
> 1. **植物级冷杉林 + 士兵厚织羊毛与战损精钢 PBR（`tools/g4_pipeline/build_r2_foliage_and_soldier_pbr.py`）**：
>    - 基于 G4 `Z-Image-Turbo` (Apache-2.0) + `Marigold Normals v0-1 / IID Appearance v1-1` (Apache-2.0) 产出零白边 `spruce_bough_alpha.png`（全山谷 552 株冷杉，`pbr_materials.gd` 轻量 mipmap Alpha-Scissor 护航 RX 590 帧率）、厚织羊毛 `cloak_wool_{albedo,normal}.jpg`（调校为沉稳中世纪深海蓝与暗猩红）、战损锤纹精钢 `nord_steel_{albedo,normal,orm}.jpg` 与锁子甲纹理，全面接入 `benchmark_soldier.gd`。
> 2. **新增 4 件 AAA 雕塑 3D 场景道具 + 全量 11 件 G4 道具补齐 Marigold 法线与 ORM 贴图（`tools/g4_pipeline/pack_r2_pbr_and_clean_4props.py`）**：
>    - G4 `TRELLIS-image-large` (MIT) 雕刻 + Blender 5.2.5 LTS 清洗零告警验证上线：`medkit_chest_hero.glb`（`siege_loot.gd` 红十字铁箍急救箱）、`stone_brazier_hero.glb`（`nord_court.gd` 与 `nord_siege.gd` 内城雕石火盆）、`weapon_rack_hero.glb`（演武堂与内城兵器架）、`supply_cart_hero.glb`（`world_builder.gd` 山谷大营与内城辎重车）；同时为全部 11 件 G4 道具统一补齐 Marigold 法线 + 微浮雕 + ORM 打包。
> 3. **320 人黑铁暗红远景攻城大军 + 山谷营地篝火 + ACES 影调调校**：修正 `marching_host.gd` / `ranks.gdshader` 线性色彩偏粉问题；`nord_siege.gd` / `nord_menu.gd` 为 3 处山谷石灶加入跳动篝火；`world_builder.gd` 优化 ACES 光照与远山雾效。
> 4. **全套 5 张 1080p Steam 商店实机截图 + 3 套油画宣传封面**：`tests/capture_v290_visuals_and_steam.gd` 重拍 `Steam_Store_Kit/screenshots/01..05`（全目视终审通过）；`tools/g4_pipeline/build_promo_covers.ps1` 产出 `Steam_Store_Kit/promo_art/` 的 itch 封面 (`630×500`)、B站/YouTube 视频封面 (`1920×1080`) 与 Steam 活动横幅 (`1920×622`)。
> - **v2.9.0 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`359.38 MB`** / `376,832,284` bytes，SHA-256：**`8BB34ABC3838E9E85592C706F038EA682B91BEE4392F04E9DDA4E790A7B78C97`**）；
> - **v2.9.0 正式包全量 13 套 DX12 验收（`TOTAL_ENGINE_ERRORS=0`）**：`IronBastion3D.exe` Exit 0；`--main-pack` 跑通 `verify_v286_g4_visual_qa.gd`（PASS）+ `test_v280_packed_smoke.gd`（**8/8**）+ `test_v287_walls.gd`（**16/16**）+ `test_v287_gym_precision.gd`（**13/13**）+ `qa_siege_motion.gd`（**PASS / 0 fail**）+ `qa_siege_impacts.gd`（**20/20**）+ `playtest_1p_live_session.gd`（**12/12**）+ `test_v286_user_fixes.gd`（**11/11**）+ `test_v285_freecam_cinema.gd`（**3/3**）+ `test_v282_crash_and_choke.gd`（**7/7**）+ `test_v283_custom_and_arrows.gd`（**12/12**，79 人无尽挂机同机 `Silvia3D` 并发下 **`57.76 FPS`**）+ `test_v272_breach_and_volley.gd`（18/18 全部玩法通关：3 波完胜 `140.2s / 220 斩`，内城翻盘 `30.5s / 38 斩`，同机 `Silvia3D` 并发下 64 人双齐射 `55.03–56.35 FPS` / 80 人 `50.49 FPS`，全程 0 引擎报错）。

---

> **2026-12-17 · v2.8.6 Demo Colab G4 音画升维与 Steam 商店视觉交付（完整保留 v2.8.5 实体城墙/1P 精准砍射与 GPT v2.8.4 动作底座；原版音画备份于 `D:\AGY_Workspace\_backups\v285_pre_g4_20261217\`）**：
> 1. **100% 免 HF Token / MIT & Apache-2.0 商用合规云端批产（170/170 完产归档于 `G:\我的云端硬盘\H3_Batch\IronBastion_G4\`）**：
>    - 通过 `tools/g4_pipeline/run_g4_asset_factory.py` 在 Colab Pro+ G4（Blackwell 96GB）以 Python 3.11 隔离虚拟环境产出 12 首 `ACE-Step 1.5` (MIT) 管弦交响母带、48 条 `EzAudio s3_xl` (MIT) 战斗拟音、48 条 `Qwen3-TTS-1.7B-VoiceDesign` (Apache-2.0) 中英双语指挥官语音、36 张 `Z-Image-Turbo` (Apache-2.0) 商店主视觉/概念/纹章、12 个 `TRELLIS-image-large` (MIT) 带贴图 3D 模型。
> 2. **母带级交响配乐 + 重制战斗拟音 + 中英双语指挥官战场口令（`tools/g4_pipeline/master_g4_audio.py` + `scripts/audio_mgr.gd`）**：
>    - 4 首完整交响乐 OGG（`-q:a 6`，合计 `337.5s` / `7.6 MB`，2.5s 无缝循环交叉淡化）：`bgm_menu.ogg` (87.5s)、`bgm_wall.ogg` (117.5s)、`bgm_courtyard.ogg` (87.5s)、`bgm_victory.ogg` (45.0s)，替代旧合成 WAV；
>    - 42 条零延迟裁切战斗与 1P 拟音（新增 `arrow_storm_whoosh_0..2.mp3` 与 `oil_pour_roar_0..1.mp3`）+ 无缝循环 `battle_ambience.ogg`；
>    - 48 句中英双语指挥官呐喊（`assets/audio/voices/cmd_zh/` + `cmd_en/`）经 `AudioManager.play_commander()` 独立通道随 `GameSettings.is_en()` 自动切语种，完整接入 `siege_director.gd` 与 `nord_siege.gd` 全部 12 类战场事件（开战、换波、齐射、滚油、守墙/冲锋/回防、城破退守内城、完美弹反、倒地、胜负）。
> 3. **严格目视 QA + Blender 5.2.5 清洗接入 7 件 AAA 3D 场景道具（`tools/g4_pipeline/export_approved_g4_meshes.py`，总计 `1.37 MB` / 0 告警）**：
>    - 剔除 3 件有薄刃/支架瑕疵的生成模型（完整保留 GPT 校准 `nord_sword.gltf`、物理弯曲战弓、原铁火盆及原生高匹配度盾牌/竖旗/1P护臂贴图，确保零降级）；
>    - 接入 7 件高质感道具并经 6 机位 live DX12 截屏逐帧核验朝向与贴地：`training_dummy_hero.glb`（`character_gym.gd` 铁盔红心靶人）、`arrow_barrel_hero.glb` 与 `oil_cauldron_hero.glb`（`siege_loot.gd` 橡木箭桶与锻铁三脚架滚油大锅）、`gate_stone_crest.glb`（`world_builder.gd` 上层门楼大厅与内城主堡巨型石雕冰原狼纹章）、以及山谷攻城营地 `siege_tent.glb` / `pavise_barricade.glb` / `chevaux_stakes.glb`。
> 4. **全套 7 张官方 Steamworks 商店头图 + 透明 AI 披露就绪（`Steam_Store_Kit/capsules/`）**：
>    - 通过 `tools/g4_pipeline/build_steam_capsules.ps1` 生成全部 7 张商用合规标准 PNG（`header_capsule_920x430`、`small_capsule_462x174`、`main_capsule_1232x706`、`vertical_capsule_748x896`、`library_capsule_600x900`、无文字 `library_hero_3840x1240`、透明底 `library_logo_1280x720`），同步更新游戏内鸣谢弹窗（`game_settings.gd`）、`开始游戏说明.txt` 与 `Steam_Store_Kit/STEAM_DEMO_LAUNCH_KIT.md`。
> - **v2.8.6 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`338.17 MB`** / `354,600,332` bytes，SHA-256：**`E9BC079AE5D0DCFD359DE25BF14B20420704814DE3B236F1CC1BA7AFF41F1F45`**）；
> - **v2.8.6 正式包全量 13 套 DX12 验收（`TOTAL_ENGINE_ERRORS=0`）**：`IronBastion3D.exe` Exit 0；`--main-pack` 跑通 `verify_v286_g4_visual_qa.gd`（`bgm=4/4 sfx_new=true cmd_zh=12/12 cmd_en=12/12 fails=0`）+ `test_v280_packed_smoke.gd`（**8/8**）+ `test_v287_walls.gd`（**16/16**）+ `test_v287_gym_precision.gd`（**13/13**）+ `qa_siege_motion.gd`（**PASS / 0 fail**）+ `qa_siege_impacts.gd`（**20/20**）+ `playtest_1p_live_session.gd`（**12/12**，`112 FPS`）+ `test_v286_user_fixes.gd`（**11/11**）+ `test_v285_freecam_cinema.gd`（**3/3**）+ `test_v282_crash_and_choke.gd`（**7/7**）+ `test_v283_custom_and_arrows.gd`（**12/12**，79 人无尽挂机 **`60.10 FPS / P95 20.07 ms`**）+ `test_v272_breach_and_volley.gd`（18/18 全部玩法逻辑通关：3 波完胜 `137.5s / 220 斩`，内城翻盘 `22.6s / 38 斩`，同机 `Silvia3D` 并发下 64 人极限齐射 `56.12 FPS` / 80 人 `49.15 FPS`，较 v2.8.5 更快且全程 0 引擎报错）。

---

> **2026-12-17 · v2.8.5 Demo 实机反馈精修（完整保留 GPT v2.8.4 动作底座，新增实体城墙 + 老滚级 1P 砍射精准校准）**：
> 1. **实体城墙防穿墙 + 可翻越齐腰女墙 + 全路径畅通核验**：
>    - `tools/sculpt_fortress.py` 重建并重导出 `assets/models/fortress/iron_bastion_fortress.glb`（双门楼圆塔后移至 `x=±5.6, z=-4.55` 让出 `2.66m` 完整走廊、视觉封死两侧废弃旧梯口、东西最高角楼避开斜坡口并补齐 9 面齐腰石护墙）；
>    - `scripts/world_builder.gd` 全面对齐碰撞体：前女墙（`z=+0.16, h=0.76m`）、后护栏（`z=-5.25, h=0.80m`）、1:1 圆柱形双门楼塔碰撞（`r=1.68m`）、双侧角楼 9 面可翻越石护墙（`h=0.78m`）、零台阶差 `0.000m` 对齐双侧 35° 角楼斜坡、实心内城主堡与东西院墙。`test_v287_walls.gd` **16/16 ALL PASS**（全石墙 100% 不可穿墙、前后及角楼女墙均可 `Space+W` 跳翻或跃下、走廊与东西塔上下坡零卡死）。
> 2. **保留 GPT v2.8.4 动作架构 + 全身生物力学重制 1P 挥砍与解剖锁腕（二轮彻底精修）**：
>    - 完整保留 `CombatAction.get_fp_u()`、`NordFPRig._draw_edge()`、`blade_contact()`、`FP_VIEWMODEL_SCALE = 0.24 / BOW_VIEWMODEL_SCALE = 0.40` 与 `NordWeapons.update_flight_visual()`；
>    - `tools/nord52/bake_fp_anims.py` 新增 `Spine` 躯干扭转俯仰联动、2-Pass 前臂耦合锁腕 `solve_sword_arm()` 与球面圆弧插值 `_slerp_dir_keys()`，`nord_fp_rig.gd` 剑刃护手对齐指关节（`rotation.y = 0.08`），重烘 `assets/nord52/fp_arms.gltf` 实现真正大开大合可出画的横斜斩、反手斩、大撩斩与大力上劈下砍重斩（手腕自然挺直不反折不脱手）；通过 `qa_siege_motion.gd`（`slash_1 0.6px / slash_2 15.8px / slash_3 11.2px / heavy 16.5px / failures=0`）与 `qa_siege_impacts.gd`（`20/20 PASS`）。
> 3. **演武堂（`CharacterGym`）与实战 1P/3P 砍击、射箭精准度全面校准**：
>    - `scripts/character_gym.gd` 开启 1P/3P 自由鼠标瞄准（`Tab`/`Esc` 释放光标点左侧面板，点击画面恢复）；近战改为 3D 准星射线优先 + 严格俯仰 `±30°` 3D 劈砍锥（`scripts/siege/nord_siege.gd` 同步升级），支持精准接触点火花与爆头暴击，侧视 `48°` / 仰望 `45°` 彻底挥空不误中；修正长按重劈双音效并补齐重劈前冲步进；
>    - `scripts/character_gym.gd` + `scripts/siege/siege_player.gd` + `scripts/nord_fp_rig.gd` 全面采用实时测距 + 精确世界重力零误差归零与 3D 持箭实时视距收敛，演武堂实测 1P 视觉箭尖误差 **`0.00°`**、6.2m 满弓落点误差 **`0.0007m`**、半拉弓 **`0.0013m`**、3P 满弓 **`0.0012m`**。
> 4. **零 Token Colab G4 资产升维流水线就绪（`docs/G4_ASSET_UPGRADE_PLAN.md`）**：已产出免 HF Token 的 `tools/g4_pipeline/Colab_G4_IronBastion_AssetFactory.ipynb`（全 MIT/Apache-2.0 商用合规：`ACE-Step 1.5` + `OpenSound/EzAudio` + `Qwen3-TTS VoiceDesign` + `FLUX.1-schnell` + `TRELLIS.2-4B/TripoSG` + `Marigold v0-1`）、`iron_bastion_g4_jobs.json` 及本地 `process_g4_audio.py` / `clean_g4_meshes.py`，并已同步至 `G:\我的云端硬盘\H3_Batch\`。
> - **v2.8.5 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`328.06 MB`** / `343,991,444` bytes，SHA-256：**`2127A93C00460CC5A08A6BADC0763AE592265F3802F8069561F093ACED51F931`**）；
> - **v2.8.5 正式包全量 DX12 验收（`TOTAL_ENGINE_ERRORS=0`）**：`IronBastion3D.exe` Exit 0；`--main-pack` 跑通 `test_v287_walls.gd`（**16/16**）+ `test_v287_gym_precision.gd`（**13/13**）+ `qa_siege_motion.gd`（**PASS**）+ `qa_siege_impacts.gd`（**20/20**）+ `playtest_1p_live_session.gd`（**12/12**）+ `test_v286_user_fixes.gd`（**11/11**）+ `test_v285_freecam_cinema.gd`（**3/3**）+ `test_v283_custom_and_arrows.gd`（**12/12**，`55.04 FPS`）+ `test_v282_crash_and_choke.gd`（**7/7**）+ `test_v280_packed_smoke.gd`（**8/8**）+ `test_v272_breach_and_volley.gd`（18/18 全部玩法通关：3 波完胜 `136.1s`，内城翻盘 `34.3s`；测试期间因同机 `Silvia3D` DX12 并发，极限齐射帧率偏低约 10 FPS，外发 ZIP 另行维护）。

> **v2.8.4 本地正式包（历史记录）**　先读 [动作修正、复测命令与实测记录](docs/V2_8_4_MOTION.md)。已重烘第一人称剑盾，校准接触时机，修正飞箭尾迹、弓手侧身俯仰、受击和移动步频。前一版恢复资料在 `D:\AGY_Workspace\_backups\ib283_pre_motion_1217`。64 人档实测 62.18 FPS，80 人档 49.65 FPS 仍低于 52 FPS。以下为更早历史记录。

> **2026-12-17 · v2.8.3 Demo 实机反馈 3 项核心精修交付（基于 v2.8.2）**：
> 1. **根治残敌卡波 + 三层防卡波保险（红菱追踪 / 自动召回与溃逃 / `[K]` 一键肃清）**：彻底移除已废弃的 `gate_breacher` 推门陷阱（此前 5 名攻军会被推到紧闭城门下并禁爬梯）、为包含弓手在内的所有移动兵种开启通用防卡位绕障、把最后 1–3 名红军牵引至正面开阔区，并新增三层兜底：① 仅剩 1–3 名残敌时 HUD 渲染穿墙可见的红色菱形定位标与距离；② 滞留 `7s` 自动传送召回正前方开阔地、`18s` 自动触发残敌溃逃过波（零软锁）；③ 新增 `[K]` 快捷键（`siege_clear_straggler`）随时一键强制肃清卡位残敌。
> 2. **1P 弓箭朝向与弹道精准校准（`-54.5° → 0.02°`）**：`nord_fp_rig.gd` 在 `update_bow_state()` 中加入 `NordFPRig` 相机空间精确准星收敛，并在 `_apply_pose_to_skeleton()` 中同步刷新 `LeftHand`/`RightHand` `BoneAttachment3D` 消除 1 帧延迟；`siege_player.gd` + `character_gym.gd` 消除 1P 出箭横向偏移并同时对地形与活体（Layer `1 | 4`）做射线汇聚与相机上方向 20m 归零。实测平射 / 鹰眼聚焦 / `-45°` 陡俯射均保持 **`yaw = -0.02° / pitch = +0.05° / 30m 偏差 0.0px`**，20m 实射弹道误差 **`横向 0.0000m / 纵向 0.0210m`**。
> 3. **东西两座最高侧翼角楼驻守全黑兜帽神射手**：`benchmark_soldier.gd` 新增尖顶黑帽网格 `BlackRangerHood`（全 LOD 可见、隐藏下方头发防穿模）与全套黑曜石暗影配色（披风/内衬/皮甲/裤靴/LOD2 黑化，独立缓存键 `"|K"` 不污染常规蓝军）；`siege_director.gd` 在两座最高角楼（`x = ±32m, y = 12.2m`）错开火盆与垛口布防 **4–6 名**黑帽塔楼神射手（48 人档 `2+2`、64/80 人档 `3+3`，常态 55% 火箭 / `[F]` 齐射 100% 火箭），并放宽攻军沿 `±25.8` 斜坡清剿塔楼的高度差阈值。
> - **v2.8.3 Demo 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`327.98 MB`** / `343,908,628` bytes，SHA-256：**`751C560F2031B9BCF87817D26E4E1EF72EBE30AA134C9F166824C6739A4A0FDA`**）；`开始游戏说明.txt` 已同步更新至 v2.8.3（含 `[K]` 按键说明）。
> - **v2.8.3 Demo 正式包全量 DX12 验收（`TOTAL_ENGINE_ERRORS=0`）**：
>   - `IronBastion3D.exe --rendering-driver d3d12 --quit-after 120`：**Exit 0**；
>   - 正式包 `--main-pack` 跑通：`test_v286_user_fixes.gd`（**11/11**）+ `test_v285_freecam_cinema.gd`（**3/3**）+ `test_v284_visual_quality.gd`（**4/4**，64 人 **`63.60 FPS`** / 80 人 **`55.32 FPS`** / 79 人挂机 **`54.69 FPS`**）+ `test_v283_custom_and_arrows.gd`（**12/12**，79 人挂机 **`56.54 FPS / P95 25.27ms`**）+ `test_v282_crash_and_choke.gd`（**7/7**）+ `test_v280_packed_smoke.gd`（**8/8**）+ `playtest_1p_live_session.gd`（**12/12**，鹰眼/陡俯射 `0.03°` / 弦尾 `0.0006m`）+ `test_v272_breach_and_volley.gd`（18/18 全部玩法通关：64 人 3 波完胜 `127.6s / 220 斩 / max_quiet 8.0s`，内城翻盘 `28.1s / max_quiet 2.7s`；因 5 名原卡门红军全部真实投入爬梯交战，连续双齐射极限帧率为 64 人 **`62.42 FPS`** / 80 人 **`52.34 FPS`**）。

---

## v2.8.2 历史交付记录（自定义兵力/无尽沙盒 + 远距万箭齐发 + 公开免费版发布）

> **2026-12-15 · v2.8.2 Demo 远距万箭齐发、守军持续增援、自定义兵力与无尽挂机观战交付（基于 v2.8.1）**：
> 1. **远距高抛「万箭齐发」视觉与弹道强化**：`siege_arrows.gd` 上调 `MAX_ACTIVE = 420`、箭矢飞行寿命 `4.2s → 7.8s`、加长发光拖尾（`1.95m` + `0.30` 箭尖火舌 + 齐射箭落地燃烧）；`siege_unit.gd` 弓手射程放宽至 `88m`、高抛弹道（`spd = 23.0` 齐射 / `31.0` 常态，`flight_t <= 3.40s`）、守军火箭比例提至 `34%`（攻军 `16%`）；`siege_director.gd` 攻城波次延伸至开阔山谷（`z = 20..36m`）并升级 `[F]` 为两波错拍城墙+箭楼火焰齐射（同屏高达 `37` 支火箭）；`siege_player.gd` 主控瞄准测距放宽至 `120m`。
> 2. **守城蓝军局中持续增援（比攻军更慢更少）**：标准 48/64/80 档分别配备 `+16 / +22 / +28` 蓝军援军池（`6.8 / 6.0 / 5.2s` 刷新冷却，显著慢于红军），从内城东西橡木梯口交替登场补位（优先补盾墙、再补弓手）；顶部 HUD 实时显示 `🔵蓝守 21+22` 或 `+∞`。
> 3. **主菜单双语【自定义人数与无尽观战】沙盒**：`game_settings.gd` + `nord_menu.gd` 新增可持久化的蓝红双方同场人数（蓝 `4–40` / 红 `8–64`）与总刷新兵力（有限或 `∞` 无限刷新）配置面板，扩展城墙站位至 `12` 盾墙近战 + `28` 城墙弓手；内置 4 套一键预设（**标准守城 20v43** / **硬核以少胜多 10v48** / **挂机观战·无限 28v50 ∞，自动每 18s 触发全城齐射** / **孤城无尽尸潮 16v54 ∞**）及 RX 590 帧率区间提示。
> 4. **根治无尽激战 DX12 描述符堆溢出**：`nord_fire.gd` 与 `vfx_mgr.gd` 全部粒子（烟雾、火团、血雾、刀光、滚油焰）改为启动预分配的共享材质池，彻底消灭运行期 `Material.new()` 分配与 `RESOURCES descriptor heap` 报错，并同步上调 `project.godot` `max_resource_descriptors=65536`。
> 5. **近景人脸清晰度、整体画质微调与远兵防僵硬（2026-12-15 实机反馈迭代）**：在 Blender 5.2.5 重建 `*_lod1.glb`（`4.2K–5.9K` 三角面，保留完整 2K 人脸贴图 `LOD_Skin` + 眼球 `LOD_Eyes` + 胡须，去除不透明眉毛片防浓眉黑块）；`benchmark_soldier.gd` 为 `LOD1` 提供无 SSS 全屏拖累的轻量 2K 人脸/眼球共享材质；`siege_director.gd` 将 `LOD0`/`LOD1`/阴影预算全部收束至相机视锥内可见角色（12m 内 20/21 可见士兵具备真实五官与眼球）；`siege_unit.gd` 消除可见远兵 `phys_stride × anim_every` 叠乘（山谷远兵动画由 `5 FPS` 提至 `15–30 FPS`）；`world_builder.gd` 收紧近景阴影级联（`split_1=0.14 / 86m`）并抬升暗部人脸通透度（设置页仍可一键开启高画质 SSAO/体积雾/HDR 辉光/4 级阴影）。
> 6. **2026-12-16 免费公开试玩版（Free Demo）发布就绪精修与宣传资产全套落盘**：`nord_siege.gd` + `game_settings.gd` 新增 **`[C]` 上帝自由飞镜观战**（`WASD`/`Space`/`Ctrl`/`Shift`/滚轮变焦，期间仍可下达 `[F]`/`[G]`/`[1/2/3]` 号令）与 **`[F1]` 一键隐藏全 HUD 纯净录屏模式**；`GameSettings.STEAM_STORE_URL` 暂置空以自动隐藏未上架前的 Steam 愿望单占位按钮（主菜单副标题更新为“免费试玩版”，后续拿到 AppID 填回一行即可恢复）；在 `开始游戏说明.txt`、`发布指南与涨粉文案.md` 中补齐 Windows SmartScreen 蓝框提示；全套宣发物料已落盘至 `D:\Games\IronBastion3D\Release_Free_Demo\`（绿色免安装 ZIP `291.15 MB`、30 秒横/竖屏 H.264+AAC 实机宣传片、B 站 16:9 与小红书 3:4 封面图、`00_回来一键发布操作清单.md`）。
> - **v2.8.2 Demo 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`327.97 MB`** / `343,901,780` bytes，SHA-256：**`5403C83F7E977B734BD50DCD8C7B9CD1BCF3018BC26AE88C97E3AAEE782DA887`**）；公开发布压缩包 `D:\Games\IronBastion3D\Release_Free_Demo\IronBastion3D_v2.8.2_FreeDemo_Win64.zip`（**`291.15 MB`** / `305,291,979` bytes，SHA-256：**`F3997F6E6E5B6123361B407E6DB6AA58998FFE71609630BA0E22EB20225C1F24`**）；
> - **v2.8.2 Demo 正式包全量 DX12 验收（65/65 全绿 · `TOTAL_ENGINE_ERRORS=0`）**：
>   - `IronBastion3D.exe --rendering-driver d3d12 --quit-after 150`：**Exit 0**（分发暂存目录实测同 Exit 0）；
>   - 正式包 `--main-pack` 跑通 `test_v285_freecam_cinema.gd`（**3/3**，自由飞镜与净屏录屏全通）+ `test_v284_visual_quality.gd`（**4/4**，12m 内 20/21 真实人脸、64/80/79-AFK 均稳 56–68 FPS）+ `test_v283_custom_and_arrows.gd`（**12/12**，挂机无尽 79 人 **`62.79 FPS / P95 19.05ms`**）+ `test_v282_crash_and_choke.gd`（**7/7**）+ `test_v280_packed_smoke.gd`（**8/8**）+ `playtest_1p_live_session.gd`（**11/11**）+ `test_v272_breach_and_volley.gd`（**20/20**，64 人 **`67.94 FPS / P95 20.86ms`**，80 人 **`55.14 FPS / P95 28.52ms`**，3 波完胜 `130.1s`，内城翻盘 `32.2s`），**全部 0 ERROR**。

---

## v2.8.1 历史交付记录（老滚风第一人称控制重制 + 崩溃/窄梯急修）

> **2026-12-15 · v2.8.1 Demo 第一人称控制与老滚手感迭代交付（基于 v2.8.0；可恢复基线 `D:\AGY_Workspace\_backups\v280_baseline_20261215\`）**：经过 6 轮「实机试玩 → 逐帧看图诊断 → 改进 → 再验证」闭环，全面升级第一人称操控与战斗手感：
> 1. **零穿模 1P 视角与个人空间气泡**：`nord_fp_rig.gd` 启用透视等比近景防穿模缩放（`FP_VIEWMODEL_SCALE = 0.40` 配合 `cam.near = 0.032`），使 1P 手臂/剑/盾/弓严格位于 `0.34m` Jolt 胶囊体内，贴石墙/垛口/敌盾均零穿模；同步修复外部同步动作时 `_smooth_sprint` 不衰减的 Bug，升级二阶弹簧鼠标/横移/起落惯性并缩小待机持盾遮挡比例；`siege_unit.gd` 强化 `1.24m` 个人近战气泡与贴近速度钳制，解决 1P 混战敌军贴脸穿进镜头问题。
> 2. **重量感移动、第 1 帧即时起跳、丝滑下楼与 10 套原创 1P 拟音**：`siege_player.gd` 重写有重量感的起停加减速（15.5/18.5/s）、方向速度权重（前 100% / 侧 88% / 后 76%）、仅前向疾跑、8 字步态横移微倾；`benchmark_soldier.gd` 新增 `trigger_instant_jump()` 将空格起跳延迟由 **`233.4ms` 降至 `16.7ms`**（含 `0.11s` 土狼时间与起跳缓冲）；新增下坡胶着接地与世界空间眼高平滑（联合修正 `world_builder.gd` 内城橡木梯顶对齐），内城 42.7° 下楼由 **`22` 腾空帧 / `0.114m` 垂直砸落** 优化为 **`0` 腾空帧 / `0.044m` 丝滑过渡**；新建 `tools/audio/synth_1p_foley.py` 原创合成 10 份 PCM16 拟音（石砖脚步 4 变体、落地闷响、拔剑清鸣、举弓、完美弹反钢鸣、鹰眼屏息、耐力告警）接入 `audio_mgr.gd`。
> 3. **老滚原生剑盾连战手感（同步至 `character_gym.gd` 演武场）**：`combat_action.gd` 新增 `upgrade_to_heavy()` 与 `can_block_cancel()`；支持 **长按左键 `0.175s` 无缝升级重劈破盾**（含 `+0.56m` 前冲惯性，完整兼容 `Shift+左键` 与轻-轻-长按重劈连段）、`180ms` 连招输入缓冲（零吃键）、命中后右键立即举盾/弹反取消后摇、举盾 FOV 收紧（`68° → 64.5°`）、受击方向镜头偏转与低血边缘脉冲/耐力耗尽闪烁提示。
> 4. **老滚弓箭「鹰眼聚焦」与 1P 原版老滚 5 拉弓构图 1:1 重制**：拉弓自动柔和降敏（`1.0× → 0.80×`），拉弓按住 `Shift` 启动 **鹰眼聚焦**（FOV `56° → 41.5°`、降敏 `0.54×`、抖动抑制 76%、屏息音效、外框聚焦弧与青蓝耐力消耗），满弓触发金色准星闪光确认，同时保留右键安全取消拉弓不浪费箭；对照原版《上古卷轴 5》实机画面在 Blender 5.2.5 完整重制 1P 全 6 段弓箭动画（`tools/nord52/bake_fp_anims.py` + `nord_fp_rig.gd` + `soldier_bow.gd`）：待机时弓轻持左侧（约 32% X）、右手自然垂出视野；起手拉弓（25–50%）弓身顺时针斜压约 `50°` 切入中右、右手**手背朝上**从右下短暂入镜捏弦后拉；满弓时弓身稳停准星右侧 `~33°`、左拳位于准星右下方、箭杆搭于弓身**左侧**（`SHELF_PT_FP = (0.028, 0.044, 0.018)`）由右下斜指正中准星、弓弦退至最右边缘、右手顺势拉至右颊自然出镜，视野彻底通透且平射/鹰眼/45° 俯射全段保持 `0.0000m / 0.0px` 咬弦。
> 5. **根治转场重入空指针崩溃 + `2.4m` 窄梯盾墙堵口防线（2026-12-15 实机反馈急修）**：解析用户实机崩溃转储 `IronBastion3D.exe.19592.dmp` 精准定位 `0xC0000005`（偏移 `0x04bdd260` `Object::get_instance_id()` 空指针读取），系城墙守军全灭后在 `units` / `arrows` 遍历中敌方击倒主控，同步触发 `_on_player_downed() -> start_inner_courtyard_stand()` 缩短/清空原数组导致后续下标越界崩毁；现已为 `siege_director.gd` 加装 `_stepping_units` / `_pending_courtyard_stand` 同帧安全延后切阶段机制、为 `siege_arrows.gd` 加装 `_clear_epoch` 防重入中断、并修正 `nord_siege.gd` 与 `spatial_grid.gd` 全部 `is_instance_valid` 校验顺序。同时将中路主梯由 `4.8m` 收窄为 **`2.4m` 双列攻城梯**（女墙同步收口 `x: -1.46..+1.46`），全部 5–7 名守军近战集中于梯口双排盾墙（`|x| <= 1.82m`，加紧缰绳防弃口追击、强化盾墙格挡与梯顶实体卡位防敌穿人叠堆），两翼 12–17 名弓手退清城楼视野，实现梯口死堵、弓手持续输出。
> - **v2.8.1 Demo 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`328.12 MB`** / `344,063,108` bytes，SHA-256：**`109DE105F3F6DF0BFBBF180ED21D9858F30BA9B8661B3592242D09319BDD285A`**）；
> - **v2.8.1 Demo 正式包全量 DX12 验收（46/46 全绿）**（`D:\AGY_Workspace\_runtime\iron_bastion_bench\v285_fp_skyrim\`）：
>   - `IronBastion3D.exe --rendering-driver d3d12 --quit-after 150`：**Exit 0**；
>   - 正式包 `--main-pack` 跑通 `test_v282_crash_and_choke.gd`：**7/7 PASS · Exit 0**（近战与弓箭中循环击倒转场 0 崩毁、2.4m 窄梯 25s 零漏兵、13–14 名弓手满编持续输出）；
>   - 正式包 `--main-pack` 跑通 `test_v280_packed_smoke.gd`：**8/8 PASS · Exit 0**；
>   - 正式包 `--main-pack` 跑通 `playtest_1p_live_session.gd`：**11/11 PASS · Exit 0**（演武场+实战双通，鹰眼与 45° 陡俯射均 `0.0000m/0.0px` 咬弦）；
>   - 正式包 `--main-pack` 跑通 `test_v272_breach_and_volley.gd`：**20/20 PASS · Exit 0**（64 人 3 波完胜 `117.4s / 220 斩 / max_quiet 6.1s`，内城翻盘 `59.3s`，RX 590 1600×900 齐射混战 **64 人 `73.50 FPS / P95 20.21ms`** · **80 人 `69.92 FPS / P95 19.24ms`**）。

---

## v2.8.0 历史交付记录（Steam 免费试玩与合规底座）

> **2026-12-15 · v2.8.0 Demo Steam 上架前合规、双语、原创配乐与商店资料包交付（基于 v2.7.2）**：
> 1. **版权与商用合规清零**：删除 `19.5 MB` Windows 私有字体 `cjk_ui.ttc`，替换为 **SIL OFL 1.1 开源字体 `assets/fonts/NotoSansSC-Medium.otf`**（`8.34 MB` + `OFL_NotoSansSC.txt`）；清理 `project.godot`、`export_presets.cfg`、菜单、HUD、武器/兵种名与 `开始游戏说明.txt` 中的全部第三方商标词；主菜单新增【鸣谢与开源许可 / Credits & Licenses】面板（完整列出 Godot/Jolt/Blender/Poly Haven/HaelDB/Noto Sans SC 许可与开发期 AI 辅助贴图披露）。
> 2. **完整中英双语（ZH / EN）与 Steam Demo 设置体验**：`game_settings.gd` 首启自动检测系统语言，主菜单与局内暂停页均支持一键切换，覆盖主菜单、设置、鸣谢、两阶段守城 HUD/号令/播报/倒地/结算、战利品与 `character_gym.gd` 演武场全量双语；新增显示模式切换（窗口 `1600×900` / 无边框 / 独占全屏）及主菜单+战报页 `★ Steam 愿望单` 入口（`GameSettings.STEAM_STORE_URL`，拿到 AppID 后改 1 行即可直达商店页）。
> 3. **100% 原创中世纪无缝循环配乐（修复 QOA 循环崩溃坑）**：新建 `tools/audio/compose_siege_bgm.py` 本地合成 4 首原创音轨（`bgm_menu.wav` / `bgm_wall.wav` / `bgm_courtyard.wav` / `bgm_victory.wav`），挂接独立 `"Music"` AudioBus 与设置页配乐音量滑块；在正式包回归中精准捕获并根治了 Godot 4.8 默认 QOA 压缩 WAV 运行时修改 `loop_end` 导致 16s 循环点原生崩溃的隐患（已改为无损 PCM16 `compress/mode=0` + 原生 `edit/loop_mode=2` 导入循环点，零运行时篡改）。
> 4. **平滑单缺口 64 人 LOD 预算悬崖**：`siege_director.gd` 将中密预算阈值由 `55` 调整为 `46`（高密 `66`），消除 64 人档齐射杀至 53 人时瞬间跳回宽预算掉帧的悬崖。
> 5. **Steam 商店页全套资料包**：`D:\Games\IronBastion3D\Steam_Store_Kit\STEAM_DEMO_LAUNCH_KIT.md`（可直接复制的中英商店文案/BBCode、基于 RX 590 实测的系统配置、Steam AI 披露标准答复、头图尺寸清单与 SteamPipe 上传脚本模板）+ 5 张 1920×1080 实机商店截图（`Steam_Store_Kit/screenshots/01..05`）。
> - **v2.8.0 Demo 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`327.99 MB`** / `343,917,824` bytes，SHA-256：**`28F5B996EDD552C589D848151F05EAC64F13185D3BF2B25AFA903BB796008A0F`**）；
> - **v2.8.0 Demo 正式包全量 DX12 验收**（`D:\AGY_Workspace\_runtime\iron_bastion_bench\v28_demo\`）：
>   - `IronBastion3D.exe --rendering-driver d3d12 --resolution 1600x900 --quit-after 60`：**Exit 0**；
>   - 正式包 `--main-pack` 跑通 `test_v280_packed_smoke.gd`：**8/8 PASS · fails=0 · Exit 0**（OFL 字体、Music Bus、4 首 BGM、中英切换、鸣谢、英文演武场全通）；
>   - 正式包 `--main-pack` 跑通 `test_v272_breach_and_volley.gd`：**20/20 PASS · fails=0 · Exit 0**（64 人 3 波城墙完胜 `114.9s / 220 斩 / max_quiet 4.6s`，内城翻盘 `73.3s / 38 斩`，`[F]` 同屏 `22` 支火箭，64 人单缺口齐射混战 **`65.82 FPS / P95 24.94ms`**，80 人 **`56.09–67.93 FPS`**）；
>   - 源码 1080p DX12 验证 `test_v280_steam_demo.gd`：**11/11 PASS · fails=0 · Exit 0**，全部 5 张商店截图 + 演武场/鸣谢/设置/结算截图均经人工视觉审验无误。

---

## v2.7.2 历史交付记录（单中路宽梯·万箭齐发两阶段守城版）

> **2026-12-15 · v2.7.2 实战反馈迭代交付（基于 v2.7.0–v2.7.1）**：响应用户实机试玩提出的 3 项核心改进并根治两项底层物理/拥堵瓶颈：
> 1. **城墙全灭后主控倒地即刻转入第二阶段**：`nord_siege.gd` `_on_player_downed()` 与 `siege_director.gd` `step()` 均在 `siege_phase == "wall" and wall_def_living == 0 and (player.dead or player.downed)` 时 0 帧直接触发 `start_inner_courtyard_stand()`（隐藏倒地条、满状态重生于内城王旗前），彻底消除空城墙倒地无限自救；蓝军尚存时仍支持队友救援/自救与阵亡观战 `[Space]` 跳过。
> 2. **3 梯合一为中央 4.8m 加宽 4 列主攻梯 + 多弓少盾「万箭齐发」阵**：`world_builder.gd` 移除东西侧梯并封固两翼 `0.72m` 女墙（兼顾防走落与俯射无遮挡）；蓝军编制重构为 `48: 5m+12a` / `64(默认): 6m+14a` / `80: 7m+17a`（内城禁卫同步 `5m+6a / 6m+8a / 7m+10a`），`SiegeArrows.MAX_ACTIVE = 240`；`[F]` 齐射改为 `0.14s` 高抛同步火焰箭幕（`21` 支火箭同屏划破天际，单箭 `40` 伤+灼烧；平时环境箭 `12` 伤 + 15% 火箭，红盾举盾斜角 `front_dot >= 0.24` 格挡插箭，兼顾万箭齐发视觉与梯口近战压迫感）。
> 3. **根治 41° 斜坡爬梯减速 6.5× 顽疾 + 单缺口混战 Top-N 帧率预算**：`siege_unit.gd` 在斜坡上按地面法线投影切向速度并启用 `floor_constant_speed = true` + 解限 `ts <= 4.2`，爬梯实速由卡死的 `0.42 m/s` 恢复为顺滑 `2.35 m/s`（零梯脚堆积）；配合 `siege_director.gd` Top-N `full_hz`/`LOD1` 预算与 `spatial_grid.gd` 10 邻上限，单缺口 40–55 名红军贴脸混战仍稳居 60–75 FPS。
> - **v2.7.2 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`331.16 MB`** / `347,248,448` bytes，SHA-256：**`52DDDC16E1D20AFFD9718F634F0EACEDA94FC8F4B77A932A4910AADF0F39C067`**）；
> - **v2.7.2 正式包 DX12 实机验收**（`D:\AGY_Workspace\_runtime\iron_bastion_bench\v27_scale\`）：
>   - `IronBastion3D.exe --rendering-driver d3d12 --quit-after 60` **Exit 0**；
>   - 正式包 `--main-pack` 跑通 `test_v272_breach_and_volley.gd` **20/20 PASS · 0 FAIL · 0 ERROR**：
>     - 0 守军+主控倒地即转内城（BugFix A/B 双通）、`[F]` 同屏 `21` 支火箭；
>     - AFK 45s 攻城压力 `peak_red_on_wall = 31`（蓝军 `0/20`，可真实打穿城墙）；
>     - 64 人 Phase 1 完整 3 波城墙完胜 `114.9s / 220 斩 / max_quiet 6.8s`（零拥堵僵持）；
>     - 64 人 Phase 2 多弓禁卫内城翻盘 `57.0s / 38 斩 / max_quiet 7.8s`；
>     - RX 590 (1600×900 DX12) 单缺口混战+连续齐射实时帧率：**64 人 `73.81 FPS (P95 19.13ms)`** · **80 人 `62.08 FPS (P95 26.40ms)`**；
>   - 实机截图：`v272_single_center_breach.png`、`v272_arrow_storm_volley.png`、`v272_phase2_courtyard_archers.png`。

---

## v2.7.1 历史交付记录（两阶段攻防底座）

> **2026-12-14 · v2.7.1 增量交付说明（基于 v2.7.0 高性能底座）**：按用户最新玩法决策，将外城橡木城门改为**常驻实景建筑、不可破坏**（移除城门血条、劈门敌兵、刀痕与被动破门打断），将整场守城重构为清晰的两阶段递进体验：
> 1. **第一阶段 · 城墙血战（`siege_phase = "wall"`）**：全员红军走 3 架云梯 + 谷地弓手对射（滚油 `[G]` 保留用于焚烧中路云梯）；击退全部 3 波即获「🏆 城墙完胜大捷」。
> 2. **城墙观战与自动转场（`wall_spectate`）**：主控在城头阵亡但蓝队仍有活人时，自动进入高空无遮挡全城观战（不提前判负），待城墙蓝军全灭自动转入第二阶段，或按 `[Space]` 立即转场。
> 3. **第二阶段 · 内城守卫战（`siege_phase = "courtyard"`）**：城墙全员（含主控）阵亡后自动触发——外城门仍紧闭不破，红军顺内城东西双侧橡木楼梯（`x = ±11.5`）分批杀入内院；主控满血/满体/满盾/24 箭于王旗前（`(0, 0.1, -8.2)` 面北）重生，率领内城王室禁卫预备队（`48→11 / 64→14 / 80→17` 人，近战 260 HP）依托王旗绝地翻盘（全歼攻城红军即「🏆 内城绝地翻盘」；主控再次阵亡或王旗被 2:1 以上压制/失防占至 100% 则最终战败；倒地主控仍严格计 0 权重）。
> - **v2.7.1 正式包产物**：`D:\Games\IronBastion3D\IronBastion3D.pck`（**`331.16 MB`** / `347,245,776` bytes，SHA-256：**`AB98EDA176B101F4EBE40197376B7621FBE801F6F10D82D95F6E3B3A01E59C8E`**）；
> - **v2.7.1 实机 DX12 验收证据**（`D:\AGY_Workspace\_runtime\iron_bastion_bench\v27_scale\`）：
>   - `IronBastion3D.exe --rendering-driver d3d12 --quit-after 60` **Exit 0**；
>   - 正式包 `--main-pack` 跑通 `test_v271_two_phase.gd` **19/19 PASS · 0 FAIL · 0 ERROR**（内城翻盘 `64.5s / 44 斩 / max_quiet 5.5s`、不干预倒地 0 权重王旗 100% 陷落 `14.2s`、`[Space]` 跳观战、`[R]` 重开归位）；
>   - 64 人默认档 Phase 1 完整 3 波城墙完胜 `test_v271_wall_and_fps.gd`：**`245.2s / 220 斩 / max_quiet 7.2s / gate_hits = 0`**；`48/64/80` 禁卫预备队与 0 劈门全通；
>   - RX 590 (1600×900 DX12) 实时帧率零回退：`64人城墙 102.26 FPS (P95 15.40ms)` · `64人内城 99.58 FPS (P95 15.09ms)` · `80人城墙 86.98 FPS (P95 16.90ms)`；
>   - 4 张实机 DX12 验收截图：`v271_phase1_exterior_gate.png`、`v271_phase1_wall_intact_gate.png`、`v271_wall_spectate.png`、`v271_phase2_inner_courtyard.png`。

---

## v2.7.0 历史性能基线与交付记录（以下为 v2.7.0 全量基准档案）

> **2026-12-13 · v2.7.0 交付完成声明**：严格按 [v2.7 大规模守城开发计划](docs/V2_7_SIEGE_SCALE.md) 与 `REVIEW_v2.6.2.md` 执行完毕。以《骑马与砍杀》大规模攻防流畅度与完整战局推进为唯一主轴，在 **RX 590 (8GB) + Ryzen 5 2600X + 1600×900 DX12 Forward+** 实机上实现 **3.2×–4.5× 帧率跨越**，正式开放 **48 / 64（新默认）/ 80 人**三档经实测通关的真实规模（不虚报人数、不冻结远兵、不降分辨率、不砍齐射），并清零 `REVIEW_v2.6.2.md` 全部 4 项操作/状态缺陷与 `repeat262.log` 第 2 波拉锯僵持。原评审目录（`pm_v250_1213`、`pm_v262_1213`）与双基线快照（`v250_baseline_20261213`、`v262_baseline_20261213`）原封未动。

## 0. v2.7.0 正式包交付产物、SHA-256 与回退路径

- **正式包产物（v2.7.0）**：
  - `D:\Games\IronBastion3D\IronBastion3D.pck`（`v2.7.0`，**`331.16 MB`** / `347,241,344` bytes，SHA-256：**`3124A4D584A4984F86667688FEC769A93E7BD9842B9BBF7AD76CA95C4C5F3F16`**）
  - `D:\Games\IronBastion3D\IronBastion3D.exe`（`99.70 MB`，SHA-256：`582330ED96D4981BC408E6DB5CF2C46033C5E46C43254F229A6AB1EE1711F9EB`）
  - 正式包直测：`--main-pack IronBastion3D.pck` 三场景冒烟（`nord_menu / character_gym / nord_siege`、7 名存活弓手实射齐射、全军 0 悬空）**0 ERROR / 0 告警 / 0 ObjectDB 泄漏**；`IronBastion3D.exe --rendering-driver d3d12 --quit-after 60` **Exit 0**。
- **独立可恢复 v2.6.2 基线快照（回退路径）**：
  - 路径：`D:\AGY_Workspace\_backups\v262_baseline_20261213\`（159 文件，含 `IronBastion3D.pck` SHA-256 `F92B11FA41320E4C34052BF4EDF5956EB2E78A013840BB327E1BAE101CF484D6` 与完整 `SHA256_MANIFEST.txt`）；覆盖回 `D:\Games\IronBastion3D\` 即可 100% 恢复至 v2.6.2。
- **v2.7.0 全量基准日志、验证脚本与截图证据目录**：
  - `D:\AGY_Workspace\_runtime\iron_bastion_bench\v27_scale\`（含 `00_baseline_v262_matrix.log` → `05c_pass2e_80_100.log` → `06_soak60_precheck.log` → `07_full_battles.log` → `08_regressions.log` → `09_packed_v270_matrix.log` / `09b_packed_v270_matrix_48_clean.log` → `10_packed_v270_soak60_3rounds.log`，及 `lod_compare_0_1_2.png`、`v27_menu_scale.png`、`v27_downed_3p_after.png`、`v27_battle_64_crowded.png`、`v27_battle_80_crowded.png`）。

## 0.1 硬件环境与优化前后实机 DX12 性能对照（1600×900 · VSync Mailbox · 均衡画质 · 无截图）

- **测试平台**：`AMD Ryzen 5 2600X (6C/12T)` · `32 GB RAM` · `AMD Radeon RX 590 Series (8 GB VRAM)` · `Godot 4.8.stable DX12 Forward+` · `Jolt Physics (max_physics_steps_per_frame = 2)` · 渲染比例 `1.0` · `1600×900` · 固定种子 `20261213`。
- **核心架构级优化（零画质偷工、零远兵冻结）**：
  1. **O(N) 空间网格 + 单位对象池**：新增 `scripts/siege/spatial_grid.gd`（`SiegeSpatialGrid` 4m 2D 网格，消除 `O(N²)` 分离/索敌与 `O(A×N)` 箭矢遍历）；`siege_unit.gd` / `siege_director.gd` 建立对象池复用 + 破门错峰出生队列（消除 `96–130ms` 破门建构卡顿）；
  2. **AI 22 骨动画树剥离 + 分级节拍**：`nord_motion.gd` 为战场 AI 共享缓存的 `AnimationLibrary` 剥离 30 根微小手指骨轨道（保留主角 1P/3P 与演武场完整 52 骨），配合视锥错峰物理/动画步进、静止接地跳过冗余 Jolt `move_and_slide()`、合并 25 节点箭袋为 1 个共享 `ArrayMesh`、隐藏 AI 口腔 7,120 面隐形牙齿与 5Hz 视线遮挡缓存；
  3. **Blender 5.2.5 真蒙皮多级 LOD（3-surface LOD1 / 2-surface 线性顶点色 LOD2）**：新建 `tools/nord52/build_lods.py` 为全 4 兵种生成 8 份真蒙皮 `.glb`（`*_lod1.glb` ~6.0–7.8k 面 `3` 表面保留金属钢甲 PBR 与蓝红布衣，`*_lod2.glb` ~2.5–3.1k 面 `2` 表面真线性顶点色烘焙 + 蓝红布衣，保留 `HideSeams` 靴底与束带）；镜头前仅近身 Top 3–6 人使用 60k–88k 面 `LOD0` 与实时阴影；
  4. **MultiMesh 合批粒子 + 消除火焰着色器泄漏**：`nord_fire.gd` 修复 `_flame_mats` 强引用泄漏为 6 槽共享着色器库并移除 AI 身上多余动态 `OmniLight3D`；`nord_fire.gd` 与 `vfx_mgr.gd` 将火星/血滴/火花/木屑/燃脂（原最高 650+ 独立 `MeshInstance3D`）全部改为 `MultiMeshInstance3D`（5 个 Draw Call，零逐帧增删节点）。

### (A) 6 场景矩阵对照（v2.6.2 基线 vs v2.7.0 正式包 `IronBastion3D.pck`，`cov95 = 100.0%`）

| 档位 (`守+攻+玩`) | 场景 | v2.6.2 基线 FPS (P95) | v2.7.0 正式包 FPS (P95 / `>50ms`) | 最差 5s 窗口 | 真实人数账本（在场 / 可见 / 交战 / 尸体） |
|---|---|---:|---:|---:|---|
| **48 人** (`17+30+1`) | 01 城头俯瞰 | 35.76 (`36.2ms`) | **117.16** (`14.67ms` / `0.00%`) | 117.02 FPS | 48.0 (`17+30+1`) / 17.4 / 41.0 / 2.7 |
| **48 人** | 02 同场背向 | 72.62 (`19.2ms`) | **119.58** (`15.76ms` / `0.00%`) | 119.01 FPS | 48.0 / 0.0 / 38.9 / 3.8 |
| **48 人** | 03 三梯密集近战 | 33.41 (`38.2ms`) | **113.69** (`14.07ms` / `0.00%`) | 110.59 FPS | 48.0 / 17.4 / 42.8 / 2.5 |
| **48 人** | 04 全城火箭齐射 | 31.48 (`40.6ms`) | **101.36** (`14.72ms` / `0.00%`) | 95.25 FPS | 48.0 / 16.8 / 40.0 / 4.6 |
| **48 人** | 05 快速转身切视角 | 29.66 (`42.5ms`) | **113.65** (`13.67ms` / `0.00%`) | 111.04 FPS | 48.0 / 18.1 / 36.9 / 3.0 |
| **48 人** | 06 破门异步导航增援 | 30.89 (`42.4ms`, max 96ms) | **119.67** (`13.54ms` / `0.00%`) | 119.37 FPS | 50.0 (`18+31+1`) / 14.3 / 40.8 / 2.0 |
| **64 人** (`20+43+1` 默认) | 01 城头俯瞰 | 23.02 (`51.4ms`) | **89.36** (`15.66ms` / `0.22%`) | 85.81 FPS | 64.0 (`20+43+1`) / 24.7 / 51.2 / 3.6 |
| **64 人** | 03 三梯密集近战 | 17.74 (`75.7ms`) | **79.06** (`16.24ms` / `0.13%`) | 77.51 FPS | 64.0 / 24.4 / 52.2 / 4.4 |
| **64 人** | 04 全城火箭齐射 | 18.14 (`70.6ms`) | **70.17** (`17.94ms` / `0.14%`) | 64.27 FPS | 64.0 / 23.3 / 56.2 / 3.8 |
| **64 人** | 05 快速转身切视角 | 18.59 (`65.8ms`) | **76.65** (`17.57ms` / `0.26%`) | 71.51 FPS | 64.0 / 24.6 / 56.2 / 4.9 |
| **64 人** | 06 破门异步导航增援 | 18.56 (`66.7ms`, max 131ms) | **98.13** (`16.23ms` / `0.00%`) | 81.67 FPS | 65.2 (`21+43+1`) / 21.9 / 58.5 / 4.8 |
| **80 人** (`24+55+1` 开放) | 01 城头俯瞰 | 18.83 (`61.9ms`) | **75.04** (`17.40ms` / `0.40%`) | 71.15 FPS | 80.0 (`24+55+1`) / 30.6 / 70.3 / 4.3 |
| **80 人** | 03 三梯密集近战 | 17.05 (`79.1ms`) | **59.68** (`23.59ms` / `0.50%`) | 57.30 FPS | 80.0 / 30.7 / 76.0 / 5.0 |
| **80 人** | 04 全城火箭齐射 | 17.13 (`76.0ms`) | **56.22** (`27.81ms` / `1.07%`) | 50.84 FPS | 80.0 / 30.8 / 70.7 / 5.0 |
| **80 人** | 05 快速转身切视角 | 17.47 (`71.9ms`) | **61.42** (`20.44ms` / `0.16%`) | 56.24 FPS | 80.0 / 32.4 / 65.1 / 4.8 |
| **80 人** | 06 破门异步导航增援 | 17.47 (`74.5ms`, max 129ms) | **88.83** (`20.37ms` / `0.22%`) | 61.84 FPS | 81.2 (`24+56+1`) / 33.6 / 65.6 / 4.9 |

### (B) 正式包 `IronBastion3D.pck` 3 轮 × 60 秒连续稳态长测（30s 预热 + 60s 采样，正常时钟，无截图）

| 档位 (`守+攻+玩`) | R1 FPS | R2 FPS | R3 FPS | **3 轮均值 FPS** | **P95 区间** | **`>50ms` 区间** | **最差 5s 下限** | **在场 (`cov95`)** | 物理耗时 / DC / VRAM | 门槛结论 |
|---|---:|---:|---:|---:|---:|---:|---:|---|---|---|
| **48 人** (`17+30+1`) | 115.85 | 117.46 | 116.12 | **116.48 FPS** | `12.95–14.16ms` | `0.00–0.01%` | **101.97 FPS** | 48.0 (`100.0%`) | `7.5–7.7ms` / 530 DC / 911 MB | **通过**（≥50 / ≤25ms / ≤1%） |
| **64 人** (`20+43+1` 默认) | 91.49 | 98.44 | 97.15 | **95.69 FPS** | `15.23–16.14ms` | `0.00–0.05%` | **75.35 FPS** | 64.0 (`100.0%`) | `9.3–10.2ms` / 596 DC / 961 MB | **通过（设为默认）** |
| **80 人** (`24+55+1` 开放) | 84.02 | 80.06 | 74.87 | **79.65 FPS** | `16.78–18.14ms` | `0.06–0.24%` | **60.14 FPS** | 80.0 (`100.0%`) | `10.8–11.6ms` / 610 DC / 1016 MB | **通过（菜单开放）** |
| *100 人* (`30+69+1` 评估) | 54.10 | — | — | *54.10 FPS (soak)* | *29.38ms* (矩阵梯口 `38.7–49.9ms`) | *0.34%* (矩阵 `1.3–4.8%`) | *43.78 FPS* | 100.0 (`100.0%`) | `13.2–18.9ms` / 756 DC / 1079 MB | **暂不开放**（见 0.4 上限评估） |

## 0.2 规模档位拆解、4 项缺陷清零与完整正常规则战局验证

- **同场规模与整场 3 波兵力解耦（`game_settings.gd` / `nord_menu.gd` / `siege_director.gd`）**：
  - 菜单与暂停设置持久化提供 `48 / 64（推荐默认）/ 80` 三档（单兵属性与标准/老兵难度倍率零暗改）：
    - `48 人`（17守+30攻+1）：标准 3 波 `[36, 48, 60] = 144` / 老兵 `[44, 58, 74] = 176`；
    - `64 人`（20守+43攻+1，新默认）：标准 3 波 `[56, 72, 92] = 220` / 老兵 `[68, 86, 108] = 262`；
    - `80 人`（24守+55攻+1）：标准 3 波 `[72, 96, 120] = 288` / 老兵 `[86, 114, 144] = 344`。
- **清零 `REVIEW_v2.6.2.md` 全部 4 项缺陷 + `repeat262.log` 第 2 波拉锯僵持（`test_v27_bugs_and_shots.gd` 22/22 全绿）**：
  - **Bug A**：`bow_action.gd` `release_draw()` 清空 `_press_buffer_t`（杜绝搭箭松键自动拉弓）；`siege_player.gd` 新增 `release_all_held_inputs()` 接入 `nord_siege.gd` `set_paused(true)` 与窗口失焦通知（杜绝暂停/失焦后粘滞举盾或拉弓）；
  - **Bug B**：`siege_player.gd` 重劈/轻击霸体未被破招时不再覆盖播全身 `reel`（3P 保持 `chop_heavy` 挥砍，仅破招打断或待机受击才播 `reel`）；
  - **Bug C**：`benchmark_soldier.gd` 新增 `downed_pose` 在 3P 实景伏低（`y = -0.66m, pitch = 0.62rad`）并收起武器；`siege_director.gd` 倒地主角不再计入内城王旗守军权重；`siege_player.gd` 新增 `is_actively_reviving` 驱动 HUD，松开 `[E]` 瞬间撤销「流血已暂停」并恢复流血倒计时，同时去重倒地提示、柔化红屏；
  - **Bug D**：`nord_siege.gd` 与 `siege_director.gd` 在 `battle_result != ""` 时立即冻结全部战斗/伤害/刷兵，结算后 8 秒零数据漂移，`[R]` 一键解冻重开；
  - **第 2 波拉锯根治**：`siege_unit.gd` 统一 3 段避障直线进门走廊（`_steer_through_open_gate`，解决破门攻军与进院弓手卡在中路云梯侧栏 `x=±2.4, z=3.2..6.2`）、解除内院守军 `z > -5.5` 折返死锁、收紧近战高度差至 `1.65m` 并延长脱困冲量至 `0.45s`、城门未破波尾弓手移至无遮挡谷地射击带——`repeat262` 同款 6 残兵回归场景由 **98 秒零击杀** 缩短至 **13.9 秒清零**。
- **正常规则完整战局验证（零压测补兵，`07_full_battles.log` + `08_regressions.log`）**：
  - **48 人完整 3 波胜利**：`200.2s`，`peak_live = 51 (18+32+1)`，`kills = 146 (个44/令18/友84)`，`climbers = 29`，`volleys = 17 (orders=102, shots=102)`，**`max_quiet = 15.4s`**；
  - **64 人完整 3 波胜利**：`191.9s`，`peak_live = 64 (20+43+1)`，`kills = 220 (个55/令35/友130)`，`climbers = 44`，`volleys = 18 (orders=126, shots=126)`，**`max_quiet = 4.7s`**；
  - **80 人完整 3 波胜利**：`248.3s`，`peak_live = 80 (24+55+1)`，`kills = 288 (个54/令54/友180)`，`climbers = 60`，`volleys = 24 (orders=192, shots=192)`，**`max_quiet = 6.5s`**；
  - **64 / 80 人不干预破门失守**：敌军破门兵分别于 `27.4s (75 刀)` / `25.7s (70 刀)` 劈破木门，7 名攻军涌入内院并于 `31.6s` / `29.9s` 占领王旗 100% 判负；
  - **原核心回归零回退**：`M1 接地` 0 失败、`v2.6.2 实战 16/16` 全绿、`nord52_siege_verify` 59 人实测 `81.22 FPS / p95=16.58ms`。

## 0.3 100 人以上上限评估（诚实工程边界）

- 在当前 **Ryzen 5 2600X + RX 590** 上，100 人（`30+69+1`）已可在 60 秒稳态长测中跑出 **`54.10 FPS`（`P95 = 29.38ms`，`>50ms = 0.34%`，最差 5s `43.78 FPS`）**，但在连续高密梯口混战+双齐射极限矩阵下，Ryzen 2600X 单核物理+骨骼评估达到 `17–19ms` 跨过 `16.67ms` 双步进门槛，导致局部跌至 `33–38 FPS`（`P95 = 38–50ms`、`>50ms = 1.3–4.8%`），因此**按 `V2_7_SIEGE_SCALE.md` 纪律暂不向发行版菜单开放 100 人档**。
- 若未来要突破 **120–200 人同场 60 FPS**，需将远景（`>18m`）AI 由 `CharacterBody3D + AnimationTree + Skeleton3D` 升级为「纯运动学轻量群组代理 + 顶点动画贴图（VAT）`MultiMeshInstance3D`」双轨制（仅近身 24–32 名精锐使用完整物理胶囊与骨骼）。

---

## 历史记录：v2.6.2 / v2.6.0 交付留存（2026-12-13）

> **2026-12-13 · v2.6.0 质检闭环完成声明**：对照 [HANDOFF_TO_GEMINI.md](HANDOFF_TO_GEMINI.md) 与独立评审报告 `REVIEW_v2.5.0.md`，已完成 **M0–M5 全部 6 阶段硬门禁攻坚**（先复现故障留档 -> 修复 -> 60Hz 真输入回放与实机图文复测）。原评审全部 P0（接地悬空/爬梯、近战时序与装备真相、射箭状态机/手弦贴合/准星视差）与 P1（真守军齐射拆分归属、近战可读性、破门回防紧迫感、4 组对照仿真与连续帧耗时审计）均已清零；原评审目录 `pm_v250_1213` 保持原封不动。

## 1. v2.6.0 正式交付产物与回退路径

- **正式包产物（v2.6.2 · 蓝红 48 人大军激战 + 破门修复 + 头顶血条 + 倒地三路复活版）**：
  - `D:\Games\IronBastion3D\IronBastion3D.pck`（`v2.6.2`，`329.70 MB`，SHA-256：`F92B11FA41320E4C34052BF4EDF5956EB2E78A013840BB327E1BAE101CF484D6`；在 v2.6.0/v2.6.1 基础上：① 彻底修复破门兵停步死锁与中路云梯误爬（零传送实测 5 名红队破门兵绕梯劈门 30 刀留 32 血痕）；② 物理/阴影/尸体上限与 Mailbox 优化将 45 人 RX 590 帧率由 `23.0 FPS` 提至 `56.9–59.7 FPS`，同屏扩充至 `17 蓝守+主角 vs 30 红攻 = 48 人`（标准 3 波 `140` 敌 / 老兵 `172` 敌，实战 `46–57 FPS`）；③ 蓝红阵营战袍/褶皱羊毛披风 + 防穿墙 LOS 头顶血条/盾条/飘字伤害；④ 主角重伤 30 秒倒地爬行 + 爬血包自动复活 / 蓝队队友 3 秒驰援救活 / 长按 `[E]` 4.5 秒自救）
  - `D:\Games\IronBastion3D\IronBastion3D.exe`（`99.70 MB`，SHA-256：`582330ED96D4981BC408E6DB5CF2C46033C5E46C43254F229A6AB1EE1711F9EB`）
  - 纯打包直测：`--main-pack IronBastion3D.pck`（空工作目录隔离源码）三场景 `nord_menu / character_gym / nord_siege` **5/5 全通、0 ERROR、0 UID 告警、0 ObjectDB 泄漏**；`IronBastion3D.exe --rendering-driver d3d12 --quit-after 60` 直启零报错。
- **独立可恢复 v2.5.0 基线快照（回退路径）**：
  - 路径：`D:\AGY_Workspace\_backups\v250_baseline_20261213\`（596 文件，`810.36 MB`，含 `SHA256_MANIFEST.txt`、`DEPENDENCIES.md` 及全套 Blender 中间 GLB `atelier.glb / *_atelier.glb / fp_arms_raw.glb`，且已抽验备份 EXE 独立启动 Exit 0）；
  - 回退方式：将快照中的 `IronBastion3D.pck` 与 `iron-bastion-godot\` 覆盖回 `D:\Games\IronBastion3D\` 并核对 `SHA256_MANIFEST.txt` 即可 100% 恢复至 v2.5.0。
- **本轮全量证据与可复现测试脚本**：`D:\AGY_Workspace\_runtime\iron_bastion_bench\v260_goal\`（分 `m0 / m1 / m2 / m3 / m4 / m5_reg` 留存修前/修后日志与 PNG 对照图）。

## 2. 按阶段汇总修改文件与修前/修后实测对照

| 阶段 | 修改/新增文件 | 核心修复 | 修前（v2.5.0 复现） | 修后（v2.6.0 实测） |
| :--- | :--- | :--- | :--- | :--- |
| **M0 基线与加固** | `tools/nord52/motion.py`、`bake_fp_anims.py`、`mocap_inbox/README.txt` | 建立独立快照+SHA-256；缺中间 GLB 显式抛 `FileNotFoundError`；统一 `-MotionOnly` 文档口径 | 缺件静默跳过；无快照 | 空目录显式报错 `exit=2`；快照 596 文件校验通过 |
| **M1 P0-1 接地/爬梯** | `scripts/benchmark_soldier.gd`、`siege/siege_unit.gd`、`siege/siege_player.gd` | 新增 `sync_external_ground()` + `0.14s` 微接缝容错，解耦「退出空中」与「重落地缓冲」，`climb` 优先于 `jump_phase`，30Hz LOD 前强制逐帧同步接地 | 标准 `16/20` AI + 主角卡 `jump_air`，爬梯错播 `235` 帧；老兵 `17/21` 卡空中，爬梯 `277` 帧 | 标准/老兵全军稳态接地卡 `jump_air` 严格 **`0`**，爬梯错播 **`0`**，主动起跳 `dh=0.93m` 正常落地（`11/11` 全绿） |
| **M2 P0-2 近战同步** | **新增** `scripts/combat_action.gd`；更新 `nord_fp_rig.gd`、`benchmark_soldier.gd`、`siege/siege_player.gd`、`character_gym.gd` | 玩法层 `CombatAction` 统一驱动 1P/3P 进度与唯一接触事件；盾牌模型/举盾/盾击共享 `can_use_shield()`；重击霸体与轻击受击打断；明确弹反窗（演武场 `280ms` / 战场 `240ms`） | 重击提早 `13` 帧结算（`fp_u=0.26`）；切视角补播；切弓幽灵命中 `44 dmg`；0 盾耐久仍举盾/盾击 | 战场/演武场重击误差 **`1` 帧**（`fp_u=0.52`），轻击 3 段误差 **`0–1` 帧**，盾击 **`0` 帧**；补播/幽灵命中/无盾盾击/受击打断/死亡取消全 **`0`**（`13/13` 全绿） |
| **M3 P0-3 射箭与准星** | **新增** `scripts/bow_action.gd`；更新 `tools/nord52/bake_fp_anims.py`、`motion.py`、`nord_motion.gd`、`nord_fp_rig.gd`、`benchmark_soldier.gd`、`siege/siege_player.gd`、`character_gym.gd` | `BowAction` 统一状态机（搭箭先于拉弓+`0.18s` 缓冲）；`bow_nock_cam()` 数学锁死 1P 三指与弓弦；3P 拉弓收肩+世界射线准星收敛；3P 扩充至 29 段区分 `bow_move_walk/jog` 与 `bow_walk` | 100ms 连点偷放 `4` 箭；`0/24` 双视角仍显箭；1P 水平/陡俯手弦分离 **`321.3 / 321.9px`**；3P 横向视差 **`0.560m`**；3P 未瞄准也强播 `bow_walk` | 100ms 连点 `0` 偷放；`0/24` 双视角隐箭隐火；1P 水平与 `-45°` 陡俯手弦间隙 **`0.0px / 0.000m`**；1P 准星 `0.003–0.019m`，3P **`0.013–0.041m`**；低弓移动切 `bow_move_jog`（`9/9` 全绿） |
| **M4 P1 守城体验** | `siege/siege_director.gd`、`siege/siege_arrows.gd`、`siege/siege_unit.gd`、`siege/siege_loot.gd`、`vfx_mgr.gd`、`siege/nord_siege.gd` | `[F]` 齐射驱动存活守军弓手实射+远翼补箭，彻底拆分个人/号令/友军击杀且禁号令触发个人停顿；战斗中隐藏 `[E]` 提示；收敛木屑/火星并新增破防白金闪；强化 `35%` 城门警报与破门回防博弈 | 魔法空生箭挂 `from_player=true` 偷个人击杀与停顿；`[E]` 挡脸；破门免费 4 守卫致不回防也能 `0%` 占点 | 4 名活体弓手实射+`0` 个人停顿/`0` 偷击杀；近战无 `[E]` 遮挡；4 组仿真证明决策显著改写战局；DX12 齐射 `p95=18.4ms`、近战 `18.8ms`、破门 `20.8ms`（`7/7` 全绿） |
| **M5 回归与打包** | 重导 `nord_arrow.gltf`；更新 `tests/nord52_r6_verify.gd`、`nord52_siege_verify.gd`、`project.godot`、`export_presets.cfg`、`开始游戏说明.txt`、`AGENTS.md` | 清除 `nord_arrow.gltf` 无效 UID 告警；全 10 套 DX12 回归 + 导出 v2.6.0 `IronBastion3D.pck` + 实机直测 | 存在 `nord_arrow.gltf` UID 告警 | **10/10 套、198/198 检查全绿**（原 6 套 `158/158` + 新 4 套 `40/40`），**0 ERROR / 0 UID 告警 / 0 泄漏** |

## 3. M4 4 组守城对照仿真与 DX12 连续帧耗时实测（同种子 `20261213`）

- **城墙 26 秒对照**：① 不操作 `kills=4 (个0/令0/友4)`，城墙峰值敌兵 `2` → ② 只下 `[F]/[G]` 号令 `kills=7 (个0/令0/友7)`（`+75%`），`0` 假个人击杀 → ③ 亲自守梯 `kills=14 (个11/令1/友2)`（`+250%`）。
- **破门 24 秒危机对照**：不回防留守城墙 → 内城王旗占领达 **`100.0%`（战败：内城王室战旗陷落）**；按 `[3]` 率守军下木梯亲守内城王旗 → 占领峰值 **`0.0%`**，成功歼敌 `14` 名（个人 `8`）保住孤城！
- **RX 590 DX12 连续帧耗时**：齐射窗口 `mean=16.55ms / p50=16.63ms / p95=18.37ms / >33ms=0/75`；梯口近战 `mean=16.39ms / p50=16.64ms / p95=18.76ms / >33ms=0/80`；破门瞬间（测试用同步 NavMesh 重烘+同帧刷 6 兵）`mean=17.62ms / p50=16.66ms / p95=20.84ms / max=60.73ms`（实战使用 `rebake_async()` 异步重建）。

## 4. 一键可复现验证命令

```powershell
$g = "D:\Games\godot4\Godot_v4.8-stable_win64_console.exe"
$p = "D:\Games\IronBastion3D\iron-bastion-godot"
# 原 6 套 DX12 回归（158 项）
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_review.gd
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_roster_review.gd
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_fire_weight_verify.gd
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_r6_verify.gd
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_siege_verify.gd
& $g --path $p --rendering-driver d3d12 --script res://tests/nord52_perf.gd
# 新增 M1-M4 P0/P1 真输入回归（40 项）
& $g --path $p --rendering-driver d3d12 --fixed-fps 60 --script D:/AGY_Workspace/_runtime/iron_bastion_bench/v260_goal/m1/test_m1_grounding.gd -- --tag=final
& $g --path $p --rendering-driver d3d12 --fixed-fps 60 --script D:/AGY_Workspace/_runtime/iron_bastion_bench/v260_goal/m2/test_m2_combat_sync.gd -- --tag=final
& $g --path $p --rendering-driver d3d12 --fixed-fps 60 --script D:/AGY_Workspace/_runtime/iron_bastion_bench/v260_goal/m3/test_m3_archery.gd -- --tag=final
& $g --path $p --rendering-driver d3d12 --script D:/AGY_Workspace/_runtime/iron_bastion_bench/v260_goal/m4/test_m4_siege_loop.gd
# 纯打包 PCK 隔离验证（5 项）
& $g --main-pack D:\Games\IronBastion3D\IronBastion3D.pck --rendering-driver d3d12 --fixed-fps 60 --script D:/AGY_Workspace/_runtime/iron_bastion_bench/v260_goal/m5_reg/test_packed_exe_smoke.gd
```

## 5. 已知边界与后续优化建议

- **已知边界**：① 本机未把 `git` 加入默认 PATH，且项目存在大量历史未跟踪资产，版本管理以本地独立带 SHA-256 快照为准；② 破门瞬间一次性生成 6 名突击单位仍有 1–2 帧短暂建构尖峰（约 `45–60ms`），后续可做 0.15s 分帧错峰出生进一步抹平至 `< 22ms`；③ 3P 箭矢准星收敛采用 `WorldNavigation` 世界射线（`[6m, 32m]`，空域默认 `18m`），对极远（`>45m`）无地形遮挡的空中目标会有约 `0.10–0.15m` 微小水平偏移，后续可叠加敌军胶囊射线检测做到全距离零视差。
- **下一步切入建议**：若继续精雕实战手感，可优先做：① 破门突击兵错峰出生抹平最后 1 帧建构尖峰；② 城墙攻守加入「推梯/掀梯」交互与敌军箭矢来袭破空声方向感；③ 演武场增加「拉弓打移动靶」与「一挑二活兵陪练」训练项。

---

## 2026-12-13 · v2.5.0 真人动捕重定向 + 1P 相机实景 60FPS 动画重制版（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录 **v2.5.0（动作管线工业化彻底换血版）** 的架构改动、关键文件路径与历史交付记录。

- **v2.5.0 核心升级（彻底淘汰手写木偶坐标，进入真人动捕 + 1P 烘焙动画管线）**：
  1. **3P 全军 100% 真人动捕重定向（`tools/nord52/retarget_mocap.py` + `tools/nord52/motion.py` + `tools/nord52/mocap_clips/`）**：
     - 采用**标准 T-Pose 世界旋转差量法**（`Q_target_global = Q_delta_world @ Q_nord52_tpose_global`），先将 Nord52 的曲肘 A-Pose 精确展开至与 Godot `SkeletonProfileHumanoid` / Mixamo 完全一致的标准 T-Pose（掌心向下、拇指朝 `+Z`），再重定向 26 段真实人类动捕（打包压缩存放在 `tools/nord52/mocap_clips/*.json.gz`，总计 `~440 KB`）；
     - 动作来源与槽位映射：
       - **剑盾（Mixamo Knight + MeleeLib + Brute）**：`resting`/`carry`（`knight_idle`）、`walk`/`stride_walk`（`knight_walk`）、`jog`/`stride_jog`（`knight_run`）、`guard`（`melee_guard`，正面齐胸举盾墙并校准左手朝向使盾面正对 `+Z`）、`single`（`melee_light_idle`）、`swing_a`（`knight_slash_a`）、`swing_b`（`knight_slash_b`）、`swing_c`（`melee_uppercut`）、`chop_heavy`（`brute_chop_heavy` + 砸击前冲重心）、`sprint_slash`（`melee_slash1`）、`bash`（`knight_shield_bash` + 前推重心）、`reel`（`knight_react`）、`parry_recoil`（`melee_parried`）、`climb_ladder`（`melee_ladder`）、`jump_*`（`knight_jump` 三段切片）；
       - **长弓（Mixamo Pro Longbow）**：`bow_low`（`archer_idle` 低持放松待机）、`bow_high`（`archer_overdraw` 真实侧身满弓）、`bow_release`（`archer_shoot` 放箭回拉）、新增 `bow_walk`（`archer_aim_walk` 侧身瞄准走位）；
     - **一键热插拔入口**：`tools/nord52/mocap_inbox/` 支持直接投放任意 Mixamo `.fbx` / Quaternius `.glb` 按槽位命名覆盖，运行 `tools/nord52/build.ps1 -MotionOnly` 即可一键重烘全 4 兵种（`vanguard` / `ranger` / `raider` / `captain`，并在 glTF `asset.generator` 写入 `.bin` MD5 戳防止 Godot `--import` 缓存跳过）。
  2. **3P `AnimationTree` 与双扭转根治（`scripts/nord_motion.gd` + `scripts/benchmark_soldier.gd`）**：
     - 修复旧版 `nord_motion.gd` 用 `"arms"` 遮罩吃掉 `bow_low/bow_high/carry/guard` 胯部、双腿与脊柱姿态的问题：站立（`resting`）时解除 `upper` 遮罩以完整释放全身真人动捕架势，移动时自动按 `combat_upper`（脊柱+锁骨+头+双臂）与真人持械步态/弓箭瞄准走位混合；
     - 移除 `benchmark_soldier.gd` 中旧版写给手写动画的人工 `stance_twist` 与 `counter_yaw`（避免与 Mixamo Pro Longbow 自带的真实侧身架势叠加双扭转），仅保留实时俯仰 `aim_pitch` 与 `RightGripSocket` 实时拉弦追踪。
  3. **1P 第一人称 60-FPS 相机实景烘焙动画 + 镜头重心联动（`tools/nord52/bake_fp_anims.py` + `scripts/nord_fp_rig.gd`）**：
     - 彻底移除旧版 `nord_fp_rig.gd` 的 GDScript 3 点 `lerp` + 运行时 2-Bone IK，改在 Blender 5.2.5 显式 1P 相机坐标系（`+X=右, +Y=上, -Z=前`）用 **Fritsch-Carlson 样条 + 锁骨联动 + 52% 前臂旋前/旋后分摊** 烘焙出 **18 段 60 FPS 骨骼动画**写入 `assets/nord52/fp_arms.gltf`（共 21 段含 3 套 30 指握持）；
     - 根治旧版 1P 射箭左右手 X 轴反号导致的「黑袖横挡半屏」Bug：弓身回归左中视角、烈焰箭杆正对准星、拉弓时弓弦实时锁死烘焙 `RightGripSocket` 三指、放箭弹性回弹并带完整低弓取箭搭弦；
     - 1P 剑盾实现「蓄力与挥砍时左手圆盾主动外展卸力、剑刃横向斜劈扫过视野中央、全程不掉出底边」，并通过 `fp_rig.get_camera_rot_offset()` 接入 `character_gym.gd` 与 `siege_player.gd` 实现克制的《老滚5》镜头微倾/俯冲重心反馈。
  4. **v2.5.0 全量回归与打包验证（RX 590 · DX12 Forward+ · `158/158` 全绿，0 ERROR / 0 泄漏）**：
     - 正式包：`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.5.0`，`329.55 MB`，SHA-256：`384D6D4B5ED0F79F5C81D29419053E477F5A589D4FB6C26A0E58FB84F3CBF968`）；
     - 6 套 DX12 回归全通：`review` **34/34**（跳屈膝 `133.28°`、正面盾挡 `3` 箭、侧箭命中）、`roster` **14/14**、`fire` **24/24**（火箭正面 3/3 盾挡 + 全重心前冲）、`r6` **18/18**、`siege` **68/68**（32 人实战 **`52.47 FPS`**）、`perf` **`59.94 FPS`**；
     - 打包直测：`IronBastion3D.exe` + `--main-pack` 三场景（`nord_menu / character_gym / nord_siege`）全部 **Exit 0、0 ERROR**；
     - 逐帧实机对比图存放在 `D:\AGY_Workspace\_runtime\iron_bastion_bench\motion_audit\01..06_strip_*.png`。
  5. **给下位开发者 / GPT 的后续优化切入点**：
     - 若想进一步精雕 1P/3P 某个具体招式的手感（例如挥砍前摇/后摇速度、1P 相机晃动幅度、3P 组合连招衔接、或在受击盾挡时挂接 `knight_block_react` 替代表现），直接调 `bake_fp_anims.py` / `motion.py` + `nord_fp_rig.gd` 即可秒级重烘；
     - 已知一条无害旧提示：`nord_arrow.gltf` 外部引用 `archer_leather_normal.jpg` 的 UID 告警（自动回退文本路径，不影响渲染），后续重导武器时可顺手清掉。

---

## 2026-12-13 · v2.4.0 通宵 10 轮老滚5动作/2K PBR/演武场活兵陪练/守城精修正式版（历史留存）

以下记录 **v2.4.0（10 轮无人通宵精修正式发布版）** 实测与发布清单；v2.3.1 基线与逐轮快照已完整备份至 `D:\AGY_Workspace\_backups\overnight_v231\`。

- **v2.4.0 10 轮全链路精修亮点（已正式封包至 `IronBastion3D.pck`）**：
  1. **R1–R3 · Blender 5.2.5 全 4 兵种 26 段动作库 + 1P 老滚5手感精修**：
     - 全 4 兵种重烘新增 4 段独立动作：`swing_c`（3 段低位上撩终结斩）、`sprint_slash`（疾跑突刺劈砍）、`parry_recoil`（弹反大开胸膛硬直）、`bow_release`（放箭后坐肩扭），并支持 `NORD_ALL_ROSTER=1` 批量一键重烘；
     - 修正 3P 拉弓箭矢上翘：重调 `bow_high/bow_low` 贴腮高肘锚点 + 射手侧身锁胯与颈部反向转头，箭矢与瞄准视线完全水平对齐；增强 `jump_land` 屈膝缓冲；
     - 1P 真手（`NordFPRig` / `SiegePlayer` / `CharacterGym`）新增拔剑/抬弓过渡弧（`trigger_equip_draw`）、冲刺摆臂与 `+3.6°/+3.8°` FOV 拉伸、3 段上撩斩（`_swing_kind == 3`）及精准弹反外推反击势（`trigger_parry_snap`）。
  2. **R4–R5 · 2K PBR 写实画质跃升（人脸/毛发/真2K露指手套/战损锤锻钢甲）**：
     - 1P 露指战地皮手套升级真 `2048×2048` 双行蜡线油鞣鞍革与高对比 ORM；全 5 套 2K 皮肤加入 RNM 细腻毛孔法线并精准校准粗糙度（均值 `0.750`，消除额头反光过油）；`pile.gdshader` 升级三频细腻毛发丝、尖端自然羽化与掠角光泽；匹配百夫长银眉/狂战赤眉并提亮霜境卫士黑发层次；
     - `armor_steel_*` 与 `forged_iron_*` 合成锤锻凹痕、剑戟亮钢擦痕与锻鳞缝隙 AO；补齐鳞甲/腿甲/长裤/皮靴/盾面/剑刃血槽完整 ORM 与法线（消除百夫长暗裤死黑）。所有原始贴图分别备份于 `round_04_orig_tex/` 与 `round_05_orig_tex/`。
  3. **R6–R8 · 克制冷兵器打击特效 + 守城实战双轮联调根治**：
     - `VFXManager` 新增克制冷钢弧形挥砍残影（14 段渐隐弯月网格，无光污染）与共享低开销橡木碎木飞溅（上限 64，接入盾挡/破盾/弹反/重劈与攻城锤撞门）；主角命中重劈/弹反/盾击增加 `-1.0°~-3.2°` 瞬间动态 FOV 冲击；精修 `fortress_stone.gdshader` 石砌质感；
     - 通过 30 秒完整实战仿真根治 5 项寻路/节奏硬伤：`WorldNavigation` `agent_radius` 校准至 `0.50m`（零体素精度告警）、削平内城木梯门槛并强制 `[3]` 号令走内梯不误下外墙敌梯、拓宽破门通道（破门突击队入城人数翻倍）、梯顶增加 1P `0.82m` 个人空间防毛领穿镜；均衡三路云梯兵压、调优波次间 `+45 HP` 包扎补兵与内城王旗双铁火盆暖火光、修复 `AudioServer` Bus 0 限制器防重复叠加。
  4. **R9 · 演武场活兵 AI 陪练开关 + 守城双难度模式**：
     - `CharacterGym` 新增 `[T]` 一键召唤/收起「⚔ 活兵陪练」（默认关闭零回归）：红盾 Nord52 活兵会绕步走位、举盾、蓄力挥砍，支持 1P/3P 280ms 精准右键弹反震出 `parry_recoil`、重劈破盾、三段连击与火箭演练，击败后自动轮换狂战/卫士/百夫长；
     - `GameSettings` / `NordMenu` / `NordSiege` 暂停菜单新增持久化「🛡 标准守城 / 🔥 老兵硬核」双难度切换（老兵模式递增波次敌数、刷兵频率、敌军血量 `+15%`、伤害 `+30%`、攻城锤破门增速与 `[老兵]` 战报徽章）。
  5. **v2.4.0 全量 5 大 DX12 回归与正式打包直测（RX 590 · 158/158 + 14/14 专项全绿，0 ERROR / 0 泄漏 / 0 次 429）**：
     - 正式导出 **`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.4.0`，`321.88 MB`，SHA-256：`C6818F3C88C9375749CDD9D9F7F82E671A3D9EEB7E55A66135D20E0E6B125167`）**；
     - `IronBastion3D.exe` 直接启动 + `--main-pack IronBastion3D.pck` 三大场景（`nord_menu / nord_siege / character_gym`）全测 **Exit 0、0 ERROR、0 ObjectDB 泄漏**；
     - `tests/nord52_siege_verify.gd`：**68/68**（冷加载 `1.10s`，NavMesh 419 面 `31.8ms`，32 人混战 **`55.22 FPS`，`p50 = 16.66 ms`**）；`verify.ps1 -Mode Review`（含全量 VRAM 校验）：**34/34**；`roster_review`：**14/14**；`fire_weight`：**24/24**；`r6_verify`：**18/18**（冷加载 `905ms`）；`verify_r9`：**14/14**。

---

## 2026-12-12 · v2.3.1 骑砍写实守城完全体 + 老滚5射箭手感/弹道/滚轮视角正式版（历史留存）

以下记录 **v2.3.0（方案 A 骑砍守城完全体）+ v2.3.1（老滚5射箭与滚轮视角精修）** 合并实测与发布清单。

- **v2.3.1 射箭弹道 + 《老滚5》主控射箭动作 + 鼠标滚轮切视角（已并入正式包）**：
  1. **弹道减重提速**：`SiegeArrows.GRAVITY` 与演武场箭矢重力从 `14.5 → 7.2`，主角满弓初速提至 `76 m/s`（25m 实测净下坠仅 **`0.251m`**，平直跟手、远距离带自然弧线）；AI 弓手箭速同步提至 `46~48 m/s`。
  2. **1P/3P 《老滚5》主控射箭全链路精修（`NordFPRig` + `BenchmarkSoldier` + `SiegePlayer`）**：
     - 1P 增加平滑拉弓 S 曲线、自然斜握瞄准窗过渡、放箭木弓弹性后坐与弦振、离弦后隐藏弦上箭并做「右手探箭袋取箭→抬手搭弦」完整循环与搭弦音效、拉弓时随手部拉距平滑收束视野（`68°→56°`）；
     - 3P 增加放箭后坐肩扭与离弦隐箭再搭弦循环、以及**右键取消拉弓（不浪费箭）**。
  3. **鼠标滚轮丝滑切换 1P / 3P**：向下滚轮由 1P 切入右肩 3P（继续向下平滑拉远至 `3.85m`），向上滚轮拉近并丝滑切回 1P（`CharacterGym` 同步支持，保留 `V` 键一键切换）。
  4. **v2.3.1 全量回归与打包直测（163/163 全绿，0 ERROR / 0 泄漏）**：
     - 重导出 **`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.3.1`，`313.70 MB`，SHA-256：`74391F4965FB24BB955F018AE6ECBC058E4564931B2CB462B7E27BFFC169B3FD`）**；
     - `IronBastion3D.exe` + 三场景（`nord_menu / nord_siege / character_gym`）全测 **Exit 0、0 ERROR**；
     - `tests/nord52_siege_verify.gd`：**72/72**（冷加载 `1.13s`，32 人同屏实战 **`58.22~59.96 FPS`，`p50 = 16.67 ms`**）；`verify.ps1 -Mode Review`：`34/34`；`roster_review`：`14/14`；`fire_weight`：`22/22`；`r6_verify`：`21/21`。

- **v2.3.0 骑砍守城完全体（方案 A：4 项 P0 实机硬伤全修 + 4 块骑砍核心守城体验）**：
  1. **P0 实机体验硬伤全修**：
     - 城墙前女墙碰撞盒降至腰高 `0.72m` + 优化 1P/3P 俯射出箭原点（实测 1P & 3P 陡角向下射箭 100% 越过女墙不撞空气墙），2 名城墙中路弓手移至真实垛口 `x = ±9.2`；
     - 修正 1P 盾牌插箭深度（`z=0.14, scale=0.62`），不再横穿镜头视野；
     - 双侧箭塔斜坡前移贴合 `x=27.65`（`y=12.24m`），彻底消除 `x=28.0` 顶部台阶卡顿，主角可无缝走上 `12.2m` 东西箭塔（搭配可见橡木阶梯）；
     - 攻城云梯加宽底部接驳区 + `SiegeUnit` 1.35s 卡顿自救漏斗微推（消除云梯侧栏杆卡兵）；开局友军微让位消除 1P 糊脸，三路云梯改为轮询均衡刷兵。
  2. **骑砍式极简战利品拾换 + 城墙橡木箭桶 + 物理滚油大锅（新建 `scripts/siege/siege_loot.gd`）**：
     - 玩家默认配备 **`24/24` 箭袋**，城墙与内城共摆放 4 座**橡木箭桶**，走近按 `[E]` 一键补满箭袋；中路垛口侧方架设锻铁**滚油大锅**（按 `[E]` 或全局 `[G]` 触发）；
     - 击杀敌军掉落地面发光武器/护盾/干粮/箭袋（`百夫长破甲重剑`、`精钢诺德战剑`、`铁边维京圆盾`、`猎手复合长弓`、`战地干粮与绷带`、`敌军箭袋`），零复杂背包界面，走近准星浮现极简提示 `[E]` 一键拾换生效。
  3. **骑砍 3 键守军号令 + 破门 5 人精锐突击潮 + 4.2 秒滚油火瀑 + 击杀播报**：
     - `[1]` 坚守城墙 / `[2]` 跟我冲锋（守军沿 3D NavMesh 随玩家下内城木梯或驰援各路云梯）/ `[3]` 全体回防内城王旗；
     - 攻城锤撞破木门瞬间刷出 **5 人破门突击队**直穿门洞强攻内城王旗，并自动调度 2 名城墙守军走后方橡木梯回防；
     - 滚油升级为 4.2 秒持续倾泻火瀑 + 中路持续灼烧带，云梯击杀附带坠梯击飞效果；右上角新增骑砍风极简击杀播报条。
  4. **v2.3.0 正式打包与全量实机验证（RX 590 · DX12 Forward+，154/154 全绿，0 ERROR / 0 泄漏）**：
     - 重导出 **`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.3.0`，`313.70 MB`，SHA-256：`56EE5ADB73EF0722E60E778C91F132CD10E4604C186A14D17AB4D28ECEACC233`）**；
     - `IronBastion3D.exe` + `--main-pack IronBastion3D.pck` 三场景全测 **Exit 0、0 ERROR**；
     - `tests/nord52_siege_verify.gd`：**63/63**（冷加载 `1.13s`，32 人激战 `52.96 FPS`，`p50 = 16.97 ms`）；`verify.ps1 -Mode Review`：**34/34**；`roster_review`：**14/14**；`fire_weight`：**22/22**；`r6_verify`：**21/21**。

---

## 2026-12-12 · v2.2.0 通用物理与 3D 导航地基正式版（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录 **v2.2.0 路线 C 通用地基重构版** 实测与发布清单。

- **v2.2.0 路线 C 通用物理与导航地基重构（彻底拆除硬编码 `SiegeNav` 坐标表，为未来多地图/地牢/村庄扩展铺平道路）**：
  1. **单一真相源 Jolt 静态世界碰撞（`scripts/world_builder.gd`）**：
     - 重构 `_build_physics_colliders()`：城墙正面女墙拆分为 4 段（精确让出 3 座攻城云梯顶部通道）、背面女墙让出双侧内城木梯出口、新增两座箭塔 40° 可走斜坡、将内城双橡木梯与营帐/盾墙/攻城锤统一纳入 Layer-1 `WorldPhysicsColliders`（`nav_world` 组）；
     - 独立出可破坏木门静态刚体 `BreakableGateDoorBody`：`open_gate()` / `reset_gate()` 同步切换其 `collision_layer`（`1 ↔ 0`）与 `"nav_world"` 分组归属，一处开关同时打通 Jolt 物理胶囊、箭矢射线与 NavMesh 寻路。
  2. **地图无关通用 3D 导航烘焙器（新建 `scripts/siege/world_navigation.gd`）**：
     - 解析任意场景 `"nav_world"` 静态碰撞体烘焙 `NavigationRegion3D`（`cell_size/height=0.25m` 零警告对齐，`agent_max_slope=50°` 原生爬 42° 云梯/内城木梯/箭塔斜坡），全城 464 多边形仅需 **`35~38 ms`**；
     - 破门瞬间触发 `rebake_async()` 后台异步重建（主线程 0 卡顿），实测 21/21 全城路线连通：破门前翻云梯（`max_y=10.25m`），破门后直穿城门洞（`max_y=0.71m`）。
  3. **主角与全体士兵全面升级真 Jolt `CharacterBody3D` + `NavigationAgent3D`**：
     - `scripts/benchmark_soldier.gd`：新增 `external_physics` 开关（`CharacterGym` 保持 100% 零回归，实战由父级 `CharacterBody3D` 接管重力、地面吸附与跃起落地）；
     - `scripts/siege/siege_player.gd`：升级 `extends CharacterBody3D`（Layer 4 / Mask 1，52° 最大爬坡 + 0.42m 贴地吸附 + 第三人称 Layer-1 射线防穿墙弹簧臂）；
     - `scripts/siege/siege_unit.gd`：升级 `extends CharacterBody3D` + `NavigationAgent3D`（0.30~0.44s 错峰重算 + 导航地图版本变更即时改道 + 基于真实 Jolt 坡度法线自动触发 `climb_ladder` 举盾攀梯 + 弓手俯仰瞄准）；
     - `scripts/siege/siege_arrows.gd`：箭矢世界碰撞切换为真实 Jolt Layer-1 射线（`WorldNavigation.raycast_world`），城门未破挡箭、破门后箭矢直穿门洞；旧版 `scripts/siege/siege_nav.gd` 已安全归档至 `D:\AGY_Workspace\_backups\IronBastion3D_v1.4_legacy\scripts\`。
  4. **v2.2.0 正式打包与全量实机验证（RX 590 · DX12 Forward+，140/140 全绿，0 ERROR / 0 泄漏）**：
     - 重导出 **`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.2.0`，`313.68 MB`，SHA-256：`0ECD00924F955519E964CC3A025CCE560966D411C9F54F1F38A540346547FAC1`）**；
     - 打包产物 `IronBastion3D.exe` + `--main-pack IronBastion3D.pck` 三场景（`nord_menu / nord_siege / character_gym`）全测 **Exit 0、0 ERROR**；
     - `tests/nord52_siege_verify.gd`：**49/49**（冷加载 **`1.12 秒`**，NavMesh 464 面 `37.6 ms`，实证 Jolt 挡墙/走下内城木梯/破门进攻兵 `NavigationAgent3D` 直穿城门 `z=-2.09m`，**32 名真物理寻路战士实时激战 `57.95 FPS`，`p50 = 16.65 ms`**）；
     - `verify.ps1 -Mode Review`：**34/34**；`roster_review`：**14/14**；`fire_weight`：**22/22**；`r6_verify`：**21/21**（冷加载 `837 ms`）。

---

## 2026-12-12 · v2.1.0 地基封顶正式版（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录 **v2.1.0 地基彻底封顶版** 实测与发布清单。

- **v2.1.0 终极地基封顶升级（全部实机验收通过并同步更新 `IronBastion3D.pck`）**：
  1. **地基 #1 — 3P 拉弓仰俯角骨骼联动 + 内城木梯 Jolt 物理碰撞体**：
     - `scripts/benchmark_soldier.gd`：在 `NordMotion` 路径接入 `aim_pitch` 脊柱三节（`Spine02/Spine01/Spine`）联动俯仰，第三人称城墙俯射时整个上身、头部、战弓与弦手作为一个整体自然压低瞄向云梯；
     - `scripts/siege/nord_siege.gd`：为内城左右 2 座风化橡木下墙木梯补充精确对齐的 Jolt `StaticBody3D` 斜坡碰撞盒（`InnerStairsPhysics`），杜绝布娃娃尸体穿梯。
  2. **地基 #2 — 核心动作手感与守城战略闭环全面补齐**：
     - **精准抬盾完美弹反（`SiegePlayer` + `SiegeUnit`）**：右键举盾瞬间开启 `240ms` 完美弹反窗口，精准弹开敌军近战触发亮金火星 + 清脆高音 `sword_clash` + 55ms 顿帧 + **零体力零扣血 + 直接震出敌军 1.25 秒失衡大硬直**；
     - **准星环绕受击方向红弧（`NordSiege._draw_reticle`）**：挨刀或中冷箭时在准星周围绘制空间指向半透明红弧，毫秒锁定偷袭方位；
     - **内城王室战旗据点占领线（`InnerKeepFlag` + `SiegeDirector.keep_capture`）**：内城庭院中央竖立王室战旗，城门破开后敌军压制内城时实时推进顶部「`⚠ 内城危急 XX%`」，夺旗满 `100%` 判孤城失守；
     - **正式战后战报结算面板（`summary_overlay`）**：打赢 3 波或战败自动弹出老滚风结算面板（统计全军歼敌、个人斩杀、爆头狙杀、完美弹反、城门留存与守城耗时，支持一键再守一局或回主菜单）。
  3. **地基 #3 — 清空并干净重建 `.godot/imported/`（消除 156 MB 残余与未压缩缓存）**：
     - 归档 4 张 0 引用废贴图（`sky_siege_1k.hdr / cloth.webp / steel.webp / steel_normal.webp`），彻底清理并重建 `.godot/imported/`（从 `469.4 MB` / 28 个未压缩 `.ctex` 降至 **`313.29 MB`** / 仅剩必要的 `sky_siege_2k.hdr` 浮点天空与 `icon.svg`）；
     - 重导出 **`d:\Games\IronBastion3D\IronBastion3D.pck`（`v2.1.0`，`313.67 MB`，SHA-256：`ABFF95F5D5F5550EF5451B2D65668380F8AB2A8CEB55E43EF3B652EDDE5BA8E2`）**。
- **v2.1.0 全量实机回归与打包产物直测（RX 590 · DX12 Forward+，120/120 全绿，0 ERROR / 0 泄漏）**：
  - `IronBastion3D.exe` 直接启动 + `--main-pack IronBastion3D.pck` 三场景全测（`nord_menu / nord_siege / character_gym`）：全部 **Exit 0、0 ERROR**；
  - `tests/nord52_siege_verify.gd`：**33/33**（冷加载 **`1.05 秒`**，**32 名全精模 Nord52 战士实时激战 `59.62 FPS`，`p50 = 16.68 ms`，`p95 = 19.12 ms`**）；
  - `verify.ps1 -Mode Review`：**34/34**；`roster_review`：**14/14**；`fire_weight`：**21/21**；`r6_verify`：**18/18**（冷加载 `900 ms`）。

---

## 2026-12-12 · v2.0.0 正式转正打包上线（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录 **v2.0.0 正式转正发布** 实测与归档清单。

- **v2.0.0 正式转正与打包成果（全部验收通过）**：
  1. **旧版完整备份与安全归档（`D:\AGY_Workspace\_backups\IronBastion3D_v1.4_legacy\`，共 129 个文件 / `395.42 MB`）**：
     - 完整备份原版 v1.4 `IronBastion3D_v1.4.pck`（`296.47 MB`）；
     - 归档移除死资产 `assets/models/characters/`（`98.67 MB` 旧 4.2 与旧 AI 低模）、2909 行巨型旧单体 `scripts/main_siege.gd`、`scenes/main.tscn` 及 7 个已淘汰旧脚本（`warrior_unit / fp_bow / fp_sword_shield / player_avatar / hud_controller / ragdoll_body / siege_rules`），随时可回滚且绝不污染当前工程与云盘。
  2. **主程序与配置正式升级至 `v2.0.0`**：
     - `project.godot` 主场景升级为 `res://scenes/nord_menu.tscn`（实时 3D 城墙主菜单，一键进「城墙攻防战 `NordSiege`」/「角色演武场 `CharacterGym`」/「画质与灵敏度设置」），默认分辨率 `1600×900`；
     - `export_presets.cfg` 排除 `tests/*` 与工具目录，升级元数据至 `2.0.0.0`；
     - `CharacterGym` 移除已归档旧对比按钮，改为「⚔ 前往城墙实战」与「🏰 返回主菜单」无缝互通；同步更新根目录 `AGENTS.md`、`iron-bastion-godot/AGENTS.md` 与 `开始游戏说明.txt`。
  3. **正式桌面版 `.pck` 打包与实机验证**：
     - 新导出 `d:\Games\IronBastion3D\IronBastion3D.pck`：**`316.33 MB`**（相比清理前 `479.63 MB` 狂瘦 **`163.3 MB`**，SHA-256：`8F8752C53E67DC09BFFD91164AD6BB0425D84B933C425413C245169C6B85613A`）；
     - **直接双击打包产物 `IronBastion3D.exe` + `--main-pack IronBastion3D.pck` 三大场景全通验证**：主菜单 `nord_menu`、城墙攻防 `nord_siege`、演武场 `character_gym` 全部 **Exit 0、0 ERROR、0 缺失资源**；
     - **全量 5 套 DX12 回归（112/112 全绿，0 ERROR / 0 ObjectDB 泄漏）**：
       - `tests/nord52_siege_verify.gd`：**25/25**（**32 名全精模 Nord52 战士同屏激战实测 `59.94 FPS`，`p50 = 16.68 ms`，`p95 = 16.85 ms`**！）；
       - `verify.ps1 -Mode Review`：**34/34**（4 兵种实切全绿 + VRAM 压缩全绿）；
       - `roster_review`：**14/14**；`fire_weight`：**21/21**；`r6_verify`：**18/18**（冷加载 `875 ms`）。

---

## 2026-12-12 · Nord52 R8：全 4 块地基彻底完工（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮全 4 块地基性工程一次性完工（旧 `main_siege.gd` 与原 `IronBastion3D.pck` 保持原样冻结）**：
  1. **地基 #1 — 全局共享材质/网格缓存池 + 远距骨骼 30Hz 降频（`nord_weapons.gd` + `benchmark_soldier.gd` + `siege_unit.gd`）**：
     - 4 兵种护甲材质（`_skin_mat_bank`）与钢剑/盾牌/箭矢材质与网格（`NordWeapons._mat_cache / _mesh_cache`）全战场共享，32 人同屏仅 `67` 份角色材质 + `7` 份武器材质（彻底消除原本 350+ 份重复复制）；并在场景 `_exit_tree()` 中调用 `BenchmarkSoldier.clear_shared_caches()` 保证 **0 ObjectDB 泄漏**；
     - 距离玩家 `>24m` 的远景小兵启用 30Hz 隔帧骨骼步进，**RX 590 在 32 名全精模 Nord52 战士实时激战下稳锁 `58.82 FPS`（`p95 = 23.30 ms`）**。
  2. **地基 #2 — 完整独立游戏外壳：`GameSettings` + `InputMap` + 3D 实景主菜单 + `Esc` 真暂停设置菜单**：
     - 新增 `scripts/siege/game_settings.gd`：注册标准 Godot `InputMap` 动作并持久化保存 `user://settings.cfg`（鼠标灵敏度 / 主音量 / 均衡60帧 vs 高画质 SSAO+体积雾+辉光 / 默认 1P/3P 视角）；
     - 新增 `scenes/nord_menu.tscn` + `scripts/siege/nord_menu.gd`：实时 3D 城墙与铁壁百夫长主菜单，一键进入「城墙攻防战 `NordSiege`」或「角色演武场 `CharacterGym`」或实时调画质/灵敏度；
     - `NordSiege` 内按 `Esc` 真正暂停战斗并弹出设置面板（实时生效画质与灵敏度、重开、返回主菜单）；根目录 `NordSiege.bat` 默认进 3D 主菜单（传 `--direct` 可直入城墙）。
  3. **地基 #3 — 完整攻城空间闭环（攻城锤撞门破城 + 双侧内城下墙木梯 + 城墙 6 座水滴火盆）**：
     - 接通 `world.ram_struck_this_frame`：攻城锤每撞一次扣城门耐久（顶部战况条实时显示 `城门 XX%`），归零后撞碎木门（`world.open_gate()`）、触发号角与火光、增援守卫进内城并引导敌军分兵从城门涌入；
     - 在城墙内侧建造左右 2 座风化橡木下墙木梯（`SiegeNav.INNER_STAIRS` + `nord_siege.gd`），玩家与守军可顺畅下墙死守内城庭院；
     - 在不修改冻结 `world_builder.gd` 的前提下，自动隐藏其旧版 6 处锥形火堆并替换为 `fire_flame.gdshader` 水滴火舌。
  4. **地基 #4 — Blender 5.2.5 LTS 专用 `climb_ladder` 攀梯动作 + 盘活全部 102 个录音与真人 3D 战吼**：
     - 在 `tools/nord52/motion.py` 新增解析 2-Bone 腿部 IK 驱动的 `climb_ladder` 循环动作（前倾贴梯、高抬膝交替踏横档、抬头仰望城垛、左臂举盾护顶），已在 Blender 5.2.5 LTS 为全部 4 套兵种重新烘焙至 22 段动作库并导入 Godot；
     - 全面接通 `AudioManager` 现成的 `warhorn` 战争号角、`sword_clash` 刀剑交鸣、`headshot` 爆头音、`arrow_nock / bow_strain` 拉弓蓄力音，以及 3D 真人战场吼声 `call_out("push" / "hurt" / "cry" / "host")`。
- **本轮全量 5 套 DX12 回归与 32 人实机压测（112/112 全绿，0 ERROR / 0 ObjectDB 泄漏）**：
  - `tests/nord52_siege_verify.gd`：**25/25 全通过**（冷加载 `1.17s`；**32 人同屏城墙激战 `58.82 FPS`，`p50 = 16.08 ms`，`p95 = 23.30 ms`**；实机截图位于 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\siege\`）；
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（VRAM 压缩检查全绿，`CharacterGym` 零回归）；
  - `tests/nord52_roster_review.gd`：**14/14**；`tests/nord52_fire_weight_verify.gd`：**21/21**；`tests/nord52_r6_verify.gd`：**18/18**；
  - **冻结文件 SHA-256 核验完全一致**：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。

---

## 2026-12-12 · Nord52 R7：模块化重构平行城墙攻防战场 `NordSiege` M1 实机上线 · RX 590 满帧 58.66 FPS（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮重大突破（彻底绕开 2909 行旧单体 `main_siege.gd`，零改动旧主战场与原 PCK，平行新建 6 模块干净架构）**：
  1. **6 模块彻底解耦架构（`scripts/siege/`，每个文件 90~380 行、单职责清晰可控）**：
     - `scripts/siege/siege_nav.gd`（92 行）：复用 `WorldBuilder` 城墙/箭塔/3 路斜云梯/攻城锤顶面与河谷地形的统一导航与防穿墙几何。
     - `scripts/siege/siege_player.gd`（315 行）：直接接入全套 Nord52 1P 真人体 30 指骨露指战手套（`NordFPRig`）+ 3P 右肩视角（`BenchmarkSoldier` 铁壁百夫长）+ 城墙/云梯上下走位与跳跃 + 体力/血量/盾牌格挡 + 挥砍顶点延迟命中判定、30~48ms 打击顿帧与镜头微震。
     - `scripts/siege/siege_unit.gd`（388 行）：实战 Nord52 士兵 AI（守城盾墙/守城神射手/攻城举盾爬梯狂战与霜境卫士/谷底盾牌掩体弓手/第 3 波铁壁百夫长 Boss）+ 与玩家及友军的防穿模列阵分离 + 内置 Jolt Physics 死亡坠落布娃娃（云梯/城墙击杀真实翻滚坠落、落地后释放刚体 0.00ms 静态开销）。
     - `scripts/siege/siege_arrows.gd`（195 行）：统一敌我与玩家精雕三羽箭（`NordWeapons.ARROW_PS`）弹道 + `NordFire` 水滴火舌/火星尾迹 + 连续防穿模检测 + 正面顶盾 84% 减伤插盾 + 爆头 2.2× 与灼烧 DoT。
     - `scripts/siege/siege_director.gd`（225 行）：开局 1 秒直入城墙攻防激战（10 守军 + 玩家 vs 14 攻城峰值 = 24 人满帧编制）、3 波递增攻势 + 第 3 波铁壁百夫长 Boss、全城火箭齐射（`F`）与城门滚油倾泻（`G`）。
     - `scripts/siege/nord_siege.gd`（295 行）：超薄总控，复用 `WorldBuilder` 城堡峡谷 + 极简老滚风战况 HUD（动态准星/命中反馈 X/目标敌兵血条与灼烧倒计时/左下生命体力盾条/战况播报）。
  2. **独立验收入口与最小零影响底座扩展**：
     - 新增场景 `scenes/nord_siege.tscn` 与根目录双击启动脚本 `NordSiege.bat`；
     - 仅在 `scripts/benchmark_soldier.gd` 新增 3 个默认无副作用属性（`ground_y := 0.0`、`allow_lethal := false`、`enemy_team := false` 敌军红盾覆写），并给 `scripts/nord_fire.gd` 声明 `class_name NordFire`，`CharacterGym` 34/34 全项零回归。
- **本轮全量实机回归、实测帧率与冻结核验（DX12，RX 590）**：
  - `tests/nord52_siege_verify.gd`：**16/16 全通过**（`SIEGE_DONE failures=0`，0 ERROR / 0 ObjectDB 泄漏），实机截图位于 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\siege\`：
    - 完整城堡+山谷+开局 18 名 Nord52 战士冷启动加载：**`2.88 秒`**；
    - 全场景 21+ Nord52 战士实时爬梯、城墙白刃战、火箭齐射、滚油爆燃实测：**`58.66 FPS`**（`p50 = 15.68 ms`，锁满 60Hz VSync）。
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（`DONE failures=0`，`CharacterGym` 零回归）。
  - **冻结文件 SHA-256 核验完全一致**：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。

---

## 2026-12-12 · Nord52 R6：Blender 5.2.5 精雕老滚剑箭 + NordWeapons 架构去重 + 打击顿帧准星 + 24人同屏 58.5 FPS 实测（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮重大重构与《老滚5》对标落地（主战场与原 PCK 保持零改动）**：
  1. **Blender 5.2.5 LTS 精雕诺德钢剑与三羽倒刺战箭（彻底淘汰旧版 20 面纸片剑与方块羽毛箭）**：
     - 新增生成器 `tools/nord52/build_nord_weapons.py`，按原武器精确坐标原点与轴向生成两套独立精模，零改动冻结 `assets/models/weapons/*.glb`：
       - `assets/nord52/nord_sword.gltf`（`91 KB`）：双刃透镜截面中央血槽钢刃（`Sword_Steel`）、微翘八角锻铁护手+雨盾护刃舌+倒角轮式剑首（`Sword_Iron`）、收腰三道缠绳棱 2K 缝线皮柄（`Sword_Leather`）、古铜束环与剑首徽章镶嵌（`Sword_Brass`）；1P 视口额外微转 `17°` 展示剑身血槽与刃面反光。
       - `assets/nord52/nord_arrow.gltf`（`28 KB`）：双倒刺菱形穿甲阔箭头+缠铁套筒（`Arrow_Head`）、圆锥修型红杉箭杆与尾部弦槽（`Arrow_Wood`）、3 片 `120°` 弧形抛物线剪裁尾羽+缠线束带（`Arrow_Fletch`）。
  2. **武器与盾牌装配架构去重（新建唯一真相源 `scripts/nord_weapons.gd`）**：
     - 合并 `scripts/nord_fp_rig.gd`（精简 `-111` 行）与 `scripts/benchmark_soldier.gd`（精简 `-92` 行）中总计 **203 行** 重复的盾牌/钢剑/箭矢构造与材质覆写代码；
     - 在 `NordWeapons.swap_bow_arrow` 替换旧箭前调用 `BenchmarkSoldier.detach_materials(old)` 再同步释放，彻底杜绝 Godot 4.8 `RenderingServer` `Parameter "material" is null` 报错。
  3. **《老滚5》战斗打击感、准星 HUD 与可互动受击靶人（`scripts/character_gym.gd`）**：
     - 新增极简老滚风准星（战弓随蓄力动态收束四向细线、剑盾菱形准心在举盾时转暖金、命中瞬间闪烁金色斜 X 命中反馈；仅 1P/3P 手操显示，不干扰任何自动验收截帧）；
     - 新增顶部居中老滚风目标血条（`草人箭靶 · HP/200` + `🔥灼烧` 倒计时）；
     - 新增 1P/3P 真实近战延迟顶点命中判定（轻斩 `-32` / 重劈 `-58` / 盾击 `-18`）、`30~48ms` 打击顿帧（Hit-Stop）、镜头微震与稻草靶人阻尼弹簧受击后仰晃动（弓箭与刀剑命中均触发）。
  4. **庭院火盆全面升级（`scripts/nord_court.gd`）**：
     - 4 座庭院火盆彻底替换旧版 `embers.gdshader`，统一接入 `fire_flame.gdshader` 水滴火舌 + 锻铁盆口加厚沿 + 灼热发光炭床。
- **本轮全量实机回归、开机耗时与 RX 590 性能实测（DX12 Forward+）**：
  - **开机冷加载耗时**：`968.17 ms`（不足 1 秒）。
  - **RX 590 真实 DX12 帧率（`1600×900` 窗口 / `2000×1125` 实际渲染分辨率，VSync 60Hz）**：
    - 单兵奔跑 `run_open`：**59.03 FPS**（`p50 = 15.62 ms`）；
    - 全身插满 24 支新精雕羽箭 `marks=24`：**58.03 FPS**（`p50 = 15.64 ms`）；
    - 8 人持剑盾冲锋阵 `rank8`：**58.49 FPS**（`p50 = 15.65 ms`）；
    - **24 人同屏冲锋方阵 `rank24`**：**58.45 FPS**（`p50 = 15.81 ms`，`p95 = 25.95 ms`）。
  - **6 套自动验证全绿（87/87 全通过，0 ERROR / 0 ObjectDB 泄漏）**：
    - `tests/nord52_r6_verify.gd`：**18/18**（`R6_DONE failures=0`）；
    - `tests/nord52_hand_audit.gd`：7/7 微距实机图全绿（`HAND_AUDIT_DONE`）；
    - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34**（`DONE failures=0`，VRAM 压缩检查全绿）；
    - `tests/nord52_roster_review.gd`：**14/14**（`ROSTER_DONE failures=0`）；
    - `tests/nord52_fire_weight_verify.gd`：**21/21**（`FW_DONE failures=0`）；
    - `.\tools\nord52\verify.ps1 -Mode Performance`：全绿（`PERF_EXIT=0`）。
  - **冻结文件 SHA-256 核验完全一致**：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。
- **下一步架构建议（待用户拍板）**：
  - 单兵模型、1P/3P 真手手套、精雕剑箭、重心动作、火箭灼烧与 24 人同屏 58.5 FPS 均已达标；当前真正需要重构的是 **121 KB 单体旧脚本 `main_siege.gd`**。建议不再往旧 `main_siege.gd` 塞代码，而是先做「1v1 活人陪练对抗（格挡/弹刀/破防/布娃娃击杀）」或直接模块化新建 `WallSkirmish` 12v12 实战城墙攻防场景。

---

## 2026-12-12 · Nord52 R5：真人体 Blender 5.2.5 第一人称/第三人称 2K 缝线露指战手套 + 实手握盾拉弓彻底重构（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮重大突破（彻底淘汰 1P 代码圆柱管子手，主战场与原 PCK 零改动）**：
  1. **2K 战损手部皮肤 + 中世纪缝线油鞣革露指战手套贴图体系（`tools/nord52/gen_hand_textures.py` + `tools/nord52/build_fp_hands.py`）**：
     - 程序化烘焙 2K 油鞣马鞍皮缝线战手套三通道 PBR 贴图：`assets/nord52/nord_glove_albedo_2k.jpg`、`nord_glove_normal_2k.jpg`、`nord_glove_orm_2k.jpg`（含卵石皮纹、弯折褶皱、打蜡麻绳缝线沟槽、磨白做旧高光与深色缝隙 AO，全部开启 VRAM `compress/mode=2` + mipmaps）；
     - 基于 3D 骨骼指节直接向 MPFB2 手部 UV 精准投射指节皮褶、温热指节红润、手背肌腱微纹理与指甲边缘，生成 `assets/nord52/nord_hand_skin_albedo_2k.jpg` 与 `nord_hand_skin_normal_2k.jpg`。
  2. **第一人称真人体 30 指骨手套手臂总成（`assets/nord52/fp_arms.gltf` + `scripts/nord_fp_rig.gd`）**：
     - 彻底替代 `CharacterGym` 中旧版代码拼装的圆柱手臂/圆球拳头（且**零改动**主游戏共享的 `fp_sword_shield.gd`、`fp_bow.gd`、`main_siege.gd`）；
     - 直接从 Blender 5.2.5 LTS `nord_master52.blend` 提取真实高精度 MPFB2 双臂与 30 根独立指骨、贴合雕刻露指缝线战手套（`FP_BattleGloves`，露出真实指节与指甲）、零悬浮贴合锤打钢手背护甲片（`FP_KnucklePlates`）、黄铜指节铆钉、皮革腕带与做旧钢护臂；
     - 接入精确解析式 2-Bone 臂部 IK，实时驱动：
       - **1P 剑盾**：真实戴手套左手紧握深橡木盾内侧皮柄，真实右手紧握暗铁格挡护手长剑，支持老滚顶盾格挡、盾击、3 段劈砍及 30 支实时插盾箭矢/火箭同步（箭簇穿板可见）；
       - **1P 战弓**：左手露指手套握紧反曲弓把，右手地中海三指真手指零延迟紧贴实时弓弦搭箭处，拉满弓直瞄靶心并搭载 `fire_flame.gdshader` 水滴燃火火箭；
       - 四兵种（霜境卫士 / 苍林游侠 / 破盾狂战 / 铁壁百夫长）1P 护臂/手套/衣袖实时随切同步。
  3. **第三人称（3P）全员统一露指战手套与武器握柄升级（`tools/nord52/gloves3p.py` + `atelier.py` + `build_roster.py` + `benchmark_soldier.gd`）**：
     - 为全部 4 套 3P 兵种（`vanguard / ranger / raider / captain`）在 Blender 5.2.5 LTS 同步装配贴合露指 2K 缝线战手套（`Nord_BattleGloves`），彻底消除 1P/3P 割裂与“穿重甲光手拿兵器”违和感；
     - 同步升级 3P 盾牌内侧深色缝线皮握柄 + 锻铁加固条，以及长剑护手/剑柄材质（去锈斑块、换锤打暗铁与缝线皮柄）。
- **本轮全量实机回归与冻结核验（DX12，RX 590）**：
  - `tests/nord52_hand_audit.gd`：1P/3P 7 张微距实机图逐帧验收通过（`HAND_AUDIT_DONE`，位于 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\hand_audit\`）。
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（`DONE failures=0`，全部新增贴图 VRAM 压缩全绿）。
  - `tests/nord52_roster_review.gd`：**14/14 全通过**（`ROSTER_DONE failures=0`）。
  - `tests/nord52_fire_weight_verify.gd`：**21/21 全通过**（`FW_DONE failures=0`）。
  - 4 份日志均 **0 ERROR / 0 ObjectDB 泄漏**；冻结文件 SHA-256 核验完全一致：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。

---

## 2026-12-12 · Nord52 R4：对标《老滚5》全维度视觉/动作/第一人称统一精修（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮新增完成（自主逐帧 DX12 视觉审计 + 精准修复，主战场与原 PCK 零改动）**：
  1. **第一人称（1P）护臂与 Nord52 四兵种外观统一（`scripts/character_gym.gd`，零改动共享 `fp_sword_shield.gd` / `fp_bow.gd`）**：
     - 彻底消除此前 1P 视角亮白塑料感镀铬手臂与 3P 暗钢重甲割裂的问题；新增 `_sync_fp_arm_style()`，切任何兵种时 1P 剑盾/战弓双臂实时同步对应材质（霜境卫士黑钢+古铜、苍林游侠森棕鞍革、破盾狂战黑铁、铁壁百夫长亮银钢）。
  2. **对标《老滚5》招牌姿态全面微调（`tools/nord52/motion.py`）**：
     - **站立持剑盾待机（`carry`）**：由原本贴腹竖举的僵硬姿势改为老滚招牌的微向外斜提戒备姿，左盾自然微沉露胸甲轮廓；
     - **举盾格挡（`guard`）**：盾牌微下压让双目与眉弓凌厉地露出在盾牌钢边上方（彻底摆脱此前被自己盾牌糊脸的违和感），同时仍 100% 格挡正面 5 箭（`FRONT count 5`）；
     - **拉弓与单手剑左手（`bow_high` / `single` / `loose`）**：放平拉弓右肘防顶穿右肩甲；单手剑模式下空左手自然微握半拳不再僵直摊掌。
  3. **近景质感与 4 兵种面部/毛领/箭袋精修（`pile.gdshader` + `atelier.py` + `build_roster.py` + `benchmark_soldier.gd`）**：
     - 升级 `pile.gdshader` 多层发丝细化与根部柔和明暗，并将 `vanguard` / `raider` 狼皮领底层改为带皮质纹理的深色皮背托 + 更细密自然垂坠毛束，彻底消除近景宽纸片/顶边平滑色块；
     - 为 `captain` 生成专属做旧铁灰银发贴图 `assets/nord52/captain_hair_silver.png`（已自动开启 VRAM `compress/mode=2`）及配套花白胡须，打造老滚图留斯将军/老兵指挥官既视感；
     - 清除 `raider` 右裸肩多余灰色织片，拉近靴子/皮裙（`HideSeams`）与毛呢长裤（`Nord_Trousers`）的法线颗粒与深色厚重度，消除“玩具胶靴感”；
     - 为弓手背后箭袋（`HeroQuiver`）装填 7 支红/深灰尾羽实箭并调高至右肩上方，满弓侧影辨识度大幅提升。
- **本轮全量实机回归与冻结核验（DX12，RX 590）**：
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（`DONE failures=0`，`FRONT count 5`，`KNEE flexion 102.28°`，全部贴图 VRAM 压缩全绿）。
  - `tests/nord52_roster_review.gd`：**14/14 全通过**（`ROSTER_DONE failures=0`）。
  - `tests/nord52_fire_weight_verify.gd`：**21/21 全通过**（`FW_DONE failures=0`）。
  - 三份日志均 **0 ERROR / 0 ObjectDB 泄漏**；冻结文件 SHA-256 核验完全一致：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。

---

## 2026-12-12 · Nord52 R3：全身下盘重心转移劈砍 + 烈焰火箭实射/爆燃灼烧体系（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮新增完成（严格使用便携 Blender 5.2.5 LTS + MPFB 2.0.18，主战场与原 PCK 零改动）**：
  1. **修复劈砍/重劈/盾击重心问题 — 全身 2-Bone 接地腿部 IK + 站立/跑动动态遮罩切换（`tools/nord52/motion.py` + `scripts/nord_motion.gd`）**：
     - 根因：此前 `NordMotion` 的战斗 OneShot 锁定仅放行上半身，站立挥砍时骨盆和双腿钉在直腿 `resting` 待机帧上，导致“上身前倾、下盘不随重心走、头重脚轻”。
     - 解法：在 `motion.py` 内置解析式 2-Bone 接地腿部 IK 求解器 `solve_grounded_legs()`（前外侧膝极点防反折 + 自动贴合石板地面 `y=0` 零浮空），并为全部 5 个战斗动作（`swing_a / swing_b / chop_heavy / bash / reel`）编写完整骨盆重心转移曲线（`COG_*`）：
       - 蓄力阶段骨盆后撤压向屈曲的右后腿（`z=-0.10m ~ -0.13m`）；
       - 爆发命中阶段重心猛向前冲并下沉（轻斩 `swing_a` 降心 `-12.1cm`、前扑 `+22.9cm`；重劈 `chop_heavy` 深蹲降心 `-16.8cm`、前跨 `+31.0cm`；盾击 `bash` 沉肩前压 `+15.8cm`），前左膝自然深屈承重、右后腿顺势后蹬伸展；
       - 四大兵种（`vanguard / ranger / raider / captain`）已全部在 Blender 5.2.5 LTS 重新烘焙并强制重载进 Godot；
     - `scripts/nord_motion.gd` 实现**站立/移动动态遮罩**：站立出手时关闭 `burst.filter_enabled` 播放完整全身重心弓步；奔跑/跳跃中出手时自动启用 `"combat_upper"` 遮罩，下肢步态丝滑不断腿。
  2. **烈焰火箭实射、专用火焰 Shader 特效与灼烧伤害体系（`assets/nord52/fire_flame.gdshader` + `scripts/nord_fire.gd` + `scripts/benchmark_soldier.gd` + `scripts/character_gym.gd`）**：
     - 新增专用缩放感知水滴形火焰着色器 `assets/nord52/fire_flame.gdshader`（四边柔化遮罩彻底消除矩形片硬边、支持 `intensity` 淡出与节点缩放）；
     - 新增独立特效模块 `scripts/nord_fire.gd`：箭尖燃火与微光、飞行流火拖尾 + 速度朝向细长火星与缕烟、命中爆燃火球与瞬闪光源、落地滞留燃箭、燃烧目标火舌与持续火星；
     - 实装完整火箭玩法与伤害结算：
       - **弓箭手实射**：1P / 3P / 环绕视角切至「战弓」按住左键蓄力松手即可真实射出火箭（同时支持 1P `fp_bow.fire_arrows_on` 与 3P `soldier_bow` 箭尖燃火）；
       - **白漫风稻草箭靶**：庭院前方 `(0, 0, 6.2)` 新增红白环稻草靶人，采用连续线段防穿透判定，射中触发穿刺伤害 + `+18` 火焰爆燃 + 6 秒持续起火灼烧（14 火伤/秒）；
       - **角色受击与顶盾结算**：新增「🔥 火箭齐射(4)」与「🔥 火箭特效/灼烧：开/关」按钮（快捷键 `4`）。未举盾命中触发物理穿刺 + `+18` 火焰爆燃 + 全身起火 5 秒（12 火伤/秒）；正面举盾格挡减伤 84% 物理并令 3 支燃箭密插盾面（仅吃 `+6` 灼热穿透与 `+14` 盾面焦灼，盾面燃箭同步到 1P 视角且不误点腰身）。
- **本轮实机回归与冻结核验（DX12，RX 590）**：
  - `tests/nord52_fire_weight_verify.gd`：**21/21 全通过**（`FW_DONE failures=0`，日志 0 ERROR / 0 ObjectDB 泄漏），逐帧视觉验收截图位于 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\fire_weight\`。
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（`DONE failures=0`，VRAM 压缩检查全绿）。
  - 冻结文件 SHA-256 核验完全一致：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。

---

## 2026-12-12 · Nord52 R2：选项 A 战斗动作重构 + 4 兵种写实矩阵（历史留存）

请先读 [开发须知](AGENTS.md) 与 [Nord52 基线说明、素材署名和性能实测](docs/NORD_52.md)。以下记录本轮最新进展、实测数据与下一步。

- **本轮新增完成（严格使用便携 Blender 5.2.5 LTS + MPFB 2.0.18，主战场与原 PCK 零改动）**：
  1. **选项 A 战斗动作全面重构（`tools/nord52/motion.py` + `scripts/nord_motion.gd` + `scripts/benchmark_soldier.gd`）**：
     - 升级 `NordMotion` 动画树：为 `burst` OneShot 新增 `"combat_upper"` 全上半身骨骼遮罩（放行 `Spine02/Spine01/Spine/LeftShoulder/RightShoulder/neck/Head` + 双臂，下肢继续 100% 走 CMU 动捕走/跑/跳）；
     - 重写全部战斗动作的非线性关键帧动力学曲线（慢蓄力 → 爆发甩斩 → 过冲卸力 → 自然回架，同时头部逆向锁定目标、左盾反方向配重回拉防穿模）：
       - `swing_a`（0.64s 右斜上蓄力→腰带臂对角爆发斜斩）、`swing_b`（0.66s 左回手反手横撩）；
       - **新增独立重劈 `chop_heavy`**（0.92s 仰胸高举过顶蓄力+短暂停顿→深压脊柱力劈华山），`trigger_slash(true)` 已直连此独立动作；
       - 重做 `bash`（0.50s 沉肩全上身前撞盾击）与 `reel`（0.44s 上身猛仰受击硬直）；
       - 修正 `carry / stride_walk / stride_jog / guard` 的持盾贴肋角度与持剑摆臂，左盾内收至 `0.055m` 更贴合拳背。
  2. **对标 GPT 工艺新增 3 套独立写实兵种（全员 Blender 5.2.5 + MPFB2 独立脸型/肤质/战纹/发型胡须/雕刻护甲 + 共享 21 段动作库 + 眨眼形变 + 外部 VRAM 压缩贴图）**：
     - 构建脚本：`tools/nord52/build_roster.py`（可全量或传参 `-- ranger / raider / captain` 单独增量重建）。
     - **霜境卫士 `vanguard`**（`assets/nord52/vanguard.gltf`，4.66 MB）：暗钢黄铜层叠重甲 + 狼皮领 + 核桃棕大胡子。
     - **苍林游侠 `ranger`**（`assets/nord52/ranger.gltf`，2.90 MB）：精瘦弓手体型、年轻伤疤猎人面容、翡翠绿眼、波浪栗棕发、深松绿布兜帽领、铆钉交叉皮胸甲、左弓臂不对称皮肩甲（默认切弓姿）。
     - **破盾狂战 `raider`**（`assets/nord52/raider.gltf`，3.76 MB）：高大魁梧老兵体型、眉眼靛青战纹+鼻梁斜疤、冰灰瞳、铜棕武士发髻+分叉维京长胡须、不对称三刺黑铁重肩甲、黑铁带甲胸具+裸右臂铁臂环+狼皮肩披。
     - **铁壁百夫长 `captain`**（`assets/nord52/captain.gltf`，3.54 MB）：年长威严指挥官面容、深蓝瞳、修剪精干军官胡须、抛光银钢古铜金双层骑士肩甲、高领钢护喉、银钢胸甲+红宝石徽章、绯红金边百褶战裙与铁靴。
- **本轮实机回归与冻结核验（DX12，RX 590）**：
  - `.\tools\nord52\verify.ps1 -Mode Review`：**34/34 全通过**（`DONE failures=0`，`KNEE flexion 102.28°`，`FRONT count 5`，全部新增贴图 VRAM `compress/mode=2` + `mipmaps/generate=true` + `"vram_texture": true` 核验通过）。
  - `tests/nord52_roster_review.gd`：**14/14 全通过**（`ROSTER_DONE failures=0`，无 ERROR / 无 ObjectDB 泄漏）。
  - 冻结文件 SHA-256 核验完全一致：`scripts/main_siege.gd` = `AB4BD9CD873BF9903DB85A3E569C788C9020AC09C8C95D77783475B0F49F0AFD`，`..\IronBastion3D.pck` = `6C28752F0269ADA0A220CCDC9B4D75B660316237B8B30832BECECBE3AFD2EE73`。
  - 实机图位于 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\combat\` 与 `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52\roster_shots\`。
- **后续待打磨项**：
  1. 替换第一人称手臂模型为同套 Nord52 黑钢/皮甲护臂，实现 1P/3P 视觉统一；
  2. 在 `CharacterGym` 庭院或独立城墙小场景中支持 4 兵种混编小队实测（取代单一模型复制），接入敌我 AI 劈砍格挡对拼与城头齐射；
  3. 进一步柔化 `vanguard` / `raider` 近景狼皮领与胡须发片层次，并在验收定版后统一推广至主战场并打包。

---

## 2026-12-12 · Nord52 R1 基线交接（保留对照）

请先读 [开发须知](AGENTS.md) 与 [本轮交接、命令、素材署名和实测数据](docs/NORD_52.md)。以下旧交接保留用于追溯，工具版本、命令与当前缺陷以本节为准。

- 用户已确定对标《上古卷轴 5》原版的近景画质和动作，可以减少同屏人数。保留现有 Godot 4.8 工程和 DX12，先在独立庭院做角色。原主战场和正式 PCK 未改动，等角色验收后再集成。
- 现在所有 AI 统一使用 Blender **5.2 LTS**。已安装并测试 `D:\Games\blender-5.2.5-windows-x64\blender.exe` 和 MPFB 2.0.18。全量重建为 `.\tools\nord52\build.ps1 -Review`，仅验证为 `.\tools\nord52\verify.ps1 -Mode Review`。旧 4.2 和旧维京动作仅作为历史对照。
- [启动独立庭院](../CharacterGym.bat) · [15 秒无声预览](../Nord52-preview.mp4) · [实机图](docs/nord52/dusk.png) · [24 人测试](docs/nord52/rank24.png)。新默认角色是霜境卫士 vanguard，可切换旧模型。全身 24 支演示按 3，V 切换视角，F 看脸。
- 已用 CMU 动捕制作下肢和躯干动作，分层混合上肢、手指及单次动作。34 项检查通过。RX 590 在 1600×900 窗口下，24 个相同角色独立播放动画约 60 帧，开启垂直同步且未运行攻城 AI。
- 待做重点为上身重心、第一人称手臂、握持接触、胡须和毛领，之后验证一处有登城和齐射反馈的城墙小场景。当前仅为角色原型。勿将近景角色无差别复制到数千人战场。

---

## 下面是上一版历史记录

# Iron Bastion 3D — 交接文档（写实 0 号标杆战士 · 给 GPT 评审与出谋划策）

> **更新时间**：2026-12-12  
> **当前阶段**：已完成独立「0 号标杆战士试衣间（CharacterGym）」及第一版基于 **Blender + MPFB2** 真实人体拓扑的写实诺德战士（彻底解决此前 AI 单张碎块 UV 糊脸问题）。  
> **严格红线**：在用户正式验收通过 0 号标杆战士前，**严禁修改主攻城战场 `scripts/main_siege.gd` 及主包 `IronBastion3D.pck`**；所有实验、动作、握持、贴图打磨均在隔离场景 `scenes/character_gym.tscn` 中进行。

---

## 1. 本地环境与一键入口

| 项目 | 绝对路径 | 说明 |
|---|---|---|
| Godot 工程根目录 | `d:\Games\IronBastion3D\iron-bastion-godot\` | Godot 4.8.stable，DX12 渲染 |
| 便携版 Godot 4.8 CLI | `D:\Games\godot4\godot_console.exe` | 支持 `--rendering-driver d3d12` 与 `--headless` |
| 独立试衣间一键启动 | `d:\Games\IronBastion3D\CharacterGym.bat` | 0.4 秒冷启，隔离主战场，含 360° 环绕、`F` 键一键贴脸看脸、新旧模型 A/B 对比、0.25× 慢放、正/侧箭靶测试 |
| 便携版 Blender + MPFB2 | `D:\Games\blender\blender.exe` | 当前安装的是 **Blender 4.2.23 LTS** + **MPFB 2.0.18**（注：2026 年底最新 LTS 为 **Blender 5.2 LTS**，且 MPFB 2.0.18 已兼容 5.2，可根据需要决定是否升级） |
| MPFB2 CC0 资产包 | `D:\Games\blender\portable\extensions\user_default\mpfb\data\` | 已解压 `makehuman_system_assets_cc0`、`skins01`、`hair01`、`eyebrows01` |
| 临时/截图工作区 | `D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\` | **严禁向 `D:\GoogleDrive\` 写任何临时/过程文件** |

### 最新实机对比截图（DX12 1280×720）
- 面部微距正面：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\01_face_macro_front.png`
- 面部 3/4 侧面：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\02_face_macro_34.png`
- 旧 AI 维京脸部对比：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\03_face_compare_old_viking.png`
- 全身老滚顶盾：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\05_fullbody_skyrim_block.png`
- 全身敞开跑动：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\06_fullbody_open_run.png`
- 全身满弓拉箭：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\07_fullbody_bow_draw.png`
- 正面 5 箭插盾：`D:\AGY_Workspace\_runtime\iron_bastion_bench\nord_benchmark_v2\08_pincushion_arrows.png`

---

## 2. 本轮已完成的核心资产与代码文件

1. **自动化角色生成脚本**：`tools/build_nord_benchmark_blender.py`
   - 用 MPFB2 生成真实人体解剖拓扑男性诺德人（1.88m），烘焙 15 个老滚风面部雕刻 Target（方下颌、眉弓前突、颧骨立体）。
   - 生成连续 2048×2048 脸部皮肤贴图与微毛孔法线：`assets/textures/nord_skin_albedo_2k.jpg`、`assets/textures/nord_skin_normal_2k.jpg`（含精确 3D->UV 投影的 3 日胡茬、左颊战疤、眉间川字纹，已开启 Godot VRAM 压缩 + mipmaps）。
   - 装配高模冰蓝眼球（已剔除 glTF 中会发黑的透明角膜外罩，改由 Godot `clearcoat=1.0` 提供湿润高光）、柔边 Alpha 粗犷男眉 `eyebrow012`、带法线卷发 `short02`。
   - 绑定标准 52 骨 Mixamo 骨骼（含 30 根手指骨）并重命名为项目规范（`Hips`/`Spine02`/`Spine01`/`Spine`/`neck`/`Head`/`LeftArm`...），基于骨骼权重裁剪出 11 件 2K PBR 护甲组件，清洗全部辅助顶点组（零穿模/零拉丝）。
   - 导出模型：`assets/models/characters/nord_hero_benchmark.glb`（当前 **33.68 MB**，含 16 套动作与嵌入式 2K 贴图，未来推广到大战场前需外部贴图共享+轻量化至 5–8 MB）。
2. **独立 0 号标杆战士控制器**：`scripts/benchmark_soldier.gd`
   - 区分多材质写实模型（`_is_multipbr = true`，启用 Godot 4 皮肤 SSS、眼球 Clearcoat+微弱眼窝补光、头发 Alpha Depth Pre-pass、金属/皮革/粗毛呢分区材质）与旧版单图集 AI 模型。
   - 含 30 根手指握拳控制、左盾右剑分离、顶盾正面减伤 84% 密插箭矢 / 90° 侧面 0% 格挡全伤验证逻辑。
3. **独立试衣间主控与测试**：`scenes/character_gym.tscn`、`scripts/character_gym.gd`、`tests/nord_benchmark_verify.gd`。

---

## 3. 用户最新验收反馈（5 大待攻克问题与精准根因定位）

用户亲自进试衣间验收后，肯定了脸部与贴图的巨大进步，但明确指出以下 **5 个核心痛点**，希望 GPT 一起评估最佳工业级改造方案：

### 痛点 1：动作依然不够自然流畅
- **当前根因**：
  1. `nord_hero_benchmark.glb` 的 16 套动作全部是从旧 AI 模型 `viking.glb` 逐帧重定向过来的；原 `viking.glb` 动作本身帧数短（11–40 帧）、重心僵硬、带有旧式低模风格。
  2. `scripts/benchmark_soldier.gd` 第 `533–614` 行在每帧动画后用 `_aim_bone_segment()` 强行覆写了 `LeftArm / LeftForeArm / RightArm / RightForeArm` 的方向向量，导致上肢与下半身步态脱节、发僵。
- **建议探讨方向**：引入真正的真人动捕库（Mixamo 免费剑盾/长弓/跑跳全套 FBX、开源 Mocap 或 Cascadeur 精修），配合 Godot 4.8 原生 **`AnimationTree` + `BoneMask`（上下半身分层混合）+ 过渡融合**，淘汰手写死拧骨骼向量。

### 痛点 2：手握剑、手握弓的握持形态不对
- **当前根因**：
  1. `LeftGripSocket` / `RightGripSocket` 在导出时直接照搬了旧 `viking.glb` 的世界朝向，但 MPFB2 Mixamo 手掌骨与 `viking.glb` 的局部 Roll 滚转轴和掌心朝向存在夹角，导致剑柄与弓把未完全嵌在虎口和掌心内，大拇指与四指环抱位置有偏离。
  2. `benchmark_soldier.gd:615-635` 的 `_apply_finger_grip()` 对近节/中节/远节 3 节指骨统一旋转 `1.08 rad`，缺乏真实人手握持的渐进弯曲（掌指关节 60° / 近端指间 80° / 远端 50°）及**拇指对掌扣压（Thumb Opposition）**，且持弓时左掌虎口推弓、右手指勾弦（地中海式三指勾弦）应与握剑拳区分。
- **建议探讨方向**：在 Blender 或 Godot 中做专门的握剑/握盾/持弓/勾弦手型 Pose 预设（甚至作为独立 Hand Pose Animation Track 叠加在手指骨骼遮罩上），并毫米级校准剑柄/弓把 Socket 到虎口中心。

### 痛点 3：跳跃时腿不会弯
- **当前根因**：
  - 见 `scripts/benchmark_soldier.gd:542-545`：起跳离地后仅对左右大腿（`_b_lthigh -> _b_lcalf`、`_b_rthigh -> _b_rcalf`）做了轻微前抬，**完全没有对小腿/膝盖（`_b_lcalf -> LeftFoot`、`_b_rcalf -> RightFoot`）做向后屈膝旋转**，导致人物滞空时双腿几乎笔直像“直腿蹦”。
  - 同时底层 `AnimationPlayer` 在跳跃期间仍在循环播放 `idle_shield` / `jog`，没有真正的 `jump_start -> jump_loop(屈膝收腿) -> jump_land(屈膝缓冲)` 三段式动画状态机。
- **建议探讨方向**：短期可立刻补齐大腿前抬 + 小腿后折屈膝 + 落地膝盖缓冲；长期接入真动捕 `Jump Start / Fall Idle / Landing` 三段式动作并由 `AnimationTree` 状态机驱动。

### 痛点 4：身上插箭可以多插几支（强化《老滚5》箭猬感）
- **当前代码位置**：`scripts/benchmark_soldier.gd` 第 `44` 行（`MAX_SHIELD_ARROWS := 12`）与第 `455` 行（`stuck_body_arrows.size() > 8`），且命中身体时目前仅挂载到 `head_attach` 或 `torso_attach`（`Spine01`）两个节点。
- **建议探讨方向**：
  - 将盾面插箭上限提升至 `24–30` 支、身体插箭上限提升至 `20–24` 支；
  - 扩展骨骼挂载点至全身主要部位（`Head`、`Spine`、`Spine01`、`LeftArm`、`RightArm`、`LeftUpLeg`、`RightUpLeg`），根据箭矢世界命中点距离最近的骨骼自动吸附，并保留真实的入射角度与入肉深度；
  - 在 `CharacterGym` 面板增加“齐射 10 箭 / 乱箭攒身”测试按钮，方便直观爽测。

### 痛点 5：贴图与角色美术能否继续拔高（迈向《老滚5 重制版/骑砍2》）
- **当前瓶颈**：
  1. 脸部已从糊脸跃升为连续 2K 真人拓扑，但头发仍是早期 MakeHuman 单层片，且缺少 **3D 诺德大胡子/编发** 与更丰富的皮肤粗糙度/高光分区贴图（目前皮肤粗糙度是统一值 `0.64`，未区分T区微油光 vs 脸颊哑光）。
  2. 当前护甲（胸甲/肩甲/护臂/皮裙/护领）是通过脚本从裸体网格表面直接膨胀抽壳 + 平铺无缝贴图生成，轮廓偏贴身、缺少**独立高模结构件**（立体铆钉、皮带扣带、锁子甲内衬、真实毛片狼皮领、胸甲弧面棱线）以及**烘焙 AO + 边缘掉漆磨损（Curvature/Wear）贴图**。
  3. 当前单个 GLB 为 33.68 MB（因嵌入式 2K 贴图重复打包），上百人攻城前必须改为共享外部贴图 + LOD（近景高模 / 中远景减面）以保 GTX 960 流畅帧率。

---

## 4. 希望 GPT 重点评估与给出的建议

1. **工具链选型**：是否建议将本地 Blender 从 4.2.23 LTS 升到最新 **5.2 LTS**，或者结合 **Mixamo 动捕 + Cascadeur + Godot 4.8 AnimationTree / TwoBoneIK3D**？针对“真实中世纪铠甲资产”，有无更高效的开源/CC0/AI+烘焙混合管线（比人体抽壳质感高一个档次，且支持换装换皮）？
2. **动作与握持重构架构**：如何最干净地把 `BenchmarkSoldier` 从当前“旧重定向 + 代码硬拧手臂”升级为**大厂标准的 `AnimationTree` 分层混合（下半身步态/跳跃屈膝 + 上半身剑盾/拉弓 + 手指握持独立轨道）**？
3. **分阶段落地优先级**：先做哪两项能最快让用户在 `CharacterGym` 里感受到“动作自然 + 握剑握弓精准 + 跳起屈膝 + 满身插箭 + 铠甲质感再升一级”？
