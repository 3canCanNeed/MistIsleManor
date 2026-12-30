extends Control
## 视觉小说主控：画面层、对话框、剧本执行、存档读档、各界面调度

const Parser := preload("res://scripts/script_parser.gd")
const ScreenTitle := preload("res://scripts/screen_title.gd")
const ScreenSaveLoad := preload("res://scripts/screen_saveload.gd")
const ScreenBacklog := preload("res://scripts/screen_backlog.gd")
const ScreenSettings := preload("res://scripts/screen_settings.gd")
const ScreenGallery := preload("res://scripts/screen_gallery.gd")
const ScreenClues := preload("res://scripts/screen_clues.gd")
const ScreenPresent := preload("res://scripts/screen_present.gd")

const SCRIPT_DIR := "res://data/script/"
const BG_DIR := "res://art/bg/"
const CG_DIR := "res://art/cg/"
const CH_DIR := "res://art/ch/"
const BGM_DIR := "res://audio/bgm/"
const SE_DIR := "res://audio/se/"
const UI_DIR := "res://art/ui/"

const POS_X := {"farleft": 0.14, "left": 0.28, "center": 0.5, "right": 0.72, "farright": 0.86}
const DIM := Color(0.62, 0.62, 0.7)

# ---- 画面层 ----
var world: Control
var bg_back: TextureRect
var bg_front: TextureRect
var char_layer: Control
var cg_rect: TextureRect
var flash_rect: ColorRect
var fade_rect: ColorRect

# ---- UI ----
var ui_root: Control
var click_catcher: Control
var dialog_panel: Panel
var name_panel: PanelContainer
var name_label: Label
var text_label: RichTextLabel
var next_label: Label
var hud: HBoxContainer
var btn_auto: Button
var btn_skip: Button
var choice_box: VBoxContainer
var chapter_box: Control
var chapter_title_label: Label
var toast_label: Label
var ending_box: Control
var ending_title_label: Label
var ending_sub_label: Label

var bgm_player: AudioStreamPlayer
var se_player: AudioStreamPlayer
var amb_player: AudioStreamPlayer

var title_screen: Control
var saveload_screen: Control
var backlog_screen: Control
var settings_screen: Control
var gallery_screen: Control
var clue_screen: Control
var present_screen: Control

# ---- 剧本状态 ----
var script_file := ""
var cmds: Array = []
var labels: Dictionary = {}
var pc := 0
var shown: Dictionary = {}
var current_bg := ""
var current_bgm := ""
var current_cg := ""
var current_amb := ""
var _present_options: Array = []
var chapter_text := ""
var backlog: Array = []
var typing := false
var type_chars := 0.0
var type_total := 0
var waiting := ""
var wait_left := 0.0
var auto_mode := false
var skip_mode := false
var auto_timer := 0.0
var in_game := false
var ui_hidden := false
var screen_open: Control = null
var busy := false
var name_visible_intent := false
var _run_pending := false
var _pending_thumb: Image = null
## 读档后要重跑「存档时正停在的那条指令」：那句话已经在回想里了，不能再记一遍
var _replaying := false
## 正在淡出的立绘：已经从 shown 里摘掉，但节点还挂在图层上等补间跑完
## 元素是 {"node": TextureRect, "tw": Tween}
var _fading: Array = []
var _bg_tween: Tween
var _cg_tween: Tween
var _fade_tween: Tween
var _flash_tween: Tween
var _shake_tween: Tween
var _chapter_tween: Tween
var _ending_tween: Tween
var _toast_tween: Tween
var _watchdog_hits := 0
var _quitting := false
var blink := 0.0
var toast_time := 0.0


func _ready() -> void:
	# 关闭「点叉直接退出」，改由 _quit_game 统一收尾，保证音频播放对象先释放
	get_tree().set_auto_accept_quit(false)
	theme = _build_theme()
	_build_world()
	_build_ui()
	_build_audio()
	_build_screens()
	_apply_volumes()
	show_title()
	if OS.get_environment("VN_AUTOTEST") != "":
		_autotest()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_game()


func _quit_game() -> void:
	# 先停音频，再等音频线程把播放对象释放掉，否则引擎退出时会报告资源残留
	if _quitting:
		return
	_quitting = true
	_stop_audio()
	await get_tree().create_timer(0.12).timeout
	get_tree().quit()


func _stop_audio() -> void:
	if bgm_player != null:
		bgm_player.stop()
		bgm_player.stream = null
	if se_player != null:
		se_player.stop()
		se_player.stream = null
	if amb_player != null:
		amb_player.stop()
		amb_player.stream = null


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Game.font
	t.default_font_size = 24
	return t


# =====================================================================
#  搭建
# =====================================================================

func _build_world() -> void:
	world = Control.new()
	Game.full_rect(world)
	add_child(world)

	bg_back = _make_full_tex()
	world.add_child(bg_back)
	bg_front = _make_full_tex()
	bg_front.modulate.a = 0.0
	world.add_child(bg_front)

	char_layer = Control.new()
	Game.full_rect(char_layer)
	world.add_child(char_layer)

	cg_rect = _make_full_tex()
	cg_rect.visible = false
	world.add_child(cg_rect)

	flash_rect = ColorRect.new()
	Game.full_rect(flash_rect)
	flash_rect.color = Color(1, 1, 1, 0)
	world.add_child(flash_rect)

	fade_rect = ColorRect.new()
	Game.full_rect(fade_rect)
	fade_rect.color = Color(0, 0, 0, 0)
	world.add_child(fade_rect)


func _make_full_tex() -> TextureRect:
	var r := TextureRect.new()
	Game.full_rect(r)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	return r


