extends RefCounted
## 像素风按钮皮肤（运行时生成，不依赖任何 PNG）：
##   - 阶梯切角的方块外框（像素圆角）
##   - 深色描边 + 内层多层斜面（左上高光 / 右下暗边）→ 立体感
##   - 2x2 棋盘格底纹
##   - 右下 8px 硬阴影；按下时阴影消失、斜面反向 → 凹陷感
## 用法：
##   PixelButton.make_skin(bg)              普通
##   PixelButton.make_skin(bg, true)        悬停
##   PixelButton.make_skin(bg, false, true) 按下

const S := 64          # 贴图边长
const FACE := 56       # 按钮本体边长（右下留 8px 给阴影）
const BORDER := 6

static func make_skin(bg: Color, hover: bool = false, pressed: bool = false) -> StyleBoxTexture:
	var base := bg
	if hover:
		base = bg.lightened(0.16)
	if pressed:
		base = bg.darkened(0.20)
	var dark := bg.darkened(0.62)
	var alt := base.lightened(0.05)
	# 多层斜面：外侧 2px 强高光 + 1px 次高光；对应右下 2px 暗边 + 1px 次暗边
	var hi1 := base.lightened(0.42)
	var hi2 := base.lightened(0.20)
	var sh1 := base.darkened(0.40)
	var sh2 := base.darkened(0.18)
	if pressed:
		# 按下：斜面反向 → 看起来凹进去
		hi1 = base.darkened(0.32)
		hi2 = base.darkened(0.16)
		sh1 = base.lightened(0.30)
		sh2 = base.lightened(0.14)
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 硬阴影（右侧 + 底部 L 形）
	if not pressed:
		var sc := Color(0, 0, 0, 0.55)
		for y in S:
			for x in S:
				if x >= FACE or y >= FACE:
					img.set_pixel(x, y, sc)
	# 本体：边框 / 多层斜面 / 棋盘格
	for y in FACE:
		for x in FACE:
			var c := base
			var edge: bool = x < BORDER or y < BORDER or x >= FACE - BORDER or y >= FACE - BORDER
			if edge:
				c = dark
			elif x <= BORDER + 1 or y <= BORDER + 1:
				c = hi1
			elif x == BORDER + 2 or y == BORDER + 2:
				c = hi2
			elif x >= FACE - BORDER - 2 or y >= FACE - BORDER - 2:
				c = sh1
			elif x == FACE - BORDER - 3 or y == FACE - BORDER - 3:
				c = sh2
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
	if pressed:
		# 按下时文字整体下沉 2px
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
	return sb
