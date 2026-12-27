# 《桌面猫语（OysterCat）》v8.0 角色引擎全面优化方案
## Desktop Cat Character Engine — 体型 / 骨骼运动 / 动作过渡 / 行为 / 环境交互 / 表情 六模块代码级实现蓝图

> **基线**：2026-12-23 · `Kael.Zhang/oyster` @ `cb51373` · Godot 4.8 · 54 个 GDScript / 14,991 行 · 自动化回归 **189/189 通过（6.7s）** · 构建产物 `build/OysterCat.app`
> **范围**：本轮只解决「猫咪本身」——角色引擎的六个模块，不涉及商店、数值、UI 皮肤工坊等外围系统。
> **原则**：不再往现有分支里补关键帧；把角色升级为**单一数据流驱动的 Desktop Cat Character Engine**，每个模块都要有可量化门禁。

---

## 0. 结论先行：现在到底是什么问题

不是"动画帧不够多"，也不是"某个动作参数没调好"，而是**三套并行的体系互相打补丁**，彼此之间没有契约：

| 层 | 真实代码 | 实际职责 | 问题 |
|---|---|---|---|
| ① 渲染层（真相） | `CatRig2D.gd`（2212 行）+ `CatLayerRenderer.gd`（532 行）+ `CatFaceRenderer.gd`（436 行） | 用 `Polygon2D` / `Line2D` / `CanvasItem.draw_*` 每帧程序化画猫 | 25 个躯干姿态分支、**37 处硬编码 FK 腿坐标**、**49 处字面量腿宽数组**；只有 `walk` 与 `climb` 用 IK 链 |
| ② 影子骨架层 | `CatSkeletonRig.gd`（297 行） | `Skeleton2D + Bone2D` 被 `sync_pose()` **反向写入**；`AnimationPlayer/AnimationTree` 挂了一个**9 个空 `Animation`（0 条 track）** 的状态机 | 骨骼不驱动画面，动画状态机没有动画数据，属于"遥测壳" |
| ③ 行为层 | `GameManager._step_cat()`（L351–873，**522 行**） | 45+ 个状态靠 `if/elif st ==` 与 `match st` 执行 | 没有声明式状态表，没有统一 enter/loop/exit；`CatBehaviorController.can_preempt()` 全工程只有 **2 处**被调用 |

一句话根因：**当前系统是"姿态查找表 + 手写 FK 坐标 + 少量 IK 特例"，不是引擎。** 所以每修一个动作，就是在第 5、6 处副本上打补丁，必然出现"走路修好跑步变两条腿 / 四肢修好身体不协调"。

### 0.1 用户六类问题 → 代码证据 → 结构性根因

| 现象 | 直接代码原因（实测定位） | 结构性根因 |
|---|---|---|
| 走路修好，跑步变两条腿 | `_draw_far_limbs()` L1394–1431：远侧腿只 `darkened(0.16)`，x 仅 `-23 / +21`，步幅在躯干轮廓内；`visual_audit/01_gaits.png` 8 帧只见 2 条腿。`CatGaitController.step()` L115–120 在 115/165px/s 硬切 `gait_mode` → 换相位表；`compute_continuous_gait_params()` L52–85 **从未被 `eval_foot()` 消费** | 没有"四腿可见性"指标；步态仍是离散三套预设；远侧腿没有独立站位/步幅/景深参数 |
| 四肢修好，身体比例不协调 | `CatAppearanceConfig` L16–22 只有 3+3 段固定骨长且只按 `leg_len` 同乘；腿宽在 49 处字面量 `[6.2,4.9,3.5,3.1]`；`SkinSpec.resolve_body_profile()` 7 个标量只作用于躯干轮廓 | 体型配置只被"躯干轮廓 + 腿长"两处消费，四肢粗细/头骨/耳尾没有进入同一份 Somatotype |
| 爬墙像平面图片移动 | `EnvironmentController.compute_climb_claw_holds()` L113–130：硬编码 `wall_x=16.5`，4 爪 y 仅 `±7~8px` 正弦摆动；`CatRig2D` L1157 写死 4 个 `climb_roots`；L696 相位 `_gait_phase += dt * |vy|*0.058`；躯干固定不随重心 | 没有垂直步态求解器：无相位表、无 stance 锁爪、无身体摆动/头部朝向 |
| 转身像图片翻转 | `CatTurnController.step()` L91–100：中点翻 `visual_facing_sign`；`CatRig2D` L808 `_body_pivot.scale = Vector2(_facing_scale*...)`，宽度最小压到 0.90 再变号；`front_mix` 只是把侧面多边形压窄 | 没有 yaw 维度。只有"一个侧视剪影 + 镜像"，缺少正对镜头的绘制路径 |
| 抓尾巴机械式左右切 | `CatGaitController.step_tail_chase()` L312–356：固定 3.85s 时间轴，paw 目标只在 `x∈[8,24], y∈[-34,-12]` 内 lerp；身体姿态 `chase_tail_c` 固定不动；`CatTailController` L87–93 尾巴摆幅仅 9px | 没有因果链：躯干不参与、头不回头、尾巴不逃逸、爪子不出轮廓 |
| 不知道何时躺/伸懒腰/舔毛/观察 | `GameManager._step_cat()` 522 行；`CatBehaviorController.priority_for_state()` 静态映射，`can_preempt` 仅 L980/L992 两处事件调用；`CatPoseController` 只覆盖 4 个生活动作且阶段只驱动渲染 | 没有"状态定义 + 生命周期 + 统一仲裁入口"三件套；行为层与渲染层阶段互不可见 |

### 0.2 目标架构（to-be）：一条数据流，四条硬规则

