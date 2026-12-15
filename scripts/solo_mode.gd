extends RefCounted
class_name SoloMode
## 《六个纸牌》单人玩法「连环压制」—— 纯逻辑，不依赖任何节点，可 headless 跑回归。
##
## 规则要点：
##  1. 开局发 10 张候选（「预知」时 13 张），挑 6 张当手牌（「起手式」+1/+2/+3）
##  2. 对手随机 10 张；牌池 = 剩下的牌
##  3. 对手每次出一组同点数牌（起手 1~2 张，压完整组后 40% 追加一张），
##     玩家必须用**同样张数**一次压住（任意配对，和人机对战防守一致）
##  4. 压不住 → 收进手里、生命 −1；也可以弃牌过轮（丢 1 张手牌、生命 −1）
##  5. 任一方手牌打空 = 一局结束（+5 分，重新选牌）；生命 0 = 游戏结束
##  6. 最终分 = 累计分 × 连击倍率 + 零收牌奖励，贪婪再 ×1.2
##
## 牌用 Dictionary {id, suit, rank}，和人机对战 GameCore 的牌一致。

const HAND_SIZE := 6
const RANK_MIN := 6
const RANK_MAX := 14
const SUIT_NAMES := ["黑桃", "红桃", "方块", "梅花"]
const SUIT_SYMBOLS := ["♠", "♥", "♦", "♣"]

const DRAFT_SIZE := 10
const FOE_SIZE := 10
const MAX_LIFE := 5
## 收牌后的手牌上限（多出来的进弃牌堆）
const MAX_HAND := 8
## 囤积最多叠 5 次（开局 2 格 + 5 = 7 格）
const MAX_HOARD := 5
## 每几局给一次祝福
const BLESS_EVERY := 1
const MAX_SLOTS := 7
## 对手「追加同点数」的概率与单组上限
const APPEND_CHANCE := 0.4
const GROUP_MAX := 4

## 选牌阶段就能用的存储效果（其余要在对局里用）
const DRAFT_USABLE := ["shuffle", "wall", "heal", "ace"]

