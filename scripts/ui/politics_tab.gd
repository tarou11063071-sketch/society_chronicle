class_name PoliticsTab
extends Control
## 政治タブ。上のボタンで7つの小タブを切り替える。
## 概要 / 政党 / 議会・法案 / 予算 / 政策分野（24） / 政策カタログ / 年表
## 法案の提出は BillDialog（このタブの上に重ねる画面）で行う。

const SUBTABS := ["概要", "政党", "議会・法案", "予算", "政策分野（24）", "政策カタログ", "年表"]
const GREEN := Color("2e7d4f")

static var current_sub := "概要"
static var catalog_field := "tax"
static var catalog_query := ""

var host: Node = null
var _state: Dictionary = {}
var _sub_buttons := {}
var _box: VBoxContainer
var _scroll: ScrollContainer
var dialog: BillDialog = null
var _alloc_edit := {}


func _init(host_node: Node = null) -> void:
	host = host_node
	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	outer.add_child(bar)
	for t in SUBTABS:
		var b := UiTheme.button(t)
		b.toggle_mode = true
		b.pressed.connect(select_sub.bind(t))
		bar.add_child(b)
		_sub_buttons[t] = b
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 12)
	_scroll.add_child(_box)


func game() -> GameState:
	if host != null and "game" in host:
		return host.game
	return null


func select_sub(t: String) -> void:
	current_sub = t
	refresh(_state)


func refresh(state: Dictionary) -> void:
	_state = state
	for k in _sub_buttons:
		_sub_buttons[k].set_pressed_no_signal(k == current_sub)
	for c in _box.get_children():
		c.queue_free()
	if state.is_empty() or typeof(state.get("policy", {}).get("fields")) != TYPE_DICTIONARY:
		return
	match current_sub:
		"概要":
			_build_overview(state)
		"政党":
			_build_parties(state)
		"議会・法案":
			_build_bills(state)
		"予算":
			_build_budget(state)
		"政策分野（24）":
			_build_fields(state)
		"政策カタログ":
			_build_catalog(state)
		"年表":
			_build_history(state)


# ---------------------------------------------------------------------
# 共通の部品
# ---------------------------------------------------------------------

func _card(title: String) -> VBoxContainer:
	var c := UiTheme.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	if title != "":
		v.add_child(UiTheme.heading(title))
	return v


func _row(parent: Control, texts: Array, widths: Array, colors: Array = []) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	for i in range(texts.size()):
		var col: Color = colors[i] if i < colors.size() else UiTheme.TEXT
		var l := UiTheme.label(str(texts[i]), 14, col)
		var w: int = widths[i] if i < widths.size() else 0
		if w > 0:
			l.custom_minimum_size = Vector2(w, 0)
			l.clip_text = true
		else:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
	return h


static func signed_color(v: float) -> Color:
	if v > 0.004:
		return GREEN
	if v < -0.004:
		return UiTheme.RED
	return UiTheme.SUB


static func oku(yen: float) -> String:
	var n := int(round(yen / 100000000.0))
	return ("+" if n > 0 else "") + UiTheme.fmt_num(n) + "億円"


func _level_bar(level: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	for i in range(-3, 4):
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(14, 12)
		var on := (i > 0 and i <= level) or (i < 0 and i >= level) or i == 0
		if i == 0:
			r.color = UiTheme.LINE
		elif on:
			r.color = GREEN if i > 0 else UiTheme.RED
		else:
			r.color = Color("eef1f5")
		h.add_child(r)
	return h


func open_bill_dialog(policy_id: String = "") -> BillDialog:
	if dialog != null and is_instance_valid(dialog):
		dialog.queue_free()
	dialog = BillDialog.new(self)
	dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dialog)
	dialog.setup(_state, policy_id)
	return dialog


func after_change() -> void:
	if host != null and host.has_method("refresh_all"):
		host.refresh_all()
	else:
		refresh(_state)


# ---------------------------------------------------------------------
# 概要
# ---------------------------------------------------------------------

