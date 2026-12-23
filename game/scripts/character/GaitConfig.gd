class_name GaitConfig
extends Resource

## Inspector-tunable Quadruped Gait Preset Resource (Godot 4.8 Spec 4.3)
## Supports Walk (4-beat lateral sequence RH->RF->LH->LF), Trot (diagonal pairs), and Gallop (flight phase).

@export var gait_name: String = "walk"
@export_range(0.20, 2.0, 0.01) var cycle_duration: float = 0.92
@export_range(12.0, 160.0, 0.5) var stride_length: float = 40.0
@export_range(0.0, 30.0, 0.1) var swing_height: float = 4.0
@export_range(0.10, 0.90, 0.01) var stance_ratio: float = 0.70

@export_group("Body Coupling")
@export_range(0.0, 8.0, 0.05) var body_bounce: float = 0.48
@export_range(0.0, 0.35, 0.005) var body_pitch: float = 0.016
@export_range(0.0, 0.25, 0.005) var spine_flex: float = 0.012

@export_group("Leg Phases (0.0 .. 1.0)")
## Leg index order in CatGaitController: [0:LH, 1:LF, 2:RH, 3:RF]
@export_range(0.0, 1.0) var lh_phase: float = 0.50
@export_range(0.0, 1.0) var lf_phase: float = 0.75
@export_range(0.0, 1.0) var rh_phase: float = 0.00
@export_range(0.0, 1.0) var rf_phase: float = 0.25

func get_phase(index: int) -> float:
	match index:
		0: return fposmod(lh_phase, 1.0)
		1: return fposmod(lf_phase, 1.0)
		2: return fposmod(rh_phase, 1.0)
		3: return fposmod(rf_phase, 1.0)
		_: return 0.0

func get_phases_array() -> Array[float]:
	return [lh_phase, lf_phase, rh_phase, rf_phase]

static func make_walk_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "walk"
	g.cycle_duration = 0.92
	g.stride_length = float(CatConfig.MOVEMENT["walk_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["walk_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["walk_duty"])
	g.body_bounce = float(CatConfig.MOVEMENT["body_bounce"])
	g.body_pitch = 0.016
	g.spine_flex = 0.012
	# Authentic unrestrained feline 4-beat lateral sequence: RH(0.00) -> RF(0.25) -> LH(0.50) -> LF(0.75)
	g.lh_phase = 0.50
	g.lf_phase = 0.75
	g.rh_phase = 0.00
	g.rf_phase = 0.25
	return g

static func make_trot_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "trot"
	g.cycle_duration = 0.54
	g.stride_length = float(CatConfig.MOVEMENT["trot_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["trot_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["trot_duty"])
	g.body_bounce = 1.15
	g.body_pitch = 0.035
	g.spine_flex = 0.025
	# Diagonal pairs (LH+RF vs RH+LF) with subtle 0.04 lead so all 4 legs remain visually distinct in 2D
	g.lh_phase = 0.00
	g.lf_phase = 0.54
	g.rh_phase = 0.50
	g.rf_phase = 0.04
	return g

static func make_gallop_preset() -> GaitConfig:
	var g := GaitConfig.new()
	g.gait_name = "gallop"
	g.cycle_duration = 0.38
	g.stride_length = float(CatConfig.MOVEMENT["gallop_cycle_px"])
	g.swing_height = float(CatConfig.MOVEMENT["gallop_lift"])
	g.stance_ratio = float(CatConfig.MOVEMENT["gallop_duty"])
	g.body_bounce = 4.8
	g.body_pitch = 0.115
	g.spine_flex = 0.095
	# Left-lead rotary feline sprint: 2x 0-paw flight suspension phases + wide 4-leg separation!
	g.lh_phase = 0.00
	g.lf_phase = 0.50
	g.rh_phase = 0.18
	g.rf_phase = 0.68
	return g
