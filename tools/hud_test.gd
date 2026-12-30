extends Node
## 临时回归测试：指证期间 HUD 按钮必须能点（用真实鼠标事件点，不是直接调函数）
## 运行：Godot --path <工程> res://tools/hud_test.tscn

var main: Node


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(0.4).timeout
	main.start_new_game()
	var reached := false
	for i in range(8000):
		await get_tree().create_timer(0.02).timeout
		main.skip_mode = true
		if main.waiting == "present":
			reached = true
			break
		if main.waiting == "choice":
			var opts: Array = main.cmds[main.pc].get("options", [])
			for o in opts:
				if str(o.get("cond", "")) == "" or Game.eval_cond(str(o.get("cond", ""))):
					main._on_choice(o)
					break
			continue
		if main.waiting == "ending":
			break
		main._advance()
	print("TEST reached_present=%s file=%s pc=%d" % [str(reached), main.script_file, main.pc])
	if not reached:
		get_tree().quit(1)
		return
	main.skip_mode = false
	main._refresh_mode_buttons()
	main._finish_typing()
	main._refresh_ui_visibility()
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST 指证期间 自动按钮置灰=%s 快进按钮置灰=%s" % [
		str(main.btn_auto.disabled), str(main.btn_skip.disabled)])

	var ok := 0
	var total := 0
	for label in ["线索", "回想", "设置", "存档", "读档", "标题"]:
		var btn: Button = null
		for b in main.hud.get_children():
			if b is Button and b.text == label:
				btn = b
		if btn == null:
			print("TEST 找不到按钮 ", label)
			continue
		total += 1
		_click(btn.get_global_rect().get_center())
		await get_tree().create_timer(0.2).timeout
		var opened: bool = main.screen_open != null
		var back_title: bool = main.title_screen.visible
		var good: bool = opened if label != "标题" else back_title
		if good:
			ok += 1
		print("TEST 点击 %s -> 菜单打开=%s 回到标题=%s 判定=%s" % [
			label, str(opened), str(back_title), "OK" if good else "FAIL"])
		if main.screen_open != null:
			main._close_screen()
		await get_tree().create_timer(0.1).timeout
		if label == "标题":
			break
	print("TEST HUD 可点 %d/%d" % [ok, total])
	get_tree().quit(0 if ok == total else 1)


func _click(pos: Vector2) -> void:
	var vp := main.get_viewport()
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	vp.push_input(mv, true)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	vp.push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	vp.push_input(up, true)
