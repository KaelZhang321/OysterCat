class_name CatSkeletonRig
extends Node2D

## Godot 4.8 Native Skeleton2D + Bone2D Anatomical Rig + Sibling IKTargets + AnimationTree Shell
## Strictly follows Godot 4.8 Desktop Cat Character Engine Spec Sections 2, 3.2, 5.1 & 6:
## - Skeleton2D holds the complete feline Bone2D hierarchy (Pelvis->Spine->Chest->Neck->Head+Ears, 4x 3-seg legs, 6-seg Tail)
## - IKTargets (Marker2D x 4) is strictly a SIBLING of Skeleton2D (ZERO circular transform dependency!)
## - AnimationPlayer + AnimationTree are cleanly attached (AnimationPlayer never plays directly while AnimationTree is active)
## - Single authoritative pose sync entry point: sync_pose(...)

var skeleton: Skeleton2D
var ik_targets_root: Node2D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree

# Core Spine & Head Bones
var bone_pelvis: Bone2D
var bone_spine: Bone2D
var bone_chest: Bone2D
var bone_neck: Bone2D
var bone_head: Bone2D
var bone_ear_l: Bone2D
var bone_ear_r: Bone2D

# 4 Independent Leg Bone Chains: [0:LH, 1:LF, 2:RH, 3:RF], each holding 4 Bone2Ds [root, j1, j2, paw]
var leg_bones: Array = [[], [], [], []]
var leg_targets: Array[Marker2D] = []

# 6-Segment Tail Bone Chain (7 Bone2Ds: TailRoot, Tail01..05, TailTip)
var tail_bones: Array[Bone2D] = []

# Live Kinematics Telemetry (for F1/F2 Debug & QA Tests)
var last_max_bone_len_err: float = 0.0
var last_leg_chains: Array = [[], [], [], []]
var last_leg_stance: Array[bool] = [true, true, true, true]
var last_paw_trails: Array = [[], [], [], []] # Ring buffer of local paw positions (max 42 pts)
const MAX_TRAIL_POINTS := 42

func _ready() -> void:
	_build_native_skeleton()
	_build_sibling_ik_targets()
	_build_animation_nodes()

func _make_bone(bname: String, parent: Node, local_pos: Vector2, length: float = 10.0) -> Bone2D:
	var b := Bone2D.new()
	b.name = bname
	b.position = local_pos
	b.set_length(length)
	b.set_autocalculate_length_and_angle(false)
	b.rest = Transform2D(0.0, local_pos)
	parent.add_child(b)
	return b