func _build_ui() -> void:
	ui_root = Control.new()
	Game.full_rect(ui_root)
	add_child(ui_root)

	click_catcher = Control.new()
	click_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	click_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	click_catcher.gui_input.connect(_on_catcher_input)
	ui_root.add_child(click_catcher)

	# 对话框
	dialog_panel = Panel.new()
	dialog_panel.position = Vector2(60, 474)
	dialog_panel.size = Vector2(1160, 216)
	dialog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog_panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.09, 0.07, 0.2, 0.86), 22, Color(1.0, 0.58, 0.78, 0.95), 3, 10))
	ui_root.add_child(dialog_panel)

	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.scroll_active = false
	text_label.position = Vector2(34, 26)
	text_label.size = Vector2(1092, 150)
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label.add_theme_font_size_override("normal_font_size", 29)
	text_label.add_theme_font_size_override("bold_font_size", 29)
	text_label.add_theme_color_override("default_color", Color(1, 1, 1))
	text_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	text_label.add_theme_constant_override("shadow_offset_x", 2)
	text_label.add_theme_constant_override("shadow_offset_y", 2)
	text_label.add_theme_constant_override("line_separation", 8)
	dialog_panel.add_child(text_label)

	next_label = Game.make_label("▼", 26, Color(1.0, 0.75, 0.88))
	next_label.position = Vector2(1104, 168)
	dialog_panel.add_child(next_label)

	# 名字牌
	name_panel = PanelContainer.new()
	name_panel.position = Vector2(86, 430)
	name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.16, 0.1, 0.32, 0.94), 14, Color(1.0, 0.75, 0.88, 1.0), 2, 6))
	ui_root.add_child(name_panel)
	name_label = Game.make_label("", 27, Color(1, 1, 1))
	name_panel.add_child(name_label)

	# HUD
	hud = HBoxContainer.new()
	hud.position = Vector2(1280 - 60 - 8 * 92, 14)
	hud.add_theme_constant_override("separation", 6)
	# 按钮之间的缝隙不要吞掉点击，否则点在缝隙上无法推进剧情
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(hud)
	var items := [
		["自动", _on_auto_pressed], ["快进", _on_skip_pressed], ["存档", _on_save_pressed],
		["读档", _on_load_pressed], ["线索", _on_clues_pressed], ["回想", _on_backlog_pressed],
		["设置", _on_settings_pressed], ["标题", _on_title_pressed]
	]
	for it in items:
		var b := Game.make_button(it[0], 19, Color(0.45, 0.35, 0.75))
		b.custom_minimum_size = Vector2(86, 40)
		b.pressed.connect(it[1])
		hud.add_child(b)
		if it[0] == "自动":
			btn_auto = b
		elif it[0] == "快进":
			btn_skip = b

	# 选项
	choice_box = VBoxContainer.new()
	# 选项区夹在 HUD 按钮（底边 54）和名字牌（顶边 430）之间，选项多了也不会压到名字牌
	choice_box.position = Vector2(240, 60)
	choice_box.size = Vector2(800, 370)
	choice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_box.add_theme_constant_override("separation", 18)
	choice_box.visible = false
	ui_root.add_child(choice_box)

	# 章节标题
	chapter_box = Control.new()
	Game.full_rect(chapter_box)
	chapter_box.visible = false
	ui_root.add_child(chapter_box)
	var dim := ColorRect.new()
	Game.full_rect(dim)
	dim.color = Color(0.05, 0.03, 0.12, 0.72)
	chapter_box.add_child(dim)
	chapter_title_label = Game.make_label("", 56, Color(1.0, 0.86, 0.93))
	chapter_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Game.full_rect(chapter_title_label)
	chapter_box.add_child(chapter_title_label)

	# 提示
	# 放在名字牌那一行、对话框正上方：HUD（14..54）、选项区（60..430）、指证面板（56..426）
	# 都不会被它压住。放在 70 的话，5 个选项的第一项和指证面板的标题会跟提示文字叠在一起。
	# 菜单打开时由 _process 挪到顶部中间（那里只有左边的标题和右边的返回按钮）
	toast_label = Game.make_label("", 24, Color(1, 1, 1))
	toast_label.position = Vector2(0, 430)
	toast_label.size = Vector2(1280, 40)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.modulate.a = 0.0
	ui_root.add_child(toast_label)

	# 结局卡
	ending_box = Control.new()
	Game.full_rect(ending_box)
	ending_box.visible = false
	ui_root.add_child(ending_box)
	var ebg := ColorRect.new()
	Game.full_rect(ebg)
	ebg.color = Color(0.04, 0.02, 0.1, 0.92)
	ending_box.add_child(ebg)
	var evb := VBoxContainer.new()
	Game.full_rect(evb)
	evb.alignment = BoxContainer.ALIGNMENT_CENTER
	evb.add_theme_constant_override("separation", 24)
	ending_box.add_child(evb)
	ending_sub_label = Game.make_label("— 结局 —", 30, Color(1.0, 0.7, 0.85))
	ending_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	evb.add_child(ending_sub_label)
	ending_title_label = Game.make_label("", 60, Color(1, 1, 1))
	ending_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	evb.add_child(ending_title_label)
	var hint := Game.make_label("点击任意处返回标题", 22, Color(0.8, 0.8, 0.9))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	evb.add_child(hint)
	_apply_theme()


func _apply_theme() -> void:
	# 悬疑题材的配色：深蓝黑底 + 暗金描边。集中在这里改，不必逐条改上面的搭建代码
	dialog_panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.05, 0.07, 0.12, 0.88), 22, Color(0.78, 0.68, 0.46, 0.9), 3, 10))
	name_panel.add_theme_stylebox_override("panel",
		Game.box(Color(0.1, 0.13, 0.2, 0.95), 14, Color(0.78, 0.68, 0.46, 1.0), 2, 6))
	next_label.add_theme_color_override("font_color", Color(0.85, 0.78, 0.55))
	chapter_title_label.add_theme_color_override("font_color", Color(0.93, 0.88, 0.75))
	ending_sub_label.add_theme_color_override("font_color", Color(0.78, 0.68, 0.46))
	if chapter_box.get_child_count() > 0 and chapter_box.get_child(0) is ColorRect:
		(chapter_box.get_child(0) as ColorRect).color = Color(0.02, 0.03, 0.06, 0.8)
	if ending_box.get_child_count() > 0 and ending_box.get_child(0) is ColorRect:
		(ending_box.get_child(0) as ColorRect).color = Color(0.03, 0.04, 0.07, 0.94)
	for b in hud.get_children():
		if b is Button:
			Game.style_button(b as Button, 19, Color(0.22, 0.3, 0.42))


func _build_audio() -> void:
	bgm_player = AudioStreamPlayer.new()
	add_child(bgm_player)
	se_player = AudioStreamPlayer.new()
	add_child(se_player)
	amb_player = AudioStreamPlayer.new()
	add_child(amb_player)


func _exit_tree() -> void:
	# 退出时停掉音频并释放流，避免引擎在退出时报告资源残留
	_stop_audio()


func _build_screens() -> void:
	# 指证面板要压在对话框之上、菜单之下：菜单打开时能盖住它，关掉后它还在
	present_screen = ScreenPresent.new()
	present_screen.visible = false
	add_child(present_screen)
	present_screen.chosen.connect(_on_present_chosen)

	title_screen = ScreenTitle.new()
	add_child(title_screen)
	title_screen.start_new.connect(start_new_game)
	title_screen.continue_game.connect(_on_continue_pressed)
	title_screen.open_load.connect(func(): _open_saveload("load"))
	title_screen.open_gallery.connect(_open_gallery)
	title_screen.open_settings.connect(_open_settings)
	title_screen.quit_game.connect(_quit_game)

	saveload_screen = ScreenSaveLoad.new()
	saveload_screen.visible = false
	add_child(saveload_screen)
	saveload_screen.slot_chosen.connect(_on_slot_chosen)
	saveload_screen.closed.connect(_close_screen)

	backlog_screen = ScreenBacklog.new()
	backlog_screen.visible = false
	add_child(backlog_screen)
	backlog_screen.closed.connect(_close_screen)

	settings_screen = ScreenSettings.new()
	settings_screen.visible = false
	add_child(settings_screen)
	settings_screen.closed.connect(_close_screen)
	settings_screen.changed.connect(_apply_volumes)

	gallery_screen = ScreenGallery.new()
	gallery_screen.visible = false
	add_child(gallery_screen)
	gallery_screen.closed.connect(_close_screen)

	clue_screen = ScreenClues.new()
	clue_screen.visible = false
	add_child(clue_screen)
	clue_screen.closed.connect(_close_screen)

	# 提示文字挪到最上层：存档/读档等界面打开时也能看到「已存档」等反馈
	if toast_label != null and toast_label.get_parent() != null:
		toast_label.get_parent().remove_child(toast_label)
		add_child(toast_label)


