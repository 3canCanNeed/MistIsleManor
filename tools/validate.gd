extends SceneTree
## 剧本校验工具
## 用法：Godot --headless --path <工程> --script res://tools/validate.gd
## 检查：剧本可解析、跳转目标、角色 id、背景/立绘/CG/音频文件、结局与 CG 登记、
##       标签重复、站位名、数值参数、条件与效果里的变量名、文本里的方括号、
##       @if/@else/@endif 配对、@hideui/@showui 配对、文件收尾、
##       线索登记与指证（@clue / @present）、环境音文件

const Parser := preload("res://scripts/script_parser.gd")
const SCRIPT_DIR := "res://data/script/"
const BG_DIR := "res://art/bg/"
const CG_DIR := "res://art/cg/"
const CH_DIR := "res://art/ch/"
const BGM_DIR := "res://audio/bgm/"
const SE_DIR := "res://audio/se/"
const POS := ["farleft", "left", "center", "right", "farright"]
const CAST_IDS := ["linxia", "zhiwei", "zhou", "xu", "qin", "tang"]
## 主角是玩家视角，不登场立绘
const POV_IDS := ["me"]
const BASE_VARS := ["linxia_trust", "solve", "miss", "clues_count", "route", "endings_count"]
const NUM_ARG := {
	"wait": 0, "bg": 1, "cg": 1, "show": 3, "hide": 1, "hideall": 0, "move": 2,
	"fadein": 0, "fadeout": 0,
}