```
                 ┌──────────────── Module 6 情绪/表情（侧向）──────────────┐
                 │  CatEmotion(6维) → CatAffect(VAD) → FaceState(分层)     │
                 ▼                                                        │
CatBrain (Module 4) ──意图 Intent{state,target,duration,urgency}──► CatActionPlayer (Module 3)
  行为状态机/效用/节律                                              动作时间轴 ActionDef → PoseTargets
                                                                           │
CatEnvironment (Module 5) ──PerchContext/触摸/法线──────────────► CatLimbSolver + CatGait (Module 2)
                                                                           │ 目标 + IK权重 → 固定骨长 4 点链
                                                                           ▼
                                                             CatSkeletonRig (Skeleton2D/Bone2D) 唯一骨骼真相
                                                                           │
                                                             CatSkinRenderer (Module 1) 由 Somatotype 参数化
                                                                           ▼
                                                                      绘制 / 蒙皮 / 配件
```

**四条硬规则（写进代码评审与测试）**

- **R1**：任何姿态/动作都不允许直接写关节坐标，只提交**目标点 / IK 权重 / 曲线**。
- **R2**：任意一帧、任意姿态（含过渡帧），四条腿的骨长误差 `< 0.05px`。
- **R3**：渲染层只读骨架输出的 `PoseFrame`（或 `Bone2D`），不得自行再算一套坐标。
- **R4**：每个模块必须有「单元断言 + 视觉审计截图」两类门禁；`VisualAudit` 纳入 `scripts/run_tests.sh`。

---

## 1. 模块一：体型与外观系统（Somatotype & Appearance）

### 1.1 现状（代码定位）

- `SkinSpec.resolve_body_profile()`（`core/SkinSpec.gd` L65–89）：`BODY_TYPES` + BCS → 7 个标量 `torso_len / neck_len / waist_tuck / leg_len / belly_pouch / sit_slender / head_ratio`。
- `CatAppearanceConfig`（`character/CatAppearanceConfig.gd` L16–22）：前肢 13.6 / 13.8 / 3.8、后肢 10.2 / 12.2 / 11.2 为固定比例，`from_body_profile()` L32–49 只按 `leg_len` 同乘。
- 渲染端：`_rebuild_torso_mesh(tp)` 用 44 点 Catmull-Rom 生成 **25 个姿态** 的躯干轮廓；四肢宽度在 `_draw_far_limbs` / `_draw_near_limbs_and_chest` 调用点是 **49 处字面量**；头大小只通过 `_head_pivot.scale`（L603）缩放；耳、尾只读 `skin.silhouette.tail_*`。

### 1.2 根因

体型信息只在「躯干轮廓」「腿长」两处被消费；**肢体粗细、头骨形态、耳尾比例、肥胖分布没有统一数据源**，所以"体型/BCS 一变，身体变了腿不变"。

### 1.3 方案

1. **`CatSomatotype.gd`（新，`character/`）**：把 `BODY_TYPES` 扩展为每品种 10+ 参数：
   `torso_len, torso_height, waist_tuck, chest_depth, neck_len, leg_len, limb_girth, head_ratio, muzzle_len, ear_size, tail_len, tail_thick, belly_pouch`。
   同时保留 `body_type ∈ {balanced, stocky, slender, longhair, ...}` 与 BCS 4–7 曲线：
   - `limb_girth = base_girth * (1 + (bcs-5)*0.06)`（胖猫四肢也会变粗）
   - `torso_height += (bcs-5)*0.03`，`belly_pouch += (bcs-5)*0.16`（已有），`neck_len -= (bcs-5)*0.03`（已有）
2. **`CatAppearanceConfig` v2**：
   - 新增 `limb_girth`、每段比例可配（`fore_upper_ratio` 等），新增 `get_fore_widths() / get_hind_widths()` 返回 4 段宽度（髋/肘/腕/掌），替代 49 处字面量。
   - 新增 `get_head_params() -> {skull_w, skull_h, muzzle_len, ear_size, cheek}`，供 `CatFaceRenderer` 使用。
   - 骨长仍严格固定：`get_fore_lengths()` / `get_hind_lengths()` 与 IK 解耦，体型变化不改变每帧骨长。
3. **渲染接入**：`CatLayerRenderer.draw_digitigrade_leg()` 的 widths 参数全部来自 `appearance_config`；`_rebuild_torso_mesh` 读 `torso_height / chest_depth / waist_tuck`；尾巴宽度读 `tail_thick`（已部分存在）。
4. **兼容**：`.ocskin v1.0` 不改 schema，缺失字段用默认值；预留的 `CharacterTextures` 槽位不动。

### 1.4 验收

- 快照矩阵：13 品种 × 3 体型 × BCS{4, 5, 7}，断言头身比、腿长/躯干长比、肢体粗细与品种表偏差 `<5%`。
- Lint：`CatRig2D.gd` 中不再出现字面量 4 元宽度数组。
- 体型切换（`set_cat_bcs` / `set_cat_body_type`）在过渡期内无跳变（`CatLimbBlender` 0.3s 内平滑）。

---

## 2. 模块二：四肢骨骼与真实运动系统（Skeleton & Locomotion）

### 2.1 现状（代码定位）