# =====================================================================
#  标题与流程
# =====================================================================

func show_title() -> void:
	in_game = false
	auto_mode = false
	skip_mode = false
	waiting = ""
	_replaying = false
	_close_screen()
	get_viewport().gui_release_focus()
	_clear_stage()
	_refresh_mode_buttons()
	ui_root.visible = false
	title_screen.visible = true
	title_screen.refresh()
	_play_bgm("title")


func start_new_game() -> void:
	Game.reset_vars()
	backlog = []
	chapter_text = ""
	_replaying = false
	_close_screen()
	get_viewport().gui_release_focus()
	title_screen.visible = false
	ui_root.visible = true
	in_game = true
	waiting = ""
	typing = false
	auto_mode = false
	skip_mode = false
	_refresh_mode_buttons()
	if not _load_script("c00"):
		show_title()
		return
	pc = 0
	_run()


func _on_continue_pressed() -> void:
	var s := Game.most_recent_slot()
	if s == "":
		_toast("没有找到存档")
		return
	_load_from_slot(s)


# =====================================================================
#  剧本执行
# =====================================================================

func _load_script(file: String) -> bool:
	var path := SCRIPT_DIR + file + ".txt"
	var parsed := Parser.parse_file(path)
	if parsed.is_empty():
		push_error("剧本不存在: " + path)
		_toast("剧本缺失：" + file)
		return false
	script_file = file
	cmds = parsed["cmds"]
	labels = parsed["labels"]
	return true


func _run() -> void:
	if busy:
		_run_pending = true
		return
	busy = true
	var guard := 0
	while pc < cmds.size() and guard < 20000:
		guard += 1
		var cmd: Dictionary = cmds[pc]
		var c := str(cmd.get("cmd", ""))
		if c == "text" or c == "choice" or c == "present":
			# 文本、选项与指证要让 pc 停在当前指令上：读档要回到这一步，选项里的自动存档才不会跳步
			if c == "choice" or c == "present":
				var opts: Array = cmd.get("options", [])
				if opts.is_empty():
					pc += 1
					continue
		else:
			pc += 1
		if _exec(cmd):
			break
	busy = false
	_watchdog_hits = 0
	if waiting == "":
		if pc >= cmds.size():
			_do_ending("none 未完待续")
		elif guard >= 20000:
			push_error("剧本执行超过上限，疑似跳转死循环")
			_toast("剧本出现异常循环")
			_do_ending("none 未完待续")
	if _run_pending:
		_run_pending = false
		if waiting == "":
			_run()


func _script_error(msg: String) -> void:
	push_error(msg)
	_toast(msg)
	_do_ending("none 未完待续")


func _exec(cmd: Dictionary) -> bool:
	var c := str(cmd.get("cmd", ""))
	var args: PackedStringArray = cmd.get("args", PackedStringArray())
	match c:
		"text":
			_do_text(cmd)
			return true
		"choice":
			_do_choice(cmd)
			return true
		"present":
			_do_present(cmd)
			return true
		"clue":
			_do_clue(args[0] if args.size() > 0 else "")
		"amb":
			_play_amb(args[0] if args.size() > 0 else "")
		"ambstop":
			_stop_amb()
		"wait":
			wait_left = float(args[0]) if args.size() > 0 else 0.5
			waiting = "wait"
			return true
		"label":
			pass
		"jump":
			var target := args[0] if args.size() > 0 else ""
			if not _do_jump(target):
				_script_error("跳转目标不存在：" + target)
				return true
		"jump_index":
			var to := int(cmd.get("to", -1))
			pc = cmds.size() if to < 0 else mini(to, cmds.size())
		"if":
			if not Game.eval_cond(str(cmd.get("cond", ""))):
				var ft := int(cmd.get("false_to", -1))
				pc = cmds.size() if ft < 0 else mini(ft, cmds.size())
		"bg":
			_set_bg(args[0] if args.size() > 0 else "", float(args[1]) if args.size() > 1 else 0.6)
		"cg":
			_set_cg(args[0] if args.size() > 0 else "", float(args[1]) if args.size() > 1 else 0.6)
		"hidecg":
			_hide_cg(float(args[0]) if args.size() > 0 else 0.3)
		"bgm":
			_play_bgm(args[0] if args.size() > 0 else "")
		"bgmstop":
			bgm_player.stop()
			current_bgm = ""
		"se":
			_play_se(args[0] if args.size() > 0 else "")
		"show":
			_show_char(args[0] if args.size() > 0 else "",
				args[1] if args.size() > 1 else "normal",
				args[2] if args.size() > 2 else "center",
				float(args[3]) if args.size() > 3 else 0.3)
		"hide":
			_hide_char(args[0] if args.size() > 0 else "", float(args[1]) if args.size() > 1 else 0.3)
		"hideall":
			_hide_all(float(args[0]) if args.size() > 0 else 0.3)
		"expr":
			if args.size() >= 2:
				_set_expr(args[0], args[1])
		"move":
			if args.size() >= 2:
				_move_char(args[0], args[1], float(args[2]) if args.size() > 2 else 0.3)
		"effect":
			for a in args:
				Game.apply_effect(a)
		"chapter":
			# 快进时不弹章节卡：卡片是实时补间，快进会在卡片消失前就跑过去，后面的文字会压在卡片下面
			if skip_mode:
				chapter_text = str(cmd.get("text", ""))
				_kill_tween(_chapter_tween)
				chapter_box.visible = false
				_autosave()
			else:
				_show_chapter(str(cmd.get("text", "")))
				return true
		"title":
			chapter_text = str(cmd.get("text", ""))
		"toast":
			_toast(str(cmd.get("text", "")))
		"fadeout":
			_fade(1.0, float(args[0]) if args.size() > 0 else 0.5)
		"fadein":
			_fade(0.0, float(args[0]) if args.size() > 0 else 0.5)
		"flash":
			_flash()
		"shake":
			_shake()
		"hideui":
			ui_hidden = true
			_refresh_ui_visibility()
		"showui":
			ui_hidden = false
			_refresh_ui_visibility()
		"ending":
			_do_ending(str(cmd.get("text", "")))
			return true
	return false


func _do_text(cmd: Dictionary) -> void:
	var cid := str(cmd.get("who", ""))
	var expr := str(cmd.get("expr", ""))
	var text := str(cmd.get("text", ""))
	if cid != "" and expr != "" and shown.has(cid):
		_set_expr(cid, expr)
	var disp := ""
	var col := Color(1, 1, 1)
	if cid != "":
		disp = Game.char_name(cid)
		col = Game.char_color(cid)
	name_visible_intent = cid != ""
	name_label.text = disp
	name_label.add_theme_color_override("font_color", col)
	text_label.text = text
	type_total = maxi(text_label.get_parsed_text().length(), 1)
	text_label.visible_characters = 0
	type_chars = 0.0
	typing = true
	auto_timer = 0.0
	waiting = "click"
	# 读档会重跑当前这句：它已经在回想里了，别再记一遍
	var last: Variant = backlog[-1] if backlog.size() > 0 else null
	var dup := false
	if _replaying and typeof(last) == TYPE_DICTIONARY:
		var ld: Dictionary = last
		dup = str(ld.get("text", "")) == text and str(ld.get("name", "")) == disp
	if not dup:
		backlog.append({"name": disp, "color": col.to_html(false), "text": text})
		if backlog.size() > 300:
			backlog.pop_front()
	_replaying = false
	_update_focus(cid)
	_refresh_ui_visibility()


