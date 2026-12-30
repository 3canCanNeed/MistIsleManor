extends Node
## 全局单例：角色表、线索表、剧情变量、设置、存档、结局与 CG 解锁、通用美术/音频加载与 UI 样式

const SAVE_DIR := "user://saves/"
const SETTINGS_PATH := "user://settings.json"
const PERSIST_PATH := "user://persistent.json"
const SLOT_COUNT := 12
## 数值型设置项的合法范围，与设置界面滑块一致
const SETTING_RANGES := {
	"text_speed": [10.0, 200.0],
	"auto_delay": [0.4, 4.0],
	"bgm_volume": [0.0, 1.0],
	"se_volume": [0.0, 1.0],
}
const FONT_NAMES := [
	"Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "PingFang SC",
	"Noto Sans CJK SC", "Source Han Sans SC", "WenQuanYi Micro Hei"
]
## 线索分组在笔记本里的显示顺序
const CLUE_GROUPS := ["现场", "物证", "文书", "证词"]

var characters: Dictionary = {}
## 会出现在图鉴里的角色（不含主角与死者）
var cast_ids: Array = []
var vars: Dictionary = {}
var settings: Dictionary = {
	"text_speed": 55.0,
	"auto_delay": 1.4,
	"bgm_volume": 0.6,
	"se_volume": 0.8,
	"fullscreen": false,
}
var unlocked_endings: Dictionary = {}
var unlocked_cgs: Dictionary = {}
var font: SystemFont

# 结局表（id -> {title, type}），图鉴用
var ending_table: Array = []
var cg_table: Array = []
# 线索表：id -> {name, desc, group}
var clue_table: Dictionary = {}
# 本档已获得的线索 id（按获得顺序）
var clues: Array = []

# 界面主色：深蓝灰 + 暗金，悬疑题材不用粉色
var accent := Color(0.78, 0.68, 0.46)
var ui_base := Color(0.24, 0.34, 0.48)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	font = SystemFont.new()
	font.font_names = PackedStringArray(FONT_NAMES)
	_load_characters()
	_load_settings()
	_load_persistent()
	reset_vars()


func _load_characters() -> void:
	var data: Variant = read_json("res://data/characters.json")
	if typeof(data) == TYPE_DICTIONARY:
		var src: Dictionary = data
		characters = {}
		for k in src.keys():
			var v: Variant = src[k]
			if typeof(v) == TYPE_DICTIONARY:
				characters[str(k)] = v
	cast_ids = ["linxia", "zhiwei", "zhou", "xu", "qin", "tang"]
	var e: Variant = read_json("res://data/endings.json")
	if typeof(e) == TYPE_ARRAY:
		ending_table = _dicts_only(e)
	var c: Variant = read_json("res://data/cgs.json")
	if typeof(c) == TYPE_ARRAY:
		cg_table = _dicts_only(c)
	var cl: Variant = read_json("res://data/clues.json")
	if typeof(cl) == TYPE_DICTIONARY:
		var src2: Dictionary = cl
		clue_table = {}
		for k2 in src2.keys():
			var v2: Variant = src2[k2]
			if typeof(v2) == TYPE_DICTIONARY:
				clue_table[str(k2)] = v2


## 数据文件被改坏时只留下字典元素：图鉴刷新、角色名与线索查询都不会因为
## 对着非字典调用 .get() 而报错中断
func _dicts_only(list: Array) -> Array:
	var out: Array = []
	for v in list:
		if typeof(v) == TYPE_DICTIONARY:
			out.append(v)
	return out


func _load_settings() -> void:
	# 只接受类型正确的值：settings.json 被改坏或手改时，不能让游戏启动或逐帧报错
	var d: Variant = read_json(SETTINGS_PATH)
	if typeof(d) != TYPE_DICTIONARY:
		return
	var src: Dictionary = d
	for k in SETTING_RANGES.keys():
		var v: Variant = src.get(k, null)
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			var rng: Array = SETTING_RANGES[k]
			settings[k] = clampf(float(v), float(rng[0]), float(rng[1]))
		elif typeof(v) == TYPE_STRING and str(v).is_valid_float():
			var rng2: Array = SETTING_RANGES[k]
			settings[k] = clampf(float(str(v)), float(rng2[0]), float(rng2[1]))
	if typeof(src.get("fullscreen", null)) == TYPE_BOOL:
		settings["fullscreen"] = src["fullscreen"]