## 祝福定义：id / name / kind / desc / storable / repeatable / weight / requires
const BLESSINGS := [
	# ---- 资源类 ----
	{"id": "supply", "name": "补给", "kind": "resource", "desc": "把选中的一张手牌换成牌池里的随机一张", "storable": true, "repeatable": true, "weight": 14},
	{"id": "start1", "name": "起手式 Ⅰ", "kind": "resource", "desc": "开局手牌 +1（选 7 张）", "storable": false, "repeatable": false, "weight": 8},
	{"id": "start2", "name": "起手式 Ⅱ", "kind": "resource", "desc": "开局手牌再 +1（选 8 张）", "storable": false, "repeatable": false, "weight": 6, "requires": "start1"},
	{"id": "start3", "name": "起手式 Ⅲ", "kind": "resource", "desc": "开局手牌再 +1（选 9 张）", "storable": false, "repeatable": false, "weight": 4, "requires": "start2"},
	{"id": "hoard", "name": "囤积", "kind": "resource", "desc": "存储格 +1（最多 5 次）", "storable": false, "repeatable": true, "weight": 8},
	{"id": "reinforce", "name": "加固", "kind": "resource", "desc": "生命上限 +1，并立刻回 1 点", "storable": false, "repeatable": false, "weight": 5},
	{"id": "foresight", "name": "预知", "kind": "resource", "desc": "选牌候选 +3 张（10 → 13）", "storable": false, "repeatable": false, "weight": 5},
	{"id": "recycle", "name": "回炉", "kind": "resource", "desc": "把弃牌堆随机 3 张洗回牌池", "storable": true, "repeatable": true, "weight": 6},
	# ---- 输出类 ----
	{"id": "combo", "name": "连击大师", "kind": "output", "desc": "按本局最高连击结算：2 连 ×1.2、4 连 ×1.5、6 连 ×2", "storable": false, "repeatable": false, "weight": 8},
	{"id": "precision", "name": "精准打击", "kind": "output", "desc": "连击到双数时，这一组每张再多 +1 分", "storable": false, "repeatable": true, "weight": 8},
	{"id": "perfect", "name": "完美主义", "kind": "output", "desc": "零收牌的一局：结算 +6 分", "storable": false, "repeatable": false, "weight": 6},
	{"id": "greed", "name": "贪婪", "kind": "output", "desc": "分数 ×1.2，每次收牌扣 2 血", "storable": false, "repeatable": false, "weight": 5},
	{"id": "steady", "name": "稳连", "kind": "output", "desc": "收牌 / 弃牌过轮时连击减半，而不是清零", "storable": false, "repeatable": false, "weight": 4},
	{"id": "revenge", "name": "复仇", "kind": "output", "desc": "每收 1 次牌，本局每组结算额外 +1（最多 +3）", "storable": false, "repeatable": false, "weight": 5},
	# ---- 防御类 ----
	{"id": "redraw", "name": "重抽", "kind": "defense", "desc": "弃掉选中的手牌，从牌池补同样张数", "storable": true, "repeatable": true, "weight": 8},
	{"id": "glove", "name": "万能手套", "kind": "defense", "desc": "把选中的手牌换成牌池里随机一张万能花色", "storable": true, "repeatable": true, "weight": 8},
	{"id": "wall", "name": "铁壁", "kind": "defense", "desc": "抵消此次收牌", "storable": true, "repeatable": true, "weight": 4},
	{"id": "heal", "name": "回春", "kind": "defense", "desc": "生命回满", "storable": true, "repeatable": true, "weight": 4},
	# ---- 祝福类 ----
	{"id": "ace", "name": "王牌", "kind": "special", "desc": "获得一张可压整组牌的「王牌」（按压住的张数给分）", "storable": true, "repeatable": true, "weight": 3},
	{"id": "peek", "name": "看牌", "kind": "special", "desc": "看到对手手牌，持续 5 秒", "storable": true, "repeatable": true, "weight": 3},
	{"id": "shuffle", "name": "洗牌", "kind": "special", "desc": "选牌阶段：候选全部洗回，重新抽", "storable": true, "repeatable": true, "weight": 4},
	{"id": "calm", "name": "镇场", "kind": "special", "desc": "本局对手不再追加同点数", "storable": true, "repeatable": true, "weight": 3},
]

## 单人状态。牌都是 Dictionary {id, suit, rank}；attack 为空字典表示没有攻击牌。
class State extends RefCounted:
	var pool: Array = []
	var hand: Array = []
	var foe: Array = []
	var discard: Array = []
	var offer: Array = []
	var attack: Dictionary = {}
	var attack_queue: Array = []
	var group_total := 0
	var life := 5
	var max_life := 5
	var score := 0
	var round := 0
	var games := 0
	var trump_suit := 0
	var slots: Array = [null, null]
	var owned: Array = []
	var phase := "draft"          # draft / play / over
	var over := false
	var win := false
	var streak := 0
	var max_streak := 0
	var take_count := 0          # 本局收牌次数（完美主义）
	var revenge := 0             # 复仇层数（本局）
	var append_ban := false      # 镇场
	var aces := 0
	var next_take_free := false  # 铁壁待生效
	var log: Array = []
	var rng := RandomNumberGenerator.new()

# ------------------------------------------------------------------ 牌面 / 基础

static func create_deck() -> Array:
	var deck: Array = []
	var id := 0
	for suit in 4:
		for rank in range(RANK_MIN, RANK_MAX + 1):
			id += 1
			deck.append({"id": id, "suit": suit, "rank": rank})
	return deck

static func rank_text(rank: int) -> String:
	match rank:
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
	return str(rank)

static func card_text(card: Dictionary) -> String:
	if card.is_empty():
		return "无"
	return "%s%s" % [SUIT_NAMES[card.suit], rank_text(card.rank)]

