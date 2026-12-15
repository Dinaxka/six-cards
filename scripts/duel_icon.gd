@tool
extends Control
## 效果图标：32x32 逻辑像素程序化绘制（不依赖任何 PNG），风格与 assets/icons/solo 同一套调色板。
## 用法：
##   var ic := preload("res://scripts/duel_icon.gd").new()
##   ic.icon_id = "pressure"
##   ic.custom_minimum_size = Vector2(128, 128)

const Fx := preload("res://scripts/duel_effects.gd")
const Surgery := preload("res://scripts/duel_surgery.gd")

const P_BG := Color("#221d3a")
const P_BG_LIGHT := Color("#2b2549")
const P_BG_DARK := Color("#191630")
const P_EDGE := Color("#4a4270")
const P_GOLD := Color("#f2c14e")
const P_GOLD_D := Color("#b0842a")
const P_WHITE := Color("#f2f6ff")
const P_WHITE_D := Color("#bec4d6")
const P_BLUE := Color("#7fb6ff")
const P_BLUE_D := Color("#3a609e")
const P_RED := Color("#ff8f7f")
const P_RED_D := Color("#b04a3e")
const P_GREEN := Color("#8fe6b0")
const P_GREEN_D := Color("#3c8c60")
const P_PURPLE := Color("#b58cff")
const P_PURPLE_D := Color("#6c4ea8")
const P_GRAY := Color("#9aa0b5")
const P_GRAY_D := Color("#60657a")
const P_BROWN := Color("#c98a4b")
const P_BROWN_D := Color("#8c5a2c")
const P_DARK := Color("#181528")

const PAL := {
	"gold": P_GOLD, "gold_d": P_GOLD_D, "white": P_WHITE, "white_d": P_WHITE_D,
	"blue": P_BLUE, "blue_d": P_BLUE_D, "red": P_RED, "red_d": P_RED_D,
	"green": P_GREEN, "green_d": P_GREEN_D, "purple": P_PURPLE, "purple_d": P_PURPLE_D,
	"gray": P_GRAY, "gray_d": P_GRAY_D, "brown": P_BROWN, "brown_d": P_BROWN_D,
	"dark": P_DARK,
}

