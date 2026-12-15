extends Control
## 每局开头的「二选一」效果面板。
## 两个选项只显示正方形图标；鼠标悬停时才显示名称 + 简介。
## 动效参数沿用现有对局的飞牌语言：
##   入场 0.22s / TRANS_CUBIC / EASE_OUT，两张错开 0.06s
##   选中：选中的抬升淡出 0.25s；没选到的飞向右上方（=交给对手）0.32s

signal picked(id: String)

const Icon := preload("res://scripts/duel_icon.gd")
const Fx := preload("res://scripts/duel_effects.gd")
const Surgery := preload("res://scripts/duel_surgery.gd")

const C_PANEL := Color("#151326")
const C_EDGE := Color("#3b3560")
const C_GOLD := Color("#f2c14e")
const C_TEXT := Color("#f2f6ff")
const C_SUB := Color(1, 1, 1, 0.55)
const RARITY_COL := {
	"common": Color("#8fa6c9"),
	"rare": Color("#7fb6ff"),
	"epic": Color("#b58cff"),
}
const RARITY_NAME := {"common": "普通", "rare": "稀有", "epic": "史诗"}

const TILE := 190.0
const PANEL_W := 900.0
const PANEL_H := 600.0

var _cards: Array = []
var _busy := false
var _dim: ColorRect
var _panel: Panel
var _tip: Panel
var _tip_lbl: Label

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)

## 打开面板，offers 为两个效果 id
func open(offers: Array) -> void:
	visible = true
	size = get_viewport_rect().size
	position = Vector2.ZERO
	_busy = false
	_clear()

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0)
	_dim.position = Vector2.ZERO
	_dim.size = size
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	create_tween().tween_property(_dim, "color:a", 0.72, 0.18)

	var vp := get_viewport_rect().size
	var origin := vp * 0.5

	_panel = _mk_panel(PANEL_W, PANEL_H)
	_panel.position = origin - Vector2(PANEL_W, PANEL_H) * 0.5
	_panel.modulate.a = 0.0
	add_child(_panel)
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.18)

	var title := _mk_label("选一个效果", 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(0, 28)
	title.size = Vector2(PANEL_W, 52)
	_panel.add_child(title)

	var sub := _mk_label("鼠标悬停看说明 · 剩下的那个会直接交给对手", 22, C_SUB, HORIZONTAL_ALIGNMENT_CENTER)
	sub.position = Vector2(0, 78)
	sub.size = Vector2(PANEL_W, 32)
	_panel.add_child(sub)

	var gap := 60.0
	var total := TILE * 2.0 + gap
	var start_x := (PANEL_W - total) * 0.5
	for i in mini(offers.size(), 2):
		var id := String(offers[i])
		var tile := _mk_tile(id)
		var target := Vector2(start_x + i * (TILE + gap), 140.0)
		tile.position = Vector2(PANEL_W * 0.5 - TILE * 0.5, 300.0)
		tile.modulate.a = 0.0
		_panel.add_child(tile)
		_cards.append({"node": tile, "id": id})
		var tw := tile.create_tween()
		tw.set_parallel(true)
		tw.tween_property(tile, "position", target, 0.22) \
			.set_delay(0.06 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(tile, "modulate:a", 1.0, 0.18).set_delay(0.06 * i)
		tile.gui_input.connect(_on_tile_input.bind(id))

	# 悬停说明条（默认隐藏）
	_tip = Panel.new()
	_tip.position = Vector2(40, 380)
	_tip.size = Vector2(PANEL_W - 80, 150)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b1830")
	sb.border_color = C_EDGE
	sb.set_border_width_all(2)
	_tip.add_theme_stylebox_override("panel", sb)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	_panel.add_child(_tip)
	_tip_lbl = _mk_label("", 24, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_tip_lbl.position = Vector2(16, 12)
	_tip_lbl.size = Vector2(PANEL_W - 112, 126)
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.add_child(_tip_lbl)

func _mk_panel(w: float, h: float) -> Panel:
	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.5)
	shadow.position = Vector2(8, 8)
	shadow.size = Vector2(w, h)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shadow)
	shadow.position += Vector2.ZERO

	var p := Panel.new()
	p.size = Vector2(w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_EDGE
	sb.set_border_width_all(3)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(_on_panel_input)
	return p

## 选项：就是一个填满方块的效果图标，不带文字
func _mk_tile(id: String) -> Control:
	var root := Control.new()
	root.size = Vector2(TILE, TILE)
	root.mouse_filter = Control.MOUSE_FILTER_STOP

	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.45)
	shadow.position = Vector2(6, 6)
	shadow.size = Vector2(TILE, TILE)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shadow)

	var ic = Icon.new()
	ic.icon_id = id
	ic.position = Vector2.ZERO
	ic.size = Vector2(TILE, TILE)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ic)

	root.mouse_entered.connect(_show_tip.bind(id))
	root.mouse_exited.connect(_hide_tip)
	return root

func _show_tip(id: String) -> void:
	if _busy or _tip == null:
		return
	var e := Fx.by_id(id)
	var surg := Surgery.by_id(id)
	var name := String(e.get("name", surg.get("name", id)))
	var desc := String(e.get("desc", surg.get("desc", "")))
	var rarity := String(e.get("rarity", surg.get("rarity", "common")))
	var tag: String = "改造" if not surg.is_empty() else String(RARITY_NAME.get(rarity, "普通"))
	_tip_lbl.text = "%s（%s）\n%s" % [name, tag, desc]
	_tip.visible = true

func _hide_tip() -> void:
	if _tip != null:
		_tip.visible = false

func _mk_label(text: String, size: int, col: Color, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", ThemeDB.fallback_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _on_tile_input(event: InputEvent, id: String) -> void:
	if _busy:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_choose(id)

func _on_panel_input(event: InputEvent) -> void:
	# 点面板空白处会冒泡到这里：不做反应，强制选择
	pass

func _choose(id: String) -> void:
	_busy = true
	_hide_tip()
	for entry in _cards:
		var node: Control = entry.node
		var tw := node.create_tween()
		tw.set_parallel(true)
		if String(entry.id) == id:
			tw.tween_property(node, "position:y", node.position.y - 46.0, 0.25) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(node, "modulate", Color(1, 1, 1, 0.0), 0.25).set_delay(0.12)
		else:
			tw.tween_property(node, "position", node.position + Vector2(90, -170), 0.32) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(node, "modulate:a", 0.0, 0.32)

	var tw2 := create_tween()
	tw2.tween_interval(0.34)
	tw2.tween_callback(func():
		visible = false
		_clear()
		picked.emit(id))

func _clear() -> void:
	for c in get_children():
		c.queue_free()
	_cards = []
	_dim = null
	_panel = null
	_tip = null
	_tip_lbl = null