static func cards_text(cards: Array) -> String:
	if cards.is_empty():
		return "无"
	if cards.size() == 1:
		return card_text(cards[0])
	var same_rank := true
	for card in cards:
		if card.rank != cards[0].rank:
			same_rank = false
	var parts: Array = []
	if same_rank:
		parts.append("%d 张 %s" % [cards.size(), rank_text(cards[0].rank)])
	for card in cards:
		parts.append(card_text(card))
	return " ".join(PackedStringArray(parts)) if not same_rank else parts[0]

## 单张压牌：万能压任意普通；万能之间比点数；普通同花色比点数
static func beats(card: Dictionary, target: Dictionary, trump: int) -> bool:
	if target.suit == trump:
		return card.suit == trump and card.rank > target.rank
	if card.suit == trump:
		return true
	if card.suit == target.suit:
		return card.rank > target.rank
	return false

## 张数相等的「逐一压住」——二分图匹配（和人机对战 GameCore 的防守判定一致）
static func covers_all(def_cards: Array, atk_cards: Array, trump: int) -> bool:
	if def_cards.size() != atk_cards.size():
		return false
	if atk_cards.is_empty():
		return true
	var owner_of: Array = []
	for i in def_cards.size():
		owner_of.append(-1)
	for i in atk_cards.size():
		var visited: Array = []
		for j in def_cards.size():
			visited.append(false)
		if not _augment_match(i, def_cards, atk_cards, trump, owner_of, visited):
			return false
	return true

static func _augment_match(atk_idx: int, def_cards: Array, atk_cards: Array, trump: int,
		owner_of: Array, visited: Array) -> bool:
	for j in def_cards.size():
		if visited[j]:
			continue
		if not beats(def_cards[j], atk_cards[atk_idx], trump):
			continue
		visited[j] = true
		var owner: int = owner_of[j]
		if owner == -1 or _augment_match(owner, def_cards, atk_cards, trump, owner_of, visited):
			owner_of[j] = atk_idx
			return true
	return false

## 同点数分组：组大的在前，张数相同点数小的在前
static func same_rank_groups(cards: Array) -> Array:
	var buckets := {}
	for card in cards:
		if not buckets.has(card.rank):
			buckets[card.rank] = []
		buckets[card.rank].append(card)
	var ranks: Array = buckets.keys()
	ranks.sort_custom(func(a, b):
		if buckets[a].size() != buckets[b].size():
			return buckets[a].size() > buckets[b].size()
		return a < b
	)
	var out: Array = []
	for rank in ranks:
		out.append(buckets[rank])
	return out

## 手牌排序：万能最左 → 按花色 → 点数从大到小（返回新数组）
static func sort_hand(hand: Array, trump: int) -> Array:
	var out: Array = hand.duplicate()
	out.sort_custom(func(a, b):
		var ka: int = 0 if a.suit == trump else 1 + int(a.suit)
		var kb: int = 0 if b.suit == trump else 1 + int(b.suit)
		if ka != kb:
			return ka < kb
		return a.rank > b.rank
	)
	return out

static func shuffled(arr: Array, rng: RandomNumberGenerator) -> Array:
	var a: Array = arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp
	return a

# ------------------------------------------------------------------ 开局

static func create_solo(seed_value: int = 0) -> State:
	var s := State.new()
	if seed_value != 0:
		s.rng.seed = seed_value
	else:
		s.rng.randomize()

	var deck: Array = shuffled(create_deck(), s.rng)
	s.trump_suit = deck[s.rng.randi_range(0, deck.size() - 1)].suit
	s.offer = deck.slice(0, DRAFT_SIZE)
	s.pool = deck.slice(DRAFT_SIZE, deck.size())
	s.life = MAX_LIFE
	s.max_life = MAX_LIFE
	s.phase = "draft"
	return s

## 选牌候选张数：默认 10，有「预知」时 13
static func draft_size(s: State) -> int:
	return DRAFT_SIZE + (3 if s.owned.has("foresight") else 0)

## 起手式带来的额外手牌数
static func bonus_hand(s: State) -> int:
	var n := 0
	if s.owned.has("start1"): n += 1
	if s.owned.has("start2"): n += 1
	if s.owned.has("start3"): n += 1
	return n

