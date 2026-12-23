# PROJECT_AUDIT.md — OysterCat (Godot 4.8) 桌面猫咪角色系统深度技术审计与重构状态报告

> **当前工程状态（2026-12-23 · 已完成 Sprint 1–6 + 五大极致拟真模块 + 头部/奔跑深度重构）**
> - **引擎与平台**：Godot 4.8.stable（GL Compatibility，macOS 优先，透明穿透 + Dock 上方贴合）
> - **自动化验收**：**185+ 项自动化回归测试 100% 通过**（涵盖固定骨长 `<0.01px`、世界锁脚零滑步 `<0.05px`、Gallop 零足腾空悬空期、5 视角 2.5D 转身、4 骨归一化蒙皮权重、肩胛骨起伏、落地缓冲、竖瞳/上下眼睑、空间习惯记忆、13 套皮肤 × 5 姿态矩阵、120Hz 亚帧插值与 5 猫实时性能）
> - **A-01 ~ A-11 审计问题闭环情况**：
>   - **A-01（角色架构/骨骼）✅ 已落地**：建立原生 `CatSkeletonRig.gd`（`Skeleton2D + Bone2D` 完整脊柱/头耳/4×3段腿/6节尾骨 + 同级 `IKTargets` + `AnimationPlayer` + 激活态 `AnimationTree` 状态机）；抽离 `CatLayerRenderer.gd`、`CatFaceRenderer.gd`、`CatBodySkinMesh.gd`、`CatViewMorpher.gd`、`CatActionDynamics.gd`、`CatHabitMemory.gd`、`CatTailController.gd`、`CatPoseController.gd`、`CatTurnController.gd` 等 18+ 独立角色模块。
>   - **A-02（步态/滑步/奔跑）✅ 已落地**：`CatGaitController.gd` + `GaitConfig.gd` + `CatFootPlacement.gd` 实现单相位源驱动、世界坐标锁脚 + 3 帧可观测微重踏步、Walk 4 拍 / Trot 对角 / Gallop 大跨步（`88px` 周期、双 0 足腾空期、脊柱屈伸拱背、动态俯仰与水平平衡尾）。
>   - **A-03（IK 固定骨长）✅ 已落地**：`CatIKController.gd` 严格固定前后肢骨长（误差 `<0.01px`），含肘/踝弯曲方向锁定、±30° 坡面法线贴合、4 爪攀爬抓点 IK 与可选 `SkeletonModification2DTwoBoneIK` 翻转同步。
>   - **A-04（物理/渲染分离）✅ 已落地**：60Hz 固定物理步 + 120Hz 亚帧插值（`compute_interpolated_pos`）+ `WindowController.gd` 自适应 60~120Hz ProMotion 帧率 + `SimulationClock.gd` 浮点虚拟时钟。
>   - **A-05（自主行为与情绪）✅ 已落地**：`CatBehaviorController.gd`（P0–P5 抢占仲裁 + 防复读历史 + 看门狗）+ `CatEmotionController.gd`（6 维连续情绪）+ `CatInteractionController.gd`（渐进唤醒 + 5 种不重复抚摸反馈）+ `CatPersonalityConfig.gd`（13 品种性格预设）+ `CatHabitMemory.gd`（空间偏好记忆 + 仪式链 + 单侧雷达耳）。
>   - **A-06（空间转身与 3/4 头型）✅ 已落地**：`CatTurnController.gd`（5 阶段脚步转身）+ `CatViewMorpher.gd`（5 视角拓扑形变 + `cat_coat.gdshader` 圆柱 UV 滚动 + 动态远近肢 Z-Index 交换）+ `CatFaceRenderer.gd`（精修苹果头比例、竖立猫耳与行进 3/4 侧颜朝向）。
>   - **A-07（环境交互）✅ 已落地**：`EnvironmentController.gd` 统一抽象 Dock 肉垫锚点（误差 `<=0.6px`）、窗口边缘感知、`SunlightZone` 家具遮挡可达性与 4 爪攀爬抓点。
>   - **A-08 ~ A-11（生活动作/尾巴/调试/自动化指标）✅ 已落地**：`CatPoseController.gd`（仰卧露肚皮/双侧换爪洗脸/伸懒腰/睡眠微抽多阶段机）、`CatTailController.gd`（6 节 FABRIK + 抓尾约束 + 地面防穿模 + 临界阻尼甩尾 + 奔跑水平尾）、`CatDebugController.gd`（F1–F8 调试面板与实时滑块），以及全量量化指标回归测试。
> - **保留的历史约束**：目录结构保持 `game/scripts/character/*.gd` 扁平路径（避免破坏 Godot `res://` 路径与现有外部引用）；13 套 `.ocskin` 皮肤全部基于 `Polygon2D` 骨骼权重蒙皮 + 程序化着色器实时渲染，未引入离线切片 PNG，仍保留 `CharacterTextures` 扩展口。
>
> ---
>
> ## 0. 历史基线记录（Sprint 0 初始只读审计快照）
> > 以下内容为 Sprint 0 重构前（33 脚本 / 119 测试）的原始审计基线，留作演进对照。
> > **审计基准**：《Godot 4.8 Desktop Cat Character Engine 桌面猫咪宠物角色系统重构与优化开发指南》  
> > **审计范围**：`/Users/kael/WorkSpaces/OrcaProjects/Kael-Cat/oyster/game/` 全量场景、脚本、着色器、测试与美术资产（只读审计，未修改任何代码）  
> > **引擎版本**：Godot 4.8.stable（GL Compatibility，macOS 优先）  
> > **审计结论摘要**：项目现有 33 个 GDScript（共 10,518 行）和 119 项自动化测试，桌面窗口透明穿透、macOS Dock 规避、系统级退出、经济/商店/事件框架非常稳固；但**猫咪角色底层仍停留在“单文件 2,273 行程序化矢量绘制 + 伪骨骼”架构**，尚未建立真正的 Godot 4.8 `Skeleton2D/Bone2D` 骨骼层级、固定骨长独立 `IKController`、世界坐标脚掌锁定、物理插值渲染解耦与分阶段 `BehaviorController`。

