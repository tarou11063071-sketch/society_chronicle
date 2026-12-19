extends Control
## 画面全体の組み立て。タイトル → ウィザード → ゲーム画面の切替、タブ切替、advance_months(n)。

const SAVE_SLOTS := GameState.SAVE_SLOTS
const AUTOSAVE_PATH := GameState.AUTOSAVE_PATH
const TAB_NAMES := ["ホーム", "マップ", "政治", "選挙", "経済", "企業", "仕事・人生", "犯罪", "メディア", "記録室", "設定"]
const TIME_BUTTONS := [["1ヶ月進める", 1], ["1年", 12], ["5年", 60], ["10年", 120], ["50年", 600], ["100年", 1200]]
const FRAME_BUDGET_MSEC := 45

var game: GameState = null
var _holder: Control
var _content: Control = null
var _current_tab := "ホーム"
var _tab_node: Control = null
var _tab_buttons := {}
var _lbl_nation: Label
var _lbl_date: Label
var _lbl_player: Label
var _lbl_cash: Label
var _time_buttons: Array = []
var _stop_button: Button = null
var _watch_button: Button = null
var _running := false
var _abort := false
var _overlay: CanvasLayer
var _ov_date: Label
var _ov_remain: Label
var _ov_bar: ProgressBar
var _msg_layer: CanvasLayer
var _msg_label: Label


func _ready() -> void:
	theme = UiTheme.make_theme()
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_holder = Control.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_holder)
	_build_overlay()
	_build_message()
	show_title()


func _clear() -> void:
	for c in _holder.get_children():
		c.queue_free()
	_content = null
	_tab_node = null


# =====================================================================
# タイトル
# =====================================================================

func show_title() -> void:
	_clear()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	cc.add_child(v)
	var logo := UiTheme.label("ソサエティ・クロニクル", 56, UiTheme.NAVY, true)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(logo)
	var line := ColorRect.new()
	line.color = UiTheme.GOLD
	line.custom_minimum_size = Vector2(0, 4)
	v.add_child(line)
	var sub := UiTheme.label("Society Chronicle（社会の年代記）　―　一人の市民として、国と世界の何十年を生きる", 16, UiTheme.SUB)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	v.add_child(gap)
	var items := [["新しいゲーム", show_wizard, true], ["つづきから", show_continue, false],
		["用語辞典", func(): show_message("用語辞典は準備中です"), false], ["設定", func(): show_message("設定は準備中です"), false]]
	for it in items:
		var b := UiTheme.button(it[0], it[2])
		b.custom_minimum_size = Vector2(360, 52)
		b.add_theme_font_size_override("font_size", 19)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(it[1])
		v.add_child(b)


func show_wizard() -> void:
	_clear()
	var wiz := NewGameWizard.new()
	wiz.finished.connect(start_new_game)
	wiz.cancelled.connect(show_title)
	_holder.add_child(wiz)


func start_new_game(config: Dictionary, seed_value: int) -> void:
	var g := GameState.new()
	g.new_game(config, seed_value)
	game = g
	_current_tab = "ホーム"
	show_game()


## つづきから: スロット選択
func show_continue() -> void:
	_clear()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(cc)
	var card := UiTheme.card(24)
	card.custom_minimum_size = Vector2(720, 0)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	v.add_child(UiTheme.heading("つづきから", 26))
	var paths := SAVE_SLOTS.duplicate()
	paths.append(AUTOSAVE_PATH)
	for i in range(paths.size()):
		var path: String = paths[i]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var t := UiTheme.label("スロット%d" % (i + 1) if i < SAVE_SLOTS.size() else "オートセーブ", 16, UiTheme.TEXT, true)
		t.custom_minimum_size = Vector2(130, 0)
		h.add_child(t)
		var summary := GameState.read_summary(path)
		var s := UiTheme.sub_label(summary if summary != "" else "（空き）", 15)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(s)
		var b := UiTheme.button("読み込む", true)
		b.disabled = summary == ""
		b.pressed.connect(func(): load_path(path))
		h.add_child(b)
		v.add_child(h)
	var back := UiTheme.button("戻る")
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.pressed.connect(show_title)
	v.add_child(back)