## 玩家从候选里挑牌，挑够 6 + 起手式 张数
static func draft_hand(s: State, picked_ids: Array) -> bool:
	if s.phase != "draft":
		return false
	var want := HAND_SIZE + bonus_hand(s)
	if picked_ids.size() != want:
		return false
	var wanted := {}
	for id in picked_ids:
		wanted[int(id)] = true
	var picked: Array = []
	for id in picked_ids:
		var card := _find_by_id(s.offer, int(id))
		if card.is_empty():
			return false
		picked.append(card)
	s.hand = picked
	var leftover: Array = []
	for card in s.offer:
		if not wanted.has(card.id):
			leftover.append(card)
	var available: Array = shuffled(leftover + s.pool, s.rng)
	s.foe = available.slice(0, FOE_SIZE)
	s.pool = available.slice(FOE_SIZE, available.size())
	s.offer = []
	s.phase = "play"
	s.round = 1
	s.log.append("开局：手牌 %d 张，对手 %d 张，牌池 %d 张" % [s.hand.size(), s.foe.size(), s.pool.size()])
	return true

static func _find_by_id(cards: Array, id: int) -> Dictionary:
	for card in cards:
		if card.id == id:
			return card
	return {}

static func _take_by_id(cards: Array, id: int) -> Dictionary:
	for i in cards.size():
		if cards[i].id == id:
			return cards.pop_at(i)
	return {}

# ------------------------------------------------------------------ 对手出牌

static func foe_attack(s: State) -> Dictionary:
	if s.phase != "play" or s.over:
		return {}
	if not s.attack.is_empty():
		return s.attack
	if s.foe.is_empty():
		s.foe = _draw_from_pool(s, FOE_SIZE)
	if s.foe.is_empty():
		return {}
	# 70% 出「同点数最多」的那一组，30% 随便挑一组
	var groups: Array = same_rank_groups(s.foe)
	var group: Array = groups[0] if groups.size() > 0 else []
	if groups.size() > 1 and s.rng.randf() < 0.3:
		group = groups[s.rng.randi_range(0, groups.size() - 1)]
	# 起手最多 2 张，剩下的同点数留在对手手里，压完整组后可能追加
	var limit: int = maxi(1, mini(mini(group.size(), s.hand.size()), 2))
	var initial := 1 + int(s.rng.randf() * limit)
	var picked: Array = group.slice(0, initial)
	var ids: Array = []
	for card in picked:
		ids.append(card.id)
	var rest: Array = []
	for card in s.foe:
		if not ids.has(card.id):
			rest.append(card)
	s.foe = rest
	s.attack = picked[0] if picked.size() > 0 else {}
	s.attack_queue = picked.slice(1, picked.size())
	s.group_total = picked.size()
	return s.attack

## 桌面上这一整组攻击牌（第一张 + 队列）
static func attack_group(s: State) -> Array:
	if s.attack.is_empty():
		return []
	return [s.attack] + s.attack_queue

## 这几张手牌能不能一次压住整组：张数相等 + 任意配对
static func can_cover(s: State, card_ids: Array) -> bool:
	if s.phase != "play" or s.over:
		return false
	var group: Array = attack_group(s)
	if group.is_empty() or card_ids.size() != group.size():
		return false
	var cards: Array = []
	for id in card_ids:
		var card := _find_by_id(s.hand, int(id))
		if card.is_empty():
			return false
		cards.append(card)
	return covers_all(cards, group, s.trump_suit)

static func maybe_append_same_rank(s: State, rank: int) -> bool:
	if s.append_ban:
		return false
	if s.hand.is_empty():
		return false
	if s.group_total >= GROUP_MAX:
		return false
	if s.rng.randf() >= APPEND_CHANCE:
		return false
	var extra := {}
	var extra_id := -1
	for card in s.foe:
		if card.rank == rank:
			extra = card
			extra_id = card.id
			break
	if extra.is_empty():
		return false
	var rest: Array = []
	for card in s.foe:
		if card.id != extra_id:
			rest.append(card)
	s.foe = rest
	s.attack = extra
	s.attack_queue = []
	s.group_total += 1
	s.log.append("对手追加同点数 %d" % rank)
	return true