func _finish_typing() -> void:
	typing = false
	text_label.visible_characters = -1


func _disable_choice_buttons() -> void:
	# 立刻禁用旧按钮：它们要等这一帧结束才真正释放，期间仍可能被点到
	for grid in choice_box.get_children():
		for b in grid.get_children():
			if b is Button:
				b.disabled = true


func _do_choice(cmd: Dictionary) -> void:
	waiting = "choice"
	skip_mode = false
	_refresh_mode_buttons()
	_disable_choice_buttons()
	for child in choice_box.get_children():
		choice_box.remove_child(child)
		child.queue_free()
	var opts: Array = cmd.get("options", [])
	var visible_opts: Array = []
	for o in opts:
		var cond := str(o.get("cond", ""))
		if cond == "" or Game.eval_cond(cond):
			visible_opts.append(o)
	if visible_opts.is_empty():
		for o in opts:
			if str(o.get("cond", "")) == "":
				visible_opts.append(o)
				break
	if visible_opts.is_empty() and opts.size() > 0:
		visible_opts.append(opts[0])
	# @choice 后面带的问题文本：显示在对话框里，名字牌收起，给选项让出位置
	var question := str(cmd.get("text", ""))
	if question != "":
		name_visible_intent = false
		text_label.text = question
		text_label.visible_characters = -1
		typing = false
		# 读档会重跑这条指令，问题已经在回想里了就别再记一遍
		var last: Variant = backlog[-1] if backlog.size() > 0 else null
		var dup := false
		if _replaying and typeof(last) == TYPE_DICTIONARY:
			var ld: Dictionary = last
			dup = str(ld.get("text", "")) == question
		if not dup:
			backlog.append({"name": "", "color": "#ffffff", "text": question})
			if backlog.size() > 300:
				backlog.pop_front()
		_update_focus("")
	_replaying = false
	var two_col := visible_opts.size() >= 6
	var grid := GridContainer.new()
	grid.columns = 2 if two_col else 1
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 16)
	choice_box.add_child(grid)
	# 选项多了就压扁按钮：选项区夹在 HUD 按钮和名字牌之间，不能越界；
	# 按九成高度算，上下各留一点空隙，别贴着 HUD
	var rows := int(ceil(float(visible_opts.size()) / float(grid.columns)))
	var max_h := 58.0 if two_col else 64.0
	var btn_h := clampf((choice_box.size.y * 0.9 - 16.0 * (rows - 1)) / float(rows), 44.0, max_h)
	for o in visible_opts:
		var b := Game.make_button(str(o.get("text", "")), 21 if two_col else 26)
		b.custom_minimum_size = Vector2(371, btn_h) if two_col else Vector2(760, btn_h)
		if two_col:
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(_on_choice.bind(o))
		grid.add_child(b)
	choice_box.visible = true
	_refresh_ui_visibility()
	_autosave()


func _on_choice(o: Dictionary) -> void:
	if waiting != "choice":
		return
	_disable_choice_buttons()
	choice_box.visible = false
	for child in choice_box.get_children():
		choice_box.remove_child(child)
		child.queue_free()
	waiting = ""
	for e in o.get("effects", []):
		Game.apply_effect(str(e))
	var target := str(o.get("target", ""))
	if target != "":
		if not _do_jump(target):
			_script_error("跳转目标不存在：" + target)
			return
	else:
		pc += 1
	_run()


func _do_clue(id: String) -> void:
	if id == "":
		return
	if not Game.clue_table.has(id):
		push_error("线索未登记: " + id)
		_toast("线索未登记：" + id)
		return
	if Game.add_clue(id):
		_play_se("clue")
		_toast("获得线索：" + Game.clue_name(id))
	else:
		_toast("线索已在簿中：" + Game.clue_name(id))


func _do_present(cmd: Dictionary) -> void:
	_present_options = cmd.get("options", [])
	waiting = "present"
	_replaying = false
	auto_mode = false
	skip_mode = false
	_refresh_mode_buttons()
	present_screen.open(str(cmd.get("text", "")))
	_refresh_ui_visibility()
	_autosave()


func _on_present_chosen(clue_id: String) -> void:
	if waiting != "present":
		return
	var chosen: Dictionary = {}
	if clue_id != "*":
		for o in _present_options:
			if str(o.get("text", "")) == clue_id:
				chosen = o
				break
	if chosen.is_empty():
		for o in _present_options:
			if str(o.get("text", "")) == "*":
				chosen = o
				break
	if chosen.is_empty():
		# 剧本没写兜底分支：不扣分，让玩家重选
		_toast("似乎不对……再想想")
		return
	present_screen.visible = false
	_present_options = []
	waiting = ""
	for e in chosen.get("effects", []):
		Game.apply_effect(str(e))
	var target := str(chosen.get("target", ""))
	if target != "":
		if not _do_jump(target):
			_script_error("跳转目标不存在：" + target)
			return
	else:
		pc += 1
	_run()


func _do_jump(target: String) -> bool:
	if target == "":
		return false
	var file := script_file
	var label := target
	if target.contains("#"):
		var parts := target.split("#")
		file = parts[0]
		label = parts[1] if parts.size() > 1 else ""
	if file != script_file:
		if not _load_script(file):
			return false
	if not labels.has(label):
		return false
	pc = int(labels[label])
	return true


