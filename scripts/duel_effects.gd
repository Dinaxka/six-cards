extends RefCounted
## 「天平」决斗 —— 效果（祝福）数据表
##
## 设计铁律：
##  1) 效果只能作用在三个轴：pointer（局内指针）/ life（生命结算）/ cards（牌权）
##  2) "额外 +1" 类可叠加；"倍率" 类独立归组，只能与加法相乘
##  3) 同类互斥：同一 exclude 组中只允许一个存在
##
## hook 字段给规则内核读取，内核按 hook 名分派：
##  cover_cycle / cover_cards / pointer_cap / enemy_take / cover_when_behind / first_cover
##  cover_streak / take_first_cap / take_grace_rounds / supplement_bonus / enemy_take_big
##  high_pointer_mult / end_mult / life_cap / neg_damp / end_bonus_pos / end_draw / manual
##  tax_threshold / overweight_cover / draw_bonus / first_attacker

const AXIS_POINTER := "pointer"
const AXIS_LIFE := "life"
const AXIS_CARDS := "cards"

const RARITY_WEIGHT := {"common": 10, "rare": 6, "epic": 3}

const EFFECTS := [
	# ---------------------------------------------------------------- 指针轴（15）
	{"id": "pressure", "name": "压制", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "cover_cycle", "arg": 2, "val": 1, "limit": 3, "stack": 2, "exclude": "",
		"desc": "每压住 2 次，指针 +1（每局最多 +3）"},
	{"id": "thrust", "name": "突刺", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "cover_cards", "arg": 2, "val": 1, "stack": 2, "exclude": "",
		"desc": "用 2 张以上压住时，指针额外 +1"},
	{"id": "scale_smith", "name": "天平匠", "axis": AXIS_POINTER, "rarity": "rare",
		"hook": "pointer_cap", "val": 2, "stack": 1, "exclude": "cap",
		"desc": "指针上限 6 → 8"},
	{"id": "counter", "name": "反制", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "enemy_take", "val": 1, "stack": 2, "exclude": "",
		"desc": "对手压不住时，指针额外 +1"},
	{"id": "backflow", "name": "逆流", "axis": AXIS_POINTER, "rarity": "rare",
		"hook": "cover_when_behind", "val": 1, "stack": 2, "exclude": "",
		"desc": "指针为负时，压住额外 +1"},
	{"id": "firstblood", "name": "首功", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "first_cover", "val": 2, "stack": 1, "exclude": "",
		"desc": "每局第一次压住，指针 +2"},
	{"id": "buildup", "name": "蓄势", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "cover_streak", "arg": 3, "val": 2, "limit": 1, "stack": 1, "exclude": "",
		"desc": "连续压住 3 次，指针 +2（每局一次）"},
	{"id": "ironwall", "name": "铁壁", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "take_first_cap", "val": 1, "stack": 1, "exclude": "take",
		"desc": "每局首次压不住，只 −1（不计牌数）"},
	{"id": "bedrock", "name": "磐石", "axis": AXIS_POINTER, "rarity": "rare",
		"hook": "take_grace_rounds", "arg": 3, "stack": 1, "exclude": "take",
		"desc": "每局前 3 轮，压不住不扣指针"},
	{"id": "chain_react", "name": "连锁", "axis": AXIS_POINTER, "rarity": "rare",
		"hook": "supplement_bonus", "val": 1, "stack": 2, "exclude": "",
		"desc": "补牌链每多出 1 张，指针 +1"},
	{"id": "awe", "name": "威压", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "enemy_take_big", "arg": 3, "val": 1, "stack": 2, "exclude": "",
		"desc": "你出牌大于等于 3 张时，对手压不住的伤害 +1"},
	{"id": "endgame", "name": "终局", "axis": AXIS_POINTER, "rarity": "epic",
		"hook": "high_pointer_mult", "arg": 4, "val": 1.5, "stack": 1, "exclude": "mult",
		"desc": "指针大于等于+4 时，所有正收益 ×1.5"},
	{"id": "reprieve", "name": "缓刑", "axis": AXIS_POINTER, "rarity": "rare",
		"hook": "neg_damp", "val": 0.5, "stack": 1, "exclude": "take",
		"desc": "指针为负时，损失减半"},
	{"id": "ember", "name": "余烬", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "end_bonus_pos", "val": 1, "stack": 2, "exclude": "",
		"desc": "结算为正时，每次得分额外 +1"},
	{"id": "twin", "name": "双生", "axis": AXIS_POINTER, "rarity": "common",
		"hook": "end_draw", "val": 1, "stack": 2, "exclude": "",
		"desc": "当局结算为正时，下一局多抽 1 张"},
	# ---------------------------------------------------------------- 生命轴（3）
	{"id": "monument", "name": "丰碑", "axis": AXIS_LIFE, "rarity": "rare",
		"hook": "end_mult", "val": 1.25, "stack": 2, "exclude": "",
		"desc": "局末生命结算 ×1.25"},
	{"id": "earth", "name": "厚土", "axis": AXIS_LIFE, "rarity": "common",
		"hook": "life_cap", "val": 5, "stack": 2, "exclude": "",
		"desc": "生命上限 +5"},
	{"id": "sacrifice", "name": "献祭", "axis": AXIS_LIFE, "rarity": "rare",
		"hook": "manual", "val": 0, "stack": 1, "exclude": "cap",
		"desc": "主动 −2 生命，换本局指针上限 +2"},
	# ---------------------------------------------------------------- 牌权轴（6）
	{"id": "light", "name": "轻装", "axis": AXIS_CARDS, "rarity": "common",
		"hook": "tax_threshold", "val": 8, "stack": 1, "exclude": "tax",
		"desc": "超重税门槛从 6 变为 8"},
	{"id": "heavy", "name": "重装", "axis": AXIS_CARDS, "rarity": "rare",
		"hook": "overweight_cover", "arg": 2, "val": 1, "stack": 2, "exclude": "",
		"desc": "手牌每超过上限 2 张牌，压住时额外 +1"},
	{"id": "supply", "name": "补给", "axis": AXIS_CARDS, "rarity": "common",
		"hook": "draw_bonus", "val": 1, "stack": 2, "exclude": "",
		"desc": "每局开始多抽 1 张"},
	{"id": "recycle", "name": "回收", "axis": AXIS_CARDS, "rarity": "common",
		"hook": "manual", "val": 1, "stack": 2, "exclude": "",
		"desc": "选择一张已经被弃掉的牌加入手牌中"},
	{"id": "ace", "name": "王牌", "axis": AXIS_CARDS, "rarity": "rare",
		"hook": "manual", "val": 0, "stack": 2, "exclude": "",
		"desc": "可把 1 张手牌变成万能花色（点击图标使用）"},
	{"id": "initiative", "name": "先手", "axis": AXIS_CARDS, "rarity": "common",
		"hook": "first_attacker", "val": 1, "stack": 1, "exclude": "first",
		"desc": "每局必定先攻"},
]

