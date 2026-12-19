# 《铁壁孤城 3D》Colab Pro+ G4（RTX PRO 6000 Blackwell 96GB）一条龙资产升维总规划

> **存档说明**：本文件为《铁壁孤城 3D》G4 资产升维工程的仓库常驻规划文档（2026-12-17 制定），经对全项目现役资产审计与 2025–2026 开源模型商用协议、Blackwell (`sm_120`) 兼容性核查后定稿。

---

## 一、核心原则与避坑红线

1. **100% Steam / itch 全球商业发行合规**：
   - 严禁使用非商用或地域受限模型入包：`MMAudio` (CC BY-NC)、`TangoFlux` (WavCaps NC)、`Hunyuan3D 2.1/2.5` (Tencent NC)、`Ubisoft CHORD` (Research-Only)、`Qwen-Image-2.1` / `FLUX.1-dev` (NC)、`SMPL-X` (MPI NC)、`HY-Motion 1.0` (排除 EU/UK/KR)。
2. **不重复造轮子，不破坏性能底座**：
   - 保留已有的 Poly Haven 2K CC0 实拍扫描地形/石墙/木板/HDRI 天空；
   - 士兵可动人形继续使用本地 Blender 5.2.5 + MPFB2 52 骨拓扑，绝不用 AI 生成绑定人形；
   - 1P 挥砍手腕修正与 3P 动作扩充留本地（本地解剖锁修 1P + Mixamo/CC0 丢进 `tools/nord52/mocap_inbox/`）。
3. **Blackwell (`sm_120`, CUDA 12.8) 兼容与云盘隔离**：
   - 必须使用 PyTorch `cu128` + `TORCH_CUDA_ARCH_LIST="12.0"`；`TRELLIS.2-4B` 内置 CPU Marching Cubes 回退补丁及顶点数校验（不足自动回退 `VAST-AI/TripoSG`）；
   - ~59 GB 模型权重仅缓存于 Colab 本地 `/content/hf_cache/`，严禁写入 Google Drive；仅通过 `G:\我的云端硬盘\H3_Batch\IronBastion_G4\` 交接轻量成品与联系表（~350–550 MB）。

---

## 二、经核验的 100% 商用安全开源模型清单

| 阶段 | 任务 | HuggingFace Repo ID | 商用许可 | 显存 / 下载体积 | 备注 |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **Stage 1A** | 4 首无缝交响守城 BGM | `ACE-Music/Ace-Step1.5` | **MIT** | ~6 GB / ~8 GB | 每首抽 3 Seed，本地 FFmpeg 做无缝循环 PCM16 WAV |
| **Stage 1B** | 48 条战斗 SFX + 立体声底噪 | `OpenSound/EzAudio` (`s3_xl`) | **MIT（零 Token 公开直拉）** | ~5 GB / ~3.5 GB | 免 Token、100% 商用合规 |
| **Stage 1C** | 48 条中英双语指挥官战术语音 | `Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign` | **Apache 2.0** | ~6 GB / ~4 GB | 12 战术触发点 × 中/英 × 2 变体 |
| **Stage 2/3** | 武器道具纯灰原画 + 7 套 Steam 头图 + 阵营纹章 | `black-forest-labs/FLUX.1-schnell` | **Apache 2.0** | ~24 GB / ~23.8 GB | 4 步极速，先审原画联系表再转 3D |
| **Stage 2** | 12 件硬表面武器/道具 3D + 原生 PBR | `microsoft/TRELLIS.2-4B`（备选 `VAST-AI/TripoSG`） | **MIT** | ~28 GB / ~16 GB | 本地 Blender 5.2.5 自动压面、定原点与 ORM 烘焙 |
| **Stage 3** | 专属纹章贴图法线/粗糙度推导 | `prs-eth/marigold-normals-v0-1` | **Apache 2.0** | ~4 GB / ~2.5 GB | 锁定 `v0-1`（Apache 2.0） |

---

## 三、分阶段一条龙施工表

- **阶段 0（✅ 本地已完成 · 0 G4 算力）**：
  1. 本地根治 1P 挥剑动作（`Spine` 躯干联动 + 2-Pass 前臂锁腕 + 球面圆弧插值 + 刃口对齐指关节）并已重打包验证（`IronBastion3D.pck` SHA-256 `2127A93C00460CC5A08A6BADC0763AE592265F3802F8069561F093ACED51F931`）；
  2. 已生成并语法校验 `tools/g4_pipeline/Colab_G4_IronBastion_AssetFactory.ipynb`（零 HF Token、不自动关机）、`iron_bastion_g4_jobs.json`、`process_g4_audio.py`、`clean_g4_meshes.py`，并将干净 Notebook 与清单同步至 `G:\我的云端硬盘\H3_Batch\`。
- **Stage 1–3（G4 · 纯 GPU 约 39 分钟 · 零 Token · 专注游戏本体，取消 Stage 4 CG 预告片）**：
  - `bgm_menu` (90s) / `bgm_wall` (120s) / `bgm_courtyard` (90s) / `bgm_victory` (45s)；
  - 18 类 × 3 变体中世纪战斗 SFX + `battle_ambience.ogg` + 新增 `arrow_storm_whoosh` & `oil_pour_roar`；
  - 12 战术点 × 中英双语 × 2 变体守城将军号令（接入 `audio_mgr.gd`，自动跟随 `GameSettings.lang`）。
- **Stage 2（G4 · ~20 分钟 · RX 590 严控面数）**：
  - 4 件英雄武器（长剑 `≤3.5K`、战弓 `≤2.2K`、战盾 `≤1.8K`、丹麦斧 `≤2.2K`）；
  - 4 件演武堂/城头焦点（精雕草人靶 `≤3.0K`、锻铁火盆 `≤1.4K`、补给箭桶 `≤1.2K`、滚油大锅 `≤1.6K`）；
  - 4 件攻城道具（指挥官大帐 `≤2.0K`、铁边木盾掩体 `≤1.2K`、削尖拒马 `≤1.0K`、门楼浮雕石徽 `≤1.5K`）。
- **Stage 3（G4 · ~10 分钟）**：
  - Steamworks 全部 7 套必填头图（`920×430` / `462×174` / `1232×706` / `748×896` / `600×900` / `3840×1240` / `1280×720` Logo）+ itch/B站/小红书封面；
  - 4 套阵营高精盾徽/战旗/1P 护臂贴图与法线。
- **Stage 4**：已按决策取消（暂不做 CG 宣传片，专注游戏本体）。
- **Stage 5（本地终验 · ~25 分钟）**：联系表人工/AI 审片 → FFmpeg 与 Blender 5.2.5 自动清洗导入 → 更新游戏内鸣谢与 Steam AI 披露 → 全量 12 套 DX12 回归 `TOTAL_ENGINE_ERRORS=0` + RX 590 64 人 ≥ 60 FPS 验收 → 导出正式包与免费分发 ZIP。
