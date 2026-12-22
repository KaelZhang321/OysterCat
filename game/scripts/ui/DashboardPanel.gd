class_name DashboardPanel
extends PanelContainer

## Phase 2 Complete Steam Demo Dashboard (6 Tabs):
## 1. My Cats (1-5 roster, Needs, Growth, Personality, Care, Accessories, Adopt)
## 2. Shop & Home (20 Furniture + 12 Original Skins)
## 3. Skin Studio (Built-in .ocskin Visual Shader Editor)
## 4. Catpedia & Diary (4 Encyclopedias + 7-Event Trigger Deck + Auto Diary)
## 5. Achievements & Focus (40 Steam Achievements + Pomodoro + 3-Channel ASMR Mixer)
## 6. Settings & Performance (Dock-above overlay, Multi-monitor, Language, Perf Telemetry)

signal closed()

var _tabs: TabContainer
var _home_level_label: Label
var _fish_label: Label
var _furball_label: Label
var _cats_box: VBoxContainer
var _shop_box: VBoxContainer
var _catpedia_box: VBoxContainer
var _focus_box: VBoxContainer
var _settings_box: VBoxContainer
var _pomo_time_label: Label
var _perf_label: Label
var _adopt_name_edit: LineEdit
var _adopt_skin_opt: OptionButton

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(880, 600)
	theme = GameTheme.build()
	_apply_panel_style()
	_build_shell()
	GameManager.state_changed.connect(refresh_all)
	Loc.language_changed.connect(func(_l): refresh_all())
	refresh_all()

func _apply_panel_style() -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#131722", 0.96)
	st.border_color = Color("#334155")
	st.set_border_width_all(2)
	st.set_corner_radius_all(16)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 14
	add_theme_stylebox_override("panel", st)

func open_centered(viewport_size: Vector2) -> void:
	size = Vector2(minf(920.0, viewport_size.x - 40.0), minf(620.0, viewport_size.y - 48.0))
	position = (viewport_size - size) * 0.5
	visible = true
	refresh_all()
	WindowController.modal_blocking_rect = Rect2(position, size)

func close_panel() -> void:
	visible = false
	WindowController.modal_blocking_rect = Rect2()
	closed.emit()

func _process(_delta: float) -> void:
	if not visible:
		return
	if _pomo_time_label != null:
		var secs := maxi(0, int(round(GameManager.pomo_remaining_sec)))
		_pomo_time_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	if _perf_label != null:
		var m := WindowController.get_performance_metrics()
		_perf_label.text = "FPS: %d / %d  |  RAM: %.1f MB  |  屏幕可用区: %dx%d  |  %s" % [
			int(m["fps"]), int(m["max_fps"]), float(m["memory_mb"]),
			int(m["usable_size"].x), int(m["usable_size"].y), SteamAdapter.get_status_label()
		]

func _build_shell() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Top Header Bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)

	var title := Label.new()
	title.text = "🐱 桌面猫语 · OysterCat"
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_home_level_label = Label.new()
	_home_level_label.add_theme_color_override("font_color", Color("#38BDF8"))
	header.add_child(_home_level_label)

	_fish_label = Label.new()
	_fish_label.add_theme_color_override("font_color", Color("#FB923C"))
	header.add_child(_fish_label)

	_furball_label = Label.new()
	_furball_label.add_theme_color_override("font_color", Color("#C084FC"))
	header.add_child(_furball_label)

	var close_btn := Button.new()
	close_btn.text = "✕ 关闭"
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# 6 Tabs
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)

	_cats_box = _add_scroll_tab("我的猫咪")
	_shop_box = _add_scroll_tab("商店与猫窝")

	var studio := SkinStudioTab.new()
	studio.name = "捏猫工坊"
	_tabs.add_child(studio)

	_catpedia_box = _add_scroll_tab("图鉴与日记")
	_focus_box = _add_scroll_tab("成就与专注")
	_settings_box = _add_scroll_tab("设置与性能")

