extends Control
## 界面控制器：把规则内核 game_core.gd 接到 4 人牌桌上。

const CardScene: PackedScene = preload("res://scenes/card.tscn")
const GameCore := preload("res://scripts/game_core.gd")
const Ai := preload("res://scripts/ai.gd")
const PixelButton := preload("res://scripts/pixel_button_skin.gd")

const HUMAN := 0
const SEAT_SHORT := ["你", "左家", "队友", "右家"]

const SFX_DIR := "res://assets/sfx/"
const SFX_NAMES := ["shuffle", "deal", "play", "tick", "timeout", "win", "lose"]
const TURN_LIMIT := 45.0
const DEAL_SECONDS := 0.62
const DECK_ANCHOR := Vector2(960, 400)
const SETTINGS_PATH := "user://settings.cfg"

const HAND_CARD := Vector2(120, 168)
const TABLE_CARD := Vector2(100, 140)
const SEAT_CARD := Vector2(50, 70)
const SEAT_CARD_SIDE := Vector2(46, 64)

@onready var trump_label: Label = $UI/TrumpPanel/TrumpLabel
@onready var trump_title: Label = $UI/TrumpPanel/TrumpTitle
@onready var level_button: Button = $UI/SettingsGameButton
@onready var restart_game_button: Button = $UI/RestartGameButton
@onready var status_label: Label = $UI/StatusLabel
@onready var partner_name: Label = $UI/PartnerBox/PartnerName
@onready var partner_cards: Control = $UI/PartnerBox/PartnerCards
@onready var left_name: Label = $UI/LeftBox/LeftName
@onready var left_count: Label = $UI/LeftBox/LeftCount
@onready var left_cards: Control = $UI/LeftBox/LeftCards
@onready var right_name: Label = $UI/RightBox/RightName
@onready var right_count: Label = $UI/RightBox/RightCount
@onready var right_cards: Control = $UI/RightBox/RightCards
@onready var play_title: Label = $UI/PlayBox/PlayTitle
@onready var play_cards: Control = $UI/PlayBox/PlayCards
@onready var log_text: RichTextLabel = $UI/LogPanel/LogText
@onready var log_title: Label = $UI/LogPanel/LogTitle
@onready var hand_label: Label = $UI/HandBox/HandLabel
@onready var hand_cards: Control = $UI/HandBox/HandCards
@onready var play_button: Button = $UI/PlayButton
@onready var pass_button: Button = $UI/PassButton
@onready var hint_button: Button = $UI/HintButton
@onready var hint_label: Label = $UI/HintLabel
@onready var turn_bar: Control = $UI/TurnBar
@onready var timer_label: Label = $UI/TimerLabel
@onready var draw_back_host: Control = $UI/DrawPile/DrawBackHost
@onready var draw_label: Label = $UI/DrawPile/DrawLabel
@onready var result_panel: Panel = $UI/ResultPanel
@onready var result_dim: ColorRect = $UI/ResultDim
@onready var result_label: Label = $UI/ResultPanel/ResultLabel
@onready var result_detail: Label = $UI/ResultPanel/ResultDetail
@onready var restart_button: Button = $UI/ResultPanel/RestartButton
@onready var menu_back_button: Button = $UI/ResultPanel/MenuBackButton

@onready var menu_root: Control = $UI/MenuRoot
@onready var menu_title_label: Label = $UI/MenuRoot/MenuTitle
@onready var menu_sub_label: Label = $UI/MenuRoot/MenuSub
@onready var menu_vs_ai: Button = $UI/MenuRoot/MenuVsAI
@onready var menu_vs_online: Button = $UI/MenuRoot/MenuVsOnline
@onready var menu_settings: Button = $UI/MenuRoot/MenuSettingsButton
@onready var menu_tutorial: Button = $UI/MenuRoot/MenuTutorial
@onready var menu_hint: Label = $UI/MenuRoot/MenuHint

@onready var diff_root: Control = $UI/DiffRoot
@onready var diff_title: Label = $UI/DiffRoot/DiffTitle
@onready var diff_sub: Label = $UI/DiffRoot/DiffSub
@onready var diff_easy: Button = $UI/DiffRoot/DiffEasy
@onready var diff_normal: Button = $UI/DiffRoot/DiffNormal
@onready var diff_hard: Button = $UI/DiffRoot/DiffHard
@onready var diff_back: Button = $UI/DiffRoot/DiffBack

@onready var settings_panel: Panel = $UI/SettingsPanel
@onready var settings_title: Label = $UI/SettingsPanel/SettingsTitle
@onready var sfx_label: Label = $UI/SettingsPanel/SfxLabel
@onready var sfx_toggle: CheckButton = $UI/SettingsPanel/SfxToggle
@onready var volume_label: Label = $UI/SettingsPanel/VolumeLabel
@onready var volume_slider: HSlider = $UI/SettingsPanel/VolumeSlider
@onready var volume_value: Label = $UI/SettingsPanel/VolumeValue
@onready var settings_back: Button = $UI/SettingsPanel/SettingsBack

var core
var ai
var ai_timer: Timer
var ui_font: SystemFont
var selected_id := -1
var selected_ids: Dictionary = {}
var hint_options: Array = []
var hint_index := 0
var hint_key := ""
var game_started := false
var settings_open := false
var sfx_enabled := true
var sfx_volume := 0.8
var fx_layer: Control
var _seen_resolve_seq := 0
var log_buffer: Array[String] = []
var ai_difficulty := 2  # 0 简单 / 1 普通 / 2 困难

var auto_ai              # 超时/自动出牌用的 AI（固定困难档，避免随机乱打）
var sfx: Dictionary = {}
var dealing := false
var pending_play_anim: Dictionary = {}
var turn_time_left := 0.0
var turn_timer_running := false
var last_tick_second := -1

const DIFFICULTY_NAMES := ["简单", "普通", "困难"]

