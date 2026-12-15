extends Control
## 单人玩法「连环压制」界面 —— 全部代码构建，风格沿用 2v2 的像素风。
##
## 结构：
##   main_layer   常驻（顶栏 / 左侧格子 / 右侧数据 / 对手 / 桌面 / 手牌 / 按钮）
##   draft_layer  选牌阶段（候选牌 + 开始）
##   overlay      祝福三选一 / 满格替换 / 看牌池 / 结算
##
## 规则全在 scripts/solo_mode.gd（纯逻辑），这里只负责画和点。

signal back_requested()

const Solo := preload("res://scripts/solo_mode.gd")
const CardScene := preload("res://scenes/card.tscn")

const W := 1920.0
const H := 1080.0
const HAND_CARD := Vector2(120, 168)
const TABLE_CARD := Vector2(110, 154)
const BACK_CARD := Vector2(44, 62)
const OFFER_CARD := Vector2(140, 196)

const C_BG := Color("#0f0d1a")
const C_TABLE := Color("#161229")
const C_TABLE_EDGE := Color("#2f2a4a")
const C_PANEL := Color("#151326")
const C_PANEL_EDGE := Color("#3b3560")
const C_GOLD := Color("#f2c14e")
const C_TEXT := Color("#f2f6ff")
const C_DIM := Color(1, 1, 1, 0.62)
const C_RED := Color("#ff9f8a")
const C_GREEN := Color("#8fe6b0")
const C_BLUE := Color("#7fb6ff")

const ICON_DIR := "res://assets/icons/solo/"
const SFX_DIR := "res://assets/sfx/"
const SFX_NAMES := ["shuffle", "deal", "play", "tick", "timeout", "win", "lose"]
const SETTINGS_PATH := "user://settings.cfg"
const RECORD_PATH := "user://solo_record.cfg"
const KIND_NAMES := {"resource": "资源", "output": "输出", "defense": "防御", "special": "特殊"}
const KIND_COLORS := {
	"resource": Color("#3f7f5c"),
	"output": Color("#8a6a2f"),
	"defense": Color("#3d5f86"),
	"special": Color("#6b4a86"),
}

var state
var ui_font: SystemFont
var picked := {}          # 选牌阶段选中的 id
var selected := {}        # 对局中选中的 id
var picked_ids: Array = []
var selected_order: Array = []
var hint_text := ""
var hint_timer := 0.0
var peek_left := 0.0
var blessed_game := -1
var total_takes := 0
var logs: Array = []

var n: Dictionary = {}    # 常驻节点
var slot_buttons: Array = []
var table_host: Control
var hand_host: Control
var back_host: Control
var offer_host: Control
var draft_layer: Control
var bless_layer: Control
var replace_layer: Control
var pool_layer: Control
var result_layer: Control
var bless_cards: Array = []
var replace_buttons: Array = []
var result_score: Label
var result_detail: Label
var pool_grid: Control
## 飞牌动画层与动画锁
var fx: Control
var anim_lock := false
var table_anim_from := Vector2.INF
var last_attack_key := ""
## 音效（和 2v2 共用 assets/sfx 与设置）
var sfx: Dictionary = {}
var sfx_enabled := true
var sfx_volume := 0.8
## 发牌动画起点（选牌阶段）与局数追踪
var offer_deal_from := Vector2.INF
var last_games := 0
## 祝福图标缓存
var icon_cache: Dictionary = {}
var slot_icons: Array = []
## 最高分记录（user://solo_record.cfg）
var best_score := 0
var best_games := 0
var new_record := false
var over_sound := false

# ------------------------------------------------------------------ 生命周期

func _ready() -> void:
	ui_font = SystemFont.new()
	ui_font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC",
		"Noto Sans CJK SC", "WenQuanYi Micro Hei", "sans-serif",
	])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build()
	_load_audio()
	_load_record()
	_new_run()

func _process(delta: float) -> void:
	if hint_timer > 0.0:
		hint_timer -= delta
		if hint_timer <= 0.0:
			hint_text = ""
			_render_hint()
	if peek_left > 0.0:
		peek_left -= delta
		if peek_left <= 0.0:
			_render_backs()

func _new_run() -> void:
	state = Solo.create_solo(0)
	picked = {}
	picked_ids = []
	selected = {}
	selected_order = []
	blessed_game = -1
	total_takes = 0
	logs = []
	peek_left = 0.0
	last_games = 0
	over_sound = false
	new_record = false
	offer_deal_from = Vector2(W * 0.5, 120)
	_hide_all_overlays()
	_play_sfx("shuffle")
	_sync()

# ------------------------------------------------------------------ 构建界面

