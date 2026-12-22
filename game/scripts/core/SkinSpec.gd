class_name SkinSpec
extends RefCounted

## 100% Original OysterCat Skin Specification (.ocskin v1.0)
## Zero third-party asset/schema dependencies; drives GPU coat shaders and silhouette morphology.

const SCHEMA_VERSION := "oystercat.skin.v1"
const MAX_FILE_BYTES := 262144 # 256 KB
const VALID_PATTERNS := ["solid", "tabby", "calico", "tuxedo", "siamese", "spotted", "starlight"]
const VALID_EAR_STYLES := ["pointed", "rounded", "folded"]

# CFA / TICA Feline Somatotype Archetypes (v6.0)
const BODY_TYPES := {
	"sleek": {
		"label": "东方修长",
		"torso_len": 1.12,
		"neck_len": 1.16,
		"waist_tuck": 1.30,
		"leg_len": 1.10,
		"belly_pouch": 0.72,
		"sit_slender": 0.90,
		"head_ratio": 0.94
	},
	"balanced": {
		"label": "均衡矫健",
		"torso_len": 1.00,
		"neck_len": 1.00,
		"waist_tuck": 1.00,
		"leg_len": 1.00,
		"belly_pouch": 0.96,
		"sit_slender": 1.00,
		"head_ratio": 1.00
	},
	"cobby": {
		"label": "圆润短胖",
		"torso_len": 0.93,
		"neck_len": 0.88,
		"waist_tuck": 0.62,
		"leg_len": 0.92,
		"belly_pouch": 1.14,
		"sit_slender": 1.08,
		"head_ratio": 1.04
	},
	"plush": {
		"label": "橘座丰满",
		"torso_len": 1.04,
		"neck_len": 0.92,
		"waist_tuck": 0.44,
		"leg_len": 0.96,
		"belly_pouch": 1.32,
		"sit_slender": 1.13,
		"head_ratio": 1.03
	}
}

static func bcs_condition_label(bcs: float) -> String:
	if bcs < 4.35:
		return "精干纤瘦"
	elif bcs <= 5.65:
		return "标准匀称"
	elif bcs <= 6.55:
		return "微胖软糯"
	return "圆滚滚"

static func resolve_body_profile(skin: Dictionary, bcs: float = 5.0, override_type: String = "auto") -> Dictionary:
	var sil: Dictionary = skin.get("silhouette", {})
	var btype := override_type
	if btype == "auto" or not BODY_TYPES.has(btype):
		btype = str(sil.get("body_type", str(sil.get("build", "balanced"))))
	if not BODY_TYPES.has(btype):
		btype = "balanced"
	var base: Dictionary = BODY_TYPES[btype]
	var clamped_bcs := clampf(bcs, 3.5, 7.5)
	var bcs_delta := clamped_bcs - 5.0 # -1.5 (lean) .. +2.5 (plump)
	var chub_raw := clampf(float(sil.get("body_chubbiness", 1.0)), 0.85, 1.25)
	return {
		"body_type": btype,
		"type_label": str(base["label"]),
		"bcs": clamped_bcs,
		"bcs_label": bcs_condition_label(clamped_bcs),
		"full_label": "%s · %s" % [str(base["label"]), bcs_condition_label(clamped_bcs)],
		"torso_len": clampf(float(base["torso_len"]) + bcs_delta * 0.015, 0.88, 1.20),
		"neck_len": clampf(float(base["neck_len"]) - bcs_delta * 0.03, 0.82, 1.24),
		"waist_tuck": clampf(float(base["waist_tuck"]) - bcs_delta * 0.22, 0.20, 1.55),
		"leg_len": clampf(float(base["leg_len"]) - bcs_delta * 0.018, 0.86, 1.18),
		"belly_pouch": clampf(float(base["belly_pouch"]) + bcs_delta * 0.16 + (chub_raw - 1.0) * 0.4, 0.62, 1.55),
		"sit_slender": clampf(float(base["sit_slender"]) + bcs_delta * 0.06, 0.84, 1.24),
		"head_ratio": clampf(float(base["head_ratio"]), 0.90, 1.08)
	}