## 操作：["r",x,y,w,h,color] 矩形
##       ["d",cx,cy,rad,color] 圆
##       ["o",cx,cy,rad,thickness,color] 圆环
##       ["t",cx,cy,w,h,color,up] 垂直三角（up=true 顶点在上）
##       ["q",x,y,w,h,color] 向右的三角（顶点在右）
##       ["p",x,y,w,h,color] 向左的三角（顶点在左）
##       ["l",x1,y1,x2,y2,color,width?] 线
const SPECS := {
	# ---------------- 指针轴 ----------------
	"pressure": [["r", 14, 3, 4, 9, "gold"],
		["t", 16, 11, 14, 10, "gold", false],
		["r", 5, 22, 22, 3, "gold_d"],
		["r", 7, 18, 3, 4, "blue"], ["r", 22, 18, 3, 4, "blue"]],
	"thrust": [["r", 3, 12, 14, 4, "blue"], ["q", 17, 6, 12, 16, "blue"],
		["r", 3, 9, 3, 10, "blue_d"], ["r", 7, 10, 2, 8, "blue_d"]],
	"scale_smith": [["r", 15, 4, 2, 19, "gold"], ["r", 4, 7, 24, 2, "gold"],
		["r", 8, 24, 16, 2, "gold_d"],
		["l", 6, 9, 6, 12, "gold_d"], ["l", 26, 9, 26, 12, "gold_d"],
		["t", 6, 12, 9, 5, "blue", false], ["t", 26, 12, 9, 5, "red", false],
		["d", 16, 3, 2, "gold"]],
	"counter": [["r", 3, 8, 12, 3, "blue"], ["q", 15, 3, 9, 13, "blue"],
		["r", 16, 19, 12, 3, "red"], ["p", 8, 14, 9, 13, "red"]],
	"backflow": [["r", 10, 7, 14, 3, "blue"], ["p", 3, 2, 9, 13, "blue"],
		["r", 8, 19, 14, 3, "red"], ["q", 20, 14, 9, 13, "red"]],
	"firstblood": [["r", 11, 2, 3, 6, "red"], ["r", 18, 2, 3, 6, "red"],
		["d", 16, 14, 9, "gold"], ["d", 16, 14, 6, "gold_d"],
		["r", 15, 10, 2, 8, "gold"], ["r", 13, 12, 3, 2, "gold"]],
	"buildup": [["r", 5, 18, 6, 6, "green_d"], ["r", 13, 13, 6, 11, "green"],
		["r", 21, 7, 6, 17, "gold"], ["r", 4, 24, 24, 2, "gold_d"]],
	"ironwall": [["r", 4, 5, 6, 4, "gray"], ["r", 13, 5, 6, 4, "gray"],
		["r", 22, 5, 6, 4, "gray"], ["r", 4, 10, 24, 4, "gray_d"],
		["r", 4, 15, 11, 4, "gray"], ["r", 17, 15, 11, 4, "gray"],
		["r", 4, 20, 24, 4, "gray_d"],
		["r", 4, 25, 11, 2, "gray"], ["r", 17, 25, 11, 2, "gray"]],
	"bedrock": [["t", 16, 4, 24, 18, "gray_d", true], ["t", 16, 11, 14, 11, "gray", true],
		["r", 4, 23, 24, 2, "gray_d"], ["r", 12, 18, 8, 2, "dark"]],
	"chain_react": [["o", 11, 15, 7, 3, "gold"], ["o", 21, 15, 7, 3, "gold_d"],
		["r", 15, 3, 2, 3, "white"], ["r", 15, 25, 2, 1, "white"]],
	"awe": [["r", 6, 18, 20, 5, "gold"], ["r", 6, 9, 4, 10, "gold"],
		["r", 14, 6, 4, 13, "gold"], ["r", 22, 9, 4, 10, "gold"],
		["r", 6, 23, 20, 2, "gold_d"],
		["d", 8, 8, 2, "blue"], ["d", 16, 5, 2, "blue"], ["d", 24, 8, 2, "blue"]],
	"endgame": [["r", 14, 4, 3, 21, "gold"], ["q", 17, 5, 11, 11, "gold"],
		["r", 8, 23, 16, 3, "gold_d"]],
	# ---------------- 生命轴 ----------------
	"monument": [["t", 16, 3, 10, 6, "gold", true], ["r", 12, 8, 8, 14, "gold"],
		["r", 14, 8, 4, 14, "gold_d"], ["r", 8, 22, 16, 3, "gold"],
		["r", 5, 25, 22, 2, "gold_d"]],
	"earth": [["r", 4, 19, 24, 4, "brown"], ["r", 6, 23, 20, 3, "brown_d"],
		["r", 15, 8, 2, 12, "green_d"], ["d", 11, 10, 4, "green"],
		["d", 20, 11, 4, "green"], ["r", 10, 13, 4, 2, "green_d"],
		["r", 19, 14, 4, 2, "green_d"]],
	"reprieve": [["r", 7, 4, 18, 3, "gold"], ["r", 7, 23, 18, 3, "gold"],
		["r", 8, 7, 2, 16, "gold_d"], ["r", 22, 7, 2, 16, "gold_d"],
		["t", 16, 7, 14, 10, "blue", false], ["t", 16, 12, 14, 11, "blue", true],
		["r", 14, 21, 4, 3, "blue"]],
	"ember": [["t", 16, 3, 12, 12, "red", true], ["d", 16, 17, 8, "red"],
		["d", 16, 18, 5, "gold"], ["r", 11, 24, 10, 2, "red_d"],
		["r", 24, 5, 2, 3, "gold"], ["r", 5, 10, 2, 2, "gold"]],
	"twin": [["o", 12, 14, 7, 3, "blue"], ["o", 20, 14, 7, 3, "gold"]],
	"sacrifice": [["d", 11, 11, 4, "red"], ["d", 19, 11, 4, "red"],
		["t", 15, 13, 12, 12, "red", false],
		["r", 15, 3, 2, 6, "gold"], ["d", 16, 3, 2, "gold"]],
	# ---------------- 牌权轴 ----------------
	"light": [["l", 8, 23, 23, 8, "white"], ["l", 11, 18, 17, 20, "white_d"],
		["l", 14, 15, 21, 17, "white_d"], ["l", 18, 11, 22, 12, "white"]],
	"heavy": [["r", 5, 8, 22, 5, "gray"], ["r", 8, 13, 16, 5, "gray_d"],
		["r", 4, 18, 24, 4, "gray"], ["r", 10, 22, 12, 3, "gray_d"]],
	"supply": [["r", 5, 8, 22, 16, "brown"], ["r", 5, 13, 22, 3, "brown_d"],
		["r", 15, 8, 2, 16, "brown_d"], ["r", 15, 2, 2, 6, "gold"],
		["r", 12, 4, 8, 2, "gold"]],
	"recycle": [["o", 16, 14, 9, 3, "green_d"], ["q", 21, 3, 8, 8, "green"],
		["p", 3, 17, 9, 8, "green"]],
	"ace": [["r", 8, 3, 16, 24, "white_d"], ["r", 9, 4, 14, 22, "white"],
		["t", 16, 8, 8, 5, "gold", true], ["t", 16, 13, 8, 5, "gold", false]],
	"initiative": [["r", 3, 13, 16, 4, "gold"], ["q", 18, 7, 10, 16, "gold"],
		["r", 4, 8, 8, 2, "gold_d"], ["r", 4, 20, 8, 2, "gold_d"]],
	# ---------------- 改造 ----------------
	"dye": [["t", 16, 4, 10, 11, "purple", true], ["d", 16, 18, 8, "purple"],
		["d", 13, 16, 2, "white"]],
	"edge": [["t", 16, 2, 10, 6, "white", true], ["r", 14, 6, 4, 14, "white"],
		["r", 7, 18, 18, 3, "gold"], ["r", 14, 21, 4, 5, "brown"]],
	"prune": [["r", 8, 3, 16, 24, "white_d"], ["r", 9, 4, 14, 22, "white"],
		["l", 11, 8, 21, 22, "red", 2], ["l", 21, 8, 11, 22, "red", 2]],
}