func _build_native_skeleton() -> void:
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	# Spine & Head chain
	bone_pelvis = _make_bone("Pelvis", skeleton, Vector2(-18.0, -31.0), 18.0)
	bone_spine = _make_bone("Spine", bone_pelvis, Vector2(18.0, -1.0), 18.0)
	bone_chest = _make_bone("Chest", bone_spine, Vector2(18.0, 0.0), 14.0)
	bone_neck = _make_bone("Neck", bone_chest, Vector2(10.0, -10.0), 12.0)
	bone_head = _make_bone("Head", bone_neck, Vector2(4.0, -12.0), 16.0)
	bone_ear_l = _make_bone("Ear_L", bone_head, Vector2(-9.0, -15.0), 10.0)
	bone_ear_r = _make_bone("Ear_R", bone_head, Vector2(9.0, -15.0), 10.0)

	# 4 Independent 3-Segment Digitigrade Leg Chains: [0:LH, 1:LF, 2:RH, 3:RF]
	var leg_specs := [
		{"prefix": "HindLeg_L", "parent": bone_pelvis, "segs": ["Thigh", "Tibia", "Metatarsus", "Paw"], "lens": [10.6, 13.2, 12.2, 4.0]},
		{"prefix": "ForeLeg_L", "parent": bone_chest,  "segs": ["Humerus", "Radius", "Wrist", "Paw"],   "lens": [13.8, 14.4, 4.6, 3.5]},
		{"prefix": "HindLeg_R", "parent": bone_pelvis, "segs": ["Thigh", "Tibia", "Metatarsus", "Paw"], "lens": [10.6, 13.2, 12.2, 4.0]},
		{"prefix": "ForeLeg_R", "parent": bone_chest,  "segs": ["Humerus", "Radius", "Wrist", "Paw"],   "lens": [13.8, 14.4, 4.6, 3.5]}
	]
	for i in range(4):
		var sp: Dictionary = leg_specs[i]
		var chain: Array[Bone2D] = []
		var cur_parent: Node = sp["parent"]
		var segs: Array = sp["segs"]
		var lens: Array = sp["lens"]
		for j in range(4):
			var b := _make_bone("%s_%s" % [sp["prefix"], segs[j]], cur_parent, Vector2(0.0, 8.0 if j > 0 else 0.0), float(lens[j]))
			chain.append(b)
			cur_parent = b
		leg_bones[i] = chain

	# 6-Segment Tail Bone Chain (TailRoot -> Tail01..05 -> TailTip)
	tail_bones.clear()
	var tail_names := ["TailRoot", "Tail01", "Tail02", "Tail03", "Tail04", "Tail05", "TailTip"]
	var t_parent: Node = bone_pelvis
	for ti in range(tail_names.size()):
		var tb := _make_bone(tail_names[ti], t_parent, Vector2(-6.8, -2.0) if ti > 0 else Vector2(-12.0, -8.0), 6.8)
		tail_bones.append(tb)
		t_parent = tb

func _build_sibling_ik_targets() -> void:
	# Strictly SIBLING to Skeleton2D (never a child!) to eliminate cyclic Bone2D transform dependencies
	ik_targets_root = Node2D.new()
	ik_targets_root.name = "IKTargets"
	add_child(ik_targets_root)

	leg_targets.clear()
	for tname in ["Target_LH", "Target_LF", "Target_RH", "Target_RF"]:
		var m := Marker2D.new()
		m.name = tname
		ik_targets_root.add_child(m)
		leg_targets.append(m)

var _anim_playback: AnimationNodeStateMachinePlayback = null
var _current_anim_state: String = "idle"

func _build_animation_nodes() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)

	var states := ["idle", "walk", "trot", "gallop", "sit", "sleep", "belly_up", "stretch", "wash_face"]
	var track_profiles := {
		"idle": [0.015, 0.025, 0.06],
		"walk": [0.045, 0.035, 0.14],
		"trot": [0.065, 0.045, 0.18],
		"gallop": [0.11, 0.06, 0.24],
		"sit": [0.01, 0.03, 0.08],
		"sleep": [0.008, 0.012, 0.02],
		"belly_up": [0.02, 0.04, 0.09],
		"stretch": [0.09, -0.06, 0.20],
		"wash_face": [0.02, 0.09, 0.07]
	}
	var track_paths := [
		"Skeleton2D/Pelvis:rotation",
		"Skeleton2D/Pelvis/Spine/Chest/Neck/Head:rotation",
		"Skeleton2D/Pelvis/TailRoot:rotation"
	]
	var lib := AnimationLibrary.new()
	for anim_name in states:
		var anim := Animation.new()
		anim.length = 1.0
		anim.loop_mode = Animation.LOOP_LINEAR
		var amps: Array = track_profiles.get(anim_name, [0.02, 0.02, 0.05])
		for ti in range(track_paths.size()):
			var tidx := anim.add_track(Animation.TYPE_VALUE)
			anim.track_set_path(tidx, NodePath(track_paths[ti]))
			anim.value_track_set_update_mode(tidx, Animation.UPDATE_CONTINUOUS)
			var amp := float(amps[ti])
			anim.track_insert_key(tidx, 0.0, -amp)
			anim.track_insert_key(tidx, 0.5, amp)
			anim.track_insert_key(tidx, 1.0, -amp)
		lib.add_animation(anim_name, anim)
	anim_player.add_animation_library("", lib)

	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	var sm := AnimationNodeStateMachine.new()
	for st_name in states:
		var node := AnimationNodeAnimation.new()
		node.animation = st_name
		sm.add_node(st_name, node)
	# Connect smooth xfade transitions between canonical postures (never call AnimationPlayer.play() while active!)
	for a in states:
		for b in states:
			if a != b:
				var tr := AnimationNodeStateMachineTransition.new()
				tr.xfade_time = 0.25
				sm.add_transition(a, b, tr)
	var start_tr := AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition("Start", "idle", start_tr)

	anim_tree.tree_root = sm
	add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	_anim_playback = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _anim_playback != null:
		_anim_playback.start("idle")

