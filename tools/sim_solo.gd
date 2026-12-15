extends SceneTree
## 单人玩法「连环压制」规则回归（headless）：
##   godot --headless --script res://tools/sim_solo.gd
##
## 覆盖：开局/选牌、等张压住、任意配对、追加、收牌、弃牌过轮、王牌、
##       局结束、22 个祝福、存储格、牌池效果、36 张守恒、随机对局。

const Solo := preload("res://scripts/solo_mode.gd")

var passed := 0
var failed := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("  ✓ ", msg)
	else:
		failed += 1
		print("  ✗ ", msg)

func mk(id: int, suit: int, rank: int) -> Dictionary:
	return {"id": id, "suit": suit, "rank": rank}

func _initialize() -> void:
	print("== 单人规则回归 ==")
	_test_setup()
	_test_draft()
	_test_cover()
	_test_suppress_and_score()
	_test_take_and_cap()
	_test_pass_and_ace()
	_test_blessings()
	_test_slots()
	_test_round_end()
	_test_random_games()

	print("通过 %d / 失败 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _test_setup() -> void:
	print("[1] 开局")
	var s := Solo.create_solo(12345)
	check(s.offer.size() == 10, "候选 10 张（实际 %d）" % s.offer.size())
	check(s.pool.size() == 26, "牌池 26 张（实际 %d）" % s.pool.size())
	check(Solo.total_cards(s) == 36, "总牌 36（实际 %d）" % Solo.total_cards(s))
	check(s.life == 5 and s.max_life == 5, "生命 5 / 上限 5")
	check(s.phase == "draft", "阶段 = 选牌")
	check(s.trump_suit >= 0 and s.trump_suit < 4, "万能花色已定（%d）" % s.trump_suit)

func _test_draft() -> void:
	print("[2] 选牌")
	var s := Solo.create_solo(222)
	var ids: Array = []
	for i in 6:
		ids.append(s.offer[i].id)
	check(not Solo.draft_hand(s, ids.slice(0, 5)), "只选 5 张不行")
	check(Solo.draft_hand(s, ids), "选 6 张开打")
	check(s.hand.size() == 6, "手牌 6 张")
	check(s.foe.size() == 10, "对手 10 张（实际 %d）" % s.foe.size())
	check(s.pool.size() == 20, "牌池 20 张（实际 %d）" % s.pool.size())
	check(s.phase == "play" and s.round == 1, "进入对局、轮次 1")
	check(Solo.total_cards(s) == 36, "总牌仍 36")

	# 预知 → 13 张候选
	var f := Solo.create_solo(333)
	f.phase = "draft"
	Solo.store_blessing(f, "foresight")
	check(Solo.draft_size(f) == 13, "预知后候选 13 张")

func _test_cover() -> void:
	print("[3] 等张压住")
	var s := Solo.create_solo(444)
	s.phase = "play"
	s.trump_suit = 3
	s.hand = [mk(1, 0, 9), mk(2, 0, 10), mk(3, 0, 11)]
	s.attack = mk(10, 0, 6)
	s.attack_queue = [mk(11, 0, 7)]
	s.group_total = 2
	s.foe = [mk(20, 1, 12)]
	check(not Solo.can_cover(s, [1]), "1 张压 2 张不行")
	check(Solo.can_cover(s, [1, 2]), "2 张压 2 张可以（任意配对）")
	check(not Solo.can_cover(s, [1, 3, 2]), "3 张压 2 张不行")
	# 花色不同压不住
	var t := Solo.create_solo(445)
	t.phase = "play"
	t.trump_suit = 3
	t.hand = [mk(1, 1, 14)]
	t.attack = mk(10, 0, 6)
	t.attack_queue = []
	t.group_total = 1
	check(not Solo.can_cover(t, [1]), "红桃 A 压不住黑桃 6（不同花色）")

func _test_suppress_and_score() -> void:
	print("[4] 压住 / 计分")
	var s := Solo.create_solo(555)
	s.phase = "play"
	s.trump_suit = 3
	s.hand = [mk(1, 0, 9), mk(2, 0, 10), mk(3, 0, 11)]
	s.attack = mk(10, 0, 6)
	s.attack_queue = [mk(11, 0, 7)]
	s.group_total = 2
	s.foe = [mk(20, 1, 12)]
	var before := s.score
	var total0 := Solo.total_cards(s)
	check(Solo.suppress(s, [1, 2]), "整组压住")
	check(s.score - before == 2, "压 2 张 +2 分（实际 +%d）" % (s.score - before))
	check(s.discard.size() == 4, "双方 4 张进弃牌堆（实际 %d）" % s.discard.size())
	check(s.hand.size() == 1, "手牌 3 → 1")
	check(s.streak == 1, "连击 1")
	check(Solo.total_cards(s) == total0, "总牌数不变")

	# 连击奖励 2 连 +3
	var c := Solo.create_solo(556)
	c.phase = "play"
	c.trump_suit = 3
	c.streak = 1
	c.hand = [mk(1, 0, 9), mk(2, 0, 10)]
	c.attack = mk(10, 0, 6)
	c.attack_queue = []
	c.group_total = 1
	c.foe = [mk(20, 1, 12)]
	var b0 := c.score
	Solo.suppress(c, [1])
	check(c.score - b0 == 1 + 3, "2 连：+1 张 +3 连击（实际 +%d）" % (c.score - b0))

func _test_take_and_cap() -> void:
	print("[5] 收牌 / 手牌上限")
	var s := Solo.create_solo(666)
	s.phase = "play"
	s.hand = [mk(1, 0, 9), mk(2, 0, 10)]
	s.attack = mk(10, 1, 6)
	s.attack_queue = [mk(11, 1, 7)]
	s.group_total = 2
	s.foe = [mk(20, 2, 12)]
	var life0 := s.life
	check(Solo.take_cards(s), "收牌")
	check(s.life == life0 - 1, "生命 −1")
	check(s.hand.size() == 4, "手牌 2 → 4")
	check(s.take_count == 1 and s.revenge == 1, "收牌次数 1、复仇 1 层")

	var cap := Solo.create_solo(667)
	cap.phase = "play"
	cap.hand = []
	for i in 8:
		cap.hand.append(mk(100 + i, i % 4, 6 + (i % 5)))
	cap.attack = mk(10, 0, 9)
	cap.attack_queue = [mk(11, 0, 10)]
	cap.group_total = 2
	cap.foe = [mk(20, 2, 12)]
	Solo.take_cards(cap)
	check(cap.hand.size() == 8, "手牌上限 8（实际 %d）" % cap.hand.size())

func _test_pass_and_ace() -> void:
	print("[6] 弃牌过轮 / 王牌")
	var s := Solo.create_solo(777)
	s.phase = "play"
	s.hand = [mk(1, 0, 9), mk(2, 0, 10)]
	s.attack = mk(10, 1, 6)
	s.attack_queue = []
	s.group_total = 1
	s.foe = [mk(20, 2, 12)]
	var life0 := s.life
	check(Solo.pass_round(s, 1), "弃牌过轮")
	check(s.life == life0 - 1, "生命 −1")
	check(s.hand.size() == 1, "手牌 2 → 1")
	check(s.discard.size() == 2, "我的牌 + 对手牌进弃牌堆")

	var a := Solo.create_solo(778)
	a.phase = "play"
	a.hand = [mk(1, 0, 9), mk(2, 0, 10)]
	a.attack = mk(10, 0, 6)
	a.attack_queue = [mk(11, 0, 7), mk(12, 0, 8)]
	a.group_total = 3
	a.aces = 1
	a.foe = [mk(20, 2, 12)]
	var b0 := a.score
	check(Solo.play_ace(a), "王牌压整组")
	check(a.score - b0 == 3, "按张数 +3 分（实际 +%d）" % (a.score - b0))
	check(a.aces == 0, "王牌用掉")

func _test_blessings() -> void:
	print("[7] 祝福")
	check(Solo.BLESSINGS.size() == 22, "22 个祝福（实际 %d）" % Solo.BLESSINGS.size())
	var s := Solo.create_solo(888)
	s.phase = "draft"
	check(Solo.store_blessing(s, "reinforce"), "拿走加固")
	check(s.max_life == 6 and s.life == 6, "生命上限 6、当前 6")
	check(not Solo.store_blessing(s, "reinforce"), "加固不可重复")

	check(Solo.store_blessing(s, "hoard"), "拿走囤积")
	check(s.slots.size() == 3, "存储格 3 个（2 + 囤积 1）")
	check(Solo.store_blessing(s, "ace"), "王牌进格子")
	check(s.slots.has("ace"), "格子里有 ace")

	var p := Solo.create_solo(889)
	p.phase = "play"
	p.owned = ["perfect"]
	p.take_count = 0
	p.hand = [mk(1, 0, 9)]
	p.attack = mk(10, 0, 6)
	p.attack_queue = []
	p.group_total = 1
	p.foe = [mk(20, 1, 12)]
	var b0 := p.score
	Solo.suppress(p, [1])
	check(p.phase == "draft", "手牌打空 → 一局结束")
	check(p.score - b0 == 1 + 5 + 6, "压住 +1、局末 +5、完美主义 +6（实际 +%d）" % (p.score - b0))

	# 抽 3 个候选
	var r := Solo.create_solo(890)
	var picks := Solo.roll_blessings(r)
	check(picks.size() == 3, "抽到 3 个候选（实际 %d）" % picks.size())

func _test_slots() -> void:
	print("[8] 存储格效果")
	var s := Solo.create_solo(900)
	s.phase = "play"
	s.trump_suit = 3
	s.slots = ["heal", "recycle", "calm"]
	s.hand = [mk(1, 0, 9), mk(2, 0, 10)]
	s.foe = [mk(20, 1, 12)]
	s.max_life = 6
	s.life = 2
	check(Solo.use_slot(s, 0), "用回春")
	check(s.life == 6, "回满到上限 6（实际 %d）" % s.life)
	check(s.slots[0] == null, "格子清空")

	s.slots[1] = "recycle"
	s.pool = []
	s.discard = [mk(31, 0, 6), mk(32, 0, 7), mk(33, 0, 8), mk(34, 0, 9)]
	check(Solo.use_slot(s, 1), "用回炉")
	check(s.pool.size() == 3 and s.discard.size() == 1, "牌池 +3、弃牌堆 −3（%d/%d）" % [s.pool.size(), s.discard.size()])

	s.slots[2] = "calm"
	s.attack = mk(40, 0, 6)
	s.group_total = 1
	s.foe = [mk(41, 0, 6)]
	s.hand = [mk(42, 3, 14), mk(43, 0, 12)]
	s.rng.seed = 1
	check(Solo.use_slot(s, 2), "用镇场")
	check(s.append_ban, "镇场标记在")
	Solo.suppress(s, [42])
	check(s.attack.is_empty() and s.foe.size() == 1, "这次没有追加")

	# 洗牌（选牌阶段）
	var d := Solo.create_solo(901)
	d.slots = ["shuffle"]
	var before: Array = []
	for c in d.offer:
		before.append(c.id)
	check(Solo.use_slot(d, 0), "选牌阶段用洗牌")
	check(d.offer.size() == 10, "洗完还是 10 张候选")
	check(Solo.total_cards(d) == 36, "总牌 36")
	var after: Array = []
	for c in d.offer:
		after.append(c.id)
	check(before != after, "候选换了")

func _test_round_end() -> void:
	print("[9] 一局结束")
	var s := Solo.create_solo(1000)
	s.phase = "play"
	s.trump_suit = 3
	s.hand = [mk(1, 3, 14)]
	s.attack = mk(10, 0, 6)
	s.attack_queue = []
	s.group_total = 1
	s.foe = [mk(20, 1, 12)]
	var b0 := s.score
	Solo.suppress(s, [1])
	check(s.phase == "draft", "回到选牌")
	check(s.games == 1, "局数 1")
	check(s.score - b0 == 1 + 5, "压住 +1、局末 +5（实际 +%d）" % (s.score - b0))
	check(s.take_count == 0 and s.revenge == 0 and not s.append_ban, "本局状态已重置")

func _test_random_games() -> void:
	print("[10] 随机对局（200 局）")
	var bad := 0
	var max_round := 0
	var deaths := 0
	for g in 200:
		var s := Solo.create_solo(5000 + g)
		var ids: Array = []
		for i in 6:
			ids.append(s.offer[i].id)
		Solo.draft_hand(s, ids)
		var guard := 0
		while not s.over and guard < 300:
			guard += 1
			if Solo.total_cards(s) != 36:
				bad += 1
				break
			if s.phase == "draft":
				var more: Array = []
				for i in mini(6, s.offer.size()):
					more.append(s.offer[i].id)
				if more.size() == 6:
					Solo.draft_hand(s, more)
				else:
					break
				continue
			if s.attack.is_empty():
				if s.foe.is_empty():
					break
				Solo.foe_attack(s)
				if s.attack.is_empty():
					break
			var cover := _find_cover(s)
			if not cover.is_empty():
				Solo.suppress(s, cover)
			elif s.aces > 0:
				Solo.play_ace(s)
			else:
				Solo.take_cards(s)
			max_round = maxi(max_round, s.round)
		if s.over:
			deaths += 1
	check(bad == 0, "200 局全程 36 张守恒（异常 %d）" % bad)
	check(deaths > 0, "有死亡局（%d/200）" % deaths)
	check(max_round > 1, "最长轮次 %d" % max_round)

## 从手牌里凑一组能压住整组的最省组合（回溯）
func _find_cover(s) -> Array:
	var group: Array = Solo.attack_group(s)
	if group.is_empty():
		return []
	var hand: Array = Solo.sort_hand(s.hand, s.trump_suit)
	var picked: Array = []
	var used := {}
	return _cover_rec(s, hand, group.size(), 0, picked, used)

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