- **唯一 IK 路径**：`_sync_live_ik_and_skeleton()`（`CatRig2D.gd` L1153–1225）→ `CatGaitController.eval_foot()` → `CatIKController.solve_hind_3seg_fixed / solve_front_3seg_fixed`。只覆盖 `walk/run/gallop/zoomies/chase_mouse` 与 `climb`。
- **其余 14 个姿态**（sit / loaf / sleep / sun_sprawl / belly_up / stretch / stalk / scared / eat_lean / litter_crouch / upright_scratch / chase_tail_c / picked_up / climb）在 `_draw_far_limbs` / `_draw_near_limbs_and_chest` 里用 **37 处 `CatLimbBlender.promote_3pt_to_4pt(Vector2(...), Vector2(...), Vector2(...))` 硬编码关节坐标**；这些姿态不满足固定骨长（`CatSkeletonRig.sync_pose()` L264 用 `if err < 50.0` 特意把它们排除在骨长遥测之外）。
- `CatLimbBlender.blend_chain()`（L33–49）混合的是**已求解的 4 点链** → 过渡帧线性插值两点距离 ≠ 原骨长，腿会被拉伸。
- `CatSkeletonRig._build_animation_nodes()` L112–150：`Animation.new(); anim.length = 1.0`，**没有任何 track**；`travel_state()` 只切状态名。
- 步态：`GaitConfig` 三套预设 + `CatGaitController._active_cfg()`（L93–97）离散选择；`compute_continuous_gait_params()`（L52–85）是死代码；`step()` L115–120 阈值切模式。
- 远侧腿：`_draw_far_limbs` 仅 `darkened(0.16)`、宽度数组比近侧小约 5–8%，`far_ground_y=-6.0` 与 `near_ground_y=-1.5` 只差 4.5px。

### 2.2 根因

没有**统一肢体求解器**：每个姿态各自写死关节坐标；混合的是结果不是目标；步态有三套离散相位表；视觉上远侧腿没有独立的"可读性预算"。

### 2.3 方案

1. **`CatLimbSolver.gd`（新）— 四腿同一求解入口**
   ```
   solve(leg_idx, hip_local, foot_target_local, appearance, stance_s, swing_u, surface_normal) -> Array[Vector2](4)
   ```
   - 一律固定骨长（复用 `CatIKController.solve_two_bone_fixed` 与 3 段解析），肘严格向后（+1.0）、踝（hock）严格向后。
   - `solve_hind_3seg_fixed` 的股骨角当前是公式（L103–107 `femur_ang = 1.28 + ...`），只有远端两段真正 IK 到目标；改为**真 3 段**：股骨角度由「目标距离 + 期望膝弯曲方向」求根，或允许大腿角在解剖限位内自适应，保证脚掌落到目标。
   - 输出统一 4 点链，`CatSkeletonRig.sync_pose()` 全姿态生效，删除 `if err < 50.0` 豁免。
2. **姿态目标表 `CatPoseLibrary.gd`（新）**：把 37 处 FK 改为「姿态 → 4 只脚 local 目标点 + 体重分布 + IK 权重」，由 `CatLimbSolver` 在姿态空间求解：
   - 例如 `sit` 前腿目标 `(3.2, -2)` / 后腿 `(-11.5, -2.5)`（从现字面量反推）；
   - `loaf/sleep` 四爪收拢目标；`belly_up` 四爪朝上目标；`stretch` 前爪目标随 `stretch_fore_ext` 前移到 `+12px`。
   - 渲染层只消费 `PoseFrame.leg_chains[0..3]`（现 `_debug_leg_chains` 改名），不再有 `promote_3pt_to_4pt`。
3. **过渡修正**：`CatLimbBlender` 改为对「目标点 + IK 权重」做 lerp/smoothstep，**混合后再 solve** → 过渡帧骨长天然守恒；删除对已解链的直接插值。
4. **连续步态**：
   - `eval_foot()` 完全改用 `compute_continuous_gait_params(speed_norm, tlen)` 的 `duty / cycle_len / lift_h / phases`；
   - `step()` 删除 115/165 阈值硬切（`gait_mode` 只保留给命名、调试与测试）；
   - `CatConfig.MOVEMENT` 中 `walk_duty/trot_duty/gallop_duty` 作为 `speed_norm` 的插值端点。
5. **四腿可读性（治"两条腿"）**：
   - 远侧腿站位外移（前远 `+?`、后远 `-?`，与近侧错开 ≥ 6px 且部分超出躯干轮廓下缘）、步幅 ×1.15、抬腿 ×1.10、深度暗化 16% → 22%、宽度 ×0.90。
   - 给每条腿单独的外轮廓线（已有 outline），近/远 outline 透明度区分。
   - 新增断言/审计指标：每帧远侧腿"可见长度 / 总腿长 ≥ 60%"或远侧腿像素面积 ≥ 阈值；4 只脚掌世界坐标两两距离 ≥ 4px。
6. **骨架权威化（分两步，避免一次大爆炸）**：
   - Step A：`PoseFrame` → `CatSkeletonRig.apply_pose()`；渲染函数从 `CatSkeletonRig` 读最终 4 点链（当前已 60% 如此，只差把 `_draw_*` 的 FK 分支删掉）。
   - Step B：四肢改成 `Polygon2D` 蒙皮网格（每腿 4 根 `Bone2D` 权重，与躯干 `CatBodySkinMesh.bind_weights` 同一套），`CatLayerRenderer.draw_digitigrade_leg` 降级为兜底。
   - `AnimationTree`：要么生成真实 additive 轨道（呼吸/耳抖/尾根/眼睑作为非骨骼层，不抢 IK），要么移除空壳；**推荐生成 additive 轨道**并在文档写明"程序化求解是主源，AnimationTree 只做叠加层"。

### 2.4 验收

- 44 个状态 × 6 个采样帧 × 4 条腿：骨长误差 `< 0.05px`（含过渡帧）。
- 过渡期间单帧关节位移 `< 8px`；无单帧闪现。
- 30/60/120 FPS 相位一致；速度 28→215px/s 连续变化，相位不跳变。
- 视觉审计：walk / trot / gallop 每张 8 帧中每帧可辨 4 条腿；gallop 含 2 次 0 爪悬空帧。

---

## 3. 模块三：动作动画与过渡系统（Action & Transition）

### 3.1 现状（代码定位）