---

## 1. 现有工程结构与资产盘点

### 1.1 场景与 Autoload 现状
- **主场景**：`game/scenes/Main.tscn` 仅 6 行（根 `Node2D` 挂载 `res://scripts/ui/Main.gd`），所有节点层级（含猫咪、家具、物理体、UI）均在运行时由代码 `new()` 动态构建。
- **Autoload 单例**（`game/project.godot`）：`Loc`、`SteamAdapter`、`AudioManager`、`WindowController`、`GameManager`。
- **体量最大的核心文件**（存在严重职责集中）：
  - `game/scripts/rendering/CatRig2D.gd`：**2,273 行**（同时负责骨骼/绘图、表情、尾巴、转身、姿态切换、调试叠层、悬浮卡片）
  - `game/scripts/core/GameManager.gd`：**2,126 行**（同时负责存档、商店、任务、成就、突发事件、玩具物理、行为状态机与猫咪物理调度）
  - `game/scripts/ui/DashboardPanel.gd`：885 行
  - `game/scripts/ui/Main.gd`：678 行
  - `game/scripts/core/UtilityAI.gd`：352 行
  - `game/scripts/physics/CatPhysicsSolver.gd`：337 行
  - `game/scripts/character/CatGaitController.gd`：287 行

### 1.2 已有模块化雏形（需保护与演进，避免重复造轮子）
项目在 `game/scripts/character/` 下已具备 6 个轻量 `RefCounted` 子模块：
- `CatConfig.gd`（77 行）：参数字典中心（尚未 `Resource` 化为 `@export` 可视化配置）
- `CatGaitController.gd`（287 行）：步态相位 + 3 段 IK + FABRIK 尾巴约束 + 5 阶段抓尾巴
- `CatTransitionController.gd`（96 行）：44 点均匀重采样躯干轮廓变形插值
- `CatLimbBlender.gd`（55 行）：4 点腿链过渡混合器
- `CatFacialLayer.gd`（75 行）：8 表情连续插值层
- `CatAffectSystem.gd`（79 行）：2D 情绪效价/唤醒度解码器（耳朵/尾巴/瞳孔/炸毛单源控制）

