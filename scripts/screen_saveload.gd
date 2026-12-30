extends Control
## 存档 / 读档界面

signal slot_chosen(slot: String, mode: String)
signal closed

var mode := "save"
var header: Label
var buttons: Dictionary = {}
var thumbs: Dictionary = {}
var names: Dictionary = {}
var infos: Dictionary = {}

const SLOTS: Array[String] = ["auto", "quick", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12"]
## PNG 的文件头与文件尾（IEND），用来在交给引擎解析前先判断缩略图是不是完整的
const PNG_HEAD: Array[int] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
const PNG_TAIL: Array[int] = [0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82]


func _ready() -> void:
	Game.full_rect(self)
	var bg := ColorRect.new()
	Game.full_rect(bg)
	bg.color = Color(0.07, 0.05, 0.16, 0.94)
	# 背景挡住点击，避免穿透到下层的 HUD 按钮
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	header = Game.make_label("存档", 40, Color(1.0, 0.85, 0.93))
	header.position = Vector2(60, 28)
	add_child(header)

	var close_btn := Game.make_button("返回", 24, Color(0.45, 0.35, 0.75))
	close_btn.custom_minimum_size = Vector2(140, 50)
	close_btn.position = Vector2(1080, 26)
	close_btn.pressed.connect(func(): closed.emit())
	add_child(close_btn)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.position = Vector2(50, 100)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)

	for s in SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(288, 148)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# 文字过长时截断，避免把按钮撑宽导致第四列超出屏幕
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Game.style_button(b, 16, Color(0.3, 0.24, 0.55))
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		sb.content_margin_left = 12
		sb.content_margin_top = 8
		b.add_theme_stylebox_override("normal", sb)
		var hb: StyleBoxFlat = b.get_theme_stylebox("hover").duplicate()
		hb.content_margin_left = 12
		hb.content_margin_top = 8
		b.add_theme_stylebox_override("hover", hb)
		var thumb := TextureRect.new()
		thumb.position = Vector2(8, 8)
		thumb.size = Vector2(160, 90)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(thumb)
		thumbs[s] = thumb
		# 档位名放在缩略图右侧，避免被缩略图盖住
		var name_lbl := Game.make_label("", 16, Color(1.0, 0.9, 0.95))
		name_lbl.position = Vector2(176, 10)
		name_lbl.size = Vector2(100, 24)
		b.add_child(name_lbl)
		names[s] = name_lbl
		# 时间与章节摘要放在缩略图下方，过长时截断
		var info_lbl := Game.make_label("", 14, Color(0.93, 0.9, 1.0))
		info_lbl.add_theme_constant_override("outline_size", 3)
		info_lbl.position = Vector2(12, 102)
		info_lbl.size = Vector2(264, 42)
		info_lbl.clip_text = true
		info_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(info_lbl)
		infos[s] = info_lbl
		b.pressed.connect(_on_slot.bind(s))
		grid.add_child(b)
		buttons[s] = b


func open(m: String) -> void:
	mode = m
	header.text = "存档" if m == "save" else "读档"
	refresh()


func refresh() -> void:
	for s in SLOTS:
		var b: Button = buttons[s]
		var thumb: TextureRect = thumbs[s]
		var name_lbl: Label = names[s]
		var info_lbl: Label = infos[s]
		# 读不出来的存档（文件损坏、被改坏）按空槽处理，避免显示成一个点不动的空壳
		var d := Game.load_slot(s)
		var exists := not d.is_empty()
		var name_txt := "自动存档" if s == "auto" else ("快速存档" if s == "quick" else "存档 " + s)
		name_lbl.text = name_txt
		b.text = ""
		if exists:
			info_lbl.text = "%s\n%s" % [
				str(d.get("time", "")), str(d.get("chapter", "")) + " " + str(d.get("summary", ""))
			]
			info_lbl.position = Vector2(12, 102)
			b.disabled = (mode == "save" and s == "auto")
			# 先清掉：缩略图读不出来时不能留着上一次那张
			thumb.texture = null
			if FileAccess.file_exists(Game.thumb_path(s)):
				var img := _load_thumb(Game.thumb_path(s))
				if img != null:
					thumb.texture = ImageTexture.create_from_image(img)
		else:
			info_lbl.text = "（空）"
			info_lbl.position = Vector2(12, 62)
			b.disabled = (mode == "load") or (mode == "save" and s == "auto")
			thumb.texture = null


## 缩略图可能写坏（存盘时断电、磁盘满）：先看文件头尾是不是完整的 PNG，再交给引擎解析。
## 不先检查的话，引擎会往控制台刷一串错误，控件里还会留着上一次成功加载的那张图
func _load_thumb(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var n := bytes.size()
	if n < 16:
		return null
	for i in 8:
		if bytes[i] != PNG_HEAD[i] or bytes[n - 8 + i] != PNG_TAIL[i]:
			return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	return img


func _on_slot(s: String) -> void:
	slot_chosen.emit(s, mode)