func _ready() -> void:
	ui_font = SystemFont.new()
	ui_font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC",
		"Noto Sans CJK SC", "WenQuanYi Micro Hei", "sans-serif",
	])
	_style_ui()
	_build_tut_banner()

	ai_timer = Timer.new()
	ai_timer.one_shot = true
	ai_timer.wait_time = 1.5
	add_child(ai_timer)
	ai_timer.timeout.connect(_on_ai_timer)

	_load_sfx()
	auto_ai = Ai.new()
	auto_ai.level = Ai.SMART

	# 收牌动画用的浮层（盖在牌桌之上）
	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(fx_layer)

	core = GameCore.new()
	ai = Ai.new()
	core.log_line.connect(_on_log_line)
	core.state_changed.connect(_on_state_changed)

	play_button.pressed.connect(_on_play_pressed)
	pass_button.pressed.connect(_on_pass_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	restart_button.pressed.connect(_new_game)
	restart_game_button.pressed.connect(_new_game)
	menu_back_button.pressed.connect(_show_menu)
	level_button.pressed.connect(_open_settings)
	resized.connect(queue_redraw)

	menu_vs_ai.text = "传统玩法"
	menu_vs_ai.pressed.connect(_on_choose_difficulty)
	menu_vs_online.text = "新的玩法"
	menu_vs_online.pressed.connect(_on_solo_pressed)
	menu_settings.pressed.connect(_open_settings)
	menu_tutorial.pressed.connect(start_tutorial)
	diff_easy.pressed.connect(_start_game_with_difficulty.bind(0))
	diff_normal.pressed.connect(_start_game_with_difficulty.bind(1))
	diff_hard.pressed.connect(_start_game_with_difficulty.bind(2))
	diff_back.pressed.connect(_show_menu)
	settings_back.pressed.connect(_close_settings)
	sfx_toggle.toggled.connect(_on_sfx_toggled)
	volume_slider.value_changed.connect(_on_volume_changed)

	_load_settings()
	_apply_difficulty()
	_apply_audio_settings()
	_show_menu()

# ------------------------------------------------------------------ 主菜单 / 设置

func _show_menu() -> void:
	tut_on = false
	if tut_banner != null:
		tut_banner.visible = false
	if solo_ui != null:
		solo_ui.queue_free()
		solo_ui = null
	game_started = false
	ai_timer.stop()
	turn_timer_running = false
	turn_bar.visible = false
	timer_label.visible = false
	result_panel.visible = false
	result_dim.visible = false
	settings_panel.visible = false
	settings_open = false
	diff_root.visible = false
	menu_root.visible = true
	menu_hint.text = ""
	if fx_layer != null:
		for child in fx_layer.get_children():
			fx_layer.remove_child(child)
			child.queue_free()

## 点「人机对战」→ 先选难度
func _on_choose_difficulty() -> void:
	menu_root.visible = false
	diff_root.visible = true

## 选完难度才真正开局
func _start_game_with_difficulty(level: int) -> void:
	ai_difficulty = clampi(level, 0, 2)
	_apply_difficulty()
	diff_root.visible = false
	menu_root.visible = false
	settings_panel.visible = false
	menu_hint.text = ""
	game_started = true
	_new_game()

func _start_game() -> void:
	_start_game_with_difficulty(ai_difficulty)

## 单人「连环压制」：把 solo.tscn 叠在 UI 上，返回时销毁
var solo_ui = null

func _on_solo_pressed() -> void:
	_open_solo()

func _open_solo() -> void:
	if solo_ui != null:
		return
	menu_root.visible = false
	diff_root.visible = false
	settings_panel.visible = false
	result_panel.visible = false
	result_dim.visible = false
	menu_hint.text = ""
	solo_ui = load("res://scenes/duel.tscn").instantiate()
	if solo_ui.has_signal("back_requested"):
		solo_ui.back_requested.connect(_close_solo)
	add_child(solo_ui)
	$UI.visible = false

func _close_solo() -> void:
	$UI.visible = true
	if solo_ui != null:
		solo_ui.queue_free()
		solo_ui = null
	_show_menu()

func _open_settings() -> void:
	menu_hint.text = ""
	settings_open = true
	settings_panel.visible = true
	_sync_audio_ui()
	# 对局中打开设置：暂停 AI 行动和倒计时
	if game_started:
		ai_timer.stop()

func _close_settings() -> void:
	settings_open = false
	settings_panel.visible = false
	if game_started:
		_schedule()

# ------------------------------------------------------------------ 音效设置

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	sfx_enabled = bool(cfg.get_value("audio", "enabled", true))
	sfx_volume = clampf(float(cfg.get_value("audio", "volume", 0.8)), 0.0, 1.0)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "enabled", sfx_enabled)
	cfg.set_value("audio", "volume", sfx_volume)
	cfg.save(SETTINGS_PATH)

func _sync_audio_ui() -> void:
	sfx_toggle.set_pressed_no_signal(sfx_enabled)
	sfx_toggle.text = "开" if sfx_enabled else "关"
	volume_slider.set_value_no_signal(round(sfx_volume * 100.0))
	volume_slider.editable = sfx_enabled
	volume_value.text = "%d" % int(round(sfx_volume * 100.0))

func _on_sfx_toggled(pressed: bool) -> void:
	sfx_enabled = pressed
	_apply_audio_settings()
	_sync_audio_ui()
	_save_settings()
	if pressed:
		_play_sfx("deal")

func _on_volume_changed(value: float) -> void:
	sfx_volume = clampf(value / 100.0, 0.0, 1.0)
	volume_value.text = "%d" % int(round(value))
	_apply_audio_settings()
	_save_settings()

func _apply_audio_settings() -> void:
	for name in sfx:
		var player: AudioStreamPlayer = sfx[name]
		if not sfx_enabled:
			player.volume_db = -80.0
		else:
			player.volume_db = linear_to_db(maxf(sfx_volume, 0.001)) - 4.0

func _apply_difficulty() -> void:
	match ai_difficulty:
		0:
			ai.level = Ai.EASY
		1:
			ai.level = Ai.GREEDY
		_:
			ai.level = Ai.SMART
			ai.chain_trump_when_large = true

func _new_game() -> void:
	ai_timer.stop()
	selected_ids.clear()
	hint_options.clear()
	hint_index = 0
	hint_key = ""
	_seen_resolve_seq = 0
	selected_id = -1
	log_buffer.clear()
	log_text.text = ""
	result_panel.visible = false
	result_dim.visible = false
	turn_timer_running = false
	turn_bar.visible = false
	timer_label.visible = false

	# 发牌动画 + 音效：每张牌落位时响一下，发完立刻收声
	dealing = true
	_play_sfx("shuffle")
	get_tree().create_timer(DEAL_SECONDS).timeout.connect(_finish_deal)

	core.setup(0)

## 发完牌：立刻结束发牌状态，并把还在响的发牌音效掐掉
func _finish_deal() -> void:
	dealing = false
	if sfx.has("deal"):
		var player: AudioStreamPlayer = sfx["deal"]
		player.stop()

# ------------------------------------------------------------------ 音效

func _load_sfx() -> void:
	for name in SFX_NAMES:
		var player := AudioStreamPlayer.new()
		var path: String = SFX_DIR + str(name) + ".wav"
		var stream: AudioStream = null
		# 优先直接读 WAV 文件（编辑器里、命令行里都能用，也不会刷导入缓存的错误）；
		# 导出后的工程里原始 .wav 可能不在包内，再退回走导入资源。
		if FileAccess.file_exists(path) \
				and ClassDB.class_has_method("AudioStreamWAV", "load_from_file", true):
			stream = AudioStreamWAV.load_from_file(path)
		if stream == null and FileAccess.file_exists(path + ".import"):
			var res = load(path)
			if res is AudioStream:
				stream = res
		player.stream = stream
		player.volume_db = -7.0
		add_child(player)
		sfx[name] = player
		if stream == null:
			push_warning("音效缺失：%s" % path)

func _play_sfx(name: String) -> void:
	if not sfx_enabled or not sfx.has(name):
		return
	var player: AudioStreamPlayer = sfx[name]
	if player.stream != null:
		player.play()

# ------------------------------------------------------------------ 状态回调

func _on_state_changed() -> void:
	# 包牌：先把桌面牌飞进收牌人手里，再重绘
	var seq: int = int(core.last_resolve.get("seq", 0))
	var new_resolve := seq != _seen_resolve_seq
	if new_resolve:
		_seen_resolve_seq = seq
		if core.last_resolve.get("kind", "") == "bao":
			_animate_collect(int(core.last_resolve.get("defender", -1)))
	_render()
	if new_resolve and not core.last_draws.is_empty():
		_animate_draw(core.last_draws)
	_schedule()

## 包牌动画：桌面上的牌一张张飞进防守方的位置然后消失
func _animate_collect(defender: int) -> void:
	if defender < 0 or fx_layer == null:
		return
	var target_global := _seat_anchor(defender)
	var target_local := _global_to_local(fx_layer, target_global) - TABLE_CARD * 0.5

	var moving: Array = []
	for child in play_cards.get_children():
		if child is Control and not child is Label:
			moving.append(child)
	if moving.is_empty():
		return

	_play_sfx("play")
	for i in moving.size():
		var card: Control = moving[i]
		var global_pos: Vector2 = card.get_global_position()
		play_cards.remove_child(card)
		fx_layer.add_child(card)
		card.position = _global_to_local(fx_layer, global_pos)
		card.z_index = 400 + i
		var delay := 0.03 * i
		var tween := card.create_tween()
		tween.tween_property(card, "position", target_local, 0.36) \
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(card, "modulate:a", 0.0, 0.22) \
			.set_delay(delay + 0.14)
		tween.tween_callback(card.queue_free)

