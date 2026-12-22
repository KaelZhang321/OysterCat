class_name FurnitureForeground2D
extends Node2D

## Front Occlusion Layer rendered IN FRONT of cats so cats truly nest INSIDE cardboard boxes,
## curl snugly inside cozy beds, and tuck under the warm kotatsu blanket!

const INK := Color("#4A3528")
var floor_y: float = 800.0

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var placed_list: Array = GameManager.save_data.get("placed_furniture", [])
	for item in placed_list:
		var def := Catalogs.find_furniture(str(item["def_id"]))
		if def.is_empty():
			continue
		var fid := str(def["id"])
		var w := float(def.get("w", 76.0))
		var h := float(def.get("h", 48.0))
		var x := float(item["x"])
		var r := Rect2(Vector2(x - w * 0.5, floor_y - h), Vector2(w, h))

		match fid:
			"cardboard_box":
				var box := Rect2(r.position.x + 6, r.position.y + 15, r.size.x - 12, r.size.y - 17)
				draw_rect(box, Color("#D7A97C"), true)
				draw_rect(Rect2(box.position.x, box.position.y, box.size.x, 5), Color("#E6C098"), true)
				draw_rect(box, INK, false, 2.2)
				# Packing tape & cute stamped paw emblem
				draw_rect(Rect2(box.get_center().x - 8, box.position.y, 16, 13), Color("#F2DEC4", 0.85), true)
				var pc := box.get_center() + Vector2(0, 5)
				draw_circle(pc, 4.2, Color("#855B34", 0.48))
				for dx in [-4.5, 0.0, 4.5]:
					draw_circle(pc + Vector2(dx, -5.2 + absf(dx) * 0.25), 1.7, Color("#855B34", 0.48))

			"cozy_bed":
				var cx := r.get_center().x
				var lip := CatRig2D._ellipse_points(Vector2(cx, r.end.y - 8), r.size.x * 0.45, 7.8, 18)
				draw_colored_polygon(lip, Color("#FDE68A", 0.94))
				draw_arc(Vector2(cx, r.end.y - 10), r.size.x * 0.44, 0.08 * PI, 0.92 * PI, 16, INK, 1.8, true)

			"food_bowl", "outdoor_dish":
				var cx_b := r.get_center().x
				var tint := Color("#F9A8D4") if fid == "outdoor_dish" else Color("#7DD3FC")
				var shade := Color("#DB2777") if fid == "outdoor_dish" else Color("#0284C7")
				var poly := PackedVector2Array([
					Vector2(r.position.x + 5, r.end.y - 3),
					Vector2(r.end.x - 5, r.end.y - 3),
					Vector2(r.end.x - 9, r.end.y - 16),
					Vector2(r.position.x + 9, r.end.y - 16)
				])
				draw_colored_polygon(poly, tint)
				draw_line(Vector2(r.position.x + 12, r.end.y - 12), Vector2(cx_b - 4, r.end.y - 12), Color(1, 1, 1, 0.58), 2.0, true)
				draw_polyline(poly + PackedVector2Array([poly[0]]), INK, 1.9, true)
				draw_circle(Vector2(cx_b, r.end.y - 8.5), 2.8, shade)

			"kotatsu":
				draw_rect(Rect2(r.position.x + 4, r.end.y - 22, r.size.x - 8, 20), Color("#F87171", 0.96), true)
				draw_rect(Rect2(r.position.x + 4, r.end.y - 22, r.size.x - 8, 20), INK, false, 1.8)
				draw_rect(Rect2(r.position.x + 10, r.end.y - 42, r.size.x - 20, 9), Color("#DFB78C"), true)
				draw_rect(Rect2(r.position.x + 10, r.end.y - 42, r.size.x - 20, 9), INK, false, 1.6)
