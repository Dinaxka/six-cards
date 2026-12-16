extends RefCounted
## 「天平」决斗 · 规则内核（纯逻辑，无节点依赖，可无头跑）
##
## 结构：
##  - 天平两层：pointer（局内，±POINTER_BASE）→ 局末结入 life（±life_max）
##  - 攻守交替：守方压住 → 换对方攻；守方压不住 → 攻方继续
##  - 补牌链：守方压住后，攻方可继续出本轮已出现过的点数（本轮累计 ≤ 6 张）
##  - 收牌：桌面牌全部进失败方手牌（无上限），指针 −1
##  - 超重税：每轮结算后手牌 > 6 → 指针 −1；> 10 → −2
##  - 每局开始前：三选一效果（24 池）
##  - 每 2 局：随机事件（无主 / 禁色 / 四色同权）
##  - 种子：单 RNG 流，覆盖发牌 / 对手 / 先攻 / 事件 / 效果

const Fx := preload("res://scripts/duel_effects.gd")
const Surgery := preload("res://scripts/duel_surgery.gd")

const HAND := 6
const MAX_PLAY := 6
const POINTER_BASE := 6
const LIFE_BASE := 24
const TAX_SOFT := 6
const TAX_HARD := 10
const EVENT_EVERY := 2
const DRAFT_SIZE := 15
const POOL_SIZE := 10
const SLOTS := 5

class State extends RefCounted:
	var rng := RandomNumberGenerator.new()
	var seed_value := 0
	var pool: Array = []
	var pools: Array = [[], []]
	var decks: Array = [[], []]
	var drafts: Array = [[], []]
	var surgery: Array = []
	var hands: Array = [[], []]
	var discard: Array = []
	var trump := 0
	var event := 0            # 0 无 / 1 无主 / 2 禁色 / 3 四色同权
	var banned := -1
	var pointer := 0
	var life := 0
	var life_max := LIFE_BASE
	var pointer_cap := POINTER_BASE
	var attacker := 0
	var phase := "select"      # select / attack / defend / supplement / over
	var current := 0
	var table: Array = []       # [{player, cards}]
	var pending: Array = []     # 守方要压的那一组
	var atk_cards := 0          # 本轮攻方已出张数（补牌链上限按这个算）
	var rounds := 0
	var games := 0
	var wins := 0
	var losses := 0
	var total_rounds := 0
	# 效果
	var owned: Array = [[], []]
	## 历史拥有次数（效果被挤出 5 格后仍保留）：限制同一效果不能反复拿，保证成长有限
	var owned_ever: Array = [{}, {}]
	var offers: Array = []
	# 每局计数器（按方独立：0=你 1=对手）
	var cover_count: Array = [0, 0]
	var cover_streak: Array = [0, 0]
	var take_count := 0
	var bonus_cycle: Array = [0, 0]        # 压制累计
	var bonus_streak_used: Array = [0, 0]
	var round_no := 0
	var next_draw_bonus: Array = [0, 0]   # 双生：本局结算为正时为下一局攒的多抽张数
	var twin_bonus: Array = [0, 0]        # 双生：本局生效的多抽张数
	var take_side: Array = [0, 0]         # 每局每方压不住的次数（铁壁用）
	var triggers: Array = []               # 本步被触发的效果 [{id, side}]，UI 用来做图标高亮/抖动
	# 局间结算（可显示「本局结算」面板）
	var last_gain := 0
	var last_reason := ""
	# 手动效果（hook == "manual"）：每局使用次数、王牌临时改色的回滚记录、献祭的本局上限加成
	var manual_used: Array = [{}, {}]
	var ace_revert: Array = []
	var sacrifice_bonus := 0

# ------------------------------------------------------------------ 开局

static func create(seed_value: int = 0) -> State:
	var s := State.new()
	if seed_value != 0:
		s.seed_value = seed_value
		s.rng.seed = seed_value
	else:
		# 随机种子：先随机出一个种子值，再把它当种子播种，
		# 这样界面上显示的 seed_value 可以复现同一局
		var seed_rng := RandomNumberGenerator.new()
		seed_rng.randomize()
		s.seed_value = seed_rng.randi_range(1, 2147483647)
		s.rng.seed = s.seed_value
	s.decks = [[], []]
	s.decks[0] = _standard_deck(0)
	s.decks[1] = _standard_deck(1)
	_new_game(s)
	return s