func _schedule() -> void:
	if tut_on:
		return
	if core.winner != -1:
		ai_timer.stop()
		turn_timer_running = false
		turn_bar.visible = false
		timer_label.visible = false
		_show_result()
		return
	if core.phase == "finished":
		ai_timer.stop()
		return
	if core.current == HUMAN:
		ai_timer.stop()
		# 轮到玩家：20 秒倒计时
		turn_time_left = TURN_LIMIT
		turn_timer_running = true
		last_tick_second = -1
		turn_bar.visible = true
		timer_label.visible = true
		turn_bar.progress = 1.0
		turn_bar.warning = false
		timer_label.text = "%.1fs" % TURN_LIMIT
		return
	turn_timer_running = false
	turn_bar.visible = false
	timer_label.visible = false
	ai_timer.start(_ai_delay())

## AI 的出牌间隔做成 1.1~2.4 秒的随机值，接近真人思考节奏
func _ai_delay() -> float:
	return randf_range(1.1, 2.4)

func _process(delta: float) -> void:
	# 教程：纯文字步骤 5 秒自动进入下一步
	if tut_on and tut_auto > 0.0:
		tut_auto -= delta
		if tut_auto <= 0.0:
			tut_next()
			return
	if not game_started or settings_open:
		return
	if not turn_timer_running or core.winner != -1 or core.current != HUMAN:
		return
	turn_time_left -= delta
	turn_bar.progress = clampf(turn_time_left / TURN_LIMIT, 0.0, 1.0)
	turn_bar.warning = turn_time_left <= 3.0
	timer_label.text = "%.1fs" % maxf(turn_time_left, 0.0)

	var second := int(ceil(turn_time_left))
	if second != last_tick_second and second >= 1 and second <= 3:
		last_tick_second = second
		_play_sfx("tick")

	if turn_time_left <= 0.0:
		_on_turn_timeout()

## 超时：由困难档 AI 替你出牌（压不过就自动不出）
func _on_turn_timeout() -> void:
	turn_timer_running = false
	turn_bar.visible = false
	timer_label.visible = false
	_play_sfx("timeout")
	_on_log_line("[color=#ff8a80]超时！系统自动出牌[/color]")
	var action: Dictionary = auto_ai.decide(core)
	var played := false
	if action.get("type", "") == "play":
		var cards: Array = action.cards
		played = _perform_play(HUMAN, cards, _hand_card_position(cards[0].get("id", -1)))
	if not played:
		core.pass_turn(HUMAN)

func _on_ai_timer() -> void:
	if tut_on:
		return
	if core.winner != -1 or core.current == HUMAN:
		return
	var action: Dictionary = ai.decide(core)
	if action.get("type", "") == "play":
		if _perform_play(core.current, action.cards, _seat_anchor(core.current)):
			return
	if core.pass_turn(core.current):
		return
	# 兜底：极端情况下不让界面卡死
	_on_log_line("[color=#ff8a80]%s 无合法动作，跳过[/color]" % SEAT_SHORT[core.current])
	ai_timer.start(0.8)

# ------------------------------------------------------------------ 出牌（带飞行动画）

func _perform_play(player: int, cards: Array, from_global: Vector2) -> bool:
	var ids: Array = []
	for card in cards:
		ids.append(card.get("id", -1))
	pending_play_anim = {"ids": ids, "from": from_global}
	var ok: bool = core.play_cards(player, cards)
	if not ok:
		pending_play_anim = {}
	return ok

func _seat_anchor(seat: int) -> Vector2:
	match seat:
		0: return hand_cards.get_global_rect().get_center()
		1: return left_cards.get_global_rect().get_center()
		2: return partner_cards.get_global_rect().get_center()
		_: return right_cards.get_global_rect().get_center()

## Control 没有 to_local()，布局里没有旋转/缩放，直接用全局坐标差换算
func _global_to_local(container: Control, global_pos: Vector2) -> Vector2:
	return global_pos - container.get_global_position()

func _hand_card_position(card_id: int) -> Vector2:
	for view in hand_cards.get_children():
		if view.card_data.get("id", -1) == card_id:
			return view.get_global_rect().get_center()
	return hand_cards.get_global_rect().get_center()

# ------------------------------------------------------------------ 玩家操作（可多选同点数）

func _on_card_pressed(card) -> void:
	if tut_locked():
		hint_label.text = "先看完这一步的说明"
		return
	if core.current != HUMAN or core.winner != -1:
		return
	var id: int = card.card_data.get("id", -1)
	var rank: int = card.card_data.get("rank", -1)
	# 只有「进攻」要求同点数；防守、补牌都可以混着选
	if core.phase == "attack":
		var selected_rank := _selected_rank()
		if selected_rank >= 0 and selected_rank != rank:
			selected_ids.clear()
	if selected_ids.has(id):
		selected_ids.erase(id)
	else:
		selected_ids[id] = true
	_refresh_hand_selection()
	_update_buttons()

	# 多选时给出提示：进攻时同点数可以只出其中几张；防守/补牌可以选不同点数
	var picked := _selected_cards()
	if picked.size() >= 2:
		if core.phase == "defend":
			hint_label.text = "已选 %d 张（要盖住 %d 张）→ 点「出牌」；再点手牌可以增减" % [
				picked.size(), _pending_group_size()]
		elif core.phase == "supplement":
			hint_label.text = "已选 %d 张（补牌可以混点数）→ 点「出牌」；再点手牌可以增减" % picked.size()
		else:
			var picked_rank: int = picked[0].rank
			var owned := 0
			for c in core.hands[HUMAN]:
				if c.rank == picked_rank:
					owned += 1
			hint_label.text = "已选 %d 张 %s（手里共 %d 张）→ 点「出牌」；再点手牌可以增减" % [
				picked.size(), core.rank_text(picked_rank), owned]

func _selected_rank() -> int:
	for card in core.hands[HUMAN]:
		if selected_ids.has(card.id):
			return card.rank
	return -1

func _selected_cards() -> Array:
	var out: Array = []
	for card in core.hands[HUMAN]:
		if selected_ids.has(card.id):
			out.append(card)
	return out

func _refresh_hand_selection() -> void:
	for view in hand_cards.get_children():
		var picked := selected_ids.has(view.card_data.get("id", -1))
		view.selected = picked
		# 选中的牌往上抬起一点，多选时看得更清楚
		view.position.y = -10.0 if picked else 0.0

func _on_play_pressed() -> void:
	if tut_locked():
		hint_label.text = "先看完这一步的说明"
		return
	if core.current != HUMAN or core.winner != -1:
		return
	var cards := _selected_cards()
	if cards.is_empty():
		hint_label.text = "先点手牌（同点数可以多选），再点「出牌」"
		return
	if not core.can_play(HUMAN, cards):
		hint_label.text = core.invalid_reason(HUMAN, cards)
		return
	var phase_before: String = str(core.phase)
	if _perform_play(HUMAN, cards, _hand_card_position(cards[0].id)):
		selected_ids.clear()
		_tut_on_played(cards.size(), phase_before)

func _on_pass_pressed() -> void:
	if tut_locked():
		hint_label.text = "先看完这一步的说明"
		return
	if core.current != HUMAN or core.winner != -1:
		return
	core.pass_turn(HUMAN)

