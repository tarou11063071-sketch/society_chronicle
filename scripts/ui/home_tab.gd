class_name HomeTab
extends Control
## ホーム（ダッシュボード）。上に国の主要数値、下に地図と、プレイヤー・議会・最近の出来事のカード。

var _root: VBoxContainer


func _init() -> void:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_root = VBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 12)
	sc.add_child(_root)


func refresh(state: Dictionary) -> void:
	for c in _root.get_children():
		c.queue_free()
	var n: Dictionary = state["nation"]
	# 主要数値
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	_root.add_child(stats)
	stats.add_child(_stat_card("人口", UiTheme.fmt_num(int(n["population"])) + "人"))
	stats.add_child(_stat_card("GDP（年）", UiTheme.fmt_yen_short(float(n["gdp"]))))
	stats.add_child(_stat_card("失業率", "%.1f%%" % float(n["unemployment"])))
	stats.add_child(_stat_card("物価上昇率", "%.1f%%" % float(n["inflation"])))
	stats.add_child(_stat_card("内閣支持率", "%.1f%%" % float(n["approval"])))
	stats.add_child(_stat_card("政府債務", UiTheme.fmt_yen_short(float(n["debt"]))))
	# 政治のカード
	if typeof(state.get("policy", {}).get("score")) == TYPE_DICTIONARY:
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 12)
		_root.add_child(prow)
		prow.add_child(_stat_card("内閣支持率", "%.1f%%" % float(n["approval"])))
		prow.add_child(_stat_card("与党議席", "%s／%s" % [UiTheme.fmt_num(Politics.ruling_seats(state)), UiTheme.fmt_num(Politics.total_seats(state))]))
		prow.add_child(_recent_bill_card(state))
		prow.add_child(_score_card(state))
	# 地図＋右カラム
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_root.add_child(row)
	var map_tab := MapTab.new("国土マップ")
	map_tab.custom_minimum_size = Vector2(0, 560)
	map_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_tab.size_flags_stretch_ratio = 2.2
	row.add_child(map_tab)
	map_tab.refresh(state)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	row.add_child(col)
	col.add_child(_player_card(state))
	col.add_child(_parliament_card(state))
	# 最近の出来事
	_root.add_child(_log_card(state))


func _stat_card(title: String, value: String) -> PanelContainer:
	var c := UiTheme.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UiTheme.sub_label(title, 13))
	var val := UiTheme.big_value(value, 22)
	val.clip_text = true
	v.add_child(val)
	return c


func _player_card(state: Dictionary) -> PanelContainer:
	var p: Dictionary = state["player"]
	var c := UiTheme.card()
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UiTheme.heading("あなた"))
	var city_name := ""
	var cities: Array = state["cities"]
	if int(p["city_id"]) >= 0 and int(p["city_id"]) < cities.size():
		city_name = str(cities[int(p["city_id"])]["name"])
	v.add_child(UiTheme.kv_row("名前", "%s（%d歳・%s）" % [p["name"], int(p["age"]), p["gender"]]))
	v.add_child(UiTheme.kv_row("職業", str(p["job"])))
	v.add_child(UiTheme.kv_row("住まい", city_name))
	v.add_child(UiTheme.kv_row("所持金", UiTheme.fmt_money(float(p["cash"])), UiTheme.NAVY))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	v.add_child(grid)
	for k in GameState.SKILL_KEYS:
		grid.add_child(UiTheme.label("%s %d" % [GameState.SKILL_NAMES[k], int(p["skills"][k])], 13, UiTheme.SUB))
	return c


func _parliament_card(state: Dictionary) -> PanelContainer:
	var c := UiTheme.card()
	var v := VBoxContainer.new()
	c.add_child(v)
	var seats: int = state["config"]["election"]["seats"]
	v.add_child(UiTheme.heading("議会（定数%s）" % UiTheme.fmt_num(seats)))
	for p in state["parties"]:
		var row := HBoxContainer.new()
		var name_l := UiTheme.label(str(p["name"]) + ("（与党）" if bool(p["is_ruling"]) else ""), 14, UiTheme.RED if bool(p["is_ruling"]) else UiTheme.TEXT, bool(p["is_ruling"]))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		row.add_child(UiTheme.label("%s議席" % UiTheme.fmt_num(int(p["seats"])), 14))
		var sup := UiTheme.sub_label("支持 %.1f%%" % float(p["support"]), 13)
		sup.custom_minimum_size = Vector2(96, 0)
		sup.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(sup)
		v.add_child(row)
	if not GameState.has_elections(state["config"]):
		v.add_child(UiTheme.sub_label("この政体では選挙が行われません"))
	return c


func _log_card(state: Dictionary) -> PanelContainer:
	var c := UiTheme.card()
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UiTheme.heading("最近の出来事"))
	var entries: Array = state["log"]
	var start := maxi(0, entries.size() - 12)
	for i in range(entries.size() - 1, start - 1, -1):
		var e: Dictionary = entries[i]
		var row := HBoxContainer.new()
		var d := UiTheme.sub_label(UiTheme.fmt_date(int(e["year"]), int(e["month"])), 13)
		d.custom_minimum_size = Vector2(90, 0)
		row.add_child(d)
		row.add_child(UiTheme.label(str(e["text"]), 14))
		v.add_child(row)
	return c


func _recent_bill_card(state: Dictionary) -> PanelContainer:
	var c := UiTheme.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = 1.6
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UiTheme.sub_label("直近の法案", 13))
	var bills: Array = state["policy"].get("bills", [])
	if bills.is_empty():
		v.add_child(UiTheme.label("まだありません", 15, UiTheme.SUB))
		return c
	var b: Dictionary = bills[bills.size() - 1]
	var t := UiTheme.label(str(b["title"]), 16, UiTheme.TEXT, true)
	t.clip_text = true
	v.add_child(t)
	var st := str(b["status"])
	if st == "審議中":
		st += "（%s）" % b["stage"]
	var d := UiTheme.sub_label("%s・%s" % [st, b["detail"]], 13)
	d.clip_text = true
	v.add_child(d)
	return c


func _score_card(state: Dictionary) -> PanelContainer:
	var c := UiTheme.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = 1.6
	var v := VBoxContainer.new()
	c.add_child(v)
	v.add_child(UiTheme.sub_label("政策スコア", 13))
	var score: Dictionary = state["policy"]["score"]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	for k in ["支持", "歳入", "歳出", "景気"]:
		var val := float(score.get(k, 0.0))
		h.add_child(UiTheme.label("%s %s" % [k, PolicyMath.signed(val) if absf(val) >= 0.005 else "0"], 16, PoliticsTab.signed_color(val), true))
	return c
