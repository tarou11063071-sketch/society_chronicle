class_name SettingsTab
extends Control
## 設定タブ。セーブ（3スロット）・ロード・JSONの書き出し/読み込み・タイトルへ戻る。
## 実際の保存・読み込みは host（main.gd）の関数を呼ぶ。

var host: Node = null
var _box: VBoxContainer


func _init(host_node: Node = null) -> void:
	host = host_node
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 12)
	sc.add_child(_box)


func refresh(_state: Dictionary) -> void:
	for c in _box.get_children():
		c.queue_free()
	# セーブ
	var card := UiTheme.card()
	_box.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	v.add_child(UiTheme.heading("セーブ・ロード"))
	for i in range(GameState.SAVE_SLOTS.size()):
		var path: String = GameState.SAVE_SLOTS[i]
		v.add_child(_slot_row("スロット%d" % (i + 1), path, true))
	v.add_child(_slot_row("オートセーブ", GameState.AUTOSAVE_PATH, false))
	v.add_child(UiTheme.sub_label("オートセーブは毎年1月と、1年・5年スキップの完了時に自動で保存されます。"))
	# JSON
	var card2 := UiTheme.card()
	_box.add_child(card2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 8)
	card2.add_child(v2)
	v2.add_child(UiTheme.heading("JSONファイル"))
	v2.add_child(UiTheme.sub_label("好きな場所に保存したり、保存したファイルを読み込んだりできます。"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v2.add_child(h)
	var ex := UiTheme.button("JSONを書き出す")
	ex.pressed.connect(func(): _open_dialog(true))
	h.add_child(ex)
	var im := UiTheme.button("JSONを読み込む")
	im.pressed.connect(func(): _open_dialog(false))
	h.add_child(im)
	# その他
	var card3 := UiTheme.card()
	_box.add_child(card3)
	var v3 := VBoxContainer.new()
	card3.add_child(v3)
	v3.add_child(UiTheme.heading("その他"))
	var back := UiTheme.button("タイトルへ戻る（保存していない進行は失われます）")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): host.show_title())
	v3.add_child(back)


func _slot_row(title: String, path: String, can_save: bool) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var t := UiTheme.label(title, 15, UiTheme.TEXT, true)
	t.custom_minimum_size = Vector2(120, 0)
	h.add_child(t)
	var summary := GameState.read_summary(path)
	var s := UiTheme.sub_label(summary if summary != "" else "（空き）", 14)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s)
	if can_save:
		var sb := UiTheme.button("保存", true)
		sb.pressed.connect(func():
			host.save_to(path)
			refresh({}))
		h.add_child(sb)
	var lb := UiTheme.button("読み込む")
	lb.disabled = summary == "" or summary == "（読み込めません）"
	lb.pressed.connect(func(): host.load_path(path))
	h.add_child(lb)
	return h


func _open_dialog(save: bool) -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.json ; JSONファイル"])
	fd.title = "JSONを書き出す" if save else "JSONを読み込む"
	if save:
		fd.current_file = "society_chronicle.json"
	fd.file_selected.connect(func(p: String):
		if save:
			host.save_to(p)
		else:
			host.load_path(p)
		fd.queue_free())
	fd.canceled.connect(func(): fd.queue_free())
	add_child(fd)
	fd.popup_centered(Vector2i(900, 600))
