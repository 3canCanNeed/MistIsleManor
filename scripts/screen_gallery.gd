extends Control
## 结局、CG 与角色图鉴

signal closed

var tabs: TabContainer
var ending_vbox: VBoxContainer
var cg_grid: GridContainer
var char_list: VBoxContainer
var char_portrait: TextureRect
var char_name_label: Label
var char_title_label: Label
var char_desc_label: RichTextLabel
var viewer: TextureRect
var current_char := ""


func _ready() -> void:
	Game.full_rect(self)
	var bg := ColorRect.new()
	Game.full_rect(bg)
	bg.color = Color(0.04, 0.05, 0.09, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var header := Game.make_label("图鉴", 40, Color(0.93, 0.88, 0.75))
	header.position = Vector2(60, 24)
	add_child(header)

	var close_btn := Game.make_button("返回", 24, Color(0.45, 0.35, 0.75))
	close_btn.custom_minimum_size = Vector2(140, 50)
	close_btn.position = Vector2(1080, 22)
	close_btn.pressed.connect(func(): closed.emit())
	add_child(close_btn)

	tabs = TabContainer.new()
	tabs.position = Vector2(60, 96)
	tabs.size = Vector2(1160, 590)
	tabs.add_theme_font_size_override("font_size", 24)
	add_child(tabs)

	# 结局
	var tab_end := Control.new()
	tabs.add_child(tab_end)
	tabs.set_tab_title(0, "结局")
	var scroll_end := ScrollContainer.new()
	Game.full_rect(scroll_end)
	tab_end.add_child(scroll_end)
	ending_vbox = VBoxContainer.new()
	ending_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ending_vbox.add_theme_constant_override("separation", 10)
	scroll_end.add_child(ending_vbox)

	# CG
	var tab_cg := Control.new()
	tabs.add_child(tab_cg)
	tabs.set_tab_title(1, "CG")
	var scroll_cg := ScrollContainer.new()
	Game.full_rect(scroll_cg)
	tab_cg.add_child(scroll_cg)
	cg_grid = GridContainer.new()
	cg_grid.columns = 4
	cg_grid.add_theme_constant_override("h_separation", 14)
	cg_grid.add_theme_constant_override("v_separation", 14)
	scroll_cg.add_child(cg_grid)

	# 角色
	var tab_char := Control.new()
	tabs.add_child(tab_char)
	tabs.set_tab_title(2, "角色")
	# 角色按钮有 11 个，直接排会超出标签页高度，放进滚动容器里
	var scroll_char := ScrollContainer.new()
	scroll_char.position = Vector2(10, 10)
	scroll_char.size = Vector2(232, 560)
	scroll_char.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_char.add_child(scroll_char)
	char_list = VBoxContainer.new()
	char_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_list.add_theme_constant_override("separation", 8)
	scroll_char.add_child(char_list)

	char_portrait = TextureRect.new()
	char_portrait.position = Vector2(250, 0)
	char_portrait.size = Vector2(430, 580)
	char_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	char_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_char.add_child(char_portrait)

	char_name_label = Game.make_label("", 40, Color(1, 1, 1))
	char_name_label.position = Vector2(700, 40)
	tab_char.add_child(char_name_label)
	char_title_label = Game.make_label("", 26, Color(1.0, 0.75, 0.88))
	char_title_label.position = Vector2(704, 100)
	tab_char.add_child(char_title_label)
	char_desc_label = RichTextLabel.new()
	char_desc_label.bbcode_enabled = true
	char_desc_label.position = Vector2(704, 150)
	char_desc_label.size = Vector2(430, 400)
	char_desc_label.add_theme_font_size_override("normal_font_size", 23)
	char_desc_label.add_theme_color_override("default_color", Color(0.95, 0.95, 1.0))
	tab_char.add_child(char_desc_label)

	# CG 全屏查看
	viewer = TextureRect.new()
	Game.full_rect(viewer)
	viewer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	viewer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	viewer.visible = false
	viewer.mouse_filter = Control.MOUSE_FILTER_STOP
	viewer.gui_input.connect(_on_viewer_input)
	add_child(viewer)


func _on_viewer_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		viewer.visible = false


func refresh() -> void:
	viewer.visible = false
	for c in ending_vbox.get_children():
		ending_vbox.remove_child(c)
		c.queue_free()
	for e in Game.ending_table:
		var id := str(e.get("id", ""))
		var unlocked := Game.unlocked_endings.has(id)
		var text := "★ %s　%s" % [str(e.get("title", "")), str(e.get("type", ""))] if unlocked else "？？？　（未解锁）"
		var l := Game.make_label(text, 26, Color(0.93, 0.9, 0.82) if unlocked else Color(0.5, 0.52, 0.6))
		ending_vbox.add_child(l)
	if Game.ending_table.is_empty():
		ending_vbox.add_child(Game.make_label("（尚未登记结局）", 24, Color(0.7, 0.7, 0.8)))

	for c in cg_grid.get_children():
		cg_grid.remove_child(c)
		c.queue_free()
	for cg in Game.cg_table:
		var cid := str(cg.get("id", ""))
		var unlocked := Game.unlocked_cgs.has(cid)
		var b := Button.new()
		b.custom_minimum_size = Vector2(270, 152)
		b.text = "" if unlocked else "？？？"
		Game.style_button(b, 18, Color(0.3, 0.24, 0.55))
		b.disabled = not unlocked
		if unlocked:
			var tex := Game.find_texture("res://art/cg/", cid)
			if tex != null:
				b.text = ""
				var t := TextureRect.new()
				Game.full_rect(t)
				t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				t.texture = tex
				t.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_child(t)
			b.pressed.connect(_show_cg.bind(cid))
		cg_grid.add_child(b)
	if Game.cg_table.is_empty():
		cg_grid.add_child(Game.make_label("（尚未登记 CG）", 24, Color(0.7, 0.7, 0.8)))

	for c in char_list.get_children():
		char_list.remove_child(c)
		c.queue_free()
	for id in Game.cast_ids:
		if not Game.characters.has(id):
			continue
		var info: Dictionary = Game.characters[id]
		var b2 := Game.make_button(str(info.get("name", id)), 22, Color(0.22, 0.3, 0.42))
		b2.custom_minimum_size = Vector2(220, 54)
		b2.pressed.connect(_show_char.bind(id))
		char_list.add_child(b2)
	if current_char == "" and Game.cast_ids.size() > 0:
		_show_char(Game.cast_ids[0])
	else:
		_show_char(current_char)


func _show_cg(cid: String) -> void:
	var tex := Game.find_texture("res://art/cg/", cid)
	if tex == null:
		return
	viewer.texture = tex
	viewer.visible = true


func _show_char(id: String) -> void:
	current_char = id
	var info: Dictionary = Game.characters.get(id, {})
	char_name_label.text = str(info.get("name", id))
	char_name_label.add_theme_color_override("font_color", Color(str(info.get("color", "#ffffff"))))
	char_title_label.text = str(info.get("title", ""))
	char_desc_label.text = str(info.get("desc", ""))
	char_portrait.texture = Game.find_texture("res://art/ch/%s/" % id, "normal")
