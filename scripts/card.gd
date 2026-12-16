extends Control
## 像素风牌面：全部用方块像素画出来，不用任何贴图、不用字体符号。
## 牌面尺寸由 card_size 决定（手牌大牌 / 桌面小牌 / 座位牌背共用同一场景）。

signal pressed(card)

const SUIT_NAMES := ["黑桃", "红桃", "方块", "梅花"]

const FRAME := Color("#1b1826")
const FACE := Color("#f4edda")
const EDGE := Color("#b6a987")
const RED := Color("#d8453f")
const BLACK := Color("#232030")
const BACK_BASE := Color("#2b3a67")
const BACK_DARK := Color("#1a2340")
const BACK_CELL := Color("#3a4f86")
const BACK_ACCENT := Color("#8fa7d8")
const TRUMP_FRAME := Color("#f2c14e")
const SELECT_FRAME := Color("#4fd1ff")

## 3×5 像素字
const GLYPHS := {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
	"A": ["010", "101", "111", "101", "101"],
	"J": ["001", "001", "001", "101", "111"],
	"Q": ["0110", "1001", "1001", "0110", "0001"],
	"K": ["101", "101", "110", "101", "101"],
}

## 13×13 像素花色：黑桃=尖顶+双瓣+细茎，梅花=三个清晰圆瓣+茎，避免两者混淆
const SUIT_ART := {
	0: [  # 黑桃
		"......#......",
		".....###.....",
		"....#####....",
		"...#######...",
		"..#########..",
		".###########.",
		"#############",
		"#############",
		"#############",
		".#####.#####.",
		"..###...###..",
		"......###....",
		"......###....",
	],
	1: [  # 红桃
		".............",
		"..###...###..",
		".#####.#####.",
		"#############",
		"#############",
		"#############",
		"#############",
		".###########.",
		"..#########..",
		"...#######...",
		"....#####....",
		".....###.....",
		"......#......",
	],
	2: [  # 方块
		"......#......",
		".....###.....",
		"....#####....",
		"...#######...",
		"..#########..",
		".###########.",
		"#############",
		".###########.",
		"..#########..",
		"...#######...",
		"....#####....",
		".....###.....",
		"......#......",
	],
	3: [  # 梅花（三个圆瓣 + 茎）
		".............",
		".....###.....",
		"....#####....",
		"....#####....",
		"....#####....",
		".....###.....",
		"..###...###..",
		".#####.#####.",
		".#####.#####.",
		".###########.",
		"..#########..",
		".....###.....",
		".....###.....",
	],
}

var suit := 0
var rank := 6
var trump_suit := -1
var card_data: Dictionary = {}
## 桌上牌用来标记归属（你方蓝 / 对方红），空色表示不画
var owner_tint := Color(0, 0, 0, 0)

var face_up := true:
	set(value):
		face_up = value
		queue_redraw()

var selected := false:
	set(value):
		selected = value
		queue_redraw()

## 选中框颜色（普通选中 / 改造目标选中 用不同颜色）
var select_color := SELECT_FRAME:
	set(value):
		select_color = value
		queue_redraw()

var card_size := Vector2(120, 168):
	set(value):
		card_size = value
		custom_minimum_size = value
		size = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 节点入树前设置 size 会被场景里的 offset 覆盖，这里再强制应用一次
	custom_minimum_size = card_size
	size = card_size

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(self)
		accept_event()

func is_red() -> bool:
	return suit == 1 or suit == 2

func rank_label() -> String:
	match rank:
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
	return str(rank)

func _draw() -> void:
	if size.x < 2.0:
		return
	var unit: int = maxi(2, int(size.x / 24.0))
	if face_up:
		_draw_face(unit)
	else:
		_draw_back(unit)

# ------------------------------------------------------------------ 牌面