## 提示：自动选中一套合法出牌；连点可以在所有合法方案之间轮换
func _on_hint_pressed() -> void:
	if core.current != HUMAN or core.winner != -1:
		return

	var key := "%d|%s|%d" % [core.turn_no, core.phase, core.plays.size()]
	if key != hint_key:
		hint_key = key
		hint_options = core.legal_groups(HUMAN)
		# 按「这套牌的总价值」从便宜到贵排：进攻/补牌时等于点数小的优先，
		# 防守时等于「尽量少花大牌和万能牌」
		hint_options.sort_custom(func(a, b): return _set_cost(a) < _set_cost(b))
		hint_index = 0

	if hint_options.is_empty():
		selected_ids.clear()
		_refresh_hand_selection()
		if core.phase == "defend":
			hint_label.text = "这一手你压不住（%d 张要逐张压），只能点「不出」" % _pending_group_size()
		elif core.phase == "supplement":
			hint_label.text = "没有能补的点数，点「不出」结束本轮"
		else:
			hint_label.text = "现在没有能出的牌"
		return

	var group: Array = hint_options[hint_index % hint_options.size()]
	hint_index += 1
	selected_ids.clear()
	for card in group:
		selected_ids[card.id] = true
	_refresh_hand_selection()
	_update_buttons()
	hint_label.text = "建议 %d/%d：出 %s　→ 再点「提示」换一套，点「出牌」确认" % [
		hint_index, hint_options.size(), core.cards_text(group)]

func _unhandled_input(event: InputEvent) -> void:
	# 全部操作走鼠标，不再绑定键盘快捷键
	pass

# ------------------------------------------------------------------ 渲染

func _render() -> void:
	_render_trump()
	_render_status()
	_render_seats()
	_render_draw_pile()
	_render_play()
	_render_hand()
	_render_hint()
	_update_buttons()

## 公共牌堆：叠 1~3 张牌背 + 剩余张数
func _render_draw_pile() -> void:
	_clear(draw_back_host)
	var remaining: int = core.draw_pile.size()
	for i in mini(remaining, 3):
		var card := CardScene.instantiate()
		card.face_up = false
		card.card_size = Vector2(64, 90)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		draw_back_host.add_child(card)
		card.position = Vector2(i * 3.0, -i * 3.0)
	draw_label.text = "公共牌堆\n%d 张" % remaining if remaining > 0 else "公共牌堆\n已摸完"
	draw_label.add_theme_color_override("font_color",
			Color(1, 1, 1, 0.85) if remaining > 0 else Color("#ff8f7a"))

func _draw_pile_anchor() -> Vector2:
	return draw_back_host.get_global_rect().get_center()

## 回合结束摸牌：牌背从公共牌堆飞向每个摸牌的人
func _animate_draw(draws: Array) -> void:
	if fx_layer == null or draws.is_empty():
		return
	var from := _global_to_local(fx_layer, _draw_pile_anchor())
	var index := 0
	for entry in draws:
		var target := _global_to_local(fx_layer, _seat_anchor(int(entry.seat)))
		for i in int(entry.count):
			var card := CardScene.instantiate()
			card.face_up = false
			card.card_size = Vector2(48, 68)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fx_layer.add_child(card)
			card.position = from
			card.z_index = 200 + index
			var delay := 0.045 * index
			var tween := card.create_tween()
			tween.tween_property(card, "position", target, 0.30) \
				.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.parallel().tween_property(card, "modulate:a", 0.0, 0.20) \
				.set_delay(delay + 0.16)
			tween.tween_callback(card.queue_free)
			index += 1
	_play_sfx("deal")

func _render_trump() -> void:
	var name: String = core.SUIT_NAMES[core.trump_suit]
	var symbol: String = core.SUIT_SYMBOLS[core.trump_suit]
	trump_label.text = "%s %s" % [name, symbol]
	var red: bool = core.trump_suit == 1 or core.trump_suit == 2
	trump_label.add_theme_color_override("font_color", Color("#ff8f7a") if red else Color("#ffe9a8"))

func _render_status() -> void:
	if core.winner != -1:
		status_label.text = "本局结束"
		return
	var action := ""
	match core.phase:
		"attack":
			action = "进攻 · 请出牌（本队已出 %d / %d 张）" % [core.team_cards_played(), core.MAX_TEAM_PLAYS]
		"defend":
			if core._pending >= 0 and core._pending < core.plays.size():
				var group: Array = core.plays[core._pending].cards
				action = "防守 · 要逐张压住 %s（共 %d 张）" % [core.cards_text(group), group.size()]
			else:
				action = "防守"
		"supplement":
			action = "补牌 · 补本轮出过的点数"
	if core.current == HUMAN:
		status_label.text = "轮到你 —— %s" % action
	else:
		status_label.text = "%s —— %s" % [SEAT_SHORT[core.current], action]

func _render_seats() -> void:
	partner_name.text = "队友（上家）" + _hand_text(2) + _role_tag(2)
	left_name.text = "左家" + _finish_tag(1) + _role_tag(1)
	left_count.text = _count_text(1)
	right_name.text = "右家" + _finish_tag(3) + _role_tag(3)
	right_count.text = _count_text(3)

	partner_name.add_theme_color_override("font_color", _seat_color(2))
	left_name.add_theme_color_override("font_color", _seat_color(1))
	right_name.add_theme_color_override("font_color", _seat_color(3))

	_render_backs(partner_cards, core.hands[2].size(), true)
	_render_backs(left_cards, core.hands[1].size(), false)
	_render_backs(right_cards, core.hands[3].size(), true)

func _hand_text(seat: int) -> String:
	var place: int = core.finish_place[seat]
	if place > 0:
		return "· 已出完 第%d名 +%d" % [place, core.FINISH_POINTS[place - 1]]
	return "· 手牌 %d" % core.hands[seat].size()

func _count_text(seat: int) -> String:
	if core.finish_place[seat] > 0:
		return "已出完"
	return "手牌 %d" % core.hands[seat].size()

func _finish_tag(seat: int) -> String:
	var place: int = core.finish_place[seat]
	if place <= 0:
		return ""
	return "（第%d名 +%d）" % [place, core.FINISH_POINTS[place - 1]]

## 标注本轮的进攻方 / 防守方
func _role_tag(seat: int) -> String:
	if core.winner != -1:
		return ""
	if seat == core.attacker:
		return " ◀进攻"
	if seat == core.defender:
		return " ◀防守"
	return ""

func _seat_color(seat: int) -> Color:
	if core.winner != -1:
		return Color(1, 1, 1, 0.88)
	if core.current == seat:
		return Color("#fff2a8")
	if seat == core.attacker:
		return Color("#ffcf6b")
	if core.defender == seat:
		return Color("#ff9e9e")
	return Color(1, 1, 1, 0.88)

func _render_backs(container: Control, count: int, horizontal: bool) -> void:
	_clear(container)
	var shown: int = mini(count, 8)
	var size := SEAT_CARD if horizontal else SEAT_CARD_SIDE
	var step := 34.0 if horizontal else 24.0
	if horizontal:
		step = minf(step, maxf(16.0, (container.size.x - size.x) / maxf(1.0, shown - 1)))
	var start := Vector2.ZERO
	if horizontal:
		start.x = maxf(0.0, (container.size.x - (step * (shown - 1) + size.x)) * 0.5)
	else:
		start.x = maxf(0.0, (container.size.x - size.x) * 0.5)
	for i in shown:
		var card := CardScene.instantiate()
		card.card_size = size
		card.face_up = false
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.add_child(card)
		card.position = start + (Vector2(step * i, 0) if horizontal else Vector2(0, step * i))
		card.z_index = i

	# 开局发牌：座位上的牌背也从桌面中央飞过去，每落一张响一下
	if dealing:
		var deck_local: Vector2 = _global_to_local(container, DECK_ANCHOR) - size * 0.5
		var index := 0
		for child in container.get_children():
			var target: Vector2 = child.position
			child.position = deck_local
			var tween := child.create_tween()
			tween.tween_property(child, "position", target, 0.25) \
				.set_delay(0.02 + 0.035 * index).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_callback(_play_sfx.bind("deal"))
			index += 1