- "姿态"定义分散 **6 处**：`_torso_pose_for`（L369–408，25 分支）、`_rebuild_torso_mesh`（L409 起，25 分支）、`_draw_far_limbs` / `_draw_near_limbs_and_chest`（各 14–18 分支）、`_update_head_and_torso_pose`（L902–1101）、`CatPoseController.evaluate`（258 行，4 个生活动作）、`CatActionDynamics.step`（5 阶段跳跃/起步/刹车）。**新增一个动作平均要改 5+ 个文件/函数**。
- 过渡：`CatTransitionController` 只做躯干 44 点多边形插值；`CatLimbBlender` 做 4 点链插值；头/耳靠各自 `lerp(..., dt*k)`；没有统一的 crossfade 曲线与时间。
- 转身：见 0.1。
- 抓尾：见 0.1。
- 爬墙：见 0.1 / 模块五。
- `CatPoseController` 的 `t_scale / h_pos / t_rot / wash_* / stretch_*` 只驱动躯干与头，腿仍是 `_draw_*` 里的静态坐标（如 `belly_up` 腿只做 `sin(time*2.1)` 微摆）。

### 3.2 根因

没有**动作数据模型**（ActionDef）和**时间轴播放器**（ActionPlayer）；动作 = 代码分支，无法统一过渡、无法复用、无法统计。

### 3.3 方案

1. **`CatActionDef`（Resource/Dictionary）+ `CatActionLibrary.gd`（新）**
   ```gdscript
   {
     "id": "stretch", "torso_pose": "stretch", "duration": 4.2, "loop": false,
     "priority": 4, "interruptible_mask": [...], "entry_blend": 0.35, "exit_blend": 0.30,
     "phases": [
       {"t0":0.0, "t1":1.45, "ease":"smooth", "torso_scale":..., "torso_rot":..., "head_pos":..., "head_rot":...,
        "face":"squint", "ear_rot":..., "tail_mode":"stretch",
        "foot_targets":[Vector2(...)×4], "ik_weights":[1,1,1,1], "spine_wave": 0.0}
     ]
   }
   ```
   - **`CatActionPlayer.gd`（新）**：`step(dt, action_id, ctx) -> PoseTargets`；负责阶段求值、与上一动作的 target 级 crossfade（`t` 曲线）、把结果交给 `CatLimbSolver` 求解一次。
   - 迁移顺序：先迁 `CatPoseController` 的 4 个动作（belly / sleep / face_wash / stretch）→ 再迁 `_update_head_and_torso_pose` 的常驻姿态（sit / loaf / walk / run / stalk / scared / eat ...）→ 最后删 `_torso_pose_for` 与 `_draw_*` 的 match 分支。
   - 躯干轮廓仍由「`torso_pose` 几何生成器 + Somatotype」生成 44 点，保留 `_transition_ctrl` 的网格插值（视觉平滑）。
2. **转身重做为 2.5D yaw（治"图片翻转"）**
   - 引入 `yaw ∈ [-1, +1]`（-1 左正侧 / 0 正对镜头或背对 / +1 右正侧），0.42s 内按 smoothstep 走 `side+ → 3/4 → front(0) → 3/4 → side-`。
   - **正面窗口 `|yaw| < 0.25`**（约 4–5 帧）：渲染**正面视图**——躯干走 `CatViewMorpher` 的 front morph（`flank_compress 0.76 + chest_round_boost`），四条腿左右对称站位（前腿在 x=±4、后腿在 x=±14，全部可见），头用已有正面脸（sit 的 `CatFaceRenderer` 正面分支），耳朵左右对称，尾巴放到躯干背后。
   - 跨 0 点**不翻 `_body_pivot.scale.x` 符号**，直到 `|yaw| > 0.6` 进入目标侧视图后才切换 `facing_sign`（此时正面窗口已遮蔽符号变化）。删除 `visual_width` 压到 0.90 的做法。
   - 现有 `head_lead_25d`（头先看）、`front_step_lift / hind_step_lift`、`chest_yaw_offset` 保留，映射为**腿部左右目标偏移 + 躯干位置偏移**，而不是缩放。
3. **抓尾巴重做为因果链（治"机械左右切"）**
   - 新 `CatTailChaseChoreography`（或并入 `CatActionDef`），总长约 4.4s，阶段：
     `notice 0.0–0.5`（耳转/尾尖进入视野）→ `crouch_lean 0.5–1.1`（躯干前倾 0.10rad、臀部抬 3px、重心后移）→ `look_back 1.1–1.7`（颈/头回转到 -0.55rad，视线锁尾尖）→ `track 1.7–2.6`（尾巴主动逃逸：尾尖绕向另一侧弧线 ±14px）→ `reach 2.6–3.2`（近侧前爪 IK 目标沿弧线扫 25–40px，**伸出躯干轮廓外**）→ `catch 3.2–3.9`（尾尖钉在爪下，距离 `< 6px`）→ `release 3.9–4.4`（尾巴回弹、身体回正）。
   - 身体参与：`_torso_pose_for("chase_tail")` 不再固定 `chase_tail_c`，由阶段驱动 `torso_rot / 重心偏移`；尾巴目标由 `CatTailController` 支持 `evade_dir` 参数。
4. **生活动作阶段驱动腿**：`stretch` 前爪目标随 `stretch_fore_ext` 从 `(10,-2)` → `(22,-2)`，`sleep` 四爪收拢 + 呼吸微动，`face_wash` 抬爪阶段用 `CatLimbSolver` 目标 IK（不再写 `_draw_feline_leg` 硬坐标）。
5. **爬墙**：见模块五 `CatClimbSolver`。

### 3.4 验收