func _draw_face(unit: int) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FRAME)
	var face := Rect2(Vector2(unit, unit), size - Vector2(unit * 2, unit * 2))
	draw_rect(face, FACE)
	draw_rect(face.grow(-unit * 0.5), EDGE, false, maxf(1.0, unit * 0.5))

	var color := RED if is_red() else BLACK
	var label := rank_label()
	var glyph := maxi(2, int(unit * 1.3))

	# 左上角：点数 + 小花色
	var origin := Vector2(unit * 2.0, unit * 1.8)
	_draw_glyph(label, origin, glyph, color)
	var small := maxi(2, int(size.x / 55.0))
	_draw_suit_art(Vector2(unit * 2.0, unit * 1.8 + glyph * 5.0 + unit), small, color)

	# 中央大花色
	var big := maxi(2, int(size.x / 26.0))
	var art_size := float(big * SUIT_ART[suit].size())
	_draw_suit_art(size * 0.5 - Vector2(art_size, art_size) * 0.5 + Vector2(0, unit * 0.6), big, color)

	# 右下角点数
	var label_width := _glyph_width(label, glyph)
	var corner := Vector2(size.x - unit * 2.0 - label_width, size.y - unit * 2.0 - glyph * 5.0)
	_draw_glyph(label, corner, glyph, color)

	# 归属色条（桌上的牌用）
	if owner_tint.a > 0.0:
		draw_rect(Rect2(Vector2(unit, unit), Vector2(size.x - unit * 2, maxf(3.0, unit * 0.8))), owner_tint)

	if trump_suit >= 0 and suit == trump_suit:
		draw_rect(Rect2(Vector2.ZERO, size), TRUMP_FRAME, false, maxf(2.0, unit))
	if selected:
		draw_rect(Rect2(Vector2(-unit, -unit), size + Vector2(unit, unit) * 2.0),
				select_color, false, maxf(2.0, unit))

# ------------------------------------------------------------------ 牌背

func _draw_back(unit: int) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK_DARK)
	var face := Rect2(Vector2(unit, unit), size - Vector2(unit * 2, unit * 2))
	draw_rect(face, BACK_BASE)

	# 像素棋盘格
	var cell := unit * 2
	var cols := int(face.size.x / cell)
	var rows := int(face.size.y / cell)
	for cx in cols:
		for cy in rows:
			if (cx + cy) % 2 == 0:
				draw_rect(Rect2(face.position + Vector2(cx * cell, cy * cell), Vector2(cell, cell)),
						BACK_CELL)

	# 中央徽记
	var big := maxi(2, unit - 1)
	var art_size := float(big * SUIT_ART[suit].size())
	_draw_suit_art(size * 0.5 - Vector2(art_size, art_size) * 0.5 + Vector2(0, 0), big, BACK_ACCENT)

	if selected:
		draw_rect(Rect2(Vector2(-unit, -unit), size + Vector2(unit, unit) * 2.0),
				select_color, false, maxf(2.0, unit))

# ------------------------------------------------------------------ 像素字 / 像素花色

func _glyph_width(text: String, unit: int) -> float:
	var columns := 0
	for i in text.length():
		var ch := text.substr(i, 1)
		columns += String(GLYPHS[ch][0]).length() if GLYPHS.has(ch) else 3
		if i < text.length() - 1:
			columns += 1
	return float(columns) * unit

func _draw_glyph(text: String, pos: Vector2, unit: int, color: Color) -> void:
	var caret := pos.x
	for i in text.length():
		var ch := text.substr(i, 1)
		if not GLYPHS.has(ch):
			caret += unit * 4.0
			continue
		var rows: Array = GLYPHS[ch]
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				if row[x] == "1":
					draw_rect(Rect2(Vector2(caret + x * unit, pos.y + y * unit),
							Vector2(unit, unit)), color)
		caret += (String(rows[0]).length() + 1) * unit

func _draw_suit_art(pos: Vector2, unit: int, color: Color) -> void:
	var rows: Array = SUIT_ART[suit]
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				draw_rect(Rect2(pos + Vector2(x * unit, y * unit), Vector2(unit, unit)), color)