func _build() -> void:
	var main := Control.new()
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(main)

	# 顶栏
	n["back"] = _mk_button(main, "返 回", Rect2(24, 16, 150, 58), Color("#2f2a4a"), Color("#e8e4ff"), 26)
	n["back"].pressed.connect(_on_back)
	n["title"] = _mk_label(main, "连 环 压 制", 44, C_GOLD, Rect2(560, 10, 800, 60), HORIZONTAL_ALIGNMENT_CENTER)
	n["settings"] = _mk_button(main, "设 置", Rect2(1744, 16, 150, 58), Color("#2f2a4a"), Color("#e8e4ff"), 26)
	n["settings"].pressed.connect(_on_settings)

	# 左侧：万能花色 / 看牌池 / 存储格 / 当前效果
	var trump_panel := _mk_panel(main, Rect2(20, 96, 232, 104))
	_mk_label(trump_panel, "万能花色", 20, C_DIM, Rect2(12, 8, 208, 26))
	n["trump"] = _mk_label(trump_panel, "—", 34, C_TEXT, Rect2(12, 38, 208, 52))
	n["pool_btn"] = _mk_button(main, "看牌池", Rect2(20, 212, 232, 50), Color("#24405c"), Color("#cfe6ff"), 24)
	n["pool_btn"].pressed.connect(_on_show_pool)
	slot_buttons = []
	for i in Solo.MAX_SLOTS:
		var b := _mk_button(main, "—", Rect2(20, 276 + i * 52, 232, 44), Color("#262238"), C_DIM, 22)
		b.pressed.connect(_on_slot_pressed.bind(i))
		slot_buttons.append(b)
		# 格子上也放一张小图标（文字居中，图标靠左）
		var slot_icon := TextureRect.new()
		slot_icon.position = Vector2(8, 6)
		slot_icon.size = Vector2(32, 32)
		slot_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(slot_icon)
		slot_icons.append(slot_icon)
	var eff_panel := _mk_panel(main, Rect2(20, 276 + Solo.MAX_SLOTS * 52 + 8, 232, 150))
	_mk_label(eff_panel, "当前效果", 20, C_DIM, Rect2(12, 8, 208, 26))
	n["effects"] = _mk_label(eff_panel, "", 20, C_TEXT, Rect2(12, 36, 208, 108))
	n["effects"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 右侧：数据（旧玩法专用；切换到天平玩法时整块替换为 duel_scale）
	var stats := _mk_panel(main, Rect2(1668, 96, 232, 470))
	var rows := ["分数", "局数", "轮次", "生命", "连击"]
	n["stats"] = []
	for i in rows.size():
		var y := 12 + i * 64
		_mk_label(stats, rows[i], 22, C_DIM, Rect2(12, y + 6, 100, 30))
		var v := _mk_label(stats, "0", 32, C_TEXT, Rect2(96, y, 128, 44), HORIZONTAL_ALIGNMENT_RIGHT)
		if rows[i] == "生命":
			v.add_theme_font_size_override("font_size", 26)
		n["stats"].append(v)
	var combo_panel := _mk_panel(main, Rect2(1668, 580, 232, 120))
	_mk_label(combo_panel, "最高连击 / 王牌", 18, C_DIM, Rect2(12, 6, 208, 24))
	n["extra"] = _mk_label(combo_panel, "", 20, C_TEXT, Rect2(12, 30, 208, 84))
	n["record"] = _mk_label(main, "最高分 0", 20, C_DIM, Rect2(1668, 716, 232, 30), HORIZONTAL_ALIGNMENT_CENTER)

	# 对手
	n["foe_label"] = _mk_label(main, "对手", 24, C_TEXT, Rect2(660, 150, 600, 30), HORIZONTAL_ALIGNMENT_CENTER)
	back_host = Control.new()
	back_host.position = Vector2(560, 182)
	back_host.size = Vector2(800, 70)
	main.add_child(back_host)

	# 桌面
	table_host = Control.new()
	table_host.position = Vector2(280, 330)
	table_host.size = Vector2(1360, 300)
	main.add_child(table_host)
	n["table_label"] = _mk_label(main, "", 22, C_DIM, Rect2(280, 300, 1360, 28), HORIZONTAL_ALIGNMENT_CENTER)
	n["discard_label"] = _mk_label(main, "弃牌堆 0", 18, C_DIM, Rect2(1450, 296, 190, 24), HORIZONTAL_ALIGNMENT_RIGHT)

	# 手牌
	hand_host = Control.new()
	hand_host.position = Vector2(240, 690)
	hand_host.size = Vector2(1440, 200)
	main.add_child(hand_host)

	# 提示
	n["hint"] = _mk_label(main, "", 24, C_DIM, Rect2(240, 900, 1440, 34), HORIZONTAL_ALIGNMENT_CENTER)

	# 按钮
	n["play"] = _mk_button(main, "出 牌", Rect2(600, 946, 240, 64), C_GOLD, Color("#1b1826"), 30)
	n["play"].pressed.connect(_on_play)
	n["pass"] = _mk_button(main, "弃牌过轮", Rect2(860, 946, 260, 64), Color("#2f2a4a"), Color("#e8e4ff"), 28)
	n["pass"].pressed.connect(_on_pass)
	n["take"] = _mk_button(main, "收 牌", Rect2(1140, 946, 240, 64), Color("#8a3f3a"), Color("#ffe0da"), 30)
	n["take"].pressed.connect(_on_take)
	n["ace"] = _mk_button(main, "王 牌", Rect2(1400, 946, 150, 64), Color("#6b4a86"), Color("#f0e6ff"), 26)
	n["ace"].pressed.connect(_on_ace)

	_build_draft_layer()
	_build_bless_layer()
	_build_replace_layer()
	_build_pool_layer()
	_build_result_layer()
	_add_fx_layer()

func _build_draft_layer() -> void:
	draft_layer = Control.new()
	draft_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	draft_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(draft_layer)

	_mk_label(draft_layer, "选牌阶段", 40, C_GOLD, Rect2(560, 96, 800, 50), HORIZONTAL_ALIGNMENT_CENTER)
	n["draft_hint"] = _mk_label(draft_layer, "", 26, C_TEXT, Rect2(460, 148, 1000, 34), HORIZONTAL_ALIGNMENT_CENTER)
	offer_host = Control.new()
	offer_host.position = Vector2(0, 0)
	offer_host.size = Vector2(W, H)
	offer_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draft_layer.add_child(offer_host)
	n["draft_start"] = _mk_button(draft_layer, "开 始", Rect2(860, 946, 200, 64), C_GOLD, Color("#1b1826"), 30)
	n["draft_start"].pressed.connect(_on_draft_start)

func _build_bless_layer() -> void:
	bless_layer = _mk_overlay()
	var panel := _mk_panel(bless_layer, Rect2(420, 190, 1080, 700))
	_mk_label(panel, "选 一 个 效 果", 42, C_GOLD, Rect2(0, 24, 1080, 56), HORIZONTAL_ALIGNMENT_CENTER)
	_mk_label(panel, "存进左侧格子，需要时点击使用", 22, C_DIM, Rect2(0, 82, 1080, 30), HORIZONTAL_ALIGNMENT_CENTER)
	bless_cards = []
	for i in 3:
		var card := Control.new()
		card.position = Vector2(40, 130 + i * 178)
		card.size = Vector2(1000, 164)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.add_child(card)
		var bg := Panel.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", _flat(Color("#211d3a"), Color("#3b3560"), 3))
		card.add_child(bg)
		# 像素图标（小正方形）：悬停放大、移开还原、按下缩小并压暗
		var wrap := Control.new()
		wrap.position = Vector2(18, 34)
		wrap.size = Vector2(96, 96)
		wrap.pivot_offset = Vector2(48, 48)
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(wrap)
		var icon := TextureRect.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(icon)

		var kind := _mk_label(card, "", 20, C_TEXT, Rect2(860, 10, 120, 26), HORIZONTAL_ALIGNMENT_RIGHT)
		var name_label := _mk_label(card, "", 32, C_TEXT, Rect2(130, 12, 700, 44))
		var desc := _mk_label(card, "", 22, C_DIM, Rect2(130, 62, 840, 84))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var button := Button.new()
		button.flat = true
		button.set_anchors_preset(Control.PRESET_FULL_RECT)
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.pressed.connect(_on_bless_pick.bind(i))
		button.mouse_entered.connect(_on_bless_hover.bind(i, true))
		button.mouse_exited.connect(_on_bless_hover.bind(i, false))
		button.button_down.connect(_on_bless_down.bind(i))
		button.button_up.connect(_on_bless_up.bind(i))
		card.add_child(button)
		bless_cards.append({
			"root": card, "kind": kind, "name": name_label, "desc": desc,
			"icon": icon, "wrap": wrap,
		})

func _build_replace_layer() -> void:
	replace_layer = _mk_overlay()
	var panel := _mk_panel(replace_layer, Rect2(480, 300, 960, 480))
	_mk_label(panel, "存储格满了", 36, C_GOLD, Rect2(0, 20, 960, 44), HORIZONTAL_ALIGNMENT_CENTER)
	n["replace_hint"] = _mk_label(panel, "", 22, C_DIM, Rect2(0, 68, 960, 30), HORIZONTAL_ALIGNMENT_CENTER)
	replace_buttons = []
	for i in Solo.MAX_SLOTS:
		var b := _mk_button(panel, "—", Rect2(60, 116 + i * 46, 840, 40), Color("#262238"), C_TEXT, 22)
		b.pressed.connect(_on_replace_pick.bind(i))
		replace_buttons.append(b)
	var cancel := _mk_button(panel, "取消（这次不要）", Rect2(340, 430, 280, 44), Color("#2f2a4a"), Color("#e8e4ff"), 22)
	cancel.pressed.connect(_on_replace_cancel)

func _build_pool_layer() -> void:
	pool_layer = _mk_overlay()
	var panel := _mk_panel(pool_layer, Rect2(300, 120, 1320, 840))
	_mk_label(panel, "牌 池", 40, C_GOLD, Rect2(0, 20, 1320, 50), HORIZONTAL_ALIGNMENT_CENTER)
	n["pool_hint"] = _mk_label(panel, "", 22, C_DIM, Rect2(0, 74, 1320, 30), HORIZONTAL_ALIGNMENT_CENTER)
	pool_grid = Control.new()
	pool_grid.position = Vector2(0, 120)
	pool_grid.size = Vector2(1320, 640)
	panel.add_child(pool_grid)
	var close := _mk_button(panel, "关 闭", Rect2(560, 770, 200, 50), Color("#2f2a4a"), Color("#e8e4ff"), 24)
	close.pressed.connect(_hide_all_overlays)

func _build_result_layer() -> void:
	result_layer = _mk_overlay()
	var panel := _mk_panel(result_layer, Rect2(540, 220, 840, 620))
	n["result_title"] = _mk_label(panel, "游 戏 结 束", 50, C_GOLD, Rect2(0, 30, 840, 64), HORIZONTAL_ALIGNMENT_CENTER)
	result_score = _mk_label(panel, "0", 96, C_TEXT, Rect2(0, 120, 840, 120), HORIZONTAL_ALIGNMENT_CENTER)
	n["result_grade"] = _mk_label(panel, "", 34, C_DIM, Rect2(0, 240, 840, 44), HORIZONTAL_ALIGNMENT_CENTER)
	result_detail = _mk_label(panel, "", 26, C_DIM, Rect2(0, 292, 840, 110), HORIZONTAL_ALIGNMENT_CENTER)
	var again := _mk_button(panel, "再 来 一 局", Rect2(120, 420, 280, 64), C_GOLD, Color("#1b1826"), 28)
	again.pressed.connect(_new_run)
	var back := _mk_button(panel, "回 到 主 菜 单", Rect2(440, 420, 280, 64), Color("#2f2a4a"), Color("#e8e4ff"), 28)
	back.pressed.connect(_on_back)

# ------------------------------------------------------------------ 小工具

func _mk_overlay() -> Control:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dim)
	add_child(layer)
	return layer

