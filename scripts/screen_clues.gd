extends Control
## 线索簿：左侧列出本档已获得的线索，右侧显示详情

signal closed

var list_box: VBoxContainer
var count_label: Label
var name_label: Label
var group_label: Label
var desc_label: RichTextLabel
var current := ""


func _ready() -> void:
	Game.full_rect(self)
	var bg := ColorRect.new()
	Game.full_rect(bg)
	bg.color = Color(0.04, 0.05, 0.09, 0.97)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var header := Game.make_label("线索簿", 40, Color(0.93, 0.88, 0.75))
	header.position = Vector2(60, 22)
	add_child(header)

	count_label = Game.make_label("", 24, Color(0.78, 0.8, 0.88))
	count_label.position = Vector2(230, 38)
	add_child(count_label)

	var close_btn := Game.make_button("返回", 24)
	close_btn.custom_minimum_size = Vector2(140, 50)
	close_btn.position = Vector2(1080, 22)
	close_btn.pressed.connect(func(): closed.emit())
	add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(60, 100)
	scroll.size = Vector2(380, 570)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(list_box)

	var panel := Panel.new()
	panel.position = Vector2(470, 100)
	panel.size = Vector2(750, 570)
	panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.08, 0.1, 0.16, 0.95), 18, Color(0.78, 0.68, 0.46, 0.7), 2))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	group_label = Game.make_label("", 22, Color(0.78, 0.68, 0.46))
	group_label.position = Vector2(30, 24)
	panel.add_child(group_label)

	name_label = Game.make_label("", 34, Color(1, 1, 1))
	name_label.position = Vector2(30, 60)
	name_label.size = Vector2(690, 50)
	panel.add_child(name_label)

	desc_label = RichTextLabel.new()
	desc_label.bbcode_enabled = false
	desc_label.scroll_active = true
	desc_label.position = Vector2(30, 128)
	desc_label.size = Vector2(690, 412)
	# 描述写长了要能滚轮滚动，所以这里必须能接住鼠标事件
	desc_label.mouse_filter = Control.MOUSE_FILTER_STOP
	desc_label.add_theme_font_size_override("normal_font_size", 26)
	desc_label.add_theme_color_override("default_color", Color(0.92, 0.93, 0.97))
	desc_label.add_theme_constant_override("line_separation", 8)
	panel.add_child(desc_label)


func refresh() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	var ids := Game.clue_ids_ordered()
	var last_group := ""
	var first := ""
	for id in ids:
		if not Game.has_clue(id):
			continue
		if first == "":
			first = id
		var info := Game.clue_info(id)
		var g := str(info.get("group", ""))
		if g != last_group:
			last_group = g
			var gl := Game.make_label(g, 20, Color(0.78, 0.68, 0.46))
			list_box.add_child(gl)
		var b := Game.make_button(str(info.get("name", id)), 22, Color(0.2, 0.28, 0.42))
		b.custom_minimum_size = Vector2(360, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.pressed.connect(_show.bind(id))
		list_box.add_child(b)
	count_label.text = "已收集 %d / %d" % [Game.clues.size(), Game.clue_table.size()]
	if first == "":
		list_box.add_child(Game.make_label("（还没有获得任何线索）", 22, Color(0.6, 0.62, 0.7)))
		current = ""
		group_label.text = ""
		name_label.text = "空"
		desc_label.text = "勘查现场、盘问嫌疑人，线索会记录在这里。"
		return
	if current == "" or not Game.has_clue(current):
		current = first
	_show(current)


func _show(id: String) -> void:
	current = id
	var info := Game.clue_info(id)
	group_label.text = str(info.get("group", ""))
	name_label.text = str(info.get("name", id))
	desc_label.text = str(info.get("desc", ""))