func _build_overview(s: Dictionary) -> void:
	var gov: Dictionary = s.get("government", {})
	var pm := Politics.party_by_id(s, int(gov.get("pm_party", -1)))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	_box.add_child(top)
	var v := _card("内閣")
	_box.remove_child(v.get_parent())
	top.add_child(v.get_parent())
	if not pm.is_empty():
		var names := []
		for pid in gov.get("coalition", []):
			names.append(str(Politics.party_by_id(s, int(pid)).get("name", "")))
		v.add_child(UiTheme.kv_row("政権", "・".join(names) + ("（連立）" if names.size() > 1 else "（単独）")))
		v.add_child(UiTheme.kv_row("与党議席", "%s／%s" % [UiTheme.fmt_num(Politics.ruling_seats(s)), UiTheme.fmt_num(Politics.total_seats(s))]))
		for c in gov.get("cabinet", []):
			var party := Politics.party_by_id(s, int(c["party_id"]))
			_row(v, [c["post"], c["name"], party.get("name", "")], [110, 130, 0], [UiTheme.SUB, UiTheme.TEXT, UiTheme.SUB])
	var v2 := _card("世論")
	_box.remove_child(v2.get_parent())
	top.add_child(v2.get_parent())
	v2.add_child(UiTheme.kv_row("内閣支持率", "%.1f%%" % float(s["nation"]["approval"]), UiTheme.NAVY))
	v2.add_child(UiTheme.kv_row("市民の満足度", "%.1f" % Politics.avg_satisfaction(s)))
	for band in Politics.INCOME_BANDS:
		v2.add_child(UiTheme.kv_row("　" + str(Politics.INCOME_NAMES[band]), "%.1f" % Politics.avg_satisfaction(s, band)))
	var sup := Politics.party_supporters(s)
	v2.add_child(UiTheme.sub_label("市民グループ %s組（有権者 %s人）" % [UiTheme.fmt_num(s["citizens"]["cohorts"].size()), UiTheme.fmt_num(int(sup["total"]))]))
	var v3 := _card("政策スコア（成立した政策の合計）")
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 24)
	v3.add_child(grid)
	var score: Dictionary = s["policy"]["score"]
	for k in PolicyMath.KEYS:
		var val := float(score.get(k, 0.0))
		var h := HBoxContainer.new()
		var kl := UiTheme.sub_label(k + "（上限±" + PolicyMath.fmt_value(float(PolicyMath.LIMITS[k])) + "）", 13)
		kl.custom_minimum_size = Vector2(120, 0)
		h.add_child(kl)
		h.add_child(UiTheme.label(PolicyMath.signed(val) if absf(val) >= 0.005 else "0", 15, signed_color(val), true))
		grid.add_child(h)
	var v4 := _card("政治ニュース")
	var news: Array = s["policy"]["news"]
	if news.is_empty():
		v4.add_child(UiTheme.sub_label("まだニュースはありません"))
	for i in range(news.size() - 1, maxi(-1, news.size() - 16), -1):
		var e: Dictionary = news[i]
		_row(v4, [UiTheme.fmt_date(int(e["year"]), int(e["month"])), e["text"]], [90, 0], [UiTheme.SUB])


# ---------------------------------------------------------------------
# 政党
# ---------------------------------------------------------------------

func _build_parties(s: Dictionary) -> void:
	for p in s["parties"]:
		var ruling := bool(p.get("is_ruling", false))
		var v := _card("%s%s" % [p["name"], "（与党）" if ruling else ""])
		_row(v, ["党首 " + str(p["leader"]), "%s議席" % UiTheme.fmt_num(int(p["seats"])), "支持 %.1f%%" % float(p["support"]), "党員 %s人" % UiTheme.fmt_num(int(p.get("members", 0))), "連立への態度: " + str(p.get("coalition_attitude", ""))], [200, 90, 100, 160, 0])
		var fac := []
		for f in p.get("factions", []):
			fac.append("%s（影響力%d）" % [f["name"], int(f["influence"])])
		v.add_child(UiTheme.sub_label("派閥: " + "、".join(fac)))
		v.add_child(UiTheme.sub_label("24分野の方針（−2 反対〜+2 推進）"))
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 18)
		v.add_child(grid)
		for fid in Politics.field_ids():
			var st := int(p.get("policies", {}).get(fid, 0))
			var h := HBoxContainer.new()
			var nl := UiTheme.label(Politics.field_name(fid), 13, UiTheme.SUB)
			nl.custom_minimum_size = Vector2(110, 0)
			h.add_child(nl)
			h.add_child(UiTheme.label("%+d" % st if st != 0 else "0", 14, signed_color(float(st)), true))
			grid.add_child(h)


# ---------------------------------------------------------------------
# 議会・法案
# ---------------------------------------------------------------------