static func _deck() -> Array:
	var out: Array = []
	var id := 0
	for suit in 4:
		for rank in range(6, 15):
			id += 1
			out.append({"id": id, "suit": suit, "rank": rank})
	return out

## 标准 36 张持久牌库（每方一副，id 前缀区分）
static func _standard_deck(side: int) -> Array:
	var out: Array = []
	var id := side * 1000
	for suit in 4:
		for rank in range(6, 15):
			id += 1
			# base_suit / base_rank 记录原始值，供「改造前 → 改造后」对比
			out.append({"id": id, "suit": suit, "rank": rank,
				"base_suit": suit, "base_rank": rank})
	return out

## 开一个新局：洗牌、发牌、定事件、给三选一
## 记录「效果被触发」（UI 据此做图标高亮 / 抖动）
static func _trig(s: State, id: String, side: int) -> void:
	s.triggers.append({"id": id, "side": side})

static func _new_game(s: State) -> void:
	s.triggers = []
	s.discard = []
	s.table = []
	s.pending = []
	s.hands = [[], []]
	s.games += 1
	# 持久牌库：每方 36 张；每局只取子集
	s.pools = [[], []]
	s.drafts = [[], []]
	s.pointer = 0
	s.rounds = 0
	s.round_no = 0
	s.cover_count = [0, 0]
	s.cover_streak = [0, 0]
	s.take_count = 0
	s.take_side = [0, 0]
	s.bonus_cycle = [0, 0]
	s.bonus_streak_used = [0, 0]
	s.atk_cards = 0
	# 手动效果每局重置；王牌改色回滚；献祭的本局上限加成收回
	for e in s.ace_revert:
		e[0].suit = int(e[1])
	s.ace_revert = []
	s.manual_used = [{}, {}]
	if s.sacrifice_bonus > 0:
		s.pointer_cap -= s.sacrifice_bonus
		s.sacrifice_bonus = 0

	# 随机事件
	s.event = 0
	s.banned = -1
	if s.games > 0 and s.games % EVENT_EVERY == 0:
		s.event = s.rng.randi_range(1, 3)
		s.banned = s.rng.randi_range(0, 3)

	s.trump = -1 if s.event == 1 else s.rng.randi_range(0, 3)

	# 每方抽 15 张候选；剩余里取 10 张进牌池
	for side in 2:
		var shuffled := _shuffled(s.decks[side], s.rng)
		s.drafts[side] = shuffled.slice(0, DRAFT_SIZE)
		var rest: Array = shuffled.slice(DRAFT_SIZE, shuffled.size())
		s.pools[side] = rest.slice(0, POOL_SIZE)
	# 双生：上一局结算攒下的「下一局多抽」在本局生效，再清空待结算
	s.twin_bonus = s.next_draw_bonus.duplicate()
	s.next_draw_bonus = [0, 0]

	# 先攻
	if s.owned[0].has("initiative"):
		s.attacker = 0
		_trig(s, "initiative", 0)
	elif s.owned[1].has("initiative"):
		s.attacker = 1
	else:
		s.attacker = s.rng.randi_range(0, 1)

	s.hands[1] = ai_pick_draft(s)
	sort_hand(s, 1)
	s.phase = "draft"
	s.offers = []

## 对手/玩家从 15 张里自动挑 6 张（难度越高挑得越好）
static func ai_pick_draft_side(s: State, side: int) -> Array:
	var pool: Array = s.drafts[side].duplicate()
	if pool.is_empty():
		return []
	var lvl := 2
	if side == 1 and s.games <= 2:
		lvl = 1
	if lvl == 0:
		return _shuffled(pool, s.rng).slice(0, HAND)
	var tr := s.trump
	pool.sort_custom(func(a, b):
		var va: float = float(a.rank) + (30.0 if (lvl >= 2 and a.suit == tr) else 0.0)
		var vb: float = float(b.rank) + (30.0 if (lvl >= 2 and b.suit == tr) else 0.0)
		return va > vb)
	return pool.slice(0, HAND)

## 自动整理手牌（同 2v2）：万能花色在最左，其余按花色（黑桃→红桃→方块→梅花）分组，同花色点数从大到小
static func sort_hand(s: State, side: int) -> void:
	s.hands[side].sort_custom(func(a, b):
		var a_key: int = 0 if int(a.suit) == int(s.trump) else 1 + int(a.suit)
		var b_key: int = 0 if int(b.suit) == int(s.trump) else 1 + int(b.suit)
		if a_key != b_key:
			return a_key < b_key
		return int(a.rank) > int(b.rank)
	)

