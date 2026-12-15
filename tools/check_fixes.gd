extends SceneTree
## 验证三处修复：改造不被自动吃、牌库带 base_*、种子重开不重载场景。

const Duel := preload("res://scripts/duel_mode.gd")

func _initialize() -> void:
	var s = Duel.create(1234)
	# 1) 玩家存一张改造，begin_play 后应仍在
	Duel._grant(s, 0, "dye")
	var before_begin: int = s.surgery.size()
	Duel._begin_play(s)
	var after_begin: int = s.surgery.size()
	print("改造存留：grant=%d → begin_play=%d" % [before_begin, after_begin])
	# 2) 无头自动仍会使用
	Duel._auto_use_surgery(s)
	print("auto_use 后 surgery=%d（应为 0）" % s.surgery.size())
	# 3) 标准牌库带 base_suit/base_rank
	var d: Array = Duel._standard_deck(0)
	var first: Dictionary = d[0]
	print("牌库 %d 张，首张 base_suit=%s base_rank=%s" % [
		d.size(), str(first.get("base_suit", "缺失")), str(first.get("base_rank", "缺失"))])
	# 4) 改造后对比仍能识别
	var c: Dictionary = s.drafts[0][0]
	var before_rank: int = int(c.rank)
	c.rank = before_rank + 1
	print("改造对比：base_rank=%d / rank=%d" % [int(c.get("base_rank", -1)), int(c.rank)])
	quit(0)
