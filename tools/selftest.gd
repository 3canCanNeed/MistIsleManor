extends SceneTree
## 逻辑自检：条件判定、效果、选项与指证解析、线索系统、全剧本自动通关模拟
## 用法：Godot --headless --path <工程> --script res://tools/selftest.gd

const Parser := preload("res://scripts/script_parser.gd")
const GameScript := preload("res://scripts/game.gd")
const SCRIPT_DIR := "res://data/script/"
## 通关模拟的状态上限：超过说明剧本分支爆炸或存在死循环
const MAX_STATES := 300000

var fails := 0
var g: Node


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS  " + msg)
	else:
		fails += 1
		print("FAIL  " + msg)


func _init() -> void:
	g = GameScript.new()
	g._load_characters()
	g.reset_vars()

	print("=== 条件判定 ===")
	g.reset_vars()
	_check(g.eval_cond("route == linxia") == false, "空 route 不匹配 linxia")
	g.set_var("route", "solo")
	_check(g.eval_cond("route == linxia") == false, "route=solo 不匹配 linxia")
	_check(g.eval_cond("route == solo") == true, "route=solo 匹配 solo")
	g.set_var("route", "zhou")
	_check(g.eval_cond("route == zhou") == true, "route=zhou 匹配 zhou")
	_check(g.eval_cond("route != zhou") == false, "route=zhou 等于 zhou")

	print("=== 数值判定 ===")
	g.set_var("miss", 3.0)
	_check(g.eval_cond("miss >= 3") == true, "3.0 >= 3")
	g.set_var("miss", 2.0)
	_check(g.eval_cond("miss >= 3") == false, "2.0 >= 3 为假")
	g.set_var("solve", 6)
	_check(g.eval_cond("solve == 6") == true, "整数 6 == 6")
	_check(g.eval_cond("solve == 6.0") == true, "6 == 6.0")
	_check(g.eval_cond("solve > 5") == true, "6 > 5")

	print("=== 效果 ===")
	g.reset_vars()
	g.apply_effect("linxia_trust+2")
	g.apply_effect("linxia_trust+=1")
	g.apply_effect("route=xuzhiwei")
	_check(float(g.get_var("linxia_trust")) == 3.0, "信任累加 2+1=3")
	_check(str(g.get_var("route")) == "xuzhiwei", "route 赋值为 xuzhiwei")
	g.apply_effect("linxia_trust-1")
	_check(float(g.get_var("linxia_trust")) == 2.0, "信任减少")
	g.apply_effect("miss+=1")
	_check(float(g.get_var("miss")) == 1.0, "失误计数 +1")

	print("=== 选项解析 ===")
	var parsed: Dictionary = Parser.parse_text("@choice\n> A -> x {a+1}\n> B {b+2} [c >= 1]\n")
	var opts: Array = parsed["cmds"][0]["options"]
	_check(opts.size() == 2, "解析出两个选项")
	_check(opts[0]["text"] == "A" and opts[0]["target"] == "x" and opts[0]["effects"] == ["a+1"], "带跳转目标的选项")
	_check(opts[1]["text"] == "B" and opts[1]["target"] == "" and opts[1]["cond"] == "c >= 1"
		and opts[1]["effects"] == ["b+2"], "无跳转目标的选项（条件与效果从文本里剔除）")

	print("=== 指证解析 ===")
	var p2: Dictionary = Parser.parse_text("@present 你要出示什么？\n> thread -> ok {solve+=1}\n> * -> ng {miss+=1}\n")
	var pcmd: Dictionary = p2["cmds"][0]
	_check(str(pcmd.get("cmd", "")) == "present", "解析出指证指令")
	_check(str(pcmd.get("text", "")) == "你要出示什么？", "指证问题文本")
	var popts: Array = pcmd.get("options", [])
	_check(popts.size() == 2, "指证有两个分支")
	_check(str(popts[0]["text"]) == "thread" and str(popts[0]["target"]) == "ok"
		and popts[0]["effects"] == ["solve+=1"], "正确分支")
	_check(str(popts[1]["text"]) == "*" and str(popts[1]["target"]) == "ng"
		and popts[1]["effects"] == ["miss+=1"], "兜底分支")
	_check(p2["cmds"].size() == 1, "指证块不会吞掉后面的台词")

	print("=== 线索系统 ===")
	g.reset_vars()
	_check(g.add_clue("body") == true, "获得线索")
	_check(g.add_clue("body") == false, "重复获得不会重复登记")
	_check(g.has_clue("body"), "has_clue 命中")
	_check(int(g.get_var("clues_count")) == 1, "clues_count 同步为 1")
	_check(g.add_clue("no_such_clue") == false, "未登记的线索拿不到")
	g.set_clues(["thread", "body", "thread", "nope"])
	_check(g.clues.size() == 2 and str(g.clues[0]) == "thread", "读档恢复线索并去重")
	_check(int(g.get_var("clues_count")) == 2, "恢复后 clues_count 同步")
	var ordered: Array = g.clue_ids_ordered()
	_check(ordered.size() == g.clue_table.size(), "线索簿顺序覆盖全部线索（%d 条）" % ordered.size())

	print("=== 剧本与跳转目标 ===")
	var names: Array = []
	for f in DirAccess.get_files_at(SCRIPT_DIR):
		if f.ends_with(".txt"):
			names.append(f.trim_suffix(".txt"))
	names.sort()
	var scripts: Dictionary = {}
	for n in names:
		scripts[n] = Parser.parse_file(SCRIPT_DIR + n + ".txt")
	_check(scripts.has("c00"), "存在入口剧本 c00")
	var bad := 0
	var empty_choice := 0
	var empty_present := 0
	for n in scripts.keys():
		var cs: Array = scripts[n]["cmds"]
		for k in cs.size():
			var cmd: Dictionary = cs[k]
			var c := str(cmd.get("cmd", ""))
			if c == "jump":
				var a: PackedStringArray = cmd.get("args", PackedStringArray())
				var t := str(a[0]) if a.size() > 0 else ""
				if t == "" or not _target_ok(n, t, scripts):
					bad += 1
					print("FAIL  跳转目标不存在: [%s #%d] %s" % [n, k, t])
			elif c == "choice" or c == "present":
				var os: Array = cmd.get("options", [])
				if os.is_empty():
					if c == "choice":
						empty_choice += 1
					else:
						empty_present += 1
				for o in os:
					var ot := str(o.get("target", ""))
					if ot != "" and not _target_ok(n, ot, scripts):
						bad += 1
						print("FAIL  跳转目标不存在: [%s #%d] %s" % [n, k, ot])
	_check(bad == 0, "全部跳转目标存在")
	_check(empty_choice == 0, "没有空选项块")
	_check(empty_present == 0, "没有空指证块")

	print("=== 全剧本通关模拟 ===")
	var res: Dictionary = _simulate(scripts, "c00")
	_check(not bool(res["overflow"]), "模拟没有超出状态上限（状态 %d，步数 %d）" % [
		int(res["states"]), int(res["steps"])])
	var reached: Dictionary = res["endings"]
	var ending_ids: Array = []
	var e_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
	if typeof(e_raw) == TYPE_ARRAY:
		for e in e_raw:
			if typeof(e) == TYPE_DICTIONARY:
				ending_ids.append(str((e as Dictionary).get("id", "")))
	var missing: Array = []
	for id in ending_ids:
		if not reached.has(id):
			missing.append(id)
	_check(missing.is_empty(), "登记的结局全部可达（缺失: %s）" % str(missing))
	_check(not reached.has("<未完待续>"), "没有落到「未完待续」的分支")
	_check(not reached.has("none") and not reached.has(""), "没有空结局 id")
	var extra: Array = []
	for id in reached.keys():
		if not ending_ids.has(id):
			extra.append(str(id))
	_check(extra.is_empty(), "没有未登记的结局（多余: %s）" % str(extra))
	var dead: Dictionary = res["dead"]
	_check(dead.is_empty(), "没有「所有选项条件都不成立」的死选项（%s）" % str(dead.keys()))
	var unanswerable: Dictionary = res["unanswerable"]
	_check(unanswerable.is_empty(), "每处指证在所有分支上都有可出示的正确线索（问题处: %s）" % str(unanswerable.keys()))
	print("到达结局 %d 个: %s" % [reached.size(), str(reached.keys())])

	print("=== 结果 ===")
	print("失败 %d 项" % fails)
	quit(1 if fails > 0 else 0)


