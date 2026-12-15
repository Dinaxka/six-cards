extends SceneTree
## 天平内核无头回归：局数 / 胜率 / 种子确定性 / 效果生效
##   godot --headless --path E:/godot/six_cards --script res://tools/test_duel.gd 300

const Duel := preload("res://scripts/duel_mode.gd")
const Fx := preload("res://scripts/duel_effects.gd")

func _initialize() -> void:
	var n := 300
	var e1 := OS.get_environment("DUEL_N")
	if e1 != "":
		n = int(e1)
	var e2 := OS.get_environment("DUEL_DECK")
	if e2 != "":
		pass
	var e3 := OS.get_environment("DUEL_AICAP")
	if e3 != "":
		pass
	var wins := 0
	var games := 0
	var rounds := 0
	var maxg := 0
	var life_sum := 0
	for i in n:
		var r: Dictionary = Duel.auto_run(i + 1)
		games += int(r.games)
		rounds += int(r.rounds)
		life_sum += int(r.life)
		maxg = maxi(maxg, int(r.games))
		if bool(r.win):
			wins += 1

	print("=== 内核回归 · %d 个 run ===" % n)
	print("胜 %d (%.1f%%) ｜ 负 %d (%.1f%%)" % [
		wins, 100.0 * float(wins) / float(n),
		n - wins, 100.0 * float(n - wins) / float(n)])
	print("平均 %.1f 局 ｜ %.1f 轮 ｜ 每局 %.1f 轮 ｜ 最长 %d 局" % [
		float(games) / float(n), float(rounds) / float(n),
		float(rounds) / maxf(float(games), 1.0), maxg])

	# 种子确定性
	var a: Dictionary = Duel.auto_run(1234)
	var b: Dictionary = Duel.auto_run(1234)
	print("种子 1234 两次：%s ｜ %s" % [str(a), str(b)])
	print("确定性：%s" % ("通过" if a == b else "失败"))

	var c: Dictionary = Duel.auto_run(9999)
	print("种子 1234 vs 9999：%s" % ("不同（正常）" if a != c else "相同（异常）"))

	# 效果落地检查：每个 run 拿到的效果数
	var s := Duel.create(55)
	var guard := 0
	while s.phase != "over" and guard < 80000:
		guard += 1
		if not Duel.auto_step(s):
			break
	print("样本 run：%d 局 ｜ %d 轮 ｜ 生命 %d ｜ 效果 %s" % [
		s.games, s.total_rounds, s.life, str(s.owned)])
	quit(0)
