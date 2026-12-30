extends Control
## 设置界面

signal closed
signal changed

var rows: Dictionary = {}
var fullscreen_btn: CheckButton


func _ready() -> void:
	Game.full_rect(self)
	var bg := ColorRect.new()
	Game.full_rect(bg)
	bg.color = Color(0.07, 0.05, 0.16, 0.95)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var header := Game.make_label("设置", 40, Color(1.0, 0.85, 0.93))
	header.position = Vector2(60, 28)
	add_child(header)

	var close_btn := Game.make_button("返回", 24, Color(0.45, 0.35, 0.75))
	close_btn.custom_minimum_size = Vector2(140, 50)
	close_btn.position = Vector2(1080, 26)
	close_btn.pressed.connect(func(): closed.emit())
	add_child(close_btn)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(160, 130)
	vbox.size = Vector2(960, 520)
	vbox.add_theme_constant_override("separation", 26)
	add_child(vbox)

	_add_slider(vbox, "text_speed", "文字速度", 10.0, 200.0, 5.0)
	_add_slider(vbox, "auto_delay", "自动播放间隔（秒）", 0.4, 4.0, 0.1)
	_add_slider(vbox, "bgm_volume", "音乐音量", 0.0, 1.0, 0.05)
	_add_slider(vbox, "se_volume", "音效音量", 0.0, 1.0, 0.05)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	vbox.add_child(h)
	var fl := Game.make_label("全屏显示", 26, Color(1, 1, 1))
	fl.custom_minimum_size = Vector2(320, 40)
	h.add_child(fl)
	fullscreen_btn = CheckButton.new()
	fullscreen_btn.custom_minimum_size = Vector2(80, 44)
	fullscreen_btn.toggled.connect(func(v: bool):
		Game.settings["fullscreen"] = v
		Game.save_settings()
		changed.emit())
	h.add_child(fullscreen_btn)

	var tip := Game.make_label("快捷键：空格/回车 推进　A 自动　S 快进　L 回想　Esc 设置", 22, Color(0.85, 0.85, 0.95))
	tip.position = Vector2(160, 640)
	add_child(tip)

	refresh()


func _add_slider(parent: Control, key: String, label_text: String, min_v: float, max_v: float, step_v: float) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	parent.add_child(h)
	var l := Game.make_label(label_text, 26, Color(1, 1, 1))
	l.custom_minimum_size = Vector2(320, 40)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.custom_minimum_size = Vector2(460, 40)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float):
		Game.settings[key] = v
		Game.save_settings()
		changed.emit())
	h.add_child(s)
	var v := Game.make_label("", 24, Color(1.0, 0.8, 0.9))
	v.custom_minimum_size = Vector2(100, 40)
	h.add_child(v)
	rows[key] = {"slider": s, "value": v, "min": min_v, "max": max_v}


func refresh() -> void:
	for key in rows.keys():
		var r: Dictionary = rows[key]
		var s: HSlider = r["slider"]
		var v: Label = r["value"]
		var val := Game.setting_float(key, s.min_value)
		s.set_value_no_signal(val)
		if key.ends_with("volume"):
			v.text = "%d%%" % int(round(val * 100.0))
		else:
			v.text = "%.1f" % val
	fullscreen_btn.set_pressed_no_signal(Game.setting_bool("fullscreen", false))