static func ai_pick_draft(s: State) -> Array:
	return ai_pick_draft_side(s, 1)

## 玩家选牌：从 15 张里选 6 张
static func pick_draft(s: State, ids: Array) -> bool:
	if s.phase != "draft":
		return false
	if ids.size() != HAND:
		return false
	var picked: Array = []
	for id in ids:
		var c := _find_card(s.drafts[0], int(id))
		if c.is_empty():
			return false
		picked.append(c)
	s.hands[0] = picked
	sort_hand(s, 0)
	s.offers = _roll_offers2(s)
	if s.offers.is_empty():
		_begin_play(s)
	else:
		s.phase = "select"
	return true

static func _find_card(cards: Array, id: int) -> Dictionary:
	for c in cards:
		if int(c.id) == id:
			return c
	return {}

static func _begin_play(s: State) -> void:
	# 改造由玩家在界面上点「改造」后选牌；无头脚本请走 _auto_use_surgery
	s.phase = "attack"
	s.current = s.attacker

## 无头自动专用：把玩家存着的改造用掉（界面流程不会调用）
static func _auto_use_surgery(s: State) -> void:
	var guard := 0
	while not s.surgery.is_empty() and guard < 20:
		guard += 1
		var id := String(s.surgery[0])
		var target := Surgery.ai_target(id, s.drafts[0], s.trump)
		if target.is_empty() or not use_surgery(s, id, int(target.id), s.trump):
			s.surgery.pop_front()

## 选一个效果开局；offers 为空时直接开打
static func pick_effect(s: State, id: String) -> bool:
	if s.phase != "select":
		return false
	if not s.offers.has(id):
		return false
	# 二选一：玩家拿走一个，剩下的直接送给对手
	var other := ""
	for o in s.offers:
		if String(o) != id:
			other = String(o)
	_grant(s, 0, id)
	if other != "":
		_grant(s, 1, other)
	s.offers = []
	_begin_play(s)
	return true

## 发放一个效果：被动 → 永久生效；改造 → 玩家存起来，AI 立刻用
static func _grant(s: State, side: int, id: String) -> void:
	if not Surgery.by_id(id).is_empty():
		if side == 0:
			s.surgery.append(id)
		else:
			_ai_apply_surgery(s, id)
		_trig(s, id, side)
		return
	# 生命轴只对玩家结算，送给 AI 是纯浪费
	if side == 1 and String(Fx.by_id(id).get("axis", "")) == Fx.AXIS_LIFE:
		return
	s.owned[side].append(id)
	var ever: Dictionary = s.owned_ever[side]
	ever[id] = int(ever.get(id, 0)) + 1
	var own: Array = s.owned[side]
	if own.size() > SLOTS:
		s.owned[side] = own.slice(own.size() - SLOTS, own.size())
	_apply_static(s, side, id)
	_trig(s, id, side)

## 混合抽池：18 个双向被动 + 3 个改造，抽 2
static func _roll_offers2(s: State) -> Array:
	var candidates: Array = []
	var life_round: bool = s.games % 3 == 0
	for e in Fx.EFFECTS:
		if e.axis == Fx.AXIS_LIFE and not life_round:
			continue
		var eid: String = String(e.id)
		var max_stack: int = int(e.get("stack", 1))
		# 历史拥有次数封顶：效果被挤出 5 格后也不会再被抽到
		if int(s.owned_ever[0].get(eid, 0)) >= max_stack:
			continue
		if int(s.owned_ever[1].get(eid, 0)) >= max_stack:
			continue
		if not Fx.available(s.owned[0], e):
			continue
		candidates.append({"id": eid, "w": Fx.weight_of(eid)})
	for e in Surgery.SURGERY:
		candidates.append({"id": String(e.id), "w": Surgery.weight_of(String(e.id))})
	var picked: Array = []
	var used := {}
	for i in 2:
		var total := 0
		for c in candidates:
			if not used.has(c.id):
				total += int(c.w)
		if total <= 0:
			break
		var r := s.rng.randf() * float(total)
		for c in candidates:
			if used.has(c.id):
				continue
			r -= float(c.w)
			if r <= 0:
				picked.append(c.id)
				used[c.id] = true
				break
	return picked

