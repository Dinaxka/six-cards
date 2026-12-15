extends SceneTree
## 三档玩家策略对局模拟：新手 / 较熟悉 / 高手。
##   godot --headless --path E:/godot/six_cards --script res://tools/playtest.gd

const Duel := preload("res://scripts/duel_mode.gd")
const Fx := preload("res://scripts/duel_effects.gd")

const N := 200

func _initialize() -> void:
	for pol in ["novice", "normal", "expert", "survivor"]:
		_bench(pol)
	quit(0)

func _bench(pol: String) -> void:
	var wins := 0
	var games := 0
	var rounds := 0
	var maxg := 0
	var life_sum := 0
	var early_deaths := 0
	var took_sum := 0
	for i in N:
		var r := _run(pol, i + 1)
		games += int(r.games)
		rounds += int(r.rounds)
		life_sum += int(r.life)
		maxg = maxi(maxg, int(r.games))
		took_sum += int(r.took)
		if bool(r.win):
			wins += 1
		if int(r.games) <= 3:
			early_deaths += 1
	print("=== %s ===" % pol)
	print("胜率 %.1f%% ｜ 平均 %.1f 局 ｜ 平均 %.1f 轮 ｜ 每局 %.1f 轮 ｜ 最长 %d 局" % [
		100.0 * float(wins) / float(N), float(games) / float(N), float(rounds) / float(N),
		float(rounds) / maxf(float(games), 1.0), maxg])
	print("平均生命 %+.1f ｜ 3 局内结束 %.1f%% ｜ 平均收牌 %.1f 次" % [
		float(life_sum) / float(N), 100.0 * float(early_deaths) / float(N),
		float(took_sum) / float(N)])
	print("")

func _run(pol: String, seed_value: int) -> Dictionary:
	var s = Duel.create(seed_value)
	var guard := 0
	while s.phase != "over" and guard < 60000:
		guard += 1
		if s.phase == "draft":
			Duel.pick_draft(s, _draft_ids(s, pol))
			Duel._auto_use_surgery(s)
			continue
		if s.phase == "settle":
			Duel.next_game(s)
			continue
		if s.phase == "select":
			if s.offers.is_empty():
				Duel._begin_play(s)
			else:
				Duel.pick_effect(s, _pick_effect(s, pol))
			Duel._auto_use_surgery(s)
			continue
		if int(s.current) == 0:
			_player_act(s, pol)
		else:
			_ai_act(s)
		Duel._check_end(s)
	return {"win": s.life >= s.life_max, "games": s.games, "rounds": s.total_rounds,
		"life": s.life, "took": s.take_count}

# ------------------------------------------------------------------ 策略

func _draft_ids(s, pol: String) -> Array:
	var pool: Array = s.drafts[0].duplicate()
	var tr: int = int(s.trump)
	if pol == "novice":
		var out: Array = []
		for i in mini(6, pool.size()):
			out.append(pool[i].id)
		return out
	pool.sort_custom(func(a, b):
		var va: float = float(a.rank) + (30.0 if (a.suit == tr and tr >= 0) else 0.0)
		var vb: float = float(b.rank) + (30.0 if (b.suit == tr and tr >= 0) else 0.0)
		return va > vb)
	var out2: Array = []
	for i in mini(6, pool.size()):
		out2.append(pool[i].id)
	return out2

func _pick_effect(s, pol: String) -> String:
	if pol != "expert" or s.offers.is_empty():
		return String(s.offers[0])
	var best := String(s.offers[0])
	var best_v := -999.0
	for o in s.offers:
		var id := String(o)
		var v := 0.0
		match id:
			"pressure", "firstblood", "thrust", "counter": v = 10.0
			"scale_smith", "endgame": v = 14.0
			"monument", "ember", "reprieve", "earth": v = 8.0
			"light", "heavy", "supply": v = 7.0
			"dye", "edge": v = 9.0
			"prune", "ace": v = 6.0
			_: v = 4.0
		if v > best_v:
			best_v = v
			best = id
	return best

func _player_act(s, pol: String) -> void:
	match s.phase:
		"attack":
			var g: Array = []
			if pol == "novice":
				if not s.hands[0].is_empty():
					g = [s.hands[0][s.rng.randi_range(0, s.hands[0].size() - 1)]]
			elif pol == "survivor" and int(s.pointer) >= 5 and not s.hands[0].is_empty():
				# 自保：领先时只出 1 张小牌，让指针往回走
				var low: Dictionary = s.hands[0][0]
				for c in s.hands[0]:
					if c.rank < low.rank:
						low = c
				g = [low]
			else:
				g = Duel.ai_pick_attack(s, 0)
			if g.is_empty():
				Duel._settle(s)
			else:
				Duel.attack(s, 0, g)
		"defend":
			if pol == "survivor" and int(s.pointer) >= 6:
				# 自保：领先太多会提前通关，主动收牌把指针拉回来
				Duel.give_up(s, 0)
				return
			var c: Array = Duel.ai_pick_cover(s, 0, s.pending)
			if c.is_empty():
				Duel.give_up(s, 0)
			else:
				Duel.defend(s, 0, c)
		"supplement":
			if pol == "novice":
				Duel.end_round(s, 0)
				return
			if pol == "expert" and s.hands[1].size() > 4:
				Duel.end_round(s, 0)
				return
			if pol == "survivor" and int(s.pointer) >= 5:
				Duel.end_round(s, 0)
				return
			var e: Array = Duel.ai_pick_supplement(s, 0)
			if e.is_empty():
				Duel.end_round(s, 0)
			else:
				Duel.supplement(s, 0, e)
		_:
			Duel.auto_step(s)

func _ai_act(s) -> void:
	match s.phase:
		"attack":
			var g: Array = Duel.ai_pick_attack(s, 1)
			if g.is_empty():
				Duel._settle(s)
			else:
				Duel.attack(s, 1, g)
		"defend":
			var c: Array = Duel.ai_pick_cover(s, 1, s.pending)
			if c.is_empty():
				Duel.give_up(s, 1)
			else:
				Duel.defend(s, 1, c)
		"supplement":
			var e: Array = Duel.ai_pick_supplement(s, 1)
			if e.is_empty():
				Duel.end_round(s, 1)
			else:
				Duel.supplement(s, 1, e)
