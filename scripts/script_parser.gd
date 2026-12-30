extends RefCounted
## 剧本解析器：把纯文本剧本解析成指令数组
##
## 剧本语法：
##   // 注释
##   旁白文字（没有冒号开头，或冒号左边不是角色 id）
##   linxia: 你好           —— 角色台词
##   linxia[smile]: 你好     —— 切换表情后说话
##   @bg studio 0.8         —— 背景
##   @cg xxx                —— CG（自动解锁图鉴）
##   @hidecg
##   @bgm calm / @bgmstop / @se door
##   @amb rain / @ambstop   —— 环境音（循环播放，音量跟随音效）
##   @show linxia normal center 0.4
##   @hide linxia 0.3 / @hideall 0.3
##   @expr linxia think / @move linxia left 0.3
##   @effect linxia_trust+1
##   @clue body             —— 获得线索（名称与描述取自 data/clues.json）
##   @choice ... > 选项 -> 目标 [条件] {效果}
##   @present 提问          —— 指证：从已获得的线索里选一条
##   > 线索id -> 正确时的目标 {效果}
##   > * -> 答错时的目标 {效果}
##   @label 名字 / @jump 标签 / @jump 文件#标签
##   @if 条件 / @else / @endif
##   @chapter 标题 / @title 文本
##   @wait 1.0 / @fadein 0.5 / @fadeout 0.5 / @flash / @shake
##   @hideui / @showui / @toast 文本
##   @ending id 标题         —— 结局（自动解锁结局表）

const RAW_TEXT_CMDS := ["chapter", "title", "ending", "toast"]

static var _head_re: RegEx


static func parse_file(path: String) -> Dictionary:
	var text := ""
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			text = f.get_as_text()
	else:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var f2 := FileAccess.open(abs_path, FileAccess.READ)
			if f2 != null:
				text = f2.get_as_text()
	if text == "":
		return {}
	return parse_text(text)


static func parse_text(text: String) -> Dictionary:
	var cmds: Array = []
	var labels: Dictionary = {}
	var stack: Array = []
	var lines := text.split("\n")
	var i := 0
	while i < lines.size():
		var line := lines[i].strip_edges()
		i += 1
		if line == "" or line.begins_with("//"):
			continue
		if line.begins_with("@"):
			var sp := line.find(" ")
			var cmd_name := line.substr(1) if sp == -1 else line.substr(1, sp - 1)
			var rest := "" if sp == -1 else line.substr(sp + 1).strip_edges()
			var args := PackedStringArray()
			if rest != "":
				args = rest.split(" ", false)
			match cmd_name:
				"choice", "present":
					var options: Array = []
					while i < lines.size():
						var l2 := lines[i].strip_edges()
						if not l2.begins_with(">"):
							break
						i += 1
						options.append(_parse_option(l2))
					if cmd_name == "choice":
						# 选项上方的问题文本要留着（@choice 真正的死亡时间，是几点？），
						# 否则剧本里写了问题，玩家却看不到
						cmds.append({"cmd": "choice", "text": rest, "options": options})
					else:
						cmds.append({"cmd": "present", "text": rest, "options": options})
				"label":
					labels[rest] = cmds.size()
				"if":
					stack.append({"if": cmds.size(), "else": -1})
					cmds.append({"cmd": "if", "cond": rest, "false_to": -1})
				"else":
					if stack.size() > 0:
						stack[-1]["else"] = cmds.size()
						cmds.append({"cmd": "jump_index", "to": -1})
				"endif":
					if stack.size() > 0:
						var top: Dictionary = stack.pop_back()
						var end_i := cmds.size()
						if int(top["else"]) >= 0:
							cmds[int(top["if"])]["false_to"] = int(top["else"]) + 1
							cmds[int(top["else"])]["to"] = end_i
						else:
							cmds[int(top["if"])]["false_to"] = end_i
				_:
					var cmd := {"cmd": cmd_name}
					if cmd_name in RAW_TEXT_CMDS:
						cmd["text"] = rest
					else:
						cmd["args"] = args
					cmds.append(cmd)
			continue
		var colon := _find_colon(line)
		if colon > 0:
			var head := line.substr(0, colon).strip_edges()
			var body := line.substr(colon + 1).strip_edges()
			var parsed: Variant = _parse_head(head)
			if parsed != null:
				cmds.append({"cmd": "text", "who": parsed[0], "expr": parsed[1], "text": body})
				continue
		cmds.append({"cmd": "text", "who": "", "expr": "", "text": line})
	return {"cmds": cmds, "labels": labels}


static func _find_colon(line: String) -> int:
	var a := line.find(":")
	var b := line.find("：")
	if a == -1:
		return b
	if b == -1:
		return a
	return mini(a, b)


static func _parse_head(head: String) -> Variant:
	if _head_re == null:
		_head_re = RegEx.new()
		_head_re.compile("^([A-Za-z0-9_]+)(?:\\[([^\\]]+)\\])?$")
	var m: RegExMatch = _head_re.search(head)
	if m == null:
		return null
	var expr := m.get_string(2)
	return [m.get_string(1), expr]


static func _parse_option(line: String) -> Dictionary:
	var body := line.substr(1).strip_edges()
	var arrow := body.find("->")
	var head := body
	var right := body
	if arrow != -1:
		head = body.substr(0, arrow).strip_edges()
		right = body.substr(arrow + 2).strip_edges()
	var target := ""
	var cond := ""
	var effects: Array = []
	var lb := right.find("[")
	var rb := right.find("]")
	var lc := right.find("{")
	var rc := right.find("}")
	if lb != -1 and rb > lb:
		cond = right.substr(lb + 1, rb - lb - 1).strip_edges()
	if lc != -1 and rc > lc:
		var eff := right.substr(lc + 1, rc - lc - 1)
		for part in eff.split(";"):
			if part.strip_edges() != "":
				effects.append(part.strip_edges())
	var cut := right.length()
	if lb != -1:
		cut = mini(cut, lb)
	if lc != -1:
		cut = mini(cut, lc)
	var text := head
	if arrow != -1:
		target = right.substr(0, cut).strip_edges()
	else:
		# 没有跳转目标时，条件与效果写在选项文本后面，需要从文本里剔除
		text = body.substr(0, cut).strip_edges()
	return {"text": text, "target": target, "cond": cond, "effects": effects}
