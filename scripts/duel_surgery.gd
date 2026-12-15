extends RefCounted
## 永久改造（卡牌手术）效果池
##
## 与被动效果（duel_effects.gd）完全分开：
##  - 作用对象：**本局抽出的 15 张候选**里的某一张牌
##  - 特性：修改是永久的（这张牌在牌库里永久变了）
##  - 使用：玩家存起来，局内使用；AI 无格子限制、立刻使用
##
## 上限（防止失控）：
##  - 点数：单张最多 BASE_RANK + MAX_RANK_BONUS
##  - 牌库：剩余张数不得低于 MIN_DECK

const MAX_RANK_BONUS := 3
const MAX_RANK := 14
const MIN_DECK := 10

const SURGERY := [
	{"id": "dye", "name": "染色", "weight": 10, "rarity": "common",
		"desc": "把一张牌的花色改成指定花色"},
	{"id": "edge", "name": "淬炼", "weight": 10, "rarity": "common",
		"desc": "一张牌点数 +1（单张最多 +3，不超过 A+3）"},
	{"id": "prune", "name": "剔除", "weight": 7, "rarity": "rare",
		"desc": "永久删除一张牌（牌库不得少于 10 张）"},
]

const RARITY_WEIGHT := {"common": 10, "rare": 7}

static func by_id(id: String) -> Dictionary:
	for e in SURGERY:
		if e.id == id:
			return e
	return {}

static func weight_of(id: String) -> int:
	var e := by_id(id)
	if e.is_empty():
		return 0
	return int(RARITY_WEIGHT.get(e.rarity, 10))

## 按权重抽 n 个候选（不重复）
static func roll_offers(n: int, rng: RandomNumberGenerator) -> Array:
	var pool: Array = SURGERY.duplicate()
	var picked: Array = []
	var used := {}
	for i in n:
		if picked.size() >= pool.size():
			break
		var total := 0
		for e in pool:
			if not used.has(e.id):
				total += weight_of(e.id)
		if total <= 0:
			break
		var r := rng.randf() * float(total)
		for e in pool:
			if used.has(e.id):
				continue
			r -= float(weight_of(e.id))
			if r <= 0:
				picked.append(e.id)
				used[e.id] = true
				break
	return picked

## 能否作用于这张牌
static func can_apply(effect_id: String, card: Dictionary, deck_size: int) -> bool:
	if card.is_empty():
		return false
	match effect_id:
		"dye":
			return true
		"edge":
			return card.rank < MAX_RANK + MAX_RANK_BONUS
		"prune":
			return deck_size > MIN_DECK
	return false

## 应用效果（就地修改 card，返回是否成功）
## 注意：card 必须是牌库里的同一个 Dictionary 引用
static func apply(effect_id: String, card: Dictionary, deck_size: int, new_suit: int = -1) -> bool:
	if not can_apply(effect_id, card, deck_size):
		return false
	match effect_id:
		"dye":
			if new_suit < 0:
				return false
			card["suit"] = new_suit
			return true
		"edge":
			card["rank"] = int(card.rank) + 1
			return true
		"prune":
			return true   # 删除由调用方从牌库里移出
	return false

## AI 选牌：返回它在 15 张里认为最该改的那张
##  - 染色：选它最缺的花色里点数最高的一张，改成万能花色
##  - 淬炼：选点数最高的一张
##  - 剔除：选点数最低的一张
static func ai_target(effect_id: String, cards: Array, trump: int) -> Dictionary:
	if cards.is_empty():
		return {}
	var best: Dictionary = cards[0]
	match effect_id:
		"edge":
			for c in cards:
				if c.rank > best.rank:
					best = c
		"prune":
			for c in cards:
				if c.rank < best.rank:
					best = c
		"dye":
			# 优先把非万能花色里点数最高的改成万能
			var found := false
			for c in cards:
				if c.suit != trump and (not found or c.rank > best.rank):
					best = c
					found = true
	return best

## AI 染色的目标花色（统一改成万能花色）
static func ai_dye_suit(trump: int) -> int:
	return trump
