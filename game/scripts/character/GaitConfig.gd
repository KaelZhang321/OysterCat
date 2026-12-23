class_name GaitConfig
extends Resource

## Inspector-tunable Quadruped Gait Preset Resource (Godot 4.8 Spec 4.3)
## Supports Walk (4-beat lateral sequence RH->RF->LH->LF), Trot (diagonal pairs), and Gallop (flight phase).

@export var gait_name: String = "walk"
@export_range(0.25, 2.0) var cycle_duration: float = 0.88
@export_range(16.0, 80.0) var stride_length: float = 40.0
@export_range(2.0, 22.0) var swing_height: float = 6.4
@export_range(0.15, 0.88) var stance_ratio: float = 0.68

@export_group("Leg Phases (0.0 .. 1.0)")
## Leg index order in CatGaitController: [0:LH, 1:LF, 2:RH, 3:RF]
@export_range(0.0, 1.0) var lh_phase: float = 0.50
@export_range(0.0, 1.0) var lf_phase: float = 0.75
@export_range(0.0, 1.0) var rh_phase: float = 0.00
@export_range(0.0, 1.0) var rf_phase: float = 0.25

func get_phases_array() -> Array[float]:
	return [lh_phase, lf_phase, rh_phase, rf_phase]

static func make_walk_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "walk"
	g.cycle_duration = 0.92
	g.stride_length = float(CatConfig.MOVEMENT["walk_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["walk_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["walk_duty"])
	# Authentic unrestrained feline 4-beat lateral sequence: RH(0.00) -> RF(0.25) -> LH(0.50) -> LF(0.75)
	g.rh_phase = 0.00
	g.rf_phase = 0.25
	g.lh_phase = 0.50
	g.lf_phase = 0.75
	return g

static func make_trot_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "trot"
	g.cycle_duration = 0.54
	g.stride_length = float(CatConfig.MOVEMENT["trot_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["trot_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["trot_duty"])
	# Diagonal pairs (LH+RF vs RH+LF) with subtle 0.06 lead so all 4 legs remain visually distinct in 2D
	g.lh_phase = 0.00
	g.rf_phase = 0.06
	g.rh_phase = 0.50
	g.lf_phase = 0.56
	return g

static func make_gallop_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "gallop"
	g.cycle_duration = 0.38
	g.stride_length = float(CatConfig.MOVEMENT["gallop_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["gallop_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["gallop_duty"])
	# Left-lead rotary feline sprint: 2x 0-paw flight suspension phases + wide 4-leg separation!
	g.lh_phase = 0.00
	g.lf_phase = 0.50
	g.rh_phase = 0.18
	g.rf_phase = 0.68
	return g