func _kill_tween(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()


func _show_chapter(text: String) -> void:
	chapter_text = text
	chapter_title_label.text = text
	chapter_box.visible = true
	chapter_box.modulate.a = 0.0
	# 卡片期间清掉上一句台词，避免旧文字从半透明的卡片下面透出来
	text_label.text = ""
	name_visible_intent = false
	typing = false
	_kill_tween(_chapter_tween)
	_chapter_tween = create_tween()
	_chapter_tween.tween_property(chapter_box, "modulate:a", 1.0, 0.5)
	_chapter_tween.tween_interval(1.3)
	_chapter_tween.tween_property(chapter_box, "modulate:a", 0.0, 0.5)
	_chapter_tween.tween_callback(func(): chapter_box.visible = false)
	waiting = "wait"
	wait_left = 2.4
	_refresh_ui_visibility()
	_autosave()


func _do_ending(text: String) -> void:
	var t := text.strip_edges()
	var id := t
	var title := ""
	var sp := t.find(" ")
	if sp != -1:
		id = t.substr(0, sp)
		title = t.substr(sp + 1).strip_edges()
	if id != "none" and id != "":
		Game.unlocked_endings[id] = true
		Game.save_persistent()
	_kill_tween(_chapter_tween)
	chapter_box.visible = false
	ending_sub_label.text = "— 结局 —"
	ending_title_label.text = title
	ending_box.visible = true
	ending_box.modulate.a = 0.0
	_kill_tween(_ending_tween)
	_ending_tween = create_tween()
	_ending_tween.tween_property(ending_box, "modulate:a", 1.0, 0.8)
	waiting = "ending"
	typing = false
	_refresh_ui_visibility()


# =====================================================================
#  画面
# =====================================================================

func _set_bg(name: String, t: float = 0.6) -> void:
	var tex := Game.find_texture(BG_DIR, name)
	if tex == null:
		return
	current_bg = name
	_kill_tween(_bg_tween)
	# 旧背景挪到后层，新背景在前层淡入，形成真正的交叉淡入而不是从黑屏淡入
	if bg_front.texture != null and t > 0.01:
		bg_back.texture = bg_front.texture
		bg_back.modulate.a = 1.0
	bg_front.texture = tex
	bg_front.modulate.a = 0.0
	_bg_tween = create_tween()
	_bg_tween.tween_property(bg_front, "modulate:a", 1.0, maxf(t, 0.01))


func _set_cg(name: String, t: float = 0.6) -> void:
	var tex := Game.find_texture(CG_DIR, name)
	if tex == null:
		return
	current_cg = name
	Game.unlocked_cgs[name] = true
	Game.save_persistent()
	cg_rect.texture = tex
	cg_rect.modulate.a = 0.0
	cg_rect.visible = true
	_kill_tween(_cg_tween)
	_cg_tween = create_tween()
	_cg_tween.tween_property(cg_rect, "modulate:a", 1.0, maxf(t, 0.01))


func _hide_cg(t: float = 0.3) -> void:
	if not cg_rect.visible:
		current_cg = ""
		return
	current_cg = ""
	_kill_tween(_cg_tween)
	_cg_tween = create_tween()
	_cg_tween.tween_property(cg_rect, "modulate:a", 0.0, maxf(t, 0.01))
	_cg_tween.tween_callback(func(): cg_rect.visible = false)


func _char_tex(cid: String, expr: String) -> Texture2D:
	var dir := CH_DIR + cid + "/"
	var tex := Game.find_texture(dir, expr)
	if tex == null and expr != "normal":
		tex = Game.find_texture(dir, "normal")
	return tex


func _char_pos(pos: String) -> Vector2:
	var x: float = POS_X.get(pos, 0.5)
	# 整体下移一点：立绘的头顶正好压在 HUD 按钮上，往下让出按钮那一行
	return Vector2(1280.0 * x - 270.0, 50.0)


func _show_char(cid: String, expr: String, pos: String, t: float) -> void:
	if cid == "":
		return
	var tex := _char_tex(cid, expr)
	if tex == null:
		return
	if shown.has(cid):
		var rec: Dictionary = shown[cid]
		var node: TextureRect = rec["node"]
		if str(rec["expr"]) != expr:
			node.texture = tex
			rec["expr"] = expr
		rec["pos"] = pos
		# 上一次换位的补间还没跑完就再换位：先停掉，否则两条补间抢同一个属性，
		# 结束时停在哪条补间上全看谁先跑完
		_kill_tween(rec.get("tw", null))
		var tw2 := create_tween()
		tw2.tween_property(node, "position", _char_pos(pos), maxf(t, 0.01))
		rec["tw"] = tw2
	else:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.size = Vector2(540, 720)
		r.position = _char_pos(pos)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.modulate.a = 0.0
		char_layer.add_child(r)
		shown[cid] = {"expr": expr, "pos": pos, "node": r}
		var tw := create_tween()
		tw.tween_property(r, "modulate:a", 1.0, maxf(t, 0.01))
	_update_focus("")


func _hide_char(cid: String, t: float) -> void:
	if not shown.has(cid):
		return
	var rec: Dictionary = shown[cid]
	var node: TextureRect = rec["node"]
	_kill_tween(rec.get("tw", null))
	shown.erase(cid)
	# 记下来：淡出期间它还挂在图层上。清场（读档/回标题）时要连补间一起停掉并清掉，
	# 否则旧立绘会在新场景上留一段残影
	_prune_fading()
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", 0.0, maxf(t, 0.01))
	tw.tween_callback(node.queue_free)
	_fading.append({"node": node, "tw": tw})


func _prune_fading() -> void:
	for i in range(_fading.size() - 1, -1, -1):
		var item: Variant = _fading[i]
		if typeof(item) != TYPE_DICTIONARY:
			_fading.remove_at(i)
			continue
		var d: Dictionary = item
		if not is_instance_valid(d.get("node", null)):
			_fading.remove_at(i)


func _hide_all(t: float) -> void:
	for cid in shown.keys():
		_hide_char(cid, t)


func _set_expr(cid: String, expr: String) -> void:
	if not shown.has(cid):
		return
	var rec: Dictionary = shown[cid]
	var tex := _char_tex(cid, expr)
	if tex == null:
		return
	var node: TextureRect = rec["node"]
	node.texture = tex
	rec["expr"] = expr


func _move_char(cid: String, pos: String, t: float) -> void:
	if not shown.has(cid):
		return
	var rec: Dictionary = shown[cid]
	rec["pos"] = pos
	var node: TextureRect = rec["node"]
	_kill_tween(rec.get("tw", null))
	var tw := create_tween()
	tw.tween_property(node, "position", _char_pos(pos), maxf(t, 0.01))
	rec["tw"] = tw


func _update_focus(speaker: String) -> void:
	for cid in shown.keys():
		var rec: Dictionary = shown[cid]
		var node: TextureRect = rec["node"]
		var target := Color(1, 1, 1)
		if speaker != "" and cid != speaker and shown.size() > 1:
			target = DIM
		var tw := create_tween()
		tw.tween_property(node, "self_modulate", target, 0.15)


func _fade(to_alpha: float, t: float) -> void:
	# 先停掉上一条淡入淡出：两条补间同时写同一个属性时，短的那条结束后会被长的那条覆盖成黑屏
	_kill_tween(_fade_tween)
	_fade_tween = create_tween()
	_fade_tween.tween_property(fade_rect, "color:a", to_alpha, maxf(t, 0.01))


func _flash() -> void:
	flash_rect.color.a = 1.0
	_kill_tween(_flash_tween)
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_rect, "color:a", 0.0, 0.6)


func _shake() -> void:
	_kill_tween(_shake_tween)
	world.position = Vector2.ZERO
	var base := Vector2.ZERO
	_shake_tween = create_tween()
	for i in range(6):
		var off := Vector2(randf_range(-14, 14), randf_range(-10, 10))
		_shake_tween.tween_property(world, "position", base + off, 0.04)
	_shake_tween.tween_property(world, "position", base, 0.05)


