extends RefCounted
## 像素风按钮皮肤（运行时生成，不依赖任何 PNG）：
##   - 阶梯切角的方块外框（像素圆角）
##   - 深色描边 + 内层高光/暗边（像素斜面）
##   - 2x2 棋盘格底纹
##   - 右下 8px 硬阴影（按下时消失）
## 用法：
##   PixelButton.make_skin(bg)        普通
##   PixelButton.make_skin(bg, true)  悬停
##   PixelButton.make_skin(bg, false, true) 按下

const S := 64          # 贴图边长
const FACE := 56       # 按钮本体边长（右下留 8px 给阴影）
const BORDER := 6

static func make_skin(bg: Color, hover: bool = false, pressed: bool = false) -> StyleBoxTexture:
	var base := bg
	if hover:
		base = bg.lightened(0.14)
	if pressed:
		base = bg.darkened(0.16)
	var dark := bg.darkened(0.55)
	var light := base.lightened(0.22)
	var shade := base.darkened(0.28)
	var alt := base.lightened(0.05)
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 硬阴影（右侧 + 底部 L 形）
	if not pressed:
		var sc := Color(0, 0, 0, 0.5)
		for y in S:
			for x in S:
				if x >= FACE or y >= FACE:
					img.set_pixel(x, y, sc)
	# 本体：边框 / 斜面 / 棋盘格
	for y in FACE:
		for x in FACE:
			var c := base
			var edge: bool = x < BORDER or y < BORDER or x >= FACE - BORDER or y >= FACE - BORDER
			if edge:
				c = dark
			elif x == BORDER or y == BORDER:
				c = light
			elif x == FACE - BORDER - 1 or y == FACE - BORDER - 1:
				c = shade
			elif ((x >> 1) + (y >> 1)) % 2 == 0:
				c = alt
			img.set_pixel(x, y, c)
	# 阶梯切角（四角各切 3 个像素，做出像素圆角）
	for corner in 4:
		var ox: int = 0 if corner % 2 == 0 else FACE - 1
		var oy: int = 0 if corner < 2 else FACE - 1
		var sx: int = 1 if corner % 2 == 0 else -1
		var sy: int = 1 if corner < 2 else -1
		for i in 2:
			for j in 2:
				if i + j < 2:
					img.set_pixel(ox + i * sx, oy + j * sy, Color(0, 0, 0, 0))
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.texture_margin_left = 8
	sb.texture_margin_top = 8
	sb.texture_margin_right = 16
	sb.texture_margin_bottom = 16
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.content_margin_left = 10
	sb.content_margin_top = 5
	sb.content_margin_right = 18
	sb.content_margin_bottom = 9
	return sb