- 任意两动作 crossfade：过渡帧骨长误差 `<0.05px`、最大单帧位移 `<8px`。
- 转身 21 帧审计：任一帧 `|scale.x| ≥ 0.90` 且**无符号翻转帧**；正面窗口 ≥3 帧呈"正脸 + 左右对称腿"；`visual_audit/02_turn.png` 可看出躯干转向而非镜像。
- 抓尾审计 8 帧：爪世界位移 ≥ 25px；catch 阶段尾尖↔爪距离 `<6px` 持续 ≥0.25s；躯干倾角变化 ≥0.08rad。
- 新增动作成本：只新增一条 `ActionDef`，0 处渲染文件改动（由 lint/评审保证）。

---

## 4. 模块四：自主行为与生活习惯系统（Behavior & Ethology）

### 4.1 现状（代码定位）

- `CatBehaviorController`（186 行）：`Priority P0–P5`、`priority_for_state()`、`can_preempt()`、`record_recent_state()`（3 槽）、`enforce_watchdog()`（45s 上限）、`choose_next_behavior()`（看护跳下 → 仪式队列 → 马尔可夫：睡醒→伸懒腰/哈欠、吃饭→洗脸 → `UtilityAI.decide_next_action`）。
- `GameManager._step_cat()`（L351–873，522 行）执行 45+ 状态；状态切换靠 `state_timer <= 0 → choose_next_behavior`。
- `UtilityAI`（375 行）：约 25 个候选 `_score_candidate`，含 `is_crepuscular`（21–2 点）、`day_sleep_boost`（11–17 点）；`_softmax_select`。
- `CatEmotionController` 6 维（happiness/curiosity/energy/comfort/alertness/affection）；`CatHabitMemory` 6 个 favorite spot + 仪式队列。
- `can_preempt` 只在 `GameManager` L980（雷电→walk）、L992（zoomies）调用；主状态切换未走优先级仲裁。

### 4.2 根因

行为是「一段 522 行的过程式代码 + 一个只负责选下一状态的函数」；没有声明式状态定义、没有统一 enter/loop/exit、优先级不是入口守卫、渲染阶段（`CatPoseController`）对行为不可见。

### 4.3 方案

1. **`CatBehaviorFSM.gd` + `CatBehaviorDefs.gd`（新，`scripts/behavior/`）**
   ```gdscript
   # 状态定义（声明式，可配数据）
   "sleep": { "priority": 4, "duration": [10, 25], "energy_gain": 28.0,
              "interrupt_mask": ["picked_up","head_pat","falling","alert"],
              "enter": func(cat, ctx): ..., "tick": func(cat, dt, ctx) -> String: ...,
              "exit": func(cat, ctx): ... }
   ```
   - `CatBehaviorFSM.step(cat, dt, ctx)`：统一做 timer 递减 → 当前状态 `tick` → 到期/被请求打断 → 校验 `can_preempt`（**唯一入口**）→ 旧状态 `exit` → 新状态 `enter`。
   - `GameManager._step_cat()` 只保留：needs 衰减、BCS、自动喂食/清洁、物理、情绪更新；状态分支全部迁出，目标是把 `_step_cat` 压到 <180 行。
2. **统一驱动源**：`CatEmotionController`(6维) + needs + circadian(hour) + personality(13 preset) + habit memory + environment(sunlight/perch) → UtilityAI 候选打分（现有 25 候选保留）。
   - 显式昼夜节律表（替换/扩充现有 2 个 if）：
     | 时段 | 主基调 | 高权重行为 |
     |---|---|---|
     | 02–06 | 深睡 | sleep / loaf |
     | 06–09 | 晨间活跃 | stretch / face_wash / eat / patrol / 窗台观察 |
     | 11–17 | 午睡 + 晒阳 | sun_sprawl / sleep / loaf / knead |
     | 17–21 | 黄昏活跃（crepuscular） | run / zoomies / pounce / chase_tail / climb |
     | 21–02 | 间歇活跃 | groom / perch / short sleep / 玩具 |
3. **节律链（Ethogram micro-cases）**：
   - 睡醒：`sleep → stretch (72%) / yawn (28%) → face_wash (55%) → patrol / eat`
   - 晒阳仪式：`knead → sun_sprawl → sleep`（已有 ritual_queue，扩展到 perch / box）
   - 饭后：`eat → face_wash → drink_water → 巡逻 / rest`
   - 狩猎：`stalk_mouse → pounce_prep → chase_mouse → celebrate_catch (65%) / miss_embarrassed (35%)`（CatActionDynamics 已有失误舔爪）
   - 观察：`perch_window / perch_high → 探头 → 跳下`（已有 hop_off）
4. **优先级守卫统一**：所有外部请求（事件、点击、玩具、玩家召唤）走 `CatBehaviorFSM.request(intent)` → `can_preempt`，不再直接 `cat["state"] = ...`（当前 GM 里约有 20+ 处直接赋值状态，逐处迁移）。
5. **观测**：F5 行为面板显示当前状态 / 优先级 / 已用/总时长 / 候选 top3 分数（`CatDebugController` 已有 F5 层，补内容）。
6. Watchdog / 防重复保留；`recent_states` 3 槽 → 5 槽，并加"同一时段不重复"。

### 4.4 验收

- 虚拟时钟 24h × 3 seeds：0 次看门狗触发；`sleep+loaf` 夜间占比 ≥45%；白天 `sun_sprawl/groom/idle` 占比显著高于夜间。
- 状态图连通性（任意状态可达任意状态）；连续重复 ≤2；enter/exit 成对调用 100%。
- 直接改 `cat["state"]` 的散落赋值清零（`request()` 为唯一入口）。

---

## 5. 模块五：环境感知与物理交互系统（Environment, Physics & Touch）

### 5.1 现状（代码定位）

