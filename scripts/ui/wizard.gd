class_name NewGameWizard
extends Control
## 新規ゲーム作成ウィザード（6ステップ）。入力は config に溜め、最後に finished(config, seed) を出す。

signal finished(config: Dictionary, seed_value: int)
signal cancelled

const STEP_TITLES := ["世界観・時代", "規模", "政体・イデオロギー", "選挙制度", "プレイヤー", "確認と開始"]

var config: Dictionary = {}
var step := 0
var seed_text := ""
var _step_label: Label
var _title_label: Label
var _body: VBoxContainer
var _back_btn: Button
var _next_btn: Button
var _preview_names: Array = []
var _seed_edit: LineEdit = null


func _init() -> void:
	config = GameState.default_config()
	seed_text = str(_auto_seed())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var card := UiTheme.card(24)
	card.custom_minimum_size = Vector2(920, 760)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	_step_label = UiTheme.sub_label("", 14)
	v.add_child(_step_label)
	_title_label = UiTheme.heading("", 26)
	v.add_child(_title_label)
	v.add_child(HSeparator.new())
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	sc.add_child(_body)
	v.add_child(HSeparator.new())
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	v.add_child(nav)
	var cancel := UiTheme.button("タイトルへ")
	cancel.pressed.connect(func(): cancelled.emit())
	nav.add_child(cancel)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(sp)
	_back_btn = UiTheme.button("戻る")
	_back_btn.custom_minimum_size = Vector2(120, 40)
	_back_btn.pressed.connect(go_back)
	nav.add_child(_back_btn)
	_next_btn = UiTheme.button("次へ", true)
	_next_btn.custom_minimum_size = Vector2(200, 40)
	_next_btn.pressed.connect(go_next)
	nav.add_child(_next_btn)
	_build_step()


func _auto_seed() -> int:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi_range(1, 999999999)


func _has_election_step() -> bool:
	return bool(config["regime"].get("has_elections", true))


func go_next() -> void:
	if step == 5:
		finished.emit(config.duplicate(true), _seed_value())
		return
	step += 1
	if step == 3 and not _has_election_step():
		step = 4
	_build_step()


func go_back() -> void:
	if step == 0:
		return
	step -= 1
	if step == 3 and not _has_election_step():
		step = 2
	_build_step()


## シード（空や数字でないときは自動生成して欄に表示する）
func _seed_value() -> int:
	var t := seed_text.strip_edges()
	if t == "" or not t.is_valid_int() or t.to_int() <= 0:
		t = str(_auto_seed())
		seed_text = t
		if _seed_edit != null and is_instance_valid(_seed_edit):
			_seed_edit.text = t
	return t.to_int()


func _rebuild() -> void:
	call_deferred("_build_step")


func _build_step() -> void:
	for c in _body.get_children():
		c.queue_free()
	_seed_edit = null
	_step_label.text = "ステップ %d / 6" % (step + 1)
	_title_label.text = STEP_TITLES[step]
	_back_btn.disabled = step == 0
	_next_btn.text = "この設定で始める" if step == 5 else "次へ"
	match step:
		0: _step_world()
		1: _step_scale()
		2: _step_regime()
		3: _step_election()
		4: _step_player()
		5: _step_confirm()


# ---------------------------------------------------------------------
# 入力部品
# ---------------------------------------------------------------------