## AI 拿到改造：自己挑目标立刻用
static func _ai_apply_surgery(s: State, id: String) -> void:
	if s.drafts[1].is_empty():
		return
	var target := Surgery.ai_target(id, s.drafts[1], s.trump)
	if target.is_empty():
		return
	if id == "prune":
		if s.decks[1].size() <= Surgery.MIN_DECK:
			return
		_remove_from_deck(s, 1, int(target.id))
	else:
		Surgery.apply(id, target, s.decks[1].size(), s.trump)

## 从某方牌库/候选/手牌/牌池里彻底移除一张牌
static func _remove_from_deck(s: State, side: int, card_id: int) -> void:
	_remove_by_id(s.decks[side], card_id)
	_remove_by_id(s.drafts[side], card_id)
	_remove_by_id(s.hands[side], card_id)
	_remove_by_id(s.pools[side], card_id)

static func _remove_by_id(cards: Array, card_id: int) -> void:
	for i in range(cards.size() - 1, -1, -1):
		if int(cards[i].id) == card_id:
			cards.remove_at(i)

## 玩家使用存着的改造：target 必须在本局 15 张候选中
static func use_surgery(s: State, effect_id: String, card_id: int, new_suit: int = -1) -> bool:
	var idx := s.surgery.find(effect_id)
	if idx < 0:
		return false
	var card := _find_card(s.drafts[0], card_id)
	if card.is_empty():
		return false
	if effect_id == "prune":
		if s.decks[0].size() <= Surgery.MIN_DECK:
			return false
		_remove_from_deck(s, 0, card_id)
	else:
		if not Surgery.apply(effect_id, card, s.decks[0].size(), new_suit):
			return false
	s.surgery.remove_at(idx)
	sort_hand(s, 0)
	_trig(s, effect_id, 0)
	return true

## 拿到即生效的静态属性
static func _apply_static(s: State, side: int, id: String) -> void:
	if id == "scale_smith":
		s.pointer_cap += 2
	if id == "earth" and side == 0:
		s.life_max += 5

# ------------------------------------------------------------------ 查询

static func ranks_of(cards: Array) -> int:
	if cards.is_empty():
		return 0
	var r: int = cards[0].rank
	for c in cards:
		if c.rank != r:
			return 0
	return r

static func same_rank_groups(cards: Array) -> Array:
	var buckets := {}
	for c in cards:
		if not buckets.has(c.rank):
			buckets[c.rank] = []
		buckets[c.rank].append(c)
	var ranks: Array = buckets.keys()
	ranks.sort_custom(func(a, b):
		if buckets[a].size() != buckets[b].size():
			return buckets[a].size() > buckets[b].size()
		return a < b)
	var out: Array = []
	for r in ranks:
		out.append(buckets[r])
	return out

static func beats(card: Dictionary, target: Dictionary, trump: int, event: int) -> bool:
	if event == 1:
		return card.suit == target.suit and card.rank > target.rank
	if event == 3:
		return card.rank > target.rank
	if target.suit == trump:
		return card.suit == trump and card.rank > target.rank
	if card.suit == trump:
		return true
	if card.suit == target.suit:
		return card.rank > target.rank
	return false

static func covers_all(def_cards: Array, atk_cards: Array, trump: int, event: int) -> bool:
	if def_cards.size() != atk_cards.size():
		return false
	if atk_cards.is_empty():
		return true
	var owner: Array = []
	for i in def_cards.size():
		owner.append(-1)
	for i in atk_cards.size():
		var seen: Array = []
		for j in def_cards.size():
			seen.append(false)
		if not _augment(i, def_cards, atk_cards, trump, event, owner, seen):
			return false
	return true

static func _augment(atk_idx: int, defs: Array, atks: Array, trump: int, event: int,
		owner: Array, seen: Array) -> bool:
	for j in defs.size():
		if seen[j]:
			continue
		if not beats(defs[j], atks[atk_idx], trump, event):
			continue
		seen[j] = true
		if owner[j] == -1 or _augment(owner[j], defs, atks, trump, event, owner, seen):
			owner[j] = atk_idx
			return true
	return false

static func _shuffled(arr: Array, rng: RandomNumberGenerator) -> Array:
	var a: Array = arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a

