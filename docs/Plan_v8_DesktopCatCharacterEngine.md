# 《桌面猫语（OysterCat）》Desktop Cat Character Engine 系统级重构方案（v8）

> 制定日期：2026-12-23
> 范围：仅针对**猫咪本身**的六大核心模块（体型外观、四肢骨骼与运动、动作动画与过渡、自主行为、环境交互、表情与拟真细节）。
> 前置结论：当前工程已完成 Sprint 1–6 且 189 项自动化测试 100% 通过，但真实渲染画面仍存在用户反馈的全部症状。本方案基于**代码静态审查 + Godot 4.8 实机逐帧渲染采样（Contact Sheet）**定位根因，不做零散贴图/速度修补。

---

## 0. 根因总纲：为什么“模块都有了、测试全绿”，猫还是不像猫？

通过实机渲染走/跑/转身/爬墙/抓尾巴/生活动作的逐帧接触表（保存在 `build/visual_audit/*.png`），确认存在三个底层架构断层：

### 0.1 幽灵骨骼（Ghost Skeleton）与“绘制双轨制”
- `CatSkeletonRig.gd` 创建了 `Skeleton2D + Bone2D + AnimationPlayer + AnimationTree`，但 `_build_animation_nodes()`（`CatSkeletonRig.gd:119-123`）创建的 9 个 `Animation` **没有任何关键帧轨道（0 tracks）**。`AnimationTree` 处于 `active = true`，每帧 `travel_state()` 切换状态机，实际插值的是空资源。
- 数据流是**单向倒灌**：`CatRig2D._sync_live_ik_and_skeleton()` 先用脚本算出 `_debug_leg_chains` 和 `_head_pivot.position`，再调用 `_skeleton_rig.sync_pose(...)` 把这些结果写进 `Bone2D`；随后画面绘制（`_draw_far_limbs` / `_draw_near_limbs_and_chest` / `_apply_live_spine_wave`）**完全不读取 `Bone2D` 变换**，而是读取脚本数组或直接用 `Vector2(...)` 字面量画腿。
- 结果：骨骼、IK、AnimationTree、蒙皮网格（`CatBodySkinMesh`）是四套并行系统，靠 `CatRig2D.gd`（2212 行）里的 `if/match visual_pose` 手工缝合，改任何一处都会与另外三处脱节。

### 0.2 坐标系与变换枢轴不统一
- 躯干 `_torso_poly`（`Polygon2D`）在 `CatRig2D.gd:1093-1098` 直接修改 `.scale` 和 `.rotation`——Godot `Polygon2D` 默认绕**节点原点 `(0,0)`** 缩放和旋转（即两腿之间的地面点），而不是绕躯干中心 `(0,-34)`。
- 髋肩点 `_hip_pos_for()`（`CatRig2D.gd:1117-1122`）却绕 `(0,-34)` 只旋转 `0.65 * _torso_poly.rotation`，且**完全忽略 `_torso_poly.scale`** 和 `_apply_view_morph_to_polygon()` 的顶点变形。
- 非 `walk` 姿态的四肢（`sit/stretch/climb/chase_tail/sun_sprawl/...`）在 `_draw_*` 里全部使用硬编码 `Vector2` 字面量作为根节点，不经过 `_hip_pos_for()`，也不随躯干俯仰/缩放移动。
- 头颈连接靠 `_draw_neck_bridge()` 里手写的 `match tp` 查表锚点 `torso_anchor` 弥补，姿态稍变就“头身脱节”。

### 0.3 测试只断言“中间变量”，不断言“最终屏幕像素”
- **骨长守恒测试**：只测 `chain[i].distance_to(chain[i+1]) == len`，但 IK 越界时 `solve_two_bone_fixed()` 把末端截断到可达圆上（`CatIKController.gd:66-67`），画出来的爪尖 `p3` 根本不在锁脚目标点上——**锁脚锁的是“目标变量”，滑的是“屏幕上的肉垫”**。
- **骨长过渡测试**：`CatLimbBlender.blend_chain()`（`CatLimbBlender.gd:33-49`）直接对 4 个关节点坐标做线性插值，过渡期间骨长自由伸缩；`promote_3pt_to_4pt(a,b,c)`（`:14-15`）返回 `[a, a.lerp(b,0.55), b, c]`，人为制造一个 55% 处的假关节，让腿出现“三段折线、肘部多出一个弯”的畸形。
- **姿态动作测试**：只检查 `_pose_frame["wash_paw_pos"]` 等字典字段存在，不检查洗脸爪像素是否被头挡住（实测确实被头挡住了）。

---

## 1. 六大核心模块：症状根因与代码级解决方案

### 模块 1：猫咪体型与外观系统（Somatotype & Skinned Appearance）

#### 1.1 根因
1. **头身比与颈肩衔接割裂**：头骨多边形在 `_head_pivot`（局部坐标独立），躯干在 `_torso_poly`，中间用 `_draw_neck_bridge` 的 `match tp` 硬编码宽度补缝（`CatRig2D.gd:1278-1314`）。非 `walk` 姿态腿根写死，如 `stretch` 后腿根在 `(-10,-32)`（近侧）而 `(-21,-30)`（远侧），与躯干后臀轮廓对不齐。
2. **体型参数只作用于局部系数，没有全局骨架骨架（Skeleton Proportion）**：`CatAppearanceConfig.from_body_profile()` 修改了 `foreleg_length`（缩放骨长），但 `CatSkeletonRig` 里写死的是另一套骨长 `hind=[10.6,13.2,12.2,4.0]`、`fore=[13.8,14.4,4.6,3.5]`（`CatSkeletonRig.gd:70-73`），两套骨长根本不相等。同时躯干 `torso_len` 改变了躯干轮廓宽度，肩/髋 socket 位置 `hip_pos_for` 只乘了 `wb = base_half_wheelbase * tlen`，侧向（远近腿深度间距）固定不变。
3. **头型在 3/4 侧脸与正脸之间“混血”**：行走时 `_head_side_profile_mix` 仅 `0.62`（`CatRig2D.gd:840`），而五官 `CatFaceRenderer` 大部分保持正面排布，截图中走路的猫呈“侧身身体 + 正脸猫头”的猫头鹰感；折耳等品种额头轮廓偏方块（截图 `scottish_fold` 可见）。

