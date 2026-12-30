extends Control
## 指证面板：从已获得的线索里选一条出示

signal chosen(clue_id: String)

var question_label: Label
var grid: GridContainer
var count_label: Label
var scroll: ScrollContainer


func _ready() -> void:
	Game.full_rect(self)
	# 半透明遮罩：只盖住对话框以上的区域，指证期间不能靠点击推进剧情，
	# 同时让下面的最后一句证词保持可读。
	# 遮罩从 HUD 按钮那一行下面开始：存档/读档/线索/回想/设置在指证期间要能点
	var dim := ColorRect.new()
	dim.position = Vector2(0, 56)
	dim.size = Vector2(1280, 414)
	dim.color = Color(0.0, 0.0, 0.02, 0.4)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var panel := Panel.new()
	# 底边停在名字牌上方，指证时说话人名字不能被面板压住
	panel.position = Vector2(140, 56)
	panel.size = Vector2(1000, 370)
	panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.05, 0.07, 0.12, 0.95), 20, Color(0.78, 0.68, 0.46, 0.9), 3, 12))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var tag := Game.make_label("指　证", 24, Color(0.78, 0.68, 0.46))
	tag.position = Vector2(30, 16)
	panel.add_child(tag)

	question_label = Game.make_label("", 27, Color(1, 1, 1))
	question_label.position = Vector2(30, 52)
	question_label.size = Vector2(940, 40)
	question_label.clip_text = true
	panel.add_child(question_label)

	scroll = ScrollContainer.new()
	scroll.position = Vector2(30, 102)
	scroll.size = Vector2(940, 198)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)

	count_label = Game.make_label("", 20, Color(0.75, 0.78, 0.85))
	count_label.position = Vector2(30, 314)
	panel.add_child(count_label)

	var giveup := Game.make_button("想不出来……", 22, Color(0.42, 0.3, 0.3))
	giveup.custom_minimum_size = Vector2(210, 46)
	giveup.position = Vector2(760, 306)
	giveup.pressed.connect(_on_giveup)
	panel.add_child(giveup)


func open(question: String) -> void:
	question_label.text = question
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var n := 0
	for id in Game.clue_ids_ordered():
		if not Game.has_clue(id):
			continue
		n += 1
		var b := Game.make_button(Game.clue_name(id), 20, Color(0.2, 0.28, 0.42))
		b.custom_minimum_size = Vector2(300, 50)
		b.clip_text = true
		b.pressed.connect(_on_clue.bind(id))
		grid.add_child(b)
	if n == 0:
		grid.add_child(Game.make_label("（你手上还没有任何线索）", 22, Color(0.7, 0.72, 0.8)))
	count_label.text = "已获得线索 %d 条　·　选错了会记一次失误" % n
	# 上一次指证滚到哪了不能带到这一次，否则列表一打开就是半截
	scroll.scroll_vertical = 0
	visible = true


func _on_clue(id: String) -> void:
	chosen.emit(id)


func _on_giveup() -> void:
	chosen.emit("*")
