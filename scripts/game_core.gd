extends RefCounted
## 《六个纸牌》规则内核 —— 纯逻辑，不依赖任何节点，可 headless 批量模拟。
##
## 牌池：6~A × 四花色 = 36 张（A = 14）
## 每局随机定一个「万能花色」：万能花色任意点数可压任意普通花色；万能之间比点数；
## 普通花色之间只能同花色比点数。
##
## 出牌单位是「一组牌」：同一轮可以一次出 1~N 张**相同点数**的牌；
## 守方要用**相同张数**、更大的牌压过。
##
## 一轮流程：
##   攻方出一组 → 守方压 → 攻方队友补牌（同点数，可多张）→ 守方压 → ……
##   攻方队一轮最多出 6 张（按张数算）
##   全部压过 = 翻篇；守方压不过/不出 = 包牌（守方收下本轮桌面全部牌）

signal log_line(text: String)
signal state_changed()

const HAND_SIZE := 6
const MAX_TEAM_PLAYS := 6
const RANK_MIN := 6
const RANK_MAX := 14
const SUIT_NAMES := ["黑桃", "红桃", "方块", "梅花"]
const SUIT_SYMBOLS := ["♠", "♥", "♦", "♣"]
const SEAT_NAMES := ["你", "左家", "队友", "右家"]
const TEAM_NAMES := ["你方", "对方"]
const TEAM_OF := [0, 1, 0, 1]

## phase: attack（攻方出牌）/ defend（守方压牌）/ supplement（队友补牌）/ finished
var phase := "attack"
var current := 0
var attacker := 0
var defender := -1
var winner := -1

var hands: Array = [[], [], [], []]
var draw_pile: Array = []
var discard: Array = []
## 本轮出牌记录：[{player, cards: Array, beats: int}]
var plays: Array = []
## 本局所有打出过的牌（AI 记牌用）
var played_cards: Array = []
## 最近一次结算（UI 用来播放包牌动画）：{seq, kind, defender, cards}
var last_resolve: Dictionary = {}
## 出完牌的先后顺序（座位号）与名次积分：第 1/2/3/4 名
const FINISH_POINTS := [6, 5, 2, 0]
## 本轮结束时谁摸了几张：[{seat, count}]（UI 用来播放摸牌动画）
var last_draws: Array = []
var finish_order: Array = []
## 每个座位的名次（-1 = 没出完；并列时两人名次相同）
var finish_place: Array = [-1, -1, -1, -1]
var team_scores := [0, 0]
var trump_suit := 0
## 开局先手：手握最小万能牌的座位（-1 = 未定）与那张牌
var first_seat := -1
var first_card: Dictionary = {}
var turn_no := 0

var rng := RandomNumberGenerator.new()
var _pending := -1
var _card_id := 0

# ------------------------------------------------------------------ 开局