## Smoothly travels AnimationTree StateMachine to canonical animation layer without ever calling AnimationPlayer.play()!
func travel_state(visual_pose: String, gait_mode: String = "walk") -> void:
	var target := "idle"
	match visual_pose:
		"walk", "celebrate_catch":
			target = "trot" if gait_mode == "trot" else ("gallop" if gait_mode == "gallop" else "walk")
		"run", "zoomies", "chase_mouse":
			target = "gallop" if gait_mode == "gallop" else "trot"
		"sleep", "cuddle_nap":
			target = "sleep"
		"belly_roll", "belly_bask", "bunny_kick":
			target = "belly_up"
		"stretch":
			target = "stretch"
		"face_wash", "groom":
			target = "wash_face"
		"sit", "loaf", "blep", "yawn", "head_pat", "chin_scratch", "knead":
			target = "sit"
		_:
			target = "idle"
	if target == _current_anim_state:
		return
	_current_anim_state = target
	if _anim_playback != null:
		_anim_playback.travel(target)

func get_active_anim_state() -> String:
	return _current_anim_state

## Single Authoritative Bone Pose Output Exit (writes Bone2D transforms & sibling IKTargets cleanly!)
func sync_pose(
	appearance: CatAppearanceConfig,
	pelvis_pos: Vector2,
	chest_pos: Vector2,
	spine_rot: float,
	head_pos: Vector2,
	head_rot: float,
	ear_l_rot: float,
	ear_r_rot: float,
	leg_chains: Array,
	leg_stance: Array[bool],
	tail_pts: PackedVector2Array,
	record_trails: bool = false
) -> void:
	if bone_pelvis == null:
		return

	# 1. Spine -> Chest -> Neck -> Head -> Ears
	bone_pelvis.position = pelvis_pos
	bone_pelvis.rotation = spine_rot * 0.45
	var spine_mid := pelvis_pos.lerp(chest_pos, 0.5)
	bone_spine.position = bone_pelvis.to_local(to_global(spine_mid))
	bone_spine.rotation = spine_rot * 0.55
	bone_chest.position = bone_spine.to_local(to_global(chest_pos))
	bone_chest.rotation = -spine_rot * 0.25
	var neck_pos := chest_pos.lerp(head_pos, 0.52)
	bone_neck.position = bone_chest.to_local(to_global(neck_pos))
	bone_neck.rotation = 0.0
	bone_head.position = bone_neck.to_local(to_global(head_pos))
	bone_head.rotation = head_rot - (bone_pelvis.rotation + bone_spine.rotation + bone_chest.rotation)
	bone_ear_l.rotation = ear_l_rot
	bone_ear_r.rotation = ear_r_rot

	# 2. 4 Independent Leg Bone Chains + Sibling IKTargets Marker2D + Bone Length Audit
	var max_err := 0.0
	var fore_lens := appearance.get_fore_lengths() if appearance != null else Vector3(13.8, 14.4, 4.6)
	var hind_lens := appearance.get_hind_lengths() if appearance != null else Vector3(10.6, 13.2, 12.2)

	for i in range(4):
		var chain: Array = leg_chains[i] if i < leg_chains.size() else []
		last_leg_stance[i] = leg_stance[i] if i < leg_stance.size() else true
		if chain.size() == 4:
			var p0: Vector2 = chain[0]
			var p1: Vector2 = chain[1]
			var p2: Vector2 = chain[2]
			var p3: Vector2 = chain[3]
			last_leg_chains[i] = [p0, p1, p2, p3]

			# Update sibling IKTargets Marker2D (strictly outside Skeleton2D!)
			if i < leg_targets.size():
				leg_targets[i].position = p3

			# Record paw trajectory trail ring buffer for F3 Debug
			if record_trails:
				var trail: Array = last_paw_trails[i]
				if trail.is_empty() or (trail[trail.size() - 1] as Vector2).distance_to(p3) > 0.6:
					trail.append(p3)
					if trail.size() > MAX_TRAIL_POINTS:
						trail.pop_front()
					last_paw_trails[i] = trail

			# Update Bone2D local transforms along the 3-segment leg chain
			var bchain: Array = leg_bones[i]
			if bchain.size() == 4:
				var b0: Bone2D = bchain[0]
				var b1: Bone2D = bchain[1]
				var b2: Bone2D = bchain[2]
				var b3: Bone2D = bchain[3]
				var parent_node := b0.get_parent() as Node2D
				b0.position = parent_node.to_local(to_global(p0))
				b0.rotation = (p1 - p0).angle() - parent_node.global_rotation + global_rotation
				b1.position = Vector2(p0.distance_to(p1), 0.0)
				b1.rotation = (p2 - p1).angle() - (p1 - p0).angle()
				b2.position = Vector2(p1.distance_to(p2), 0.0)
				b2.rotation = (p3 - p2).angle() - (p2 - p1).angle()
				b3.position = Vector2(p2.distance_to(p3), 0.0)
				b3.rotation = 0.0

			# Track live bone-length conservation error when in locomotion IK
			var exp_lens := hind_lens if (i == 0 or i == 2) else fore_lens
			var c_typed: Array[Vector2] = [p0, p1, p2, p3]
			var err := CatIKController.measure_chain_length_error(c_typed, exp_lens)
			if err < 50.0: # Exclude non-IK folded FK poses from IK length telemetry
				max_err = maxf(max_err, err)

	last_max_bone_len_err = max_err

	# 3. 6-Segment Tail Bone Chain
	if tail_pts.size() >= tail_bones.size() and tail_bones.size() >= 2:
		var root_b: Bone2D = tail_bones[0]
		root_b.position = bone_pelvis.to_local(to_global(tail_pts[0]))
		var prev_ang := (tail_pts[1] - tail_pts[0]).angle()
		root_b.rotation = prev_ang - bone_pelvis.rotation
		for ti in range(1, tail_bones.size()):
			var seg_len := tail_pts[ti - 1].distance_to(tail_pts[ti])
			var seg_ang := (tail_pts[ti] - tail_pts[ti - 1]).angle() if ti < tail_pts.size() else prev_ang
			var next_ang := (tail_pts[ti + 1] - tail_pts[ti]).angle() if (ti + 1) < tail_pts.size() else seg_ang
			tail_bones[ti].position = Vector2(seg_len, 0.0)
			tail_bones[ti].rotation = next_ang - seg_ang

func clear_trails() -> void:
	for i in range(4):
		last_paw_trails[i] = []

## Returns spine & head bone segment pairs in CatSkeletonRig local space for F2 Skeleton2D debug drawing.
func get_spine_segments_local() -> Array:
	if bone_pelvis == null:
		return []
	var pts: Array[Vector2] = [
		to_local(bone_pelvis.global_position),
		to_local(bone_spine.global_position),
		to_local(bone_chest.global_position),
		to_local(bone_neck.global_position),
		to_local(bone_head.global_position)
	]
	return pts
