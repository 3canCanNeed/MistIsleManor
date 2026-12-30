extends Control
## 标题画面

signal start_new
signal continue_game
signal open_load
signal open_gallery
signal open_settings
signal quit_game

var btn_continue: Button


func _ready() -> void:
	Game.full_rect(self)

	var bg := TextureRect.new()
	Game.full_rect(bg)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture = Game.find_texture("res://art/ui/", "title")
	add_child(bg)
	if bg.texture == null:
		var c := ColorRect.new()
		Game.full_rect(c)
		c.color = Color(0.06, 0.08, 0.13)
		add_child(c)
		move_child(c, 0)

	var shade := ColorRect.new()
	Game.full_rect(shade)
	shade.color = Color(0.02, 0.03, 0.06, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)

	var title := Game.make_label("雾屿馆杀人事件", 62, Color(0.95, 0.92, 0.85))
	title.position = Vector2(70, 66)
	add_child(title)

	var sub := Game.make_label("～ 暴雨、密室与六个谎言 ～", 30, Color(0.78, 0.68, 0.46))
	sub.position = Vector2(78, 158)
	add_child(sub)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(78, 286)
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var items := [
		["开始游戏", func(): start_new.emit()],
		["继续游戏", func(): continue_game.emit()],
		["读取存档", func(): open_load.emit()],
		["结局与图鉴", func(): open_gallery.emit()],
		["设置", func(): open_settings.emit()],
		["退出", func(): quit_game.emit()],
	]
	for it in items:
		var b := Game.make_button(it[0], 26, Color(0.24, 0.34, 0.48))
		b.custom_minimum_size = Vector2(320, 52)
		b.pressed.connect(it[1])
		vbox.add_child(b)
		if it[0] == "继续游戏":
			btn_continue = b

	var foot := Game.make_label("点击「开始游戏」进入序章  ·  剧本与美术由 AI 创作", 20, Color(0.85, 0.87, 0.92, 0.85))
	foot.position = Vector2(78, 676)
	add_child(foot)

	refresh()


func refresh() -> void:
	if btn_continue != null:
		btn_continue.disabled = Game.most_recent_slot() == ""
