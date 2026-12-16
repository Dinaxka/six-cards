extends Control

signal back_requested
## 「天平」决斗界面 —— 总装版。
## 规则在 scripts/duel_mode.gd，这里只负责画和点。
## 动效参数沿用现有对局：0.22s Cubic EaseOut。

const Duel := preload("res://scripts/duel_mode.gd")
const CardScene := preload("res://scenes/card.tscn")
const ScaleW := preload("res://scripts/duel_scale.gd")
const EffectPanel := preload("res://scripts/duel_effect_panel.gd")
const Fx := preload("res://scripts/duel_effects.gd")
const IconW := preload("res://scripts/duel_icon.gd")
const Surgery := preload("res://scripts/duel_surgery.gd")
const PixelButton := preload("res://scripts/pixel_button_skin.gd")

const W := 1920.0
const H := 1080.0
const CFG_FX := "res://assets/sfx/"
const SFX_NAMES := ["shuffle", "deal", "play", "tick", "ding", "timeout", "win", "lose"]
const RECORD_PATH := "user://duel_record.cfg"
const HAND_CARD := Vector2(112, 156)
## 调试：自动打谱（验证用，正式版置 false）
const DEBUG_AUTO := false
const TABLE_CARD := Vector2(96, 134)
const OFFER_CARD := Vector2(116, 162)
const DRAFT_COLS := 5
const BACK_CARD := Vector2(38, 53)

const C_BG := Color("#0f0d1a")
const C_TABLE := Color("#161229")
const C_TABLE_EDGE := Color("#2f2a4a")
const C_EDGE := Color("#2f2a4a")
const C_PANEL := Color("#151326")
const C_PANEL_EDGE := Color("#3b3560")
const C_GOLD := Color("#f2c14e")
const C_TEXT := Color("#f2f6ff")
const C_DIM := Color(1, 1, 1, 0.6)
const C_RED := Color("#ff9f8a")
const C_CYAN := Color("#7fb6ff")
## 改造目标手牌的选中框颜色（与普通选中的青色区分开）
const C_TARGET := Color("#ff7bd5")

var state
var seed_value := 0
var sel := {}
var draft_sel := {}
var logs: Array = []
var ai_delay := 0.0
var anim_lock := false
var result_shown := false
var targeting := false
var sfx: Dictionary = {}
var b_surgery: Button
var foe_pile: Dictionary = {}
var player_pile: Dictionary = {}
var discard_pile: Dictionary = {}
var deck_panel: Panel
var deck_label: Label
var seed_edit: LineEdit
var seed_btn: Button
var last_hand := 0
var last_games := 0
var result_dim: ColorRect
var result_panel: Panel
var settle_layer: Control
var settle_lbl: Label
var eff_host: Control
var fx_tip: Panel
var fx_tip_lbl: Label
var manual_target := ""
var draft_event: Label
var draft_event_bg: Panel

var hand_host: Control
var fx: Control
var table_host: Control
var foe_host: Control
var draft_layer: Control
var draft_host: Control
var draft_count: Label
var draft_ok: Button
var discard_pick_layer: Control = null
var last_pointer := 0            # 上一次的指针值（变化时做高亮 + 叮）
var surgery_target_id := -1      # 改造模式里第一下选中的手牌 id
var log_text: RichTextLabel
var status: Label
var b_play: Button
var b_end: Button
var b_take: Button
var scale_w
var panel
var trump_lbl: Label
var eff_lbl: Label
var log_panel: Panel

static var chosen_seed := 0     # 0 = 进入/重开时自动随机；>0 = 玩家指定的种子

func _ready() -> void:
	size = Vector2(W, H)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	seed_value = chosen_seed if chosen_seed > 0 else _roll_seed()
	_load_audio()
	_build()
	_start_run()

func _load_audio() -> void:
	for nm in SFX_NAMES:
		var player := AudioStreamPlayer.new()
		var path: String = CFG_FX + str(nm) + ".wav"
		var stream: AudioStream = null
		if FileAccess.file_exists(path) and ClassDB.class_has_method("AudioStreamWAV", "load_from_file", true):
			stream = AudioStreamWAV.load_from_file(path)
		if stream == null and FileAccess.file_exists(path + ".import"):
			var res = load(path)
			if res is AudioStream:
				stream = res
		player.stream = stream
		player.volume_db = -4.0
		add_child(player)
		sfx[nm] = player

func _play_sfx(nm: String) -> void:
	var p = sfx.get(nm)
	if p != null and p.stream != null:
		p.play()

# ------------------------------------------------------------------ 搭建

func _draw() -> void:
	# 与 2v2 同一套：深色底 + 40px 棋盘格 + 4px 桌面描边 + 四角金色装饰
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0f0d1a"))
	var cell := 40.0
	var tint := Color(1, 1, 1, 0.012)
	for gx in int(size.x / cell):
		for gy in int(size.y / cell):
			if (gx + gy) % 2 == 0:
				draw_rect(Rect2(gx * cell, gy * cell, cell, cell), tint)
	var table := Rect2(Vector2(280, 300), Vector2(1360, 330))
	draw_rect(table, Color("#161229"))
	draw_rect(table, Color("#2f2a4a"), false, 4.0)
	var corner := Color("#f2c14e")
	for off in [Vector2(0, 0), Vector2(table.size.x, 0), Vector2(0, table.size.y), Vector2(table.size.x, table.size.y)]:
		draw_rect(Rect2(table.position + off - Vector2(8, 8), Vector2(16, 16)), corner)