#### 1.2 解决方案
- **建立唯一解剖比例源 `CatBodyPlan`（合并进 `CatAppearanceConfig`）**：所有骨骼静止长度、关节 socket 局部坐标、头颈长、胸宽、骨盆宽、尾长、眼耳锚点全部从这一个 Resource 派生。删除 `CatSkeletonRig` 中的硬编码 `lens` 表。
- **骨架先于网格**：躯干不再是一整块靠控制点字符串硬拼的 `Polygon2D`，而是拆为绑定骨骼的分段蒙皮管状网格（Pelvis/Rump、Spine/Waist、Chest/Shoulder、Neck、Skull 五段连续截面环），截面半径由 `body_profile`（`belly_pouch/waist_tuck/chest_scale/sit_slender`）驱动，相邻截面在 `Spine/Chest/Neck` 关节处共享或平滑混合权重，使伸懒腰、弓背、侧躺、翻身时**颈胸线、腰线、臀线由骨骼位置自然弯曲生成**，不再需要 `neck_bridge` 补丁。
- **品种体型差异参数化而非换模板**：`sleek / balanced / cobby / plush` 与 BCS（3.5–7.5）只改变同一套骨架的 `proportions`（体长、颈长、腿长、胸深、腰收、原始袋垂度、头宽比、耳长比），所有动作自动继承该比例，不再为每个体型硬编码腿坐标。
- **头骨-颈骨刚性挂接**：`_head_pivot` 不再是自由 `lerp` 的独立节点，而是 `Bone2D Head` 的世界变换（位置 = Neck 末端，旋转 = Head bone 角度），头型侧面轮廓与五官透视统一由同一个 `head_yaw`（相对身体朝向偏转角）驱动，消除“身体朝右、正脸看镜头”。

---

### 模块 2：四肢骨骼与真实运动系统（Rig, IK & Gait）

#### 2.1 根因（含定量计算）
1. **前腿骨长在静止站立时就已经不够长（致命几何错误）**：
   - 前肢三节长度 `13.6 + 13.8 + 3.8 = 31.2`（`CatAppearanceConfig.gd:16-18`），`max_reach_ratio = 0.96`。
   - 肩 socket y = `-32.2`，近侧地面 y = `-1.5`（`CatConfig.gd:18`）。站立时爪子目标 `y = -1.5`，`paw_vec` 角度 `1.32 rad`（`CatIKController.gd:138-140`）使腕关节目标在 `y = -1.5 - 3.68 = -5.18`，距肩垂直距离 **27.02px**。
   - 但肱骨+桡骨最大允许长度 = `27.4 * 0.96 = 26.30px` **< 27.02px**！
   - 后果：**前腿在脚距为 0 的正下方都无法到达目标**，`solve_two_bone_fixed` 全程把 `d` 截断为 `26.30`，肘关节角恒接近 180°，前腿退化成一根只能绕肩摆动的“硬直棍”。后腿同理（髋离地 `31.3px`，有效腿长 `33.6*0.96=32.3px`，地面水平余量仅 `sqrt(32.3²-31.3²)≈7.9px`），而 Walk 半步幅 `14px`、FootPlacement 允许 `max_reach_dx = 22.4px`（`CatRig2D.gd:1168`）——**步幅要求是腿可达范围的 2~3 倍，全程处于越界截断与 3 帧微重踏（replant）状态**。这就是四肢僵直、像两根棍子交替摆动的直接原因。
2. **132~165 px/s 速度区间的“步态精神分裂”导致跑步变两腿**：
   - `GameManager.gd:773` 把 `state == "run"` 的限速设为 `trot_speed = 142.0`。
   - `CatRig2D.gd:580` 只要 `phys_speed > 132` 就令 `visual_pose = "run"`，`is_gallop = true`。
   - `CatGaitController.gd:115-118` 中 `gait_mode` 必须 `spd >= 165` 才是 `"gallop"`，142 px/s 被判为 **`"trot"`**，其相位表 `lh=0.00, lf=0.54, rh=0.50, rf=0.04`（`GaitConfig.gd:64-67`）让对角腿只差 `0.04` 相位 → **两两重叠成 2 条腿**；同时头部和身体走 `run` 分支的低伏姿态。
3. **远近腿投影间距过小**：远近髋 x 仅差 `4.0px / 3.6px`（`CatGaitController.gd:44-47`），远近地面线仅差 `4.5px`，远腿宽度是近腿的 ~95%，在 `1.35` 倍缩放与深色描边下完全糊在一起（实机截图证实 8 帧里 6 帧只见 2 腿）。
4. **假世界锁脚**：`CatFootPlacement` 锁定 `final_world`（目标），但 `solve_front_3seg_fixed` 中 `paw = wrist + paw_vec`（`CatIKController.gd:146`），`wrist` 被截断后 `paw` 已不在目标上；画出的爪尖继续随身体滑动，锁脚名存实亡。且停止时 `rest_stagger` 把脚往髋正下方收，脚贴着地面向内滑。

#### 2.2 解决方案
- **统一 2.5D 三维骨架坐标系（Single 3D Rig Space + Orthographic Projection）**：
  骨骼在猫咪自身三维空间定义：X = 脊柱前后方向，Y = 高度（向上为正），Z = 左右侧向（左负右正）。相机方位角 `θ`（`θ=90°` 正右侧视，`θ=0°` 正前方，`θ=-90°` 正左侧视，`θ=180°` 正后方）投影到屏幕：
  - `screen_x = x * sin(θ) + z * cos(θ)`（乘以 `facing_scale` 不再需要翻转符号）
  - `screen_y = -y`
  - 深度键 `depth = -x * cos(θ) + z * sin(θ)`（用于 4 腿与头尾的实时前后遮挡排序和明暗深度）
  - 这一变换让 `z` 方向的左右腿间距随 `θ` 自然投影成水平分离量：在 3/4 视角下四腿天然分开，在侧视 (`θ=90°`) 下由前后错步 + 适度侧向偏移 + 明显明暗/地线差保持 4 腿可辨。
- **按腿长预算反推几何参数（Reach Budget Validation）**：
  - 规定自然站立时关节保持**生理弯曲余量**：肩离地高度 `H_shoulder ≈ 0.80 * (L_humerus + L_radius)` 到腕高，例如把前肢比例调整为 `humerus=15.5, radius=15.5, metacarpal/paw=4.5`（总长 35.5，有效 `*0.95 = 33.7`），肩高设为 `~27.5`，腕目标距肩约 `24.5`，留出 `>9px` 水平与垂直活动余量；后腿 `femur=13.5, tibia=14.5, metatarsal=11.5`（总长 39.5），通过股骨前倾角 + 跗关节后折角分配高度，保证静止时膝关节/跗关节角在 `115°~135°`（真猫放松站姿），绝不接近 180° 死点。
  - 启动时（`from_body_profile` 或编辑器校验）运行 `_validate_reach_budget()`：断言站立静息、最大前跨、最大后蹬、最大抬爪 4 个极限目标的 IK 目标误差 `< 0.5px` 且 `max_reach` 不超过关节极限。步幅 `stride_length` 由速度/周期计算后必须再乘以 `min(1.0, reach_safe_stride / desired_stride)` 或调整躯干高度补偿，禁止规划不可达落点。
- **IK 求解器修正（真正的末端到达）**：
  - 前肢三段：以**掌指关节（Wrist）**为末端做 2-Bone 解析 IK（目标直接等于 `foot_target - paw_offset`，其中 `paw_offset` 是长度固定的爪部向量），再用解析或 1-DOF 角度约束求 `paw_angle`；确保不越界时 `paw_position == foot_target` 误差 `< 0.01px`。跗关节/肘关节方向锁定在骨骼局部空间判定（跨 `body_yaw` 连续正确，不再依赖节点 `scale.x` 翻转）。
  - 支持坡面/表面法线贴合（消费已有的 `slope_angle`），爪底肉垫点而非中心点贴地（肉垫半径补偿消除“陷地 1px”）。