# ---------------- 通关模拟 ----------------

func _initial_vars() -> Dictionary:
	return {
		"linxia_trust": 0, "solve": 0, "miss": 0,
		"clues_count": 0, "route": "", "endings_count": 0,
	}


func _clone_state(st: Dictionary) -> Dictionary:
	return {
		"file": st["file"],
		"pc": st["pc"],
		"vars": (st["vars"] as Dictionary).duplicate(true),
		"clues": (st["clues"] as Array).duplicate(),
	}


func _step(st: Dictionary, pc: int) -> Dictionary:
	return {"file": st["file"], "pc": pc, "vars": st["vars"], "clues": st["clues"]}


func _jump_state(st: Dictionary, target: String, scripts: Dictionary) -> Dictionary:
	var file := str(st["file"])
	var label := target
	if target.contains("#"):
		var parts := target.split("#")
		file = parts[0]
		label = parts[1] if parts.size() > 1 else ""
	if not scripts.has(file):
		return {}
	var labels: Dictionary = scripts[file]["labels"]
	if not labels.has(label):
		return {}
	return {"file": file, "pc": int(labels[label]), "vars": st["vars"], "clues": st["clues"]}


func _eval(st: Dictionary, cond: String) -> bool:
	g.vars = st["vars"]
	return g.eval_cond(cond)