# ------------------------------------------------------------------ 玩家行动

## 一次压住整组（张数相等、任意配对）
static func suppress(s: State, card_ids: Array) -> bool:
	if not can_cover(s, card_ids):
		return false
	var group: Array = attack_group(s)
	var rank: int = group[0].rank

	var played: Array = []
	for id in card_ids:
		var card := _take_by_id(s.hand, int(id))
		if not card.is_empty():
			played.append(card)
	s.discard.append_array(played)
	s.discard.append_array(group)
	s.attack = {}
	s.attack_queue = []

	s.round += 1
	s.streak += 1
	if s.streak > s.max_streak:
		s.max_streak = s.streak
	# 连击奖励：2 / 4 / 6 连各给一次
	if s.streak == 2:
		s.score += 3
	elif s.streak == 4:
		s.score += 6
	elif s.streak == 6:
		s.score += 15

	# 计分：压住几张 +几张；精准打击在双数连击时这一组每张再 +1；复仇每层 +1
	var gain: int = group.size()
	if s.owned.has("precision") and s.streak % 2 == 0:
		gain += group.size()
	gain += s.revenge
	s.score += gain

	maybe_append_same_rank(s, rank)
	check_end(s)
	return true

## 压不住 → 收牌（手牌上限 8，多出来的进弃牌堆）
static func take_cards(s: State) -> bool:
	if s.phase != "play" or s.over or s.attack.is_empty():
		return false
	var attack: Dictionary = s.attack
	var rest: Array = s.attack_queue.duplicate()
	s.attack = {}
	s.attack_queue = []
	s.group_total = 0

	if s.next_take_free:
		s.next_take_free = false
		s.discard.append(attack)
		s.discard.append_array(rest)
		s.log.append("铁壁生效：不收牌")
	else:
		s.hand.append(attack)
		s.hand.append_array(rest)
		var overflow := 0
		while s.hand.size() > MAX_HAND:
			s.discard.append(s.hand.pop_back())
			overflow += 1
		var dmg := 2 if s.owned.has("greed") else 1
		s.life -= dmg
		s.take_count += 1
		s.revenge = mini(3, s.revenge + 1)
		var extra := "" if overflow == 0 else "，手牌超上限丢 %d 张" % overflow
		s.log.append("收牌 +1，生命 −%d%s" % [dmg, extra])

	s.round += 1
	s.streak = int(s.streak / 2.0) if s.owned.has("steady") else 0
	check_end(s)
	return true

## 王牌压整组（按张数给分）
static func play_ace(s: State) -> bool:
	if s.phase != "play" or s.over or s.attack.is_empty():
		return false
	if s.aces <= 0:
		return false
	var covered := 1 + s.attack_queue.size()
	s.aces -= 1
	s.discard.append(s.attack)
	s.discard.append_array(s.attack_queue)
	s.attack = {}
	s.attack_queue = []
	s.group_total = 0
	s.round += 1
	s.streak += 1
	if s.streak > s.max_streak:
		s.max_streak = s.streak
	s.score += covered
	check_end(s)
	return true

## 弃牌过轮：丢掉手里 1 张，生命 −1
static func pass_round(s: State, card_id: int) -> bool:
	if s.phase != "play" or s.over or s.attack.is_empty():
		return false
	var card := _take_by_id(s.hand, card_id)
	if card.is_empty():
		return false
	s.discard.append(card)
	s.discard.append(s.attack)
	s.discard.append_array(s.attack_queue)
	s.attack = {}
	s.attack_queue = []
	s.group_total = 0
	s.round += 1
	s.streak = int(s.streak / 2.0) if s.owned.has("steady") else 0
	if s.next_take_free:
		s.next_take_free = false
		s.log.append("铁壁生效：弃牌不扣血")
	else:
		s.life -= 1
		s.log.append("弃牌过轮 −1 生命")
	check_end(s)
	return true

# ------------------------------------------------------------------ 摸牌 / 结算

