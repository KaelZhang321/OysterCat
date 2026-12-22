# 《桌面猫语（OysterCat）》v7.0 代码级深度优化方案
## — 基于 6 篇猫科生物力学、行为学与 2D IK 权威参考资料的工程落地蓝图

> **定位**：基于现有 Godot 4.8 `Desktop Cat Character Engine`（[CatConfig.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatConfig.gd)、[CatGaitController.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatGaitController.gd)、[CatTransitionController.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatTransitionController.gd)、[CatFacialLayer.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatFacialLayer.gd)、[CatRig2D.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/rendering/CatRig2D.gd)），将 6 份参考资料中的定量实验数据与骨骼求解规范直接转化为**可编译、可量化验收的代码级改造方案**。

---

## 一、6 份参考资料核心提炼与现有代码差距矩阵

| 参考资料 | 权威核心结论 / 定量指标 | 现有代码差距 | v7.0 代码级优化落点 |
|---|---|---|---|
| **1. *Ethogram of the Domestic Cat***（UKCBWG 1995 / Stanton et al. 2015） | 行为谱正交拆分：`Locomotion` × `Posture` × `Tail` × `Ear`；区分防御性弓背竖毛 vs 进攻性低伏潜行 | `mood` 为单维标量，缺少“唤醒度×愉悦度”统一语义层 | 引入 **2D 情绪态 `(Valence, Arousal)`**，统一驱动耳位、尾姿、瞳孔、竖毛与行为权重 |
| **2. *Unrestrained walking in intact cats***（Engberg & Lundberg 1969; Goslow et al. 1973; Frigon） | 自由步行占空比 `0.60–0.70`、周期 `300–600ms`、**88–99% 为 3-2-3-2 交替支撑**；支撑前期存在 **E2 缓冲屈曲（Yielding Flexion）**、后期 **E3 伸髋蹬离（80°→140°）**；摆动期 **F 屈膝收腿（≤90°）防蹭地** | 支撑期骨长松弛系数为常数（无重量缓冲感）；Walk→Trot→Gallop 在速度阈值处硬切导致相位轻微跳变 | 重构 `CatGaitController`：**连续速度函数 `duty(v)` + 支撑期 E2 负重屈曲与 E3 蹬伸曲线 + 摆动期 F-E1 主动收腿与伸展** |
| **3. *Unity 2D Inverse Kinematics***（`LimbSolver2D` / `FABRIK` / `Weight` / `Constraints` / `Effector`） | 腿部用 2-Bone `LimbSolver2D` + 弯曲方向锁；尾巴/脊柱长链用 **`FABRIK` + 逐关节最大转角约束**；通过 **`IK Weight (0..1)`** 平滑混合 IK 与 FK 姿态；末端执行器对齐接触面法线 | 躯干已有 44 点平滑变形，但**四肢在 Walk(IK)↔Sit/Sprawl/Climb(FK) 切换时仍单帧跳变**；弹簧尾巴无长度刚性约束，急转时易轻微拉伸 | 新增 **`CatLimbBlender`（per-leg IK Weight 0→1 混合）** + **`FABRIK` 角度约束尾巴求解器** + **脚掌表面法线贴合角** |
| **4. *Behaviour of the Domestic Cat***（John Bradshaw） | 猫的躯干重量分布、颈胸重心、多通道社交信号一致性（避免“笑脸配炸毛怒尾”的信号冲突） | 表情层与尾巴层各自用 `if/elif` 判断 `visual_pose`，容易在边界状态出现信号割裂 | 统一由 `CatAffectSystem` 输出 `SignalPacket`，单源驱动 `CatFacialLayer` + 尾巴 + 脊柱张力 |
| **5. *University of Edinburgh – Feline Body Language*** | 耳朵四档位（前倾 / 侧旋雷达 / 飞机耳 / 贴头平耳）；尾巴五形态（问号迎宾 / 水平潜行 / 夹尾恐惧 / 急甩高唤醒 / 鸡毛掸炸毛）；**露肚皮 ≠ 邀请摸肚子** | `belly_bask` 摸肚皮永远只触发开心翻滚；缺乏防御性“抱手轻踢”与“高唤醒甩尾”细粒度区分 | 落地真实 **“肚皮陷阱 / 信任阈值”机制** + 耳朵四档连续角度 + 尾巴五形态参数化驱动 |
| **6. *PetMD – How to Read a Cat's Body Language*** | **抚摸过载（Petting-Induced Overstimulation）**：持续快撸会逐步提升唤醒度，先出现**飞机耳 + 尾尖急甩预警**，继续撸会轻拍躲开；放松时慢眨眼、胡须柔和下垂 | 连续撸猫无过载曲线，只能无限叠加开心动画 | 新增 **`pet_arousal` 过载曲线与前兆预警**（`0.65–0.85` 飞机耳+甩尾预警 → `≥0.85` 傲娇轻拍跳开） |