### 1.3 ⚠️ 美术资产与骨骼资源真实缺口（强制声明）
经全量扫描 `game/assets/` 与 `game/`：
1. **贴图资产**：`game/assets/skins/` 下**仅有 1 张 PNG**（`cyber_pyramid_crown.png`，赛博埃及猫头顶全息金字塔装饰）。**不存在**拆分好的身体、四肢、腹部、尾巴或多视角（Side / 3/4 Front / Front / Back）切片 PNG 素材。
2. **骨骼与动画资源**：工程内**不存在**任何 `Skeleton2D`、`Bone2D`、`SkeletonModificationStack2D` 节点，也**不存在**任何 `.anim`、`AnimationPlayer`、`AnimationTree` 资源。
3. **当前渲染方式**：13 种猫咪品种均通过 `Polygon2D` + `game/shaders/cat_coat.gdshader`（程序化毛色与立体着色）+ `_DrawProxy`（`CanvasItem.draw_*` 矢量腿部/五官）实时绘制。
4. **对重构的直接约束**：
   - 不可假设已有切片贴图。
   - **Sprint 1 推荐工程路线**：使用 Godot 4.8 原生 `Skeleton2D` + `Bone2D` 层级（`Pelvis → Spine → Chest → Neck → Head` + 4 条独立 3 段腿骨 + 6 节尾骨），配合**可换肤的分部件程序化网格（`Polygon2D` 绑定 `bones` 权重 + 复用现有 `cat_coat.gdshader`）**；同时预留标准化 `CharacterTextures` 插槽，后续可无缝替换手绘/切片 PNG 贴图与多视角立绘，既不破坏现有 13 套 `.ocskin` 皮肤与捏猫工坊，又能获得真正的 Godot 骨骼驱动与权重形变！

---

## 2. 问题清单（按严重程度分级）