static func _draw_from_pool(s: State, n: int) -> Array:
	var out: Array = []
	for i in n:
		if s.pool.is_empty():
			s.pool = shuffled(s.discard, s.rng)
			s.discard = []
		if s.pool.is_empty():
			break
		out.append(s.pool.pop_back())
	return out

static func check_end(s: State) -> void:
	if s.over:
		return
	if s.life <= 0:
		finish(s)
		return

	var hand_empty := s.hand.is_empty()
	var foe_empty := s.foe.is_empty() and s.attack.is_empty()
	if not hand_empty and not foe_empty:
		return

	# 收尾：全场牌收回弃牌堆，保证 36 张守恒
	if not s.attack.is_empty():
		s.discard.append(s.attack)
		s.attack = {}
	if not s.attack_queue.is_empty():
		s.discard.append_array(s.attack_queue)
		s.attack_queue = []
	s.group_total = 0
	s.discard.append_array(s.hand)
	s.discard.append_array(s.foe)
	s.hand = []
	s.foe = []

	s.games += 1
	s.score += 5
	if s.owned.has("perfect") and s.take_count == 0:
		s.score += 6
	s.log.append("第 %d 局结束" % s.games)

	var size := draft_size(s)
	var rest: Array = shuffled(s.pool + s.discard, s.rng)
	s.discard = []
	s.pool = rest
	if rest.size() < size:
		s.offer = rest
		s.pool = []
	else:
		s.offer = rest.slice(0, size)
		s.pool = rest.slice(size, rest.size())
	s.revenge = 0
	s.append_ban = false
	s.take_count = 0
	s.phase = "draft"

static func finish(s: State) -> void:
	s.over = true
	s.win = false
	s.phase = "over"
	var mult := 1.0
	if s.owned.has("combo"):
		if s.max_streak >= 6:
			mult = 2.0
		elif s.max_streak >= 4:
			mult = 1.5
		elif s.max_streak >= 2:
			mult = 1.2
	var base := s.score * mult
	if s.owned.has("greed"):
		base *= 1.2
	s.score = int(round(base))

# ------------------------------------------------------------------ 祝福

static func blessing_def(id: String) -> Dictionary:
	for b in BLESSINGS:
		if b.id == id:
			return b
	return {}

## 把祝福放进存储格（格满时需要指定替换哪一格）
static func store_blessing(s: State, id: String, replace_index: int = -1) -> bool:
	var def := blessing_def(id)
	if def.is_empty():
		return false

	if not def.storable:
		if s.owned.has(id) and not def.repeatable:
			return false
		var req: String = def.get("requires", "")
		if req != "" and not s.owned.has(req):
			return false
		if id == "hoard" and s.owned.count("hoard") >= MAX_HOARD:
			return false
		s.owned.append(id)
		if id == "hoard":
			s.slots.append(null)
		if id == "reinforce":
			s.max_life += 1
			s.life += 1
		s.log.append("获得 %s" % def.name)
		return true

	var empty := s.slots.find(null)
	if empty >= 0:
		s.slots[empty] = id
		return true
	if replace_index >= 0 and replace_index < s.slots.size():
		s.slots[replace_index] = id
		return true
	return false