const AXIS_NAMES := {AXIS_POINTER: "指针", AXIS_LIFE: "生命", AXIS_CARDS: "牌权"}

# ------------------------------------------------------------------ 查询

static func by_id(id: String) -> Dictionary:
	for e in EFFECTS:
		if e.id == id:
			return e
	return {}

static func axis_of(id: String) -> String:
	return by_id(id).get("axis", "")

static func weight_of(id: String) -> int:
	var e := by_id(id)
	if e.is_empty():
		return 0
	return int(RARITY_WEIGHT.get(e.rarity, 10))

static func count_owned(owned: Array, id: String) -> int:
	var n := 0
	for x in owned:
		if x == id:
			n += 1
	return n

## 已拥有的某个 exclude 组（非空）是否已满
static func excluded(owned: Array, e: Dictionary) -> bool:
	var group: String = e.get("exclude", "")
	if group == "":
		return false
	for id in owned:
		var o := by_id(String(id))
		if not o.is_empty() and o.get("exclude", "") == group:
			return true
	return false

## 是否还能再拿（叠加上限）
static func available(owned: Array, e: Dictionary) -> bool:
	if excluded(owned, e):
		return false
	return count_owned(owned, e.id) < int(e.get("stack", 1))

# ------------------------------------------------------------------ 抽取

## 按权重抽 n 个不重复的候选；已拥有的互斥/叠满的会被排除
static func roll_offers(owned: Array, n: int, rng: RandomNumberGenerator, two_sided := false) -> Array:
	var pool: Array = []
	for e in EFFECTS:
		if two_sided and e.axis == AXIS_LIFE:
			continue
		if available(owned, e):
			pool.append(e)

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

## 把已拥有的 id 列表里的效果按 hook 汇总给内核用
static func hooks(owned: Array) -> Dictionary:
	var out := {}
	for id in owned:
		var e := by_id(String(id))
		if e.is_empty():
			continue
		var h: String = e.get("hook", "")
		if h == "":
			continue
		if not out.has(h):
			out[h] = []
		out[h].append(e)
	return out