func setup(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	hands = [[], [], [], []]
	draw_pile = []
	discard = []
	finish_order = []
	finish_place = [-1, -1, -1, -1]
	team_scores = [0, 0]
	last_draws = []
	plays = []
	played_cards = []
	last_resolve = {}
	winner = -1
	turn_no = 0
	first_seat = -1
	first_card = {}
	_pending = -1
	_card_id = 0

	var deck := _make_deck()
	_shuffle(deck)
	# 抽 1 张定本局万能花色，然后放回牌池（总数仍为 36，公共堆 12 张）
	trump_suit = deck[rng.randi_range(0, deck.size() - 1)].suit

	for i in HAND_SIZE:
		for p in 4:
			hands[p].append(deck.pop_back())
	draw_pile = deck
	for p in 4:
		_sort_hand(p)

	var first := _find_first_attacker()
	if first < 0:
		log_line.emit("四人手中都没有万能花色，重新发牌")
		setup(0 if seed_value == 0 else seed_value + 1000)
		return

	first_seat = first
	first_card = _lowest_trump(first)
	log_line.emit("本局万能花色：%s %s" % [SUIT_NAMES[trump_suit], SUIT_SYMBOLS[trump_suit]])
	log_line.emit("%s 先手进攻（手中最小的万能牌是 %s）" % [SEAT_NAMES[first], card_text(first_card)])
	start_turn(first)

func _make_deck() -> Array:
	var deck: Array = []
	for suit in 4:
		for rank in range(RANK_MIN, RANK_MAX + 1):
			_card_id += 1
			deck.append({"id": _card_id, "suit": suit, "rank": rank})
	return deck

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

func _find_first_attacker() -> int:
	var best := -1
	var best_rank := 999
	for p in 4:
		for card in hands[p]:
			if card.suit == trump_suit and card.rank < best_rank:
				best_rank = card.rank
				best = p
	return best

func _lowest_trump(p: int) -> Dictionary:
	var best: Dictionary = {}
	for card in hands[p]:
		if card.suit != trump_suit:
			continue
		if best.is_empty() or card.rank < best.rank:
			best = card
	return best

# ------------------------------------------------------------------ 回合

func start_turn(a: int) -> void:
	attacker = a
	defender = _next_opponent_after(a)
	plays = []
	_pending = -1
	phase = "attack"
	current = attacker
	turn_no += 1
	log_line.emit("—— 第 %d 轮 · %s 进攻 ——" % [turn_no, SEAT_NAMES[attacker]])
	state_changed.emit()

## 返回所有合法出牌组合（每个组合是一个牌数组）
func legal_groups(player: int) -> Array:
	if winner != -1 or player != current:
		return []
	match phase:
		"attack":
			return _attack_groups(player)
		"defend":
			if _pending < 0:
				return []
			return _defend_sets(player, plays[_pending].cards)
		"supplement":
			return _supplement_groups(player)
	return []

## 本轮攻方队还能出几张：
##   ① 一轮最多 6 张
##   ② 公共摸牌堆摸完后，出牌张数不能超过防守方当前手牌数（否则守方根本没牌可压）
func play_room() -> int:
	var room: int = MAX_TEAM_PLAYS - team_cards_played()
	if draw_pile.is_empty() and defender >= 0:
		room = mini(room, hands[defender].size())
	return maxi(room, 0)

func _attack_groups(player: int) -> Array:
	var buckets := _rank_buckets(player)
	var room: int = play_room()
	var out: Array = []
	for rank in buckets:
		var bucket: Array = buckets[rank]
		var max_size: int = mini(bucket.size(), room)
		for size in range(1, max_size + 1):
			out.append(bucket.slice(0, size))
	return out

## 防守：攻方出 N 张就要用 N 张**逐一压住**（点数不必相同），
## 每张攻方牌要么用同花色更大的牌，要么用万能牌；配不出来就只能包牌。
func _defend_sets(player: int, target: Array, limit: int = 6) -> Array:
	if hands[player].size() < target.size():
		return []
	# 便宜的牌优先试，先搜到的组合就是最省的
	var hand: Array = hands[player].duplicate()
	hand.sort_custom(func(a, b): return _card_cost(a) < _card_cost(b))

	# 先用二分匹配判断「到底压不压得住」，避免搜索爆炸导致误判
	if not _feasible(hand, target):
		return []

	var out: Array = []
	var chosen: Array = []
	var used := {}
	var budget := [4000]
	_dfs_defend(0, hand, target, chosen, used, out, limit, budget)
	return out

## 匈牙利增广路：手牌能不能逐一压住 target
func _feasible(hand: Array, target: Array) -> bool:
	var match_atk := {}
	for i in target.size():
		if not _augment(i, hand, target, match_atk, {}):
			return false
	return true

func _augment(i: int, hand: Array, target: Array, match_atk: Dictionary, visited: Dictionary) -> bool:
	for j in hand.size():
		if visited.has(j):
			continue
		if not beats(hand[j], target[i]):
			continue
		visited[j] = true
		var owner := -1
		for k in match_atk:
			if int(match_atk[k]) == j:
				owner = k
				break
		if owner == -1 or _augment(owner, hand, target, match_atk, visited):
			match_atk[i] = j
			return true
	return false

func _dfs_defend(i: int, hand: Array, target: Array, chosen: Array, used: Dictionary,
		out: Array, limit: int, budget: Array) -> void:
	if out.size() >= limit or budget[0] <= 0:
		return
	if i >= target.size():
		out.append(chosen.duplicate())
		return
	for j in hand.size():
		if used.has(j):
			continue
		budget[0] -= 1
		if budget[0] <= 0:
			return
		if not beats(hand[j], target[i]):
			continue
		used[j] = true
		chosen.append(hand[j])
		_dfs_defend(i + 1, hand, target, chosen, used, out, limit, budget)
		chosen.pop_back()
		used.erase(j)

## 这 N 张牌能不能把这 N 张攻方牌全部压住（二分图配对）
func _covers_all(def_cards: Array, atk_cards: Array) -> bool:
	if def_cards.size() != atk_cards.size():
		return false
	return _match_attack(0, def_cards, atk_cards, {})

func _match_attack(i: int, def_cards: Array, atk_cards: Array, used: Dictionary) -> bool:
	if i >= atk_cards.size():
		return true
	for j in def_cards.size():
		if used.has(j):
			continue
		if beats(def_cards[j], atk_cards[i]):
			used[j] = true
			if _match_attack(i + 1, def_cards, atk_cards, used):
				return true
			used.erase(j)
	return false

func _card_cost(card: Dictionary) -> float:
	var value := float(card.rank)
	if card.suit == trump_suit:
		value += 20.0
	return value

## 补牌：桌面上出现过的点数都能补，而且**不同点数可以一次补出去**。
## 例：队友出黑桃7、守方用黑桃10压住，你手里有 7 和 10 —— 这两张可以一起补。
func _supplement_groups(player: int) -> Array:
	var room: int = play_room()
	if room <= 0:
		return []
	var seen := {}
	for item in plays:
		for card in item.cards:
			seen[card.rank] = true
	var pool: Array = []
	for card in hands[player]:
		if seen.has(card.rank):
			pool.append(card)
	var out: Array = []
	var max_size: int = mini(room, pool.size())
	_supplement_walk(pool, 0, [], out, max_size)
	return out

func _supplement_walk(pool: Array, start: int, cur: Array, out: Array, max_size: int) -> void:
	if not cur.is_empty():
		out.append(cur.duplicate())
	if cur.size() >= max_size:
		return
	for i in range(start, pool.size()):
		cur.append(pool[i])
		_supplement_walk(pool, i + 1, cur, out, max_size)
		cur.pop_back()

func _rank_buckets(player: int) -> Dictionary:
	var buckets := {}
	for card in hands[player]:
		if not buckets.has(card.rank):
			buckets[card.rank] = []
		buckets[card.rank].append(card)
	return buckets

func can_play(player: int, cards: Array) -> bool:
	if cards.is_empty():
		return false
	if winner != -1 or player != current:
		return false
	if phase == "defend":
		if _pending < 0 or _pending >= plays.size():
			return false
		return _covers_all(cards, plays[_pending].cards)
	if phase == "supplement":
		return _valid_supplement_play(player, cards)
	return _valid_same_rank_play(player, cards)

## 进攻合法性：只看语义（同点数 / 都在手里 / 不超张数），不看具体是哪几张
func _valid_same_rank_play(player: int, cards: Array) -> bool:
	var hand: Array = hands[player]
	var rank: int = cards[0].rank
	for c in cards:
		if c.rank != rank:
			return false
		if not _in_hand(hand, c.id):
			return false
	return cards.size() <= play_room()

## 补牌合法性：每张牌点数都得在桌面上出现过，不同点数可以混着补
func _valid_supplement_play(player: int, cards: Array) -> bool:
	var hand: Array = hands[player]
	var seen := {}
	for item in plays:
		for c in item.cards:
			seen[c.rank] = true
	for c in cards:
		if not _in_hand(hand, c.id):
			return false
		if not seen.has(c.rank):
			return false
	return cards.size() <= play_room()

func _in_hand(hand: Array, id: int) -> bool:
	for c in hand:
		if c.id == id:
			return true
	return false

## 出不了牌的原因（给界面显示）
func invalid_reason(player: int, cards: Array) -> String:
	if cards.is_empty():
		return "还没选牌"
	if phase == "defend":
		var need: int = plays[_pending].cards.size() if _pending >= 0 else 0
		if cards.size() != need:
			return "要压住 %d 张，你选了 %d 张" % [need, cards.size()]
		return "这几张压不住桌面上的牌"
	if phase == "supplement":
		if cards.size() > play_room():
			return "本轮最多还能出 %d 张" % play_room()
		return "补牌只能补桌面上已经出现过的点数"
	for c in cards:
		if c.rank != cards[0].rank:
			return "一次只能出相同点数的牌"
	if cards.size() > play_room():
		return "本轮最多还能出 %d 张" % play_room()
	return "这套牌不符合出牌规则"

func play_cards(player: int, cards: Array) -> bool:
	if not can_play(player, cards):
		return false
	for card in cards:
		for i in hands[player].size():
			if hands[player][i].id == card.id:
				hands[player].remove_at(i)
				break

	var index := plays.size()
	plays.append({"player": player, "cards": cards, "beats": -1})
	for card in cards:
		played_cards.append(card)
	log_line.emit("%s 出 %s" % [SEAT_NAMES[player], cards_text(cards)])

	match phase:
		"attack":
			_pending = index
			phase = "defend"
			if defender < 0:
				_resolve("fanpian")
				return true
			current = defender
		"defend":
			plays[index].beats = _pending
			_pending = -1
			_after_defender_beats()
			return true
		"supplement":
			_pending = index
			phase = "defend"
			current = defender
	state_changed.emit()
	return true

func _after_defender_beats() -> void:
	if team_cards_played() >= MAX_TEAM_PLAYS:
		log_line.emit("攻方队已出满 %d 张，停止补牌" % MAX_TEAM_PLAYS)
		_resolve("fanpian")
		return
	var seat := _supplement_seat()
	if seat < 0:
		_resolve("fanpian")
		return
	phase = "supplement"
	current = seat
	state_changed.emit()

## 补牌顺序：进攻方优先；进攻方没得补了，才轮到队友
func _supplement_seat() -> int:
	var partner := (attacker + 2) % 4
	for p in [attacker, partner]:
		if p < 0 or p >= 4:
			continue
		if hands[p].is_empty():
			continue
		if _supplement_groups(p).is_empty():
			continue
		return p
	return -1

func pass_turn(player: int) -> bool:
	if winner != -1 or player != current:
		return false
	if phase == "defend":
		log_line.emit("%s 压不过，选择不出" % SEAT_NAMES[player])
		_resolve("bao")
		return true
	if phase == "supplement":
		log_line.emit("%s 不再补牌" % SEAT_NAMES[player])
		_resolve("fanpian")
		return true
	return false

# ------------------------------------------------------------------ 结算

func _resolve(kind: String) -> void:
	var table_cards: Array = []
	for item in plays:
		for card in item.cards:
			table_cards.append(card)

	var order := _draw_order(kind)
	if kind == "bao" and defender >= 0:
		for card in table_cards:
			hands[defender].append(card)
		log_line.emit("包牌：%s 收下 %d 张桌面牌" % [SEAT_NAMES[defender], table_cards.size()])
	else:
		discard.append_array(table_cards)
		log_line.emit("翻篇：无牌可收，%d 张牌打出" % table_cards.size())

	var seq: int = int(last_resolve.get("seq", 0)) + 1
	last_resolve = {
		"seq": seq,
		"kind": kind,
		"defender": defender,
		"cards": table_cards.duplicate(),
	}

	plays = []
	_pending = -1
	_draw_phase(order)
	for p in 4:
		_sort_hand(p)

	_note_finished(kind)
	if _game_over():
		_finish_game()
		return

	# 逆时针：包牌后由守方逆时针的下一位先手；翻牌仍是守方先攻
	var base: int = defender if defender >= 0 else attacker
	if kind == "bao" and defender >= 0:
		base = (defender + 3) % 4

	# 有人出完之后，避免「同一个人一直进攻」：3 人以上时优先换一个
	# 既不是上一位攻方、也不是刚防守方的人来进攻；只剩两人时不换
	var next := -1
	if kind == "bao" and _active_count() > 2:
		var last_atk := attacker
		var last_def := defender
		next = _first_nonempty_where(base, func(p): return p != last_atk and p != last_def)
		if next < 0:
			next = _first_nonempty_where(base, func(p): return p != last_atk)
	if next < 0:
		next = _first_nonempty_from(base)
	if next < 0:
		_finish_game()
		return
	start_turn(next)

## 记录出完牌的先后顺序（摸牌补手之后才算真正出完）；
## 攻方最后一张出完、守方正好压住、两边都出完 → 并列同一名次、同样分数
func _note_finished(kind: String) -> void:
	var newly: Array = []
	for p in 4:
		if hands[p].is_empty() and finish_place[p] < 0:
			newly.append(p)
	if newly.is_empty():
		return
	var next_place: int = finish_order.size() + 1

	var can_tie := kind == "fanpian" and attacker != defender \
		and newly.has(attacker) and newly.has(defender)
	if can_tie:
		for p in [attacker, defender]:
			finish_order.append(p)
			finish_place[p] = next_place
			log_line.emit("%s 出完手牌 · 与对手并列第 %d 名 +%d 分" % [
				SEAT_NAMES[p], next_place, FINISH_POINTS[next_place - 1]])
		for p in newly:
			if p == attacker or p == defender:
				continue
			var place: int = finish_order.size() + 1
			finish_order.append(p)
			finish_place[p] = place
			log_line.emit("%s 出完手牌 · 第 %d 名 +%d 分" % [SEAT_NAMES[p], place, FINISH_POINTS[place - 1]])
		return

	for p in newly:
		var place: int = finish_order.size() + 1
		finish_order.append(p)
		finish_place[p] = place
		log_line.emit("%s 出完手牌 · 第 %d 名 +%d 分" % [SEAT_NAMES[p], place, FINISH_POINTS[place - 1]])

## 某座位拿到的分数（没出完 = 0）
func seat_points(seat: int) -> int:
	var place: int = finish_place[seat]
	return FINISH_POINTS[place - 1] if place > 0 else 0

func _game_over() -> bool:
	if finish_order.size() >= 3:
		return true
	if _active_count() <= 1:
		return true
	# 同一队两人都出完 → 立刻结算，另一队两人这一局 0 分
	var team0_done: bool = int(finish_place[0]) > 0 and int(finish_place[2]) > 0
	var team1_done: bool = int(finish_place[1]) > 0 and int(finish_place[3]) > 0
	return team0_done or team1_done

func _finish_game() -> void:
	team_scores = [0, 0]
	for p in 4:
		if finish_place[p] > 0:
			team_scores[TEAM_OF[p]] += FINISH_POINTS[finish_place[p] - 1]
	if team_scores[0] > team_scores[1]:
		winner = 0
	elif team_scores[1] > team_scores[0]:
		winner = 1
	else:
		winner = TEAM_OF[finish_order[0]] if not finish_order.is_empty() else -1
	phase = "finished"
	var order_text: Array[String] = []
	for i in finish_order.size():
		order_text.append("%d.%s" % [i + 1, SEAT_NAMES[finish_order[i]]])
	log_line.emit("本局结束：你方 %d : %d 对方　（%s）" % [
		team_scores[0], team_scores[1], " ".join(PackedStringArray(order_text))])
	state_changed.emit()

func _ccw(seat: int, step: int) -> int:
	return ((seat - step) % 4 + 4) % 4

## 手上还有牌的人数
func _active_count() -> int:
	var n := 0
	for p in 4:
		if not hands[p].is_empty():
			n += 1
	return n

## 逆时针第一个满足 pred 的、还有牌的人
func _first_nonempty_where(from: int, pred: Callable) -> int:
	for k in 4:
		var p := _ccw(from, k)
		if not hands[p].is_empty() and pred.call(p):
			return p
	return -1

func _draw_order(kind: String) -> Array:
	var first: int = defender if kind == "fanpian" else attacker
	var order: Array = []
	if first >= 0:
		order.append(first)
	for item in plays:
		if not order.has(item.player):
			order.append(item.player)
	var start: int = first if first >= 0 else 0
	for k in 4:
		var p := _ccw(start, k)
		if not order.has(p):
			order.append(p)
	return order

## 摸牌：让所有人的手牌数尽量持平。
## 每次把牌堆顶的一张发给「当前手牌最少」的人（并列时按 order 里的先后）。
## 例：两人各缺 2 张、牌堆只剩 2 张 → 一人 1 张；一人缺 4 张一人缺 2 张、牌堆剩 2 张 → 两张都给缺 4 张的人。
func _draw_phase(order: Array) -> void:
	last_draws = []
	var pool: Array = []
	for p in order:
		if p < 0 or pool.has(p):
			continue
		if HAND_SIZE - hands[p].size() > 0:
			pool.append(p)
	var counts := {}
	while not draw_pile.is_empty():
		var target := -1
		var fewest := 999999
		for p in pool:
			if HAND_SIZE - hands[p].size() <= 0:
				continue
			if hands[p].size() < fewest:
				fewest = hands[p].size()
				target = p
		if target < 0:
			break
		hands[target].append(draw_pile.pop_back())
		counts[target] = int(counts.get(target, 0)) + 1
	for p in pool:
		var n: int = int(counts.get(p, 0))
		if n <= 0:
			continue
		last_draws.append({"seat": p, "count": n})
		log_line.emit("%s 摸 %d 张" % [SEAT_NAMES[p], n])

# ------------------------------------------------------------------ 牌力

## 单张比较：万能花色压任意普通花色（不看点数）；万能之间比点数；普通牌同花色比点数
func beats(card: Dictionary, target: Dictionary) -> bool:
	if target.suit == trump_suit:
		return card.suit == trump_suit and card.rank > target.rank
	if card.suit == trump_suit:
		return true
	if card.suit == target.suit:
		return card.rank > target.rank
	return false

func team_cards_played() -> int:
	var team: int = TEAM_OF[attacker]
	var count := 0
	for item in plays:
		if TEAM_OF[item.player] == team:
			count += item.cards.size()
	return count

## 找到下一个「有牌的对手」当防守方：跳过空手的人，也跳过自己的队友
## （有人出完后如果不跳过队友，会出现「攻击自己的队友」这种错误对局）
func _next_opponent_after(seat: int) -> int:
	var team: int = TEAM_OF[seat]
	for k in range(1, 4):
		var p := _ccw(seat, k)
		if TEAM_OF[p] == team:
			continue
		if not hands[p].is_empty():
			return p
	return -1

func _first_nonempty_from(seat: int) -> int:
	for k in 4:
		var p := _ccw(seat, k)
		if not hands[p].is_empty():
			return p
	return -1

## 手牌整理：万能牌放最左边，其余按花色分组（黑桃→红桃→方块→梅花），花色内点数从大到小
func _sort_hand(p: int) -> void:
	hands[p].sort_custom(func(a, b):
		var a_key: int = 0 if a.suit == trump_suit else 1 + int(a.suit)
		var b_key: int = 0 if b.suit == trump_suit else 1 + int(b.suit)
		if a_key != b_key:
			return a_key < b_key
		return int(a.rank) > int(b.rank)
	)

# ------------------------------------------------------------------ 文本

func rank_text(rank: int) -> String:
	match rank:
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
	return str(rank)

func card_text(card: Dictionary) -> String:
	if card.is_empty():
		return "无"
	return "%s%s" % [SUIT_NAMES[card.suit], rank_text(card.rank)]

func cards_text(cards: Array) -> String:
	if cards.is_empty():
		return "无"
	if cards.size() == 1:
		return card_text(cards[0])
	# 同点数：显示成 "2×8"；不同点数（防守时逐张压）就逐张列出来
	var same_rank := true
	var same_suit := true
	for card in cards:
		if card.rank != cards[0].rank:
			same_rank = false
		if card.suit != cards[0].suit:
			same_suit = false
	if same_rank and same_suit:
		return "%d×%s%s" % [cards.size(), SUIT_NAMES[cards[0].suit], rank_text(cards[0].rank)]
	if same_rank:
		return "%d×%s" % [cards.size(), rank_text(cards[0].rank)]
	var parts: Array[String] = []
	for card in cards:
		parts.append(card_text(card))
	return " ".join(PackedStringArray(parts))

func seat_name(p: int) -> String:
	return SEAT_NAMES[p] if p >= 0 and p < 4 else "—"

func total_cards() -> int:
	var n := draw_pile.size() + discard.size()
	for p in 4:
		n += hands[p].size()
	for item in plays:
		n += item.cards.size()
	return n