static func validate_dict(data: Dictionary) -> Dictionary:
	if str(data.get("schema", "")) != SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported skin schema (expected %s)" % SCHEMA_VERSION}

	var meta = data.get("meta")
	var coat = data.get("coat")
	var sil = data.get("silhouette")
	var desk = data.get("desk_theme", {})

	if typeof(meta) != TYPE_DICTIONARY or typeof(coat) != TYPE_DICTIONARY or typeof(sil) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Missing required sections: meta, coat, or silhouette"}

	var skin_id := str(meta.get("id", "")).strip_edges()
	var display_name := str(meta.get("display_name", "")).strip_edges()
	if skin_id.is_empty() or skin_id.length() > 48:
		return {"ok": false, "error": "Invalid meta.id (1..48 chars required)"}
	if display_name.is_empty() or display_name.length() > 40:
		return {"ok": false, "error": "Invalid meta.display_name (1..40 chars required)"}

	var pattern_type := str(coat.get("pattern_type", "solid"))
	if not VALID_PATTERNS.has(pattern_type):
		return {"ok": false, "error": "Unsupported pattern_type: %s" % pattern_type}

	var ear_style := str(sil.get("ear_style", "pointed"))
	if not VALID_EAR_STYLES.has(ear_style):
		return {"ok": false, "error": "Unsupported ear_style: %s" % ear_style}

	var fluff := float(sil.get("tail_fluffiness", 1.0))
	var chub := float(sil.get("body_chubbiness", 1.0))
	if fluff < 0.6 or fluff > 1.5 or chub < 0.85 or chub > 1.25:
		return {"ok": false, "error": "Silhouette parameters out of bounds"}

	var color_keys := [
		"base_color", "belly_color", "paw_pad_color", "nose_color",
		"ear_inner_color", "outline_color", "eye_left_color", "eye_right_color",
		"pattern_primary_color", "pattern_secondary_color"
	]
	for key in color_keys:
		var hex := str(coat.get(key, ""))
		if not is_valid_hex(hex):
			return {"ok": false, "error": "Invalid hex color for coat.%s: %s" % [key, hex]}

	if typeof(desk) == TYPE_DICTIONARY:
		for dk in ["desk_wood_color", "keyboard_case_color", "keycap_accent_color"]:
			if desk.has(dk) and not is_valid_hex(str(desk[dk])):
				return {"ok": false, "error": "Invalid hex color for desk_theme.%s" % dk}

	return {"ok": true, "error": ""}

static func decode_and_validate(json_text: String) -> Dictionary:
	if json_text.to_utf8_buffer().size() > MAX_FILE_BYTES:
		return {"ok": false, "error": "Skin file exceeds 256 KB limit", "skin": {}}
	var parsed = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid JSON object", "skin": {}}
	var res := validate_dict(parsed)
	if not res["ok"]:
		return {"ok": false, "error": res["error"], "skin": {}}
	return {"ok": true, "error": "", "skin": parsed}

static func is_valid_hex(hex: String) -> bool:
	if (hex.length() != 7 and hex.length() != 9) or not hex.begins_with("#"):
		return false
	for i in range(1, hex.length()):
		var c := hex.unicode_at(i)
		var is_digit := (c >= 48 and c <= 57)
		var is_upper := (c >= 65 and c <= 70)
		var is_lower := (c >= 97 and c <= 102)
		if not (is_digit or is_upper or is_lower):
			return false
	return true

static func make_skin(
	id: String,
	display_name: String,
	desc: String,
	price: int,
	base_hex: String,
	belly_hex: String,
	eye_l: String,
	eye_r: String,
	pattern: String,
	pat_pri: String,
	pat_sec: String,
	pat_scale: float = 1.0,
	pat_seed: int = 1,
	ear_style: String = "pointed",
	tail_fluff: float = 1.0,
	chub: float = 1.0,
	outline: String = "#23252E",
	nose: String = "#F28BA8",
	ear_inner: String = "#F8BBD0",
	body_type: String = "balanced"
) -> Dictionary:
	return {
		"schema": SCHEMA_VERSION,
		"meta": {
			"id": id,
			"display_name": display_name,
			"author": "Oyster Studio",
			"license": "Oyster Original",
			"description": desc,
			"unlock_price": price,
			"tags": [pattern, ear_style, body_type]
		},
		"coat": {
			"base_color": base_hex,
			"belly_color": belly_hex,
			"paw_pad_color": ear_inner,
			"nose_color": nose,
			"ear_inner_color": ear_inner,
			"outline_color": outline,
			"eye_left_color": eye_l,
			"eye_right_color": eye_r,
			"pattern_type": pattern,
			"pattern_primary_color": pat_pri,
			"pattern_secondary_color": pat_sec,
			"pattern_scale": pat_scale,
			"pattern_seed": pat_seed
		},
		"silhouette": {
			"ear_style": ear_style,
			"tail_fluffiness": tail_fluff,
			"body_chubbiness": chub,
			"body_type": body_type
		},
		"desk_theme": {
			"desk_wood_color": "#D9B38C",
			"keyboard_case_color": "#EEF2F6",
			"keycap_accent_color": "#FB923C"
		}
	}