func setting_float(key: String, default: float) -> float:
	var v: Variant = settings.get(key, default)
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		return float(v)
	return default


func setting_bool(key: String, default: bool) -> bool:
	var v: Variant = settings.get(key)
	if typeof(v) == TYPE_BOOL:
		return v
	return default


func _load_persistent() -> void:
	var d: Variant = read_json(PERSIST_PATH)
	if typeof(d) != TYPE_DICTIONARY:
		return
	var src: Dictionary = d
	var e: Variant = src.get("endings", {})
	if typeof(e) == TYPE_DICTIONARY:
		unlocked_endings = e
	var c: Variant = src.get("cgs", {})
	if typeof(c) == TYPE_DICTIONARY:
		unlocked_cgs = c


func save_settings() -> void:
	_write_json(SETTINGS_PATH, settings)


func save_persistent() -> void:
	_write_json(PERSIST_PATH, {"endings": unlocked_endings, "cgs": unlocked_cgs})


func reset_vars() -> void:
	vars = {}
	clues = []
	vars["linxia_trust"] = 0
	vars["solve"] = 0
	vars["miss"] = 0
	vars["clues_count"] = 0
	vars["route"] = ""
	# 隐藏线解锁条件：已解锁的结局数量（新开档时按当前存档计算）
	vars["endings_count"] = unlocked_endings.size()


func char_name(id: String) -> String:
	var info: Dictionary = characters.get(id, {})
	return str(info.get("name", id))


func char_color(id: String) -> Color:
	var info: Dictionary = characters.get(id, {})
	return Color(str(info.get("color", "#ffffff")))


# ---------------- 线索 ----------------

func clue_info(id: String) -> Dictionary:
	var info: Variant = clue_table.get(id, {})
	if typeof(info) == TYPE_DICTIONARY:
		return info
	return {}


func clue_name(id: String) -> String:
	return str(clue_info(id).get("name", id))


func has_clue(id: String) -> bool:
	return clues.has(id)


## 获得线索。返回 true 表示这是新线索；未登记的 id 不加入
func add_clue(id: String) -> bool:
	if not clue_table.has(id):
		return false
	if clues.has(id):
		return false
	clues.append(id)
	vars["clues_count"] = clues.size()
	return true


## 读档时整体替换线索：按存档里的顺序恢复，剔除已不存在的 id
func set_clues(list: Array) -> void:
	clues = []
	for v in list:
		var id := str(v)
		if clue_table.has(id) and not clues.has(id):
			clues.append(id)
	vars["clues_count"] = clues.size()


## 线索簿显示顺序：先按分组，再按线索表登记顺序
func clue_ids_ordered() -> Array:
	var out: Array = []
	for g in CLUE_GROUPS:
		for id in clue_table.keys():
			if str(clue_info(str(id)).get("group", "")) == g:
				out.append(str(id))
	for id in clue_table.keys():
		if not out.has(str(id)):
			out.append(str(id))
	return out


# ---------------- 变量与条件 ----------------

func get_var(key: String) -> Variant:
	return vars.get(key, 0)


func set_var(key: String, value: Variant) -> void:
	vars[key] = value


func parse_value(s: String) -> Variant:
	var t := s.strip_edges()
	if t == "true":
		return true
	if t == "false":
		return false
	if t.is_valid_int():
		return int(t)
	if t.is_valid_float():
		return float(t)
	if t.length() >= 2 and (t.begins_with("\"") and t.ends_with("\"")):
		return t.substr(1, t.length() - 2)
	return t


func _is_num(v: Variant) -> bool:
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT or typeof(v) == TYPE_BOOL:
		return true
	var s := str(v).strip_edges()
	return s.is_valid_int() or s.is_valid_float()


