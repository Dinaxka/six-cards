extends Control
## 出牌倒计时条（像素风）：progress 1.0 = 满时间，0.0 = 到点

var progress := 1.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

var warning := false:
	set(value):
		warning = value
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1b1826"))
	var inner := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	draw_rect(inner, Color("#2a2440"))
	if progress > 0.0:
		var color := Color("#ff5a5a") if warning else Color("#6ee7a8")
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * progress, inner.size.y)), color)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#3b3560"), false, 2.0)