static func _draw_bonus(s: State, side: int) -> int:
	var n := 0
	for id in s.owned[side]:
		if id == "supply":
			n += 1
	# 双生：本局多抽（来自上一局结算为正）
	n += int(s.twin_bonus[side])
	return n

# ------------------------------------------------------------------ 玩家动作

## 攻方出牌
static func attack(s: State, player: int, cards: Array) -> bool:
	if s.phase != "attack" or player != s.current or player != s.attacker:
		return false
	if cards.is_empty() or cards.size() > MAX_PLAY:
		return false
	# 给对方出牌：张数不能超过对方当前手牌数
	if cards.size() > s.hands[1 - player].size():
		return false
	if ranks_of(cards) == 0:
		return false
	if not _has_cards(s, player, cards):
		return false
	_remove(s, player, cards)
	s.table.append({"player": player, "cards": cards.duplicate()})
	s.atk_cards = cards.size()
	s.pending = cards.duplicate()
	s.phase = "defend"
	s.current = 1 - player
	return true

## 守方压牌
static func defend(s: State, player: int, cards: Array) -> bool:
	if s.phase != "defend" or player != s.current:
		return false
	if cards.size() != s.pending.size():
		return false
	if not _has_cards(s, player, cards):
		return false
	var filtered: Array = []
	for c in cards:
		if s.event == 2 and c.suit == s.banned:
			return false
		filtered.append(c)
	if not covers_all(filtered, s.pending, s.trump, s.event):
		return false
	_remove(s, player, cards)
	s.table.append({"player": player, "cards": cards.duplicate()})
	_on_cover(s, player, cards)
	s.pending = []
	s.phase = "supplement"
	s.current = 1 - player
	return true

## 攻方加码（补牌链）
static func supplement(s: State, player: int, cards: Array) -> bool:
	if s.phase != "supplement" or player != s.current:
		return false
	if cards.is_empty() or s.atk_cards + cards.size() > MAX_PLAY:
		return false
	# 给对方补牌同样不能超过对方当前手牌数
	if cards.size() > s.hands[1 - player].size():
		return false
	var seen := {}
	for item in s.table:
		for c in item.cards:
			seen[c.rank] = true
	for c in cards:
		if not seen.has(c.rank):
			return false
	if not _has_cards(s, player, cards):
		return false
	_remove(s, player, cards)
	s.table.append({"player": player, "cards": cards.duplicate()})
	s.atk_cards += cards.size()
	s.pending = cards.duplicate()
	var extra := 0
	for id in s.owned[player]:
		if id == "chain_react":
			extra += 1
	if extra > 0:
		s.pointer += extra if player == 0 else -extra
		_clamp_pointer(s)
		_trig(s, "chain_react", player)
	s.phase = "defend"
	s.current = 1 - player
	return true

## 攻方放弃加码 → 本轮翻篇，攻守交换
static func end_round(s: State, player: int) -> bool:
	if s.phase != "supplement" or player != s.current:
		return false
	for item in s.table:
		s.discard.append_array(item.cards)
	s.table = []
	s.pending = []
	s.attacker = 1 - player
	s.phase = "attack"
	s.current = s.attacker
	s.cover_streak = [0, 0]
	s.total_rounds += 1
	_tax(s)
	_refill(s, 0)
	_refill(s, 1)
	_check_end(s)
	return true

## 守方认输 → 收牌
static func give_up(s: State, player: int) -> bool:
	if s.phase != "defend" or player != s.current:
		return false
	var count := 0
	var atk_size := s.pending.size()
	for item in s.table:
		for c in item.cards:
			s.hands[player].append(c)
			count += 1
	sort_hand(s, player)
	s.table = []
	s.pending = []
	s.cover_streak = [0, 0]
	s.take_count += 1

	var dmg := 1
	var loser: Array = s.owned[player]
	var winner: Array = s.owned[1 - player]
	if loser.has("bedrock") and s.round_no < 3:
		dmg = 0
		_trig(s, "bedrock", player)
	var bonus := 0
	var bonus_src: Array = []
	for id in winner:
		if id == "counter":
			bonus += 1
			bonus_src.append(id)
		if id == "awe" and atk_size >= 3:
			bonus += 1
			bonus_src.append(id)
	var delta: int = dmg + bonus
	# 铁壁：每局首次压不住，只 −1（不计牌数，也不吃其它加成）
	var wall: bool = loser.has("ironwall") and int(s.take_side[player]) == 0
	if wall:
		delta = 1
		_trig(s, "ironwall", player)
	else:
		for bid in bonus_src:
			_trig(s, String(bid), 1 - player)
	s.take_side[player] += 1
	if player == 0:
		s.pointer -= delta
	else:
		s.pointer += delta
	_clamp_pointer(s)

	s.attacker = 1 - player
	s.phase = "attack"
	s.current = s.attacker
	s.total_rounds += 1
	_tax(s)
	_refill(s, 1 - player)
	_check_end(s)
	return true

