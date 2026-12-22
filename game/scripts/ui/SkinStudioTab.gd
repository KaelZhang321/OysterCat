class_name SkinStudioTab
extends HBoxContainer

## Phase 2 Built-in Visual .ocskin Skin Studio
## Live-previews changes on an animated CatRig2D with GPU coat shader and supports JSON export/import.

var _draft: Dictionary = {}
var _preview_svp: SubViewport
var _preview_rig: CatRig2D
var _preview_cat_mock: Dictionary = {}
var _name_edit: LineEdit
var _pattern_opt: OptionButton
var _ear_opt: OptionButton
var _body_type_opt: OptionButton
var _preview_pose_mode: String = "idle"
const _BODY_TYPE_KEYS := ["sleek", "balanced", "cobby", "plush"]
var _base_picker: ColorPickerButton
var _belly_picker: ColorPickerButton
var _pat_pri_picker: ColorPickerButton
var _pat_sec_picker: ColorPickerButton
var _eye_l_picker: ColorPickerButton
var _eye_r_picker: ColorPickerButton
var _scale_slider: HSlider
var _seed_spin: SpinBox
var _fluff_slider: HSlider
var _chub_slider: HSlider
var _status_label: Label
var _file_dialog: FileDialog
var _dialog_mode: String = "export"

func _ready() -> void:
	add_theme_constant_override("separation", 16)
	_reset_draft()
	_build_ui()
	_sync_controls_from_draft()

func _reset_draft() -> void:
	_draft = SkinSpec.make_skin(
		"custom_cat_%d" % (int(Time.get_unix_time_from_system()) % 10000),
		"我的原创小猫",
		"在 OysterCat 捏猫工坊中原创创作的专属花色。",
		0,
		"#A7E3C1", "#F3FBF6", "#1E6F50", "#1E6F50",
		"tabby", "#4CA87A", "#FFFFFF", 1.15, 42, "rounded", 1.2, 1.06, "#263B31"
	)
	_draft["meta"]["author"] = "Player"
	_draft["meta"]["license"] = "CC-BY-4.0"