func load_path(path: String) -> void:
	var g := GameState.new()
	var err := g.load_from_path(path)
	if err != "":
		show_message(err)
		return
	game = g
	_current_tab = "ホーム"
	show_game()
	show_message("読み込みました（%s）" % UiTheme.fmt_date(int(game.state["time"]["year"]), int(game.state["time"]["month"])))


func save_to(path: String) -> void:
	if game == null:
		return
	var err := game.save_to_path(path)
	show_message(err if err != "" else "保存しました")


func autosave() -> void:
	if game != null:
		game.save_to_path(AUTOSAVE_PATH)


# =====================================================================
# ゲーム画面
# =====================================================================

func show_game() -> void:
	_clear()
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	_holder.add_child(root)
	root.add_child(_build_topbar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)
	body.add_child(_build_sidebar())
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	body.add_child(margin)
	_content = Control.new()
	margin.add_child(_content)
	select_tab(_current_tab)
	_update_topbar()


func _build_topbar() -> PanelContainer:
	var bar := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.CARD
	sb.border_color = UiTheme.LINE
	sb.border_width_bottom = 2
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	bar.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	bar.add_child(h)
	_lbl_nation = UiTheme.label("", 20, UiTheme.NAVY, true)
	h.add_child(_lbl_nation)
	_lbl_date = UiTheme.label("", 20, UiTheme.TEXT, true)
	h.add_child(_lbl_date)
	_lbl_player = UiTheme.label("", 15, UiTheme.SUB)
	h.add_child(_lbl_player)
	_lbl_cash = UiTheme.label("", 15, UiTheme.TEXT, true)
	h.add_child(_lbl_cash)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 6)
	h.add_child(bh)
	_time_buttons = []
	for tb in TIME_BUTTONS:
		var b := UiTheme.button(tb[0], tb[1] == 1)
		var months: int = tb[1]
		b.pressed.connect(func(): advance_months(months))
		bh.add_child(b)
		_time_buttons.append(b)
	_watch_button = UiTheme.button("観戦")
	_watch_button.pressed.connect(func(): show_message("観戦モードは第7回で実装予定です"))
	bh.add_child(_watch_button)
	_stop_button = UiTheme.button("中断")
	_stop_button.disabled = true
	_stop_button.pressed.connect(func(): _abort = true)
	bh.add_child(_stop_button)
	return bar


func _build_sidebar() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.NAVY
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	_tab_buttons = {}
	for tab in TAB_NAMES:
		var b := UiTheme.sidebar_button("  " + tab)
		var tab_name: String = tab
		b.pressed.connect(func(): select_tab(tab_name))
		v.add_child(b)
		_tab_buttons[tab] = b
	return p


func select_tab(tab: String) -> void:
	if _content == null or game == null:
		return
	_current_tab = tab
	for k in _tab_buttons:
		_tab_buttons[k].set_pressed_no_signal(k == tab)
	if _tab_node != null:
		_tab_node.queue_free()
		_tab_node = null
	var node: Control
	match tab:
		"ホーム":
			node = HomeTab.new()
		"マップ":
			node = MapTab.new("国土マップ")
		"政治":
			node = PoliticsTab.new(self)
		"設定":
			node = SettingsTab.new(self)
		_:
			node = PlaceholderTab.new(tab)
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.add_child(node)
	_tab_node = node
	node.refresh(game.state)


func refresh_all() -> void:
	_update_topbar()
	if _tab_node != null and game != null:
		_tab_node.refresh(game.state)