func _add_scroll_tab(tab_title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_title
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	_tabs.add_child(scroll)
	return vbox

func refresh_all() -> void:
	if GameManager.save_data.is_empty():
		return
	var rating := GameManager.get_home_rating()
	_home_level_label.text = "🏡 猫窝 Lv.%d (温馨度 %d · 收益 %.0f%%)" % [int(rating["level"]), int(rating["score"]), float(rating["passive_multiplier"]) * 100.0]
	_fish_label.text = "🐟 %d %s" % [int(GameManager.save_data["fish_coins"]), Loc.t("fish_unit")]
	_furball_label.text = "✨ %d %s" % [int(GameManager.save_data["magic_furballs"]), Loc.t("furball_unit")]
	_rebuild_cats_tab()
	_rebuild_shop_tab()
	_rebuild_catpedia_tab()
	_rebuild_focus_tab()
	_rebuild_settings_tab()

func _clear(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()

# --- Tab 1: My Cats ---

func _rebuild_cats_tab() -> void:
	_clear(_cats_box)
	var cats: Array = GameManager.save_data["cats"]

	# Daily Light Quests Strip (gives clear daily goals & instant rewards!)
	GameManager.ensure_daily_quests_fresh()
	var dq_list: Array = GameManager.save_data.get("daily_quests", {}).get("quests", [])
	if not dq_list.is_empty():
		_cats_box.add_child(_section_title("📋 今日猫窝轻任务（每日自动刷新，完成可领丰厚小鱼干）"))
		var dq_grid := GridContainer.new()
		dq_grid.columns = 3
		dq_grid.add_theme_constant_override("h_separation", 8)
		_cats_box.add_child(dq_grid)
		for q in dq_list:
			var qid := str(q["id"])
			var prog := int(q.get("progress", 0))
			var tgt := int(q.get("target", 1))
			var claimed := bool(q.get("claimed", false))
			var done := prog >= tgt
			var card := _make_card(Color("#1B2D24") if (done and not claimed) else Color("#1B2130"))
			var qv := VBoxContainer.new()
			qv.add_theme_constant_override("separation", 4)
			card.add_child(qv)
			var ql := Label.new()
			ql.text = "%s (%d/%d)" % [q["title"], prog, tgt]
			ql.add_theme_font_size_override("font_size", 12)
			qv.add_child(ql)
			var qd := Label.new()
			qd.text = "%s · +%d🐟" % [q["desc"], int(q["reward_fish"])]
			qd.add_theme_font_size_override("font_size", 11)
			qd.add_theme_color_override("font_color", Color("#94A3B8"))
			qv.add_child(qd)
			var qb := _make_btn("已领取 ✅" if claimed else ("🎁 领取奖励" if done else "进行中..."), func(): GameManager.claim_daily_quest(qid))
			qb.disabled = claimed or not done
			qv.add_child(qb)
			dq_grid.add_child(card)

	# Roster & Adopt Row
	var roster_row := HBoxContainer.new()
	roster_row.add_theme_constant_override("separation", 8)
	_cats_box.add_child(roster_row)

	for c in cats:
		var cid := str(c["id"])
		var btn := Button.new()
		var mark := "★ " if cid == GameManager.selected_cat_id else ""
		btn.text = "%s%s (%s)" % [mark, c["name"], "⌨️" if bool(c["is_typing_mode"]) else "🐾"]
		btn.pressed.connect(func():
			GameManager.selected_cat_id = cid
			refresh_all()
		)
		roster_row.add_child(btn)

	if cats.size() < GameManager.MAX_CATS:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roster_row.add_child(sp)
		_adopt_name_edit = LineEdit.new()
		_adopt_name_edit.placeholder_text = "新猫名字"
		_adopt_name_edit.custom_minimum_size = Vector2(110, 0)
		roster_row.add_child(_adopt_name_edit)
		_adopt_skin_opt = OptionButton.new()
		var skins := SkinSpec.built_in_skins()
		for i in range(skins.size()):
			_adopt_skin_opt.add_item(str(skins[i]["meta"]["display_name"]), i)
		roster_row.add_child(_adopt_skin_opt)
		var adopt_btn := Button.new()
		adopt_btn.text = "+ 领养 (%d🐟)" % GameManager.ADOPT_COST
		adopt_btn.pressed.connect(func():
			var s_idx := _adopt_skin_opt.selected
			var sid := str(skins[s_idx]["meta"]["id"])
			GameManager.adopt_new_cat(_adopt_name_edit.text, sid)
		)
		roster_row.add_child(adopt_btn)

	var cat := GameManager.get_selected_cat()
	if cat.is_empty():
		return
	var cid := str(cat["id"])
	var skin := SkinSpec.find_skin(str(cat["skin_id"]), GameManager.save_data["custom_skins"])
	var tags := " / ".join(Personality.trait_tags(cat["personality"]))
	var bond_lv := 1 + int(float(cat["growth"]["bond_points"]) / 100.0)

	var body_info := GameManager.get_cat_body_summary(cat)
	var info := Label.new()
	info.text = "%s  ·  品种：%s  ·  体型：%s (%s)  ·  性格：%s  ·  亲密度 Lv.%d  ·  捕鼠：%d胜/%d扑空" % [
		cat["name"], skin["meta"]["display_name"], body_info["full_label"], body_info["stage_label"], tags, bond_lv, int(cat["mice_caught"]), int(cat["mice_missed"])
	]
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color("#FDE68A"))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cats_box.add_child(info)

	# Action Buttons
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	_cats_box.add_child(acts)
	acts.add_child(_make_btn("🐟 喂猫粮 (8)", func(): GameManager.feed_cat(cid, false)))
	acts.add_child(_make_btn("🥫 金枪鱼罐头 (25)", func(): GameManager.feed_cat(cid, true)))
	acts.add_child(_make_btn("🤚 撸猫", func(): GameManager.pet_cat(cid)))
	acts.add_child(_make_btn("🪮 梳毛", func(): GameManager.groom_cat(cid)))
	if bool(cat["is_sick"]):
		acts.add_child(_make_btn("💊 喂药 (20)", func(): GameManager.give_medicine(cid)))
	acts.add_child(_make_btn("🐾 退出敲键盘" if bool(cat["is_typing_mode"]) else "⌨️ 趴桌敲键盘", func(): GameManager.toggle_typing_mode(cid)))

	# v6.0 Feline Somatotype & Dynamic BCS Profile Card
	var body_card := _make_card(Color("#1A2232"))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	body_card.add_child(bv)
	bv.add_child(_section_title("🐾 猫咪体型档案（CFA/TICA 骨骼构型 × 动态 BCS 体况 %.1f · %s）" % [float(body_info["bcs"]), body_info["bcs_label"]]))
	var bcs_pct := clampf((float(body_info["bcs"]) - 3.5) / 4.0 * 100.0, 0.0, 100.0)
	bv.add_child(_bar_row("BCS 体况", bcs_pct, Color("#38BDF8") if float(body_info["bcs"]) <= 5.65 else Color("#F59E0B")))

	var bt_row := HBoxContainer.new()
	bt_row.add_theme_constant_override("separation", 6)
	bv.add_child(bt_row)
	var cur_ovr := str(body_info["override"])
	var bt_specs := [
		["auto", "品种默认"],
		["sleek", "东方修长"],
		["balanced", "均衡矫健"],
		["cobby", "圆润短胖"],
		["plush", "橘座丰满"]
	]
	for spec in bt_specs:
		var bt_id := str(spec[0])
		var bt_lbl := str(spec[1]) + (" ✅" if cur_ovr == bt_id else "")
		var b_btn := _make_btn(bt_lbl, func(): GameManager.set_cat_body_type(cid, bt_id))
		b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt_row.add_child(b_btn)

	var demo_row := HBoxContainer.new()
	demo_row.add_theme_constant_override("separation", 6)
	bv.add_child(demo_row)
	var demo_lbl := Label.new()
	demo_lbl.text = "动作检阅："
	demo_lbl.add_theme_font_size_override("font_size", 11)
	demo_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	demo_row.add_child(demo_lbl)
	demo_row.add_child(_make_btn("🚶 优雅猫步", func(): GameManager.trigger_demo_action(cid, "walk")))
	demo_row.add_child(_make_btn("🏃 四脚冲刺", func(): GameManager.trigger_demo_action(cid, "run")))
	demo_row.add_child(_make_btn("☀️ 侧躺晒太阳", func(): GameManager.trigger_demo_action(cid, "sun_sprawl")))
	demo_row.add_child(_make_btn("🐾 仰躺露肚皮", func(): GameManager.trigger_demo_action(cid, "belly_bask")))
	demo_row.add_child(_make_btn("🦴 骨骼调试✅" if GameManager.motion_debug_enabled else "🦴 骨骼调试", func(): GameManager.toggle_motion_debug()))
	_cats_box.add_child(body_card)

	# Stats Columns
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	_cats_box.add_child(cols)

	var needs_col := VBoxContainer.new()
	needs_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	needs_col.add_child(_section_title("拓麻歌子实时状态"))
	needs_col.add_child(_bar_row("饱食度", float(cat["needs"]["hunger"]), Color("#FB923C")))
	needs_col.add_child(_bar_row("心情值", float(cat["needs"]["mood"]), Color("#F472B6")))
	needs_col.add_child(_bar_row("精力值", float(cat["needs"]["energy"]), Color("#4ADE80")))
	needs_col.add_child(_bar_row("清洁度", float(cat["needs"]["hygiene"]), Color("#38BDF8")))
	cols.add_child(needs_col)

	var growth_col := VBoxContainer.new()
	growth_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	growth_col.add_child(_section_title("成长属性（影响抓鼠与事件）"))
	growth_col.add_child(_bar_row("敏捷体能", float(cat["growth"]["agility"]), Color("#34D399")))
	growth_col.add_child(_bar_row("胆量值", float(cat["growth"]["courage"]), Color("#F87171")))
	growth_col.add_child(_bar_row("好奇心", float(cat["growth"]["curiosity"]), Color("#C084FC")))
	growth_col.add_child(_bar_row("亲密经验", fmod(float(cat["growth"]["bond_points"]), 100.0), Color("#FB7185")))
	cols.add_child(growth_col)

	# Five-axis Personality
	_cats_box.add_child(_section_title("五维性格基因雷达（-50 ~ +50）"))
	var p: Dictionary = cat["personality"]
	_cats_box.add_child(_bipolar_row("胆小敏感", "勇敢霸气", float(p["courage"])))
	_cats_box.add_child(_bipolar_row("高冷独立", "粘人撒娇", float(p["sociability"])))
	_cats_box.add_child(_bipolar_row("慵懒嗜睡", "多动跑酷", float(p["activity"])))
	_cats_box.add_child(_bipolar_row("谨慎保守", "鬼马好奇", float(p["curiosity"])))
	_cats_box.add_child(_bipolar_row("精致挑食", "干饭狂魔", float(p["appetite"])))

	# Quick Accessories Grid
	_cats_box.add_child(_section_title("快速穿搭（12 款骨骼挂载配饰）"))
	var acc_grid := GridContainer.new()
	acc_grid.columns = 4
	acc_grid.add_theme_constant_override("h_separation", 8)
	acc_grid.add_theme_constant_override("v_separation", 8)
	_cats_box.add_child(acc_grid)
	for acc in Catalogs.accessory_list():
		var aid := str(acc["id"])
		var owned := (GameManager.save_data["owned_accessories"] as Array).has(aid)
		var eq := (cat["accessories"] as Array).has(aid)
		var label := "%s %s" % [acc["name"], "✅" if eq else ("(佩戴)" if owned else "(%d🐟)" % int(acc["price"]))]
		var b := _make_btn(label, func(): GameManager.buy_or_toggle_accessory(aid, cid))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acc_grid.add_child(b)

# --- Tab 2: Shop & Home ---

func _rebuild_shop_tab() -> void:
	_clear(_shop_box)
	_shop_box.add_child(_section_title("猫窝家具商店（20 件交互与护肝自动化设施，摆放后桌面可水平拖拽位置）"))
	var f_grid := GridContainer.new()
	f_grid.columns = 3
	f_grid.add_theme_constant_override("h_separation", 10)
	f_grid.add_theme_constant_override("v_separation", 10)
	_shop_box.add_child(f_grid)

	var owned_f: Array = GameManager.save_data["owned_furniture"]
	for def in Catalogs.furniture_list():
		var fid := str(def["id"])
		var is_owned := owned_f.has(fid)
		var is_placed := GameManager.has_placed_def(fid)
		var card := _make_card()
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)
		var t := Label.new()
		t.text = "%s%s" % [def["name"], " [自动]" if (bool(def["auto_feed"]) or bool(def["auto_clean"])) else ""]
		t.add_theme_font_size_override("font_size", 13)
		v.add_child(t)
		var d := Label.new()
		d.text = str(def["desc"])
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_font_size_override("font_size", 11)
		d.add_theme_color_override("font_color", Color("#94A3B8"))
		v.add_child(d)
		var btn_txt := "收起" if is_placed else ("摆放到猫窝" if is_owned else "购买 (%d🐟)" % int(def["price"]))
		v.add_child(_make_btn(btn_txt, func(): GameManager.buy_or_toggle_furniture(fid)))
		f_grid.add_child(card)

	_shop_box.add_child(_section_title("原创 .ocskin 皮肤库（12 款内置品种 + 捏猫工坊自制皮肤）"))
	var s_grid := GridContainer.new()
	s_grid.columns = 3
	s_grid.add_theme_constant_override("h_separation", 10)
	s_grid.add_theme_constant_override("v_separation", 10)
	_shop_box.add_child(s_grid)

	var all_skins: Array = SkinSpec.built_in_skins() + GameManager.save_data["custom_skins"]
	var cur_cat := GameManager.get_selected_cat()
	var cur_cid := str(cur_cat.get("id", ""))
	for s in all_skins:
		var sid := str(s["meta"]["id"])
		var is_owned := (GameManager.save_data["owned_skins"] as Array).has(sid)
		var is_eq := str(cur_cat.get("skin_id", "")) == sid
		var card := _make_card()
		var v := VBoxContainer.new()
		card.add_child(v)
		var row := HBoxContainer.new()
		var swatch := ColorRect.new()
		swatch.color = Color(str(s["coat"]["base_color"]))
		swatch.custom_minimum_size = Vector2(18, 18)
		row.add_child(swatch)
		var nm := Label.new()
		nm.text = " %s [%s]" % [s["meta"]["display_name"], s["coat"]["pattern_type"]]
		row.add_child(nm)
		v.add_child(row)
		var desc := Label.new()
		desc.text = str(s["meta"].get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", Color("#94A3B8"))
		v.add_child(desc)
		var bt := "当前穿戴" if is_eq else ("换上皮肤" if is_owned else "解锁 (%d🐟)" % int(s["meta"]["unlock_price"]))
		var btn := _make_btn(bt, func(): GameManager.buy_or_apply_skin(sid, cur_cid))
		btn.disabled = is_eq
		v.add_child(btn)
		s_grid.add_child(card)

# --- Tab 4: Catpedia & Diary ---

func _rebuild_catpedia_tab() -> void:
	_clear(_catpedia_box)
	_catpedia_box.add_child(_section_title("🎲 全部 7 大桌面突发事件控制台（平时自动随机触发，可随时点击体验）"))
	var ev_grid := GridContainer.new()
	ev_grid.columns = 4
	ev_grid.add_theme_constant_override("h_separation", 8)
	ev_grid.add_theme_constant_override("v_separation", 8)
	_catpedia_box.add_child(ev_grid)
	ev_grid.add_child(_make_btn("🐭 桌面老鼠突袭", func(): GameManager.trigger_event("mouse_raid"); close_panel()))
	ev_grid.add_child(_make_btn("📦 空降神秘快递盒", func(): GameManager.trigger_event("mystery_box"); close_panel()))
	ev_grid.add_child(_make_btn("🦋 窗外飞蛾入侵", func(): GameManager.trigger_event("moth_flutter"); close_panel()))
	ev_grid.add_child(_make_btn("⚡ 全员疯狂跑酷", func(): GameManager.trigger_event("happy_zoomies"); close_panel()))
	ev_grid.add_child(_make_btn("⛈️ 雷雨天安抚事件", func(): GameManager.trigger_event("thunderstorm"); close_panel()))
	ev_grid.add_child(_make_btn("🐾 招引流浪猫访客", func(): GameManager.trigger_event("stray_visitor"); close_panel()))
	ev_grid.add_child(_make_btn("🎁 掉落专注惊喜礼", func(): GameManager.trigger_event("focus_gift"); close_panel()))

	# Catpedia 1: Breeds & Furniture Completion Summary + Grid
	var owned_skins: Array = GameManager.save_data["owned_skins"]
	var built_in_skins := SkinSpec.built_in_skins()
	var owned_f: Array = GameManager.save_data["owned_furniture"]
	_catpedia_box.add_child(_section_title("图鉴 ① 品种与家具图鉴（品种 %d/%d  |  家具 %d/%d）" % [
		owned_skins.size(), built_in_skins.size() + (GameManager.save_data["custom_skins"] as Array).size(),
		owned_f.size(), Catalogs.furniture_list().size()
	]))
	var breed_grid := GridContainer.new()
	breed_grid.columns = 4
	breed_grid.add_theme_constant_override("h_separation", 8)
	breed_grid.add_theme_constant_override("v_separation", 8)
	_catpedia_box.add_child(breed_grid)
	for sk in built_in_skins:
		var sid := str(sk["meta"]["id"])
		var u := owned_skins.has(sid)
		var card := _make_card(Color("#1F2937") if u else Color("#151A24"))
		var row := HBoxContainer.new()
		var sw := ColorRect.new()
		sw.color = Color(str(sk["coat"]["base_color"])) if u else Color("#334155")
		sw.custom_minimum_size = Vector2(14, 14)
		row.add_child(sw)
		var lb := Label.new()
		lb.text = " %s" % [sk["meta"]["display_name"] if u else "???"]
		lb.add_theme_font_size_override("font_size", 11)
		lb.add_theme_color_override("font_color", Color.WHITE if u else Color("#64748B"))
		row.add_child(lb)
		card.add_child(row)
		breed_grid.add_child(card)

	# Catpedia 2: Stray Visitors
	_catpedia_box.add_child(_section_title("图鉴 ② 流浪猫访客档案（投喂至好感 100% 自动收编）"))
	var stray_grid := GridContainer.new()
	stray_grid.columns = 3
	stray_grid.add_theme_constant_override("h_separation", 8)
	stray_grid.add_theme_constant_override("v_separation", 8)
	_catpedia_box.add_child(stray_grid)
	for st in Catalogs.stray_visitor_roster():
		var sid := str(st["id"])
		var recruited := (GameManager.save_data["stray_recruited"] as Array).has(sid)
		var bond := int(GameManager.save_data["stray_bonds"].get(sid, 0))
		var card := _make_card()
		var v := VBoxContainer.new()
		card.add_child(v)
		var l1 := Label.new()
		l1.text = "🐾 %s  %s" % [st["name"], "✅ 已收编" if recruited else ("好感 %d%%" % bond)]
		v.add_child(l1)
		var l2 := Label.new()
		l2.text = str(st["bio"])
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l2.add_theme_font_size_override("font_size", 11)
		l2.add_theme_color_override("font_color", Color("#94A3B8"))
		v.add_child(l2)
		stray_grid.add_child(card)

	# Catpedia 3: Trophies, Keepsakes & Postcards Wall
	var ks_owned: Dictionary = GameManager.save_data["keepsakes"]
	_catpedia_box.add_child(_section_title("图鉴 ③ 战利品、纪念品与明信片墙 (%d/%d)" % [ks_owned.size(), Catalogs.keepsake_catalog().size()]))
	var ks_grid := GridContainer.new()
	ks_grid.columns = 4
	ks_grid.add_theme_constant_override("h_separation", 8)
	ks_grid.add_theme_constant_override("v_separation", 8)
	_catpedia_box.add_child(ks_grid)
	for k in Catalogs.keepsake_catalog():
		var cnt := int(ks_owned.get(k["id"], 0))
		var card := _make_card()
		var l := Label.new()
		l.text = "%s %s\n%s" % [k["icon"] if cnt > 0 else "❓", k["name"] if cnt > 0 else "未发现藏品", ("已收藏 ×%d" % cnt) if cnt > 0 else str(k["source"])]
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color.WHITE if cnt > 0 else Color("#64748B"))
		card.add_child(l)
		ks_grid.add_child(card)

	# Postcards Wall
	var postcards: Array = GameManager.save_data.get("postcards", [])
	if not postcards.is_empty():
		var pc_card := _make_card(Color("#1F2534"))
		var pc_v := VBoxContainer.new()
		pc_card.add_child(pc_v)
		pc_v.add_child(_section_title("✉️ 街区旅行明信片收藏 (%d)" % postcards.size()))
		for pc in postcards:
			var pl := Label.new()
			pl.text = str(pc)
			pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pl.add_theme_font_size_override("font_size", 11)
			pl.add_theme_color_override("font_color", Color("#BAE6FD"))
			pc_v.add_child(pl)
		_catpedia_box.add_child(pc_card)

	# Photo Album Gallery (PRD v2.0 v0.5.0!)
	var snaps := SnapshotManager.list_snapshots()
	var album_header := HBoxContainer.new()
	album_header.add_child(_section_title("📷 桌面抓拍相册 (%d 张)" % snaps.size()))
	var sp_a := Control.new()
	sp_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_header.add_child(sp_a)
	album_header.add_child(_make_btn("📷 立刻抓拍一张", func():
		close_panel()
		GameManager.snapshot_requested.emit("手动抓拍的温馨瞬间 🐾")
	))
	album_header.add_child(_make_btn("📂 打开相册目录", func():
		SnapshotManager.ensure_dir()
		OS.shell_open(ProjectSettings.globalize_path(SnapshotManager.ALBUM_DIR))
	))
	_catpedia_box.add_child(album_header)

	if snaps.is_empty():
		var empty_l := Label.new()
		empty_l.text = "还没有抓拍照片～ 点击桌面右下角 📷 按钮，或在捕鼠成功时自动记录名场面！"
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", Color("#94A3B8"))
		_catpedia_box.add_child(empty_l)
	else:
		var snap_grid := GridContainer.new()
		snap_grid.columns = 3
		snap_grid.add_theme_constant_override("h_separation", 8)
		snap_grid.add_theme_constant_override("v_separation", 8)
		_catpedia_box.add_child(snap_grid)
		for i in range(mini(9, snaps.size())):
			var sn: Dictionary = snaps[i]
			var sid := str(sn.get("id", ""))
			var card := _make_card()
			var sv := VBoxContainer.new()
			sv.add_theme_constant_override("separation", 4)
			card.add_child(sv)
			var tex := SnapshotManager.load_thumbnail(str(sn.get("path", "")))
			if tex != null:
				var tr := TextureRect.new()
				tr.texture = tex
				tr.custom_minimum_size = Vector2(210, 105)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sv.add_child(tr)
			var cap := Label.new()
			cap.text = str(sn.get("caption", "桌面瞬间"))
			cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cap.add_theme_font_size_override("font_size", 11)
			sv.add_child(cap)
			var del_b := _make_btn("删除", func(): SnapshotManager.delete_snapshot(sid); refresh_all())
			sv.add_child(del_b)
			snap_grid.add_child(card)

	# Cat Diary
	_catpedia_box.add_child(_section_title("📖 猫咪自动成长日记（最新 25 条）"))
	var journal: Array = GameManager.save_data["journal"]
	for i in range(mini(25, journal.size())):
		var e: Dictionary = journal[i]
		var line := Label.new()
		line.text = "%s [%s] %s" % [e["icon"], e["cat_name"], e["message"]]
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_font_size_override("font_size", 12)
		_catpedia_box.add_child(line)