func _init() -> void:
	var errors: Array = []
	var warns: Array = []
	var chars: Dictionary = {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters.json"))
	if typeof(raw) == TYPE_DICTIONARY:
		chars = raw
	var endings: Dictionary = {}
	var e_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
	if typeof(e_raw) == TYPE_ARRAY:
		for e in e_raw:
			if typeof(e) == TYPE_DICTIONARY:
				endings[str(e.get("id", ""))] = e
	var cgs: Dictionary = {}
	var c_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cgs.json"))
	if typeof(c_raw) == TYPE_ARRAY:
		for c in c_raw:
			if typeof(c) == TYPE_DICTIONARY:
				cgs[str(c.get("id", ""))] = true
	var clues: Dictionary = {}
	var cl_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/clues.json"))
	if typeof(cl_raw) == TYPE_DICTIONARY:
		clues = cl_raw
	for id in clues.keys():
		var info: Variant = clues[id]
		if typeof(info) != TYPE_DICTIONARY:
			errors.append("[clues.json] 线索格式错误: %s" % id)
			continue
		var d: Dictionary = info
		if str(d.get("name", "")) == "":
			errors.append("[clues.json] 线索缺少名称: %s" % id)
		if str(d.get("desc", "")) == "":
			errors.append("[clues.json] 线索缺少描述: %s" % id)
		if str(d.get("group", "")) == "":
			warns.append("[clues.json] 线索缺少分组: %s" % id)
	for id in endings.keys():
		if str((endings[id] as Dictionary).get("type", "")) == "":
			warns.append("[endings.json] 结局缺少类型: %s" % id)

	var names: Array = []
	for f in DirAccess.get_files_at(SCRIPT_DIR):
		if f.ends_with(".txt"):
			names.append(f.trim_suffix(".txt"))
	names.sort()

	var scripts: Dictionary = {}
	for n in names:
		var data: Dictionary = Parser.parse_file(SCRIPT_DIR + n + ".txt")
		if data.is_empty():
			errors.append("[%s] 无法解析或文件为空" % n)
			continue
		scripts[n] = data

	# ---- 原始文本扫描：标签重复、块配对 ----
	for n in names:
		var text := FileAccess.get_file_as_string(SCRIPT_DIR + n + ".txt")
		var seen_labels: Dictionary = {}
		var if_depth := 0
		var ui_depth := 0
		var line_no := 0
		for raw_line in text.split("\n"):
			line_no += 1
			var line := raw_line.strip_edges()
			if line.begins_with("@label"):
				var lb := line.substr(6).strip_edges()
				if seen_labels.has(lb):
					errors.append("[%s 行%d] 标签重复: %s" % [n, line_no, lb])
				seen_labels[lb] = true
			elif line.begins_with("@if"):
				if_depth += 1
			elif line.begins_with("@else"):
				if if_depth <= 0:
					errors.append("[%s 行%d] @else 没有对应的 @if" % [n, line_no])
			elif line.begins_with("@endif"):
				if_depth -= 1
				if if_depth < 0:
					errors.append("[%s 行%d] @endif 多余" % [n, line_no])
					if_depth = 0
			elif line.begins_with("@hideui"):
				ui_depth += 1
			elif line.begins_with("@showui"):
				ui_depth -= 1
				if ui_depth < 0:
					warns.append("[%s 行%d] @showui 多余" % [n, line_no])
					ui_depth = 0
		if if_depth > 0:
			errors.append("[%s] 有 %d 个 @if 缺少 @endif" % [n, if_depth])
		if ui_depth > 0:
			warns.append("[%s] 有 %d 个 @hideui 缺少 @showui" % [n, ui_depth])

	# ---- 变量名：初始变量 + 效果里出现过的变量 ----
	var known_vars: Dictionary = {}
	for k in BASE_VARS:
		known_vars[k] = true
	for n in scripts.keys():
		for cmd in scripts[n]["cmds"]:
			var c := str(cmd.get("cmd", ""))
			if c == "effect":
				for a in cmd.get("args", PackedStringArray()):
					var key := _op_key(str(a), ["+=", "-=", "=", "+", "-"])
					if key != "":
						known_vars[key] = true
			elif c == "choice" or c == "present":
				for o in cmd.get("options", []):
					for e in o.get("effects", []):
						var key2 := _op_key(str(e), ["+=", "-=", "=", "+", "-"])
						if key2 != "":
							known_vars[key2] = true

	# 全剧本里被 @show 过的角色：主角这类「从不登场」的角色不算问题
	var global_shown: Dictionary = {}
	for n in scripts.keys():
		for cmd0 in scripts[n]["cmds"]:
			if str(cmd0.get("cmd", "")) == "show":
				var a0: PackedStringArray = cmd0.get("args", PackedStringArray())
				if a0.size() > 0:
					global_shown[a0[0]] = true

	# 线索：剧本里能获得的、以及指证里用到的
	var obtained: Dictionary = {}
	var present_clues: Dictionary = {}

	var total_cmds := 0
	var total_text := 0
	var total_chars := 0
	var total_clues := 0
	var total_presents := 0
	for n in scripts.keys():
		var cmds: Array = scripts[n]["cmds"]
		total_cmds += cmds.size()
		# 本文件里被 @show 过的角色：说话却从没显示过，说明立绘不会出现
		var shown_ids: Dictionary = {}
		for cmd1 in cmds:
			if str(cmd1.get("cmd", "")) == "show":
				var a1: PackedStringArray = cmd1.get("args", PackedStringArray())
				if a1.size() > 0:
					shown_ids[a1[0]] = true
		for i in cmds.size():
			var cmd: Dictionary = cmds[i]
			var c := str(cmd.get("cmd", ""))
			var where := "[%s #%d %s]" % [n, i, c]
			var args: PackedStringArray = cmd.get("args", PackedStringArray())
			match c:
				"text":
					total_text += 1
					var body := str(cmd.get("text", ""))
					total_chars += body.length()
					var who := str(cmd.get("who", ""))
					if who != "" and not chars.has(who):
						errors.append("%s 未知角色 id: %s" % [where, who])
					var expr := str(cmd.get("expr", ""))
					if who != "" and expr != "" and not _tex_exists(CH_DIR + who + "/", expr):
						warns.append("%s 缺少立绘: %s/%s" % [where, who, expr])
					if body.contains("[") or body.contains("]"):
						warns.append("%s 台词含方括号，可能被当成 BBCode: %s" % [where, body.left(20)])
					if who != "" and not shown_ids.has(who) and global_shown.has(who) \
							and not POV_IDS.has(who) and DirAccess.dir_exists_absolute(CH_DIR + who):
						warns.append("%s 角色说话但本文件从未 @show，立绘不会出现: %s" % [where, who])
				"show", "hide", "expr", "move":
					if args.size() > 0:
						var cid := args[0]
						if not chars.has(cid):
							errors.append("%s 未知角色 id: %s" % [where, cid])
						elif (c == "show" or c == "expr") and args.size() > 1 \
								and not _tex_exists(CH_DIR + cid + "/", args[1]):
							warns.append("%s 缺少立绘: %s/%s" % [where, cid, args[1]])
					if c == "show" and args.size() > 2 and not POS.has(args[2]):
						errors.append("%s 未知站位: %s" % [where, args[2]])
					if c == "move" and args.size() > 1 and not POS.has(args[1]):
						errors.append("%s 未知站位: %s" % [where, args[1]])
				"bg":
					if args.size() > 0 and not _tex_exists(BG_DIR, args[0]):
						errors.append("%s 缺少背景: %s" % [where, args[0]])
				"cg":
					if args.size() > 0:
						if not _tex_exists(CG_DIR, args[0]):
							warns.append("%s 缺少 CG: %s" % [where, args[0]])
						if not cgs.has(args[0]):
							warns.append("%s CG 未登记到 cgs.json: %s" % [where, args[0]])
				"bgm":
					if args.size() > 0 and not _audio_exists(BGM_DIR, args[0]):
						errors.append("%s 缺少 BGM: %s" % [where, args[0]])
				"se":
					if args.size() > 0 and not _audio_exists(SE_DIR, args[0]):
						errors.append("%s 缺少音效: %s" % [where, args[0]])
				"amb":
					if args.size() > 0 and not _audio_exists(SE_DIR, args[0]):
						errors.append("%s 缺少环境音: %s" % [where, args[0]])
				"clue":
					total_clues += 1
					if args.is_empty():
						errors.append("%s @clue 缺少线索 id" % where)
					elif not clues.has(args[0]):
						errors.append("%s 线索未登记到 clues.json: %s" % [where, args[0]])
					else:
						obtained[args[0]] = true
				"present":
					total_presents += 1
					var popts: Array = cmd.get("options", [])
					if popts.is_empty():
						errors.append("%s 指证块为空" % where)
					var has_fallback := false
					for o in popts:
						var ot := str(o.get("text", ""))
						var pt := str(o.get("target", ""))
						if pt == "":
							errors.append("%s 指证选项缺少跳转目标: %s" % [where, ot])
						else:
							_check_target(n, pt, scripts, where, errors)
						if ot == "*":
							has_fallback = true
						elif not clues.has(ot):
							errors.append("%s 指证的线索未登记: %s" % [where, ot])
						else:
							present_clues[ot] = true
						for e in o.get("effects", []):
							var ek := _op_key(str(e), ["+=", "-=", "=", "+", "-"])
							if ek != "" and not known_vars.has(ek):
								warns.append("%s 效果写了未知变量: %s" % [where, ek])
					if not has_fallback:
						warns.append("%s 指证没有兜底分支（选错会无限重选）" % where)
				"ending":
					var t := str(cmd.get("text", "")).strip_edges()
					var id := t
					var sp := t.find(" ")
					if sp != -1:
						id = t.substr(0, sp)
					if id == "" or id == "none":
						errors.append("%s 结局缺少 id" % where)
					elif not endings.has(id):
						errors.append("%s 结局未登记到 endings.json: %s" % [where, id])
				"jump":
					if args.size() > 0:
						_check_target(n, args[0], scripts, where, errors)
					else:
						errors.append("%s @jump 缺少目标" % where)
				"choice":
					var opts: Array = cmd.get("options", [])
					if opts.is_empty():
						errors.append("%s 选项块为空" % where)
					for o in opts:
						var ot2 := str(o.get("target", ""))
						if ot2 != "":
							_check_target(n, ot2, scripts, where, errors)
						var otext := str(o.get("text", ""))
						if otext.contains("[") or otext.contains("]"):
							warns.append("%s 选项文本含方括号，可能被解析成条件: %s" % [where, otext.left(20)])
						var cond := str(o.get("cond", ""))
						if cond != "":
							var ck := _op_key(cond, ["==", "!=", ">=", "<=", ">", "<"])
							if ck != "" and not known_vars.has(ck):
								warns.append("%s 条件引用了未知变量: %s" % [where, ck])
						for e in o.get("effects", []):
							var ek2 := _op_key(str(e), ["+=", "-=", "=", "+", "-"])
							if ek2 != "" and not known_vars.has(ek2):
								warns.append("%s 效果写了未知变量: %s" % [where, ek2])
				"effect":
					for a in args:
						var k2 := _op_key(str(a), ["+=", "-=", "=", "+", "-"])
						if k2 == "":
							errors.append("%s 效果无法解析: %s" % [where, str(a)])
						elif not known_vars.has(k2):
							warns.append("%s 效果写了未知变量: %s" % [where, k2])
				"if":
					if str(cmd.get("false_to", -1)) == "-1":
						errors.append("%s @if 缺少对应的 @endif" % where)
					var cond2 := str(cmd.get("cond", ""))
					var ck2 := _op_key(cond2, ["==", "!=", ">=", "<=", ">", "<"])
					if ck2 != "" and not known_vars.has(ck2):
						warns.append("%s 条件引用了未知变量: %s" % [where, ck2])
			if NUM_ARG.has(c):
				var idx: int = NUM_ARG[c]
				if args.size() > idx and not args[idx].is_valid_float():
					errors.append("%s 数值参数无效: %s" % [where, args[idx]])
		if cmds.size() > 0:
			var last := str(cmds[cmds.size() - 1].get("cmd", ""))
			if last != "ending" and last != "jump":
				warns.append("[%s] 剧本结尾不是 @ending 或 @jump（会落到「未完待续」）" % n)

	# ---- 线索登记与使用 ----
	for id in clues.keys():
		if not obtained.has(id):
			warns.append("线索登记了但剧本里从未获得: %s" % id)
	for id in present_clues.keys():
		if not obtained.has(id):
			errors.append("指证用到的线索在剧本里无法获得: %s" % id)

	print("=== 剧本校验 ===")
	print("文件数: %d  指令总数: %d  台词/旁白: %d  文字量: %d 字" % [scripts.size(), total_cmds, total_text, total_chars])
	print("线索: 登记 %d 条，剧本中获得 %d 次  指证: %d 处" % [clues.size(), total_clues, total_presents])
	for e in errors:
		print("ERROR " + str(e))
	for w in warns:
		print("WARN  " + str(w))
	print("错误 %d 项，警告 %d 项" % [errors.size(), warns.size()])
	quit()


func _op_key(expr: String, ops: Array) -> String:
	var e := expr.strip_edges()
	for op in ops:
		var idx := e.find(op)
		if idx > 0:
			return e.substr(0, idx).strip_edges()
	return ""


func _check_target(cur_file: String, target: String, scripts: Dictionary, where: String, errors: Array) -> void:
	var file := cur_file
	var label := target
	if target.contains("#"):
		var parts := target.split("#")
		file = parts[0]
		label = parts[1] if parts.size() > 1 else ""
	if not scripts.has(file):
		errors.append("%s 跳转目标文件不存在: %s" % [where, target])
		return
	if not scripts[file]["labels"].has(label):
		errors.append("%s 跳转标签不存在: %s" % [where, target])


func _tex_exists(dir: String, base: String) -> bool:
	for ext in [".png", ".jpg", ".jpeg", ".webp"]:
		if FileAccess.file_exists(dir + base + ext):
			return true
	return false


func _audio_exists(dir: String, base: String) -> bool:
	for ext in [".ogg", ".mp3", ".wav"]:
		if FileAccess.file_exists(dir + base + ext):
			return true
	return false