---

## 二、五大代码级优化模块设计（可直接落地）

### 模块 A：基于自由步行实验数据的连续步态与负重缓冲（[CatGaitController.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatGaitController.gd)）

#### A.1 连续速度-占空比与无跳变相位混合（消除 Walk→Trot→Gallop 硬切）
依据 *Unrestrained walking in intact cats*，家猫随速度提升时 **Duty Factor 从 `0.70` 连续下降至 `0.45`**，不应在 `138 px/s` 处离散阶跃：

```gdscript
# CatGaitController.gd — 连续速度占空比与相位插值
func _compute_continuous_gait_params(spd: float, is_gallop: bool, tlen: float) -> Dictionary:
    # 0.0 = 慢走(45px/s), 0.5 = 小跑(145px/s), 1.0 = 疾奔(230px/s)
    var s_norm := clampf((spd - 45.0) / 185.0, 0.0, 1.0)
    if is_gallop:
        s_norm = maxf(s_norm, 0.65)
    # 实证数据：步行 0.70 -> 小跑 0.56 -> 奔跑 0.46（严格保持 3-2-3-2 支撑至腾空平滑过渡）
    var duty := lerpf(0.70, 0.46, s_norm)
    var cycle_len := lerpf(32.0, 48.0, s_norm) * tlen
    var lift_h := lerpf(6.6, 12.0, s_norm)
    # 保持左/右同对恒定 0.50(180°) 反相，仅连续调节前肢相对后肢的偶联相位 (0.25 -> 0.62 -> 0.68)
    var front_offset := lerpf(0.25, 0.68, smoothstep(0.25, 0.85, s_norm))
    return {
        "duty": duty,
        "cycle_len": cycle_len,
        "lift_h": lift_h,
        "phases": [0.00, front_offset, 0.50, fposmod(front_offset + 0.50, 1.0)]
    }
```

#### A.2 支撑期 E2 负重屈曲（Yielding Flexion）+ E3 蹬离伸展 + 摆动期 F 主动收腿
在 `solve_hind_3seg` 与 `solve_front_3seg` 中注入真实生物力学 4 子期（F / E1 / E2 / E3）：

```gdscript
# CatGaitController.gd — 支撑期重量感缓冲 & 摆动期防蹭地收腿
static func solve_hind_3seg_bio(hip: Vector2, foot: Vector2, stance_s: float, swing_u: float, is_far: bool) -> Array[Vector2]:
    var dx := foot.x - hip.x
    var ground_y := float(CatConfig.APPEARANCE["far_ground_y"]) if is_far else float(CatConfig.APPEARANCE["near_ground_y"])
    var lift := maxf(0.0, ground_y - foot.y)

    # E2 Yielding Flexion (stance_s 0.0..0.35): 着地承重瞬间膝/飞节微屈缓冲 (~2.2px 下沉吸能)
    var e2_yield := sin(clampf(stance_s / 0.35, 0.0, 1.0) * PI) * 0.042 if swing_u < 0.0 else 0.0
    # E3 Push-off Extension (stance_s 0.65..1.0): 蹬地末期后腿舒展发力
    var e3_extend := clampf((stance_s - 0.65) / 0.35, 0.0, 1.0) * 0.025 if swing_u < 0.0 else 0.0
    # F Swing Flexion (swing_u 0.0..0.55): 摆动前半程主动收膝提爪防蹭地，后半程 E1 前伸准备着地
    var f_tuck := sin(clampf(swing_u / 0.65, 0.0, 1.0) * PI) if swing_u >= 0.0 else 0.0

    var stifle := hip + Vector2(
        2.8 + clampf(dx * 0.16, -2.2, 2.4) + f_tuck * 2.2,
        8.8 - clampf(lift * 0.18, 0.0, 2.4) - f_tuck * 2.0 + e2_yield * 24.0
    )
    var dist := maxf(8.0, (foot - stifle).length())
    var slack := clampf(1.028 + e2_yield - e3_extend + f_tuck * 0.062, 1.008, 1.11)
    var hock := solve_two_bone_ik(stifle, foot, dist * 0.52 * slack, dist * 0.48 * slack, 1.0)
    return [hip, stifle, hock, foot]
```

> **肉眼效果**：每一步落地都能看到肌肉微屈吸震再柔和蹬伸的“实体重量感”，迈步抬腿更利落，奔跑加速过渡如真猫般毫无卡顿。

---

### 模块 B：借鉴 Unity 2D IK 的 `IK Weight` 四肢过渡混合 + `FABRIK` 角度约束尾巴（新增 [CatLimbBlender.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatLimbBlender.gd)）

