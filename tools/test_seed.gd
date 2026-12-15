extends SceneTree
## 种子回归：相同种子 → 完全相同的局；种子 0 → 随机生成不同种子。
##   godot --headless --path . --script res://tools/test_seed.gd

const Duel := preload("res://scripts/duel_mode.gd")

func _sig(s) -> String:
	# 只看「局刚开始」的可复现内容：种子 / 事件 / 万能花色 / 先攻 / 双方 15 张候选 / 对手选牌
	var ids_a: Array = []
	for c in s.drafts[0]:
		ids_a.append(int(c.id))
	var ids_b: Array = []
	for c in s.drafts[1]:
		ids_b.append(int(c.id))
	var hand_b: Array = []
	for c in s.hands[1]:
		hand_b.append(int(c.id))
	return "%d|%d|%d|%d|%d|%s|%s|%s" % [
		int(s.seed_value), int(s.event), int(s.banned), int(s.trump), int(s.attacker),
		str(ids_a), str(ids_b), str(hand_b)]

func _initialize() -> void:
	var a = Duel.create(1234)
	var b = Duel.create(1234)
	var sa := _sig(a)
	var sb := _sig(b)
	print("同种子 1234：%s" % ("一致" if sa == sb else "不一致"))
	# 同样的选牌 + 同样的效果选择 → 报价也一致
	var ids: Array = []
	for c in a.drafts[0].slice(0, 6):
		ids.append(c.id)
	Duel.pick_draft(a, ids)
	Duel.pick_draft(b, ids)
	print("同种子 → 同报价：%s（%s）" % [
		"一致" if str(a.offers) == str(b.offers) else "不一致", str(a.offers)])
	var c = Duel.create(9999)
	print("1234 vs 9999：%s" % ("不同（正常）" if sa != _sig(c) else "相同（异常）"))

	# 随机种子：seed_value = 0 让内核自己随机
	var r1 = Duel.create(0)
	var r2 = Duel.create(0)
	print("随机种子：%d / %d → %s" % [
		int(r1.seed_value), int(r2.seed_value),
		"不同（正常）" if int(r1.seed_value) != int(r2.seed_value) else "相同（异常）"])
	# 同一个随机出来的种子还能复现
	var r3 = Duel.create(int(r1.seed_value))
	print("随机种子复现：%s" % ("一致" if _sig(r1) == _sig(r3) else "不一致"))
	quit(0)