func _apply(st: Dictionary, effects: Variant) -> void:
	g.vars = st["vars"]
	if effects == null:
		return
	for e in effects:
		g.apply_effect(str(e))


func _add_clue(st: Dictionary, id: String) -> void:
	if not g.clue_table.has(id):
		return
	var arr: Array = st["clues"]
	if arr.has(id):
		return
	arr.append(id)
	(st["vars"] as Dictionary)["clues_count"] = arr.size()


## 收集所有条件里用到的变量，以及可以安全封顶的阈值。
## 只以「>= / >」形式参与判定的数值，超过阈值之后行为完全一致；
## 不封顶的话，指证重试循环（每错一次 miss+1）会产生无穷多互不相同的状态，模拟永远跑不完。
## 返回 {变量名: 上限}，上限 -1 表示必须原样比较（==、!=、<=、< 或不带运算符的布尔判定）。
func _collect_cond_caps(scripts: Dictionary) -> Dictionary:
	var exact: Dictionary = {}
	var cap: Dictionary = {}
	for f in scripts.keys():
		var cmds: Array = scripts[f]["cmds"]
		for cmd in cmds:
			var c := str(cmd.get("cmd", ""))
			var conds: Array = []
			if c == "if":
				conds.append(str(cmd.get("cond", "")))
			elif c == "choice" or c == "present":
				for o in cmd.get("options", []):
					conds.append(str((o as Dictionary).get("cond", "")))
			for cond in conds:
				var s := str(cond).strip_edges()
				if s == "":
					continue
				var key := s
				var op := ""
				var idx := -1
				for cand in [">=", ">", "==", "!=", "<=", "<"]:
					var i := s.find(cand)
					if i > 0:
						key = s.substr(0, i).strip_edges()
						op = cand
						idx = i
						break
				if op == "" or key == "":
					exact[key] = true
					continue
				var raw := s.substr(idx + op.length()).strip_edges()
				if op == ">=" or op == ">":
					if not raw.is_valid_int():
						exact[key] = true
						continue
					var n := int(raw)
					cap[key] = maxi(int(cap.get(key, 0)), n if op == ">=" else n + 1)
				else:
					exact[key] = true
	var out: Dictionary = {}
	for k in exact.keys():
		out[k] = -1
	for k in cap.keys():
		if not exact.has(k):
			out[k] = int(cap[k])
	return out


## 状态去重键：只比较真正参与条件判定的变量，并对可封顶的数值做上限归一
func _state_key(st: Dictionary, caps: Dictionary) -> String:
	var v: Dictionary = st["vars"]
	var parts: Array = []
	for k in caps.keys():
		var val: Variant = v.get(k, 0)
		var cap := int(caps[k])
		if cap >= 0 and (typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT):
			val = mini(int(val), cap)
		parts.append("%s=%s" % [str(k), str(val)])
	parts.sort()
	return "%s#%d#%s#%s" % [str(st["file"]), int(st["pc"]), "|".join(PackedStringArray(parts)),
		str(st["clues"])]