# --- Tab 5: Achievements & Focus + ASMR Mixer ---

func _rebuild_focus_tab() -> void:
	_clear(_focus_box)
	_focus_box.add_child(_section_title("🍅 番茄钟专注伴侣（专注期间小鱼干 ×1.5，自动切换趴桌敲键盘陪伴）"))
	var pomo_row := HBoxContainer.new()
	pomo_row.add_theme_constant_override("separation", 12)
	_focus_box.add_child(pomo_row)

	_pomo_time_label = Label.new()
	var secs := maxi(0, int(round(GameManager.pomo_remaining_sec)))
	_pomo_time_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	_pomo_time_label.add_theme_font_size_override("font_size", 28)
	_pomo_time_label.add_theme_color_override("font_color", Color("#FB923C") if GameManager.pomo_running else Color.WHITE)
	pomo_row.add_child(_pomo_time_label)

	if GameManager.pomo_running:
		pomo_row.add_child(_make_btn("停止专注", func(): GameManager.stop_pomodoro()))
	else:
		pomo_row.add_child(_make_btn("专注 15 分钟", func(): GameManager.start_pomodoro(15)))
		pomo_row.add_child(_make_btn("专注 25 分钟", func(): GameManager.start_pomodoro(25)))
		pomo_row.add_child(_make_btn("专注 45 分钟", func(): GameManager.start_pomodoro(45)))

	# 3-Channel Ambient Soundscape Mixer
	_focus_box.add_child(_section_title("🎧 沉浸式白噪音混音器（独立调节实时程序化合成音效）"))
	var s: Dictionary = GameManager.save_data["settings"]
	_focus_box.add_child(_ambient_slider("🐱 猫咪呼噜 ASMR", float(s["purr_vol"]), func(v: float):
		s["purr_vol"] = v
		AudioManager.set_ambient_volumes(v, float(s["rain_vol"]), float(s["fire_vol"]))
	))
	_focus_box.add_child(_ambient_slider("🌧️ 窗外细雨白噪音", float(s["rain_vol"]), func(v: float):
		s["rain_vol"] = v
		AudioManager.set_ambient_volumes(float(s["purr_vol"]), v, float(s["fire_vol"]))
	))
	_focus_box.add_child(_ambient_slider("🔥 壁炉噼啪柴火声", float(s["fire_vol"]), func(v: float):
		s["fire_vol"] = v
		AudioManager.set_ambient_volumes(float(s["purr_vol"]), float(s["rain_vol"]), v)
	))

	# 40 Achievements Wall
	var unlocked: Array = GameManager.save_data["unlocked_achievements"]
	_focus_box.add_child(_section_title("🏆 Steam 风格成就墙 (%d / %d)" % [unlocked.size(), Catalogs.achievement_list().size()]))
	var a_grid := GridContainer.new()
	a_grid.columns = 3
	a_grid.add_theme_constant_override("h_separation", 8)
	a_grid.add_theme_constant_override("v_separation", 8)
	_focus_box.add_child(a_grid)
	for ach in Catalogs.achievement_list():
		var is_u := unlocked.has(ach["id"])
		var card := _make_card(Color("#292517") if is_u else Color("#1B2130"))
		var l := Label.new()
		l.text = "%s %s (+%d🐟)\n%s" % ["🏆" if is_u else "🔒", ach["title"], int(ach["reward"]), ach["desc"]]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color("#FDE68A") if is_u else Color("#94A3B8"))
		card.add_child(l)
		a_grid.add_child(card)