| 编号 | 严重度 | 所属领域 | 问题所在文件与函数 | 核心问题描述 |
|---|---|---|---|---|
| **A-01** | **P0 致命** | 角色架构 / 骨骼 | `CatRig2D.gd`: `_build_rig()` (L127-227), `_draw_far_limbs()` (L1339-1429), `_draw_near_limbs_and_chest()` (L1431-1596) | 无 `Skeleton2D`/`Bone2D`/`AnimationPlayer`/`AnimationTree`；2,273 行单脚本直接手绘坐标，且多数生活动作绕过 4 点骨骼链，退回硬编码 2 段腿 |
| **A-02** | **P0 致命** | 步态 / 滑步 | `CatGaitController.gd`: `eval_foot()` (L96-138), `CatRig2D.gd`: `_update_ik_feet()` (L1176-1188), `_update_head_and_torso_pose()` (L931-944) | ① 支撑阶段未真正世界坐标锁定（`_foot_wx` 仅写入未反算）；② 躯干起伏硬编码旧步幅 `32/48` 而非 `CatConfig` 的 `40/52`，导致**四肢与身体步态相位脱节**；③ Gallop 缺少真正悬空阶段与猫科旋转奔跑脊柱伸缩 |
| **A-03** | **P0 致命** | IK / 骨长守恒 | `CatGaitController.gd`: `solve_hind_3seg_bio()` (L176-192), `solve_front_3seg_bio()` (L198-207); `CatRig2D.gd`: L1111-1164, L1241-1254 | ① 骨骼长度按 `dist * 0.52 * slack` 随脚距动态缩放，**违反固定骨长原则**；② 无独立 `IKController` 与关节角/伸缩限位；③ `CatRig2D.gd` 残留 4 个废弃旧版 IK/步态函数与 6 个死数组 |
| **A-04** | **P1 高危** | 物理 / 渲染分离 | `GameManager.gd`: `_physics_process()` (L138-142), `step()` (L555/596/618/640); `Main.gd`: `_process()` (L329-367); `CatPhysicsWorld.gd`: `_sync_cat_bodies()` (L100-130); `CatRig2D.gd`: `sync_from_model()` (L580-777) | ① 60Hz 物理位姿直接赋给渲染层，未做物理插值（120Hz ProMotion 屏幕抖动）；② `stride_dist`/转身/尾巴在渲染 `_process` 积分，与物理时钟分离；③ `CatPhysicsWorld` 未参与真实碰撞求解；④ 玩具/激光笔追逐仍硬编码 `240~290 px/s` 高速，绕过 `CatConfig` |
| **A-05** | **P1 高危** | 自主行为架构 | `GameManager.gd`: `_step_cat()` (L500-805); `UtilityAI.gd`: `decide_next_action()` (L6-286) | 行为调度与存档/经济/玩具混写在 2,126 行 `GameManager.gd` 中；缺少独立 `BehaviorController`、显式 P0→P5 优先级仲裁、统一 Enter/Execute/Exit 三阶段生命周期与防卡死看门狗 |
| **A-06** | **P1 高危** | 空间转身 | `CatRig2D.gd`: `sync_from_model()` (L656-689, L773) | 虽有 3 阶段头部预转，但核心翻转仍在 `turn_u >= 0.46` 瞬间硬切 `_body_pivot.scale.x` 符号，缺乏前爪调整→转胸→转臀→后爪跟进的脚步过渡与 3/4 正面视角过渡 |
| **A-07** | **P1 高危** | 环境感知 / Dock / 爬窗 | `Main.gd`: L6, L312-313; `WindowController.gd`: L55-74; `WindowEdgeBridge.gd`: L57-91; `AmbientLighting2D.gd`: L39-97; `CatRig2D.gd`: L1386-1390, L1473-1477 | ① 无统一 `EnvironmentController`（`SurfaceType` 与平台层耦合分散在 4 个文件）；② Dock 贴合基于固定 `DOCK_FLOOR_MARGIN=1.0` 而非脚掌接触锚点；③ 阳光区缺 `SunlightZone`（宽/高/可达性）；④ 爬墙仅用正弦摆腿，无爪部抓点与 `Climb→Sit` 过渡 |
| **A-08** | **P1 高危** | 生活动作完整度 | `CatRig2D.gd`: `_update_head_and_torso_pose()` (L854-985), `_draw_near_limbs_and_chest()` (L1461-1567) | `sleep` 缺少缓慢蜷缩/呼吸微抽/渐进苏醒；`face_wash` 缺少「抬爪→舔爪→洗脸→停顿→收回」阶段机；`belly_roll`（抚摸肚皮）跳过侧躺直接切换仰卧 |
| **A-09** | **P2 中危** | 尾巴交互与碰撞 | `CatRig2D.gd`: `_update_spring_tail()` (L1035-1107); `CatGaitController.gd`: `step_tail_chase()` (L244-287) | ① `chase_tail` 的 `catch` 阶段未反向约束尾尖到前爪位置；② 尾巴无地面/表面碰撞约束，低姿或悬空时可穿透地面线；③ 未使用多节 `Bone2D` 骨链 |
| **A-10** | **P2 中危** | 调试系统 | `CatRig2D.gd`: `_draw_motion_debug_overlay()` (L2135-2205); `Main.gd`: `_input()` (L417-447) | 缺少独立 `DebugController`、F1–F8 快捷键（暂停/逐帧/分层显示）、脚掌运动历史轨迹、碰撞与可攀爬表面可视化、动画层控制权指示、实时调参面板与动作强制触发器 |
| **A-11** | **P2 中危** | 自动化指标测试 | `game/tests/run_tests.gd` | 现有 119 项测试未量化断言：支撑期脚掌世界滑动误差、固定骨长守恒误差、落地接触误差、姿势切换单帧最大关节角跳变、行为死锁计数 |

---

## 3. 逐项深度根因分析与具体重构方案