- **真实世界锁脚 = 渲染末端锁脚**：
  - 支撑相：把世界锚点 `world_anchor` 通过当前 `θ`、躯干位置与缩放反变换为局部目标 `foot_target_local`；IK 必须到达该点。若连续 `k` 帧接近可达域边界（`raw_d > max_d * 0.96`），在物理帧提前触发摆动期重迈步（正常相位让步，而非事后 3 帧拽脚）。
  - 减速停止：剩余步态周期内把落点插值到该腿的**中立站姿落点**（hip + stance_offset 在地面上的投影），并用最短平滑摆动完成收脚，绝不直接对关节坐标 `lerp`。
- **步态统一相位与连续速度映射（消除 Walk/Trot/Gallop 硬切）**：
  - 删除 `GameManager` 的 `run=142` 与 `CatRig2D` 的 `132` / `CatGaitController` 的 `165` 三套速度阈值。建立**单一速度-步态函数 `gait_params(speed_px)`**（在 `_physics_process` 固定步长积分距离相位）：
    - Walk（0–95 px/s）：四拍侧序 `RH(0) → RF(0.25) → LH(0.50) → LF(0.75)`，`duty 0.68→0.58`；
    - Trot（95–175 px/s）：对角支撑对 `(LH+RF)` vs `(RH+LF)`，相位差保持 `0.10~0.14` 用于立体分离（而非 `0.04`），`duty 0.52`；
    - Gallop（>175 px/s，含追鼠/疯跑）：非对称旋转奔跑（Rotary Gallop：`LH 0.00 → RH 0.11` 后肢依次蹬伸 → 悬空伸展 → `LF 0.50 → RF 0.62` 前肢依次着地 → 弓背收拢悬空），前后腿同组两两相位差 `≥0.12` 且落点横向投影分离 `≥10px`，`duty 0.24~0.28` 确保每周期存在两段可观测的 0 足腾空窗口。
  - 相位表随速度连续插值（相位插值走最短环绕路径 `wrapf(diff, -0.5, 0.5)`，消除 `lerpf` 跨 1.0 边界倒转），`walk_blend` 控制步幅/抬脚高度渐入渐出。躯干俯仰、脊柱伸缩、头部稳定陀螺、尾巴飘带全部只读 `get_gait_phase()` 这一个源。
- **四腿绘制分离规则（美术可读性）**：
  - 远侧腿与近侧腿：色相暗化 `22~28%` + 饱和度略降 + 描边略细，远侧地面深度线 `y` 抬高 `5px` 并通过 `θ` 提供水平错位；后胯肌肉块（Haunch）作为骨盆皮肤的一部分，大腿上段蒙皮从髋部连续伸出，不再像四根插进香肠的细签。

---

### 模块 3：动作动画与过渡系统（Animation Graph & Spatial Turn）

#### 3.1 根因
1. **状态机空壳**：`AnimationTree` 驱动 0 轨道动画（`CatSkeletonRig.gd:120`）；真实姿态由 `_torso_pose_for()` 字符串映射到 12 个互斥多边形模板，靠 `_transition_ctrl` 对 44 个轮廓点重采样插值，而四肢在 `_draw_*` 的 `match tp` 中切换不同硬编码分支。
2. **先解算后混合（Blend-after-Solve）破坏骨长与方向**：`CatLimbBlender` 对已经解算好的 4 点坐标插值，过渡期间骨长不守恒、关节可能反向折；且很多分支（`scratch_ear/bunny_kick/upright_scratch` 等）直接用 `_draw_feline_leg` 绕过混合器，姿态切换瞬间跳变。
3. **转身实质是 `scale.x` 硬切**（`CatTurnController.gd:91-100`）：`u=0.46` 一帧内 `visual_facing_sign` 从 `+1` 跳到 `-1`，`_body_pivot.scale.x` 从 `+0.90` 变 `-0.90`（`CatRig2D.gd:808`）。截图显示尾巴瞬间从左腰跳到右腰。`front_step_lift` 只在 `sit` 分支读取，走路转身时抬爪参数完全失效。
4. **生活动作阶段机与视觉/物理状态脱节**：
   - `face_wash` 爪目标 `(11.5±5.2, -57.5±5.5)` 落在头中心 `(5, -59.5)` 的头骨半径内，且 `_near_limbs_node` 在 `_head_pivot` **下层**（`CatRig2D.gd:219-224`）→ **抬起的爪子被大头挡住**。`groom_side` 每 2.8s 切 `near/far/chest`，远侧洗脸被躯干+头双重遮挡，chest 阶段爪子放回 `(7,-2)` 不动。
   - `stretch` 编排总长 `4.2s`（`CatPoseController.gd:194`），`UtilityAI` 给的 `duration` 却是 `3.6s`，恢复阶段被硬切。

#### 3.2 解决方案
- **单一 Pose Graph（姿态层栈）替代字符串 `match`**：
  每帧只产出一个统一的 `RigPose` 结构体（纯数据，RefCounted）：
  ```
  RigPose:
    body_yaw: float          # 身体方位角（度），连续变化，从不翻转符号
    spine_curve: PackedFloat32Array  # Pelvis->Lumbar->Chest->Neck 各节俯仰角（局部）
    pelvis_height: float     # 骨盆离地高度（决定下蹲/站立/弓背）
    chest_pitch: float
    head_yaw: float          # 相对身体的前偏转（球面偏转）
    head_pitch: float
    head_roll: float
    ear_angles: Vector2
    foot_targets: Array[Vector2]     # 4 个爪子在“猫体局部地面系”的目标位置（或 FK 关节角 + IK 权重）
    limb_ik_weights: Array[float]    # 每条腿 IK/FK 混合权重 0..1
    tail_pose_params: Dictionary
  ```
  任何行为（Idle/Walk/Sit/Stretch/BellyUp/WashFace/Climb）都只是一个输出 `RigPose` 的 **Pose Layer**，经 `PoseMixer` 按权重混合后，**统一交给骨骼链和 IK 求解一次（Blend-before-Solve）**——混合的是角度/目标点/高度，骨长由 IK 恒定保证，任何时刻切动作都不会断骨或跳变。
- **`AnimationPlayer` 去伪存真（二选一明确路线）**：
  - 推荐路线：移除当前空转的 `AnimationTree`（或仅保留为编辑器调试视图，不参与运行时），由 `CatAnimationGraph.gd`（纯代码状态机 + 上述 `PoseMixer`）全权输出 `RigPose`。避免维护“假 AnimationTree + 真代码插值”两套逻辑。若后续引入手绘序列帧，再把 PNG 轨道挂进真实的 `AnimationPlayer`。