func _render_play() -> void:
	_clear(play_cards)
	var items: Array = core.plays
	if items.is_empty():
		play_title.text = "桌面 · 等待出牌"
		return
	play_title.text = "桌面 · %s 进攻 → %s 防守　攻方已出 %d / %d 张" % [
		SEAT_SHORT[core.attacker], SEAT_SHORT[core.defender] if core.defender >= 0 else "无人",
		core.team_cards_played(), core.MAX_TEAM_PLAYS]

	# 组内每张错开 30；后出的组横向压住上一组 22px、并整体下移，做出「压上去」的层次
	var widths: Array = []
	var total := 0.0
	for i in items.size():
		var w: float = TABLE_CARD.x + 30.0 * (items[i].cards.size() - 1)
		widths.append(w)
		total += w
		if i > 0:
			total -= 18.0
	var start_x := maxf(8.0, (1200.0 - total) * 0.5)
	var pile_height: float = TABLE_CARD.y + (items.size() - 1) * 22.0
	var start_y := maxf(4.0, (330.0 - pile_height) * 0.5)

	var pending_ids: Array = pending_play_anim.get("ids", [])
	var x := start_x
	for gi in items.size():
		var item: Dictionary = items[gi]
		var base_y := start_y + gi * 22.0
		if gi > 0:
			x -= 18.0
		for ci in item.cards.size():
			var data: Dictionary = item.cards[ci]
			var card := CardScene.instantiate()
			card.suit = data.suit
			card.rank = data.rank
			card.card_data = data
			card.trump_suit = core.trump_suit
			card.card_size = TABLE_CARD
			card.face_up = true
			card.owner_tint = _team_color(item.player)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			play_cards.add_child(card)
			var target := Vector2(x + ci * 30.0, base_y)
			if pending_ids.has(data.id):
				var from_global: Vector2 = pending_play_anim["from"]
				card.position = _global_to_local(play_cards, from_global) \
						- TABLE_CARD * 0.5 + Vector2(ci * 12.0, -10.0)
				var tween := card.create_tween()
				tween.tween_property(card, "position", target, 0.22) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tween.tween_callback(_play_sfx.bind("play"))
			else:
				card.position = target
			card.z_index = gi * 100 + ci
		x += widths[gi]

	if not pending_ids.is_empty():
		pending_play_anim = {}

## 桌上用颜色区分敌我（你方蓝、对方红），比文字标签更不占地方
func _team_color(player: int) -> Color:
	return Color("#7fc4ff") if (player == HUMAN or player == 2) else Color("#ff8f8f")

