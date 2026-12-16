@tool
extends Control
## 效果图标：16×16 单色像素剪影 + 1px 深色描边，画在 26×26 的方形像素按钮里（28×28 含右下硬阴影）。
## 尺寸任意，按 28×28 逻辑像素等比缩放（项目默认最近邻过滤）。
## 用法：
##   var ic := preload("res://scripts/duel_icon.gd").new()
##   ic.icon_id = "pressure"
##   ic.custom_minimum_size = Vector2(128, 128)

const GRID := 28
const LOGICAL := 16
const FILL_COL := Color("#8e9cff")
const OUTLINE_COL := Color("#100d1e")
const PALETTE := {
	"S": Color(0, 0, 0, 0.55),
	"B": Color("#4a4270"),
	"H": Color("#3a3262"),
	"D": Color("#18152c"),
	"F": Color("#241f3e"),
	"C": Color("#282244"),
}
## 27 个图标的 16×16 掩码（每行 2 字节，row-major，bit 低位在前，base64）
const MASK_B64 := {
	"pressure": "AADAA8ADwAPAA8AD/D/4H/AP4AfgB8ADgAEAAP5//n8=",
	"thrust": "AACAAYABwAPAA8ADwAPAA8ADwAPwD/APgAGAAYABgAE=",
	"scale_smith": "AAAAAPw//D+IEYgRiBGAAf////++fZw5gAGAAfAP8A8=",
	"counter": "AAAAAAAAwAPwDzgcGBgMMH4wPgAeABwADAAEAAAAAAA=",
	"backflow": "AAAgADgA/D//P/w/OAAgAAAEABz8P/z//D8AHAAEAAA=",
	"firstblood": "gAGAAcADwAP+f/w/+B/wD/AP8A84HPgfcA4wDBgYCBA=",
	"buildup": "AADAA+AHwAMAAAAA8A/4H/APAAAAAPw//n/8PwAAAAA=",
	"ironwall": "AAAAAN573nvee957AAD2b/Zv9m8AAN573nvee957AAA=",
	"bedrock": "AAAAAAAAgAGAAcADwANgBmAGMAwwDNgb+B/8P/w//n8=",
	"chain_react": "AAAAAAAcAD4AY/DB+MGMwYbDBmMGPwYfjAH4AHAAAAA=",
	"awe": "AAAAAAAAgAGCQcZj5mfud/5/TnJOcv5//n/+f/5/AAA=",
	"endgame": "AAD8P/w/8A/gB8ADwAOAAYABwAPAA+AH8A/8P/w/AAA=",
	"monument": "AACAAYABwAPAA8ADwAPAA+AH4AfgB+AH4Af4H/gf+B8=",
	"earth": "AAAAAAAAAAA8PP5//n/+f7w9gAGAAYAB/D/+f/5//D8=",
	"reprieve": "AADAA/AP/D98Pnw+fD4MMAwwCBBwDmAG4AfAA4ABAAA=",
	"ember": "AACAAcADwAPgB+AH8A/wD3geeB44HDgcOBxwDuAHwAM=",
	"twin": "AAAAAAAAAAAQCDgcfD7+f////n98PjgcEAgAAAAAAAA=",
	"sacrifice": "AAAAAHg8/H7+/n7/fv/+/vx9+D7wHmAPQAeAAoACAAE=",
	"light": "AAAAAAAegBfAA+AJ8AB4BjgDnAFMAGwAFAAMAAYAAQA=",
	"heavy": "AACAA8AHYAxgDGAM4A/wH/g//H/8f/x//H/4P/AfwAc=",
	"supply": "AAAAAAAA+B/8P3w+fD58PgwwDDAMMHw+fD78P/gfAAA=",
	"recycle": "AADIA8wPD1wccBx8BkAGAAYABgAMMIwwwBzwD+ADwAA=",
	"ace": "AADwD/gf+B/4H3geeB44HBgYOBx4Hnge+B/4H/APAAA=",
	"initiative": "AAAAAI4DHAc4DnAc4DjAcYDjwHHgOHAcOA4cB44DAAA=",
	"dye": "4AfgB8ADwAPAA/AP+B/8P/w/DDD8Pzw8PDz8P/gf8A8=",
	"edge": "AAAAAAAAgAGAAcADwAPwD/5/8A/AA8ADgAGAAQAAAAA=",
	"prune": "AADwD/gf2BuIERgYOBw4HDgcOBwYGIgR2Bv4H/APAAA=",
}
## 28×28 按钮框：S=阴影 B=描边 H=左上高光 D=右下暗边 F=底色 C=棋盘格
const FRAME := [
	"..BBBBBBBBBBBBBBBBBBBBBB....",
	".BBBBBBBBBBBBBBBBBBBBBBBB...",
	"BBHHHHHHHHHHHHHHHHHHHHHHBB..",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBS.",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHFCCFFCCFFCCFFCCFFCCFDBBSS",
	"BBHCFFCCFFCCFFCCFFCCFFCDBBSS",
	"BBHDDDDDDDDDDDDDDDDDDDDDBBSS",
	".BBBBBBBBBBBBBBBBBBBBBBBBSSS",
	"..BBBBBBBBBBBBBBBBBBBBBBSSSS",
	"...SSSSSSSSSSSSSSSSSSSSSSSS.",
	"....SSSSSSSSSSSSSSSSSSSSSS..",
]

static var _cache := {}

var icon_id := "":
	set(v):
		icon_id = v
		queue_redraw()

func set_icon(id: String) -> void:
	icon_id = id
	queue_redraw()

func _mask() -> PackedByteArray:
	var s: String = String(MASK_B64.get(icon_id, ""))
	if s == "":
		return PackedByteArray()
	return Marshalls.base64_to_raw(s)

func _filled(raw: PackedByteArray, x: int, y: int) -> bool:
	if raw.is_empty() or x < 0 or x >= LOGICAL or y < 0 or y >= LOGICAL:
		return false
	var idx: int = y * LOGICAL + x
	var b: int = raw[idx >> 3]
	return ((b >> (idx & 7)) & 1) == 1

func _texture() -> ImageTexture:
	if icon_id == "":
		return null
	if _cache.has(icon_id):
		return _cache[icon_id]
	var img := Image.create(GRID, GRID, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 方形像素按钮
	for y in GRID:
		var row: String = FRAME[y]
		for x in GRID:
			var ch: String = row.substr(x, 1)
			if ch != ".":
				img.set_pixel(x, y, PALETTE[ch])
	# 图标：16×16 填色 + 8 邻域描边，居中（按钮 26×26 → 描边 18×18 从 (4,4) 起，填色从 (5,5) 起）
	var raw := _mask()
	if not raw.is_empty():
		for y in LOGICAL:
			for x in LOGICAL:
				if not _filled(raw, x, y):
					continue
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						img.set_pixel(5 + x + dx, 5 + y + dy, OUTLINE_COL)
		for y in LOGICAL:
			for x in LOGICAL:
				if _filled(raw, x, y):
					img.set_pixel(5 + x, 5 + y, FILL_COL)
	var tex := ImageTexture.create_from_image(img)
	_cache[icon_id] = tex
	return tex

func _draw() -> void:
	var tex := _texture()
	if tex != null:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