- `EnvironmentController.gd`（165 行）：`SurfaceType {DESKTOP, DOCK, WINDOW, WINDOW_FRAME, WALL, EDGE, SUNLIGHT}`、`surfaces`、`sunlight_zone`（含遮挡/可达性）、`compute_paw_floor_y()`（Dock 贴合）、`compute_climb_claw_holds()`、`evaluate_edge_proximity()`。
- 爬墙：`compute_climb_claw_holds()` L113–130 硬编码 local `wall_x=16.5`；`CatRig2D` L1157 `climb_roots = [(2,-18),(8,-48),(-3,-17),(4,-47)]`；L696 `_gait_phase += dt * clamp(|vy|*0.058, 3.8, 8.5)`；`climb_vertical` 躯干是固定直立轮廓；尾巴 `seg=(-2.2,6.8)` 下垂。
- 斜面：`CatIKController.compute_paw_slope_angle()` 已写；`query_ground_surface()`（预分配 `PhysicsRayQueryParameters2D`）已写；但 walk 渲染传的 `slope_angle` 恒为 `0.0`（`_draw_*` 调用点），射线查询基本未接。
- 交互：`CatInteractionController.resolve_pet()`（zone: head/chin/belly/tail，belly trust，overstim 0.62/0.85，5 种不重复摸头反馈）；`CatRig2D.hit_zone_for_point()`；`CatHabitMemory.evaluate_unilateral_radar_ears()`。
- 拖拽：`begin_drag_cat / update_drag_cat / end_drag_cat` 只改 x/y/速度；`picked_up` 姿态腿摆动是 `sin(time*7.5)*4px` 固定式。

### 5.2 方案

1. **`PerchContext`（每帧由 EnvironmentController 产出 → rig）**：
   `{surface_type, floor_y, normal, wall_x_world, climb_top_y, perch_min_x/max_x, sun_intensity, ambient}`。
   climb 的 4 爪目标全部由 **world 坐标**（墙面 x、当前 rung y）换算到 local；删除硬编码 `wall_x=16.5` 与 `climb_roots`。
2. **`CatClimbSolver.gd`（新）— 垂直四足步态**
   - 相位表（垂直向上）：`LF 0.00 → RH 0.25 → RF 0.50 → LH 0.75`（对角）；`duty 0.62` → 全程 ≥2 爪抓壁。
   - Stance 锁爪：与 `CatFootPlacement` 同思路做**纵向锁点**（记录 `world_anchor_y`，支撑期反算 local y，伸展超限提前换蹄）；
   - Swing：抬爪先向内收 3px（离壁）再向上 18–26px 落点 → 爪尖角保持 `-0.75rad`；
   - 身体：躯干沿墙竖直 + 重心左右摆 ±2px（跟 stance 侧）、头抬 18° 看上方、尾巴自然下垂随相位轻摆；
   - 到顶 → `vault_onto_perch`（GameManager 已有）。
3. **地面法线接进 walk**：`_sync_live_ik_and_skeleton` 对每个支撑脚用 `query_ground_surface()` 取 `normal` → `compute_paw_slope_angle()` → 传 `draw_digitigrade_leg(slope_angle)`（±30° 斜坡爪贴地）。
4. **`CatTouchMap.gd`（新）— 细分触摸分区**
   - 10 个区：`ear_l / ear_r / head_top / cheek / chin / back / flank / belly / tail_base / tail_tip`（`hit_zone_for_point` 扩展；尾尖/尾中按 `_tail_pts` 最近段判定）。
   - 每区输出即时反射包：`{ear_flick_signed, head_tilt, squint, tail_curl, purr_pulse, affect_delta}`，0.15–0.4s 包络；再交给 `resolve_pet()` 做状态逻辑（belly trust / overstim 现有规则保留）。
5. **拖拽物理**：`picked_up` 时四肢与尾巴加"悬挂摆"（角度限幅 ±18°，一阶弹簧跟随身体加速度）；松手落地用 `CatActionDynamics` 的落地缓冲（已有 `trigger_landing_impact`）+ 四爪落点 IK。
6. **可达性与边沿**：`evaluate_edge_proximity()` 已存在；跳到"探头下看"姿态（perch 状态下头部下探 20°），给玩家"它在看下面"的反馈。

### 5.3 验收

- 爬墙：每爪 stance 期 world y 漂移 `<0.5px`；任意帧 ≥2 爪抓壁；身体左右摆 2–4px；视觉审计 8 帧爪位变化 ≥15px 且呈对角交替。
- 30° 斜坡：爪 tilt 与法线差 ≤2°。
- 触摸 10 区命中率 100%（含尾尖）；反射延迟 `<0.3s`；`resolve_pet` 20 连摸闭环（0.62 预警 → 0.85 走开）不回归。

---

## 6. 模块六：表情、反馈与拟真细节系统（Affect & Micro-details）

### 6.1 现状（代码定位）

- `CatEmotionController.gd`（127 行）：6 维连续情绪，`update_emotions(cat, dt, hour, in_sun)` 从 needs/personality/state/环境更新。
- `CatAffectSystem.gd`（79 行）：`evaluate(cat, visual_pose)` → `{valence, arousal, ear_mode, tail_mode, piloerection, overstim_warning, pupil_dilation}`，**内部按 `visual_pose` 的 if/elif 与阈值**（0.35 / -0.35 / -0.55）。
- `CatFacialLayer.gd`（160 行）：8 表情表 + 连续通道 `upper_lid / lower_lid / asymmetric_wink / pupil_slit_ratio / whisker_fan / jaw_open / tongue_curl / ear_radar_l/r`；`CatFaceRenderer.gd`（436 行）程序化脸（竖瞳/上下眼睑/胡须/3/4 头骨）。
- 微动作：眨眼（2.6–5.5s）、慢眨（`_slow_blink_timer`）、耳随机抖（2.4–6.0s）、单侧雷达耳、睡眠耳/爪抽（`CatPoseController`）、鼻翼抽动、哈欠、舌。
- 问题：**三个情绪源并存**（`needs.mood` 标量、6 维 emotions、valence/arousal）；`CatAffectSystem` 用状态名反推情绪，会与 emotions 冲突；表情是"状态名 → 表情表"映射，微动作各自为政，没有统一优先级与包络。