func _build_ui() -> void:
	# Left: Live GPU Shader Preview Stage
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(270, 0)
	left.add_theme_constant_override("separation", 10)
	add_child(left)

	var stage_panel := PanelContainer.new()
	stage_panel.custom_minimum_size = Vector2(270, 260)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#181D27")
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.border_color = Color("#334155")
	style.set_border_width_all(1)
	stage_panel.add_theme_stylebox_override("panel", style)
	left.add_child(stage_panel)

	var vp_container := SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.add_child(vp_container)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.size = Vector2i(268, 258)
	svp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vp_container.add_child(svp)
	_preview_svp = svp
	WindowController.shutdown_started.connect(func():
		if is_instance_valid(_preview_svp):
			_preview_svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	)

	_preview_rig = CatRig2D.new()
	_preview_rig.scale = Vector2(1.38, 1.38)
	svp.add_child(_preview_rig)

	_preview_cat_mock = {
		"id": "studio_preview",
		"state": "idle",
		"facing_right": true,
		"accessories": [],
		"bubble": "",
		"is_sick": false,
		"is_grounded": true,
		"body_condition": 5.0,
		"body_type_override": "auto",
		"needs": {"hunger": 90.0, "mood": 88.0, "energy": 90.0},
		"adopted_unix": 0,
		"x": 134.0,
		"target_x": 134.0,
		"y": 0.0,
		"vx": 0.0,
		"vy": 0.0
	}

	# Live Pose Preview Switcher (Sit / Walk / 4-Leg Run / Sun Sprawl!)
	var pose_row := HBoxContainer.new()
	pose_row.add_theme_constant_override("separation", 4)
	left.add_child(pose_row)
	for pcfg in [["idle", "端坐"], ["walk", "猫步"], ["run", "奔跑"], ["sun_sprawl", "晒太阳"]]:
		var pid := str(pcfg[0])
		var pb := Button.new()
		pb.text = str(pcfg[1])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func():
			_preview_pose_mode = pid
			_preview_cat_mock["state"] = pid
			_preview_cat_mock["vx"] = 96.0 if pid == "walk" else (225.0 if pid == "run" else 0.0)
			_preview_cat_mock["target_x"] = 400.0 if pid in ["walk", "run"] else 134.0
		)
		pose_row.add_child(pb)

	var spec_note := Label.new()
	spec_note.text = "原创 .ocskin v1.0 规范：基于 GPU Shader 花纹与形态学参数，100% 原创无版权风险，可导出分享至 Steam 创意工坊。"
	spec_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec_note.add_theme_font_size_override("font_size", 11)
	spec_note.add_theme_color_override("font_color", Color("#94A3B8"))
	left.add_child(spec_note)

	var btn_save := Button.new()
	btn_save.text = "✨ 保存并穿戴到当前猫咪"
	btn_save.pressed.connect(_on_save_and_equip)
	left.add_child(btn_save)

	var io_row := HBoxContainer.new()
	io_row.add_theme_constant_override("separation", 8)
	left.add_child(io_row)

	var btn_export := Button.new()
	btn_export.text = "导出 .ocskin"
	btn_export.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_export.pressed.connect(func(): _open_dialog("export"))
	io_row.add_child(btn_export)

	var btn_import := Button.new()
	btn_import.text = "导入 .ocskin"
	btn_import.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_import.pressed.connect(func(): _open_dialog("import"))
	io_row.add_child(btn_import)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color("#34D399"))
	left.add_child(_status_label)

	# Right: Parameter Controls
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 10)
	scroll.add_child(form)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "输入原创皮肤名称"
	_name_edit.text_changed.connect(func(t: String): _draft["meta"]["display_name"] = t)
	form.add_child(_labeled_row("皮肤名称", _name_edit))

	_pattern_opt = OptionButton.new()
	var pat_labels := ["纯色丝滑 (solid)", "经典虎斑 (tabby)", "有机三花 (calico)", "礼服奶牛 (tuxedo)", "重点暹罗 (siamese)", "豹猫斑点 (spotted)", "星辰微光 (starlight)"]
	for i in range(SkinSpec.VALID_PATTERNS.size()):
		_pattern_opt.add_item(pat_labels[i], i)
	_pattern_opt.item_selected.connect(func(idx: int):
		_draft["coat"]["pattern_type"] = SkinSpec.VALID_PATTERNS[idx]
		_refresh_preview()
	)
	form.add_child(_labeled_row("GPU 花纹类型", _pattern_opt))

	_ear_opt = OptionButton.new()
	var ear_labels := ["经典立耳 (pointed)", "软萌圆耳 (rounded)", "奶酪折耳 (folded)"]
	for i in range(SkinSpec.VALID_EAR_STYLES.size()):
		_ear_opt.add_item(ear_labels[i], i)
	_ear_opt.item_selected.connect(func(idx: int):
		_draft["silhouette"]["ear_style"] = SkinSpec.VALID_EAR_STYLES[idx]
		_refresh_preview()
	)
	form.add_child(_labeled_row("耳朵形态", _ear_opt))

	_body_type_opt = OptionButton.new()
	var bt_labels := ["东方修长型 (sleek)", "均衡矫健型 (balanced)", "圆润短胖型 (cobby)", "橘座丰满型 (plush)"]
	for i in range(_BODY_TYPE_KEYS.size()):
		_body_type_opt.add_item(bt_labels[i], i)
	_body_type_opt.item_selected.connect(func(idx: int):
		_draft["silhouette"]["body_type"] = _BODY_TYPE_KEYS[idx]
		_refresh_preview()
	)
	form.add_child(_labeled_row("骨骼体型", _body_type_opt))

	# Color Pickers Grid
	var color_grid := GridContainer.new()
	color_grid.columns = 3
	color_grid.add_theme_constant_override("h_separation", 10)
	color_grid.add_theme_constant_override("v_separation", 8)
	form.add_child(color_grid)

	_base_picker = _make_color_picker("base_color")
	_belly_picker = _make_color_picker("belly_color")
	_pat_pri_picker = _make_color_picker("pattern_primary_color")
	_pat_sec_picker = _make_color_picker("pattern_secondary_color")
	_eye_l_picker = _make_color_picker("eye_left_color")
	_eye_r_picker = _make_color_picker("eye_right_color")

	color_grid.add_child(_labeled_col("主毛色", _base_picker))
	color_grid.add_child(_labeled_col("腹毛色", _belly_picker))
	color_grid.add_child(_labeled_col("主花纹色", _pat_pri_picker))
	color_grid.add_child(_labeled_col("副花纹色", _pat_sec_picker))
	color_grid.add_child(_labeled_col("左眼瞳色", _eye_l_picker))
	color_grid.add_child(_labeled_col("右眼瞳色", _eye_r_picker))

	_scale_slider = _make_slider(0.6, 2.0, 0.05, func(v: float): _draft["coat"]["pattern_scale"] = v; _refresh_preview())
	form.add_child(_labeled_row("花纹密度", _scale_slider))

	_seed_spin = SpinBox.new()
	_seed_spin.min_value = 1
	_seed_spin.max_value = 999
	_seed_spin.value_changed.connect(func(v: float): _draft["coat"]["pattern_seed"] = int(v); _refresh_preview())
	form.add_child(_labeled_row("花纹随机种子", _seed_spin))

	_fluff_slider = _make_slider(0.6, 1.5, 0.05, func(v: float): _draft["silhouette"]["tail_fluffiness"] = v; _refresh_preview())
	form.add_child(_labeled_row("尾巴蓬松度", _fluff_slider))

	_chub_slider = _make_slider(0.85, 1.25, 0.02, func(v: float): _draft["silhouette"]["body_chubbiness"] = v; _refresh_preview())
	form.add_child(_labeled_row("体态圆润度", _chub_slider))

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.json, *.ocskin ; OysterCat Skin (.ocskin.json)"])
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)

