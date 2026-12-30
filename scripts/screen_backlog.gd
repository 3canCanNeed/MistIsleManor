extends Control
## 对话回想

signal closed

var vbox: VBoxContainer
var scroll: ScrollContainer


func _ready() -> void:
	Game.full_rect(self)
	var bg := ColorRect.new()
	Game.full_rect(bg)
	bg.color = Color(0.07, 0.05, 0.16, 0.95)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var header := Game.make_label("对话回想", 40, Color(1.0, 0.85, 0.93))
	header.position = Vector2(60, 28)
	add_child(header)

	var close_btn := Game.make_button("返回", 24, Color(0.45, 0.35, 0.75))
	close_btn.custom_minimum_size = Vector2(140, 50)
	close_btn.position = Vector2(1080, 26)
	close_btn.pressed.connect(func(): closed.emit())
	add_child(close_btn)

	scroll = ScrollContainer.new()
	scroll.position = Vector2(60, 100)
	scroll.size = Vector2(1160, 580)
	add_child(scroll)

	vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)


func refresh(entries: Array) -> void:
	for c in vbox.get_children():
		vbox.remove_child(c)
		c.queue_free()
	for e in entries:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var name_txt := str(e.get("name", ""))
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.fit_content = true
		l.scroll_active = false
		l.custom_minimum_size = Vector2(1120, 0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("normal_font_size", 24)
		l.add_theme_font_size_override("bold_font_size", 24)
		var col := str(e.get("color", "#ffffff"))
		if name_txt != "":
			l.text = "[b][color=#%s]%s[/color][/b]\n%s" % [col, name_txt, str(e.get("text", ""))]
		else:
			l.text = "[color=#d8d8e8]%s[/color]" % str(e.get("text", ""))
		vbox.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