# ------------------------------------------------------------------ 内部

static func _on_cover(s: State, side: int, cards: Array) -> void:
	s.cover_count[side] += 1
	s.cover_streak[side] += 1
	var p: int = s.pointer if side == 0 else -s.pointer
	var eff: Array = s.owned[side]
	var gain := 0
	# 重装按「当前超重税门槛」算（轻装时是 8）
	var thr := TAX_SOFT
	if eff.has("light"):
		thr = 8
	for id in eff:
		match id:
			"firstblood":
				if s.cover_count[side] == 1:
					gain += 2
					_trig(s, id, side)
			"thrust":
				if cards.size() >= 2:
					gain += 1
					_trig(s, id, side)
			"backflow":
				if p < 0:
					gain += 1
					_trig(s, id, side)
			"pressure":
				s.bonus_cycle[side] += 1
				if s.bonus_cycle[side] % 2 == 0 and s.bonus_cycle[side] <= 6:
					gain += 1
					_trig(s, id, side)
			"buildup":
				if s.cover_streak[side] >= 3 and s.bonus_streak_used[side] == 0:
					s.bonus_streak_used[side] = 1
					gain += 2
					_trig(s, id, side)
			"heavy":
				var over: int = s.hands[side].size() - thr
				if over >= 2:
					gain += over / 2
					_trig(s, id, side)
	if eff.has("endgame") and p >= 4 and gain > 0:
		gain = int(round(float(gain) * 1.5))
		_trig(s, "endgame", side)
	var delta := 1 + gain
	s.pointer += delta if side == 0 else -delta
	_clamp_pointer(s)

static func _clamp_pointer(s: State) -> void:
	s.pointer = clampi(s.pointer, -s.pointer_cap, s.pointer_cap)

static func _tax(s: State) -> void:
	for side in 2:
		var thr := TAX_SOFT
		if s.owned[side].has("light"):
			thr = 8
		var n: int = s.hands[side].size()
		if n <= thr:
			if n > TAX_SOFT:
				_trig(s, "light", side)
			continue
		var dmg := 1
		if n > TAX_HARD:
			dmg = 2
		if side == 0:
			s.pointer -= dmg
		else:
			s.pointer += dmg
	_clamp_pointer(s)

static func _refill(s: State, side: int) -> void:
	var target := HAND + _draw_bonus(s, side)
	var pile: Array = s.pools[side]
	while s.hands[side].size() < target and not pile.is_empty():
		s.hands[side].append(pile.pop_back())
	sort_hand(s, side)
	if s.hands[side].size() > HAND:
		if s.owned[side].has("supply"):
			_trig(s, "supply", side)
		if int(s.twin_bonus[side]) > 0:
			_trig(s, "twin", side)

static func _has_cards(s: State, player: int, cards: Array) -> bool:
	var hand: Array = s.hands[player]
	for c in cards:
		var found := false
		for h in hand:
			if h.id == c.id:
				found = true
				break
		if not found:
			return false
	return true

static func _remove(s: State, player: int, cards: Array) -> void:
	var hand: Array = s.hands[player]
	for c in cards:
		for i in hand.size():
			if hand[i].id == c.id:
				hand.remove_at(i)
				break

static func _check_end(s: State) -> void:
	if s.phase != "attack" and s.phase != "defend" and s.phase != "supplement":
		return
	var empty_hand: bool = s.hands[0].is_empty() or s.hands[1].is_empty()
	var pointer_out: bool = absi(s.pointer) >= s.pointer_cap
	if not empty_hand and not pointer_out:
		return
	s.last_reason = "指针触顶" if pointer_out else "手牌打空"
	_settle(s)