func _clear_stage() -> void:
	for cid in shown.keys():
		var node: TextureRect = shown[cid]["node"]
		# 先摘出去再释放：同一帧里读档会立刻重摆立绘，旧节点不能还留在图层里
		char_layer.remove_child(node)
		node.queue_free()
	shown.clear()
	# 淡出到一半的立绘也要清掉：先停补间（它的收尾回调会再释放一次节点），再摘出去
	_prune_fading()
	for item in _fading:
		var fd: Dictionary = item
		_kill_tween(fd.get("tw", null))
		var fn: TextureRect = fd["node"]
		if fn.get_parent() == char_layer:
			char_layer.remove_child(fn)
		fn.queue_free()
	_fading.clear()
	_kill_tween(_bg_tween)
	_kill_tween(_cg_tween)
	_kill_tween(_fade_tween)
	_kill_tween(_flash_tween)
	_kill_tween(_shake_tween)
	_kill_tween(_chapter_tween)
	_kill_tween(_ending_tween)
	world.position = Vector2.ZERO
	bg_front.modulate.a = 0.0
	bg_back.modulate.a = 1.0
	bg_back.texture = null
	bg_front.texture = null
	cg_rect.visible = false
	current_cg = ""
	current_bg = ""
	fade_rect.color.a = 0.0
	flash_rect.color.a = 0.0
	ending_box.visible = false
	chapter_box.visible = false
	_disable_choice_buttons()
	for child in choice_box.get_children():
		choice_box.remove_child(child)
		child.queue_free()
	choice_box.visible = false
	text_label.text = ""
	name_panel.visible = false
	name_visible_intent = false
	ui_hidden = false
	typing = false
	waiting = ""
	if present_screen != null:
		present_screen.visible = false
	_present_options = []
	_stop_amb()


func _refresh_ui_visibility() -> void:
	# 菜单打开时收起对话框、HUD、选项和点击层，避免与菜单文字重叠、也避免误触
	var menu := screen_open != null
	var show_ui := in_game and not ui_hidden and waiting != "ending" and not menu
	dialog_panel.visible = show_ui
	name_panel.visible = show_ui and name_visible_intent
	hud.visible = show_ui
	next_label.visible = show_ui and waiting == "click" and not typing
	click_catcher.visible = not menu
	# 指证期间自动/快进没有意义（键盘快捷键同样不响应），按钮置灰，
	# 免得看着能点却没反应
	var presenting := waiting == "present"
	btn_auto.disabled = presenting
	btn_skip.disabled = presenting
	if menu:
		choice_box.visible = false


func _refresh_mode_buttons() -> void:
	btn_auto.modulate = Color(1, 1, 0.6) if auto_mode else Color(1, 1, 1)
	btn_skip.modulate = Color(1, 1, 0.6) if skip_mode else Color(1, 1, 1)


# =====================================================================
#  音频
# =====================================================================

func _play_bgm(name: String) -> void:
	if name == "":
		return
	if current_bgm == name and bgm_player.playing:
		return
	var s := Game.find_audio(BGM_DIR, name)
	if s == null:
		return
	if s is AudioStreamMP3:
		s.loop = true
	elif s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	current_bgm = name
	bgm_player.stream = s
	bgm_player.play()


func _play_se(name: String) -> void:
	if name == "":
		return
	var s := Game.find_audio(SE_DIR, name)
	if s == null:
		return
	se_player.stream = s
	se_player.play()


func _play_amb(name: String) -> void:
	# 环境音（雨声、风声）循环播放，音量跟随音效设置
	if name == "":
		return
	if current_amb == name and amb_player.playing:
		return
	var s := Game.find_audio(SE_DIR, name)
	if s == null:
		return
	if s is AudioStreamMP3:
		s.loop = true
	elif s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	current_amb = name
	amb_player.stream = s
	amb_player.play()


func _stop_amb() -> void:
	current_amb = ""
	if amb_player != null:
		amb_player.stop()
		amb_player.stream = null


func _apply_volumes() -> void:
	bgm_player.volume_db = linear_to_db(clampf(Game.setting_float("bgm_volume", 0.6), 0.0001, 1.0))
	se_player.volume_db = linear_to_db(clampf(Game.setting_float("se_volume", 0.8), 0.0001, 1.0))
	amb_player.volume_db = linear_to_db(clampf(Game.setting_float("se_volume", 0.8) * 0.7, 0.0001, 1.0))
	if Game.setting_bool("fullscreen", false):
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


# =====================================================================
#  输入
# =====================================================================

func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if screen_open == null:
					_advance()
			KEY_ESCAPE:
				if screen_open != null:
					_close_screen()
				elif in_game:
					_open_settings()
			KEY_A:
				if in_game and screen_open == null and waiting != "present":
					_on_auto_pressed()
			KEY_S:
				if in_game and screen_open == null and waiting != "present":
					_on_skip_pressed()
			KEY_L:
				if in_game and screen_open == null:
					_on_backlog_pressed()
			KEY_C:
				if in_game and screen_open == null:
					_on_clues_pressed()


func _advance() -> void:
	if not in_game or screen_open != null:
		return
	if waiting == "choice" or waiting == "wait" or waiting == "present":
		return
	if waiting == "ending":
		ending_box.visible = false
		waiting = ""
		show_title()
		return
	if typing:
		_finish_typing()
		_refresh_ui_visibility()
		return
	if waiting == "click":
		waiting = ""
		pc += 1
		_run()


func _process(delta: float) -> void:
	# _run 是同步执行的，正常情况下不会跨帧持有 busy；若上一轮被异常打断，这里解除占用避免界面卡死
	if busy:
		busy = false
		_watchdog_hits += 1
		if waiting == "":
			# 连续多次被异常打断说明剧本或存档有问题，重试只会刷屏，直接收尾
			if _watchdog_hits > 3:
				_script_error("剧本执行异常，已中止")
			else:
				_run()
			return

	if typing:
		var speed := maxf(Game.setting_float("text_speed", 55.0), 1.0)
		if skip_mode:
			speed = 6000.0
		type_chars += speed * delta
		var n := int(type_chars)
		if n >= type_total:
			_finish_typing()
		else:
			text_label.visible_characters = n
		_refresh_ui_visibility()

	if waiting == "wait" and screen_open == null:
		# 快进时等待也要加速，否则章节标题与 @wait 会把快进拖成慢进
		wait_left -= delta * (20.0 if skip_mode else 1.0)
		if wait_left <= 0.0:
			waiting = ""
			_run()

	if waiting == "click" and not typing and screen_open == null:
		if skip_mode:
			_advance()
		elif auto_mode:
			auto_timer += delta
			if auto_timer >= Game.setting_float("auto_delay", 1.4):
				_advance()

	blink += delta
	if next_label != null and next_label.visible:
		next_label.modulate.a = 0.35 + 0.65 * absf(sin(blink * 3.2))

	# 提示条跟着上下文换位置：菜单打开时顶部中间是空的（标题在左、返回在右），
	# 游戏里对话框正上方是空的。固定一个位置的话，菜单打开时它会压在菜单文字上
	toast_label.position.y = 20.0 if screen_open != null else 430.0

	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			_kill_tween(_toast_tween)
			_toast_tween = create_tween()
			_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)


func _toast(msg: String) -> void:
	toast_label.text = msg
	toast_label.modulate.a = 1.0
	toast_time = 1.8
	_kill_tween(_toast_tween)
	_toast_tween = null


# =====================================================================
#  HUD 按钮
# =====================================================================

func _on_auto_pressed() -> void:
	auto_mode = not auto_mode
	if auto_mode:
		skip_mode = false
	auto_timer = 0.0
	_refresh_mode_buttons()


func _on_skip_pressed() -> void:
	skip_mode = not skip_mode
	if skip_mode:
		auto_mode = false
	_refresh_mode_buttons()


func _on_save_pressed() -> void:
	_open_saveload("save")


func _on_load_pressed() -> void:
	_open_saveload("load")


