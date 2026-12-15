extends SceneTree
## 规则 + AI 自测（支持同点数多张出牌）。
##
## 用法：godot --headless --path . --script res://tools/sim_rules.gd

const GameCore := preload("res://scripts/game_core.gd")
const Ai := preload("res://scripts/ai.gd")

const MAX_ACTIONS := 6000
const MATCH_GAMES := 400

var failures: Array[String] = []

func _initialize() -> void:
	print("==================================================")
	_run_config({"name": "困难（整组出牌）", "attack": "low", "supp": "low", "def": "cheap", "chain": true}, MATCH_GAMES)
	_run_config({"name": "普通（贪心单张）", "attack": "low", "supp": "low", "def": "cheap", "chain": false}, MATCH_GAMES)
	print("--------------------------------------------------")
	_run_stability(200)
	print("==================================================")
	if failures.is_empty():
		print("[RESULT] ALL CHECKS PASSED")
		quit(0)
	else:
		print("[RESULT] FAILURES: %d" % failures.size())
		for f in failures.slice(0, 20):
			print("  - ", f)
		quit(1)

func _make_smart(cfg: Dictionary) -> Ai:
	var ai := Ai.new()
	ai.level = Ai.SMART
	ai.attack_mode = cfg.attack
	ai.supplement_mode = cfg.supp
	ai.defense_mode = cfg.def
	ai.chain_trump_when_large = cfg.chain
	ai.early_pass = false
	return ai

func _step(core, ai) -> bool:
	var action: Dictionary = ai.decide(core)
	var ok := false
	if action.get("type", "") == "play":
		ok = core.play_cards(core.current, action.cards)
	if not ok:
		ok = core.pass_turn(core.current)
	return ok

func _run_config(cfg: Dictionary, games: int) -> void:
	var smart := _make_smart(cfg)
	var greedy := Ai.new()
	greedy.level = Ai.GREEDY
	var smart_wins := 0
	var greedy_wins := 0
	var stalled := 0
	var turns_total := 0
	var max_turns := 0

	for g in games:
		var core := GameCore.new()
		core.setup(90000 + g)
		var actions := 0
		while core.winner == -1 and actions < MAX_ACTIONS:
			actions += 1
			if core.phase == "finished":
				break
			var is_smart_team := core.current == 0 or core.current == 2
			if not _step(core, smart if is_smart_team else greedy):
				break
		if core.winner == 0:
			smart_wins += 1
		elif core.winner == 1:
			greedy_wins += 1
		else:
			stalled += 1
		turns_total += core.turn_no
		max_turns = maxi(max_turns, core.turn_no)

	var total := smart_wins + greedy_wins
	var rate := 0.0 if total == 0 else float(smart_wins) * 100.0 / float(total)
	print("%-16s 智能胜率 %5.1f%%  (胜 %d : 负 %d)  平均 %5.1f 轮  最长 %d%s" % [
		cfg.name, rate, smart_wins, greedy_wins,
		float(turns_total) / float(games), max_turns,
		"" if stalled == 0 else "  未终局 %d" % stalled])

func _run_stability(games: int) -> void:
	var ai := Ai.new()
	ai.level = Ai.SMART
	var turns_total := 0
	var max_turns := 0
	var finished := 0
	var multi_plays := 0

	for g in games:
		var core := GameCore.new()
		core.setup(g + 1)
		var actions := 0
		while core.winner == -1 and actions < MAX_ACTIONS:
			actions += 1
			if core.phase == "finished":
				break
			if not _step(core, ai):
				failures.append("seed %d 卡死 phase=%s current=%d" % [g + 1, core.phase, core.current])
				break
			if core.total_cards() != 36:
				failures.append("seed %d 牌数异常 %d（应为 36）" % [g + 1, core.total_cards()])
				break
			for item in core.plays:
				if item.cards.size() > 1:
					multi_plays += 1
		if core.winner == -1:
			failures.append("seed %d 未正常终局（%d 步）" % [g + 1, actions])
		else:
			finished += 1
		turns_total += core.turn_no
		max_turns = maxi(max_turns, core.turn_no)

	print("稳定性：%d 局 · 正常终局 %d · 平均 %.1f 轮（最长 %d）· 出现多张出牌 %d 次" % [
		games, finished, float(turns_total) / float(games), max_turns, multi_plays])