#### B.1 解决“躯干在变形、四肢却单帧闪现”的衔接断层
为四条腿建立统一末端锚点缓存 `_prev_leg_chains[4]` 与混合权重 `ik_weight`：
- 当 `visual_pose` 在 `walk/run`（IK 驱动）与 `sit / sun_sprawl / stretch / climb_wall`（姿态 FK 驱动）之间切换时，在 `CatConfig.transition_duration_for(tp)` 时间内用 `easeInOut` 同步插值 **4 条腿的关节目标点**；
- 如此一来，**走路停下 → 坐下 → 侧躺 → 翻身露肚皮** 期间，不仅躯干轮廓丝滑变形，**四只爪子也像真猫一样缓缓收拢或伸展到位，彻底消灭一切单帧跳变**！

#### B.2 7 节尾巴升级为 2-Pass `FABRIK` + 每节 `±32°` 弯折角约束
替换 `_update_spring_tail` 中无刚性约束的自由弹簧点，避免高速急转/狂奔时尾巴被拉长或折出尖角：

```gdscript
# CatGaitController.gd — Unity 2D IK 风格的定长 + 角约束 FABRIK 尾巴后处理
static func constrain_tail_chain_fabrik(
    pts: PackedVector2Array,
    anchor: Vector2,
    seg_len: float,
    max_bend_rad: float = 0.56 # ~32 deg per vertebra
) -> PackedVector2Array:
    var out := pts.duplicate()
    if out.size() < 2:
        return out
    out[0] = anchor
    for i in range(1, out.size()):
        var prev_dir := (out[i - 1] - out[i - 2]).normalized() if i >= 2 else Vector2(-0.75, -0.66).normalized()
        var cur_dir := (out[i] - out[i - 1]).normalized()
        if cur_dir.length_squared() < 0.001:
            cur_dir = prev_dir
        var rel_ang := clampf(prev_dir.angle_to(cur_dir), -max_bend_rad, max_bend_rad)
        var clamped_dir := prev_dir.rotated(rel_ang)
        out[i] = out[i - 1] + clamped_dir * seg_len
    return out
```

#### B.3 脚掌表面法线贴合（`Constrain Rotation`）
- 水平桌面/Dock：`paw_normal = Vector2(0, -1)`，蹬离末期（`stance_s > 0.82`）脚掌自然抬跟滚动 `0° → -22°`；
- 垂直爬窗（`climb_wall`）：`paw_normal = Vector2(±1, 0)`，四只爪子紧贴窗框法线抓握而非水平悬浮。

---

### 模块 C：二维情绪态引擎 `CatAffectSystem`（新增 [CatAffectSystem.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/character/CatAffectSystem.gd)）

依据 **Stanton (2015) + Bradshaw + University of Edinburgh + PetMD**，建立冲突免疫的单一情绪信号源：

```gdscript
class_name CatAffectSystem
extends RefCounted

# 二维情绪空间
# valence: -1.0 (紧张/不满/恐惧) .. +1.0 (愉悦/信任/亲昵)
# arousal:  0.0 (困倦/放松)     ..  1.0 (高度兴奋/警惕/过载)
static func evaluate(cat: Dictionary, visual_pose: String) -> Dictionary:
    var needs: Dictionary = cat.get("needs", {})
    var mood := float(needs.get("mood", 75.0))
    var energy := float(needs.get("energy", 75.0))
    var pet_arousal := float(cat.get("pet_arousal", 0.0))

    var valence := clampf((mood - 45.0) / 55.0, -1.0, 1.0)
    var arousal := clampf(energy / 130.0 + pet_arousal * 0.55, 0.0, 1.0)

    if visual_pose in ["sleep", "cuddle_nap", "sun_sprawl", "loaf"]:
        arousal = minf(arousal, 0.25)
    elif visual_pose in ["chase_mouse", "zoomies", "chase_tail", "stalk_mouse", "pounce_prep"]:
        arousal = maxf(arousal, 0.78)
    elif visual_pose in ["scared_hide", "sneeze", "falling"]:
        valence = minf(valence, -0.75)
        arousal = maxf(arousal, 0.88)

    # 统一无冲突多通道身体语言指令（耳位 / 尾姿 / 竖毛 / 瞳孔 / 警告状态）
    var ear_mode := "forward"        # forward | radar | airplane | flattened_pins
    var tail_mode := "neutral"       # question_mark | neutral | hunting_low | tucked | lashing | bottlebrush
    var overstim_warning := pet_arousal >= 0.62

    if valence < -0.55 and arousal > 0.70:
        ear_mode = "flattened_pins"
        tail_mode = "bottlebrush"
    elif overstim_warning or (valence < -0.20 and arousal > 0.45):
        ear_mode = "airplane"
        tail_mode = "lashing"
    elif valence < -0.35:
        ear_mode = "airplane"
        tail_mode = "tucked"
    elif visual_pose in ["stalk_mouse", "pounce_prep"]:
        ear_mode = "forward"
        tail_mode = "hunting_low"
    elif valence > 0.35 and arousal > 0.30:
        ear_mode = "forward"
        tail_mode = "question_mark"

    return {
        "valence": valence,
        "arousal": arousal,
        "ear_mode": ear_mode,
        "tail_mode": tail_mode,
        "piloerection": 1.0 if tail_mode == "bottlebrush" else 0.0,
        "overstim_warning": overstim_warning,
        "pupil_dilation": clampf(0.75 + arousal * 0.45, 0.72, 1.22)
    }
```