func _process(delta: float) -> void:
	if _preview_rig != null and is_visible_in_tree():
		_preview_rig.sync_from_model(_preview_cat_mock, 210.0, delta, Vector2(134, 140), 0.0, true)

func _sync_controls_from_draft() -> void:
	_name_edit.text = str(_draft["meta"]["display_name"])
	_pattern_opt.selected = maxi(0, SkinSpec.VALID_PATTERNS.find(str(_draft["coat"]["pattern_type"])))
	_ear_opt.selected = maxi(0, SkinSpec.VALID_EAR_STYLES.find(str(_draft["silhouette"]["ear_style"])))
	var cur_bt := str(_draft["silhouette"].get("body_type", "balanced"))
	_body_type_opt.selected = maxi(0, _BODY_TYPE_KEYS.find(cur_bt))
	_base_picker.color = Color(str(_draft["coat"]["base_color"]))
	_belly_picker.color = Color(str(_draft["coat"]["belly_color"]))
	_pat_pri_picker.color = Color(str(_draft["coat"]["pattern_primary_color"]))
	_pat_sec_picker.color = Color(str(_draft["coat"]["pattern_secondary_color"]))
	_eye_l_picker.color = Color(str(_draft["coat"]["eye_left_color"]))
	_eye_r_picker.color = Color(str(_draft["coat"]["eye_right_color"]))
	_scale_slider.value = float(_draft["coat"]["pattern_scale"])
	_seed_spin.value = int(_draft["coat"]["pattern_seed"])
	_fluff_slider.value = float(_draft["silhouette"]["tail_fluffiness"])
	_chub_slider.value = float(_draft["silhouette"]["body_chubbiness"])
	_refresh_preview()

func _refresh_preview() -> void:
	if _preview_rig != null:
		_preview_rig.apply_skin(_draft)

func _make_color_picker(coat_key: String) -> ColorPickerButton:
	var btn := ColorPickerButton.new()
	btn.custom_minimum_size = Vector2(72, 28)
	btn.edit_alpha = false
	btn.color_changed.connect(func(c: Color):
		_draft["coat"][coat_key] = "#" + c.to_html(false).to_upper()
		_refresh_preview()
	)
	return btn

func _make_slider(min_v: float, max_v: float, step_v: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	return s

func _labeled_row(title: String, ctrl: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(100, 0)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	row.add_child(ctrl)
	return row

func _labeled_col(title: String, ctrl: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 11)
	col.add_child(lbl)
	col.add_child(ctrl)
	return col

func _on_save_and_equip() -> void:
	_draft["meta"]["id"] = "studio_%d" % (int(Time.get_unix_time_from_system()) % 100000)
	var res := GameManager.register_custom_skin(_draft, true)
	_status_label.text = "✅ 已保存并穿戴！" if res["ok"] else ("❌ " + str(res["error"]))

func _open_dialog(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if mode == "export" else FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "导出原创 .ocskin.json 皮肤" if mode == "export" else "导入 .ocskin.json 皮肤"
	_file_dialog.current_file = "my_cat.ocskin.json"
	_file_dialog.popup_centered(Vector2i(620, 420))

func _on_file_selected(path: String) -> void:
	if _dialog_mode == "export":
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_draft, "\t"))
			f.close()
			_status_label.text = "✅ 已导出到 %s" % path.get_file()
	else:
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var decoded := SkinSpec.decode_and_validate(f.get_as_text())
			f.close()
			if decoded["ok"]:
				_draft = decoded["skin"]
				_sync_controls_from_draft()
				GameManager.register_custom_skin(_draft, true)
				_status_label.text = "✅ 成功导入皮肤「%s」！" % _draft["meta"]["display_name"]
			else:
				_status_label.text = "❌ 校验失败：%s" % decoded["error"]
