extends SceneTree
## 单人「连环压制」平衡度量（headless）。
##   godot --headless --path . --script res://tools/bench_solo.gd [局数]
##
## 策略：选牌挑「万能优先、点数大」的 6 张；能压就压（最省的一组）；
## 压不住先用王牌，否则组大或手牌多就弃牌过轮，剩下收牌；生命 ≤2 用回春；
## 祝福按固定优先级挑。

const Solo := preload("res://scripts/solo_mode.gd")

const PICK_ORDER := [
	"combo", "precision", "revenge", "steady", "perfect", "greed",
	"start1", "start2", "start3", "foresight", "reinforce", "hoard",
	"ace", "wall", "heal", "redraw", "glove", "recycle", "calm", "supply", "peek", "shuffle",
]

var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	var n := 300
	if OS.get_cmdline_user_args().size() > 0:
		n = int(OS.get_cmdline_user_args()[0])
	var scores: Array = []
	var games_total := 0
	var bless_total := 0
	var takes_total := 0
	var covers_total := 0
	var fails_total := 0
	var fail_group_total := 0
	var passes_total := 0
	var best := 0
	for i in n:
		var r = _play(0)
		scores.append(r.score)
		games_total += r.games
		bless_total += r.bless
		takes_total += r.takes
		covers_total += r.covers
		fails_total += r.fails
		fail_group_total += r.fail_group
		passes_total += r.passes
		best = maxi(best, int(r.score))
	scores.sort()
	var total := 0
	for v in scores:
		total += int(v)
	var avg := float(total) / float(n)
	var median: int = int(scores[int(n * 0.5)])
	var p90: int = int(scores[int(n * 0.9)])
	print("局数 %d" % n)
	print("平均分 %.1f ｜ 中位 %d ｜ P90 %d ｜ 最高 %d" % [avg, median, p90, best])
	print("平均 %.1f 局 ｜ 平均拿 %.1f 个祝福 ｜ 平均收牌 %.1f 次" % [
		float(games_total) / float(n), float(bless_total) / float(n), float(takes_total) / float(n)])
	var bands := [0, 0, 0, 0, 0]
	for v in scores:
		if v < 50:
			bands[0] += 1
		elif v < 100:
			bands[1] += 1
		elif v < 200:
			bands[2] += 1
		elif v < 500:
			bands[3] += 1
		else:
			bands[4] += 1
	print("分数分布：<50 %d ｜ 50-99 %d ｜ 100-199 %d ｜ 200-499 %d ｜ 500+ %d" % bands)
	print("压住 %.1f 次 / 压不住 %.1f 次（平均 %.1f 张一组）｜ 弃牌过轮 %.1f 次" % [
		float(covers_total) / float(n), float(fails_total) / float(n),
		float(fail_group_total) / maxf(float(fails_total), 1.0), float(passes_total) / float(n)])
	quit(0)

func _pick_draft(s) -> Array:
	var want: int = Solo.HAND_SIZE + Solo.bonus_hand(s)
	var cards: Array = s.offer.duplicate()
	cards.sort_custom(func(a, b):
		var ka: int = (100 if a.suit == s.trump_suit else 0) + int(a.rank)
		var kb: int = (100 if b.suit == s.trump_suit else 0) + int(b.rank)
		return ka > kb
	)
	var ids: Array = []
	for i in mini(want, cards.size()):
		ids.append(cards[i].id)
	return ids

func _find_cover(s) -> Array:
	var group: Array = Solo.attack_group(s)
	if group.is_empty():
		return []
	# 和 Cocos 对照工具一致：先试最便宜的牌，别把大牌/万能牌浪费在小牌上
	var hand: Array = s.hand.duplicate()
	hand.sort_custom(func(a, b):
		var ca: float = float(a.rank) + (20.0 if a.suit == s.trump_suit else 0.0)
		var cb: float = float(b.rank) + (20.0 if b.suit == s.trump_suit else 0.0)
		return ca < cb
	)
	var need := group.size()
	var picked: Array = []
	var used := {}
	return _cover_rec(s, hand, need, 0, picked, used)

func _cover_rec(s, hand: Array, need: int, start: int, picked: Array, used: Dictionary) -> Array:
	if picked.size() == need:
		var ids: Array = []
		for c in picked:
			ids.append(c.id)
		return ids if Solo.can_cover(s, ids) else []
	for j in range(start, hand.size()):
		if used.has(j):
			continue
		used[j] = true
		picked.append(hand[j])
		var res := _cover_rec(s, hand, need, j + 1, picked, used)
		if not res.is_empty():
			return res
		picked.pop_back()
		used.erase(j)
	return []

func _bless(s) -> void:
	var picks: Array = Solo.roll_blessings(s)
	if picks.is_empty():
		return
	var chosen := String(picks[0])
	for id in PICK_ORDER:
		if picks.has(id):
			chosen = id
			break
	if Solo.store_blessing(s, chosen):
		return
	Solo.store_blessing(s, chosen, 0)

func _slot_index(s, id: String) -> int:
	for i in s.slots.size():
		if s.slots[i] == id:
			return i
	return -1

func _play(seed_value: int) -> Dictionary:
	var s = Solo.create_solo(seed_value)
	var life_override := int(OS.get_environment("BENCH_LIFE"))
	if life_override > 0:
		s.life = life_override
		s.max_life = life_override
	var bless := 0
	var takes := 0
	var first_bless := true
	var blessed_game := -1
	var ids := _pick_draft(s)
	Solo.draft_hand(s, ids)
	# 真实流程：选完牌立刻给第一次祝福
	_bless(s)
	bless += 1

	var covers := 0
	var fails := 0
	var fail_group := 0
	var passes := 0
	var guard := 0
	while not s.over and guard < 800:
		guard += 1
		if s.phase == "draft":
			if not first_bless:
				first_bless = true
				_bless(s)
				bless += 1
			elif s.games != blessed_game and s.games > 0:
				blessed_game = s.games
				_bless(s)
				bless += 1
			if s.life <= 2:
				var hi := _slot_index(s, "heal")
				if hi >= 0:
					Solo.use_slot(s, hi)
			if s.phase != "draft":
				continue
			Solo.draft_hand(s, _pick_draft(s))
			continue

		if s.life <= 2:
			var hi2 := _slot_index(s, "heal")
			if hi2 >= 0:
				Solo.use_slot(s, hi2)
		if s.attack.is_empty():
			Solo.foe_attack(s)
			if s.attack.is_empty():
				Solo.check_end(s)
				continue

		var cover := _find_cover(s)
		if not cover.is_empty():
			covers += 1
			Solo.suppress(s, cover)
			continue
		fails += 1
		fail_group += 1 + s.attack_queue.size()
		if s.aces > 0:
			Solo.play_ace(s)
			continue
		var wi := _slot_index(s, "wall")
		if wi >= 0:
			Solo.use_slot(s, wi)
		var group: int = 1 + s.attack_queue.size()
		if group >= 2 or s.hand.size() >= 7:
			var cheapest: Dictionary = {}
			for c in s.hand:
				if cheapest.is_empty() or c.rank < cheapest.rank:
					cheapest = c
			if not cheapest.is_empty():
				passes += 1
				Solo.pass_round(s, cheapest.id)
			else:
				Solo.take_cards(s)
		else:
			Solo.take_cards(s)
			takes += 1

	return {"score": s.score, "games": s.games, "bless": bless, "takes": takes,
		"covers": covers, "fails": fails, "fail_group": fail_group, "passes": passes}
