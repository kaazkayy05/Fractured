class_name FloatBar
extends Sprite3D
## Billboard health bar over an enemy. The texture is redrawn only when the value changes.

const W := 64
const H := 8

var _img: Image
var _tex: ImageTexture
var _last := -1.0
var fill := Color(0.9, 0.25, 0.2)
var armour := false


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = true
	pixel_size = 0.0016
	shaded = false
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	render_priority = 10
	_img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	texture = _tex
	set_value(1.0)


func set_value(ratio: float) -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(ratio, _last) or _img == null:
		return
	_last = ratio
	_img.fill(Color(0, 0, 0, 0.75))
	var w := int(round((W - 2) * ratio))
	if w > 0:
		_img.fill_rect(Rect2i(1, 1, w, H - 2), fill)
		if armour:
			_img.fill_rect(Rect2i(1, 1, w, 2), Color(0.85, 0.9, 0.95))
	_tex.update(_img)