- **基于 `body_yaw` 的真实 2.5D 空间转身（彻底废除 `scale.x` 翻转）**：
  - `θ`（`body_yaw`）从当前角连续旋转到目标角（左向 `+90°`、右向 `-90°` 或统一规范右侧 `θ=0` 局部系旋转，总之 `θ` 连续扫过 `0°` 正面或 `180°` 背面，永不跳变）。
  - **视角过渡由 3D 投影自动完成**：扫过 `θ ≈ 0°` 时，躯干长度在屏幕上自然缩短（`sin(θ)` 前缩），胸宽和肩距（`z` 方向 ±`shoulder_half_width` ≈ `±11` 而非 ±2）自然展开为左右对称，四腿分别位于胸廓左右两侧，头部绕颈骨转到正脸（`head_yaw` 补偿），Z 排序按深度键自动交换前后腿。
  - **脚步围绕重心枢轴真实迈步（Footwork Pivot）**：转身期间，处于支撑相的脚掌**世界坐标**不随猫身瞬移，而是记录其相对猫体中心的世界极坐标 `(r, φ)`，随 `θ` 按比例滞后转动（如前半拍先转前爪，后半拍转后胯），需要重迈步的腿依次抬起走 3D 弧线跨到新朝向的落点。骨盆、胸、颈、头、尾根各自带角度滞后（Turn Stiffness Spring）形成“头先转 → 胸转 → 胯转 → 尾甩过去”的鞭状惯性链，且 `turn_duration` 按转身角度（180° vs 90°）自适应（`0.42s~0.65s`）。
- **生活动作重制（贴合可见性硬约束）**：
  - `WashFace`（洗脸/舔毛）：阶段机 `Sit_Compose → Lift_Shoulder → Bend_Elbow_High → HeadToPaw（头主动凑向爪子！）→ LickPaw(3~4次舌尖微吐) → PawWipeCheek（爪子从脸颊外侧上方向下/向耳侧划 3 道弧，弧线位于头轮廓外侧或贴着外轮廓前缘）→ SwapSide`。
    - **硬性渲染规则**：洗脸的支撑前腿（及抬起爪）绘制层级必须高于躯干，洗脸爪如果在头前侧则挂 `HeadForegroundLayer`（在 `_head_pivot` 之上绘制一条独立的前臂蒙皮段，或用统一蒙皮网格 Z 排序保证前臂段在头前），确保任何时刻爪子清晰可见。 eliminated 固定 `chest` 无爪阶段；左右交替改为**一只洗 2~3 轮（舔爪+擦脸）再换另一只**，而不是 2.8s 切到完全看不见的一侧。
  - `Stretch`：拆分为 ` fore_reach（前胸下沉前爪前伸，髋部高抬） → hold_arch（脊柱反弓） → hind_kick（一侧后腿向后蹬直拉伸） → yawn_retract（收爪打哈欠） → stand`；由 `CatPoseController` 直接输出该行为的**精确总时长**（`recommended_duration()`），`BehaviorController` 必须用它作为 `state_timer` 初值（误差 0s），消除 3.6s vs 4.2s 截断。
  - `BellyUp / Sleep`：翻身和侧卧必须包含**骨盆与胸廓的 `roll`（绕脊柱长轴翻滚角）**，用脊柱截面椭圆的透视宽扁比 + 四肢绕躯干侧向展开来表现“真的侧翻过去”，而不是直接换一张躺着的轮廓多边形。

---

### 模块 4：自主行为与生活习惯系统（Autonomous Ethology & Rhythm）

#### 4.1 根因
1. **高温 Softmax 近似随机抽奖**：`UtilityAI.gd:308` `_softmax_select(candidates, 12.0, rng)`。各候选分数在 `4~30` 之间，`exp(Δscore / 12)` 使绝大多数候选概率接近均等（约 28 个候选），“刚坐下又躺下、刚睡醒又睡觉、随机突然洗脸”。
2. **一刀切 42 秒冷却与绕过冷却并存**：`GameManager.gd:837` 对**所有状态**（包括 `walk`）写 `cds[st] = 42.0`；而 `CatBehaviorController.gd:134-155` 的 Markov 链（睡后伸懒腰 60%、饭后洗脸 65%）**不检查冷却直接返回**，出现“规则互相打架”。
3. **没有内驱力（Homeostasis / Drive）与行为惯性**：决策只看瞬时 `needs`（hunger/mood/energy/hygiene，且每秒变化仅 `0.002` 量级，在几分钟内几乎恒定！）——看 `GameManager.gd:373-375`，`energy` 每秒只减少 `4.2/3600 ≈ 0.00117`，**一只猫在现实中 20 分钟精力值只掉 1.4 点**，所以 `needs` 阈值（`<25`, `<52`）在桌面挂机尺度上几乎永远不触发变化！猫的行为看起来就是无规律轮盘。
4. **移动与行为耦合冲突**：`GameManager.gd:767,775` 未把 `sleep/loaf/groom/stretch` 列入 `move_speed = 0`，一旦 `target_x` 未对齐，`_resolve_visual_pose` 的 `dist_x > 13` 就把 `sleep/stretch` 覆盖成 `walk`（“睡一半弹起来走路”）。

#### 4.2 解决方案
- **引入分钟/桌面时间尺度的内驱力与状态连续性（`CatDriveSystem`）**：
  - 增加 4 个随真实挂机时间（可配置 `time_scale`）演化的**心理/生理驱力**（0..100）：`drowsiness`（困倦累积，清醒时每 60s +2~4，睡眠时下降）、`boredom`（无聊，静止不动时每 30s 上升，探索/玩耍后归零）、`groom_urge`（理毛冲动，进食后或睡醒后跳升）、`social_urge`（求关注，玩家鼠标靠近/互动时变化）。
  - 原有 `needs` 保留给养成/经济系统，驱力系统专管**猫咪什么时候想干什么**，时间尺度与玩家在电脑前观察的 1~5 分钟窗口匹配。
- **两层决策：需求门控（Needs-Based Gating） + 低温度加权选择 + 行为链（Behavior Chains）**：
  - **第一层：情境与姿态惯性门控**。维护 `current_posture_cluster`（Standing / Sitting / Lying / Sleeping / Locomoting）与 `posture_dwell_time`（在当前姿态停留秒数）。规则示例：
    - 睡眠中：除非精力恢复（`drowsiness < 20`）或被 P0/P1 唤醒，否则不重新抽签，只循环微动作（耳抖/爪抽/换睡姿/蜷尾）。
    - 刚结束移动（走路/跑酷停下）：进入 2~5s 的“环境观察窗”（LookAround / SitObserve），高概率接 `sit` 或 `curious_observe`，而不是立刻倒头睡。
    - 久坐/久躺（`posture_dwell_time > 90s`）且困倦不高：触发 `RiseAndStretch` 行为链（`Sit/Lie → Stand → Stretch → ShakeBody(可选) → Walk_to_Spot / Groom`）。
    - 阳光照射区 + 午后时段：提高 `Sunbathe_Chain`（`WalkToSun → Knead → SunSprawl → Sleep`）。
    - 刚吃完饭：强触发 `Groom_Ritual`（`Sit → WashFace(左2轮) → WashFace(右2轮) → GroomBody`）。
    - 无聊值高且性格活跃：触发探索/巡视/抓尾巴/窗台观察。
  - **第二层：候选打分修正**。Softmax 温度从 `12.0` 降到 `2.5~4.0`（使首选行为概率达 45~65%，保留少量意外性）；冷却按类别分级（`walk` 冷却 `5s`、普通理毛 `25s`、伸懒腰 `20s`、吃饭按饥饿值而非固定 42s）；Markov 链与常规候选**走同一套冷却与前置条件过滤**。
