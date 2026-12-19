class_name BillDialog
extends Control
## 法案提出の画面（政治タブの上に重ねて表示する）。
## 分野 → 方向 → 政策を検索 → つまみ → 政策オプション → 5つのスイッチ → 10指標のプレビュー → 提出
## 議員でないときは「議員に働きかける」（政党を選び、成功率＝政治力）。

var tab: PoliticsTab = null
var _state: Dictionary = {}
var _fields: Array = []
var _list: Array = []
var policy: Dictionary = {}
var value := 0.0

var _ob_field: OptionButton
var _ob_dir: OptionButton
var _search: LineEdit
var _items: ItemList
var _knob_info: Label
var _slider: HSlider
var _value_label: Label
var _opt_box: VBoxContainer
var _opt1: OptionButton = null
var _opt2: OptionButton = null
var _ob_pace: OptionButton
var _ob_funding: OptionButton
var _ob_scope: OptionButton
var _cb_sunset: CheckBox
var _ob_rider: OptionButton
var _preview_grid: GridContainer
var _kind_label: Label
var _status: Label
var _ob_party: OptionButton = null
var _party_ids: Array = []
var _submit: Button


func _init(owner_tab: PoliticsTab = null) -> void:
	tab = owner_tab
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiTheme.card(18)
	panel.custom_minimum_size = Vector2(980, 700)
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	outer.add_child(UiTheme.heading("法案を提出する", 20))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var cols := HBoxContainer.new()
	cols.custom_minimum_size = Vector2(930, 0)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	sc.add_child(cols)
	# 左: 政策を選ぶ
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	left.add_child(UiTheme.label("1. 分野", 14, UiTheme.NAVY, true))
	_ob_field = OptionButton.new()
	left.add_child(_ob_field)
	left.add_child(UiTheme.label("2. 方向", 14, UiTheme.NAVY, true))
	_ob_dir = OptionButton.new()
	_ob_dir.fit_to_longest_item = false
	_ob_dir.clip_text = true
	left.add_child(_ob_dir)
	left.add_child(UiTheme.label("3. 政策を検索", 14, UiTheme.NAVY, true))
	_search = LineEdit.new()
	_search.placeholder_text = "政策名の一部（空欄なら全部）"
	left.add_child(_search)
	_items = ItemList.new()
	_items.custom_minimum_size = Vector2(0, 230)
	_items.add_theme_stylebox_override("panel", UiTheme.flat(Color.WHITE, 6, UiTheme.LINE, 1))
	_items.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_items.add_theme_stylebox_override("selected", UiTheme.flat(Color("dde6f2"), 4))
	_items.add_theme_stylebox_override("selected_focus", UiTheme.flat(Color("dde6f2"), 4))
	_items.add_theme_stylebox_override("hovered", UiTheme.flat(Color("f0f3f8"), 4))
	_items.add_theme_color_override("font_color", UiTheme.TEXT)
	_items.add_theme_color_override("font_selected_color", UiTheme.NAVY)
	_items.add_theme_color_override("font_hovered_color", UiTheme.TEXT)
	_items.add_theme_color_override("guide_color", Color("eef1f5"))
	left.add_child(_items)
	left.add_child(UiTheme.label("4. つまみ", 14, UiTheme.NAVY, true))
	_knob_info = UiTheme.sub_label("", 13)
	_knob_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_knob_info)
	var kh := HBoxContainer.new()
	left.add_child(kh)
	_slider = HSlider.new()
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.custom_minimum_size = Vector2(0, 24)
	kh.add_child(_slider)
	_value_label = UiTheme.label("", 15, UiTheme.NAVY, true)
	_value_label.custom_minimum_size = Vector2(150, 0)
	kh.add_child(_value_label)
	left.add_child(UiTheme.label("5. 政策オプション", 14, UiTheme.NAVY, true))
	_opt_box = VBoxContainer.new()
	left.add_child(_opt_box)
	# 右: スイッチとプレビュー
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(UiTheme.label("6. スイッチ", 14, UiTheme.NAVY, true))
	var sg := GridContainer.new()
	sg.columns = 2
	sg.add_theme_constant_override("h_separation", 12)
	right.add_child(sg)
	_ob_pace = _switch(sg, "ペース", [])
	for p in PolicyMath.PACES:
		_ob_pace.add_item(str(PolicyMath.PACE_NAMES[p]))
	_ob_funding = _switch(sg, "財源", PolicyMath.FUNDINGS)
	_ob_scope = _switch(sg, "適用範囲", PolicyMath.SCOPES)
	sg.add_child(UiTheme.label("サンセット", 14))
	_cb_sunset = CheckBox.new()
	_cb_sunset.text = "5年で自動失効する"
	sg.add_child(_cb_sunset)
	_ob_rider = _switch(sg, "付帯", PolicyMath.RIDERS)
	right.add_child(UiTheme.label("7. 効果のプレビュー（いまの制度との差）", 14, UiTheme.NAVY, true))
	_kind_label = UiTheme.label("", 14, UiTheme.TEXT, true)
	_kind_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_kind_label)
	_preview_grid = GridContainer.new()
	_preview_grid.columns = 2
	_preview_grid.add_theme_constant_override("h_separation", 16)
	right.add_child(_preview_grid)
	var note := UiTheme.sub_label("支持＝内閣支持率への寄与、低・中・高＝所得層ごとの暮らし、歳入・歳出＝基準歳入に対する%。", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(note)
	# 下: 提出
	_status = UiTheme.label("", 14, UiTheme.RED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	outer.add_child(bottom)
	_ob_party = OptionButton.new()
	bottom.add_child(_ob_party)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)
	var close := UiTheme.button("閉じる")
	close.custom_minimum_size = Vector2(110, 36)
	close.pressed.connect(queue_free)
	bottom.add_child(close)
	_submit = UiTheme.button("提出", true)
	_submit.custom_minimum_size = Vector2(160, 36)
	_submit.pressed.connect(submit)
	bottom.add_child(_submit)
	# つなぐ
	_ob_field.item_selected.connect(func(_i: int): _fill_dirs(); _fill_list())
	_ob_dir.item_selected.connect(func(_i: int): _fill_list())
	_search.text_changed.connect(func(_t: String): _fill_list())
	_items.item_selected.connect(func(i: int): select_policy(str(_list[i]["id"])))
	_slider.value_changed.connect(func(v: float):
		value = PolicyMath.snap(policy, v) if not policy.is_empty() else v
		update_preview())
	for ob in [_ob_pace, _ob_funding, _ob_scope, _ob_rider]:
		ob.item_selected.connect(func(_i: int): update_preview())
	_cb_sunset.toggled.connect(func(_b: bool): update_preview())


func _switch(grid: GridContainer, title: String, items: Array) -> OptionButton:
	grid.add_child(UiTheme.label(title, 14))
	var ob := OptionButton.new()
	for t in items:
		ob.add_item(str(t))
	grid.add_child(ob)
	return ob


func setup(state: Dictionary, policy_id: String = "") -> void:
	_state = state
	_fields = Politics.field_ids()
	for i in range(_fields.size()):
		_ob_field.add_item(Politics.field_name(_fields[i]), i)
	var legislator := Politics.is_legislator(state)
	_party_ids = []
	_ob_party.clear()
	if legislator:
		_ob_party.visible = false
		_submit.text = "提出"
	else:
		for p in state["parties"]:
			if int(p["seats"]) > 0:
				_ob_party.add_item("%s（%s議席）に働きかける" % [p["name"], UiTheme.fmt_num(int(p["seats"]))])
				_party_ids.append(int(p["id"]))
		_submit.text = "議員に働きかける"
	var fid: String = policy_id.substr(0, policy_id.find("_p")) if policy_id != "" else str(_fields[0])
	_ob_field.selected = maxi(0, _fields.find(fid))
	_fill_dirs()
	if policy_id != "":
		var p := Politics.find_policy(state, policy_id)
		if not p.is_empty():
			_ob_dir.selected = 0 if int(p["dir"]) > 0 else 1
	_fill_list()
	if policy_id != "":
		select_policy(policy_id)


func _field() -> String:
	return _fields[maxi(0, _ob_field.selected)]


func _fill_dirs() -> void:
	var f: Dictionary = {}
	for x in PolicyCatalog.FIELDS:
		if x["id"] == _field():
			f = x
	_ob_dir.clear()
	_ob_dir.add_item("＋ " + str(f.get("plus", "")))
	_ob_dir.add_item("− " + str(f.get("minus", "")))
	_ob_dir.selected = 0


func _fill_list() -> void:
	var d := 1 if _ob_dir.selected <= 0 else -1
	var q := _search.text.strip_edges()
	_list = []
	_items.clear()
	var enacted: Dictionary = _state["policy"]["enacted"]
	for p in _state["policy"]["catalog"][_field()]:
		if int(p["dir"]) != d:
			continue
		if q != "" and str(p["name"]).find(q) < 0 and str(p["knob"]).find(q) < 0:
			continue
		_list.append(p)
		_items.add_item(str(p["name"]) + ("（施行中）" if enacted.has(p["id"]) else ""))
	if not _list.is_empty():
		_items.select(0)
		select_policy(str(_list[0]["id"]))
	else:
		policy = {}
		_knob_info.text = "該当する政策がありません"
		update_preview()


func select_policy(pid: String) -> void:
	policy = Politics.find_policy(_state, pid)
	if policy.is_empty():
		return
	for i in range(_list.size()):
		if _list[i]["id"] == pid:
			_items.select(i)
	var cur: Dictionary = _state["policy"]["enacted"].get(pid, {})
	var info := "%s（いま %s%s・標準案 %s%s・範囲 %s〜%s%s）" % [policy["knob"], PolicyMath.fmt_value(float(policy["base"])), policy["unit"], PolicyMath.fmt_value(float(policy["std"])), policy["unit"], PolicyMath.fmt_value(float(policy["min"])), PolicyMath.fmt_value(float(policy["max"])), policy["unit"]]
	if not cur.is_empty():
		info += "\n施行中: %s%s（%s〜）。つまみを元の値 %s%s に戻すと廃止法案になります。" % [PolicyMath.fmt_value(float(cur["value"])), policy["unit"], cur["since"], PolicyMath.fmt_value(float(policy["base"])), policy["unit"]]
	_knob_info.text = info
	_slider.set_block_signals(true)
	_slider.min_value = float(policy["min"])
	_slider.max_value = float(policy["max"])
	_slider.step = float(policy["step"])
	value = float(cur["value"]) if not cur.is_empty() else float(policy["std"])
	_slider.value = value
	_slider.set_block_signals(false)
	for c in _opt_box.get_children():
		c.queue_free()
	_opt1 = _make_opt("opt", int(cur.get("opt", 0)))
	_opt2 = _make_opt("opt2", int(cur.get("opt2", 0)))
	if _opt1 == null:
		_opt_box.add_child(UiTheme.sub_label("この政策にオプションはありません"))
	update_preview()


func _make_opt(key: String, sel: int) -> OptionButton:
	if not policy.has(key):
		return null
	var h := HBoxContainer.new()
	_opt_box.add_child(h)
	var l := UiTheme.label(str(policy[key]["name"]), 14)
	l.custom_minimum_size = Vector2(120, 0)
	h.add_child(l)
	var ob := OptionButton.new()
	ob.fit_to_longest_item = false
	ob.clip_text = true
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ch in policy[key]["choices"]:
		var m := PolicyMath.effect_text(ch.get("mod", {}))
		ob.add_item("%s（%s）" % [ch["label"], m if m != "効果なし" else "追加効果なし"])
	ob.selected = clampi(sel, 0, ob.item_count - 1)
	ob.item_selected.connect(func(_i: int): update_preview())
	h.add_child(ob)
	return ob


func set_value(v: float) -> void:
	_slider.value = v
	value = PolicyMath.snap(policy, v)
	update_preview()


func switches() -> Dictionary:
	return {
		"pace": int(PolicyMath.PACES[maxi(0, _ob_pace.selected)]),
		"funding": PolicyMath.FUNDINGS[maxi(0, _ob_funding.selected)],
		"scope": PolicyMath.SCOPES[maxi(0, _ob_scope.selected)],
		"sunset": _cb_sunset.button_pressed,
		"rider": PolicyMath.RIDERS[maxi(0, _ob_rider.selected)],
	}


func _opt_index(ob: OptionButton) -> int:
	return maxi(0, ob.selected) if ob != null else 0


func preview_result() -> Dictionary:
	if policy.is_empty():
		return {}
	var cur: Dictionary = _state["policy"]["enacted"].get(policy["id"], {})
	return PolicyMath.preview(policy, value, _opt_index(_opt1), _opt_index(_opt2), switches(), cur)


func update_preview() -> void:
	_value_label.text = ""
	for c in _preview_grid.get_children():
		c.queue_free()
	if policy.is_empty():
		_kind_label.text = ""
		return
	_value_label.text = PolicyMath.fmt_value(value) + str(policy["unit"])
	var pv := preview_result()
	var kind: String = pv["kind"]
	var txt := "%s法案（%s）" % [policy["name"], kind]
	if kind == "変更なし":
		txt = "つまみが今の制度と同じです。値を動かしてください。"
	elif kind != "廃止":
		txt += "　強さ %d（r=%s）・効果が出そろうまで %dヶ月" % [int(pv["magnitude"]), PolicyMath.fmt_value(snappedf(float(pv["r"]), 0.01)), int(pv["ramp_months"])]
	var field := _field()
	var level := int(_state["policy"]["fields"][field]["level"])
	if kind == "新規" and ((int(policy["dir"]) == 1 and level >= 3) or (int(policy["dir"]) == -1 and level <= -3)):
		txt += "\nこの分野は水準が上限（%+d）のため、この向きの新しい政策は出せません。" % level
	_kind_label.text = txt
	var base := Politics.base_revenue(_state)
	var delta: Dictionary = pv["delta"]
	for k in PolicyMath.KEYS:
		var v := float(delta[k])
		_preview_grid.add_child(UiTheme.label(k, 14, UiTheme.SUB))
		var s := PolicyMath.signed(v) if absf(v) >= 0.005 else "0"
		if k == "歳入" or k == "歳出":
			s += "%%（約%s）" % PoliticsTab.oku(base * v / 100.0)
		_preview_grid.add_child(UiTheme.label(s, 15, PoliticsTab.signed_color(v), true))


func submit() -> Dictionary:
	if policy.is_empty():
		_status.text = "政策を選んでください"
		return {"error": _status.text}
	var gs: GameState = tab.game() if tab != null else null
	if gs == null:
		_status.text = "ゲームが読み込まれていません"
		return {"error": _status.text}
	var sw := switches()
	var res: Dictionary
	if Politics.is_legislator(_state):
		res = Politics.submit_bill(gs, policy["id"], value, _opt_index(_opt1), _opt_index(_opt2), sw, "%s議員" % _state["player"]["name"], int(_state["player"].get("party_id", -1)))
	else:
		if _party_ids.is_empty():
			res = {"error": "働きかけられる議員がいません"}
		else:
			res = Politics.lobby(gs, int(_party_ids[maxi(0, _ob_party.selected)]), policy["id"], value, _opt_index(_opt1), _opt_index(_opt2), sw)
	if res.has("error"):
		_status.text = str(res["error"])
		return res
	gs.add_log("「%s」が提出された（%s）" % [res["title"], res["detail"]])
	queue_free()
	if tab != null:
		tab.after_change()
	return res