func _on_backlog_pressed() -> void:
	_open_screen(backlog_screen)
	backlog_screen.refresh(backlog)


func _on_clues_pressed() -> void:
	clue_screen.refresh()
	_open_screen(clue_screen)


func _on_settings_pressed() -> void:
	_open_settings()


func _on_title_pressed() -> void:
	_autosave()
	show_title()


func _open_settings() -> void:
	settings_screen.refresh()
	_open_screen(settings_screen)


func _open_gallery() -> void:
	gallery_screen.refresh()
	_open_screen(gallery_screen)


func _open_saveload(mode: String) -> void:
	if mode == "save" and not in_game:
		return
	if mode == "save":
		# 先把当前画面抓下来当缩略图，否则存档界面盖在上面，缩略图会变成菜单
		var shot := _grab_screen()
		_pending_thumb = shot if (shot != null and not shot.is_empty()) else null
	saveload_screen.open(mode)
	_open_screen(saveload_screen)


func _grab_screen() -> Image:
	# 无头模式（工具脚本、CI）下渲染器没有画面，抓图会报引擎错误，直接跳过
	if DisplayServer.get_name() == "headless":
		return null
	return get_viewport().get_texture().get_image()


func _open_screen(s: Control) -> void:
	screen_open = s
	s.visible = true
	auto_mode = false
	skip_mode = false
	_refresh_mode_buttons()
	_refresh_ui_visibility()
	get_viewport().gui_release_focus()


func _close_screen() -> void:
	if screen_open != null:
		screen_open.visible = false
		screen_open = null
	_refresh_ui_visibility()
	if in_game and waiting == "choice":
		choice_box.visible = true
	get_viewport().gui_release_focus()


# =====================================================================
#  存档 / 读档
# =====================================================================

func _collect_state() -> Dictionary:
	var chars := {}
	for cid in shown.keys():
		chars[cid] = {"expr": shown[cid]["expr"], "pos": shown[cid]["pos"]}
	var last := ""
	if backlog.size() > 0 and typeof(backlog[-1]) == TYPE_DICTIONARY:
		var e: Dictionary = backlog[-1]
		last = (str(e.get("name", "")) + "：" if str(e.get("name", "")) != "" else "") + str(e.get("text", ""))
	return {
		"version": 2,
		"file": script_file,
		"pc": pc,
		"vars": Game.vars.duplicate(true),
		"clues": Game.clues.duplicate(),
		"bg": current_bg,
		"bgm": current_bgm,
		"cg": current_cg,
		"amb": current_amb,
		"chars": chars,
		"chapter": chapter_text,
		"backlog": backlog.duplicate(true),
		"time": Time.get_datetime_string_from_system(false, true),
		"summary": last.left(46),
	}


func _save_to_slot(slot: String) -> void:
	var ok := Game.save_slot(slot, _collect_state())
	var img: Image = _pending_thumb
	if img == null or img.is_empty():
		img = _grab_screen()
	if img != null and not img.is_empty():
		img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
		img.save_png(Game.thumb_path(slot))
	_toast("已存档" if ok else "存档失败")


func _autosave() -> void:
	if in_game:
		Game.save_slot("auto", _collect_state())


func _on_slot_chosen(slot: String, mode: String) -> void:
	if mode == "save":
		_save_to_slot(slot)
		saveload_screen.refresh()
	else:
		_load_from_slot(slot)


func _load_from_slot(slot: String) -> void:
	var d := Game.load_slot(slot)
	if d.is_empty():
		_toast("存档为空")
		return
	# 先确认剧本能读出来，再切状态：否则会停在没有对话框的空场景里
	var file := str(d.get("file", "c00"))
	if not _load_script(file):
		return
	_close_screen()
	title_screen.visible = false
	ui_root.visible = true
	in_game = true
	_clear_stage()
	var v: Variant = d.get("vars", {})
	Game.vars = (v as Dictionary).duplicate(true) if typeof(v) == TYPE_DICTIONARY else {}
	var cl: Variant = d.get("clues", [])
	Game.set_clues(cl if typeof(cl) == TYPE_ARRAY else [])
	var bl: Variant = d.get("backlog", [])
	backlog = bl if typeof(bl) == TYPE_ARRAY else []
	chapter_text = str(d.get("chapter", ""))
	# 存档被手改坏时 pc 可能不是数字：int() 遇到字典/数组会直接报错并中断读档，
	# 画面会停在半截状态里，所以这里先判类型
	var pc_raw: Variant = d.get("pc", 0)
	var pc_val := 0
	if typeof(pc_raw) == TYPE_INT or typeof(pc_raw) == TYPE_FLOAT:
		pc_val = int(pc_raw)
	pc = clampi(pc_val, 0, cmds.size())
	current_bg = str(d.get("bg", ""))
	current_cg = str(d.get("cg", ""))
	# BGM 与环境音不能让 current_* 先变成存档里的名字再播：_play_bgm/_play_amb 靠
	# 「名字相同且正在播」判断要不要换曲，先改名字会让它误以为已经在放这一首，
	# 结果继续播上一场景的曲子。名字交给播放函数自己去更新
	var want_bgm := str(d.get("bgm", ""))
	var want_amb := str(d.get("amb", ""))
	var bg_tex := Game.find_texture(BG_DIR, current_bg)
	if bg_tex != null:
		bg_front.texture = bg_tex
		bg_front.modulate.a = 1.0
	var cg_tex := Game.find_texture(CG_DIR, current_cg)
	if cg_tex != null:
		cg_rect.texture = cg_tex
		cg_rect.modulate.a = 1.0
		cg_rect.visible = true
	var chars: Variant = d.get("chars", {})
	if typeof(chars) == TYPE_DICTIONARY:
		for cid in chars.keys():
			var rec: Variant = chars[cid]
			if typeof(rec) != TYPE_DICTIONARY:
				continue
			var key := str(cid)
			_show_char(key, str(rec.get("expr", "normal")), str(rec.get("pos", "center")), 0.01)
			if shown.has(key):
				shown[key]["node"].modulate.a = 1.0
	if want_bgm == "":
		bgm_player.stop()
		current_bgm = ""
	else:
		_play_bgm(want_bgm)
	if want_amb == "":
		_stop_amb()
	else:
		_play_amb(want_amb)
	waiting = ""
	typing = false
	auto_timer = 0.0
	# 读档点不一定是台词：先把对话框和 HUD 亮出来，别等下一句台词才恢复
	_refresh_ui_visibility()
	# 存档时正停在的那条指令会被重跑一次：台词/选项提问已经在回想里，别重复记
	var cur: Dictionary = cmds[pc] if pc < cmds.size() else {}
	var cc := str(cur.get("cmd", ""))
	_replaying = cc == "text" or cc == "choice" or cc == "present"
	_run()


# =====================================================================
#  自动化测试（VN_AUTOTEST=1 时运行，截图后退出）
# =====================================================================

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _grab_screen()
	if img != null:
		img.save_png(path)