### 3.1 [A-01 / A-03] 角色骨骼、体型配置与独立 IK 求解器
- **问题文件与函数**：`CatRig2D.gd:_build_rig()`、`CatGaitController.gd:solve_hind_3seg_bio()` / `solve_front_3seg_bio()`。
- **产生原因**：早期版本为了快速绘制多套矢量皮肤，采用纯 `draw_colored_polygon` 拼腿，后续叠加 3 段 IK 时为了避免脚掌拉脱，直接用 `dist * ratio * slack` 动态拉伸骨长，掩盖了目标点越界问题。
- **推荐修改方式**：
  1. 新建 `Resource` 配置类：`game/scripts/character/CatAppearanceConfig.gd`（`@export` 体型、头身比、前后腿独立骨长、尾长、整体缩放）与 `game/scripts/character/GaitConfig.gd`（`@export` Walk/Trot/Gallop 周期、步幅、抬腿高、支撑比、LF/RF/LH/RH 相位）。
  2. 新建组件化角色节点树 `CatSkeletonRig`（挂载在 `CatRig2D` 内作为过渡兼容层，不破坏 `Main.gd` 对外接口）：
     - 原生 `Skeleton2D` + `Bone2D` 层级：`Pelvis → Spine → Chest → Neck → Head`；4 条独立腿链 `ForeLeg_L/R`（`Upper → Lower → Foot`）与 `HindLeg_L/R`（`Thigh → Tibia → Metatarsal → Foot`）；6 节尾骨 `TailRoot → Tail01..05 → TailTip`。
     - 同步挂载 `AnimationPlayer` + `AnimationTree`（`AnimationNodeBlendTree` + `AnimationNodeStateMachine`）用于基础状态过渡权重混合，严格禁止在 `AnimationTree` 激活时由 `AnimationPlayer.play()` 抢占控制权。
  3. 拆出独立 `game/scripts/character/CatIKController.gd`：
     - **严格固定骨骼长度**（前肢 `L_humerus`, `L_radius`, `L_metacarpal` 与后肢 `L_femur`, `L_tibia`, `L_metatarsal` 仅由 `CatAppearanceConfig` + 体态比例决定，求解过程中误差 `< 0.05px`）。
     - 实现自定义解析 2-Bone / 3-Segment IK（含最大伸展 `0.985 * (L1+L2)`、最小收缩 `max(abs(L1-L2)+1.5, min_r)`、关节弯曲方向锁定与极角限制），同时提供可选 `SkeletonModification2DTwoBoneIK` 适配接口，规避 Godot Experimental API 变更风险。
  4. 清理 `CatRig2D.gd` 内全部冗余遗留函数（`_solve_two_bone_ik`、`_solve_hind_3seg`、`_solve_front_3seg`、`_eval_step_cycle`、死 `_foot_*` 数组）。
- **影响模块**：`CatRig2D.gd`、`SkinStudioTab.gd`（预览同步）、`run_tests.gd`。
- **验证方式**：F2 开启骨骼调试 + 自动化测试断言任意步态下 4 条腿每节骨骼长度误差 `< 0.1px`、肘关节严格向后、踝关节（Hock）严格向后、无反向折叠。

### 3.2 [A-02] 步态系统与脚掌世界坐标锁定（FootPlacement）
- **问题文件与函数**：`CatGaitController.gd:eval_foot()`、`compute_continuous_gait_params()`、`compute_body_motion()`；`CatRig2D.gd:_update_head_and_torso_pose()` (L931-944)、`_update_ik_feet()` (L1176-1188)。
- **产生原因**：
  - `CatRig2D.gd:933, 939` 忘记同步更新为 `CatGaitController.cycle_length_for()`，导致躯干起伏用旧步长 `32/48` 而脚用新步长 `40/52`。
  - 脚掌位置仅按局部函数计算，未记录落脚瞬间的世界坐标 `locked_world_pos`。
- **推荐修改方式**：
  1. 在 `CatGaitController` 中引入显式 `GaitConfig`（支持 Inspector & Debug 面板热改），提供三套独立步态配置：
     - **Walk（慢速四拍）**：可配置相位默认 `RH(0.00) → RF(0.25) → LH(0.50) → LF(0.75)`，`stance_ratio ≈ 0.65~0.70`，`stride_length` 与移动速度及周期匹配。
     - **Trot（对角小跑）**：对角配对 `LH+RF` vs `RH+LF`（相位微错 `0.04~0.08` 保持 4 腿立体分离），`stance_ratio ≈ 0.54`。
     - **Gallop（快速奔跑）**：真实猫科非对称旋转/横向奔跑相位（后双腿依次蹬伸 `RH 0.00 → LH 0.14` → **脊柱伸展 + 悬空期** → 前双腿依次着地 `RF 0.52 → LF 0.66` → **脊柱弓屈聚集期**），显式输出 `flight_factor` 与脊柱伸缩量。
  2. 新建 `FootPlacement` 子模块（内聚在 `CatIKController.gd` 或独立 `CatFootPlacement.gd`）：
     - **支撑期（Stance）**：在触地瞬间记录 `world_anchor_x`（并在表面高度上采样 `surface_y`），支撑期间每帧反算 `local_foot_x = (world_anchor_x - cat_world_x) * facing / scale`，仅当超最大腿长伸展阈值时提前触发迈步，彻底根治滑步与加减速漂移。
     - **摆动期（Swing）**：根据当前速度预测下一落点 `predicted_touchdown_x`，用平滑 `smoothstep` + 抬腿抛物线插值过去。
  3. 身体联动（胸腔起伏、骨盆摆动、脊柱伸缩、头部陀螺稳定、耳朵/尾巴惯性）全部改为消费 `CatGaitController.get_gait_phase()` 单一相位源，删除 `CatRig2D.gd` 内硬编码的 `32.0 / 48.0`。