## 局末：指针结入生命
static func _settle(s: State) -> void:
	var gain := s.pointer
	# 结算为正（玩家得利）：玩家的丰碑/余烬/双生生效，对手的缓刑把损失减半
	if gain > 0:
		for id in s.owned[0]:
			if id == "monument":
				gain = int(round(float(gain) * 1.25))
				_trig(s, id, 0)
			if id == "ember":
				gain += 1
				_trig(s, id, 0)
			if id == "twin":
				s.next_draw_bonus[0] += 1
				_trig(s, id, 0)
		if s.owned[1].has("reprieve"):
			gain = int(round(float(gain) * 0.5))
			_trig(s, "reprieve", 1)
	# 结算为负（对手得利）：玩家的缓刑生效，对手的丰碑/余烬/双生按镜像生效
	elif gain < 0:
		for id in s.owned[0]:
			if id == "reprieve":
				gain = int(round(float(gain) * 0.5))
				_trig(s, id, 0)
		for id in s.owned[1]:
			if id == "monument":
				gain = -int(round(float(-gain) * 1.25))
				_trig(s, id, 1)
			if id == "ember":
				gain -= 1
				_trig(s, id, 1)
			if id == "twin":
				s.next_draw_bonus[1] += 1
				_trig(s, id, 1)

	s.last_gain = gain
	s.life = clampi(s.life + gain, -s.life_max, s.life_max)
	s.pointer = 0

	if s.life >= s.life_max:
		s.phase = "over"
		s.wins += 1
		return
	if s.life <= -s.life_max:
		s.phase = "over"
		s.losses += 1
		return

	# 先停在「本局结算」，等玩家点「继续」再开下一局
	s.phase = "settle"

## 局间结算面板的「继续」：开下一局
static func next_game(s: State) -> bool:
	if s.phase != "settle":
		return false
	_new_game(s)
	return true

# ------------------------------------------------------------------ 手动效果（hook == "manual"）

static func manual_uses_left(s: State, side: int, id: String) -> int:
	var owned_n := 0
	for x in s.owned[side]:
		if String(x) == id:
			owned_n += 1
	if owned_n <= 0:
		return 0
	return maxi(0, owned_n - int(s.manual_used[side].get(id, 0)))

static func can_use_manual(s: State, side: int, id: String) -> bool:
	if s.phase != "attack" and s.phase != "defend" and s.phase != "supplement":
		return false
	if s.current != side:
		return false
	if manual_uses_left(s, side, id) <= 0:
		return false
	if id == "ace":
		if s.event == 1 or int(s.trump) < 0:
			return false
		for c in s.hands[side]:
			if int(c.suit) != int(s.trump):
				return true
		return false
	if id == "sacrifice":
		return true
	if id == "recycle":
		return not s.discard.is_empty()
	return false

## 使用手动效果。ace 需要 card_id（手牌 id）；sacrifice 不需要。
static func use_manual(s: State, side: int, id: String, card_id: int = -1) -> bool:
	if not can_use_manual(s, side, id):
		return false
	match id:
		"ace":
			var card := _find_card(s.hands[side], card_id)
			if card.is_empty() or int(card.suit) == int(s.trump):
				return false
			s.ace_revert.append([card, int(card.suit)])
			card.suit = int(s.trump)
		"sacrifice":
			s.life = clampi(s.life - 2, -s.life_max, s.life_max)
			s.pointer_cap += 2
			s.sacrifice_bonus += 2
			if s.life <= -s.life_max:
				s.phase = "over"
				s.losses += 1
		"recycle":
			var pick: Dictionary = {}
			for c in s.discard:
				if int(c.id) == card_id:
					pick = c
					break
			if pick.is_empty():
				return false
			s.discard.erase(pick)
			s.hands[side].append(pick)
		_:
			return false
	sort_hand(s, side)
	var d: Dictionary = s.manual_used[side]
	d[id] = int(d.get(id, 0)) + 1
	_trig(s, id, side)
	return true

## 无头 / AI 自动用「王牌」：把点数最大的非万能牌改成万能
static func ai_use_ace(s: State, side: int) -> bool:
	if manual_uses_left(s, side, "ace") <= 0:
		return false
	if not can_use_manual(s, side, "ace"):
		return false
	var best: Dictionary = {}
	for c in s.hands[side]:
		if int(c.suit) != int(s.trump):
			if best.is_empty() or int(c.rank) > int(best.rank):
				best = c
	if best.is_empty():
		return false
	return use_manual(s, side, "ace", int(best.id))