- **“观察周围（Observe）”一等公民行为**：
  - 新增明确的状态族 `observe_perch`（高处俯瞰）、`observe_window`（面向窗外剪影/背 3/4 视角观察飞鸟）、`observe_sound`（声源雷达定位：单侧耳先转向 30° → 0.25s 后头颈 `head_yaw` 跟随 → 停顿 0.6s → 身体是否转向由兴趣阈值决定）。
  - 与桌面真实刺激源绑定：鼠标快速掠过、窗口最小化/移动、键盘打字声（已有 `typing_pulse`）、整点事件，全部汇入 `CatAttentionStimulus` 队列。
- **行为位移解耦铁律**：
  - 状态表声明每个状态的 `locomotion_policy`：`STATIONARY`（`sleep, loaf, stretch, groom, face_wash, sit, belly_*` 强制 `vx→0, target_x=x`，绝不被 `_resolve_visual_pose` 覆盖成 walk）、`APPROACH_THEN_ACT`（先 `walk` 状态行走到目标，到达后再切换到 `sleep/eat` 状态，而不是顶着 `sleep` 状态名边滑边睡）、`MOVING`（`walk/run/zoomies`）。删除 `_resolve_visual_pose` 用 `dist_x` 猜测覆盖真实状态的逻辑——**视觉姿态直接由行为状态机显式声明**。

---

### 模块 5：环境感知与物理交互系统（Environment, Climb & Tail）

#### 5.1 根因（爬墙像纸片平移）
1. **双时钟脱钩 + 假抓点**：`GameManager.gd:539-545` 用 `climb_phase`（速率 `11 rad/s`）调制上升速度 `climb_vy = 116*(0.74+0.52|sin|)`；`CatRig2D.gd:696` 却用 `phys_vy * 0.058`（非线性 `3.8~8.5 rad/s`）推 `_gait_phase` 喂给爪点函数，两者频率不同步。
2. **爪点在局部空间正弦晃动，从不锁墙**：`EnvironmentController.compute_climb_claw_holds()` 返回 `(x≈16.5, y=-54±8.4)` 的**猫身局部偏移**。猫身每秒上升 `~110px`，支撑相爪子却只在自己身体旁 ±8px 摆动——换算到世界坐标，爪子以接近猫身速度沿墙面往下滑，完全没有“抓住墙把身体拉上去”的力学关系。
3. **视角与姿态错误**：`climb_vertical` 躯干 + 侧面头 + 直垂尾巴，看起来像侧面站立纸片浮空平移。真猫爬窗框/猫爬架时，玩家看到的是**背视或背 3/4 视角**（臀部朝外、背脊朝向镜头偏侧、两肩两胯打开抓附立面），而不是侧脸贴墙。
4. **贴墙距离硬编码**：`cling_offset = -10 / +10`（`GameManager.gd:536`）不随体型胸厚变化；`wall_x := 16.5 if side_left else 16.5` 两侧相同，语义错误。

#### 5.2 解决方案
- **统一立面表面模型（Wall Surface Contract）**：
  `EnvironmentController` 提供 `WallSurface { plane_x: float, normal: Vector2 (指向房间侧), top_y: float, bottom_y: float, tangent_y: Vector2 }`。猫身参考点定位 = `plane_x + normal.x * body_standoff`，其中 `body_standoff = chest_half_thickness + chest_clearance` 由体型参数实时计算（`~14~18px`），肉垫/爪尖贴合平面精确位于 `plane_x`。
- **爬墙视角：背 3/4（Back-Three-Quarter）攀爬姿态**：
  - 爬墙时 `body_yaw` 转向**朝向墙面**（例如爬左墙时猫面朝左墙内侧，背对房间镜头偏 3/4：`θ` 指向墙方向与屏幕背向的混合角，使头背、后背、尾巴占据画面主体，脸侧影略露一只耳朵/侧眼）。这需要模块 2 的 `body_yaw` 三维投影支持“面向屏幕深处/背离屏幕”的偏航（`θ` 覆盖 `0°~360°` 或引入 `back_mix` 背视权重）。
  - 躯干贴近墙呈竖直微弓形，两肩外展、后胯外撑，尾巴在身后下方做平衡摆动（卷尾尖微扬），不再垂直下垂成木棍。
- **世界坐标锁爪爬墙步态（Climb Foot Lock）**：
  - 维护 4 个**世界坐标**爪点 `claw_world_pos[i]`。对角步态相位 `climb_cycle`（由唯一源推进，速率与平均爬升速度耦合 `cycle_len ≈ 22~26px`）：
    - **支撑相（Pull/Push）**：爪子 `world_pos` **严格锁死在墙面抓点不动**；猫体 `y` 的上升来自骨盆/肩相对锁定支撑爪的拉升（腿部 IK 自动把身体顶高），相邻爪点交替解锁；
    - **摆动相（Reach）**：解锁的爪子沿墙面直线/小弧线（抬起脱离墙面 `2~3px` 再贴回）向上移动到 `body_center_y + reach_offset` 的下一个世界抓点。
  - 爬升速度曲线与支撑腿做功一致（对角腿下蹬发力段加速度略大、换爪空隙略缓），彻底消除“图片平移感”。
- **到顶翻越（Mantle & Vault）独立子状态**：
  `ReachTop（前爪抓上窗台上沿，上爪目标从立面切到水平面） → PullChestOver（胸廓与头越过上沿，骨盆仍贴立面） → HindPushUp（后腿在立面最后猛蹬一次伸直） → RotateOntoLedge（身体转正落到窗台） → SitObserve（甩尾抖毛坐下看风景）`。每个子阶段四爪目标点来自窗台 `SurfaceContact` 与立面 `WallSurface` 的真实几何位置。

---

### 模块 6：表情、反馈与拟真细节系统（Affect, Attention & Tail Chase）

#### 6.1 根因
1. **抓尾巴是“原地木桩 + 尾尖拉向爪子”**：
   - `GameManager.gd:775` 对 `chase_tail` 设 `move_speed = 0`（猫身纹丝不动）；
   - 尾巴根在 `(-24, -29)`（猫后方），但 `CatGaitController.gd:328-331` 把追踪目标 `tail_chase_target.x` 钳制在 **`[-16, 22]`（猫身中间到正前方）**，前爪永远在身前 `(6..24)` 小范围摸空气；
   - 尾巴本身只左右摆 `±3.2px`（`CatTailController.gd:89`），`catch` 阶段是把**尾巴尖硬拉向爪子坐标**（`lerp(paw_pin, 0.85)`），而不是猫去抓尾巴。截图 8 帧几乎一模一样。