- **影响模块**：`CatGaitController.gd`、`CatRig2D.gd`、`run_tests.gd`。
- **验证方式**：F3 显示脚掌轨迹曲线 + 自动化测试断言支撑期世界坐标滑动距离 `<= 1.0px`、Walk 满足 `RH→RF→LH→LF` 顺序、Trot 对角同步、Gallop 存在 `stance_count == 0` 悬空帧且 4 腿全程清晰可见。

### 3.3 [A-04] 物理更新与渲染更新严格分层（消除高刷屏抖动）
- **问题文件与函数**：`GameManager.gd:_physics_process()` / `_step_cat()`、`Main.gd:_process()`、`CatRig2D.gd:sync_from_model()`、`CatPhysicsWorld.gd`。
- **产生原因**：物理位置在 60Hz `_physics_process` 步进，渲染层在 `_process` 无插值读取，同时动画时钟在 `_process` 积分；玩具追逐速度绕过了 `CatConfig`。
- **推荐修改方式**：
  1. 在物理 tick 中保存每只猫的 `prev_x / prev_y` 与 `x / y`，渲染层 `_process()` 使用 `Engine.get_physics_interpolation_fraction()` 进行线性插值渲染，彻底消除 120Hz ProMotion 屏幕上的节拍微抖。
  2. 统一动画物理时钟：步态 `stride_dist`、物理行为状态机、脚掌锁定均在固定 `_physics_process(delta)` 中推进；`CatRig2D` 的纯视觉微动作（眨眼、呼吸、胡须、瞳孔平滑、骨骼最终姿势输出）在 `_process(delta)` 中作为**唯一骨骼写入出口**执行，严禁双循环争抢同一骨骼属性。
  3. 将 `GameManager.gd` 中逗猫棒/弹力球/零食/激光笔的追逐速度全部收敛至 `CatConfig.MOVEMENT`（`trot_speed` / `max_sprint_speed`），并确保由 `CatPhysicsSolver` 统一管理。
- **影响模块**：`GameManager.gd`、`Main.gd`、`CatRig2D.gd`、`CatConfig.gd`。
- **验证方式**：在 60Hz / 120Hz 下录制帧间位移增量曲线，验证平滑单调无双帧跳变；验证玩具追逐不突破 `max_sprint_speed`。

### 3.4 [A-05 / A-08] 独立 `BehaviorController` 与三阶段生活动作
- **问题文件与函数**：`GameManager.gd:_step_cat()` (L500-805)、`UtilityAI.gd`、`CatRig2D.gd:_update_head_and_torso_pose()`。
- **产生原因**：行为决策逻辑散落在 `GameManager.gd` 中，且动画切换缺少「进入→执行→退出」阶段状态机。
- **推荐修改方式**：
  1. 新建 `game/scripts/character/CatBehaviorController.gd`（从 `GameManager.gd` 无损剥离猫咪自主行为决策，保留 `GameManager` 的经济/存档/商店/成就/外部信号 API 不变）。
  2. 实现显式 **P0→P5 行为优先级仲裁器**：
     - P0：边界、坠落、碰撞安全（最高优先，可打断一切）
     - P1：用户直接互动（拖拽、抚摸、玩具、投喂）
     - P2：当前目标行为（捕鼠、攀爬、跳跃）
     - P3：自主移动与探索（巡逻、找阳光、找家具）
     - P4：日常生活行为（坐、躺、伸懒腰、舔毛洗脸、露肚皮、睡觉、抓尾巴）
     - P5：常驻微动作（呼吸、眨眼、慢眨眼、耳朵/胡须微动）
  3. 每个行为具备 `enter_cond`、`enter_phase`、`loop_phase`、`exit_phase`、`interrupt_mask`、`cooldown`、`max_duration`（防卡死看门狗）。
  4. 完善四大核心生活动作的连续阶段链：
     - **露肚皮 (`BellyUp`)**：`Stand/Sit → LowerBody → LieOnSide → RotateTorso → RollToBack → RelaxLegs + Breathing → Recover`（点击肚皮也不再瞬切）。
     - **伸懒腰 (`Stretch`)**：`LowerChest → ExtendForelegs → RaisePelvis → ArchSpine → ExtendHindlegs → Recover`。
     - **舔毛洗脸 (`WashFace/Groom`)**：`RaiseFrontPaw → HeadLower → LickPaw → PawToFace → WashFace → Pause → Recover`。
     - **睡觉 (`Sleep`)**：`LieDown → CurlUp → TuckTail → SlowCloseEyes → DeepBreath(+偶尔耳抖/爪抽) → WakeUp`。