func _num(v: Variant) -> float:
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT or typeof(v) == TYPE_BOOL:
		return float(v)
	var s := str(v).strip_edges()
	if s.is_valid_int() or s.is_valid_float():
		return float(s)
	return 0.0


func _equal(lv: Variant, rv: Variant) -> bool:
	if str(lv) == str(rv):
		return true
	# 只有两边都是数字时才按数值比较，避免 "" 与 "asuka" 都被当成 0 而误判相等
	if _is_num(lv) and _is_num(rv):
		return _num(lv) == _num(rv)
	return false


func apply_effect(expr: String) -> void:
	var e := expr.strip_edges()
	if e == "":
		return
	for op in ["+=", "-=", "=", "+", "-"]:
		var idx := e.find(op)
		if idx > 0:
			var key := e.substr(0, idx).strip_edges()
			var raw := e.substr(idx + op.length()).strip_edges()
			if key == "" or raw == "":
				return
			var value: Variant = parse_value(raw)
			match op:
				"=":
					vars[key] = value
				"+", "+=":
					vars[key] = _num(vars.get(key, 0)) + _num(value)
				"-", "-=":
					vars[key] = _num(vars.get(key, 0)) - _num(value)
			return


func eval_cond(cond: String) -> bool:
	var c := cond.strip_edges()
	if c == "":
		return true
	for op in ["==", "!=", ">=", "<=", ">", "<"]:
		var idx := c.find(op)
		if idx > 0:
			var key := c.substr(0, idx).strip_edges()
			var raw := c.substr(idx + op.length()).strip_edges()
			var lv: Variant = vars.get(key, 0)
			var rv: Variant = parse_value(raw)
			match op:
				"==":
					return _equal(lv, rv)
				"!=":
					return not _equal(lv, rv)
				">=":
					return _num(lv) >= _num(rv)
				"<=":
					return _num(lv) <= _num(rv)
				">":
					return _num(lv) > _num(rv)
				"<":
					return _num(lv) < _num(rv)
	var v: Variant = vars.get(c, false)
	return bool(v)


# ---------------- 资源加载 ----------------

func find_texture(dir_path: String, base: String) -> Texture2D:
	if base == "":
		return null
	for ext in [".png", ".jpg", ".jpeg", ".webp"]:
		var t := load_texture(dir_path + base + ext)
		if t != null:
			return t
	return null


func load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var r: Variant = load(res_path)
		if r is Texture2D:
			return r
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func find_audio(dir_path: String, base: String) -> AudioStream:
	if base == "":
		return null
	for ext in [".ogg", ".mp3", ".wav"]:
		var a := load_audio(dir_path + base + ext)
		if a != null:
			return a
	return null


func load_audio(res_path: String) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var r: Variant = load(res_path)
		if r is AudioStream:
			return r
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	if bytes.is_empty():
		return null
	var lower := res_path.to_lower()
	if lower.ends_with(".mp3"):
		var s := AudioStreamMP3.new()
		s.data = bytes
		return s
	if lower.ends_with(".wav"):
		# 走不到导入资源时的兜底：按文件头解析，只把 PCM 数据段交给引擎
		var info := _parse_wav(bytes)
		if info.is_empty():
			return null
		var w := AudioStreamWAV.new()
		w.data = info["data"]
		w.format = info["format"]
		w.mix_rate = info["mix_rate"]
		w.stereo = info["stereo"]
		return w
	if lower.ends_with(".ogg"):
		var o := AudioStreamOggVorbis.new()
		o.data = bytes
		return o
	return null


