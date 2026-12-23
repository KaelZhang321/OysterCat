class_name CatAppearanceConfig
extends Resource

## Inspector-tunable Feline Somatotype & Fixed Anatomical Bone-Length Resource (Godot 4.8 Spec 3.1)
## Centralizes relative proportions and strict fixed bone segment lengths so IK never stretches limbs.

@export_group("Body")
@export_range(0.8, 1.3) var body_scale: float = 1.0
@export_range(0.8, 1.2) var head_scale: float = 0.92
@export_range(0.8, 1.3) var chest_scale: float = 1.0
@export_range(0.8, 1.3) var pelvis_scale: float = 1.0

@export_group("Legs (Fixed Anatomical Lengths)")
@export_range(0.6, 1.3) var foreleg_length: float = 1.0
@export_range(0.6, 1.3) var hindleg_length: float = 1.05
@export var fore_upper_len: float = 13.6     # Humerus (Shoulder -> Elbow) — sleek poised feline column!
@export var fore_lower_len: float = 13.8     # Radius/Ulna (Elbow -> Wrist)
@export var fore_paw_len: float = 3.8        # Metacarpal + Paw (Wrist -> Paw tip)
@export var hind_femur_len: float = 10.2     # Femur (Hip -> Stifle)
@export var hind_tibia_len: float = 12.2     # Tibia (Stifle -> Hock — smooth feline curve, zero grasshopper kink!)
@export var hind_meta_len: float = 11.2      # Metatarsus + Paw (Hock -> Paw tip)
@export_range(0.85, 0.99) var max_reach_ratio: float = 0.96 # Anti-IK-snapping limit (Spec Sec 5)

@export_group("Tail")
@export_range(0.7, 1.35) var tail_length: float = 1.0
@export var tail_seg_len: float = 6.8

@export_group("Rendering")
@export var character_scale: float = CatConfig.BASE_VISUAL_SCALE

## Builds a strictly calibrated CatAppearanceConfig from a resolved CFA/TICA + BCS body_profile dictionary.
static func from_body_profile(body_profile: Dictionary, skin_dict: Dictionary = {}) -> CatAppearanceConfig:
	var cfg := CatAppearanceConfig.new()
	var tlen := clampf(float(body_profile.get("torso_len", 1.0)), 0.85, 1.25)
	var llen := clampf(float(body_profile.get("leg_len", 1.0)), 0.85, 1.22)
	var hrat := clampf(float(body_profile.get("head_ratio", 1.0)), 0.86, 1.12)
	var pouch := clampf(float(body_profile.get("belly_pouch", 1.0)), 0.70, 1.45)
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var tail_l := clampf(float(sil.get("tail_length", 1.0)), 0.75, 1.35)

	cfg.body_scale = tlen
	cfg.head_scale = clampf(0.92 * hrat, 0.80, 1.15)
	cfg.chest_scale = clampf(0.94 + (pouch - 1.0) * 0.25, 0.82, 1.25)
	cfg.pelvis_scale = clampf(0.96 + (pouch - 1.0) * 0.28, 0.84, 1.28)
	cfg.foreleg_length = llen
	cfg.hindleg_length = llen * 1.04
	cfg.tail_length = tail_l
	cfg.character_scale = CatConfig.BASE_VISUAL_SCALE
	return cfg

## Effective fixed bone lengths scaled strictly by limb proportion (constant during all IK steps!).
func get_fore_lengths() -> Vector3:
	return Vector3(
		fore_upper_len * foreleg_length,
		fore_lower_len * foreleg_length,
		fore_paw_len * foreleg_length
	)

func get_hind_lengths() -> Vector3:
	return Vector3(
		hind_femur_len * hindleg_length,
		hind_tibia_len * hindleg_length,
		hind_meta_len * hindleg_length
	)