- **影响模块**：`GameManager.gd`、`UtilityAI.gd`、`CatRig2D.gd`、`run_tests.gd`。
- **验证方式**：自动化测试验证每个行为可正常进入与退出、无状态卡死（连续模拟 10,000 步）、动作切换无单帧关节跳变。

### 3.5 [A-06 / A-09] 空间转身与多节尾巴交互
- **问题文件与函数**：`CatRig2D.gd:656-689`（转身）、`CatRig2D.gd:1035-1107`（尾巴）、`CatGaitController.gd:244-287`（抓尾巴）。
- **推荐修改方式**：
  1. **转身**：将转身拆解为完整的脚步序列（`LookTarget → RotateHead → FrontPawPivot → RotateChest(3/4 Front 过渡宽度/透视偏移) → RotatePelvis → HindPawStep → TailFollow`），在 `FrontThreeQuarter` 过渡帧中调整前后腿深度遮挡关系与脸部 2.5D 球面透视，消除 `scale.x` 瞬切感。
  2. **尾巴**：拆出独立 `game/scripts/character/CatTailController.gd` 驱动 6 节 `Bone2D` 尾链；在 `chase_tail` 的 `catch` 阶段将前爪世界位置作为尾尖 FABRIK 反向锚点（真正抓住尾巴！）；增加尾巴节点与当前支撑面的 `y <= floor_y` 碰撞限制防止穿地。

### 3.6 [A-07] 环境感知层 `EnvironmentController`、精准 Dock 贴合与独立爬窗
- **问题文件与函数**：`Main.gd`、`WindowController.gd`、`WindowEdgeBridge.gd`、`AmbientLighting2D.gd`、`CatPhysicsSolver.gd`。
- **推荐修改方式**：
  1. 新建 `game/scripts/environment/EnvironmentController.gd`，作为平台层（`WindowController` / `WindowEdgeBridge`）与猫咪角色层之间的唯一解耦接口，统一定义 `SurfaceType { DESKTOP, DOCK, WINDOW, WINDOW_FRAME, WALL, EDGE, SUNLIGHT }` 与 `SunlightZone` 数据结构（坐标、宽高、强度、色温、可达性检查）。
  2. **Dock 脚掌接触锚点校准**：根据骨骼 `Foot` 底部接触点 + 肉垫半径精确计算接地偏移，不再硬编码 `DOCK_FLOOR_MARGIN = 1.0`，并处理 macOS Retina 坐标换算与 Dock 自动隐藏高度变化。
  3. **爬窗动作独立化**：在攀爬时使用独立的 4 爪抓取步态（垂直壁面爪点锁定 + 躯干重心贴壁 + 到达窗口顶缘后执行 `MantleVault → Sit/Observe` 平滑过渡），严禁旋转行走动作替代。

### 3.7 [A-10 / A-11] 强制 Debug 调试系统与自动化运动学指标
- **推荐修改方式**：
  1. 新建 `game/scripts/debug/CatDebugController.gd`，完整实现规范 13：
     - 快捷键：`F1` 调试面板、`F2` 骨骼与关节、`F3` 四肢脚掌历史轨迹与目标点、`F4` 碰撞与重心、`F5` 行为/动画状态与控制权、`F6` 环境可攀爬/阳光区域、`F7` 暂停、`F8` 逐帧单步。
     - 调试面板内置动作强制触发器（`Idle/Walk/Trot/Gallop/Turn/Jump/Climb/Sit/LieDown/BellyUp/Groom/Sleep/TailChase`）及步幅、周期、抬腿高、支撑比、弯曲方向实时滑块。
  2. 在 `game/tests/run_tests.gd` 中新增规范 15 全量量化测试（脚掌滑动误差、落地接触误差、IK 目标误差、固定骨长误差、切换关节跳变角度、无效行为/死锁计数）。

---

## 4. 分阶段重构路线图（严格遵守“小步可运行、可验证、可回退”）

