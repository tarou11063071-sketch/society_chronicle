class_name PlaceholderTab
extends Control
## まだ中身のないタブ。「第2回以降で実装予定」と表示する。

var _title := ""


func _init(title: String = "") -> void:
	_title = title
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var card := UiTheme.card(28)
	card.custom_minimum_size = Vector2(480, 0)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	v.add_child(UiTheme.heading(_title, 24))
	v.add_child(UiTheme.label("第2回以降で実装予定", 16, UiTheme.SUB))


func refresh(_state: Dictionary) -> void:
	pass