func _row(title: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := UiTheme.label(title, 15)
	l.custom_minimum_size = Vector2(250, 0)
	h.add_child(l)
	_body.add_child(h)
	return h


func _section(text: String) -> void:
	var l := UiTheme.label(text, 17, UiTheme.NAVY, true)
	_body.add_child(l)


func _note(text: String) -> void:
	var l := UiTheme.sub_label(text, 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(l)


func _slider(d: Dictionary, key: String, title: String, minv: int, maxv: int, step_v: int = 1, suffix: String = "", on_change: Callable = Callable()) -> HSlider:
	var h := _row(title)
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step_v
	s.value = int(d.get(key, minv))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var val := UiTheme.label(UiTheme.fmt_num(int(s.value)) + suffix, 15, UiTheme.NAVY, true)
	val.custom_minimum_size = Vector2(130, 0)
	h.add_child(val)
	var cb := func(v: float) -> void:
		d[key] = int(v)
		val.text = UiTheme.fmt_num(int(v)) + suffix
		if on_change.is_valid():
			on_change.call()
	s.value_changed.connect(cb)
	return s


## 人口など桁の大きい数値。対数スライダー＋数値入力欄。
func _log_number(d: Dictionary, key: String, title: String, minv: int, maxv: int, suffix: String) -> void:
	var h := _row(title)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 1000
	s.step = 1
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var e := LineEdit.new()
	e.custom_minimum_size = Vector2(150, 0)
	e.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(e)
	h.add_child(UiTheme.label(suffix, 15))
	var lmin := log(float(minv))
	var lmax := log(float(maxv))
	var cur := clampi(int(d.get(key, minv)), minv, maxv)
	s.set_value_no_signal((log(float(cur)) - lmin) / (lmax - lmin) * 1000.0)
	e.text = UiTheme.fmt_num(cur)
	var on_slide := func(v: float) -> void:
		var raw := exp(lmin + (lmax - lmin) * v / 1000.0)
		var mag := pow(10.0, floor(log(raw) / log(10.0)) - 1.0)
		var n := clampi(int(round(raw / mag) * mag), minv, maxv)
		d[key] = n
		e.text = UiTheme.fmt_num(n)
	s.value_changed.connect(on_slide)
	var on_text := func(t: String) -> void:
		var digits := ""
		for ch in t:
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits == "":
			return
		var n := clampi(digits.to_int(), minv, maxv)
		d[key] = n
		e.text = UiTheme.fmt_num(n)
		s.set_value_no_signal((log(float(n)) - lmin) / (lmax - lmin) * 1000.0)
	e.text_submitted.connect(on_text)
	e.focus_exited.connect(func(): on_text.call(e.text))


func _check(d: Dictionary, key: String, title: String, text: String, on_change: Callable = Callable()) -> CheckBox:
	var h := _row(title)
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = bool(d.get(key, false))
	var cb := func(on: bool) -> void:
		d[key] = on
		if on_change.is_valid():
			on_change.call()
	c.toggled.connect(cb)
	h.add_child(c)
	return c


func _option(d: Dictionary, key: String, title: String, items: Array, on_change: Callable = Callable(), labels: Dictionary = {}) -> OptionButton:
	var h := _row(title)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(280, 0)
	for it in items:
		o.add_item(str(labels.get(it, it)))
	var idx := items.find(d.get(key, ""))
	if idx >= 0:
		o.select(idx)
	else:
		o.select(-1)
		o.text = "（選んでください）"
	var cb := func(i: int) -> void:
		d[key] = items[i]
		if on_change.is_valid():
			on_change.call()
	o.item_selected.connect(cb)
	h.add_child(o)
	return o


func _line(d: Dictionary, key: String, title: String, placeholder: String = "") -> LineEdit:
	var h := _row(title)
	var e := LineEdit.new()
	e.text = str(d.get(key, ""))
	e.placeholder_text = placeholder
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cb := func(t: String) -> void:
		d[key] = t
	e.text_changed.connect(cb)
	h.add_child(e)
	return e


# ---------------------------------------------------------------------
# ステップ
# ---------------------------------------------------------------------

func _step_world() -> void:
	var w: Dictionary = config["world"]
	_note("プリセットを選ぶと下の項目に初期値が入ります。プリセットは出発点にすぎず、どの項目も自由に変えられます。")
	_option(w, "preset", "プリセット", GameState.WORLD_PRESET_NAMES, func():
		GameState.apply_world_preset(config, str(w["preset"]))
		_rebuild())
	_section("自由設定")
	_slider(w, "tech", "技術水準", 0, 10)
	_check(w, "guns", "銃の有無", "銃がある")
	_slider(w, "religion", "宗教の影響", 0, 10)
	_slider(w, "women", "女性の社会進出", 0, 10)
	_slider(w, "literacy", "識字率", 0, 100, 1, "%")
	_slider(w, "urban", "都市化率", 0, 100, 1, "%")
	_option(w, "terrain", "地形", GameState.TERRAINS)
	_option(w, "climate", "気候", GameState.CLIMATES)
	_slider(w, "resources", "資源の豊かさ", 0, 10)
	var custom: LineEdit
	_option(w, "culture", "文化圏", GameState.CULTURES, func(): _rebuild())
	custom = _line(w, "culture_custom", "文化圏の名前（自由入力）", "例: 北方風、架空の島文化…")
	custom.editable = str(w["culture"]) == "自由入力"
	_note("文化圏は都市名・人名・国名の付け方に使われます（自由入力の場合、名前は日本風で作られます）。")


func _step_scale() -> void:
	var s: Dictionary = config["scale"]
	_option(s, "preset", "規模プリセット", GameState.SCALE_PRESET_NAMES, func():
		GameState.apply_scale_preset(config, str(s["preset"]))
		_rebuild())
	_note("村（人口3千）/ 町（3万）/ 市（20万）/ 県（100万）/ 国家（1,000万）/ 大国（5,000万）。選んだあとも下で自由に変えられます。")
	_section("自由設定")
	_log_number(s, "population", "人口", 3000, 100000000, "人")
	_slider(s, "cities", "都市の数", 2, 30)
	_slider(s, "regions", "地方区分の数", 1, 12)
	_slider(s, "corporations", "企業の数", 10, 2000)
	_slider(s, "parties", "政党の数", 1, 12)
	var budget_label: Label
	var h := _row("国家予算の規模")
	var bs := HSlider.new()
	bs.min_value = 50
	bs.max_value = 300
	bs.step = 10
	bs.value = int(s["budget_pct"])
	bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bs)
	budget_label = UiTheme.label("%.1f倍" % (float(s["budget_pct"]) / 100.0), 15, UiTheme.NAVY, true)
	budget_label.custom_minimum_size = Vector2(130, 0)
	h.add_child(budget_label)
	bs.value_changed.connect(func(v: float):
		s["budget_pct"] = int(v)
		budget_label.text = "%.1f倍" % (v / 100.0))
	_section("産業構成（合計が100になるよう自動で正規化）")
	var ind: Dictionary = s["industry"]
	var norm_label := UiTheme.sub_label("", 14)
	var update := func() -> void:
		var n := GameState.normalize_industry(ind)
		norm_label.text = "正規化後: 農林水産業 %d%% / 製造業 %d%% / サービス業 %d%% / IT %d%%" % [n["agri"], n["manu"], n["service"], n["it"]]
	for k in GameState.SECTORS:
		_slider(ind, k, GameState.SECTOR_NAMES[k], 0, 100, 1, "", update)
	_body.add_child(norm_label)
	update.call()


func _step_regime() -> void:
	var r: Dictionary = config["regime"]
	_option(r, "preset", "政体プリセット", GameState.REGIME_PRESET_NAMES, func():
		GameState.apply_regime_preset(config, str(r["preset"]))
		_rebuild())
	_note("政体を選ぶと下の軸に初期値が入ります。軸は政体とは独立に自由に調整できます。")
	_section("イデオロギーの軸")
	_slider(r, "econ", "経済（0=計画経済 100=自由市場）", 0, 100)
	_slider(r, "political", "政治（0=統制 100=自由）", 0, 100)
	_slider(r, "social", "社会（0=伝統 100=進歩）", 0, 100)
	_slider(r, "foreign", "外交（0=閉鎖 100=開放）", 0, 100)
	_slider(r, "secular", "宗教（0=宗教国家 100=政教分離）", 0, 100)
	_line(r, "ideology_name", "イデオロギー名", "例: 社会民主主義、自由主義、環境主義、国家保守主義…")
	_check(r, "has_elections", "選挙", "選挙を行う（外すと選挙なしの政体になります）")


func _step_election() -> void:
	var e: Dictionary = config["election"]
	_option(e, "system", "選挙制度", GameState.ELECTION_SYSTEMS)
	_row("比例の配分").add_child(UiTheme.label("ドント式（固定）", 15, UiTheme.SUB))
	_slider(e, "seats", "定数", 20, 500, 1, "議席")
	_slider(e, "term", "任期", 2, 6, 1, "年")
	_slider(e, "vote_age", "投票年齢", 16, 25, 1, "歳")
	_slider(e, "candidate_age", "被選挙権年齢", 18, 35, 1, "歳")
	_check(e, "compulsory", "義務投票", "義務投票にする")
	_option(e, "abstain_penalty", "棄権罰則", ["なし", "少額の罰金", "重い罰金"])
	_option(e, "deposit", "供託金", ["なし", "少額", "高額"])
	_check(e, "finance_reg", "選挙資金規制", "規制あり")
	_check(e, "subsidy", "政党助成金", "助成金あり")
	_option(e, "malapportionment", "一票の格差", ["均等", "地方有利", "都市有利"])
	_check(e, "gerrymander", "区割り操作（ゲリマンダー）", "認める")
	_check(e, "referendum", "国民投票・国民審査", "あり")
	_note("「なし」を選ぶと選挙は行われません（議席は与党がすべて持ちます）。")


func _compute_preview() -> void:
	var g := GameState.new()
	g.new_game(config, _seed_value())
	_preview_names = []
	for c in g.state["cities"]:
		_preview_names.append(str(c["name"]))
	config["player"]["city_index"] = clampi(int(config["player"]["city_index"]), 0, _preview_names.size() - 1)


func _step_player() -> void:
	_compute_preview()
	var p: Dictionary = config["player"]
	_line(p, "name", "名前")
	_option(p, "gender", "性別", ["男性", "女性", "その他"])
	_slider(p, "age", "年齢", 18, 70, 1, "歳")
	var h := _row("出身都市")
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(280, 0)
	for n in _preview_names:
		o.add_item(n)
	o.select(int(p["city_index"]))
	o.item_selected.connect(func(i: int): p["city_index"] = i)
	h.add_child(o)
	_option(p, "role", "立場", GameState.ROLE_NAMES, func():
		GameState.apply_role_preset(config, str(p["role"]))
		_rebuild())
	_note("立場を選ぶと初期資金とスキルが自動で入ります。下で自由に変えられます。")
	_section("初期資金・スキル")
	_slider(p, "cash", "初期資金", 0, 100000000, 100000, "円")
	for k in GameState.SKILL_KEYS:
		_slider(p["skills"], k, GameState.SKILL_NAMES[k], 0, 100)
	_option(config, "difficulty", "難易度", GameState.DIFFICULTIES, Callable(), GameState.DIFFICULTY_NAMES)
	_note("難易度: 易しい＝初期資金2倍、難しい＝初期資金半分。都市名はシード（次のステップ）で変わります。")


func _step_confirm() -> void:
	var h := _row("シード（同じ数字なら同じ国になる）")
	_seed_edit = LineEdit.new()
	_seed_edit.text = seed_text
	_seed_edit.placeholder_text = "空なら自動で決めます"
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.text_changed.connect(func(t: String): seed_text = t)
	h.add_child(_seed_edit)
	var re := UiTheme.button("別のシード")
	re.pressed.connect(func():
		seed_text = str(_auto_seed())
		_seed_edit.text = seed_text)
	h.add_child(re)
	_compute_preview()
	var w: Dictionary = config["world"]
	var s: Dictionary = config["scale"]
	var r: Dictionary = config["regime"]
	var e: Dictionary = config["election"]
	var p: Dictionary = config["player"]
	var ind := GameState.normalize_industry(s["industry"])
	_section("世界観・時代")
	_note("%s／技術%d・銃%s・宗教%d・女性の社会進出%d・識字率%d%%・都市化率%d%%／%s・%s・資源%d／文化圏: %s" % [
		_or_custom(w["preset"]), int(w["tech"]), "あり" if bool(w["guns"]) else "なし", int(w["religion"]), int(w["women"]),
		int(w["literacy"]), int(w["urban"]), w["terrain"], w["climate"], int(w["resources"]),
		(str(w["culture_custom"]) if str(w["culture"]) == "自由入力" and str(w["culture_custom"]) != "" else str(w["culture"]))])
	_section("規模")
	_note("%s／人口%s人・都市%d・地方%d・企業%s・政党%d・予算%.1f倍／産業 農林%d%% 製造%d%% サービス%d%% IT%d%%" % [
		_or_custom(s["preset"]), UiTheme.fmt_num(int(s["population"])), int(s["cities"]), int(s["regions"]), UiTheme.fmt_num(int(s["corporations"])),
		int(s["parties"]), float(s["budget_pct"]) / 100.0, ind["agri"], ind["manu"], ind["service"], ind["it"]])
	_section("政体・イデオロギー")
	_note("%s（%s）／経済%d・政治%d・社会%d・外交%d・宗教%d／選挙%s" % [
		_or_custom(r["preset"]), str(r["ideology_name"]) if str(r["ideology_name"]) != "" else "名前なし",
		int(r["econ"]), int(r["political"]), int(r["social"]), int(r["foreign"]), int(r["secular"]),
		"あり" if bool(r["has_elections"]) else "なし"])
	if bool(r["has_elections"]):
		_section("選挙制度")
		_note("%s（比例はドント式）／定数%d・任期%d年・投票%d歳・被選挙権%d歳／義務投票%s・棄権罰則%s・供託金%s・資金規制%s・助成金%s・一票の格差%s・区割り操作%s・国民投票%s" % [
			e["system"], int(e["seats"]), int(e["term"]), int(e["vote_age"]), int(e["candidate_age"]),
			_yn(e["compulsory"]), e["abstain_penalty"], e["deposit"], _yn(e["finance_reg"]), _yn(e["subsidy"]),
			e["malapportionment"], _yn(e["gerrymander"]), _yn(e["referendum"])])
	_section("プレイヤー")
	var city := str(_preview_names[int(p["city_index"])]) if _preview_names.size() > 0 else ""
	_note("%s（%s・%d歳）／出身: %s／立場: %s／初期資金 %s／難易度: %s" % [
		p["name"], p["gender"], int(p["age"]), city, _or_custom(p["role"]), UiTheme.fmt_money(float(p["cash"])),
		GameState.DIFFICULTY_NAMES.get(config["difficulty"], "普通")])


func _or_custom(v) -> String:
	return str(v) if str(v) != "" else "カスタム"


func _yn(v) -> String:
	return "あり" if bool(v) else "なし"