func _update_topbar() -> void:
	if game == null or _lbl_nation == null or not is_instance_valid(_lbl_nation):
		return
	var s: Dictionary = game.state
	_lbl_nation.text = str(s["nation"]["name"])
	_lbl_date.text = UiTheme.fmt_date(int(s["time"]["year"]), int(s["time"]["month"]))
	_lbl_player.text = str(s["player"]["name"])
	_lbl_cash.text = "所持金 " + UiTheme.fmt_money(float(s["player"]["cash"]))


# =====================================================================
# 時間を進める
# =====================================================================

func advance_months(n: int) -> void:
	if _running or game == null or n <= 0:
		return
	_running = true
	_abort = false
	_set_controls_enabled(false)
	var show_overlay := n > 1
	if show_overlay:
		_overlay.visible = true
		_ov_bar.max_value = n
		_ov_bar.value = 0
		_update_overlay(0, n)
	var done := 0
	var start := Time.get_ticks_msec()
	while done < n and not _abort:
		game.tick()
		done += 1
		if int(game.state["time"]["month"]) == 1:
			autosave()
		if Time.get_ticks_msec() - start >= FRAME_BUDGET_MSEC:
			_update_overlay(done, n)
			_update_topbar()
			await get_tree().process_frame
			start = Time.get_ticks_msec()
	_overlay.visible = false
	_running = false
	_set_controls_enabled(true)
	if not _abort and (n == 12 or n == 60):
		autosave()
	refresh_all()
	if _abort:
		show_message("中断しました（%sまで進みました）" % UiTheme.fmt_date(int(game.state["time"]["year"]), int(game.state["time"]["month"])))


func _update_overlay(done: int, total: int) -> void:
	var s: Dictionary = game.state
	_ov_date.text = UiTheme.fmt_date(int(s["time"]["year"]), int(s["time"]["month"]))
	var left := total - done
	var txt := "残り"
	if left >= 12:
		txt += " %d年" % (left / 12)
	if left % 12 != 0 or left == 0:
		txt += " %dヶ月" % (left % 12)
	_ov_remain.text = txt
	_ov_bar.value = done


func _set_controls_enabled(on: bool) -> void:
	for b in _time_buttons:
		if is_instance_valid(b):
			b.disabled = not on
	if _watch_button != null and is_instance_valid(_watch_button):
		_watch_button.disabled = not on
	if _stop_button != null and is_instance_valid(_stop_button):
		_stop_button.disabled = on
	for k in _tab_buttons:
		if is_instance_valid(_tab_buttons[k]):
			_tab_buttons[k].disabled = not on


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 10
	_overlay.visible = false
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.theme = theme
	_overlay.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(cc)
	var card := UiTheme.card(24)
	card.custom_minimum_size = Vector2(440, 0)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	v.add_child(UiTheme.heading("時間を進めています"))
	_ov_date = UiTheme.label("", 30, UiTheme.NAVY, true)
	v.add_child(_ov_date)
	_ov_remain = UiTheme.sub_label("", 15)
	v.add_child(_ov_remain)
	_ov_bar = ProgressBar.new()
	_ov_bar.custom_minimum_size = Vector2(0, 22)
	v.add_child(_ov_bar)
	var b := UiTheme.button("中断", true)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(160, 40)
	b.pressed.connect(func(): _abort = true)
	v.add_child(b)


# =====================================================================
# メッセージ（Windowを使わない簡単なモーダル）
# =====================================================================

func _build_message() -> void:
	_msg_layer = CanvasLayer.new()
	_msg_layer.layer = 20
	_msg_layer.visible = false
	add_child(_msg_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.theme = theme
	_msg_layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(cc)
	var card := UiTheme.card(24)
	card.custom_minimum_size = Vector2(420, 0)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	_msg_label = UiTheme.label("", 17)
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_msg_label)
	var ok := UiTheme.button("OK", true)
	ok.custom_minimum_size = Vector2(140, 40)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(func(): _msg_layer.visible = false)
	v.add_child(ok)


func show_message(text: String) -> void:
	_msg_label.text = text
	_msg_layer.visible = true
