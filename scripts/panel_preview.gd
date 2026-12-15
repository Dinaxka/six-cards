extends Control
## 二选一面板预览：模拟「每局开头」的样子。

const EffectPanel := preload("res://scripts/duel_effect_panel.gd")

func _ready() -> void:
	size = Vector2(1920, 1080)
	var bg := ColorRect.new()
	bg.color = Color("#0f0d1a")
	bg.size = Vector2(1920, 1080)
	add_child(bg)

	var p = EffectPanel.new()
	p.size = Vector2(1920, 1080)
	add_child(p)
	p.open(["pressure", "dye"])