static func make_cyber_egyptian_skin() -> Dictionary:
	var s := make_skin(
		"cyber_egyptian",
		"赛博数字埃及猫",
		"Kael 定制皮肤：玄黑底色配埃及法老金冠、黄金圣领、霓虹青色电路与荷鲁斯之眼，头顶悬浮全息金字塔！",
		0,
		"#151824", "#1D2130", "#10FFE0", "#10FFE0",
		"solid", "#E9B24A", "#2AF5E4",
		1.0, 42, "pointed", 0.95, 0.95,
		"#C99A3F66", "#E9B24A", "#C99435"
	)
	s["meta"]["author"] = "Kael"
	s["meta"]["tags"] = ["cyber", "egyptian", "sleek", "custom"]
	s["coat"]["body_shade_color"] = "#0B0D15"
	s["coat"]["paw_color"] = "#E9B24A"
	s["coat"]["paw_pad_color"] = "#2AF5E4"
	s["coat"]["tail_tip_color"] = "#E9B24A"
	s["coat"]["whisker_color"] = "#E9B24ACC"
	s["coat"]["mouth_color"] = "#B08A4A99"
	s["coat"]["crease_color"] = "#2AF5E455"
	s["coat"]["outline_color"] = "#C99A3F38"
	s["coat"]["preserve_outline"] = true
	s["silhouette"]["build"] = "sleek"
	s["silhouette"]["body_type"] = "sleek"
	s["silhouette"]["body_width"] = 0.95
	s["silhouette"]["head_scale"] = 1.02
	s["silhouette"]["cheek_fullness"] = 0.95
	s["silhouette"]["ear_size"] = 1.05
	s["silhouette"]["ear_pointiness"] = 1.18
	s["silhouette"]["tail_length"] = 1.12
	s["silhouette"]["tail_thickness"] = 0.90
	s["silhouette"]["paw_stagger"] = 0.35
	s["art_overlay"] = "cyber_egyptian"
	s["head_decoration"] = {
		"texture": "res://assets/skins/cyber_pyramid_crown.png",
		"offset_x": 0.0,
		"offset_y": -30.5,
		"scale": 0.052,
		"float_amp": 2.0
	}
	s["desk_theme"] = {
		"desk_wood_color": "#1E2232",
		"keyboard_case_color": "#151824",
		"keycap_accent_color": "#2AF5E4"
	}
	return s

