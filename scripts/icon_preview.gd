@tool
extends Control
## 图标预览：把 27 个效果图标排成 9x3 网格，用于验收画风一致性。
## 运行：打开 res://scenes/icon_preview.tscn 直接预览。

const Icon := preload("res://scripts/duel_icon.gd")
const Fx := preload("res://scripts/duel_effects.gd")
const Surgery := preload("res://scripts/duel_surgery.gd")

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#0f0d1a")
	bg.position = Vector2.ZERO
	bg.size = Vector2(1920, 1080)
	add_child(bg)

	var ids: Array = []
	for e in Fx.EFFECTS:
		ids.append({"id": String(e.id), "name": String(e.name)})
	for e in Surgery.SURGERY:
		ids.append({"id": String(e.id), "name": String(e.name)})

	for i in ids.size():
		var col: int = i % 9
		var row: int = int(i / 9)
		var pos := Vector2(80 + col * 200, 90 + row * 300)
		var ic = Icon.new()
		ic.icon_id = String(ids[i].id)
		ic.position = pos
		ic.size = Vector2(128, 128)
		add_child(ic)
		var lbl := Label.new()
		lbl.text = "%s（%s）" % [String(ids[i].name), String(ids[i].id)]
		lbl.position = pos + Vector2(0, 136)
		lbl.add_theme_color_override("font_color", Color("#f2f6ff"))
		lbl.add_theme_font_size_override("font_size", 18)
		add_child(lbl)