func _build_bills(s: Dictionary) -> void:
	var v := _card("議会（定数%s）" % UiTheme.fmt_num(Politics.total_seats(s)))
	var total := maxi(1, Politics.total_seats(s))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size = Vector2(0, 22)
	v.add_child(bar)
	var palette := [UiTheme.NAVY, UiTheme.RED, UiTheme.GOLD, GREEN, Color("7b5ea7"), Color("3d8fb5"), Color("b5733d"), Color("888888")]
	var i := 0
	for p in s["parties"]:
		var r := ColorRect.new()
		r.color = palette[i % palette.size()]
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = maxf(0.001, float(p["seats"]) / float(total))
		r.tooltip_text = "%s %s議席" % [p["name"], UiTheme.fmt_num(int(p["seats"]))]
		bar.add_child(r)
		i += 1
	i = 0
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 16)
	v.add_child(legend)
	for p in s["parties"]:
		legend.add_child(UiTheme.label("■ %s %s議席%s" % [p["name"], UiTheme.fmt_num(int(p["seats"])), "（与党）" if bool(p.get("is_ruling", false)) else ""], 13, palette[i % palette.size()]))
		i += 1
	var legislator := Politics.is_legislator(s)
	var b := UiTheme.button("法案を提出する" if legislator else "議員に働きかける", true)
	b.custom_minimum_size = Vector2(220, 36)
	b.pressed.connect(func(): open_bill_dialog(""))
	v.add_child(b)
	v.add_child(UiTheme.sub_label("あなたは議員なので直接提出できます。" if legislator else "あなたは議員ではないため、政党の議員に提出を働きかけます（成功率＝政治力 %d%%）。" % int(s["player"]["skills"].get("politics", 0))))
	var pend := Politics.pending_bills(s)
	var v2 := _card("審議中の法案（%d件）" % pend.size())
	if pend.is_empty():
		v2.add_child(UiTheme.sub_label("審議中の法案はありません。法案は1・4・7・10月に各党から提出されます。"))
	for bill in pend:
		_bill_row(v2, bill)
	var v3 := _card("最近決着した法案")
	var bills: Array = s["policy"]["bills"]
	var n := 0
	for j in range(bills.size() - 1, -1, -1):
		var bill: Dictionary = bills[j]
		if bill["status"] == "審議中":
			continue
		_bill_row(v3, bill)
		n += 1
		if n >= 20:
			break
	if n == 0:
		v3.add_child(UiTheme.sub_label("まだありません"))


func _bill_row(parent: Control, b: Dictionary) -> void:
	var st: String = b["status"]
	var col := UiTheme.NAVY
	if st == "可決":
		col = GREEN
	elif st == "否決":
		col = UiTheme.RED
	var stage := str(b["stage"])
	if st == "審議中":
		stage += "（あと%dヶ月）" % int(b["months_left"])
	else:
		stage = "%s 賛成%s・反対%s・棄権%s" % [st, UiTheme.fmt_num(int(b["votes"]["for"])), UiTheme.fmt_num(int(b["votes"]["against"])), UiTheme.fmt_num(int(b["votes"]["abstain"]))]
	_row(parent, [b["title"], b["kind"], b["detail"], b["proposer"], stage], [230, 40, 0, 170, 250], [UiTheme.TEXT, UiTheme.SUB, UiTheme.TEXT, UiTheme.SUB, col])


# ---------------------------------------------------------------------
# 予算
# ---------------------------------------------------------------------