func _render_hand() -> void:
	_clear(hand_cards)
	var hand: Array = core.hands[HUMAN]
	hand_label.text = "你的手牌 · %d 张%s" % [hand.size(), _human_role()]
	if hand.is_empty():
		hand_label.text = "你的手牌 · 已出完"
	for i in hand.size():
		var card := CardScene.instantiate()
		card.suit = hand[i].suit
		card.rank = hand[i].rank
		card.card_data = hand[i]
		card.trump_suit = core.trump_suit
		card.card_size = HAND_CARD
		card.face_up = true
		card.pressed.connect(_on_card_pressed)
		hand_cards.add_child(card)
	_layout_row(hand_cards.get_children(), HAND_CARD, 1080.0, 8.0)
	_refresh_hand_selection()

	# 开局发牌：从桌面中央飞到手上，每落一张响一下
	if dealing:
		var deck_local: Vector2 = _global_to_local(hand_cards, DECK_ANCHOR) - HAND_CARD * 0.5
		for i in hand_cards.get_child_count():
			var view = hand_cards.get_child(i)
			var target: Vector2 = view.position
			view.position = deck_local
			var tween := view.create_tween()
			tween.tween_property(view, "position", target, 0.25) \
				.set_delay(0.06 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_callback(_play_sfx.bind("deal"))

func _layout_row(nodes: Array, size: Vector2, box_width: float, gap: float) -> void:
	var n := nodes.size()
	if n == 0:
		return
	var step := size.x + gap
	var total := step * (n - 1) + size.x
	if total > box_width:
		step = maxf(58.0, (box_width - size.x) / maxf(1.0, n - 1))
		total = step * (n - 1) + size.x
	var start_x := (box_width - total) * 0.5
	for i in n:
		nodes[i].position = Vector2(start_x + step * i, 0)
		nodes[i].z_index = i

func _human_role() -> String:
	if core.winner != -1:
		return ""
	if core.attacker == HUMAN:
		return "（进攻方）"
	if core.defender == HUMAN:
		return "（防守方）"
	if core.current == HUMAN and core.phase == "supplement":
		return "（补牌）"
	return "（等队友）"

func _render_hint() -> void:
	if core.winner != -1:
		hint_label.text = "点「再来一局」重新开始"
		return
	if core.current != HUMAN:
		hint_label.text = "等待 %s 行动…" % SEAT_SHORT[core.current]
		return
	match core.phase:
		"attack":
			hint_label.text = "选牌 → 「出牌」进攻（同点数可以一次出多张）"
		"defend":
			var need: int = _pending_group_size()
			if core.legal_groups(HUMAN).is_empty():
				hint_label.text = "你压不住这一手（%d 张），只能点「不出」（会包牌）" % need
			else:
				hint_label.text = "要用 %d 张牌把 %s 逐张压住（可以选不同点数）：每张要么同花色更大、要么用万能牌" % [
					need, _pending_text()]
		"supplement":
			if core.legal_groups(HUMAN).is_empty():
				hint_label.text = "没有能补的点数，点「不出」结束本轮"
			else:
				hint_label.text = "可以补本轮出过的点数（%s），同点数可多选 → 「出牌」；不想补就点「不出」" % _table_ranks_text()

func _set_cost(cards: Array) -> float:
	var total := 0.0
	for card in cards:
		total += float(card.rank)
		if card.suit == core.trump_suit:
			total += 20.0
	return total

func _pending_group_size() -> int:
	if core._pending < 0 or core._pending >= core.plays.size():
		return 1
	return core.plays[core._pending].cards.size()

func _pending_text() -> String:
	if core._pending < 0 or core._pending >= core.plays.size():
		return "这张"
	return core.cards_text(core.plays[core._pending].cards)

func _table_ranks_text() -> String:
	var seen := {}
	var parts: Array[String] = []
	for item in core.plays:
		for card in item.cards:
			var r: int = card.rank
			if not seen.has(r):
				seen[r] = true
				parts.append(core.rank_text(r))
	return " / ".join(PackedStringArray(parts))

func _update_buttons() -> void:
	var my_turn: bool = core.current == HUMAN and core.winner == -1
	play_button.disabled = not my_turn
	pass_button.disabled = not (my_turn and (core.phase == "defend" or core.phase == "supplement"))
	hint_button.disabled = not my_turn

func _show_result() -> void:
	# 清掉还在飞的收牌动画，别盖住结算面板
	if fx_layer != null:
		for child in fx_layer.get_children():
			fx_layer.remove_child(child)
			child.queue_free()
	result_dim.visible = true
	result_panel.visible = true
	var won: bool = core.winner == 0
	_play_sfx("win" if won else "lose")
	var scores: Array = core.team_scores
	if scores[0] > scores[1]:
		result_label.text = "你方胜利！"
	elif scores[1] > scores[0]:
		result_label.text = "对方胜利……"
	else:
		result_label.text = "平局"
	result_label.add_theme_color_override("font_color", Color("#ffd75e") if won else Color("#ff9e9e"))

	var order_parts: Array[String] = []
	for i in core.finish_order.size():
		order_parts.append("%d. %s +%d" % [
			i + 1, SEAT_SHORT[core.finish_order[i]], core.FINISH_POINTS[i]])
	result_detail.text = "比分　你方 %d  :  %d 对方\n%s\n本局 %d 轮　·　万能花色：%s %s" % [
		scores[0], scores[1],
		"　".join(PackedStringArray(order_parts)),
		core.turn_no,
		core.SUIT_NAMES[core.trump_suit], core.SUIT_SYMBOLS[core.trump_suit],
	]

func _on_log_line(text: String) -> void:
	log_buffer.append(text)
	while log_buffer.size() > 200:
		log_buffer.pop_front()
	log_text.text = "\n".join(PackedStringArray(log_buffer))
	if log_text.get_line_count() > 0:
		log_text.scroll_to_line(log_text.get_line_count() - 1)

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

# ------------------------------------------------------------------ 样式

func _style_ui() -> void:
	var labels := [trump_title, trump_label, status_label, partner_name, left_name, left_count,
		right_name, right_count, play_title, log_title, hand_label, hint_label,
		result_label, result_detail, timer_label, draw_label]
	for label in labels:
		label.add_theme_font_override("font", ui_font)

	timer_label.add_theme_font_size_override("font_size", 27)
	timer_label.add_theme_color_override("font_color", Color("#f2c14e"))
	draw_label.add_theme_font_size_override("font_size", 22)
	draw_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))

	trump_title.add_theme_font_size_override("font_size", 22)
	trump_title.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	trump_label.add_theme_font_size_override("font_size", 40)
	status_label.add_theme_font_size_override("font_size", 34)
	status_label.add_theme_color_override("font_color", Color("#f2f6ff"))
	play_title.add_theme_font_size_override("font_size", 24)
	play_title.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	log_title.add_theme_font_size_override("font_size", 23)
	hand_label.add_theme_font_size_override("font_size", 24)
	hand_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	hint_label.add_theme_font_size_override("font_size", 23)
	hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	result_label.add_theme_font_size_override("font_size", 56)
	result_detail.add_theme_font_size_override("font_size", 26)
	result_detail.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
	for label in [partner_name, left_name, right_name, left_count, right_count]:
		label.add_theme_font_size_override("font_size", 23)

	log_text.add_theme_font_override("normal_font", ui_font)
	log_text.add_theme_font_size_override("normal_font_size", 19)
	log_text.add_theme_color_override("default_color", Color(1, 1, 1, 0.85))

	$UI/TrumpPanel.add_theme_stylebox_override("panel", _panel_style())
	$UI/LogPanel.add_theme_stylebox_override("panel", _panel_style())
	var result_style := _panel_style()
	result_style.bg_color = Color(0.05, 0.07, 0.1, 0.96)
	result_style.border_color = Color("#d9a441")
	$UI/ResultPanel.add_theme_stylebox_override("panel", result_style)

	_style_button(play_button, Color("#f2c14e"), Color("#1b1826"))
	_style_button(pass_button, Color("#2f2a4a"), Color("#e8e4ff"))
	_style_button(hint_button, Color("#24405c"), Color("#cfe6ff"))
	_style_button(restart_button, Color("#f2c14e"), Color("#1b1826"))
	_style_button(restart_game_button, Color("#2f2a4a"), Color("#e8e4ff"))
	restart_game_button.add_theme_font_size_override("font_size", 22)
	_style_button(level_button, Color("#2f2a4a"), Color("#e8e4ff"))
	level_button.add_theme_font_size_override("font_size", 22)

	# 对局界面右上角「返回主菜单」（在「重开一局」左侧）
	var back_menu_button := Button.new()
	back_menu_button.name = "BackToMenuButton"
	back_menu_button.text = "返回主菜单"
	back_menu_button.position = Vector2(1500, 20)
	back_menu_button.size = Vector2(172, 42)
	back_menu_button.z_index = 5
	$UI.add_child(back_menu_button)
	_style_button(back_menu_button, Color("#2f2a4a"), Color("#e8e4ff"))
	back_menu_button.add_theme_font_size_override("font_size", 22)
	back_menu_button.pressed.connect(_show_menu)

	# ---- 难度选择 ----
	for label in [diff_title, diff_sub]:
		label.add_theme_font_override("font", ui_font)
	diff_title.add_theme_font_size_override("font_size", 64)
	diff_title.add_theme_color_override("font_color", Color("#f2c14e"))
	diff_sub.add_theme_font_size_override("font_size", 26)
	diff_sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	_style_button(diff_easy, Color("#26394f"), Color("#bcdcff"))
	_style_button(diff_normal, Color("#463d30"), Color("#ffe9c2"))
	_style_button(diff_hard, Color("#4a2f2d"), Color("#ffc9c2"))
	_style_button(diff_back, Color("#2b2740"), Color("#e8e4ff"))
	for button in [diff_easy, diff_normal, diff_hard, diff_back]:
		button.add_theme_font_size_override("font_size", 34)

	# ---- 主菜单 ----
	for label in [menu_title_label, menu_sub_label, menu_hint]:
		label.add_theme_font_override("font", ui_font)
	menu_title_label.add_theme_font_size_override("font_size", 88)
	menu_title_label.add_theme_color_override("font_color", Color("#f2c14e"))
	# 像素风硬投影
	menu_title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	menu_title_label.add_theme_constant_override("shadow_offset_x", 4)
	menu_title_label.add_theme_constant_override("shadow_offset_y", 4)
	menu_sub_label.add_theme_font_size_override("font_size", 28)
	menu_sub_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	menu_hint.add_theme_font_size_override("font_size", 26)
	menu_hint.add_theme_color_override("font_color", Color("#ff9f8a"))

	_style_button(menu_vs_ai, Color("#f2c14e"), Color("#1b1826"))
	_style_button(menu_vs_online, Color("#f2c14e"), Color("#1b1826"))
	_style_button(menu_settings, Color("#2f2a4a"), Color("#e8e4ff"))
	_style_button(menu_tutorial, Color("#24405c"), Color("#cfe6ff"))
	for button in [menu_vs_ai, menu_vs_online, menu_settings, menu_tutorial]:
		button.add_theme_font_size_override("font_size", 34)

	# ---- 设置面板 ----
	var settings_style := _panel_style()
	settings_style.bg_color = Color(0.055, 0.05, 0.09, 0.995)
	settings_style.border_color = Color("#d9a441")
	settings_panel.add_theme_stylebox_override("panel", settings_style)
	for label in [settings_title, sfx_label, volume_label, volume_value]:
		label.add_theme_font_override("font", ui_font)
	settings_title.add_theme_font_size_override("font_size", 54)
	settings_title.add_theme_color_override("font_color", Color("#f2c14e"))
	sfx_label.add_theme_font_size_override("font_size", 38)
	volume_label.add_theme_font_size_override("font_size", 38)
	volume_value.add_theme_font_size_override("font_size", 34)
	volume_value.add_theme_color_override("font_color", Color(1, 1, 1, 0.78))
	sfx_toggle.add_theme_font_override("font", ui_font)
	sfx_toggle.add_theme_font_size_override("font_size", 34)
	_style_button(settings_back, Color("#f2c14e"), Color("#1b1826"))
	settings_back.add_theme_font_size_override("font_size", 34)
	_style_button(menu_back_button, Color("#2f2a4a"), Color("#e8e4ff"))

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#151326")
	s.border_color = Color("#3b3560")
	s.set_border_width_all(3)
	s.set_corner_radius_all(0)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 4
	s.shadow_offset = Vector2(4, 4)
	return s