func _mk_panel(parent: Control, rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	parent.add_child(panel)
	return panel

func _flat(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(0)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 4
	s.shadow_offset = Vector2(4, 4)
	return s

func _mk_label(parent: Control, text: String, size: int, color: Color, rect: Rect2,
		align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ui_font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _mk_button(parent: Control, text: String, rect: Rect2, bg: Color, fg: Color,
		size: int = 26) -> Button:
	var button := Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", ui_font)
	button.add_theme_font_size_override("font_size", size)
	var normal := _flat(bg, bg.darkened(0.5), 3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.14)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.18)
	pressed.shadow_size = 0
	pressed.shadow_offset = Vector2(0, 0)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#262238")
	disabled.border_color = C_PANEL_EDGE
	disabled.shadow_size = 0
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(key, fg)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.28))
	parent.add_child(button)
	return button

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

# ------------------------------------------------------------------ 飞牌动画

## 动画层：盖在所有界面之上，只用来放飞行中的牌
func _add_fx_layer() -> void:
	fx = Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.z_index = 50
	add_child(fx)

func _to_local(container: Control, p: Vector2) -> Vector2:
	return p - container.get_global_position()

func _hand_anchor() -> Vector2:
	return hand_host.get_global_rect().get_center()

func _foe_anchor() -> Vector2:
	return back_host.get_global_rect().get_center()