func _build_budget(s: Dictionary) -> void:
	var bud: Dictionary = s["policy"].get("budget", {})
	var v := _card("%d年度予算（毎年3月に編成）" % int(bud.get("year", s["time"]["year"])))
	v.add_child(UiTheme.kv_row("基準歳入（GDP×30%）", UiTheme.fmt_yen(float(bud.get("base_revenue", 0.0)))))
	v.add_child(UiTheme.kv_row("歳入", UiTheme.fmt_yen(float(bud.get("revenue", 0.0))), UiTheme.NAVY))
	v.add_child(UiTheme.kv_row("歳出", UiTheme.fmt_yen(float(bud.get("expenditure", 0.0))), UiTheme.NAVY))
	v.add_child(UiTheme.kv_row("うち国債の利払い", UiTheme.fmt_yen(float(bud.get("debt_service", 0.0)))))
	var bal := float(bud.get("balance", 0.0))
	v.add_child(UiTheme.kv_row("収支", ("黒字 " if bal >= 0.0 else "赤字 ") + UiTheme.fmt_yen(absf(bal)), GREEN if bal >= 0.0 else UiTheme.RED))
	v.add_child(UiTheme.kv_row("国債の新規発行", UiTheme.fmt_yen(float(bud.get("bond_issue", 0.0)))))
	v.add_child(UiTheme.kv_row("政府債務", UiTheme.fmt_yen(float(s["nation"]["debt"]))))
	var editable := Politics.can_edit_budget(s)
	var v2 := _card("分野別の配分（合計 %s%%）" % PolicyMath.fmt_value(snappedf(float(bud.get("alloc_sum", 100.0)), 0.01)))
	v2.add_child(UiTheme.sub_label("あなたは配分を編集できます。変更は次の3月の予算編成から使われます。" if editable else "配分は与党の方針で自動的に決まります（首相か財務大臣になると編集できます）。"))
	var alloc: Dictionary = s["policy"].get("alloc", {})
	var base := float(bud.get("base_revenue", 0.0))
	_alloc_edit = {}
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	v2.add_child(grid)
	for fid in Politics.field_ids():
		var pct := float(alloc.get(fid, 0.0))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var nl := UiTheme.label(Politics.field_name(fid), 14)
		nl.custom_minimum_size = Vector2(110, 0)
		h.add_child(nl)
		if editable:
			var sb := SpinBox.new()
			sb.min_value = 0.0
			sb.max_value = 60.0
			sb.step = 0.1
			sb.value = pct
			sb.suffix = "%"
			sb.custom_minimum_size = Vector2(110, 0)
			h.add_child(sb)
			_alloc_edit[fid] = sb
		else:
			var pl := UiTheme.label("%s%%" % PolicyMath.fmt_value(snappedf(pct, 0.01)), 14, UiTheme.NAVY, true)
			pl.custom_minimum_size = Vector2(70, 0)
			h.add_child(pl)
		h.add_child(UiTheme.sub_label(UiTheme.fmt_yen_short(base * pct / 100.0)))
		grid.add_child(h)
	if editable:
		var hb := HBoxContainer.new()
		v2.add_child(hb)
		var save := UiTheme.button("この配分を来年度から使う", true)
		save.pressed.connect(_save_alloc)
		hb.add_child(save)
		var auto := UiTheme.button("与党の自動配分に戻す")
		auto.pressed.connect(func():
			s["policy"].erase("player_alloc")
			after_change())
		hb.add_child(auto)
	var v3 := _card("過去の予算")
	_row(v3, ["年度", "歳入", "歳出", "収支", "債務"], [80, 150, 150, 150, 0], [UiTheme.SUB, UiTheme.SUB, UiTheme.SUB, UiTheme.SUB, UiTheme.SUB])
	var bh: Array = s["policy"].get("budget_history", [])
	for i in range(bh.size() - 1, maxi(-1, bh.size() - 11), -1):
		var e: Dictionary = bh[i]
		_row(v3, ["%d年" % int(e["year"]), UiTheme.fmt_yen_short(float(e["revenue"])), UiTheme.fmt_yen_short(float(e["expenditure"])), UiTheme.fmt_yen_short(float(e["balance"])), UiTheme.fmt_yen_short(float(e["debt"]))], [80, 150, 150, 150, 0], [UiTheme.TEXT, UiTheme.TEXT, UiTheme.TEXT, GREEN if float(e["balance"]) >= 0.0 else UiTheme.RED])


func _save_alloc() -> void:
	var d := {}
	for fid in _alloc_edit:
		d[fid] = snappedf(float(_alloc_edit[fid].value), 0.01)
	_state["policy"]["player_alloc"] = d
	after_change()


# ---------------------------------------------------------------------
# 政策分野（24）
# ---------------------------------------------------------------------

func _build_fields(s: Dictionary) -> void:
	var v := _card("政策分野（24）　水準は −3〜+3。成立した政策の向きと強さの合計です")
	var counts := {}
	for rec in s["policy"]["enacted"].values():
		counts[rec["field"]] = int(counts.get(rec["field"], 0)) + 1
	for f in PolicyCatalog.FIELDS:
		var fid: String = f["id"]
		var fd: Dictionary = s["policy"]["fields"][fid]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var nl := UiTheme.label(str(f["name"]) + ("（中核）" if bool(f["core"]) else ""), 14, UiTheme.TEXT, bool(f["core"]))
		nl.custom_minimum_size = Vector2(185, 0)
		h.add_child(nl)
		h.add_child(_level_bar(int(fd["level"])))
		var lv := UiTheme.label("%+d" % int(fd["level"]) if int(fd["level"]) != 0 else "0", 14, signed_color(float(fd["level"])), true)
		lv.custom_minimum_size = Vector2(30, 0)
		h.add_child(lv)
		var cl := UiTheme.sub_label("施行中 %d／%d本" % [int(counts.get(fid, 0)), int(fd["count"])], 13)
		cl.custom_minimum_size = Vector2(110, 0)
		h.add_child(cl)
		var desc := UiTheme.sub_label("−: %s　＋: %s" % [f["minus"], f["plus"]], 12)
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.clip_text = true
		h.add_child(desc)
		var b := UiTheme.button("政策を見る")
		b.pressed.connect(func():
			catalog_field = fid
			select_sub("政策カタログ"))
		h.add_child(b)