var icon_id := ""

func set_icon(id: String) -> void:
	icon_id = id
	queue_redraw()

func _axis_color(id: String) -> Color:
	var e: Dictionary = Fx.by_id(id)
	if not e.is_empty():
		match String(e.get("axis", "")):
			Fx.AXIS_POINTER:
				return P_GOLD
			Fx.AXIS_LIFE:
				return P_RED
			Fx.AXIS_CARDS:
				return P_BLUE
	if not Surgery.by_id(id).is_empty():
		return P_PURPLE
	return P_GRAY

func _draw() -> void:
	var k: float = minf(size.x, size.y) / 32.0
	if k <= 0.0:
		return
	# 底：深紫 + 上方泛光 + 下方压暗
	draw_rect(Rect2(Vector2.ZERO, size), P_BG)
	draw_rect(Rect2(2 * k, 2 * k, size.x - 4 * k, 12 * k), P_BG_LIGHT)
	draw_rect(Rect2(2 * k, size.y - 10 * k, size.x - 4 * k, 8 * k), P_BG_DARK)
	# 外边框（2 像素）
	draw_rect(Rect2(Vector2.ZERO, size), P_EDGE, false, maxf(2.0, k * 2.0))
	# 顶部高光
	draw_rect(Rect2(3 * k, 3 * k, size.x - 6 * k, k), Color(1, 1, 1, 0.08))
	# 底部类色条（指针金 / 生命红 / 牌权蓝 / 改造紫）
	draw_rect(Rect2(4 * k, size.y - 6 * k, size.x - 8 * k, 3 * k), _axis_color(icon_id))
	draw_rect(Rect2(4 * k, size.y - 3 * k, size.x - 8 * k, k), Color(0, 0, 0, 0.35))
	# 切角 → 像素圆角
	var notch := P_BG_DARK
	draw_rect(Rect2(0, 0, k * 2, k * 2), notch)
	draw_rect(Rect2(size.x - k * 2, 0, k * 2, k * 2), notch)
	draw_rect(Rect2(0, size.y - k * 2, k * 2, k * 2), notch)
	draw_rect(Rect2(size.x - k * 2, size.y - k * 2, k * 2, k * 2), notch)
	var ops: Array = SPECS.get(icon_id, [])
	for op in ops:
		_swar(String(op[0]), op, k)

func _swar(kind: String, op: Array, k: float) -> void:
	match kind:
		"r":
			draw_rect(Rect2(op[1] * k, op[2] * k, op[3] * k, op[4] * k), _c(op[5]))
		"d":
			draw_circle(Vector2(op[1] * k, op[2] * k), op[3] * k, _c(op[4]))
		"o":
			draw_circle(Vector2(op[1] * k, op[2] * k), op[3] * k, _c(op[5]))
			draw_circle(Vector2(op[1] * k, op[2] * k), maxf(0.0, op[3] - op[4]) * k, P_BG)
		"t":
			var cx: float = op[1]
			var cy: int = op[2]
			var w: int = op[3]
			var h: int = op[4]
			var up: bool = op[6]
			for j in h:
				var t: float = float(j) / float(maxi(h - 1, 1))
				var half: int = int(round(float(w) / 2.0 * (t if up else (1.0 - t))))
				draw_rect(Rect2((cx - half) * k, (cy + j) * k, (half * 2 + 1) * k, k), _c(op[5]))
		"q":
			var qx: float = op[1]
			var qy: float = op[2]
			var qw: int = int(op[3])
			var qh: float = op[4]
			for i in qw:
				var t2: float = float(i) / float(maxi(qw - 1, 1))
				var half2: int = int(round(qh * 0.5 * (1.0 - t2)))
				draw_rect(Rect2((qx + i) * k, (qy + qh * 0.5 - half2) * k, k, (half2 * 2 + 1) * k), _c(op[5]))
		"p":
			var px: float = op[1]
			var py: float = op[2]
			var pw: int = int(op[3])
			var ph: float = op[4]
			for i in pw:
				var t3: float = float(i) / float(maxi(pw - 1, 1))
				var half3: int = int(round(ph * 0.5 * t3))
				draw_rect(Rect2((px + i) * k, (py + ph * 0.5 - half3) * k, k, (half3 * 2 + 1) * k), _c(op[5]))
		"l":
			var wd: float = 1.0
			if op.size() >= 7:
				wd = float(op[6])
			draw_line(Vector2(op[1] * k + k * 0.5, op[2] * k + k * 0.5),
				Vector2(op[3] * k + k * 0.5, op[4] * k + k * 0.5), _c(op[5]), maxf(1.0, k * wd))

func _c(key: String) -> Color:
	if key == "bg":
		return P_BG
	return PAL.get(key, P_WHITE)
