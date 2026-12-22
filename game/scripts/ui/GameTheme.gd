class_name GameTheme
extends RefCounted

## Custom Cozy Dark-Amber Indie Game UI Theme (replaces default flat engine gray controls).

static func build() -> Theme:
	var th := Theme.new()

	# Buttons (Warm rounded pills with hover/pressed highlights)
	th.set_stylebox("normal", "Button", _box(Color("#242C3D"), Color("#3B4761"), 1, 9, 10, 6))
	th.set_stylebox("hover", "Button", _box(Color("#323D54"), Color("#F59E0B"), 1, 9, 10, 6))
	th.set_stylebox("pressed", "Button", _box(Color("#D97706"), Color("#FDE68A"), 1, 9, 10, 6))
	th.set_stylebox("disabled", "Button", _box(Color("#1A202D"), Color("#263042"), 1, 9, 10, 6))
	th.set_color("font_color", "Button", Color("#F1F5F9"))
	th.set_color("font_hover_color", "Button", Color("#FEF3C7"))
	th.set_color("font_pressed_color", "Button", Color("#FFFBEB"))
	th.set_color("font_disabled_color", "Button", Color("#64748B"))

	# TabContainer (Cozy amber-accented tabs)
	th.set_stylebox("panel", "TabContainer", _box(Color("#161B26"), Color("#293245"), 1, 12, 8, 8))
	th.set_stylebox("tab_selected", "TabContainer", _box(Color("#2B354B"), Color("#F59E0B"), 2, 8, 12, 6))
	th.set_stylebox("tab_unselected", "TabContainer", _box(Color("#1A202E"), Color("#283142"), 1, 8, 12, 6))
	th.set_stylebox("tab_hovered", "TabContainer", _box(Color("#242D40"), Color("#64748B"), 1, 8, 12, 6))
	th.set_color("font_selected_color", "TabContainer", Color("#FDE68A"))
	th.set_color("font_unselected_color", "TabContainer", Color("#94A3B8"))

	# ProgressBar
	th.set_stylebox("background", "ProgressBar", _box(Color("#0F131C"), Color("#273042"), 1, 6, 0, 0))
	th.set_stylebox("fill", "ProgressBar", _box(Color("#F59E0B"), Color("#F59E0B"), 0, 6, 0, 0))

	# LineEdit & OptionButton
	th.set_stylebox("normal", "LineEdit", _box(Color("#0F141E"), Color("#334155"), 1, 8, 8, 5))
	th.set_stylebox("focus", "LineEdit", _box(Color("#131A27"), Color("#F59E0B"), 2, 8, 8, 5))
	th.set_color("font_color", "LineEdit", Color("#F8FAFC"))

	# PopupMenu
	th.set_stylebox("panel", "PopupMenu", _box(Color("#161C28", 0.96), Color("#F59E0B", 0.65), 1, 10, 6, 6))
	th.set_stylebox("hover", "PopupMenu", _box(Color("#2A344B"), Color("#F59E0B", 0.5), 1, 6, 6, 4))
	th.set_color("font_color", "PopupMenu", Color("#F1F5F9"))
	th.set_color("font_hover_color", "PopupMenu", Color("#FDE68A"))

	return th

static func _box(bg: Color, border: Color, bw: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st
