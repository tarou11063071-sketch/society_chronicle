class_name MapView
extends Control
## 2Dマップ。海・陸地・地方区分・都市を _draw() で描く。都市クリックで city_selected。

signal city_selected(city_id: int)

const ASPECT := 1.6
const TEX_W := 160
const TEX_H := 100
const SEA := Color("a9c8e0")
const FOREIGN := Color("d9d4cc")
const COAST := Color("5b7a99")
const FRAME := Color("e9edf1")
const MAX_LABELS := 12
const REGION_TINTS := ["dfe8d0", "e8e0c8", "d6e4e0", "e6d8d8", "dcd6e8", "e8e6cc", "d0e0d6", "e4dcd0", "d8e2ea", "e0e8d8", "ead8e0", "d8d8cc"]

var state: Dictionary = {}
var selected_id := -1
var _tex: ImageTexture = null
var _tex_key := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	custom_minimum_size = Vector2(320, 200)


func set_state(s: Dictionary) -> void:
	state = s
	var cities: Array = s.get("cities", [])
	var key := "%s/%d/%d" % [str(s.get("seed", 0)), cities.size(), s.get("regions", []).size()]
	if not cities.is_empty():
		key += "/%s/%s" % [str(cities[0]["x"]), str(cities[0]["y"])]
	if key != _tex_key:
		_tex_key = key
		_build_texture()
	queue_redraw()


func _outside_color() -> Color:
	return FOREIGN if str(state.get("map", {}).get("terrain", "")) == "内陸" else SEA


## 陸地と地方区分の塗り分けを小さな画像にする（都市ごとのボロノイ＝都市の地方の色）
func _build_texture() -> void:
	var cities: Array = state.get("cities", [])
	if cities.is_empty():
		_tex = null
		return
	var poly := GameState.polygon_of(state)
	var img := Image.create_empty(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	var regions := PackedInt32Array()
	regions.resize(TEX_W * TEX_H)
	var cpos := []
	var creg := []
	for c in cities:
		cpos.append(Vector2(float(c["x"]) * ASPECT, float(c["y"])))
		creg.append(int(c["region_id"]))
	for j in range(TEX_H):
		for i in range(TEX_W):
			var p := Vector2((float(i) + 0.5) / TEX_W, (float(j) + 0.5) / TEX_H)
			var r := -1
			if Geometry2D.is_point_in_polygon(p, poly):
				var pa := Vector2(p.x * ASPECT, p.y)
				var best := 1.0e9
				for k in range(cpos.size()):
					var d: float = pa.distance_squared_to(cpos[k])
					if d < best:
						best = d
						r = creg[k]
			regions[j * TEX_W + i] = r
	var outside := _outside_color()
	for j in range(TEX_H):
		for i in range(TEX_W):
			var r := regions[j * TEX_W + i]
			if r < 0:
				img.set_pixel(i, j, outside)
				continue
			var col := Color(REGION_TINTS[r % REGION_TINTS.size()])
			var edge := false
			if i + 1 < TEX_W and regions[j * TEX_W + i + 1] >= 0 and regions[j * TEX_W + i + 1] != r:
				edge = true
			if j + 1 < TEX_H and regions[(j + 1) * TEX_W + i] >= 0 and regions[(j + 1) * TEX_W + i] != r:
				edge = true
			img.set_pixel(i, j, col.darkened(0.35) if edge else col)
	_tex = ImageTexture.create_from_image(img)


## 地図を描く範囲（横長1.6:1をコントロール内に収める）
func map_rect() -> Rect2:
	var avail := size - Vector2(16, 16)
	var w := avail.x
	var h := w / ASPECT
	if h > avail.y:
		h = avail.y
		w = h * ASPECT
	return Rect2((size - Vector2(w, h)) / 2.0, Vector2(maxf(w, 1.0), maxf(h, 1.0)))


func to_screen(x: float, y: float) -> Vector2:
	var r := map_rect()
	return r.position + Vector2(x * r.size.x, y * r.size.y)


func _city_radius(pop: int, max_pop: int) -> float:
	return 4.0 + sqrt(float(pop) / float(maxi(max_pop, 1))) * 14.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FRAME)
	var r := map_rect()
	draw_rect(r, _outside_color())
	var cities: Array = state.get("cities", [])
	if cities.is_empty():
		return
	if _tex != null:
		draw_texture_rect(_tex, r, false)
	# 海岸線（国境）
	var pts := PackedVector2Array()
	for p in state.get("map", {}).get("land", []):
		pts.append(to_screen(float(p[0]), float(p[1])))
	if pts.size() >= 3:
		pts.append(pts[0])
		draw_polyline(pts, COAST, 2.0, true)
	var font := get_theme_default_font()
	# 地方名（所属都市の重心）
	var sums := {}
	for c in cities:
		var rid := int(c["region_id"])
		if not sums.has(rid):
			sums[rid] = [Vector2.ZERO, 0]
		sums[rid][0] += Vector2(float(c["x"]), float(c["y"]))
		sums[rid][1] += 1
	for reg in state.get("regions", []):
		var rid := int(reg["id"])
		if sums.has(rid) and state.get("regions", []).size() > 1 and state.get("regions", []).size() <= 8:
			var center: Vector2 = sums[rid][0] / float(sums[rid][1])
			var sp := to_screen(center.x, center.y) + Vector2(-30, 34)
			draw_string(font, sp, str(reg["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.25, 0.3, 0.35, 0.6))
	# 都市（名前は人口上位と選択中の都市だけ。都市は人口順に並んでいる）
	var max_pop := 1
	for c in cities:
		max_pop = maxi(max_pop, int(c["pop"]))
	for idx in range(cities.size() - 1, -1, -1):
		var c: Dictionary = cities[idx]
		var pos := to_screen(float(c["x"]), float(c["y"]))
		var rad := _city_radius(int(c["pop"]), max_pop)
		var sel := int(c["id"]) == selected_id
		draw_circle(pos, rad + 2.0, Color.WHITE)
		draw_circle(pos, rad, UiTheme.GOLD if sel else UiTheme.NAVY)
		if sel:
			draw_arc(pos, rad + 5.0, 0.0, TAU, 32, UiTheme.RED, 2.0, true)
		if idx >= MAX_LABELS and not sel:
			continue
		var tp := pos + Vector2(rad + 4.0, 5.0)
		draw_string(font, tp + Vector2(1, 1), str(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))
		draw_string(font, tp, str(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := city_at(event.position)
		if id >= 0:
			selected_id = id
			queue_redraw()
			city_selected.emit(id)
		accept_event()


## クリック位置から最寄りの都市（遠すぎるときは -1）
func city_at(pos: Vector2) -> int:
	var best := -1
	var best_d := 1.0e9
	for c in state.get("cities", []):
		var d := pos.distance_to(to_screen(float(c["x"]), float(c["y"])))
		if d < best_d:
			best_d = d
			best = int(c["id"])
	if best_d > 60.0:
		return -1
	return best


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