# --- Tab 6: Settings & Performance ---

func _rebuild_settings_tab() -> void:
	_clear(_settings_box)
	var s: Dictionary = GameManager.save_data["settings"]

	_settings_box.add_child(_section_title("实时性能遥测与 Steamworks 状态"))
	_perf_label = Label.new()
	_perf_label.add_theme_color_override("font_color", Color("#34D399"))
	_settings_box.add_child(_perf_label)

	var hud_cb := CheckButton.new()
	hud_cb.text = "在桌面左上角显示实时性能监控 HUD（FPS / 内存）"
	hud_cb.button_pressed = bool(s.get("show_perf_hud", false))
	hud_cb.toggled.connect(func(on: bool): s["show_perf_hud"] = on; GameManager.save_now(); GameManager.state_changed.emit())
	_settings_box.add_child(hud_cb)

	var fps_cb := CheckButton.new()
	fps_cb.text = "省电模式（30 FPS，笔记本离电续航推荐）"
	fps_cb.button_pressed = bool(s.get("battery_saver_fps", false))
	fps_cb.toggled.connect(func(on: bool):
		s["battery_saver_fps"] = on
		WindowController.set_battery_saver(on)
		GameManager.save_now()
	)
	_settings_box.add_child(fps_cb)

	var sfx_cb := CheckButton.new()
	sfx_cb.text = "开启互动音效（喵叫、呼噜、机械键盘敲击、抓鼠音效）"
	sfx_cb.button_pressed = bool(s.get("sfx_enabled", true))
	sfx_cb.toggled.connect(func(on: bool): s["sfx_enabled"] = on; AudioManager.sfx_enabled = on; GameManager.save_now())
	_settings_box.add_child(sfx_cb)

	var perch_cb := CheckButton.new()
	perch_cb.text = "允许猫咪跳上活跃应用窗口顶边趴伏垂尾（macOS Window Probe）"
	perch_cb.button_pressed = bool(s.get("allow_window_perching", true))
	perch_cb.toggled.connect(func(on: bool): s["allow_window_perching"] = on; GameManager.save_now())
	_settings_box.add_child(perch_cb)

	var tod_row := HBoxContainer.new()
	var tod_l := Label.new()
	tod_l.text = "昼夜光影与阳光光斑："
	tod_row.add_child(tod_l)
	var tod_opt := OptionButton.new()
	var tods := ["auto", "morning", "afternoon", "sunset", "night"]
	var tod_labels := ["跟随系统时间", "清晨暖金光", "午后阳光光斑", "黄昏蜜桃余晖", "深夜静谧月光"]
	for i in range(tods.size()):
		tod_opt.add_item(tod_labels[i], i)
	tod_opt.selected = maxi(0, tods.find(str(s.get("time_of_day_override", "auto"))))
	tod_opt.item_selected.connect(func(idx: int):
		s["time_of_day_override"] = tods[idx]
		GameManager.save_now()
		GameManager.state_changed.emit()
	)
	tod_row.add_child(tod_opt)
	_settings_box.add_child(tod_row)

	# Custom Hotkeys (PRD v2.0 v0.5.0!)
	_settings_box.add_child(_section_title("⌨️ 全局快捷键自定义（组合键：⌘/Ctrl + Shift + 字母）"))
	var hk_grid := GridContainer.new()
	hk_grid.columns = 2
	hk_grid.add_theme_constant_override("h_separation", 14)
	hk_grid.add_theme_constant_override("v_separation", 6)
	_settings_box.add_child(hk_grid)
	hk_grid.add_child(_hotkey_picker("穿透模式 (Ghost Mode)", "hotkey_ghost", ["G", "T", "P", "X"]))
	hk_grid.add_child(_hotkey_picker("老板键隐藏/显示", "hotkey_boss", ["H", "B", "M", "Z"]))
	hk_grid.add_child(_hotkey_picker("一键桌面抓拍", "hotkey_snapshot", ["S", "C", "K", "F"]))
	hk_grid.add_child(_hotkey_picker("一键召回全部猫咪", "hotkey_recall", ["R", "D", "L", "W"]))

	var freq_row := HBoxContainer.new()
	var fl := Label.new()
	fl.text = "桌面突发事件频率："
	freq_row.add_child(fl)
	var freq_opt := OptionButton.new()
	var freqs := ["paused", "low", "standard", "lively"]
	var flabels := ["专注暂停", "低频（约20分钟）", "标准（约8分钟）", "热闹（约2分钟）"]
	for i in range(freqs.size()):
		freq_opt.add_item(flabels[i], i)
	freq_opt.selected = maxi(0, freqs.find(str(s.get("event_frequency", "standard"))))
	freq_opt.item_selected.connect(func(idx: int): s["event_frequency"] = freqs[idx]; GameManager.save_now())
	freq_row.add_child(freq_opt)
	_settings_box.add_child(freq_row)

	var lang_row := HBoxContainer.new()
	var ll := Label.new()
	ll.text = "界面语言 / Language："
	lang_row.add_child(ll)
	lang_row.add_child(_make_btn("简体中文", func(): s["language"] = "zh"; Loc.set_language("zh"); GameManager.save_now()))
	lang_row.add_child(_make_btn("English", func(): s["language"] = "en"; Loc.set_language("en"); GameManager.save_now()))
	_settings_box.add_child(lang_row)

	# Multi-monitor switcher
	var screen_cnt := 1 if DisplayServer.get_name() == "headless" else DisplayServer.get_screen_count()
	if screen_cnt > 1:
		var m_row := HBoxContainer.new()
		var ml := Label.new()
		ml.text = "显示屏幕："
		m_row.add_child(ml)
		for idx in range(screen_cnt):
			m_row.add_child(_make_btn("显示器 %d" % (idx + 1), func(): WindowController.set_screen_index(idx)))
		_settings_box.add_child(m_row)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 10)
	bottom_row.add_child(_make_btn("💾 立即保存存档", func(): GameManager.save_now(); GameManager.push_toast("存档已保存", "本地备份与 Steam Cloud 适配同步完成", "#22C55E")))
	bottom_row.add_child(_make_btn("🎓 重播新手引导", func(): GameManager.save_data["onboarding_step"] = 0; close_panel(); GameManager.state_changed.emit()))
	bottom_row.add_child(_make_btn("⚠️ 重置存档", func(): GameManager.reset_save()))
	bottom_row.add_child(_make_btn("退出应用", func(): close_panel(); WindowController.request_clean_quit()))
	_settings_box.add_child(bottom_row)