2. **注意力/视线没有统一目标**：`look_target` 只在 `watch_fish` / `chase_tail` 特判，其余默认看鼠标（`to_look`），睡觉、转身、观察窗外时眼神焦点混乱。声音刺激（`sleep_ear_nudge`）只抖耳朵，头颈和视线没有“循声”延迟链。
3. **表情、尾巴、姿态信号各自为政**：虽然有 `CatAffectSystem`，但 `_update_head_and_torso_pose` 里大量 `match visual_pose` 直接覆写 `t_rot/h_rot`，绕过情绪张力（如恐惧弓背时躯干角度与情绪毛炸状态不一定一致）；肉垫在站立/行走接地时无压扁反馈，胡须仅静态微动。

#### 6.2 解决方案
- **抓尾巴重做为“原地追猎绕圈 + 动态尾鞭 + 真爪捕”**：
  - **身体参与旋转**：`chase_tail` 期间猫进入低姿后肢 pivot 转身模式——后脚交替小步绕重心转圈（`body_yaw` 连续转动累计 `180°~360°`），骨盆倾斜（脊柱侧弯 C 形），头颈猛转向斜后方追视自己的尾尖，前爪交替向**侧后下方**扑抓。
  - **尾巴做“逃逸目标”而非静态靶**：在 `chase_tail` 的 `notice/track` 阶段，尾巴主动以 `4.5~6Hz` 在中等高度侧向甩动并**远离即将到来的前爪**（猫爪向右扑，尾尖向左闪；`evade_offset` 与爪速成正比），自然进入猫的视界死角诱导转身。
  - **`reach` / `catch` 物理真实**：`paw_target` 直接追踪**尾尖当前实际局部位置投影**（不再把 x 钳到正前方，允许爪子在猫体侧后方可达域内抓挠，配合身体 yaw 让尾尖始终落在猫体侧前/侧方的可达扇区）；`catch` 阶段 **前爪世界/局部坐标锁在尾尖上**（爪去就尾），同时尾根到尾尖链条施加轻微拉力弯曲（绷紧感），维持 `0.6~0.9s` 咬住/按住后松口甩头（shake）或舔一口自己的尾巴作为收尾彩蛋。整个序列 `notice → spin_track → lunge → catch(命中!)/miss → shake_or_lick → disengage` 具备清晰的戏剧节奏。
- **统一注意力与视线系统（`CatAttentionController`）**：
  - 维护带优先级的注意力目标队列：P0 惊吓源/鼠标点击 → P1 互动抚摸/玩具/逗猫棒 → P2 声源（打字、事件、其他猫叫）→ P3 环境兴趣点（飞鸟/鱼缸/阳光尘埃）→ P4 漫游扫视（Idle Gaze Saccade）。
  - 输出单一 `attention_point_world` 和 `arousal_focus`（专注度），按生物顺序驱动微反应链：**瞳孔放大/收缩（先）→ 单/双耳转向（+80ms）→ 眼球与 2.5D 瞳距偏移（+150ms）→ 头颈偏转（+250ms，平滑阻尼）→ 若专注度极高且目标持续存在，骨盆/身体跟随转身（+600ms）**。慢眨眼（Slow Blink）只在低威胁高愉悦且视线稳定时触发。
- **情绪信号一致性单源化（Signal Consistency）**：
  - 把 `_update_head_and_torso_pose` 里覆盖性的 `h_rot` 常量改为“姿态基础值 + 情绪调制增量”：例如害怕时 `ear_mood` 飞机耳强制上限、尾巴低夹、躯干压低 `crouch_depth` 联动瞳孔散大；愉悦呼噜时喉部/胸腔呼吸幅度增加、胡须外展下垂、眼角微弯（Duchenne 眯眼）。
  - 增加低成本高回报的拟真微反馈：前爪承重时肉垫椭圆微压扁（`scale.x *= 1+0.12*load`）、甩头/伸懒腰后双耳回弹振荡（欠阻尼弹簧 `ζ≈0.35`）、胡须随头部角速度惯性滞后甩动、落地缓冲时腹部赘肉（原始袋）次级抖动。

---

## 2. 目标运行时数据流（单向、无环、唯一出口）

```text
GameManager (_physics_process, 60Hz 固定步长)
  ├─ 物理与位移求解 (CatPhysicsSolver) -> prev_x/y, x/y, vx/vy, surface/wall contacts
  └─ CatBehaviorController (驱力 + 情境门控 + Utility 仲裁)
        └─ 输出 ActiveBehavior { state_id, phase, phase_time, duration, locomotion_policy, stimulus }

CatRig2D / CatCharacterEngine (每渲染帧 _process，dt 插值)
  1. CatBehaviorAnimator  : 根据 Behavior + phase 产出当前层 RigPose（目标姿态层）
  2. CatAttentionController: 产出 head_yaw/pitch 偏置、耳预转、瞳孔目标
  3. CatPoseMixer         : 混合上一姿态快照与目标 RigPose（含 body_yaw 连续插值、lifelong enter/exit）
  4. CatGaitController    : 仅在 locomoting 时推进距离相位 -> 4 个落点轨迹（Swing/Stance）
  5. CatFootPlacement     : 地面/墙面世界锚点锁爪 -> 局部 foot_target
  6. CatSkeletonSolver    : 计算 Spine/Pelvis/Chest/Neck/Head 3D 骨骼变换 + 4 腿固定骨长 IK（Blend-after-Target, Solve-Once）
  7. CatViewProjector     : body_yaw (θ) 投影 -> 屏幕坐标、深度键 Z 排序、前后腿明暗、头部 2.5D 五官锚点
  8. CatSkinRenderer      : 所有网格（躯干截面蒙皮、四肢蒙皮管、头耳、尾巴 6 节、五官、配饰）只读上述骨骼与关节坐标绘制
  9. CatAffectLayer       : 呼吸/眨眼/耳抖/肉垫压扁/胡须惯性等纯视觉微细节叠加（不改骨长、不改 IK 目标）
```

核心约束：
- 步骤 6 是**唯一**计算关节位置的函数；步骤 8 的绘制**绝不自行生成骨骼坐标**（消灭 `_draw_*` 中的 `Vector2(...)` 字面量腿链）。
- `CatSkeletonRig` 的 `Bone2D` 节点作为骨骼变换的真实载体（同步写入 `Bone2D.transform` 供调试器、挂点配饰与测试读取），画面要么直接读取 `Bone2D.global_transform` 做蒙皮顶点变换，要么由同一个 `CatSkeletonSolver` 纯数据结构驱动（推荐后者：无 `to_global/to_local` 负缩放变换坑，性能好且确定性高）。

---

## 3. 验证体系升级：从“参数通过”到“画面成立”

现有 189 项测试保留（确保存档、经济、皮肤兼容不破），但必须新增**角色运动学与画面级验收门禁**，并把本次临时的逐帧接触表工具固化为 `tools/CatVisualAudit.gd`（可输出任意姿态序列的 PNG 接触表，纳入回归对比）。