func _style_button(button: Button, bg: Color, fg: Color) -> void:
	button.add_theme_font_override("font", ui_font)
	button.add_theme_font_size_override("font_size", 28)
	# 像素风皮肤：阶梯圆角 + 深色描边 + 棋盘底 + 右下硬阴影
	button.add_theme_stylebox_override("normal", PixelButton.make_skin(bg))
	button.add_theme_stylebox_override("hover", PixelButton.make_skin(bg, true))
	button.add_theme_stylebox_override("pressed", PixelButton.make_skin(bg, false, true))
	button.add_theme_stylebox_override("disabled", PixelButton.make_skin(Color("#262238"), false, true))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", fg)
	button.add_theme_color_override("font_hover_color", fg)
	button.add_theme_color_override("font_pressed_color", fg)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	# 像素风文字阴影（1 像素硬投影）
	button.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	button.add_theme_constant_override("shadow_offset_x", 2)
	button.add_theme_constant_override("shadow_offset_y", 2)
	_wire_click_fx(button)

## 点击效果：按下缩一下、松开弹回，并响一声 tick
func _wire_click_fx(button: Button) -> void:
	if button.has_meta("click_fx"):
		return
	button.set_meta("click_fx", true)
	button.button_down.connect(_btn_fx_down.bind(button))
	button.button_up.connect(_btn_fx_up.bind(button))
	button.pressed.connect(_play_sfx.bind("tick"))

func _btn_fx_down(button: Button) -> void:
	button.pivot_offset = button.size * 0.5
	var tw := button.create_tween()
	tw.tween_property(button, "scale", Vector2(0.94, 0.94), 0.05) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _btn_fx_up(button: Button) -> void:
	var tw := button.create_tween()
	tw.tween_property(button, "scale", Vector2.ONE, 0.09) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## 像素风桌面：深色底 + 棋盘格 + 出牌区方框
# ------------------------------------------------------------------ 新手教程

## 7 步教程：文字 + 固定局面，操作步骤等玩家自己完成
const TUT_STEPS := [
	{
		"title": "① 开局",
		"body": "牌池中为 36 张牌（6、7、8、9、10、J、Q、K、A）。\n开局先抽选万能花色，左上角为本局【万能花色】—— 它可以压制任何其他花色的牌。\n你和对面是一家，左右为一家，每人分得 6 张牌，剩余 12 张进入公共牌堆。",
		"setup": 0,
	},
	{
		"title": "② 出牌",
		"body": "点手牌选中，再点「出牌」。同点数的牌可以一次出多张。\n你这儿有 3 张 8 —— 试着只选【2 张 8】打出去，剩下 1 张万能花色 8 留在手里。\n（万能花色是方块：方块 8 那张尽量不要打掉。）",
		"wait": "playMulti",
	},
	{
		"title": "③ 包牌 / 翻牌",
		"body": "对方把你每张牌都压住 → 【翻牌】：桌面上的牌作废，飞进弃牌堆。\n对方压不住、或者不想压 → 【包牌】：桌面上的牌全部被对方收走。",
	},
	{
		"title": "④ 补牌",
		"body": "在你或者队友作为进攻方时，可以在防守方压完牌后追加当前回合桌面上相同点数的任意牌。\n现在桌上出现过 10 —— 选中手里那张 10，点「出牌」补上去试试。",
		"wait": "supplement",
		"setup": 3,
	},
	{
		"title": "⑤ 轮到你防守",
		"body": "对方进攻时，你要用同样张数的牌把每一张都压住。\n右家已经出了 9♠，选一张能压住它的牌（同花色更大，或者用万能花色 方块），点「出牌」。",
		"wait": "defend",
		"setup": 4,
	},
	{
		"title": "⑥ 一张压一张",
		"body": "对方出 2 张，你就得用 2 张分别压住 —— 两张的点数可以不一样。\n右家出了 10♠ 10♥，你手里有 K♠ 和 Q♥ —— 选中这两张，点「出牌」把它们压住。",
		"wait": "defend",
		"setup": 5,
	},
	{
		"title": "⑦ 结算",
		"body": "先出完手牌：第 1 名 +6 分、第 2 名 +5 分、第 3 名 +2 分、最后一名 0 分。\n同队两人分数相加，分高的队获胜。教程到这儿，去自己打一局吧！",
	},
]

var tut_on := false
var tut_step := 0
var tut_auto := 0.0
var tut_banner: Control
var tut_title: Label
var tut_body: Label
var tut_next_btn: Button
var tut_exit_btn: Button

func _build_tut_banner() -> void:
	tut_banner = Control.new()
	tut_banner.z_index = 20
	tut_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	tut_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(tut_banner)

	var panel := Panel.new()
	panel.position = Vector2(1460, 96)
	panel.size = Vector2(440, 520)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	tut_banner.add_child(panel)

	tut_title = Label.new()
	tut_title.position = Vector2(16, 10)
	tut_title.size = Vector2(408, 32)
	tut_title.add_theme_font_override("font", ui_font)
	tut_title.add_theme_font_size_override("font_size", 24)
	tut_title.add_theme_color_override("font_color", Color("#f2c14e"))
	panel.add_child(tut_title)

	tut_body = Label.new()
	tut_body.position = Vector2(16, 48)
	tut_body.size = Vector2(408, 356)
	tut_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tut_body.add_theme_font_override("font", ui_font)
	tut_body.add_theme_font_size_override("font_size", 16)
	tut_body.add_theme_color_override("font_color", Color(1, 1, 1, 0.86))
	panel.add_child(tut_body)

	tut_next_btn = Button.new()
	tut_next_btn.position = Vector2(16, 430)
	tut_next_btn.size = Vector2(200, 44)
	_style_button(tut_next_btn, Color("#f2c14e"), Color("#1b1826"))
	tut_next_btn.add_theme_font_size_override("font_size", 28)
	tut_next_btn.text = "明白了"
	tut_next_btn.pressed.connect(tut_next)
	panel.add_child(tut_next_btn)

	tut_exit_btn = Button.new()
	tut_exit_btn.position = Vector2(230, 430)
	tut_exit_btn.size = Vector2(200, 44)
	_style_button(tut_exit_btn, Color("#2f2a4a"), Color("#e8e4ff"))
	tut_exit_btn.add_theme_font_size_override("font_size", 22)
	tut_exit_btn.text = "退出教程"
	tut_exit_btn.pressed.connect(tut_exit)
	panel.add_child(tut_exit_btn)

	tut_banner.visible = false

func start_tutorial() -> void:
	menu_root.visible = false
	diff_root.visible = false
	settings_panel.visible = false
	result_panel.visible = false
	result_dim.visible = false
	menu_hint.text = ""
	game_started = true
	tut_on = true
	tut_banner.visible = true
	ai_difficulty = 2
	_apply_difficulty()
	tut_goto(0)

func tut_goto(step: int) -> void:
	tut_step = step
	tut_auto = 0.0
	var s: Dictionary = TUT_STEPS[step]
	if s.has("setup"):
		tut_build_board(int(s.setup))
	_tut_show()
	_render()

func _tut_show() -> void:
	var s: Dictionary = TUT_STEPS[tut_step]
	tut_title.text = String(s.title)
	tut_body.text = String(s.body)
	var last := tut_step == TUT_STEPS.size() - 1
	var first := tut_step == 0
	tut_next_btn.visible = first or last
	tut_next_btn.text = "去对局" if last else "明白了"
	tut_exit_btn.text = "再来一遍" if last else "退出教程"
	# 纯文字步骤 5 秒后自动进入下一步；操作步骤等玩家动手
	tut_auto = 0.0 if (s.has("wait") or last or first) else 5.0