## 弃牌堆位置（桌面右上角的小标记）
func _discard_anchor() -> Vector2:
	return Vector2(1556, 312)

## 桌面攻击牌的中心点（手牌压上来时落在这上面）
func _table_targets(count: int) -> Array:
	var step := TABLE_CARD.x + 16.0
	var total := step * count - 16.0
	var x0 := (table_host.size.x - total) * 0.5
	var y := (table_host.size.y - TABLE_CARD.y) * 0.5 + 24.0
	var base := table_host.get_global_position() + TABLE_CARD * 0.5
	var out: Array = []
	for i in count:
		out.append(base + Vector2(x0 + step * i, y))
	return out

## 一张牌从 from 飞到 to；fade_after >= 0 时飞到位后淡出并销毁
func _fly_card(data: Dictionary, from: Vector2, to: Vector2, size: Vector2,
		delay: float = 0.0, dur: float = 0.22, fade_after: float = -1.0) -> Control:
	var node := _mk_card(data, size, true)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(node)
	node.global_position = from - size * 0.5
	node.z_index = 300
	var tw := node.create_tween()
	tw.tween_property(node, "global_position", to - size * 0.5, dur) \
		.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if fade_after >= 0.0:
		tw.parallel().tween_property(node, "modulate:a", 0.0, 0.22).set_delay(delay + fade_after)
		tw.tween_callback(node.queue_free)
	return node

func _hand_global_pos(id: int) -> Vector2:
	for node in hand_host.get_children():
		if node.card_data.get("id", -1) == id:
			return node.get_global_rect().get_center()
	return _hand_anchor()

## 候选牌（选牌阶段）的全局中心
func _offer_global_pos(id: int) -> Vector2:
	for node in offer_host.get_children():
		if node.card_data.get("id", -1) == id:
			return node.get_global_rect().get_center()
	return Vector2(W * 0.5, 300)

func _table_globals() -> Array:
	var out: Array = []
	for node in table_host.get_children():
		out.append(node.get_global_rect().get_center())
	return out

## 桌面上一组牌飞向目标（收牌 → 手牌；弃牌/王牌 → 弃牌堆）
func _fly_table_to(target: Vector2, cards: Array, stagger: float = 0.03) -> void:
	var froms := _table_globals()
	for i in mini(froms.size(), cards.size()):
		_fly_card(cards[i], froms[i], target, TABLE_CARD, stagger * i, 0.36, 0.14)

func _attack_key() -> String:
	var ids: Array = []
	for c in Solo.attack_group(state):
		ids.append(str(c.id))
	return ",".join(PackedStringArray(ids))

## 桌面中心（全局坐标）
func _table_center_global() -> Vector2:
	return table_host.get_global_position() + table_host.size * 0.5

## 飘字：在全局坐标 pos 处升起并淡出
func _float_text(text: String, pos: Vector2, color: Color, size: int = 40,
		rise: float = 76.0, life: float = 0.8) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(360, 60)
	label.position = _to_local(fx, pos) - Vector2(180, 30)
	label.add_theme_font_override("font", ui_font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(label)
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y - rise, life) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "modulate:a", 0.0, life * 0.6).set_delay(life * 0.4)
	tw.chain().tween_callback(label.queue_free)

## 生命变化时让「生命」数字闪一下红
func _flash_life() -> void:
	var lbl: Label = n["stats"][3]
	lbl.add_theme_color_override("font_color", C_RED)
	var tw := lbl.create_tween()
	tw.tween_interval(0.18)
	tw.tween_callback(func(): lbl.add_theme_color_override("font_color", C_TEXT))

## 得分飘字 + 连击提示
func _pop_score(gain: int) -> void:
	if gain <= 0:
		return
	var p := _table_center_global() + Vector2(0, -20)
	_float_text("+%d" % gain, p, C_GOLD, 46, 84, 0.85)
	var lbl: Label = n["stats"][0]
	lbl.add_theme_color_override("font_color", C_GOLD)
	var tw := lbl.create_tween()
	tw.tween_interval(0.2)
	tw.tween_callback(func(): lbl.add_theme_color_override("font_color", C_TEXT))
	if state.streak >= 3:
		_float_text("%d 连击！" % state.streak, p + Vector2(0, -74), C_BLUE, 38, 70, 0.95)

# ------------------------------------------------------------------ 音效（和 2v2 共用）

func _load_audio() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sfx_enabled = bool(cfg.get_value("audio", "enabled", true))
		sfx_volume = clampf(float(cfg.get_value("audio", "volume", 0.8)), 0.0, 1.0)
	for name in SFX_NAMES:
		var player := AudioStreamPlayer.new()
		var path: String = SFX_DIR + str(name) + ".wav"
		var stream: AudioStream = null
		if FileAccess.file_exists(path) \
				and ClassDB.class_has_method("AudioStreamWAV", "load_from_file", true):
			stream = AudioStreamWAV.load_from_file(path)
		if stream == null and FileAccess.file_exists(path + ".import"):
			var res = load(path)
			if res is AudioStream:
				stream = res
		player.stream = stream
		add_child(player)
		sfx[name] = player
	_apply_audio()

func _apply_audio() -> void:
	for name in sfx:
		var player: AudioStreamPlayer = sfx[name]
		if not sfx_enabled:
			player.volume_db = -80.0
		else:
			player.volume_db = linear_to_db(maxf(sfx_volume, 0.001)) - 4.0

func _play_sfx(name: String) -> void:
	if not sfx_enabled or not sfx.has(name):
		return
	var player: AudioStreamPlayer = sfx[name]
	if player.stream != null:
		player.play()

func _hide_all_overlays() -> void:
	bless_layer.visible = false
	replace_layer.visible = false
	pool_layer.visible = false
	result_layer.visible = false

# ------------------------------------------------------------------ 状态同步

