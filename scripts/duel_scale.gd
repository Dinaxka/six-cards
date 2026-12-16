@tool
extends Control
## 天平长条：牌桌右侧的竖向计量条。
##   左轨 = 局内指针（±pointer_cap，青色），只在局内显示
##   右轨 = run 生命（±life_max，金色），常驻
## 全部用 draw_rect / draw_line / draw_colored_polygon，无任何贴图。

const C_PANEL := Color("#151326")
const C_EDGE := Color("#3b3560")
const C_GOLD := Color("#f2c14e")
const C_CYAN := Color("#7fb6ff")
const C_RED := Color("#ff9f8a")
const C_TEXT := Color("#f2f6ff")
const C_DIM := Color(1, 1, 1, 0.55)
const C_SLOT := Color("#12101f")

@export var pointer := 0
@export var pointer_cap := 6
@export var life := 0
@export var life_max := 13
@export var show_pointer := true
@export var game_no := 1
## 指针变化时的闪光（0..1，由 UI 做 tween）
@export var flash := 0.0:
	set(value):
		flash = value
		queue_redraw()

func set_state(p: int, cap: int, l: int, lmax: int, show: bool, gn: int) -> void:
	pointer = p
	pointer_cap = maxi(cap, 1)
	life = l
	life_max = maxi(lmax, 1)
	show_pointer = show
	game_no = gn
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 4.0 or h <= 40.0:
		return

	# 面板 + 硬阴影 + 描边（和现有面板同一套）
	draw_rect(Rect2(3, 3, w, h), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(0, 0, w, h), C_PANEL)
	draw_rect(Rect2(0, 0, w, h), C_EDGE, false, 3.0)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, 34), "第 %d 局" % game_no,
		HORIZONTAL_ALIGNMENT_CENTER, w, 20, C_DIM)

	var top := 52.0
	var bot := h - 16.0
	var track_h := bot - top
	if track_h <= 20.0:
		return
	var cy := top + track_h * 0.5
	var margin := w * 0.12
	var tw := w * 0.28
	var gap := w * 0.14
	var lx := margin
	var rx := margin + tw + gap

	_draw_track(lx, top, tw, track_h, cy, pointer_cap, C_CYAN, show_pointer)
	_draw_track(rx, top, tw, track_h, cy, life_max, C_GOLD, true)

	if show_pointer:
		_draw_pointer(lx, tw, cy, track_h, pointer, pointer_cap, C_CYAN)
	_draw_pointer(rx, tw, cy, track_h, life, life_max, C_GOLD)
	# 指针变化高亮：整条面板盖一层金色闪
	if flash > 0.0:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.86, 0.45, minf(flash, 1.0) * 0.45))
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.86, 0.45, minf(flash, 1.0) * 0.9), false, 4.0)

func _draw_track(x: float, top: float, w: float, h: float, cy: float,
		cap: int, tint: Color, active: bool) -> void:
	var a := 0.26 if active else 0.06
	draw_rect(Rect2(x, top, w, h), C_SLOT)
	draw_rect(Rect2(x, top, w, cy - top), Color(tint.r, tint.g, tint.b, a))
	draw_rect(Rect2(x, cy, w, top + h - cy), Color(C_RED.r, C_RED.g, C_RED.b, a * 0.85))
	draw_rect(Rect2(x, top, w, h), Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.7), false, 1.0)

	# 刻度：每格一条，中线特殊
	var n: int = cap * 2
	for i in range(n + 1):
		var t := float(i) / float(n)
		var y := top + h * t
		if i == cap:
			continue
		draw_line(Vector2(x, y), Vector2(x + w * 0.35, y), Color(1, 1, 1, 0.18), 1.0)
	# 中线：贯穿整个轨道 + 两侧伸出
	draw_line(Vector2(x - w * 0.18, cy), Vector2(x + w * 1.18, cy), C_GOLD, 2.0)

func _draw_pointer(x: float, w: float, cy: float, h: float, value: int,
		cap: int, col: Color) -> void:
	var t := clampf(float(value) / float(cap), -1.0, 1.0)
	var y := cy - t * (h * 0.5 - 11.0)
	var cx := x + w * 0.5
	var hw := w * 0.62
	var hh := 7.0
	var pts := PackedVector2Array([
		Vector2(cx - hw, y - hh),
		Vector2(cx + hw, y - hh),
		Vector2(cx + hw * 0.55, y + hh),
		Vector2(cx - hw * 0.55, y + hh),
	])
	draw_colored_polygon(pts, col)
	var outline := PackedVector2Array([
		Vector2(cx - hw, y - hh), Vector2(cx + hw, y - hh),
		Vector2(cx + hw * 0.55, y + hh), Vector2(cx - hw * 0.55, y + hh),
		Vector2(cx - hw, y - hh),
	])
	draw_polyline(outline, Color(0, 0, 0, 0.6), 2.0)