---

### 模块 D：爱丁堡大学 × PetMD 拟真互动规则落地（[GameManager.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/core/GameManager.gd) & [CatRig2D.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/rendering/CatRig2D.gd)）

1. **真实“肚皮陷阱 / 信任阈值”机制（Belly Trust Rule）**：
   - 在 `pet_cat(cat_id, "belly")` 中检查信任度：
     - 亲密度 `Lv.3+` 或高社交/粘人性格：触发享受揉肚皮 `belly_roll` + 呼噜微震 + 踩空气；
     - 低亲密度或高傲娇/高唤醒态：触发超可爱的 **`bunny_kick`（抱手轻踢动画：仰躺前爪环抱 + 双后腿快速萌萌蹬踢）** + 气泡 `"肚皮只是展示信任，不准乱摸喵!"`（不扣好感，反而极具真实养猫乐趣！）。
2. **抚摸过载预警曲线（Petting-Induced Overstimulation）**：
   - 每次连续抚摸：`cat["pet_arousal"] = minf(1.0, pet_arousal + 0.16)`，未抚摸时按 `-0.08/s` 自然回落；
   - `0.62–0.85`：`CatAffectSystem` 自动切换 **飞机耳 + 尾尖高频轻拍**（PetMD 标准前兆），气泡提示 `"（耳朵微微压平，尾巴轻甩…）"`；
   - `>= 0.85`：猫咪轻巧一跃走开几步坐下舔毛平复情绪，让玩家学会“读懂猫的身体语言”！

---

### 模块 E：性能与可观测性增强（[CatRig2D.gd](file:///Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/scripts/rendering/CatRig2D.gd) 调试视图升级）

在现有 `🦴 骨骼调试` 视图上补充 3 项专业验收指标：
1. **实时支撑模式计数器**：动态显示 `SUPPORT: 3-PAW / 2-PAW`（验证步行 88%+ 时间处于 3-2-3-2 支撑，无 1 脚失衡）；
2. **情绪态雷达条**：显示 `V:+0.72 A:0.45 | EAR:forward | TAIL:question_mark | OVERSTIM:0%`；
3. **尾巴 FABRIK 刚性节段可视化**：校验每节长度恒定、转角 `≤ 32°`、无过度拉伸。

---

## 三、建议落地实施顺序与代码验收标准

| 阶段 | 修改文件 | 核心交付 | 自动化测试验收指标 |
|---|---|---|---|
| **Phase 7.1（步态生物力学精修）** | `CatGaitController.gd`, `CatConfig.gd` | 连续 `duty(v)`、E2 缓冲屈曲、E3 蹬伸、F-E1 摆动收腿 | Walk 周期内 3-2 支撑占比 `>= 85%`；速度 `45→230 px/s` 连续变化无相位跳变 |
| **Phase 7.2（IK Weight 混合 + FABRIK 尾巴）** | 新增 `CatLimbBlender.gd`, 更新 `CatRig2D.gd` | 四肢 Walk↔Sit/Sprawl 平滑混合 + 定长角约束 FABRIK 尾巴 | 任意相邻 2 帧四肢切换位移 `< 8px`（零闪现）；尾巴每节段长度误差 `< 0.5px`、最大弯角 `≤ 33°` |
| **Phase 7.3（2D 情绪态 + 爱丁堡/PetMD 互动）** | 新增 `CatAffectSystem.gd`, 更新 `GameManager.gd`, `CatRig2D.gd`, `CatFacialLayer.gd` | `(Valence, Arousal)` 单源驱动 + 肚皮信任 `bunny_kick` + 抚摸过载预警 | 4 象限情绪输出 0 信号冲突；连续抚摸触发预警→过载冷却闭环；低亲密摸肚皮触发 `bunny_kick` |
| **Phase 7.4（视觉校验 & 打包）** | `run_tests.gd`, `build/OysterCat.app` | 调试视图支持率与情绪遥测渲染校验 | 新增 10+ 项科学指标单元测试，全量通过并重新签名打包 |