## 无头 / AI 自动用「回收」：拿弃牌堆里点数最高的一张
static func ai_use_recycle(s: State, side: int) -> bool:
	if manual_uses_left(s, side, "recycle") <= 0:
		return false
	if not can_use_manual(s, side, "recycle"):
		return false
	var best: Dictionary = {}
	for c in s.discard:
		if best.is_empty() or int(c.rank) > int(best.rank):
			best = c
	if best.is_empty():
		return false
	return use_manual(s, side, "recycle", int(best.id))

# ------------------------------------------------------------------ 无头自动对局（双方同一策略）

static func ai_pick_attack(s: State, player: int) -> Array:
	var groups: Array = same_rank_groups(s.hands[player])
	if groups.is_empty():
		return []
	var g: Array = groups[0]
	# 不能出超过对方当前手牌数（对方要压得住）
	var cap: int = mini(MAX_PLAY, s.hands[1 - player].size())
	if cap <= 0:
		return []
	if g.size() > cap:
		g = g.slice(0, cap)
	return g.duplicate()

static func ai_pick_cover(s: State, player: int, group: Array) -> Array:
	var hand: Array = []
	for c in s.hands[player]:
		if s.event == 2 and c.suit == s.banned:
			continue
		hand.append(c)
	if hand.size() < group.size():
		return []
	var tr := s.trump
	var ev := s.event
	hand.sort_custom(func(a, b):
		var ca: float = float(a.rank) + (20.0 if (a.suit == tr and ev != 3 and ev != 1) else 0.0)
		var cb: float = float(b.rank) + (20.0 if (b.suit == tr and ev != 3 and ev != 1) else 0.0)
		return ca < cb)
	return _search(s, hand, group, 0, [])

static func _search(s: State, sorted_hand: Array, group: Array, start: int, picked: Array) -> Array:
	if picked.size() == group.size():
		if covers_all(picked, group, s.trump, s.event):
			return picked.duplicate()
		return []
	for i in range(start, sorted_hand.size()):
		if sorted_hand.size() - i < group.size() - picked.size():
			break
		picked.append(sorted_hand[i])
		var r: Array = _search(s, sorted_hand, group, i + 1, picked)
		picked.pop_back()
		if not r.is_empty():
			return r
	return []

static func ai_pick_supplement(s: State, player: int) -> Array:
	var room: int = MAX_PLAY - s.atk_cards
	room = mini(room, s.hands[1 - player].size())
	if room <= 0:
		return []
	var seen := {}
	for item in s.table:
		for c in item.cards:
			seen[c.rank] = true
	var pool: Array = []
	for c in s.hands[player]:
		if seen.has(c.rank):
			pool.append(c)
	if pool.is_empty():
		return []
	return pool.slice(0, mini(room, pool.size()))

## 自动推进一步；返回 false 表示对局结束
static func auto_step(s: State) -> bool:
	if s.phase == "over":
		return false
	if s.phase == "settle":
		next_game(s)
		return true
	if s.phase == "attack" or s.phase == "defend" or s.phase == "supplement":
		ai_use_ace(s, s.current)
		ai_use_recycle(s, s.current)
	match s.phase:
		"draft":
			var ids: Array = []
			for c in ai_pick_draft_side(s, 0):
				ids.append(c.id)
			pick_draft(s, ids)
			return true
		"select":
			if s.offers.is_empty():
				_begin_play(s)
			else:
				pick_effect(s, String(s.offers[0]))
			_auto_use_surgery(s)
			return true
		"attack":
			var g: Array = ai_pick_attack(s, s.current)
			if g.is_empty():
				_settle(s)
				return s.phase != "over"
			attack(s, s.current, g)
		"defend":
			var cover: Array = ai_pick_cover(s, s.current, s.pending)
			if cover.is_empty():
				give_up(s, s.current)
			else:
				defend(s, s.current, cover)
		"supplement":
			var extra: Array = ai_pick_supplement(s, s.current)
			if extra.is_empty():
				end_round(s, s.current)
			else:
				supplement(s, s.current, extra)
		_:
			return false
	_check_end(s)
	return s.phase != "over"

## 跑一整轮 run，返回结果
static func auto_run(seed_value: int) -> Dictionary:
	var s := create(seed_value)
	var guard := 0
	while s.phase != "over" and guard < 80000:
		guard += 1
		if not auto_step(s):
			break
	return {"life": s.life, "games": s.games, "rounds": s.total_rounds,
		"win": s.life >= s.life_max, "seed": s.seed_value}