# ---------------------------------------------------------------------
# 政策カタログ
# ---------------------------------------------------------------------

func _build_catalog(s: Dictionary) -> void:
	var v := _card("政策カタログ（24分野・%d本）" % _catalog_total(s))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var ob := OptionButton.new()
	var ids := Politics.field_ids()
	for i in range(ids.size()):
		ob.add_item(Politics.field_name(ids[i]), i)
	ob.selected = maxi(0, ids.find(catalog_field))
	ob.item_selected.connect(func(idx: int):
		catalog_field = ids[idx]
		refresh(_state))
	h.add_child(ob)
	var le := LineEdit.new()
	le.placeholder_text = "政策名で検索（全分野）"
	le.text = catalog_query
	le.custom_minimum_size = Vector2(260, 0)
	le.text_submitted.connect(func(t: String):
		catalog_query = t.strip_edges()
		refresh(_state))
	h.add_child(le)
	var sb := UiTheme.button("検索")
	sb.pressed.connect(func():
		catalog_query = le.text.strip_edges()
		refresh(_state))
	h.add_child(sb)
	var list := []
	if catalog_query != "":
		for fid in ids:
			for p in s["policy"]["catalog"][fid]:
				if str(p["name"]).find(catalog_query) >= 0 or str(p["knob"]).find(catalog_query) >= 0:
					list.append(p)
		v.add_child(UiTheme.sub_label("「%s」の検索結果 %d件" % [catalog_query, list.size()]))
	else:
		list = s["policy"]["catalog"].get(catalog_field, [])
	var enacted: Dictionary = s["policy"]["enacted"]
	for p in list:
		var c := UiTheme.card(10)
		_box.add_child(c)
		var cv := VBoxContainer.new()
		c.add_child(cv)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		cv.add_child(top)
		var dir := int(p["dir"])
		top.add_child(UiTheme.label("＋" if dir > 0 else "−", 16, GREEN if dir > 0 else UiTheme.RED, true))
		var nm := UiTheme.label(str(p["name"]), 15, UiTheme.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		if enacted.has(p["id"]):
			var rec: Dictionary = enacted[p["id"]]
			top.add_child(UiTheme.label("施行中（%s%s・%s〜）" % [PolicyMath.fmt_value(float(rec["value"])), p["unit"], rec["since"]], 13, GREEN, true))
		var pid: String = p["id"]
		var b := UiTheme.button("この政策で法案")
		b.pressed.connect(func(): open_bill_dialog(pid))
		top.add_child(b)
		cv.add_child(UiTheme.sub_label("つまみ: " + PolicyMath.knob_text(p) + "　［%s］" % Politics.field_name(pid.substr(0, pid.find("_p")))))
		cv.add_child(UiTheme.label("標準の効果: " + PolicyMath.effect_text(p["effect"]), 13))
		for key in ["opt", "opt2"]:
			if p.has(key):
				var labels := []
				for ch in p[key]["choices"]:
					labels.append(str(ch["label"]))
				cv.add_child(UiTheme.sub_label("%s: %s" % [p[key]["name"], "／".join(labels)], 12))


func _catalog_total(s: Dictionary) -> int:
	var n := 0
	for arr in s["policy"]["catalog"].values():
		n += arr.size()
	return n


# ---------------------------------------------------------------------
# 年表
# ---------------------------------------------------------------------

func _build_history(s: Dictionary) -> void:
	var h: Array = s["history"].get("policies", [])
	var v := _card("政治の年表（%s件・新しい順）" % UiTheme.fmt_num(h.size()))
	if h.is_empty():
		v.add_child(UiTheme.sub_label("まだ記録はありません。時間を進めると法案の成立・否決などが記録されます。"))
	for i in range(h.size() - 1, maxi(-1, h.size() - 201), -1):
		var e: Dictionary = h[i]
		var kind := str(e.get("kind", ""))
		var col := UiTheme.NAVY
		if kind in ["否決", "不信任可決", "失効", "廃止"]:
			col = UiTheme.RED
		elif kind in ["成立", "改正"]:
			col = GREEN
		_row(v, [UiTheme.fmt_date(int(e["year"]), int(e["month"])), kind, e.get("text", "")], [90, 90, 0], [UiTheme.SUB, col])
