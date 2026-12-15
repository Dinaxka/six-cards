@tool
extends Control
## 天平长条预览：三种典型状态并排，验收画风。

const Scale := preload("res://scripts/duel_scale.gd")

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#0f0d1a")
	bg.size = Vector2(1920, 1080)
	add_child(bg)

	var cases := [
		[0, 6, 0, 13, true, 1, "开局：两边都在 0"],
		[4, 6, 7, 13, true, 5, "领先：指针 +4，生命 +7"],
		[-5, 6, -9, 13, true, 9, "危急：指针 −5，生命 −9"],
		[3, 8, 12, 15, true, 12, "后期：上限长到 ±8 / ±15"],
		[0, 6, 4, 13, false, 3, "局间：局内轨隐藏"],
	]
	for i in cases.size():
		var c: Array = cases[i]
		var s = Scale.new()
		s.position = Vector2(120 + i * 220, 110)
		s.size = Vector2(88, 720)
		s.set_state(int(c[0]), int(c[1]), int(c[2]), int(c[3]), bool(c[4]), int(c[5]))
		add_child(s)
		var lbl := Label.new()
		lbl.text = String(c[6])
		lbl.position = Vector2(60 + i * 220, 60)
		lbl.add_theme_color_override("font_color", Color("#f2f6ff"))
		lbl.add_theme_font_size_override("font_size", 20)
		add_child(lbl)