## 教程用的固定局面。kind 决定摆哪一幕，保证「文字说什么，画面就是什么」。
## 万能花色固定为 方块（suit 2）。
func tut_build_board(kind: int) -> void:
	selected_ids.clear()
	hint_label.text = ""
	_seen_resolve_seq = 0
	pending_play_anim = {}
	result_panel.visible = false
	result_dim.visible = false
	dealing = false
	turn_timer_running = false
	timer_label.visible = false
	turn_bar.visible = false

	var c = core
	var mk := func(rank: int, suit: int) -> Dictionary:
		return {"id": suit * 9 + (rank - 6) + 1, "suit": suit, "rank": rank}

	if kind == 0:
		# ① 开局：固定发牌，你先攻
		c.setup(1)
		c.trump_suit = 2
		c.hands[0] = [mk.call(8, 0), mk.call(8, 1), mk.call(8, 2), mk.call(13, 3), mk.call(12, 0), mk.call(6, 1)]
		c.hands[1] = [mk.call(10, 0), mk.call(9, 0), mk.call(7, 3), mk.call(6, 3), mk.call(11, 3), mk.call(8, 3)]
		c.hands[2] = [mk.call(13, 1), mk.call(12, 2), mk.call(11, 0), mk.call(9, 1), mk.call(7, 1), mk.call(6, 0)]
		c.hands[3] = [mk.call(14, 3), mk.call(10, 1), mk.call(10, 2), mk.call(9, 2), mk.call(7, 2), mk.call(6, 2)]
		var used := {}
		for p in 4:
			for card in c.hands[p]:
				used[card.id] = true
		var deck: Array = []
		var next_id := 0
		for suit in 4:
			for rank in range(6, 15):
				next_id += 1
				deck.append({"id": next_id, "suit": suit, "rank": rank})
		var pile: Array = []
		for card in deck:
			if not used.has(card.id):
				pile.append(card)
		c.draw_pile = pile
		c.discard = []
		c.plays = []
		c.played_cards = []
		c.finish_order = []
		c.finish_place = [-1, -1, -1, -1]
		c.team_scores = [0, 0]
		c.winner = -1
		c.turn_no = 0
		log_buffer = []
		log_text.text = ""
		c.start_turn(0)
		c.state_changed.emit()
		_play_sfx("deal")
		return

	# 其余局面都是「已发完牌」，直接铺到对应阶段
	c.trump_suit = 2
	c.draw_pile = []
	c.discard = []
	c.plays = []
	c.played_cards = []
	c.winner = -1
	c.finish_order = []
	c.finish_place = [-1, -1, -1, -1]
	c.team_scores = [0, 0]
	c.turn_no = 1

	if kind == 3:
		# ④ 补牌：你出 10♠，右家用 J♠ 压住，轮到你补桌面上出现过的 10
		c.hands[0] = [mk.call(10, 1), mk.call(8, 2), mk.call(13, 3), mk.call(12, 0), mk.call(6, 1), mk.call(9, 3)]
		c.hands[1] = [mk.call(10, 2), mk.call(9, 0), mk.call(7, 3), mk.call(6, 3), mk.call(11, 3), mk.call(8, 3)]
		c.hands[2] = [mk.call(13, 1), mk.call(12, 2), mk.call(11, 1), mk.call(9, 1), mk.call(7, 1), mk.call(6, 0)]
		c.hands[3] = [mk.call(14, 3), mk.call(11, 2), mk.call(10, 0), mk.call(9, 2), mk.call(7, 2), mk.call(6, 2)]
		c.plays = [
			{"player": 0, "cards": [mk.call(10, 0)], "beats": -1},
			{"player": 3, "cards": [mk.call(11, 0)], "beats": 0},
		]
		c.attacker = 0
		c.defender = 3
		c.phase = "supplement"
		c.current = 0
		c._pending = -1
	elif kind == 4:
		# ⑤ 轮到你防守：右家先出 9♠
		c.hands[0] = [mk.call(11, 0), mk.call(8, 2), mk.call(13, 3), mk.call(6, 1), mk.call(12, 1), mk.call(7, 3)]
		c.hands[1] = [mk.call(10, 1), mk.call(9, 1), mk.call(7, 0), mk.call(6, 3), mk.call(11, 3), mk.call(8, 3)]
		c.hands[2] = [mk.call(13, 1), mk.call(12, 2), mk.call(11, 2), mk.call(9, 2), mk.call(7, 1), mk.call(6, 0)]
		c.hands[3] = [mk.call(14, 3), mk.call(10, 2), mk.call(10, 0), mk.call(9, 0), mk.call(7, 2), mk.call(6, 2)]
		c.plays = [{"player": 3, "cards": [mk.call(9, 0)], "beats": -1}]
		c.attacker = 3
		c.defender = 0
		c.phase = "defend"
		c.current = 0
		c._pending = 0
	elif kind == 5:
		# ⑥ 一张压一张：右家出 2 张 10，你手里正好有 K♠ + Q♥
		c.hands[0] = [mk.call(13, 0), mk.call(12, 1), mk.call(8, 2), mk.call(6, 1), mk.call(9, 3), mk.call(7, 3)]
		c.hands[1] = [mk.call(11, 0), mk.call(9, 1), mk.call(7, 0), mk.call(6, 3), mk.call(11, 3), mk.call(8, 3)]
		c.hands[2] = [mk.call(13, 1), mk.call(12, 2), mk.call(11, 2), mk.call(9, 2), mk.call(7, 1), mk.call(6, 0)]
		c.hands[3] = [mk.call(14, 3), mk.call(10, 2), mk.call(11, 1), mk.call(6, 2), mk.call(7, 2), mk.call(8, 3)]
		c.plays = [{"player": 3, "cards": [mk.call(10, 0), mk.call(10, 1)], "beats": -1}]
		c.attacker = 3
		c.defender = 0
		c.phase = "defend"
		c.current = 0
		c._pending = 0

	c.state_changed.emit()

func tut_next() -> void:
	if not tut_on:
		return
	var next := tut_step + 1
	if next >= TUT_STEPS.size():
		tut_exit()
		return
	tut_goto(next)

func tut_exit() -> void:
	tut_on = false
	if tut_banner != null:
		tut_banner.visible = false
	_show_menu()

## 文字步骤期间禁止操作，避免玩家提前乱点
func tut_locked() -> bool:
	if not tut_on:
		return false
	var s: Dictionary = TUT_STEPS[tut_step]
	return not s.has("wait")

## 玩家成功出牌后，检查是否达成当前步骤的目标
func _tut_on_played(count: int, phase_before: String) -> void:
	if not tut_on:
		return
	var s: Dictionary = TUT_STEPS[tut_step]
	if not s.has("wait"):
		return
	var wait := String(s.wait)
	if wait == "playMulti" and phase_before == "attack" and count >= 2:
		tut_goto(tut_step + 1)
	elif wait == "supplement" and phase_before == "supplement":
		tut_goto(tut_step + 1)
	elif wait == "defend" and phase_before == "defend":
		tut_goto(tut_step + 1)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0f0d1a"))
	var cell := 40.0
	var tint := Color(1, 1, 1, 0.012)
	for gx in int(size.x / cell):
		for gy in int(size.y / cell):
			if (gx + gy) % 2 == 0:
				draw_rect(Rect2(gx * cell, gy * cell, cell, cell), tint)

	var table := Rect2(Vector2(250, 250), Vector2(1200, 400))
	draw_rect(table, Color("#161229"))
	draw_rect(table, Color("#2f2a4a"), false, 4.0)
	# 四角像素装饰
	var corner := Color("#f2c14e")
	for offset in [Vector2(0, 0), Vector2(table.size.x, 0), Vector2(0, table.size.y), Vector2(table.size.x, table.size.y)]:
		draw_rect(Rect2(table.position + offset - Vector2(8, 8), Vector2(16, 16)), corner)