func _sync() -> void:
	if state.over and not over_sound:
		over_sound = true
		_play_sfx("lose")
	if state.games != last_games:
		last_games = state.games
		if state.games > 0:
			_play_sfx("tick")
			_float_text("第 %d 局完成  +5" % state.games,
				_table_center_global() + Vector2(0, -30), C_GREEN, 38, 72, 0.9)
			offer_deal_from = Vector2(W * 0.5, 120)
	_hide_all_overlays()
	if state.over:
		_show_result()
		return
	if state.phase == "draft":
		# 一局结束 → 按节奏给祝福（等飞牌动画结束再弹）
		if state.games > 0 and state.games != blessed_game and state.games % Solo.BLESS_EVERY == 0:
			if anim_lock:
				_render_all()
				return
			blessed_game = state.games
			_render_all()
			_show_blessings()
			return
		_render_all()
		return
	# 对局中：开局先给一个祝福（首局），之后每局结束给
	if state.phase == "play" and blessed_game == -1:
		if anim_lock:
			_render_all()
			return
		blessed_game = 0
		_render_all()
		_show_blessings()
		return
	# 对手该出牌就出牌（新的一组从对手位置飞进来）
	if state.attack.is_empty() and not state.foe.is_empty():
		var before := _attack_key()
		Solo.foe_attack(state)
		if state.attack.is_empty():
			pass
		elif _attack_key() != before:
			table_anim_from = _foe_anchor()
	if state.attack.is_empty() and state.foe.is_empty():
		Solo.check_end(state)
		if state.over:
			_show_result()
			return
		if state.phase == "draft":
			_sync()
			return
	_render_all()

func _render_all() -> void:
	var draft: bool = state.phase == "draft"
	draft_layer.visible = draft
	hand_host.visible = not draft
	n["play"].visible = not draft
	n["pass"].visible = not draft
	n["take"].visible = not draft
	n["ace"].visible = (not draft) and state.aces > 0
	n["hint"].visible = not draft
	n["table_label"].visible = not draft
	n["discard_label"].visible = not draft
	n["discard_label"].text = "弃牌堆 %d" % state.discard.size()
	table_host.visible = not draft
	n["trump"].text = "%s %s" % [Solo.SUIT_NAMES[state.trump_suit], Solo.SUIT_SYMBOLS[state.trump_suit]]
	n["stats"][0].text = str(state.score)
	n["stats"][1].text = str(state.games)
	n["stats"][2].text = str(state.round)
	n["stats"][3].text = _hearts()
	n["stats"][4].text = str(state.streak)
	var extra := "最高 %d · 王牌 %d" % [state.max_streak, state.aces]
	if state.max_life > 5:
		extra += " · 上限 %d" % state.max_life
	n["extra"].text = extra
	n["record"].text = "最高分 %d" % best_score
	n["foe_label"].text = "对手 · 手牌 %d 张" % state.foe.size()
	_render_slots()
	_render_effects()
	if draft:
		_render_draft()
	else:
		_render_hand()
		_render_table()
		_render_backs()
		_update_buttons()
		_render_hint()

func _hearts() -> String:
	var full := ""
	for i in maxi(0, state.life):
		full += "♥"
	return full

func _render_slots() -> void:
	for i in slot_buttons.size():
		var b: Button = slot_buttons[i]
		var id = state.slots[i] if i < state.slots.size() else null
		var icon: TextureRect = slot_icons[i] if i < slot_icons.size() else null
		if id == null:
			b.text = "空格 %d" % (i + 1)
			b.disabled = true
			if icon != null:
				icon.texture = null
				icon.visible = false
		else:
			var def := Solo.blessing_def(String(id))
			b.text = def.get("name", id) if not def.is_empty() else String(id)
			b.disabled = false
			if icon != null:
				var tex := _icon_for(String(id))
				icon.texture = tex
				icon.visible = tex != null

func _render_effects() -> void:
	var parts: Array = []
	for id in state.owned:
		var def := Solo.blessing_def(String(id))
		if not def.is_empty():
			parts.append(def.name)
	n["effects"].text = "· " + "  · ".join(PackedStringArray(parts)) if not parts.is_empty() else "（无）"

# ------------------------------------------------------------------ 选牌阶段

