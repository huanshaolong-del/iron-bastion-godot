# Nord52 动作重烘与一键投放说明（Mocap Inbox）
#
# 你随时可以把新的 Mixamo .fbx 或 Quaternius .glb 动画按下方槽位命名放进本目录，
# 然后执行（注意必须带 -MotionOnly 参数才会遍历全 4 兵种与 1P 动画）：
#   powershell -ExecutionPolicy Bypass -File tools\nord52\build.ps1 -MotionOnly
#
# 资产规格口径：
#   - 3P 四兵种（vanguard / ranger / raider / captain）：各含 27 条动画（24 个重定向槽位 + 3 个 30 指握持手型；部分待机/走跑/跳段复用同一源片段）
#   - 1P 第一人称（fp_arms.gltf）：含 21 条动画（12 段战斗动作按 60 Hz 采样 + 6 段循环待机/奔跑按 30 Hz 采样 + 3 个握持手型）
#   - 外部阶段依赖（默认位于 $env:NORD_STAGE，缺件时脚本将显式报错不再静默跳过）：
#       atelier.glb、roster/ranger_atelier.glb、roster/raider_atelier.glb、roster/captain_atelier.glb、fp_arms_raw.glb
#
# 支持覆盖的 3P 槽位文件名（未放入的槽位自动使用内置 tools/nord52/mocap_clips/）：
#   - resting / carry / guard / single
#   - walk / jog / stride_walk / stride_jog
#   - swing_a / swing_b / swing_c / chop_heavy / sprint_slash
#   - bash / reel / parry_recoil / climb_ladder
#   - bow_low / bow_high / bow_release / bow_walk
#
# Mixamo 下载建议参数：Format = FBX Binary (.fbx), Skin = Without Skin, FPS = 30, Keyframe Reduction = none
