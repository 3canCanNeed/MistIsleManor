extends Node
## 回归测试：正常存读档往返、回想不重复、读档后 BGM 跟着换、存档被改坏时不能把游戏停在半截状态里
## 运行：Godot --path <工程> res://tools/load_test.tscn

var main: Node
var fails := 0


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	# 兜底：测试脚本出错时也不要挂住进程
	get_tree().create_timer(60.0).timeout.connect(func(): get_tree().quit(2))
	_run()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", msg])


func _drive(limit: int) -> void:
	for i in limit:
		await get_tree().create_timer(0.05).timeout
		if main.waiting == "click" and not main.typing:
			return
		if main.waiting == "choice" or main.waiting == "present" or main.waiting == "ending":
			return
		main._advance()


func _last_two_same() -> bool:
	if main.backlog.size() < 2:
		return false
	var a: Dictionary = main.backlog[-1]
	var b: Dictionary = main.backlog[-2]
	return str(a.get("text", "")) == str(b.get("text", "")) and str(a.get("name", "")) == str(b.get("name", ""))


func _run() -> void:
	await get_tree().create_timer(0.4).timeout
	main.start_new_game()
	await _drive(400)
	var before_file: String = main.script_file
	var before_pc: int = main.pc
	var before_clues: int = Game.clues.size()
	var saved_bgm: String = main.current_bgm
	print("TEST 存档前 file=%s pc=%d clues=%d waiting=%s bgm=%s" % [
		before_file, before_pc, before_clues, main.waiting, saved_bgm])

	# ---- 正常读档：状态对上、回想不重复 ----
	main._save_to_slot("99")
	await get_tree().create_timer(0.2).timeout
	main._load_from_slot("99")
	await get_tree().create_timer(0.3).timeout
	print("TEST 正常读档 file=%s pc=%d clues=%d waiting=%s 对话框=%s 标题=%s" % [
		main.script_file, main.pc, Game.clues.size(), main.waiting,
		str(main.dialog_panel.visible), str(main.title_screen.visible)])
	_check(main.waiting != "" and not main.title_screen.visible, "正常读档后停在可交互状态")
	_check(not _last_two_same(), "读档后回想末尾没有重复的台词")

	# ---- 换场景再读档：BGM 必须换成存档里的那首 ----
	main._clear_stage()
	main._load_script("c02")
	main.pc = 0
	main._run()
	await _drive(400)
	var other_bgm: String = main.current_bgm
	var other_stream: AudioStream = main.bgm_player.stream
	main._load_from_slot("99")
	await get_tree().create_timer(0.4).timeout
	var same_stream: bool = main.bgm_player.stream == other_stream
	print("TEST 换场后 bgm=%s 读档后 bgm=%s 音频流没变=%s" % [other_bgm, main.current_bgm, str(same_stream)])
	_check(main.current_bgm == saved_bgm, "读档后 BGM 名字是存档里的那首")
	_check(not same_stream, "读档后真的换成了存档里的曲子（不是继续播上一场景的）")

	# ---- 坏存档：pc 写成对象、clues 写成字符串、backlog 写成数字 ----
	var path: String = Game.slot_path("99")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var d: Dictionary = raw
	d["pc"] = {"bad": 1}
	d["clues"] = "not-an-array"
	d["backlog"] = 42
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	main._load_from_slot("99")
	await get_tree().create_timer(0.3).timeout
	print("TEST 坏存档读档 file=%s pc=%d clues=%d waiting=%s 对话框=%s 标题=%s" % [
		main.script_file, main.pc, Game.clues.size(), main.waiting,
		str(main.dialog_panel.visible), str(main.title_screen.visible)])
	_check(main.waiting != "" and not main.title_screen.visible, "坏存档后状态仍然正常")

	Game.delete_slot("99")
	print("TEST 失败 %d 项" % fails)
	get_tree().quit(1 if fails > 0 else 0)