## 解析 RIFF/WAVE 头，返回 {data, format, mix_rate, stereo}；
## 头不合法或位深不是 8/16 位时返回空字典（宁可不发声，也不要把文件头当音频放出来）
func _parse_wav(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 44:
		return {}
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {}
	if bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return {}
	var pos := 12
	var channels := 1
	var rate := 44100
	var bits := 16
	var data_start := -1
	var data_len := 0
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		if id == "fmt " and body + 16 <= bytes.size():
			channels = maxi(bytes.decode_u16(body + 2), 1)
			rate = maxi(bytes.decode_u32(body + 4), 1)
			bits = bytes.decode_u16(body + 14)
		elif id == "data":
			data_start = body
			data_len = mini(size, bytes.size() - body)
			break
		# 块按偶数字节对齐
		pos = body + size + (size % 2)
	if data_start < 0 or data_len <= 0:
		return {}
	if bits != 8 and bits != 16:
		return {}
	return {
		"data": bytes.slice(data_start, data_start + data_len),
		"format": AudioStreamWAV.FORMAT_8_BITS if bits == 8 else AudioStreamWAV.FORMAT_16_BITS,
		"mix_rate": rate,
		"stereo": channels >= 2,
	}


# ---------------- JSON ----------------

func read_json(path: String) -> Variant:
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
		return null
	# 用实例解析而不是 JSON.parse_string：存档被改坏时不要往控制台刷错误
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


func _write_json(path: String, data: Variant) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	return true


# ---------------- 存档 ----------------

func slot_path(slot: String) -> String:
	return SAVE_DIR + "slot_%s.json" % slot


func thumb_path(slot: String) -> String:
	return SAVE_DIR + "thumb_%s.png" % slot


func save_slot(slot: String, data: Dictionary) -> bool:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	return _write_json(slot_path(slot), data)


func load_slot(slot: String) -> Dictionary:
	var d: Variant = read_json(slot_path(slot))
	if typeof(d) == TYPE_DICTIONARY:
		return d
	return {}


func slot_exists(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func delete_slot(slot: String) -> void:
	if FileAccess.file_exists(slot_path(slot)):
		DirAccess.remove_absolute(slot_path(slot))
	if FileAccess.file_exists(thumb_path(slot)):
		DirAccess.remove_absolute(thumb_path(slot))


func most_recent_slot() -> String:
	var best := ""
	var best_time := ""
	for s in ["auto", "quick"] + _numbered_slots():
		if not slot_exists(s):
			continue
		var d := load_slot(s)
		var t := str(d.get("time", ""))
		if t > best_time:
			best_time = t
			best = s
	return best


func _numbered_slots() -> Array:
	var arr: Array = []
	for i in range(1, SLOT_COUNT + 1):
		arr.append(str(i))
	return arr


# ---------------- UI 样式 ----------------

func box(bg: Color, radius: int = 16, border_color: Color = Color(0, 0, 0, 0),
		border_w: int = 0, shadow: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border_w)
	s.border_color = border_color
	s.set_content_margin_all(12)
	if shadow > 0:
		s.shadow_size = shadow
		s.shadow_color = Color(0, 0, 0, 0.35)
	return s


func style_button(b: Button, font_size: int = 24, base: Color = Color(0.24, 0.34, 0.48),
		font_color: Color = Color(1, 1, 1)) -> void:
	var normal := box(base.darkened(0.25), 14, Color(accent.r, accent.g, accent.b, 0.75), 2, 4)
	var hover := box(base, 14, Color(accent.r, accent.g, accent.b, 1.0), 2, 6)
	var pressed := box(base.darkened(0.45), 14, Color(1, 0.95, 0.85, 1), 2, 2)
	var disabled := box(Color(0.22, 0.24, 0.3, 0.8), 14, Color(0.45, 0.45, 0.5, 0.6), 2)
	for sb in [normal, hover, pressed, disabled]:
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		sb.content_margin_left = 18
		sb.content_margin_right = 18
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", font_color)
	b.add_theme_color_override("font_hover_color", font_color)
	b.add_theme_color_override("font_pressed_color", font_color)
	b.add_theme_color_override("font_focus_color", font_color)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.62, 0.68))
	# 不抢键盘焦点：否则点过一次按钮后，空格/回车会被按钮吃掉而无法推进剧情
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func make_button(text: String, font_size: int = 24, base: Color = Color(0.24, 0.34, 0.48)) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, font_size, base)
	return b


func make_label(text: String, font_size: int = 24, color: Color = Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