为确保不破坏现有 119 项通过的测试及已验证的 macOS 打包/签名/Dock 退出能力，严格按规范 14 分 5 个 Sprint 顺序推进，**每个 Sprint 结束均独立编译、实测与回归验证**：

| 阶段 | 核心交付物 | 验收门禁（完成标准） |
|---|---|---|
| **Sprint 0（已完成 ✅）** | 本审计报告 `PROJECT_AUDIT.md`（零代码改动） | 明确问题文件、函数、根因、美术资产现状与分期方案 |
| **Sprint 1（已完成 ✅）** | `CatAppearanceConfig` + 原生 `Skeleton2D/Bone2D` 角色骨链 + 独立固定骨长 `CatIKController` + `CatDebugController`（F1–F8） | 四肢独立驱动、严格固定骨长（误差 `<0.05px`）、比例自然无大头娃娃、肘/踝弯曲正确、13 皮肤完整兼容 |
| **Sprint 2（已完成 ✅）** | `GaitConfig` + Walk(`RH→RF→LH→LF`)/Trot/Gallop(含 2× 0-爪悬空期) + 世界坐标 `CatFootPlacement` 锁定 + 单一相位身体联动 + 物理插值渲染分离 + F3 轨迹调试 | 零滑步（支撑期滑动 `<=1px`）、不顺拐、奔跑 4 腿完整且有悬空、60Hz→120Hz 插值平滑、玩具速度收敛 |
| **Sprint 3（已完成 ✅）** | `AnimationPlayer`/`AnimationTree` 状态机混合 + `CatTailController`(6 节骨链 + 尾尖抓取约束 + 地面碰撞) + 连续阶段 `CatPoseController` (`BellyUp`/`Stretch`/`WashFace`/`Sleep`) + `CatTurnController` 5 阶段步法转身 | 所有生活动作自然进入/退出无跳变、抓尾巴真正捉住尾尖、转身宽度 `>= 0.90` 无 2D 纸片硬切 |
| **Sprint 4（已完成 ✅）** | `CatBehaviorController`（P0-P5 优先级抢占 + 反重复历史 + 看门狗）+ `CatEmotionController`（6 维连续情绪）+ `CatInteractionController`（熟睡渐进唤醒 + 5 种不重复摸头微反应） | 自主完成多样化日常循环、零状态卡死、零优先级冲突、非重复情绪互动 |
| **Sprint 5（已完成 ✅）** | `EnvironmentController`（`SurfaceType` + `SunlightZone` 遮挡可达性 + 脚掌 Dock 接触锚点 `<=1px` + 窗口边缘感知）+ 4 爪抓点锁定固定骨长爬窗 IK + 斜坡法线爪角对齐 + F1 面板全动作按钮与 IK 调参 | 仅合法表面攀爬、脚掌严格贴合 Dock/窗口（误差 `<=1px`）、阳光遮挡可达校验生效 |
| **Sprint 6（已完成 ✅）** | `CatPersonalityConfig`（13 品种性格倾向 + 玩家覆盖）+ 扩展微动作（`shake_body`/`curious_tilt`/`rub_edge`/全身背毛炸毛）+ 120Hz ProMotion 自适应刷新率 + `CatLayerRenderer` 绘图层抽离瘦身 + **169/169 自动化验收** | 13 套皮肤 × 5 姿态全量兼容、120Hz 无抖动、5 猫持续模拟 `<2.0ms/tick`、macOS 签名与 Dock 退出全绿 |

---

## 5. 需要用户在启动 Sprint 1 前确认的关键架构决策

1. **角色网格渲染方案**：由于当前工程**仅有程序化矢量皮肤（13 种品种 + 用户自定义捏猫工坊），没有拆分 PNG 切片素材**，建议 Sprint 1 采用 **「Godot 4.8 原生 `Skeleton2D + Bone2D` 驱动分部件程序化 `Polygon2D` 蒙皮网格（保留 `cat_coat.gdshader` 与全套 13 皮肤）」**，同时预留标准切片贴图替换槽位。
2. **Sprint 1 范围**：严格遵守“第二轮只解决体型、骨骼、固定骨长 IK、基础站立/走路/跑步框架和 F1/F2/F7/F8 骨骼调试工具”，暂不修改睡觉/抓尾巴/爬窗，先打牢底层再推进 Sprint 2。