func _render_draft() -> void:
	_clear(offer_host)
	var need := Solo.HAND_SIZE + Solo.bonus_hand(state)
	n["draft_hint"].text = "选 %d 张牌（已选 %d）· 万能花色 %s" % [
		need, picked_ids.size(), Solo.SUIT_NAMES[state.trump_suit]]
	n["draft_start"].disabled = picked_ids.size() != need
	var offer: Array = state.offer
	var per_row := 6
	var from := offer_deal_from
	offer_deal_from = Vector2.INF
	for i in offer.size():
		var card: Dictionary = offer[i]
		var row := int(i / per_row)
		var col := i % per_row
		var count := mini(per_row, offer.size() - row * per_row)
		var total_w := count * OFFER_CARD.x + (count - 1) * 16
		var x0 := (W - total_w) * 0.5
		var node := _mk_card(card, OFFER_CARD, true)
		var target := Vector2(x0 + col * (OFFER_CARD.x + 16), 210 + row * (OFFER_CARD.y + 18))
		node.selected = picked.has(card.id)
		node.pressed.connect(_on_offer_pressed.bind(card))
		offer_host.add_child(node)
		if from != Vector2.INF:
			# 发牌：从牌堆位置飞到候选位（和 2v2 开局发牌一样）
			node.position = _to_local(offer_host, from) - OFFER_CARD * 0.5 + Vector2(i * 6.0, -6.0)
			var tw := node.create_tween()
			tw.tween_property(node, "position", target, 0.26) \
				.set_delay(0.025 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			node.position = target
	n["draft_start"].visible = true

func _on_offer_pressed(_node: Control, card: Dictionary) -> void:
	if anim_lock:
		return
	var need := Solo.HAND_SIZE + Solo.bonus_hand(state)
	if picked.has(card.id):
		picked.erase(card.id)
		picked_ids.erase(card.id)
	elif picked_ids.size() < need:
		picked[card.id] = true
		picked_ids.append(card.id)
	_render_draft()

func _on_draft_start() -> void:
	if anim_lock:
		return
	if picked_ids.size() != Solo.HAND_SIZE + Solo.bonus_hand(state):
		return
	var sources := {}
	for id in picked_ids:
		sources[int(id)] = _offer_global_pos(int(id))
	anim_lock = true
	if not Solo.draft_hand(state, picked_ids):
		anim_lock = false
		return
	picked = {}
	picked_ids = []
	_sync()
	_play_sfx("deal")
	# 手牌：从候选位飞到手上
	var hand_nodes := hand_host.get_children()
	var targets: Array = []
	for node in hand_nodes:
		node.modulate.a = 0.0
		targets.append(node.get_global_rect().get_center())
	for i in hand_nodes.size():
		var c: Dictionary = hand_nodes[i].card_data
		var from: Vector2 = sources.get(int(c.id), Vector2(W * 0.5, 300))
		_fly_card(c, from, targets[i], HAND_CARD, 0.03 * i, 0.28, 0.26)
	# 对手牌背：从牌堆位置飞进对手区
	var back_nodes := back_host.get_children()
	for i in back_nodes.size():
		var node = back_nodes[i]
		node.modulate.a = 0.0
		var to: Vector2 = node.get_global_rect().get_center()
		var fly := CardScene.instantiate()
		fly.card_size = BACK_CARD
		fly.suit = 0
		fly.face_up = false
		fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx.add_child(fly)
		fly.global_position = Vector2(W * 0.5, 120) - BACK_CARD * 0.5
		var tw: Tween = fly.create_tween()
		tw.tween_property(fly, "global_position", to - BACK_CARD * 0.5, 0.28) \
			.set_delay(0.03 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_callback(fly.queue_free)
	await get_tree().create_timer(0.42 + 0.03 * hand_nodes.size()).timeout
	for node in hand_nodes:
		node.modulate.a = 1.0
	for node in back_nodes:
		node.modulate.a = 1.0
	anim_lock = false
	_sync()

# ------------------------------------------------------------------ 对局

func _mk_card(card: Dictionary, size: Vector2, face_up: bool) -> Control:
	var node := CardScene.instantiate()
	node.card_size = size
	node.suit = card.suit
	node.rank = card.rank
	node.card_data = card
	node.trump_suit = state.trump_suit
	node.face_up = face_up
	return node

func _render_hand() -> void:
	_clear(hand_host)
	var hand: Array = Solo.sort_hand(state.hand, state.trump_suit)
	var count := hand.size()
	if count == 0:
		return
	var step := minf(HAND_CARD.x + 12.0, (hand_host.size.x - HAND_CARD.x) / maxf(1.0, count - 1))
	var total := HAND_CARD.x + step * (count - 1)
	var x0 := (hand_host.size.x - total) * 0.5
	for i in count:
		var card: Dictionary = hand[i]
		var node := _mk_card(card, HAND_CARD, true)
		node.position = Vector2(x0 + step * i, 0)
		node.selected = selected.has(card.id)
		node.pressed.connect(_on_hand_pressed.bind(card))
		hand_host.add_child(node)

func _on_hand_pressed(_node: Control, card: Dictionary) -> void:
	if anim_lock:
		return
	if state.phase != "play":
		return
	var group := Solo.attack_group(state)
	if group.is_empty():
		return
	if selected.has(card.id):
		selected.erase(card.id)
		selected_order.erase(card.id)
	elif selected_order.size() < group.size():
		selected[card.id] = true
		selected_order.append(card.id)
	_render_hand()
	_update_buttons()
	_render_hint()

func _render_table() -> void:
	_clear(table_host)
	var group: Array = Solo.attack_group(state)
	var from := table_anim_from
	table_anim_from = Vector2.INF
	if group.is_empty():
		n["table_label"].text = ""
		return
	var step := TABLE_CARD.x + 16.0
	var total := step * group.size() - 16.0
	var x0 := (table_host.size.x - total) * 0.5
	var y := (table_host.size.y - TABLE_CARD.y) * 0.5
	for i in group.size():
		var node := _mk_card(group[i], TABLE_CARD, true)
		var target := Vector2(x0 + step * i, y)
		table_host.add_child(node)
		if from != Vector2.INF:
			# 从对手位置飞进来（和 2v2 的 AI 出牌一样）
			node.position = _to_local(table_host, from) - TABLE_CARD * 0.5 + Vector2(i * 10.0, -8.0)
			node.z_index = 200 + i
			var tw := node.create_tween()
			tw.tween_property(node, "position", target, 0.22) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			node.position = target
	n["table_label"].text = "桌面：%d 张一组 · 需要 %d 张手牌压住" % [group.size(), group.size()]

func _render_backs() -> void:
	_clear(back_host)
	if peek_left > 0.0:
		var hand: Array = Solo.sort_hand(state.foe, state.trump_suit)
		var step := BACK_CARD.x + 6.0
		var total := step * hand.size()
		var x0 := (back_host.size.x - total) * 0.5
		for i in hand.size():
			var node := _mk_card(hand[i], BACK_CARD, true)
			node.position = Vector2(x0 + step * i, 0)
			back_host.add_child(node)
		n["foe_label"].text = "对手 · 看牌中（%d 张）" % hand.size()
		return
	var count := mini(state.foe.size(), 10)
	var step := BACK_CARD.x + 6.0
	var total := step * count
	var x0 := (back_host.size.x - total) * 0.5
	for i in count:
		var node := CardScene.instantiate()
		node.card_size = BACK_CARD
		node.suit = 0
		node.face_up = false
		node.position = Vector2(x0 + step * i, 0)
		back_host.add_child(node)

func _update_buttons() -> void:
	var group := Solo.attack_group(state)
	var can_play := not group.is_empty() and Solo.can_cover(state, selected_order)
	n["play"].disabled = not can_play
	n["pass"].disabled = selected_order.size() != 1
	n["take"].disabled = group.is_empty()
	n["ace"].disabled = state.aces <= 0

func _render_hint() -> void:
	if hint_text != "":
		n["hint"].text = hint_text
		return
	var group := Solo.attack_group(state)
	if group.is_empty():
		n["hint"].text = ""
		return
	if Solo.can_cover(state, selected_order):
		n["hint"].text = "选中 %d 张，可以压住这 %d 张" % [selected_order.size(), group.size()]
	elif selected_order.size() == 0:
		n["hint"].text = "选 %d 张手牌，一次压住这一组" % group.size()
	elif selected_order.size() < group.size():
		n["hint"].text = "还差 %d 张，或换几张能压住的牌" % (group.size() - selected_order.size())
	else:
		n["hint"].text = "这 %d 张压不住，换几张能压住的试试" % selected_order.size()

func _flash(text: String) -> void:
	hint_text = text
	hint_timer = 2.4
	_render_hint()

func _after_action() -> void:
	selected = {}
	selected_order = []
	_sync()

func _on_play() -> void:
	if anim_lock:
		return
	var ids := selected_order.duplicate()
	var group := Solo.attack_group(state)
	if group.is_empty() or not Solo.can_cover(state, ids):
		_flash("这 %d 张压不住，换一组试试" % ids.size())
		return
	anim_lock = true
	_play_sfx("play")
	# 选中的手牌从手里飞到桌面上（和 2v2 出牌一样）
	var cards: Array = []
	var froms: Array = []
	for id in ids:
		froms.append(_hand_global_pos(int(id)))
		for c in state.hand:
			if c.id == int(id):
				cards.append(c)
	var targets := _table_targets(group.size())
	var flown: Array = []
	for i in cards.size():
		flown.append(_fly_card(cards[i], froms[i], targets[i], TABLE_CARD, 0.02 * i, 0.22))
	for node in hand_host.get_children():
		if ids.has(int(node.card_data.get("id", -1))):
			node.visible = false
	await get_tree().create_timer(0.26).timeout
	var score0: int = int(state.score)
	if Solo.suppress(state, ids):
		_after_action()
		_pop_score(state.score - score0)
	# 压住的牌跟着进弃牌堆：淡出销毁，别留在桌面上
	for node in flown:
		if is_instance_valid(node):
			var tw: Tween = node.create_tween()
			tw.tween_property(node, "modulate:a", 0.0, 0.18)
			tw.tween_callback(node.queue_free)
	anim_lock = false
	_sync()

func _on_take() -> void:
	if anim_lock:
		return
	var group := Solo.attack_group(state)
	if group.is_empty():
		return
	anim_lock = true
	_play_sfx("play")
	var froms := _table_globals()
	var life0: int = int(state.life)
	if Solo.take_cards(state):
		total_takes += 1
	_after_action()
	if state.life < life0:
		_float_text("-%d ♥" % (life0 - state.life), _hand_anchor() + Vector2(0, -46), C_RED, 42, 70, 0.8)
		_flash_life()
	# 桌面这组牌飞进手里（和 2v2 包牌一样）
	var target := _hand_anchor()
	for i in mini(froms.size(), group.size()):
		_fly_card(group[i], froms[i], target, TABLE_CARD, 0.03 * i, 0.36, 0.16)
	await get_tree().create_timer(0.42 + 0.03 * group.size()).timeout
	anim_lock = false
	_sync()

func _on_pass() -> void:
	if anim_lock:
		return
	if selected_order.size() > 1:
		_flash("弃牌过轮只用选一张牌弃掉")
		return
	if selected_order.size() == 0:
		_flash("先选一张要弃掉的牌")
		return
	anim_lock = true
	_play_sfx("play")
	var group := Solo.attack_group(state)
	var froms := _table_globals()
	var id := int(selected_order[0])
	var card := {}
	for c in state.hand:
		if c.id == id:
			card = c
	var from := _hand_global_pos(id)
	var life0: int = int(state.life)
	if Solo.pass_round(state, id):
		_after_action()
		if state.life < life0:
			_float_text("-%d ♥" % (life0 - state.life), _hand_anchor() + Vector2(0, -46), C_RED, 42, 70, 0.8)
			_flash_life()
		var target := _discard_anchor()
		if not card.is_empty():
			_fly_card(card, from, target, TABLE_CARD, 0.0, 0.30, 0.10)
		for i in mini(froms.size(), group.size()):
			_fly_card(group[i], froms[i], target, TABLE_CARD, 0.06 + 0.03 * i, 0.30, 0.12)
	await get_tree().create_timer(0.5).timeout
	anim_lock = false
	_sync()

func _on_ace() -> void:
	if anim_lock:
		return
	var group := Solo.attack_group(state)
	var froms := _table_globals()
	anim_lock = true
	_play_sfx("play")
	var score0: int = int(state.score)
	if Solo.play_ace(state):
		_after_action()
		_pop_score(state.score - score0)
		var target := _discard_anchor()
		for i in mini(froms.size(), group.size()):
			_fly_card(group[i], froms[i], target, TABLE_CARD, 0.03 * i, 0.32, 0.12)
	await get_tree().create_timer(0.45).timeout
	anim_lock = false
	_sync()

# ------------------------------------------------------------------ 存储格

func _on_slot_pressed(index: int) -> void:
	if anim_lock:
		return
	var id = state.slots[index] if index < state.slots.size() else null
	if id == null:
		return
	if state.phase == "draft" and not Solo.DRAFT_USABLE.has(id):
		_flash("这个效果要在对局中使用")
		return
	var target := int(selected_order[0]) if selected_order.size() > 0 else -1
	if id == "peek":
		peek_left = 5.0
	if Solo.use_slot(state, index, target, selected_order):
		_play_sfx("shuffle" if String(id) == "shuffle" else "tick")
		_render_all()
	else:
		_flash("现在用不了这个效果")

# ------------------------------------------------------------------ 祝福 / 满格替换

var pending_blessing := ""

func _show_blessings() -> void:
	bless_layer.visible = true
	_play_sfx("tick")
	var picks: Array = Solo.roll_blessings(state)
	for i in bless_cards.size():
		var entry: Dictionary = bless_cards[i]
		if i >= picks.size():
			entry.root.visible = false
			continue
		entry.root.visible = true
		var def := Solo.blessing_def(String(picks[i]))
		var kind: String = def.get("kind", "resource")
		entry.kind.text = String(KIND_NAMES.get(kind, kind))
		entry.kind.add_theme_color_override("font_color", KIND_COLORS.get(kind, C_DIM))
		entry.name.text = def.get("name", picks[i])
		entry.desc.text = def.get("desc", "")
		entry.root.set_meta("bless_id", picks[i])
		# 图标：找不到就隐藏，名字/描述照常显示
		var tex := _icon_for(String(picks[i]))
		entry.icon.texture = tex
		entry.icon.visible = tex != null
		entry.wrap.scale = Vector2.ONE
		entry.icon.modulate = Color.WHITE

## 图标加载：优先用编辑器导入的纹理，没有就运行时直接读 PNG
func _icon_for(id: String) -> Texture2D:
	if icon_cache.has(id):
		return icon_cache[id]
	var path := ICON_DIR + id + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res
	if tex == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	icon_cache[id] = tex
	return tex

func _tween_icon(entry: Dictionary, target: Vector2, color: Color) -> void:
	var wrap: Control = entry.wrap
	var icon: TextureRect = entry.icon
	var tw := wrap.create_tween()
	tw.tween_property(wrap, "scale", target, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var tw2 := icon.create_tween()
	tw2.tween_property(icon, "modulate", color, 0.10)

func _on_bless_hover(index: int, inside: bool) -> void:
	var entry: Dictionary = bless_cards[index]
	if not entry.root.visible:
		return
	_tween_icon(entry, Vector2(1.15, 1.15) if inside else Vector2.ONE, Color.WHITE)

func _on_bless_down(index: int) -> void:
	var entry: Dictionary = bless_cards[index]
	if not entry.root.visible:
		return
	_tween_icon(entry, Vector2(0.9, 0.9), Color(0.72, 0.72, 0.72))

func _on_bless_up(index: int) -> void:
	var entry: Dictionary = bless_cards[index]
	if not entry.root.visible:
		return
	_tween_icon(entry, Vector2(1.15, 1.15), Color.WHITE)

func _on_bless_pick(index: int) -> void:
	var entry: Dictionary = bless_cards[index]
	if not entry.root.visible:
		return
	var id := String(entry.root.get_meta("bless_id", ""))
	if id == "":
		return
	if Solo.store_blessing(state, id):
		_play_sfx("tick")
		bless_layer.visible = false
		_sync()
		return
	# 存储格满了：让玩家挑替换哪一格
	pending_blessing = id
	var def := Solo.blessing_def(id)
	n["replace_hint"].text = "用【%s】替换哪一格？" % def.get("name", id)
	for i in replace_buttons.size():
		var b: Button = replace_buttons[i]
		var sid = state.slots[i] if i < state.slots.size() else null
		if sid == null:
			b.visible = false
			continue
		b.visible = true
		var sdef := Solo.blessing_def(String(sid))
		b.text = "%d. %s" % [i + 1, sdef.get("name", sid)]
	replace_layer.visible = true

func _on_replace_pick(index: int) -> void:
	if pending_blessing != "" and Solo.store_blessing(state, pending_blessing, index):
		pending_blessing = ""
		replace_layer.visible = false
		bless_layer.visible = false
		_sync()

func _on_replace_cancel() -> void:
	pending_blessing = ""
	replace_layer.visible = false
	bless_layer.visible = false
	_sync()

# ------------------------------------------------------------------ 牌池 / 结算

func _on_show_pool() -> void:
	_play_sfx("tick")
	pool_layer.visible = true
	_clear(pool_grid)
	n["pool_hint"].text = "牌池 %d 张 · 弃牌堆 %d 张 · 手牌 %d 张" % [
		state.pool.size(), state.discard.size(), state.hand.size()]
	var cards: Array = Solo.sort_hand(state.pool, state.trump_suit)
	var per_row := 8
	for i in cards.size():
		var row := int(i / per_row)
		var col := i % per_row
		var node := _mk_card(cards[i], Vector2(88, 124), true)
		node.position = Vector2(40 + col * 160, 20 + row * 150)
		pool_grid.add_child(node)

func _show_result() -> void:
	_hide_all_overlays()
	result_layer.visible = true
	new_record = state.score > best_score
	if new_record:
		best_score = state.score
		best_games = maxi(best_games, state.games)
		_save_record()
	result_score.text = str(state.score)
	n["record"].text = "最高分 %d" % best_score
	var grade := "D"
	var gcolor := C_DIM
	if state.score >= 170:
		grade = "S"
		gcolor = C_GOLD
	elif state.score >= 100:
		grade = "A"
		gcolor = C_GREEN
	elif state.score >= 60:
		grade = "B"
		gcolor = C_BLUE
	elif state.score >= 30:
		grade = "C"
		gcolor = C_TEXT
	n["result_grade"].text = "评级 %s" % grade
	n["result_grade"].add_theme_color_override("font_color", gcolor)
	var rec := "新纪录！" if new_record else "最高分 %d" % best_score
	result_detail.text = "打了 %d 局 · 最高连击 %d · 收牌 %d 次\n%s · 万能花色 %s" % [
		state.games, state.max_streak, total_takes, rec, Solo.SUIT_NAMES[state.trump_suit]]

func _load_record() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(RECORD_PATH) == OK:
		best_score = int(cfg.get_value("solo", "best_score", 0))
		best_games = int(cfg.get_value("solo", "best_games", 0))

func _save_record() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RECORD_PATH)
	cfg.set_value("solo", "best_score", best_score)
	cfg.set_value("solo", "best_games", best_games)
	cfg.save(RECORD_PATH)

# ------------------------------------------------------------------ 菜单

func _on_back() -> void:
	back_requested.emit()

func _on_settings() -> void:
	_flash("单人模式暂时没有单独设置，改主菜单的设置即可")