### 6.2 方案

1. **`CatAffect` 单一出口（新/重构 `CatAffectSystem`）**
   - 输入：`CatEmotionController` 6 维 + `pet_arousal` + needs + 即时刺激（触摸/惊吓/玩具/疼痛）。
   - 输出统一 `AffectPacket`：`valence, arousal, dominance, ear_mood(-0.35..1.0), tail_mode, pupil_mood, lid_mood, piloerection, breath_rate`。
   - 状态只作为 **modifier**（例如 `stalk_mouse` → arousal +0.2），不再用状态名 if/elif 直接决定耳/尾。
2. **表情分层合成（additive）**
   | 层 | 内容 | 权重/时延 |
   |---|---|---|
   | L0 基线 | valence/arousal → 眼睑、瞳孔、耳位、胡须 | 持续，慢跟随 0.3s |
   | L1 社交 | 看光标/看玩家（头/眼/耳雷达） | 0.15s |
   | L2 刺激反射 | 触摸分区反射、惊吓、过载预警（飞机耳+尾尖甩） | 0.15–0.5s 包络 |
   | L3 微动作 | 眨眼、慢眨、鼻翼、耳抖、睡眠抽动、哈欠 | 随机 2–6s |
   - 每层带 `weight` 与 `decay`，合成后输出唯一 `FaceState` 给 `CatFaceRenderer`；同通道冲突时高优先级覆盖（L2 > L1 > L0），L3 仅叠加。
3. **一致性规则（可测试）**：`valence < -0.35` 不允许 `ear=forward + tail=question_mark`；`overstim >= 0.62` 必须 `ear=airplane + tail=lashing`；`bored/curious` 与 `happy` 不混出"苦脸 + 摇尾"。
4. **细节补充（低成本）**：凝视 saccade（每 0.4–1.2s 微跳 1–2px，加入 `_pupil_offset` 目标）、呼吸频率随 arousal 联动、呼噜震动（`_purr_amp` 已有）、睡醒渐进睁眼（`eye_open_mult` 已有，接进 FaceState）、伸懒腰闭眼张嘴（`stretch_yawn` 现有参数接进脸）。
5. **反馈闭环**：触摸/抚摸 → `AffectPacket` 增量 → FaceState + `AudioManager`（呼噜/喵）+ `CatVFX`（爱心/星星）+ 气泡；过载 → 走开舔毛。

### 6.3 验收

- 一致性单元测试：遍历 valence×arousal 网格输出无冲突组合。
- 20 连摸：0.62 飞机耳预警 → 0.85 走开；低亲密度摸肚皮 → `bunny_kick`。
- 任意两个表情切换：眼睑/耳通道 0.25s 内单调收敛，无阶跃。
- 微动作频率符合配置（静息眨眼 2.6–5.5s、耳抖 2.4–6s）。

---

## 7. 优化路径（分阶段 · 可回退 · 每阶段有门禁）

> 依赖顺序：**Module 2 地基 → Module 2 步态观感 → Module 3+5 三大伪动作 → Module 4 行为 → Module 1 体型 → Module 6+5 表情与触摸**。每阶段独立提交、独立跑 189+ 测试与视觉审计，任一阶段失败可单独回退。

| 阶段 | 模块 | 主要改动文件 | 核心交付 | 完成门禁 |
|---|---|---|---|---|
| **P8.0 基线冻结**（0.5d） | 全 | `docs/`、`tests/` | 提交未追踪的 `.uid` + `VisualAudit.gd/.tscn`；修复缺失的 `05_life_skins.png`；新增 `scripts/run_audit.sh`；6 张基线审计图存档 | 189/189 全绿 + 5 张审计图齐全 |
| **P8.1 骨架单通道地基**（2d） | 2 | 新 `CatPoseFrame.gd`、`CatLimbSolver.gd`、`CatPoseLibrary.gd`；改 `CatRig2D`、`CatIKController`、`CatLimbBlender`、`CatSkeletonRig` | 37 处 FK 腿改目标点 IK；`CatLimbBlender` 混合目标；真 3 段后肢；全姿态骨长守恒；渲染只读 chains | 44 状态×采样骨长误差 `<0.05px`（含过渡帧）；单帧位移 `<8px`；测试 ≥210 全绿 |
| **P8.2 步态与四腿可读性**（1.5d） | 2 | `CatGaitController`、`GaitConfig`、`CatConfig`、`CatLayerRenderer`、`CatRig2D` | `eval_foot` 接连续 `duty/cycle/lift/phases`；删除阈值硬切；远侧腿站位/步幅/暗化/轮廓；gallop 悬空期 | 视觉审计 4 腿可辨指标；28→215px/s 相位连续；30/60/120 FPS 一致 |
| **P8.3 三大伪动作重做**（2.5d） | 3、5 | 新 `CatClimbSolver.gd`；改 `CatTurnController`、`CatViewMorpher`、`CatRig2D`、`CatGaitController`、`CatTailController` | 转身 yaw + 正面窗口（无镜像）；垂直四足爬墙（stance 锁爪）；抓尾因果链（躯干/头/爪/尾参与） | 3 张专项审计图；转身无 sign 翻转帧；爬墙 ≥2 爪常抓；抓尾爪位移 ≥25px & catch 距离 `<6px` |
| **P8.4 行为引擎抽取**（2d） | 4 | 新 `scripts/behavior/CatBehaviorFSM.gd`、`CatBehaviorDefs.gd`；改 `GameManager._step_cat`、`CatBehaviorController`、`UtilityAI`、`CatDebugController` | 声明式状态表 + 统一 enter/loop/exit + P0–P5 唯一仲裁入口；昼夜节律表；节律链；F5 候选面板 | 24h×3 seeds 零看门狗；状态占比合理；图连通；enter/exit 100%；`_step_cat` <180 行 |
| **P8.5 体型与外观 2.0**（1.5d） | 1 | 新 `CatSomatotype.gd`；改 `SkinSpec`、`CatAppearanceConfig`、`CatLayerRenderer`、`CatRig2D`、`CatFaceRenderer` | 10+ 参 Somatotype；49 处字面量宽度清零；头骨/耳/尾参数化；BCS 肥胖联动四肢 | 13×3×BCS 快照矩阵；比例断言；lint 无字面量 |
| **P8.6 情绪统一 + 触摸分区**（2d） | 6、5 | 重构 `CatAffectSystem`、`CatFacialLayer`、`CatFaceRenderer`；新 `CatTouchMap.gd`；改 `CatInteractionController`、`CatHabitMemory` | 单一 Affect 出口；FaceState 四层合成；10 区触摸 + 即时反射；拖拽悬挂惯性 | 一致性网格测试；20 连摸闭环；10 区命中；延迟 `<0.3s` |