static func built_in_skins() -> Array[Dictionary]:
	return [
		make_cyber_egyptian_skin(),
		make_skin("obsidian_night", "暗夜玄猫", "丝滑墨黑毛发配琥珀绿眸，自带神秘优雅气场。", 0, "#262933", "#393D4B", "#5EEAD4", "#5EEAD4", "solid", "#181A20", "#FFFFFF", 1.0, 1, "pointed", 1.05, 1.0, "#121318", "#D98A9C", "#D694A6", "balanced"),
		make_skin("ginger_sun", "暖阳大橘", "圆滚滚的经典橘白虎斑，自带十只橘猫九只胖的治愈体质。", 0, "#F59E42", "#FFF6EB", "#C25E12", "#C25E12", "tabby", "#C45D14", "#FFF6EB", 1.15, 7, "rounded", 1.15, 1.16, "#5C2D0C", "#F28BA8", "#F8BBD0", "plush"),
		make_skin("lucky_calico", "招财三花", "柔和奶白底色搭配黑橘有机花斑，传说能守护代码零报错。", 90, "#FFFDF7", "#FFFFFF", "#D97706", "#D97706", "calico", "#2E2B33", "#EA7D30", 1.1, 13, "pointed", 1.05, 1.04, "#23252E", "#F28BA8", "#F8BBD0", "balanced"),
		make_skin("tuxedo_gentleman", "礼服奶牛", "天生燕尾服与异瞳双眸，最爱在午夜桌面狂奔跑酷。", 120, "#F8FAFC", "#FFFFFF", "#38BDF8", "#FACC15", "tuxedo", "#1E293B", "#FFFFFF", 1.0, 5, "pointed", 1.0, 1.02, "#1E293B", "#475569", "#F8BBD0", "balanced"),
		make_skin("silver_mist", "银渐层美短", "雾银色毛发带淡灰鲭鱼纹，高冷精致的窗边观察家。", 160, "#D2DBE6", "#F4F7FB", "#10B981", "#10B981", "tabby", "#6B7C93", "#F4F7FB", 1.25, 21, "rounded", 1.1, 1.06, "#334155", "#F28BA8", "#F8BBD0", "cobby"),
		make_skin("mocha_siamese", "焦糖暹罗", "奶油身躯配可可面罩与湛蓝眼眸，天冷会越变越黑的话痨。", 180, "#F5E7D6", "#FFF9F0", "#3B82F6", "#3B82F6", "siamese", "#4A3228", "#6B4C3B", 1.0, 3, "pointed", 0.88, 0.92, "#3E2723", "#4A3228", "#7B5B4A", "sleek"),
		make_skin("scottish_fold", "奶酪折耳", "标志性软萌折耳与圆脸蛋，揣手手时像一块黄油小面包。", 200, "#F7DCA6", "#FFF8E7", "#B45309", "#B45309", "solid", "#E5B96F", "#FFF8E7", 1.0, 9, "folded", 1.18, 1.14, "#6B4226", "#F28BA8", "#F8BBD0", "cobby"),
		make_skin("ragdoll_cloud", "云朵布偶", "蓬松大尾巴与清澈蓝眼，性格温柔爱贴贴的仙女猫。", 240, "#FAF8F5", "#FFFFFF", "#2563EB", "#2563EB", "siamese", "#9A877B", "#FFFFFF", 0.9, 11, "rounded", 1.42, 1.10, "#4B3F39", "#F28BA8", "#F8BBD0", "plush"),
		make_skin("bengal_spot", "金纹豹猫", "充满野性活力的金钱豹纹，天生捕鼠与跳高健将。", 260, "#E4A853", "#FBF0D9", "#65A30D", "#65A30D", "spotted", "#5C3A16", "#A16207", 1.35, 31, "pointed", 0.92, 0.94, "#45260C", "#F28BA8", "#F8BBD0", "sleek"),
		make_skin("sakura_cream", "樱花奶霜", "限定春日樱粉奶油色，尾巴摇起来像柔软的棉花糖。", 280, "#FCE1E8", "#FFF7F9", "#EC4899", "#EC4899", "calico", "#F4A3B8", "#FFF0D6", 1.0, 17, "rounded", 1.28, 1.05, "#7A3A4E", "#F28BA8", "#F8BBD0", "cobby"),
		make_skin("snow_pearl", "雪球白猫", "通体雪白如初雪，拥有剔透宝石蓝眼与粉嫩小肉垫。", 150, "#FFFFFF", "#F8FAFC", "#38BDF8", "#38BDF8", "solid", "#E2E8F0", "#FFFFFF", 1.0, 2, "pointed", 1.22, 1.04, "#64748B", "#F28BA8", "#F8BBD0", "cobby"),
		make_skin("starlight_nebula", "星辰幻影", "稀有深空紫蓝毛色缀满细碎星光，陪伴深夜赶工的你。", 420, "#312E81", "#6366F1", "#FDE047", "#38BDF8", "starlight", "#818CF8", "#FDE047", 1.2, 88, "pointed", 1.35, 1.0, "#1E1B4B", "#F472B6", "#C084FC", "balanced")
	]

static func find_skin(skin_id: String, custom_skins: Array) -> Dictionary:
	for s in custom_skins:
		if typeof(s) == TYPE_DICTIONARY and str(s.get("meta", {}).get("id", "")) == skin_id:
			return s
	for s in built_in_skins():
		if str(s["meta"]["id"]) == skin_id:
			return s
	return built_in_skins()[0]