# --- UI Helpers ---

func _section_title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color("#E2E8F0"))
	return l

func _make_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func():
		if AudioManager != null:
			AudioManager.play_sfx("click")
		cb.call()
	)
	return b

func _make_card(bg: Color = Color("#1B2130")) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(10)
	st.set_content_margin_all(10)
	st.border_color = Color("#2D3748")
	st.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", st)
	return p

func _bar_row(title: String, val: float, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(72, 0)
	lbl.add_theme_font_size_override("font_size", 12)
	row.add_child(lbl)
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.value = clampf(val, 0.0, 100.0)
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(6)
	pb.add_theme_stylebox_override("fill", fill)
	row.add_child(pb)
	var num := Label.new()
	num.text = "%d" % int(round(val))
	num.custom_minimum_size = Vector2(30, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(num)
	return row

func _bipolar_row(left_t: String, right_t: String, val: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = left_t
	l.custom_minimum_size = Vector2(78, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#94A3B8"))
	row.add_child(l)
	var pb := ProgressBar.new()
	pb.min_value = -50
	pb.max_value = 50
	pb.value = clampf(val, -50.0, 50.0)
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.custom_minimum_size = Vector2(0, 10)
	row.add_child(pb)
	var r := Label.new()
	r.text = right_t
	r.custom_minimum_size = Vector2(78, 0)
	r.add_theme_font_size_override("font_size", 11)
	r.add_theme_color_override("font_color", Color("#94A3B8"))
	row.add_child(r)
	return row

func _ambient_slider(title: String, initial: float, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = initial
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	row.add_child(s)
	return row

func _hotkey_picker(title: String, setting_key: String, choices: Array[String]) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title + "：⌘⇧"
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	var opt := OptionButton.new()
	for i in range(choices.size()):
		opt.add_item(choices[i], i)
	var cur := str(GameManager.save_data["settings"].get(setting_key, choices[0]))
	opt.selected = maxi(0, choices.find(cur))
	opt.item_selected.connect(func(idx: int):
		GameManager.save_data["settings"][setting_key] = choices[idx]
		GameManager.save_now()
	)
	row.add_child(opt)
	return row