| 类别 | 指标 | 验收阈值（自动化断言） |
|---|---|---|
| 可达域预算 | 站立静息、最大前跨、最大后蹬、最大抬爪 4 极限点的 IK 末端位置误差（画出的爪尖 vs 目标点） | `< 0.2px`，且静息肘/膝/跗角不处于 `[170°, 180°]` 死区 |
| 骨长守恒 | 任意行为（含过渡混合中、转身中、洗脸中、抓尾中）每帧四肢各段骨长误差 | `< 0.05px`（Blend-before-Solve 保证） |
| 真世界锁脚 | 支撑相**渲染出的肉垫底端世界坐标**与触地锚点的最大漂移 | `< 1.0px`（测像素输出，不测中间 target 变量） |
| 四腿可读性 | Walk / Trot / Gallop 各采样 16 个相位帧，任意两爪尖的水平屏幕间距分布 | 至少 3 个帧窗口同时可辨 4 个分离爪簇（爪尖聚类间距 `>= 6px`，无两两完全重合）；Gallop 每周期的 0 足腾空帧 `>= 2` |
| 步态一致性 | `state="run"` 与 `zoomies` 在各自真实限速（`142` / `215`）下 gait_mode 与身体 pitch/spine 是否同源匹配 | `run` 明确映射 Trot 或 Gallop 其一且全身一致，不再出现“Trot 腿 + Run 身” |
| 转身连续性 | 原地与行走转身全程逐帧检查 `facing_sign / body_yaw / 尾根世界偏移 / 头位置` | 无 `scale.x` 正负号翻转；相邻帧尾根屏幕位置跳变 `< 12px`；转身中段前后腿深度排序自动交换；walk 转身中支撑爪交替迈步 |
| 洗脸可见性 | `face_wash` 循环采样 100 帧，检查抬起侧爪尖在屏幕坐标系中是否被头多边形完全包含且位于下层 | 完全不可见的帧数占比 `< 15%`，抬爪期（非 lower_paw）可见率 `> 95%` |
| 生活动作完整度 | 每个行为 `state_timer` 初值与 `CatPoseController` 完成全周期所需时长一致；`sleep/loaf/stretch/groom/face_wash` 状态期间位移 `|Δx|` | 时长误差 `< 0.05s`；状态期间水平位移 `== 0`（approach 阶段独立状态名） |
| 爬墙世界锁爪 | 爬墙支撑相各爪尖的世界 Y 坐标漂移；身体上升一个爬升周期内四爪轮换次数 | 支撑相爪尖世界坐标漂移 `< 1.0px`；每周期 4 爪均完成 1 次上抓，无顺拐滑墙 |
| 抓尾巴命中 | 抓尾巴一个完整循环（≤6s）内爪尖与尾尖最小距离、身体累计 `body_yaw` 转角 | 最小距离 `< 4px`（真实抓到）；累计身体旋转角 `>= 90°`（非原地木桩） |
| 行为分布合理性 | 挂机模拟 2 小时桌面时间：统计单位小时内 `sit/loaf/lie` 总占比、姿势切换无意义跳变（<2s 内姿态簇来回切换）次数 | 姿态簇短周期乒乓切换 `<= 1 次/小时`；伸懒腰、洗脸、观察、走动均有稳定触发而非被 42s 冷却锁死 |

---

## 4. 分阶段实施路线图（小步可运行、可回退、画面可验）

> 原则：**先立“统一骨架与坐标系”主干，再挂动作和行为**。绝不在旧的 `_draw_*` 字面量分支上继续打补丁。

### Phase 1：统一 2.5D 骨骼坐标系 + IK 可达域修正 + 四腿可读（解决“体型、四肢、跑步两条腿”）
- 新建/重构 `CatBodyPlan`（并入 `CatAppearanceConfig`）：修正前后肢骨长与髋肩离地高度，通过 `_validate_reach_budget()`；消除 `CatSkeletonRig` 硬编码骨长。
- 建立三维骨骼局部坐标 `(x, y, z)` + `body_yaw` 投影器（`CatViewProjector`），4 个髋肩 socket 带真实侧向 `z` 间距（肩半宽 `~11px`、髋半宽 `~10px`），删除 `scale.x` 镜像需求。
- 重写 `CatIKController` 前肢末端到达（腕部 2-bone IK + 刚性爪部向量，确保未越界时末端误差 `<0.01px`）；废弃 `promote_3pt_to_4pt` 假中点，全部统一为真实 4 节点链 `[root, joint1, joint2, paw]`。
- 统一 `walk/trot/gallop` 速度映射（修正 `run=142` 落入 Trot 而视觉跑 Gallop 的错配）与连续相位表；`CatRig2D` 的四肢绘制收敛为**唯一的骨骼链蒙皮绘制函数**（所有姿态都走它，不再 `match tp` 画字面量腿）。
- **验收**：骨长守恒、IK 目标误差 `<0.2px`、Walk/Trot/Gallop 接触表 4 腿清晰可辨、Gallop 有真实悬空伸展与弓背收拢。

### Phase 2：姿态层混合器 + 连续 `body_yaw` 转身 + 生活动作阶段重制（解决“转身纸片、过渡跳变、洗脸看不见”）
- 落地 `RigPose` 与 `CatPoseMixer`（Blend-before-Solve），收敛 `_torso_pose_for` 与 `_limb_blender` 的旧路径；躯干分节蒙皮替代单块多边形硬缩放，统一绕脊柱中心俯仰。
- 基于 `body_yaw` 连续角与支撑脚世界极坐标绕心旋转实现转身，删除 `CatTurnController` 中点 `facing_sign` 翻转。
- 重制 `WashFace`（前臂层叠高于头/头主动凑近外轮廓弧线、同侧多轮再换边）、`Stretch`（时长同源 4.2s）、`BellyUp`（脊柱滚转角 roll 驱动）、`Sleep`（侧躺→蜷团）。
- **验收**：转身全程无跳变接触表；洗脸爪可见率 `>95%`；过渡期间骨长误差 `<0.05px`；单帧关节角跳变在物理平滑范围内。

### Phase 3：驱力-情境双层行为系统 + 位移策略解耦 + 注意力系统（解决“不知道什么时候躺/伸/舔/观察”）
- 新增 `CatDriveSystem`（分钟级 drowsiness/boredom/groom_urge/social_urge）与姿态簇停留惯性；改造 `CatBehaviorController.choose_next_behavior`（门控 + `T=3.0` Softmax + 分类冷却 + 行为链队列）。
- 执行 `locomotion_policy`（`STATIONARY / APPROACH_THEN_ACT / MOVING`），行为名不再被 `dist_x` 抢占改写；`stretch` 等时长由动作编排器给出。
- 落地 `CatAttentionController` 与 `observe_*` 观察行为族（循声链：耳→眼→头→身）。
- **验收**：2 小时仿真行为分布合理、无姿态乒乓、stretch/face_wash 完整播完、观察行为与真实桌面刺激（光标快速移动/打字/声音事件）触发关联正确。