## 使用存储格里的效果
static func use_slot(s: State, slot_index: int, target_id: int = -1, target_ids: Array = []) -> bool:
	if s.over:
		return false
	if slot_index < 0 or slot_index >= s.slots.size():
		return false
	var id = s.slots[slot_index]
	if id == null:
		return false
	# 洗牌/铁壁/回春/王牌在选牌阶段也能用，其余要求在对局中
	if s.phase != "play" and not (s.phase == "draft" and DRAFT_USABLE.has(id)):
		return false

	match id:
		"supply":
			var i := -1
			for k in s.hand.size():
				if s.hand[k].id == target_id:
					i = k
					break
			if i < 0 or s.pool.is_empty():
				return false
			var fresh: Dictionary = s.pool.pop_at(s.rng.randi_range(0, s.pool.size() - 1))
			s.pool.append(s.hand[i])
			s.hand[i] = fresh
		"glove":
			var gi := -1
			for k in s.hand.size():
				if s.hand[k].id == target_id:
					gi = k
					break
			if gi < 0:
				return false
			var candidates: Array = []
			for card in s.pool:
				if card.suit == s.trump_suit:
					candidates.append(card)
			if candidates.is_empty():
				return false
			var pick: Dictionary = candidates[s.rng.randi_range(0, candidates.size() - 1)]
			var remain: Array = []
			for card in s.pool:
				if card.id != pick.id:
					remain.append(card)
			s.pool = remain
			s.pool.append(s.hand[gi])
			s.hand[gi] = pick
		"redraw":
			var ids: Array = target_ids if not target_ids.is_empty() else ([target_id] if target_id >= 0 else [])
			var n := mini(ids.size(), 6)
			for k in n:
				var card := _take_by_id(s.hand, int(ids[k]))
				if card.is_empty():
					continue
				s.pool.append(card)
				var fresh := _draw_random_from_pool(s)
				if not fresh.is_empty():
					s.hand.append(fresh)
		"wall":
			s.next_take_free = true
		"heal":
			s.life = s.max_life
		"recycle":
			var back: Array = []
			for k in 3:
				if s.discard.is_empty():
					break
				back.append(s.discard.pop_at(s.rng.randi_range(0, s.discard.size() - 1)))
			if back.is_empty():
				return false
			s.pool.append_array(back)
			s.log.append("回炉：%d 张洗回牌池" % back.size())
		"calm":
			s.append_ban = true
			s.log.append("镇场：本局不再追加")
		"ace":
			s.aces += 1
		"peek":
			s.log.append("看牌：对手手牌已揭示")
		"shuffle":
			var size := draft_size(s)
			var rest: Array = shuffled(s.pool + s.offer + s.discard + s.hand + s.foe, s.rng)
			if not s.attack.is_empty():
				rest.append(s.attack)
				s.attack = {}
			if not s.attack_queue.is_empty():
				rest.append_array(s.attack_queue)
				s.attack_queue = []
			s.group_total = 0
			s.hand = []
			s.foe = []
			s.discard = []
			s.offer = rest.slice(0, size)
			s.pool = rest.slice(size, rest.size())
			s.phase = "draft"
		_:
			return false

	s.slots[slot_index] = null
	var def := blessing_def(String(id))
	s.log.append("使用 %s" % (def.get("name", id) if not def.is_empty() else id))
	if s.phase == "play":
		check_end(s)
	return true

## 从牌池随机抽一张（抽走）
static func _draw_random_from_pool(s: State) -> Dictionary:
	if s.pool.is_empty():
		return {}
	return s.pool.pop_at(s.rng.randi_range(0, s.pool.size() - 1))

## 按权重抽 3 个候选祝福；已获得且不可重复的会被排除
static func roll_blessings(s: State) -> Array:
	var hoard_used := s.owned.count("hoard")
	var pool: Array = []
	for b in BLESSINGS:
		if not b.repeatable and (s.owned.has(b.id) or s.slots.has(b.id)):
			continue
		if b.id == "hoard" and hoard_used >= MAX_HOARD:
			continue
		var req: String = b.get("requires", "")
		if req != "" and not s.owned.has(req):
			continue
		pool.append(b)

	var picked: Array = []
	var used := {}
	for n in 3:
		if picked.size() >= pool.size():
			break
		var total := 0
		for b in pool:
			if not used.has(b.id):
				total += int(b.weight)
		if total <= 0:
			break
		var r := s.rng.randf() * total
		for b in pool:
			if used.has(b.id):
				continue
			r -= int(b.weight)
			if r <= 0:
				picked.append(b.id)
				used[b.id] = true
				break
	return picked

## 总牌数守恒检查（开发用）
static func total_cards(s: State) -> int:
	return s.pool.size() + s.hand.size() + s.foe.size() + s.discard.size() + s.offer.size() \
		+ (0 if s.attack.is_empty() else 1) + s.attack_queue.size()
