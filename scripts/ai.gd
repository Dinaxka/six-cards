extends RefCounted
## AI 决策（支持一次出多张同点数）
##
## level = GREEDY : 只看眼前（进攻出最小单张、防守出最小能压的、补牌只用普通花色）
## level = SMART  : 在 GREEDY 基础上：同点数优先整组打出（一次甩更多牌、逼对手同样张数）、
##                  手牌多时也补万能牌续链
## level = EASY   : 合法牌里随机挑（给玩家放水）

const GREEDY := 0
const SMART := 1
const EASY := 2

var level := SMART
var rng := RandomNumberGenerator.new()

## 进攻选牌偏好："low" 最小点数；"high" 最大点数
var attack_mode := "low"
## 补牌选点数："low" / "high"
var supplement_mode := "low"
## 防守选牌："cheap" 最便宜；"break" 挑对手队友最不可能持有的点数
var defense_mode := "cheap"
## 手上牌还多（>3 张）时，只剩万能牌可补也补出去
var chain_trump_when_large := true
## 策略性早认包牌（实测负收益，默认关）
var early_pass := false

func _init() -> void:
	rng.randomize()

func decide(core) -> Dictionary:
	if level == EASY:
		return _decide_easy(core)
	var legal: Array = core.legal_groups(core.current)
	if legal.is_empty():
		return {"type": "pass"}
	if level == GREEDY:
		return _decide_greedy(core, legal)
	match core.phase:
		"attack":
			return {"type": "play", "cards": _pick_shed(core, legal, false)}
		"defend":
			return {"type": "play", "cards": _pick_defense(core, legal)}
		"supplement":
			var group = _pick_shed(core, legal, true)
			if group.is_empty():
				return {"type": "pass"}
			return {"type": "play", "cards": group}
	return {"type": "pass"}

# ------------------------------------------------------------------ SMART

## 出牌/补牌：在合法组合里挑「点数便宜 + 张数多」的一组（一次甩更多牌）
func _pick_shed(core, legal: Array, guard_trump: bool) -> Array:
	var me: int = core.current
	var my_hand: int = core.hands[me].size()
	var best: Array = []
	var best_score := INF
	for group in legal:
		var card: Dictionary = group[0]
		var is_trump: bool = card.suit == core.trump_suit
		if guard_trump and is_trump and my_hand <= 3 and not chain_trump_when_large:
			continue
		var score := _cost(card, core)
		if attack_mode == "high" and not guard_trump:
			score = -score
		if guard_trump and supplement_mode == "high":
			score = -score
		# 一次甩多张本来省事，但张数越大对手越难配平、自己也更容易亏牌；
		# 实测权重给太大会掉胜率，这里只留很轻的偏好
		score -= group.size() * 2.0
		if score < best_score:
			best_score = score
			best = group
	return best

func _pick_defense(core, legal: Array) -> Array:
	if defense_mode == "break":
		return _defend_break_chain(core, legal)
	var best: Array = legal[0]
	var best_cost := INF
	for group in legal:
		var cost := 0.0
		for card in group:
			cost += _cost(card, core)
		if cost < best_cost:
			best_cost = cost
			best = group
	return best

## 挑「攻方队友最不可能持有」的点数去压，掐断补牌链
func _defend_break_chain(core, legal: Array) -> Array:
	var me: int = core.current
	var partner_of_attacker: int = (core.attacker + 2) % 4
	var partner_hand: int = core.hands[partner_of_attacker].size()
	var unseen := _unseen(core, me)
	var total: int = maxi(unseen.size(), 1)

	var best: Array = legal[0]
	var best_score := INF
	for group in legal:
		var p_supp := 0.0
		var cost := 0.0
		for card in group:
			cost += _cost(card, core)
			var copies := 0
			for k in unseen:
				if unseen[k].rank == card.rank:
					copies += 1
			p_supp += clampf(float(copies) * float(partner_hand) / float(total), 0.0, 1.0)
		var score := p_supp * 55.0 + cost
		if score < best_score:
			best_score = score
			best = group
	return best

# ------------------------------------------------------------------ 记牌

func _unseen(core, me: int) -> Dictionary:
	var seen := {}
	for card in core.played_cards:
		seen[_key(card)] = true
	for card in core.hands[me]:
		seen[_key(card)] = true
	var unseen := {}
	for suit in 4:
		for rank in range(core.RANK_MIN, core.RANK_MAX + 1):
			var k := suit * 100 + rank
			if not seen.has(k):
				unseen[k] = {"suit": suit, "rank": rank}
	return unseen

func _key(card: Dictionary) -> int:
	return card.suit * 100 + card.rank

func _cost(card: Dictionary, core) -> float:
	var value := float(card.rank)
	if card.suit == core.trump_suit:
		value += 18.0
	return value

# ------------------------------------------------------------------ EASY

func _decide_easy(core) -> Dictionary:
	var legal: Array = core.legal_groups(core.current)
	if legal.is_empty():
		return {"type": "pass"}
	return {"type": "play", "cards": legal[rng.randi_range(0, legal.size() - 1)]}

# ------------------------------------------------------------------ GREEDY

func _decide_greedy(core, legal: Array) -> Dictionary:
	match core.phase:
		"attack":
			return {"type": "play", "cards": _greedy_cheapest(core, legal, false)}
		"defend":
			return {"type": "play", "cards": _pick_defense(core, legal)}
		"supplement":
			var group = _greedy_cheapest(core, legal, true)
			if group.is_empty():
				return {"type": "pass"}
			return {"type": "play", "cards": group}
	return {"type": "pass"}

## 贪心：挑点数最小的组合；补牌时跳过纯万能牌的组合
func _greedy_cheapest(core, legal: Array, skip_trump_only: bool) -> Array:
	var best: Array = []
	var best_score := INF
	for group in legal:
		var card: Dictionary = group[0]
		if skip_trump_only and card.suit == core.trump_suit:
			continue
		var score := float(card.rank)
		if card.suit == core.trump_suit:
			score += 30.0
		score -= group.size() * 0.5
		if score < best_score:
			best_score = score
			best = group
	return best