func _simulate(scripts: Dictionary, start_file: String) -> Dictionary:
	var reached: Dictionary = {}
	var visited: Dictionary = {}
	var dead: Dictionary = {}
	var unanswerable: Dictionary = {}
	var caps := _collect_cond_caps(scripts)
	var stack: Array = []
	stack.append({"file": start_file, "pc": 0, "vars": _initial_vars(), "clues": []})
	var steps := 0
	var overflow := false
	while stack.size() > 0:
		steps += 1
		if steps > MAX_STATES:
			overflow = true
			break
		var st: Dictionary = stack.pop_back()
		var key := _state_key(st, caps)
		if visited.has(key):
			continue
		visited[key] = true
		var file := str(st["file"])
		if not scripts.has(file):
			continue
		var cmds: Array = scripts[file]["cmds"]
		var pc := int(st["pc"])
		if pc < 0 or pc >= cmds.size():
			reached["<未完待续>"] = true
			continue
		var cmd: Dictionary = cmds[pc]
		var c := str(cmd.get("cmd", ""))
		match c:
			"text", "label", "wait", "chapter", "title", "toast", "bg", "cg", "hidecg", \
			"bgm", "bgmstop", "se", "amb", "ambstop", "show", "hide", "hideall", \
			"expr", "move", "fadeout", "fadein", "flash", "shake", "hideui", "showui":
				stack.append(_step(st, pc + 1))
			"clue":
				var st2 := _clone_state(st)
				var a: PackedStringArray = cmd.get("args", PackedStringArray())
				if a.size() > 0:
					_add_clue(st2, a[0])
				stack.append(_step(st2, pc + 1))
			"effect":
				var st3 := _clone_state(st)
				_apply(st3, cmd.get("args", PackedStringArray()))
				stack.append(_step(st3, pc + 1))
			"if":
				if _eval(st, str(cmd.get("cond", ""))):
					stack.append(_step(st, pc + 1))
				else:
					var ft := int(cmd.get("false_to", -1))
					stack.append(_step(st, cmds.size() if ft < 0 else mini(ft, cmds.size())))
			"jump_index":
				var to := int(cmd.get("to", -1))
				stack.append(_step(st, cmds.size() if to < 0 else mini(to, cmds.size())))
			"jump":
				var a2: PackedStringArray = cmd.get("args", PackedStringArray())
				if a2.size() > 0:
					var st4 := _jump_state(st, a2[0], scripts)
					if not st4.is_empty():
						stack.append(st4)
			"choice", "present":
				var opts: Array = cmd.get("options", [])
				var any := false
				if c == "present":
					# 正确线索必须已经在手上，否则这处指证在当前分支上无解
					var ok_reachable := false
					for o0 in opts:
						var t0 := str(o0.get("text", ""))
						if t0 != "*" and (st["clues"] as Array).has(t0):
							ok_reachable = true
					if not ok_reachable:
						unanswerable["%s#%d" % [file, pc]] = true
				for o in opts:
					if c == "choice":
						var cond := str(o.get("cond", ""))
						if cond != "" and not _eval(st, cond):
							continue
					any = true
					var st5 := _clone_state(st)
					_apply(st5, o.get("effects", []))
					var t := str(o.get("target", ""))
					if t == "":
						stack.append(_step(st5, pc + 1))
					else:
						var st6 := _jump_state(st5, t, scripts)
						if not st6.is_empty():
							stack.append(st6)
				if not any:
					dead["%s#%d" % [file, pc]] = true
			"ending":
				var t2 := str(cmd.get("text", "")).strip_edges()
				var id := t2
				var sp := t2.find(" ")
				if sp != -1:
					id = t2.substr(0, sp)
				reached[id] = true
			_:
				stack.append(_step(st, pc + 1))
	return {
		"endings": reached, "steps": steps, "states": visited.size(),
		"overflow": overflow, "dead": dead, "unanswerable": unanswerable,
	}


func _target_ok(cur: String, target: String, scripts: Dictionary) -> bool:
	var file := cur
	var label := target
	if target.contains("#"):
		var parts := target.split("#")
		file = parts[0]
		label = parts[1] if parts.size() > 1 else ""
	if not scripts.has(file):
		return false
	return scripts[file]["labels"].has(label)