func _build() -> void:
	# 背景与牌桌由 _draw() 绘制（与 2v2 同一套：棋盘格 + 4px 描边 + 四角金饰）

	# 顶栏：沿用旧版布局
	var top_title := _label("天 平 压 制", 44, C_GOLD)
	top_title.position = Vector2(560, 10)
	top_title.size = Vector2(800, 60)
	top_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	top_title.add_theme_constant_override("shadow_offset_x", 3)
	top_title.add_theme_constant_override("shadow_offset_y", 3)
	add_child(top_title)
	var back := _button("返 回", Vector2(24, 16), 150, null)
	back.size = Vector2(150, 58)
	back.visible = true
	back.pressed.connect(_on_back_to_menu)
	var settings := _button("设 置", Vector2(1744, 16), 150, null)
	settings.size = Vector2(150, 58)
	settings.visible = true
	# 右上角「设置」左侧的「返回主菜单」
	var back_menu := _button("返回主菜单", Vector2(1584, 16), 150, null)
	back_menu.size = Vector2(150, 58)
	back_menu.visible = true
	back_menu.pressed.connect(_on_back_to_menu)

	# 左侧栏：万能花色 / 本局效果（沿用旧版三段式布局）
	var trump_panel := Panel.new()
	trump_panel.position = Vector2(20, 96)
	trump_panel.size = Vector2(232, 104)
	trump_panel.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	add_child(trump_panel)
	var tr_title := _label("万能花色", 20, C_DIM)
	tr_title.position = Vector2(12, 8)
	tr_title.size = Vector2(208, 26)
	trump_panel.add_child(tr_title)
	trump_lbl = _label("—", 34, C_TEXT)
	trump_lbl.position = Vector2(12, 38)
	trump_lbl.size = Vector2(208, 52)
	trump_panel.add_child(trump_lbl)

	var eff_panel := Panel.new()
	eff_panel.position = Vector2(20, 212)
	eff_panel.size = Vector2(232, 300)
	eff_panel.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	add_child(eff_panel)
	var ef_title := _label("本局效果", 20, C_DIM)
	ef_title.position = Vector2(12, 8)
	ef_title.size = Vector2(208, 26)
	eff_panel.add_child(ef_title)
	eff_host = Control.new()
	eff_host.position = Vector2(12, 38)
	eff_host.size = Vector2(208, 250)
	eff_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eff_panel.add_child(eff_host)

	status = _label("", 26, C_TEXT)
	status.position = Vector2(560, 72)
	status.size = Vector2(800, 30)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(status)

	var seed_lbl := _label("种子", 20, C_DIM)
	seed_lbl.position = Vector2(1108, 24)
	seed_lbl.size = Vector2(80, 30)
	add_child(seed_lbl)
	seed_edit = LineEdit.new()
	seed_edit.position = Vector2(1188, 22)
	seed_edit.size = Vector2(180, 36)
	seed_edit.text = str(seed_value)
	seed_edit.add_theme_font_size_override("font_size", 20)
	seed_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	seed_edit.tooltip_text = "输入种子后点「确认」或回车，按该种子从选牌重开"
	seed_edit.text_submitted.connect(_on_seed_submitted)
	add_child(seed_edit)
	seed_btn = _button("随 机", Vector2(1380, 22), 86, null)
	seed_btn.size = Vector2(86, 36)
	seed_btn.visible = true
	seed_btn.add_theme_font_size_override("font_size", 20)
	seed_btn.pressed.connect(_on_seed_btn)
	seed_edit.text_changed.connect(_on_seed_text_changed)

	foe_host = Control.new()
	foe_host.position = Vector2(560, 182)
	foe_host.size = Vector2(800, 70)
	add_child(foe_host)

	table_host = Control.new()
	table_host.position = Vector2(280, 330)
	table_host.size = Vector2(1360, 300)
	add_child(table_host)

	hand_host = Control.new()
	hand_host.position = Vector2(240, 690)
	hand_host.size = Vector2(1440, 200)
	add_child(hand_host)

	scale_w = ScaleW.new()
	scale_w.position = Vector2(1668, 96)
	scale_w.size = Vector2(92, 700)
	add_child(scale_w)

	foe_pile = _mk_pile(Vector2(264, 34), "对手牌池")
	player_pile = _mk_pile(Vector2(24, 872), "牌池")
	discard_pile = _mk_pile(Vector2(1596, 872), "弃牌堆")
	# 悬停牌池 → 展开总牌组（含已改造/已删除的牌）
	player_pile.host.mouse_filter = Control.MOUSE_FILTER_STOP
	player_pile.host.mouse_entered.connect(_on_deck_hover.bind(true))
	player_pile.host.mouse_exited.connect(_on_deck_hover.bind(false))
	deck_panel = Panel.new()
	deck_panel.position = Vector2(340, 560)
	deck_panel.size = Vector2(520, 320)
	deck_panel.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	deck_panel.visible = false
	deck_panel.z_index = 500
	add_child(deck_panel)
	deck_label = _label("", 20, C_TEXT)
	deck_label.position = Vector2(16, 14)
	deck_label.size = Vector2(488, 292)
	deck_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_panel.add_child(deck_label)

	log_panel = Panel.new()
	log_panel.position = Vector2(20, 524)
	log_panel.size = Vector2(232, 300)
	log_panel.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	add_child(log_panel)

	# 效果图标的悬停说明
	fx_tip = Panel.new()
	fx_tip.position = Vector2(260, 214)
	fx_tip.size = Vector2(320, 132)
	fx_tip.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	fx_tip.visible = false
	fx_tip.z_index = 600
	fx_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_tip)
	fx_tip_lbl = _label("", 20, C_TEXT)
	fx_tip_lbl.position = Vector2(14, 10)
	fx_tip_lbl.size = Vector2(292, 112)
	fx_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fx_tip.add_child(fx_tip_lbl)
	var log_title := _label("日志", 20, C_DIM)
	log_title.position = Vector2(12, 8)
	log_title.size = Vector2(208, 26)
	log_panel.add_child(log_title)
	log_text = RichTextLabel.new()
	log_text.position = Vector2(12, 36)
	log_text.size = Vector2(208, 252)
	log_text.bbcode_enabled = true
	log_text.scroll_following = true
	log_text.add_theme_font_size_override("normal_font_size", 17)
	log_text.add_theme_color_override("default_color", C_DIM)
	log_panel.add_child(log_text)

	b_play = _button("出牌", Vector2(940, 930), 220)
	b_play.pressed.connect(_on_play)
	b_take = _button("不出", Vector2(1200, 930), 220)
	b_take.pressed.connect(_on_pass)
	b_surgery = _button("改 造", Vector2(700, 930), 200, null)
	b_surgery.pressed.connect(_on_surgery)

	draft_layer = Control.new()
	draft_layer.position = Vector2.ZERO
	draft_layer.size = Vector2(W, H)
	draft_layer.visible = false
	draft_layer.z_index = 900
	add_child(draft_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.size = Vector2(W, H)
	draft_layer.add_child(dim)
	var title := _label("从 15 张里选 6 张当开局手牌", 36, C_TEXT)
	title.position = Vector2(0, 120)
	title.size = Vector2(W, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	draft_layer.add_child(title)
	# 本局随机事件：选牌界面顶部大字提示（带底板，避免和顶栏文字叠在一起）
	draft_event_bg = Panel.new()
	draft_event_bg.position = Vector2(470, 40)
	draft_event_bg.size = Vector2(980, 64)
	draft_event_bg.add_theme_stylebox_override("panel", _flat(Color("#1b1830"), C_PANEL_EDGE, 3))
	draft_event_bg.visible = false
	draft_layer.add_child(draft_event_bg)
	draft_event = _label("", 34, C_GOLD)
	draft_event.position = Vector2(0, 44)
	draft_event.size = Vector2(W, 56)
	draft_event.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	draft_event.add_theme_constant_override("outline_size", 10)
	draft_event.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	draft_event.visible = false
	draft_layer.add_child(draft_event)
	draft_host = Control.new()
	draft_host.position = Vector2(270, 200)
	draft_host.size = Vector2(1450, 540)
	draft_layer.add_child(draft_host)
	draft_count = _label("", 26, C_GOLD)
	draft_count.position = Vector2(0, 750)
	draft_count.size = Vector2(W, 40)
	draft_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	draft_layer.add_child(draft_count)
	draft_ok = _button("开 始", Vector2(840, 806), 240, draft_layer)
	draft_ok.visible = true
	draft_ok.pressed.connect(_on_draft_ok)

	panel = EffectPanel.new()
	panel.size = Vector2(W, H)
	panel.z_index = 900
	add_child(panel)
	panel.picked.connect(_on_effect_picked)

	# 局间结算层：每局结束停在这里，点「继续」才开下一局
	settle_layer = Control.new()
	settle_layer.position = Vector2.ZERO
	settle_layer.size = Vector2(W, H)
	settle_layer.visible = false
	settle_layer.z_index = 1000
	add_child(settle_layer)
	var sdim := ColorRect.new()
	sdim.color = Color(0, 0, 0, 0.62)
	sdim.size = Vector2(W, H)
	settle_layer.add_child(sdim)
	var sp := Panel.new()
	sp.position = Vector2(660, 360)
	sp.size = Vector2(600, 340)
	sp.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	settle_layer.add_child(sp)
	var st := _label("本 局 结 算", 40, C_GOLD)
	st.position = Vector2(0, 36)
	st.size = Vector2(600, 56)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp.add_child(st)
	settle_lbl = _label("", 28, C_TEXT)
	settle_lbl.position = Vector2(24, 116)
	settle_lbl.size = Vector2(552, 110)
	settle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.add_child(settle_lbl)
	var sbtn := _button("继 续", Vector2(180, 250), 240, sp)
	sbtn.visible = true
	sbtn.pressed.connect(_on_settle_continue)

	# 飞牌层：在所有界面元素之上，不接收输入
	fx = Control.new()
	fx.position = Vector2.ZERO
	fx.size = Vector2(W, H)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.z_index = 400
	add_child(fx)

func _mk_pile(pos: Vector2, title: String) -> Dictionary:
	var host := Control.new()
	host.position = pos
	host.size = Vector2(300, 230)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)
	for i in 3:
		var back = _mk_card({"id": 8000 + i, "suit": 0, "rank": 6}, Vector2(102, 144), false)
		back.position = Vector2(i * 8, i * 8)
		host.add_child(back)
	var lbl := _label(title + " 0", 24, C_DIM)
	lbl.position = Vector2(0, 172)
	lbl.size = Vector2(300, 30)
	host.add_child(lbl)
	return {"host": host, "label": lbl}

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

func _label(text: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, pos: Vector2, w: float, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = Vector2(w, 54)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	b.add_theme_constant_override("shadow_offset_x", 2)
	b.add_theme_constant_override("shadow_offset_y", 2)
	# 像素风皮肤（与主菜单同一套）
	_apply_button_style(b, C_PANEL, C_TEXT)
	b.visible = false
	if parent != null:
		parent.add_child(b)
	else:
		add_child(b)
	b.button_down.connect(_btn_fx_down.bind(b))
	b.button_up.connect(_btn_fx_up.bind(b))
	b.pressed.connect(_play_sfx.bind("tick"))
	return b

## 统一换按钮的像素风皮肤 + 文字颜色（开局「开始」按钮会在灰 / 黄之间切换）
func _apply_button_style(b: Button, bg: Color, fg: Color) -> void:
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_stylebox_override("normal", PixelButton.make_skin(bg))
	b.add_theme_stylebox_override("hover", PixelButton.make_skin(bg, true))
	b.add_theme_stylebox_override("pressed", PixelButton.make_skin(bg, false, true))
	b.add_theme_stylebox_override("disabled", PixelButton.make_skin(Color("#262238"), false, true))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _btn_fx_down(button: Button) -> void:
	button.pivot_offset = button.size * 0.5
	var tw := button.create_tween()
	tw.tween_property(button, "scale", Vector2(0.94, 0.94), 0.05) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _btn_fx_up(button: Button) -> void:
	var tw := button.create_tween()
	tw.tween_property(button, "scale", Vector2.ONE, 0.09) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------ 流程

func _start_run() -> void:
	state = Duel.create(seed_value)
	logs = []
	_play_sfx("shuffle")
	_refresh()

func _refresh() -> void:
	_render_scale()
	_render_hand()
	_render_table()
	_render_foe()
	_render_buttons()
	_render_status()
	_render_left()
	_render_piles()
	_maybe_pointer_fx()
	_play_fx_triggers()

	if state.phase == "draft":
		_show_draft()
		draft_layer.visible = true
		if settle_layer != null:
			settle_layer.visible = false
		return
	draft_layer.visible = false

	if state.phase == "select":
		if not DEBUG_AUTO:
			panel.open(state.offers)
		return

	if state.phase == "over":
		_show_result()
		return

	if state.phase == "settle":
		_show_settle()
		return
	settle_layer.visible = false

	if state.current == 1 and (state.phase == "attack" or state.phase == "defend" or state.phase == "supplement"):
		ai_delay = 0.55

func _process(delta: float) -> void:
	if state == null or anim_lock:
		return
	if DEBUG_AUTO and state.phase != "over" and state.current == 0:
		ai_delay -= delta
		if ai_delay <= 0.0:
			Duel.auto_step(state)
			_after_action()
			ai_delay = 0.30
		return
	if ai_delay > 0.0:
		ai_delay -= delta
		var playing: bool = state.phase == "attack" or state.phase == "defend" or state.phase == "supplement"
		if ai_delay <= 0.0 and playing and state.current == 1:
			_ai_act()

func _ai_act() -> void:
	if state.phase != "attack" and state.phase != "defend" and state.phase != "supplement":
		return
	if Duel.ai_use_ace(state, 1):
		_log("对手使用 王牌")
		_after_action()
		return
	if Duel.ai_use_recycle(state, 1):
		_log("对手使用 回收")
		_after_action()
		return
	var moved := 0
	match state.phase:
		"attack":
			var g: Array = Duel.ai_pick_attack(state, 1)
			if g.is_empty():
				Duel.auto_step(state)
			else:
				_log("对手出牌")
				moved = g.size()
				Duel.attack(state, 1, g)
		"defend":
			var c: Array = Duel.ai_pick_cover(state, 1, state.pending)
			if c.is_empty():
				_log("对手压不住")
				Duel.give_up(state, 1)
			else:
				moved = c.size()
				Duel.defend(state, 1, c)
		"supplement":
			var e: Array = Duel.ai_pick_supplement(state, 1)
			if e.is_empty():
				Duel.end_round(state, 1)
			else:
				_log("对手加码")
				moved = e.size()
				Duel.supplement(state, 1, e)
	if moved > 0:
		_ai_play_anim(moved, maxi(state.table.size() - 1, 0))
	else:
		_after_action()

## 对手出牌动画：暗牌从对手手牌区飞到桌面落点，和玩家出牌同一套参数
func _ai_play_anim(count: int, gi: int) -> void:
	anim_lock = true
	sel.clear()
	var from: Vector2 = foe_host.get_global_rect().get_center()
	var layout := _table_layout()
	var nodes: Array = []
	var sz := Vector2(50, 70)
	for j in count:
		var node = _mk_card({"id": 9500 + j, "suit": 0, "rank": 6}, sz, false)
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx.add_child(node)
		node.global_position = from - sz * 0.5
		var dest := _table_center()
		if gi < layout.size() and j < layout[gi].size():
			dest = table_host.global_position + layout[gi][j] + TABLE_CARD * 0.5
		var tw := node.create_tween()
		tw.tween_property(node, "global_position", dest - sz * 0.5, 0.22) \
			.set_delay(0.03 * j).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		nodes.append(node)
	var total: float = 0.03 * float(maxi(count - 1, 0)) + 0.24
	var tw2 := create_tween()
	tw2.tween_interval(total)
	tw2.tween_callback(func():
		_after_action()
		for nd in nodes:
			nd.queue_free()
		anim_lock = false)

func _after_action() -> void:
	sel.clear()
	manual_target = ""
	targeting = false
	surgery_target_id = -1
	_hide_fx_tip()
	# 指针触顶 / 手牌打空要立刻结算，不必等到本轮翻篇
	if state.phase != "over" and state.phase != "draft":
		Duel._check_end(state)
	_refresh()

# ------------------------------------------------------------------ 选牌

func _mk_card(card: Dictionary, sz: Vector2, up: bool = true) -> Control:
	var node = CardScene.instantiate()
	node.card_data = card
	node.suit = int(card.get("suit", 0))
	node.rank = int(card.get("rank", 6))
	node.trump_suit = int(state.trump) if state != null else -1
	node.face_up = up
	node.card_size = sz
	return node

func _update_draft_event() -> void:
	if draft_event == null:
		return
	var txt := ""
	var col := C_GOLD
	match int(state.event):
		1:
			txt = "本局事件 ｜ 无主：没有万能花色"
		2:
			txt = "本局事件 ｜ 禁色：%s 不能用来压牌" % ["黑桃", "红桃", "方块", "梅花"][clampi(int(state.banned), 0, 3)]
			col = C_RED
		3:
			txt = "本局事件 ｜ 四色同权：只看点数，不看花色"
			col = C_CYAN
	draft_event.text = txt
	draft_event.add_theme_color_override("font_color", col)
	draft_event.visible = txt != ""
	if draft_event_bg != null:
		draft_event_bg.visible = txt != ""

func _show_draft() -> void:
	_update_draft_event()
	for c in draft_host.get_children():
		c.queue_free()
	draft_sel.clear()
	var cards: Array = state.drafts[0]
	var n: int = cards.size()
	# 15 张排成 3 行 × 5 张
	var gap_x := 30.0
	var gap_y := 22.0
	var row_w: float = float(DRAFT_COLS) * OFFER_CARD.x + float(DRAFT_COLS - 1) * gap_x
	var start_x: float = maxf(0.0, (draft_host.size.x - row_w) * 0.5)
	for i in n:
		var node = _mk_card(cards[i], OFFER_CARD)
		var col: int = i % DRAFT_COLS
		var row: int = floori(float(i) / float(DRAFT_COLS))
		var target := Vector2(start_x + float(col) * (OFFER_CARD.x + gap_x),
			float(row) * (OFFER_CARD.y + gap_y))
		node.position = Vector2(660, -40)
		node.modulate.a = 0.0
		node.pressed.connect(_on_draft_card)
		draft_host.add_child(node)
		var tw := node.create_tween()
		tw.set_parallel(true)
		tw.tween_property(node, "position", target, 0.22) \
			.set_delay(0.03 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "modulate:a", 1.0, 0.16).set_delay(0.03 * i)
	_update_draft_count()

func _on_draft_card(node) -> void:
	var card: Dictionary = node.card_data
	var id: int = int(card.id)
	if draft_sel.has(id):
		draft_sel.erase(id)
	elif draft_sel.size() < 6:
		draft_sel[id] = true
	_update_draft_count()
	_refresh_draft_visual()

func _refresh_draft_visual() -> void:
	for node in draft_host.get_children():
		var cid: int = int(node.card_data.get("id", -1))
		node.selected = draft_sel.has(cid)

func _update_draft_count() -> void:
	draft_count.text = "已选 %d / 6" % draft_sel.size()
	if draft_ok == null:
		return
	# 选满 6 张：开始按钮从灰变黄（可用）
	if draft_sel.size() >= 6:
		_apply_button_style(draft_ok, C_GOLD, Color("#1b1826"))
	else:
		_apply_button_style(draft_ok, Color("#3a3550"), Color(1, 1, 1, 0.5))

func _on_draft_ok() -> void:
	if draft_sel.size() != 6:
		return
	var ids: Array = draft_sel.keys()
	if Duel.pick_draft(state, ids):
		_log("选好开局手牌")
		_refresh()

func _on_effect_picked(id: String) -> void:
	var other := ""
	for o in state.offers:
		if String(o) != id:
			other = String(o)
	if Duel.pick_effect(state, id):
		var e := Fx.by_id(id)
		_log("你获得：%s" % (String(e.get("name", id)) if not e.is_empty() else id))
		if other != "":
			var oe := Fx.by_id(other)
			if String(oe.get("axis", "")) == Fx.AXIS_LIFE:
				_log("（生命效果只对你生效）")
			else:
				_log("对手获得：%s" % (String(oe.get("name", other)) if not oe.is_empty() else other))
		_refresh()

# ------------------------------------------------------------------ 手牌交互

func _render_hand() -> void:
	for c in hand_host.get_children():
		c.queue_free()
	var hand: Array = state.hands[0]
	var n: int = hand.size()
	# 与 2v2 一致：手牌在底部居中排列；张数太多时压缩间距，避免溢出
	var spacing: float = 116.0
	if n > 1:
		spacing = minf(116.0, (hand_host.size.x - HAND_CARD.x) / float(n - 1))
	var span: float = spacing * float(maxi(n - 1, 0)) + HAND_CARD.x
	var start_x: float = (hand_host.size.x - span) * 0.5
	for i in n:
		var node = _mk_card(hand[i], HAND_CARD)
		node.position = Vector2(start_x + i * spacing, 0)
		if targeting:
			# 改造模式：选中框用粉色，与普通选牌的青色区分
			node.select_color = C_TARGET
		node.selected = sel.has(int(hand[i].id)) or (targeting and surgery_target_id == int(hand[i].id))
		node.pressed.connect(_on_hand_card)
		hand_host.add_child(node)

func _on_hand_card(card_node) -> void:
	var card: Dictionary = card_node.card_data
	if manual_target != "":
		var ok := Duel.use_manual(state, 0, manual_target, int(card.id))
		if ok:
			var sn := ["黑桃", "红桃", "方块", "梅花"]
			_log("使用 王牌：%s%s 变为%s" % [sn[clampi(int(card.suit), 0, 3)],
				_rank_text(int(card.rank)), "万能花色"])
		else:
			_log("这张牌不能改成万能花色")
		manual_target = ""
		_hide_fx_tip()
		_refresh()
		return
	if targeting:
		var sid := String(state.surgery[0])
		if surgery_target_id != int(card.id):
			# 第一下：只选中（粉色高亮），再点一次才真正改造
			surgery_target_id = int(card.id)
			_render_hand()
			var sn0 := ["黑桃", "红桃", "方块", "梅花"]
			_log("已选中 %s%s（%s）—— 再点一次确认改造" % [sn0[clampi(int(card.suit), 0, 3)],
				_rank_text(int(card.rank)), String(Surgery.by_id(sid).get("name", sid))])
			return
		var suit := int(state.trump) if int(state.trump) >= 0 else 0
		if Duel.use_surgery(state, sid, int(card.id), suit):
			var sname := String(Surgery.by_id(sid).get("name", sid))
			_log("改造完成：%s → %s" % [sname, _rank_text(int(card.rank))])
			_play_sfx("play")
			targeting = false
			surgery_target_id = -1
			_refresh()
		else:
			_log("这张牌不能改造")
		return
	var id: int = int(card.id)
	if sel.has(id):
		sel.erase(id)
	else:
		sel[id] = true
	for node in hand_host.get_children():
		node.selected = sel.has(int(node.card_data.get("id", -1)))
	_render_buttons()

func _selected_cards() -> Array:
	var out: Array = []
	for c in state.hands[0]:
		if sel.has(int(c.id)):
			out.append(c)
	return out

## 直接照搬 2v2（main.gd:_render_plays）的桌面布局数据：
##   组内每张错开 30｜组间横向压 18｜整体下移 22｜z = 组*100 + 张序
func _table_layout() -> Array:
	var items: Array = state.table
	var widths: Array = []
	var total := 0.0
	for i in items.size():
		var w: float = TABLE_CARD.x + 30.0 * float(items[i].cards.size() - 1)
		widths.append(w)
		total += w
		if i > 0:
			total -= 18.0
	var start_x: float = maxf(8.0, (table_host.size.x - total) * 0.5)
	var pile_h: float = TABLE_CARD.y + float(maxi(items.size() - 1, 0)) * 22.0
	var start_y: float = maxf(4.0, (table_host.size.y - pile_h) * 0.5)
	var out: Array = []
	var x := start_x
	for gi in items.size():
		var base_y: float = start_y + float(gi) * 22.0
		if gi > 0:
			x -= 18.0
		var group: Array = []
		for ci in items[gi].cards.size():
			group.append(Vector2(x + float(ci) * 30.0, base_y))
		out.append(group)
		x += widths[gi]
	return out

func _render_table() -> void:
	for c in table_host.get_children():
		c.queue_free()
	var layout := _table_layout()
	for gi in state.table.size():
		var cards: Array = state.table[gi].cards
		for j in cards.size():
			var node = _mk_card(cards[j], TABLE_CARD)
			node.position = layout[gi][j]
			node.z_index = 10 + gi * 8 + j
			table_host.add_child(node)

func _render_foe() -> void:
	for c in foe_host.get_children():
		c.queue_free()
	# 直接照搬 2v2 的 _render_backs：50×70、间距 34（不够宽就压到最小 16）、最多画 8 张
	var n: int = state.hands[1].size()
	var shown: int = mini(n, 8)
	var size := Vector2(50, 70)
	var step := 34.0
	step = minf(step, maxf(16.0, (foe_host.size.x - size.x) / maxf(1.0, float(shown - 1))))
	var start_x: float = maxf(0.0, (foe_host.size.x - (step * float(shown - 1) + size.x)) * 0.5)
	for i in shown:
		var node = _mk_card({"id": 9000 + i, "suit": 0, "rank": 6}, size, false)
		node.position = Vector2(start_x + step * float(i), 0)
		node.z_index = i
		foe_host.add_child(node)

func _render_scale() -> void:
	var show: bool = state.phase != "draft" and state.phase != "over"
	scale_w.set_state(state.pointer, state.pointer_cap, state.life, state.life_max, show, state.games)

func _load_record() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(RECORD_PATH) == OK:
		return int(cfg.get_value("duel", "best_games", 0))
	return 0

func _save_record(games: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RECORD_PATH)
	cfg.set_value("duel", "best_games", games)
	cfg.save(RECORD_PATH)

func _roll_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(100000, 999999)

func _on_random_seed() -> void:
	chosen_seed = 0
	seed_value = _roll_seed()
	_restart_run()

func _on_again() -> void:
	# 「再来一把」= 新的一局随机种子（想复现就输入原来的种子回车）
	chosen_seed = 0
	seed_value = _roll_seed()
	_restart_run()

func _on_back_to_menu() -> void:
	chosen_seed = 0
	back_requested.emit()

func _on_seed_submitted(t: String) -> void:
	var s := t.strip_edges()
	var v := int(s)
	if not s.is_valid_int() or v <= 0:
		seed_edit.text = str(seed_value)
		_update_seed_btn()
		return
	chosen_seed = v
	seed_value = v
	_restart_run()

## 输入框内容变化：和当前对局种子不同 → 按钮变「确认」；相同 → 回到「随机」
func _on_seed_text_changed(_t: String) -> void:
	_update_seed_btn()

func _update_seed_btn() -> void:
	if seed_btn == null or seed_edit == null:
		return
	var s := seed_edit.text.strip_edges()
	var typed: bool = s.is_valid_int() and int(s) > 0 and int(s) != seed_value
	seed_btn.text = "确 认" if typed else "随 机"

func _on_seed_btn() -> void:
	var s := seed_edit.text.strip_edges()
	if s.is_valid_int() and int(s) > 0 and int(s) != seed_value:
		# 玩家自己填了种子：按这个种子重开（回到选牌阶段）
		_on_seed_submitted(s)
	else:
		_on_random_seed()

## 原地重开：不重载场景（从主菜单进来时当前场景是 main.tscn，reload 会直接掉回菜单）
func _restart_run() -> void:
	state = Duel.create(seed_value)
	if seed_edit != null:
		seed_edit.text = str(seed_value)
	_update_seed_btn()
	logs = []
	log_text.text = ""
	sel.clear()
	draft_sel.clear()
	targeting = false
	manual_target = ""
	surgery_target_id = -1
	last_pointer = 0
	result_shown = false
	last_hand = 0
	last_games = 0
	if settle_layer != null:
		settle_layer.visible = false
	if fx_tip != null:
		fx_tip.visible = false
	if result_dim != null:
		result_dim.queue_free()
		result_dim = null
	if result_panel != null:
		result_panel.queue_free()
		result_panel = null
	if deck_panel != null:
		deck_panel.visible = false
	_close_discard_pick()
	_play_sfx("shuffle")
	_refresh()

func _on_deck_hover(show_it: bool) -> void:
	if deck_panel == null:
		return
	if show_it:
		_render_deck_panel()
	deck_panel.visible = show_it

func _rank_text(r: int) -> String:
	match r:
		11:
			return "J"
		12:
			return "Q"
		13:
			return "K"
		14:
			return "A"
	return str(r)

func _render_deck_panel() -> void:
	var deck: Array = state.decks[0]
	var names := ["黑桃", "红桃", "方块", "梅花"]
	var lines: Array = ["总牌组 %d 张" % deck.size()]
	var mods: Array = []
	for c in deck:
		var bs: int = int(c.get("base_suit", int(c.suit)))
		var br: int = int(c.get("base_rank", int(c.rank)))
		if bs != int(c.suit) or br != int(c.rank):
			mods.append("  %s%s → %s%s" % [
				names[bs], _rank_text(br), names[int(c.suit)], _rank_text(int(c.rank))])
	if mods.is_empty():
		lines.append("暂无改造")
	else:
		lines.append("已改造 %d 张：" % mods.size())
		lines.append_array(mods)
	var deleted: int = 36 - deck.size()
	if deleted > 0:
		lines.append("已删除 %d 张" % deleted)
	deck_label.text = "\n".join(PackedStringArray(lines))

func _render_piles() -> void:
	if not player_pile.is_empty():
		player_pile.label.text = "牌池 %d" % state.pools[0].size()
	if not foe_pile.is_empty():
		foe_pile.label.text = "对手牌池 %d" % state.pools[1].size()
	if not discard_pile.is_empty():
		discard_pile.label.text = "弃牌堆 %d" % state.discard.size()
	if state.games != last_games:
		if last_games > 0:
			_play_sfx("tick")
		last_games = state.games
	var cur: int = state.hands[0].size()
	# 手牌超过 6 张时（多抽 / 收牌）不再播补牌动画
	if cur > last_hand and last_hand > 0 and cur <= Duel.HAND:
		_animate_draw(cur - last_hand)
	last_hand = cur

## 补牌动画：和 2v2 同一套参数（0.30s Cubic / 45ms 错开 / 落点淡出）
func _animate_draw(n: int) -> void:
	if player_pile.is_empty() or n <= 0:
		return
	var from: Vector2 = player_pile.host.global_position + Vector2(34, 24)
	var to: Vector2 = _hand_center()
	for i in n:
		var c = _mk_card({"id": 7000 + i, "suit": 0, "rank": 6}, Vector2(50, 70), false)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx.add_child(c)
		c.global_position = from
		var tw := c.create_tween()
		tw.tween_property(c, "global_position", to, 0.30) \
			.set_delay(0.045 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "modulate:a", 0.0, 0.20).set_delay(0.045 * i + 0.16)
		tw.tween_callback(c.queue_free)
	_play_sfx("deal")

func _render_left() -> void:
	if trump_lbl == null:
		return
	var names := ["黑桃", "红桃", "方块", "梅花"]
	var syms := ["♠", "♥", "♦", "♣"]
	if state.event == 1:
		trump_lbl.text = "无主"
	elif int(state.trump) >= 0:
		trump_lbl.text = "%s %s" % [names[int(state.trump)], syms[int(state.trump)]]
	_render_effect_icons()

func _render_effect_icons() -> void:
	if eff_host == null:
		return
	for c in eff_host.get_children():
		c.queue_free()
	var ids: Array = []
	for id in state.owned[0]:
		ids.append(String(id))
	for id in state.surgery:
		ids.append(String(id))
	if ids.is_empty():
		var l := _label("—", 20, C_TEXT)
		l.position = Vector2(0, 0)
		l.size = Vector2(120, 30)
		eff_host.add_child(l)
		return
	var shown: int = mini(ids.size(), 20)
	for i in shown:
		var b := _effect_icon_button(String(ids[i]))
		b.position = Vector2((i % 4) * 48.0, float(int(i / 4)) * 48.0)
		eff_host.add_child(b)
	if ids.size() > shown:
		var more := _label("+%d" % (ids.size() - shown), 18, C_DIM)
		more.position = Vector2(4, 5 * 48.0)
		more.size = Vector2(180, 26)
		eff_host.add_child(more)

func _effect_icon_button(id: String) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(44, 44)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.06)
	hover.border_color = C_GOLD
	hover.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", empty)
	var ic = IconW.new()
	ic.icon_id = id
	ic.position = Vector2.ZERO
	ic.size = Vector2(44, 44)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	b.set_meta("fx_id", id)
	b.mouse_entered.connect(_show_fx_tip.bind(id))
	b.mouse_exited.connect(_hide_fx_tip)
	b.gui_input.connect(_on_fx_icon_input.bind(id))
	# 手动效果：右上角小金点，提示可点
	var e := Fx.by_id(id)
	if String(e.get("hook", "")) == "manual":
		var dot := ColorRect.new()
		dot.color = C_GOLD
		dot.position = Vector2(36, 4)
		dot.size = Vector2(6, 6)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
	return b

func _show_fx_tip(id: String) -> void:
	if fx_tip == null or fx_tip_lbl == null:
		return
	var txt := _fx_tip_text(id)
	if txt == "":
		return
	fx_tip_lbl.text = txt
	fx_tip.visible = true

func _hide_fx_tip() -> void:
	if fx_tip != null:
		fx_tip.visible = false

func _fx_tip_text(id: String) -> String:
	var e := Fx.by_id(id)
	if not e.is_empty():
		var name := String(e.get("name", id))
		var desc := String(e.get("desc", ""))
		if String(e.get("hook", "")) == "manual":
			var left: int = Duel.manual_uses_left(state, 0, id)
			return "%s\n%s\n点击图标使用（本局剩余 %d 次）" % [name, desc, left]
		return "%s\n%s" % [name, desc]
	var s := Surgery.by_id(id)
	if not s.is_empty():
		return "%s\n%s\n点击图标使用（作用于本局抽到的牌）" % [String(s.get("name", id)), String(s.get("desc", ""))]
	return ""

func _on_fx_icon_input(event: InputEvent, id: String) -> void:
	if state == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_use_fx_icon(id)

func _use_fx_icon(id: String) -> void:
	if state == null:
		return
	# 存着的改造：等同按「改造」按钮
	if state.surgery.has(id):
		_on_surgery()
		return
	var e := Fx.by_id(id)
	if String(e.get("hook", "")) != "manual":
		return
	if id == "ace":
		if not Duel.can_use_manual(state, 0, "ace"):
			_log("现在不能使用 王牌")
			return
		manual_target = "ace"
		_log("选择一张手牌使用 王牌")
		return
	if id == "recycle":
		if not Duel.can_use_manual(state, 0, "recycle"):
			_log("现在不能使用 回收")
			return
		_open_discard_pick()
		return
	if id == "sacrifice":
		if Duel.use_manual(state, 0, "sacrifice"):
			_log("使用 献祭：生命 -2，本局指针上限 +2")
			_play_sfx("play")
			_refresh()
		else:
			_log("现在不能使用 献祭")

## 指针变化：响「叮」+ 天平面板闪光
func _maybe_pointer_fx() -> void:
	if state == null:
		return
	var p: int = int(state.pointer)
	if p == last_pointer:
		return
	last_pointer = p
	var in_play: bool = state.phase == "attack" or state.phase == "defend" or state.phase == "supplement"
	if in_play:
		_play_sfx("ding")
		_flash_scale()

func _flash_scale() -> void:
	if scale_w == null:
		return
	scale_w.flash = 1.0
	var tw: Tween = scale_w.create_tween()
	tw.tween_property(scale_w, "flash", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 效果被触发：左侧对应图标高亮 + 抖动
func _play_fx_triggers() -> void:
	if state == null:
		return
	var list: Array = state.triggers
	if list.is_empty():
		return
	state.triggers = []
	if eff_host == null:
		return
	var seen := {}
	for item in list:
		if int(item.get("side", 1)) != 0:
			continue
		var id := String(item.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		for b in eff_host.get_children():
			if b is Button and String(b.get_meta("fx_id", "")) == id:
				_pulse_fx_button(b)

func _pulse_fx_button(b: Button) -> void:
	var base_pos: Vector2 = b.position
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.45, 1.45), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(b, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sh := b.create_tween()
	for i in 4:
		var dx: float = 5.0 if i % 2 == 0 else -5.0
		sh.tween_property(b, "position", base_pos + Vector2(dx, 0), 0.03)
	sh.tween_property(b, "position", base_pos, 0.04)
	# 黄色闪白（盖在图标上的临时 ColorRect）
	var glow := ColorRect.new()
	glow.color = Color(1.0, 0.93, 0.5, 0.0)
	glow.position = Vector2.ZERO
	glow.size = b.size
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(glow)
	var gtw := glow.create_tween()
	gtw.tween_property(glow, "color:a", 0.65, 0.08)
	gtw.tween_property(glow, "color:a", 0.0, 0.26)
	gtw.tween_callback(glow.queue_free)

## 回收：弹出弃牌堆，选一张加入手牌
func _open_discard_pick() -> void:
	_close_discard_pick()
	if state == null or state.discard.is_empty():
		_log("弃牌堆是空的")
		return
	var layer := Control.new()
	layer.z_index = 850
	layer.size = Vector2(W, H)
	add_child(layer)
	discard_pick_layer = layer
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.size = Vector2(W, H)
	layer.add_child(dim)
	var p := Panel.new()
	p.position = Vector2(380, 170)
	p.size = Vector2(1160, 740)
	p.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	layer.add_child(p)
	var t := _label("回收：选择一张弃牌加入手牌", 30, C_GOLD)
	t.position = Vector2(0, 16)
	t.size = Vector2(1160, 44)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(t)
	var cards: Array = state.discard.duplicate()
	var sc := ScrollContainer.new()
	sc.position = Vector2(26, 66)
	sc.size = Vector2(1108, 566)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var host := Control.new()
	var cols := 7
	var step_x := 150.0
	var step_y := 168.0
	var rows: int = int(ceil(float(cards.size()) / float(cols)))
	host.custom_minimum_size = Vector2(1080, float(maxi(rows, 1)) * step_y)
	host.size = host.custom_minimum_size
	sc.add_child(host)
	for i in cards.size():
		var node = _mk_card(cards[i], Vector2(96, 134))
		node.position = Vector2(float(i % cols) * step_x + 12.0, float(int(i / cols)) * step_y + 6.0)
		node.pressed.connect(_on_discard_pick_card)
		host.add_child(node)
	var cancel := _button("取 消", Vector2(480, 648), 200, p)
	cancel.size = Vector2(200, 54)
	cancel.visible = true
	cancel.pressed.connect(_close_discard_pick)

func _on_discard_pick_card(node) -> void:
	if state == null or not Duel.can_use_manual(state, 0, "recycle"):
		_close_discard_pick()
		return
	var card: Dictionary = node.card_data
	if Duel.use_manual(state, 0, "recycle", int(card.id)):
		var sn := ["黑桃", "红桃", "方块", "梅花"]
		_log("回收：%s%s 加入手牌" % [sn[clampi(int(card.suit), 0, 3)], _rank_text(int(card.rank))])
		_play_sfx("play")
		_close_discard_pick()
		_refresh()
	else:
		_log("这张牌不能回收")

func _close_discard_pick() -> void:
	if discard_pick_layer != null:
		discard_pick_layer.queue_free()
		discard_pick_layer = null

func _render_status() -> void:
	var who := "你" if state.current == 0 else "对手"
	var phase_txt := ""
	match state.phase:
		"attack": phase_txt = "进攻"
		"defend": phase_txt = "防守"
		"supplement": phase_txt = "可加码"
		"over": phase_txt = "结束"
	var ev := ""
	match int(state.event):
		1:
			ev = " ｜ 本局【无主】"
		2:
			ev = " ｜ 本局【禁色】%s 不能压牌" % ["黑桃", "红桃", "方块", "梅花"][clampi(int(state.banned), 0, 3)]
		3:
			ev = " ｜ 本局【四色同权】"
	status.text = "第 %d 局 ｜ 天平 %+d ｜ 生命 %+d/%d ｜ 当前：%s · %s%s" % [
		state.games, state.pointer, state.life, state.life_max, who, phase_txt, ev]

func _render_buttons() -> void:
	var mine: bool = state.current == 0
	var in_play: bool = mine and (state.phase == "attack" or state.phase == "defend" or state.phase == "supplement")
	b_play.visible = in_play
	b_take.visible = mine and (state.phase == "defend" or state.phase == "supplement")
	b_surgery.visible = in_play and not state.surgery.is_empty()

# ------------------------------------------------------------------ 飞牌

func _hand_centers(cards: Array) -> Array:
	var ids := {}
	for c in cards:
		ids[int(c.id)] = true
	var out: Array = []
	for node in hand_host.get_children():
		if ids.has(int(node.card_data.get("id", -1))):
			out.append(node.get_global_rect().get_center())
	return out

func _hide_hand_cards(cards: Array) -> void:
	var ids := {}
	for c in cards:
		ids[int(c.id)] = true
	for node in hand_host.get_children():
		if ids.has(int(node.card_data.get("id", -1))):
			node.visible = false

func _table_cards() -> Array:
	var out: Array = []
	for item in state.table:
		for c in item.cards:
			out.append(c)
	return out

func _table_centers() -> Array:
	var out: Array = []
	for node in table_host.get_children():
		out.append(node.get_global_rect().get_center())
	return out

func _table_center() -> Vector2:
	return table_host.get_global_position() + table_host.size * 0.5

func _hand_center() -> Vector2:
	return hand_host.get_global_position() + Vector2(300, 90)

## 一批牌从 froms 飞到 target，结束后回调 done
func _fly_cards(cards: Array, froms: Array, target: Vector2, dur: float, done: Callable,
		targets: Array = [], fade: bool = true) -> void:
	anim_lock = true
	sel.clear()
	var n: int = mini(cards.size(), froms.size())
	var keep: Array = []
	for i in n:
		var node = _mk_card(cards[i], HAND_CARD)
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx.add_child(node)
		node.global_position = froms[i] - HAND_CARD * 0.5
		var dest: Vector2 = targets[i] if i < targets.size() else target
		var to := dest - HAND_CARD * 0.5
		var tw := node.create_tween()
		tw.set_parallel(true)
		tw.tween_property(node, "global_position", to, dur) \
			.set_delay(0.03 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if fade:
			tw.tween_property(node, "modulate:a", 0.0, 0.16).set_delay(0.03 * i + dur * 0.65)
			tw.chain().tween_callback(node.queue_free)
		else:
			keep.append(node)
	# fade=false（出牌）时不要提前销毁：等桌面重绘把牌画到落点后再删，避免「消失又重现」
	var total: float = 0.03 * float(maxi(n - 1, 0)) + dur + 0.02
	var tw2 := create_tween()
	tw2.tween_interval(total)
	tw2.tween_callback(func():
		done.call()
		for nd in keep:
			nd.queue_free()
		anim_lock = false)

func _on_play() -> void:
	var cards := _selected_cards()
	if cards.is_empty():
		return
	var froms := _hand_centers(cards)
	var ok := false
	var msg := ""
	match state.phase:
		"attack":
			ok = Duel.attack(state, 0, cards)
			msg = "你出牌"
		"defend":
			ok = Duel.defend(state, 0, cards)
			msg = "你压牌"
		"supplement":
			ok = Duel.supplement(state, 0, cards)
			msg = "你补牌"
	if ok:
		_log(msg)
		_play_sfx("play")
		_hide_hand_cards(cards)
		var gi: int = maxi(state.table.size() - 1, 0)
		var layout := _table_layout()
		var tps: Array = []
		if gi >= 0 and gi < layout.size():
			for j in cards.size():
				tps.append(table_host.global_position + layout[gi][j] + TABLE_CARD * 0.5)
		_fly_cards(cards, froms, _table_center(), 0.22, _after_action, tps, false)
	elif (state.phase == "attack" or state.phase == "supplement") and cards.size() > state.hands[1].size():
		_log("出牌张数不能超过对手当前手牌数（%d 张）" % state.hands[1].size())

func _on_end_round() -> void:
	var cards := _table_cards()
	var froms := _table_centers()
	if Duel.end_round(state, 0):
		_log("本轮结束")
		var to := _table_center() + Vector2(0, 260)
		if not discard_pile.is_empty():
			to = discard_pile.host.global_position + Vector2(40, 30)
		_fly_cards(cards, froms, to, 0.36, _after_action)

func _on_surgery() -> void:
	if state.surgery.is_empty() or state.current != 0:
		return
	if state.phase == "draft" or state.phase == "over" or state.phase == "select":
		return
	if targeting:
		targeting = false
		surgery_target_id = -1
		_log("已取消改造")
		_render_hand()
		return
	targeting = true
	surgery_target_id = -1
	var sname := String(Surgery.by_id(String(state.surgery[0])).get("name", state.surgery[0]))
	_log("选择一张手牌进行改造：%s（再点一次确认）" % sname)
	_render_hand()

func _on_pass() -> void:
	# 守方：认输收牌；补牌阶段：不再补牌，结束这次交锋
	if state.phase == "defend":
		_on_take()
	elif state.phase == "supplement":
		_on_end_round()

func _on_take() -> void:
	var cards := _table_cards()
	var froms := _table_centers()
	if Duel.give_up(state, 0):
		_log("你压不住，收牌")
		_play_sfx("deal")
		_fly_cards(cards, froms, _hand_center(), 0.30, _after_action)

func _log(msg: String) -> void:
	logs.append(msg)
	if logs.size() > 8:
		logs.pop_front()
	log_text.text = "\n".join(PackedStringArray(logs))

func _show_settle() -> void:
	settle_layer.visible = true
	var gain: int = int(state.last_gain)
	var before: int = int(state.life) - gain
	settle_lbl.text = "%s\n天平 %+d ｜ 生命 %+d → %+d / %d" % [
		String(state.last_reason), gain, before, int(state.life), int(state.life_max)]

func _on_settle_continue() -> void:
	if Duel.next_game(state):
		settle_layer.visible = false
		_refresh()

func _show_result() -> void:
	if result_shown:
		return
	result_shown = true
	var win: bool = state.life >= state.life_max
	_play_sfx("win" if win else "lose")
	status.text = ""
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.size = Vector2(W, H)
	dim.z_index = 1000
	add_child(dim)
	result_dim = dim
	var p := Panel.new()
	p.position = Vector2(600, 300)
	p.size = Vector2(720, 460)
	p.add_theme_stylebox_override("panel", _flat(C_PANEL, C_PANEL_EDGE, 3))
	p.z_index = 1001
	add_child(p)
	result_panel = p
	var l := _label("通 关 ！" if win else "生 命 归 零", 64, C_GOLD if win else C_RED)
	l.position = Vector2(0, 50)
	l.size = Vector2(720, 80)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	var s := _label("%d 局 ｜ %d 轮 ｜ 生命 %+d" % [state.games, state.total_rounds, state.life], 30, C_TEXT)
	s.position = Vector2(0, 160)
	s.size = Vector2(720, 50)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(s)
	var my_fx: Array = []
	for id in state.owned[0]:
		var e := Fx.by_id(String(id))
		if not e.is_empty():
			my_fx.append(String(e.name))
	var foe_fx: Array = []
	for id in state.owned[1]:
		var e := Fx.by_id(String(id))
		if not e.is_empty():
			foe_fx.append(String(e.name))
	var fx_txt := "你的效果：%s\n对手效果：%s" % [
		"、".join(PackedStringArray(my_fx)) if not my_fx.is_empty() else "无",
		"、".join(PackedStringArray(foe_fx)) if not foe_fx.is_empty() else "无"]
	var fx_lbl := _label(fx_txt, 20, C_DIM)
	fx_lbl.position = Vector2(20, 248)
	fx_lbl.size = Vector2(680, 76)
	fx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fx_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(fx_lbl)
	var best: int = _load_record()
	if state.games > best:
		_save_record(state.games)
		best = state.games
	var rec := _label("种子 %d ｜ 最远 %d 局" % [seed_value, best], 22, C_DIM)
	rec.position = Vector2(0, 330)
	rec.size = Vector2(720, 30)
	rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(rec)
	var again := _button("再 来 一 把", Vector2(210, 380), 300, p)
	again.visible = true
	again.pressed.connect(_on_again)
