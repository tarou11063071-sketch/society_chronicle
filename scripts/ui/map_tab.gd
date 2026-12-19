class_name MapTab
extends Control
## マップタブ（ホームにも埋め込む）。左に2Dマップ、右に選んだ都市のパネル。

var state: Dictionary = {}
var map_view: MapView
var _panel_box: VBoxContainer
var _title: String


func _init(title: String = "国土マップ") -> void:
	_title = title
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 12)
	add_child(h)
	var map_card := UiTheme.card(10)
	map_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(map_card)
	var mv := VBoxContainer.new()
	map_card.add_child(mv)
	mv.add_child(UiTheme.heading(_title))
	map_view = MapView.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.city_selected.connect(_on_city_selected)
	mv.add_child(map_view)
	mv.add_child(UiTheme.sub_label("都市をクリックすると右に詳細が出ます。丸の大きさは人口です。"))
	var side := UiTheme.card()
	side.custom_minimum_size = Vector2(300, 0)
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(side)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	_panel_box = VBoxContainer.new()
	_panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_box.add_theme_constant_override("separation", 6)
	sc.add_child(_panel_box)


func refresh(s: Dictionary) -> void:
	state = s
	var cities: Array = s.get("cities", [])
	if map_view.selected_id < 0 or map_view.selected_id >= cities.size():
		map_view.selected_id = int(s["player"].get("city_id", 0)) if cities.size() > 0 else -1
	map_view.set_state(s)
	_build_panel()


func _on_city_selected(_id: int) -> void:
	_build_panel()


func _build_panel() -> void:
	for c in _panel_box.get_children():
		c.queue_free()
	var cities: Array = state.get("cities", [])
	var id := map_view.selected_id
	if id < 0 or id >= cities.size():
		_panel_box.add_child(UiTheme.sub_label("都市を選んでください"))
		return
	var c: Dictionary = cities[id]
	_panel_box.add_child(UiTheme.heading(str(c["name"]), 22))
	var region_name := ""
	for r in state.get("regions", []):
		if int(r["id"]) == int(c["region_id"]):
			region_name = str(r["name"])
	_panel_box.add_child(UiTheme.kv_row("地方区分", region_name))
	_panel_box.add_child(UiTheme.kv_row("人口", UiTheme.fmt_num(int(c["pop"])) + "人"))
	_panel_box.add_child(UiTheme.kv_row("失業率", "%.1f%%" % float(c["unemployment"])))
	_panel_box.add_child(UiTheme.kv_row("犯罪率", "%.1f（指数）" % float(c["crime"])))
	_panel_box.add_child(UiTheme.kv_row("地価", UiTheme.fmt_num(int(c["land_price"])) + "円/㎡"))
	if int(state["player"].get("city_id", -1)) == id:
		_panel_box.add_child(UiTheme.label("あなたの住む都市", 13, UiTheme.GOLD, true))
	_panel_box.add_child(HSeparator.new())
	_panel_box.add_child(UiTheme.label("産業構成", 15, UiTheme.NAVY, true))
	for s in GameState.SECTORS:
		var row := HBoxContainer.new()
		var l := UiTheme.sub_label(GameState.SECTOR_NAMES[s], 13)
		l.custom_minimum_size = Vector2(90, 0)
		row.add_child(l)
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.value = int(c["industry"].get(s, 0))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var v := UiTheme.label("%d%%" % int(c["industry"].get(s, 0)), 13)
		v.custom_minimum_size = Vector2(44, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		_panel_box.add_child(row)
	_panel_box.add_child(HSeparator.new())
	_panel_box.add_child(UiTheme.label("政党支持（この都市）", 15, UiTheme.NAVY, true))
	var sup := city_support(state, id)
	for p in state.get("parties", []):
		var pid := int(p["id"])
		_panel_box.add_child(UiTheme.kv_row(str(p["name"]), "%.1f%%" % float(sup.get(pid, 0.0))))


## 都市ごとの政党支持（全国の支持率に、都市と政党の組み合わせで決まる偏りを掛けたもの。乱数は使わない）
static func city_support(s: Dictionary, city_id: int) -> Dictionary:
	var out := {}
	var total := 0.0
	for p in s.get("parties", []):
		var pid := int(p["id"])
		var h := float(((city_id + 1) * 7919 + (pid + 1) * 104729) % 1000) / 1000.0
		var v := float(p["support"]) * (0.7 + 0.6 * h)
		out[pid] = v
		total += v
	if total > 0.0:
		for k in out:
			out[k] = out[k] * 100.0 / total
	return out