### Phase 4：爬墙世界锁爪与背 3/4 视角 + Mantle 翻越 + 抓尾巴绕圈重制（解决“爬墙纸片、抓尾机械”）
- `WallSurface` 接口 + 爬墙背 3/4 姿态 + 世界坐标锁爪对角爬升（身体由支撑腿拉升），贴墙偏移由胸厚计算；实现四段 `MantleVault` 上窗台过渡。
- 抓尾巴改为后肢 pivot 绕圈 + 尾巴主动逃逸闪避 + 爪追真尾尖 + catch 爪锁尾尖（非尾拽向爪）+ 甩头/舔尾收尾。
- **验收**：爬墙支撑爪世界漂移 `<1px`；Mantle 过渡连续；抓尾循环内成功抓到尾尖且身体有真实转身角。

### Phase 5：拟真微细节打磨 + 可视化验收工具固化
- 肉垫承重压扁、耳抖欠阻尼回弹、胡须惯性、腹部原始袋次级抖动、信号一致性联调（情绪单源调制身体张力量）。
- 将接触表渲染器放入 `tools/`，支持一键生成 13 皮肤 × 核心动作接触表与骨骼/锚点叠加调试图；把第 3 节的运动学与画面级指标写入 `game/tests/run_tests.gd` 回归门禁。
- 全量跑通原 189 项 + 新增验收测试，实测 macOS 打包、Dock 贴合与 120Hz 渲染性能（目标单猫角色更新 `<0.35ms/frame`）。

---

## 5. 关键取舍说明（给决策者）

1. **是否引入手绘多视角切片 PNG？**
   当前 13 套 `.ocskin` 皮肤与捏猫工坊全部依赖程序化毛色 Shader（`cat_coat.gdshader`）和参数化轮廓。本次问题的根因**不是缺 PNG**（截图证明现有矢量皮肤在正确骨骼驱动下可以很好看，问题出在“硬直棍腿、坐标系分裂、假骨骼”）。建议坚持 **“统一 2.5D 三维骨骼 + 分部件参数化蒙皮网格 + 保留 `.ocskin` Shader”** 路线，用极低的资源成本换取全体型、全动作自由组合。未来若要为特定皮肤做精品立绘，只需在 `CatSkinRenderer` 的部件槽位替换贴图，不动骨骼与行为层。
2. **是否保留 `Skeleton2D / Bone2D / AnimationTree`？**
   保留 `Skeleton2D + Bone2D` 作为运行时骨骼载体与调试树（能开 Godot 远程场景树查看骨骼），但由统一求解器写入变换；**废弃当前 0 轨道空转的 `AnimationTree`**（或明确只用于未来真实关键帧资源），避免“状态机看起来在跑其实在空转”的假象。

---

## 6. 实施记录（2026-12-23，已落地并实测）

### 模块 1：猫咪体型与外观系统
- 修复三维 Catmull-Rom 插值 `_catmull_rom_3` 三次项系数符号错误（曾导致曲线穿插、躯干只剩描边黑线）。
- 躯干轮廓由上下链 `tops/bots` 参数化改为**以屏幕脊柱为中心的 44 向径向星形包络**（对 11 个截面椭圆做射线求交并循环平滑），从几何上保证不自交；额外加入垂直于屏幕脊柱切线的截面最小支撑半宽，根治正背面视与竖直爬墙时的躯干塌缩成细线/领结。
- 项圈多边形增加三角剖分有效性保护，消除背面/退化视角下的多边形绘制报错。

### 模块 2：四肢骨骼与真实运动系统
- 统一 3D 骨骼定义与精确骨长 IK，配合 `unproject_screen` 将目标点精确反投影回三维空间，四肢绘制收敛到单一出口 `_leg_nodes`（修复重影与多臂）。
- 实测多动作 3D 骨长误差最大约 `1.2e-5 px`（门禁 `<0.05px`）；修正左走时 `facing_sign` 写死为 `1.0` 的步态镜像错误。

### 模块 3：动作动画与过渡系统
- 转身改为连续三维 `yaw` 旋转（`scale.x` 恒为正，不再做平面图片翻转），正背面过渡时五官按视角自动隐藏，尾根运动连续（单帧跳变 `<10px`）。
- 洗脸抬爪渲染深度 `z=30` 高于头部 `z=20`，前爪稳定贴在脸颊前层并配合闭眼与头部微倾；`stretch` 完整播放前扑下压—弓背—后肢拉伸—收势四段，时长对齐 `4.2s`。
- 爬墙改为背 3/4 视角（后脑勺、无正面五官），缩短爬升步幅周期；翻越/跳跃前爪按真实朝向 `fdir` 向前上方够台沿。
- 抓尾巴采用 5 阶段编排与后肢 pivot 自转；修正原“尾链约束”只做单向投影的缺陷，在 `catch` 阶段加入双向往复 FABRIK 锁尖，前爪与尾尖交替投影求交点贴合。实测爪尾最小距离由 `14.53px` 降至 `0.20~0.29px`，单次自转约 `1993°`。

### 模块 4：自主行为与生活习惯系统
- 新建 `CatDriveSystem`：4 个慢驱力（困倦、无聊、理毛欲、社交欲）+ 驻留时长与姿态簇惯性乘子，接入 `UtilityAI` 候选权重。
- 新增安静端坐观察 `sit` 候选与坐姿/待机对附近光标的注意力转头（5–9s 节奏）；去除重复 `knead` 候选；以分类冷却替代一刀切 42s 冷却，睡眠与理毛马尔可夫链分布更自然。

### 模块 5：环境感知与物理交互系统
- 爬墙采用对角步态世界 Y 锁爪，支撑爪渲染世界坐标单帧漂移实测约 `3e-5 px`（门禁 `<1px`）。
- `queued_behavior` 位移与行为解耦：远处躺卧/睡觉/理毛等静止行为先正常 `walk` 到目标点附近再落座执行；原地行为 `target_x` 钉死在当前位置。
- 修复 `apply_cat_separation` 会直接平移睡猫/静止猫的问题：原地静止姿态作为空间锚点，只推开活动猫。

### 模块 6：表情、反馈与拟真细节系统
- 情绪单源驱动瞳孔缩放（含环境亮度/晒太阳竖瞳与圆瞳切换）、耳部姿态与身体张力；背 3/4 视角不绘制正面五官，舔毛/洗脸切换闭眼满足表情与舌头条。

### 验证结果
- 全量自动化测试：`199 passed, 0 failed`（原 189 项全部保留 + 新增 10 条 `Engine Gate 1~10` 硬门禁，覆盖 3D 骨长、躯干不自交与面积、三维转身、洗脸层级、爬墙锁爪、抓尾贴合、翻越朝向、原地零漂移、先走后睡、时长与驱力演进）。
- 行为仿真（20 分钟）：原地四姿态最大滑移 `0.0000px`，单次涌现 26–27 种行为，爬窗链多次完整闭环。
- 实拍验收接触表：`tools/render_cat_audit.tscn` 一键生成 6 张表（步态、三维转身、洗脸理毛、生活动作、爬墙抓尾、13 皮肤矩阵），输出于 `build/visual_audit/v8_01`～`v8_06`。