**总工期估算**：约 12 人日（不含联调缓冲）。

### 7.1 为什么顺序是这样

- P8.1/P8.2 不做，后面所有动作都是沙上建塔（腿仍是硬编码）。
- P8.3 放在行为之前，是因为"伪动作"是用户最直观的痛点，且它们会作为 `ActionDef` 的首批样板倒逼数据模型定型。
- P8.4 行为抽取会把 GameManager 从 522 行状态分支里解耦出来，是后续任何新行为的成本基线。
- P8.5 体型放在行为后，是因为它要改 49 处渲染调用点，此时渲染已被 P8.1 收拢过一轮，改动面最小。
- P8.6 最后做，因为情绪统一依赖行为层（P8.4）的阶段信号与触摸分区（P8.3 的爬墙/抓尾也吃触摸）。

### 7.2 风险与取舍

| 风险 | 缓解 |
|---|---|
| `CatRig2D.gd` 2212 行，大改易崩 | 每阶段保留旧分支在 `feature flag` 后并行，测试门禁通过后再删；禁止一次性重写 |
| 2.5D 正面视图仍是手绘近似，不是真 3D | 只承诺 `|yaw|<0.25` 的正前窗口（4–5 帧），侧面仍走现有侧视；文档写明近似范围 |
| `AnimationTree` 空壳 | 选择 additive 轨道方案并在 `CatSkeletonRig` 注释写明"程序化求解为主源"，避免后人误以为是关键帧驱动 |
| 13 套 `.ocskin` 兼容 | 所有新字段默认值兜底；每阶段跑 13 皮肤 × 5 姿态矩阵测试 |
| 自动化测试 189 条集中在 `run_tests.gd` 1499 行 | P8.1 起新测试按模块拆文件（`tests/character_*`），避免单文件继续膨胀 |

---

## 8. 开工前需要你拍板的 4 个决策

1. **渲染路线**：继续「程序化矢量 + 手动蒙皮」（推荐，零美术切片成本、13 皮肤现成），还是转 PNG 切片 + 骨骼动画？
2. **转身范围**：接受「侧 ↔ 正 ↔ 侧」的 2.5D 近似（推荐），还是要求 8 方向完整转身？
3. **行为层重构**：是否允许把 `GameManager._step_cat()` 的 522 行状态分支拆到 `scripts/behavior/`（改动面大，但一次性清掉技术债）？
4. **优先级**：如果时间有限，先做 P8.1–P8.3（骨骼 + 步态 + 三大伪动作，观感提升最直接），还是先做 P8.4（行为引擎）？

---

## 附录：关键代码定位索引

| 主题 | 文件 | 行号 |
|---|---|---|
| 四肢 IK 主入口（仅 walk） | `rendering/CatRig2D.gd` | L1153–1225 |
| 硬编码 FK 腿（37 处） | `rendering/CatRig2D.gd` | L1394–1510 / L1513–1710 |
| 字面量腿宽（49 处） | `rendering/CatRig2D.gd` | L1419、L1544 等 |
| 躯干姿态映射（25 分支） | `rendering/CatRig2D.gd` | L369–408 |
| 转身镜像切换 | `character/CatTurnController.gd` → `CatRig2D.gd` | L91–100 → L808 |
| 空 AnimationTree | `character/CatSkeletonRig.gd` | L112–150 |
| 骨长遥测豁免 FK | `character/CatSkeletonRig.gd` | L264 |
| 连续步态（未被消费） | `character/CatGaitController.gd` | L52–85 vs L135–141 |
| 离散步态硬切 | `character/CatGaitController.gd` | L115–120 |
| 抓尾状态机（固定时间轴） | `character/CatGaitController.gd` | L312–356 |
| 爬墙爪点（硬编码 local） | `environment/EnvironmentController.gd` → `CatRig2D.gd` | L113–130 → L1157 |
| 四肢混合已解链 | `character/CatLimbBlender.gd` | L33–49 |
| 行为仲裁（仅 2 处调用） | `core/GameManager.gd` | L980、L992 |
| 状态执行大分支 | `core/GameManager.gd` | L351–873 |
| 体型 7 标量 | `core/SkinSpec.gd` | L65–89 |
| 固定骨长比例 | `character/CatAppearanceConfig.gd` | L16–22、L32–49 |
| 情绪 6 维 | `character/CatEmotionController.gd` | 全文 |
| 状态名反推情绪 | `character/CatAffectSystem.gd` | L30–70 |
| 触摸交互 | `character/CatInteractionController.gd` | L36 起 |