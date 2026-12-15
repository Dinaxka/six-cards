extends SceneTree
## 效果表自检：抽取分布 / 互斥 / 叠加上限 / 种子确定性
##   godot --headless --path E:/godot/six_cards --script res://tools/test_effects.gd

const Fx := preload("res://scripts/duel_effects.gd")

func _initialize() -> void:
	print("效果总数 %d" % Fx.EFFECTS.size())
	var by_axis := {}
	for e in Fx.EFFECTS:
		by_axis[e.axis] = int(by_axis.get(e.axis, 0)) + 1
	print("按轴：%s" % str(by_axis))

	# 1) 种子确定性
	var r1: Array = Fx.roll_offers([], 3, _rng(42))
	var r2: Array = Fx.roll_offers([], 3, _rng(42))
	print("种子 42 两次抽取：%s / %s → %s" % [str(r1), str(r2), "一致" if r1 == r2 else "不一致"])

	# 2) 互斥：拥有轻装后，tax 组不会再出
	var pool_ok := true
	for i in 50:
		var offer: Array = Fx.roll_offers(["light"], 3, _rng(i))
		if offer.has("light"):
			pool_ok = false
	print("已有轻装时不再抽到轻装：%s" % ("通过" if pool_ok else "失败"))

	# 3) 叠加上限：已有 2 个压制（stack=2）后不能再抽
	var stack_ok := true
	for i in 50:
		var offer: Array = Fx.roll_offers(["pressure", "pressure"], 3, _rng(i))
		if offer.has("pressure"):
			stack_ok = false
	print("压制叠满 2 层后不再出现：%s" % ("通过" if stack_ok else "失败"))

	# 4) 1000 次抽取的轴分布（验证 7:3 倾向）
	var hits := {"pointer": 0, "life": 0, "cards": 0}
	var per_id := {}
	for i in 1000:
		for id in Fx.roll_offers([], 3, _rng(1000 + i)):
			hits[Fx.axis_of(id)] += 1
			per_id[id] = int(per_id.get(id, 0)) + 1
	print("1000 次三选一的轴分布：%s" % str(hits))
	var top: Array = []
	for id in per_id:
		top.append([per_id[id], id])
	top.sort_custom(func(a, b): return a[0] > b[0])
	var line := "出现最多："
	for i in mini(6, top.size()):
		line += "%s×%d  " % [top[i][1], top[i][0]]
	print(line)
	quit(0)

func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r