func _autotest() -> void:
	var dir := OS.get_environment("VN_SHOT_DIR")
	if dir == "":
		dir = ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var steps := int(OS.get_environment("VN_AUTOTEST_STEPS"))
	if steps <= 0:
		steps = 30
	var start_file := OS.get_environment("VN_AUTOTEST_FILE")
	var interval := float(OS.get_environment("VN_AUTOTEST_INTERVAL"))
	if interval <= 0.0:
		interval = 0.25
	var shot_every := int(OS.get_environment("VN_AUTOTEST_SHOT_EVERY"))
	if shot_every <= 0:
		shot_every = 4
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/000_title.png")
	if OS.get_environment("VN_AUTOTEST_UI") != "":
		await _ui_smoke(dir)
		print("AUTOTEST_DONE")
		_quit_game()
		return
	if OS.get_environment("VN_AUTOTEST_GALLERY") != "":
		for e in Game.ending_table:
			Game.unlocked_endings[str(e.get("id", ""))] = true
		for c in Game.cg_table:
			Game.unlocked_cgs[str(c.get("id", ""))] = true
		_open_gallery()
		for t in range(3):
			gallery_screen.tabs.current_tab = t
			await get_tree().create_timer(0.5).timeout
			await _shot(dir + "/gallery_%d.png" % t)
		print("AUTOTEST_DONE")
		_quit_game()
		return
	var use_skip := OS.get_environment("VN_AUTOTEST_SKIP") != ""
	if start_file != "":
		Game.reset_vars()
		# 测试用：VN_AUTOTEST_VARS="asuka_love=9;route=asuka" 可预置变量
		var preset := OS.get_environment("VN_AUTOTEST_VARS")
		if preset != "":
			for kv in preset.split(";"):
				var pair := kv.split("=")
				if pair.size() == 2:
					var k := pair[0].strip_edges()
					var v := pair[1].strip_edges()
					if k != "":
						Game.vars[k] = float(v) if v.is_valid_float() else v
		backlog = []
		title_screen.visible = false
		ui_root.visible = true
		in_game = true
		if not _load_script(start_file):
			print("AUTOTEST_FAIL 剧本缺失: " + start_file)
			_quit_game()
			return
		pc = 0
		var start_label := OS.get_environment("VN_AUTOTEST_LABEL")
		if start_label != "" and labels.has(start_label):
			pc = int(labels[start_label])
		_run()
	else:
		start_new_game()
	for i in range(steps):
		await get_tree().create_timer(interval).timeout
		if use_skip:
			skip_mode = true
			_refresh_mode_buttons()
		if waiting == "choice":
			if OS.get_environment("VN_AUTOTEST_HOLD_CHOICE") != "":
				_finish_typing()
				_refresh_ui_visibility()
				await _shot(dir + "/choice.png")
				print("AUTOTEST_CHOICE file=%s pc=%d cmd=%s" % [
					script_file, pc, str(cmds[pc].get("cmd", ""))])
				break
			var opts: Array = cmds[pc].get("options", [])
			for o in opts:
				var cond := str(o.get("cond", ""))
				if cond == "" or Game.eval_cond(cond):
					_on_choice(o)
					break
		elif waiting == "present":
			if OS.get_environment("VN_AUTOTEST_HOLD_PRESENT") != "":
				_finish_typing()
				_refresh_ui_visibility()
				await _shot(dir + "/present.png")
				print("AUTOTEST_PRESENT file=%s pc=%d" % [script_file, pc])
				break
			# VN_AUTOTEST_PRESENT=ok|ng 控制指证时选对还是选错，默认选对
			var pmode := OS.get_environment("VN_AUTOTEST_PRESENT")
			if pmode == "":
				pmode = "ok"
			var pick := "*"
			if pmode == "ok":
				for o in cmds[pc].get("options", []):
					if str(o.get("text", "")) != "*":
						pick = str(o.get("text", ""))
						break
			_on_present_chosen(pick)
		elif waiting == "ending":
			break
		else:
			_advance()
		if i % shot_every == 0:
			_finish_typing()
			_refresh_ui_visibility()
			await _shot(dir + "/%03d.png" % (i + 1))
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/999_final.png")
	print("AUTOTEST_DONE file=%s pc=%d waiting=%s endings=%d" % [
		script_file, pc, waiting, Game.unlocked_endings.size()])
	_quit_game()


func _ui_smoke(dir: String) -> void:
	# 界面冒烟测试：选项 → 回想 → 存档 → 设置 → 图鉴 → 读档
	start_new_game()
	var reached_choice := false
	for i in range(2500):
		await get_tree().create_timer(0.02).timeout
		skip_mode = true
		_refresh_mode_buttons()
		if waiting == "choice":
			reached_choice = true
			break
		if waiting == "present":
			var pick := "*"
			for o in cmds[pc].get("options", []):
				if str(o.get("text", "")) != "*":
					pick = str(o.get("text", ""))
					break
			_on_present_chosen(pick)
			continue
		if waiting == "ending":
			break
		_advance()
	skip_mode = false
	_refresh_mode_buttons()
	_finish_typing()
	_refresh_ui_visibility()
	await _shot(dir + "/ui_00_before.png")
	print("UI_SMOKE choice=%s file=%s pc=%d waiting=%s" % [
		str(reached_choice), script_file, pc, waiting])
	if reached_choice:
		# 选项显示时打开菜单再关闭，选项必须原样恢复
		_on_backlog_pressed()
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/ui_00_menu_over_choice.png")
		_close_screen()
		await get_tree().create_timer(0.2).timeout
		var enabled := 0
		for c in choice_box.find_children("*", "Button", true, false):
			if not (c as Button).disabled:
				enabled += 1
		print("UI_SMOKE 选项恢复 visible=%s enabled=%d" % [str(choice_box.visible), enabled])
		await _shot(dir + "/ui_00_choice_restored.png")
		var opts: Array = cmds[pc].get("options", [])
		for o in opts:
			if str(o.get("cond", "")) == "" or Game.eval_cond(str(o.get("cond", ""))):
				_on_choice(o)
				break
		await get_tree().create_timer(0.3).timeout
	_finish_typing()
	_refresh_ui_visibility()
	await _shot(dir + "/ui_01_game.png")
	var saved_file := script_file
	var saved_pc := pc
	_open_saveload("save")
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/ui_02_save.png")
	_on_slot_chosen("1", "save")
	await get_tree().create_timer(0.3).timeout
	_close_screen()
	_on_backlog_pressed()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/ui_03_backlog.png")
	_close_screen()
	_open_settings()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/ui_04_settings.png")
	_close_screen()
	_open_gallery()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/ui_05_gallery.png")
	_close_screen()
	_on_clues_pressed()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/ui_05b_clues.png")
	_close_screen()
	_on_slot_chosen("1", "load")
	await get_tree().create_timer(0.4).timeout
	_finish_typing()
	_refresh_ui_visibility()
	await _shot(dir + "/ui_06_loaded.png")
	# 自动播放：打开后应能自行推进
	var before_pc := pc
	auto_mode = true
	_refresh_mode_buttons()
	await get_tree().create_timer(4.0).timeout
	auto_mode = false
	_refresh_mode_buttons()
	print("UI_SMOKE 自动播放 pc %d -> %d" % [before_pc, pc])
	print("UI_SMOKE saved=%s#%d loaded=%s#%d waiting=%s" % [
		saved_file, saved_pc, script_file, pc, waiting])
