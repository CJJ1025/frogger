extends Control

## "Turn your phone sideways" overlay, shown on touch devices while the canvas is
## portrait.
##
## The game is laid out for landscape: the crossing is 384 world units wide, so
## upright the camera can only show a narrow strip of it, and the joystick would
## cover a large part of what little is visible. Rather than trying to make a
## portrait layout work, the game asks for the orientation it was designed for.
##
## Everything is painted in _draw() -- the dimmer, the rotate glyph (an arc plus
## an arrowhead) and both text lines. A container layout would have to be
## re-solved on every rotation tick, whereas _draw() simply re-centres. The text
## still goes through draw_string so it uses the pixel font with its bundled CJK
## fallback, exactly like the rest of the UI.

const FONT := preload("res://fonts/Better VCR 9.0.1.ttf")

const TITLE := "请横屏游玩"
const SUBTITLE := "旋转设备即可继续"

const DIM := Color(0.03137255, 0.023529412, 0.047058824, 0.88)
const ACCENT := Color(0.21960784, 0.79607844, 0.67058825, 1)
const TITLE_COLOR := Color(1, 1, 1, 0.94)
const SUBTITLE_COLOR := Color(1, 1, 1, 0.6)


func _ready() -> void:
	# The hint can be the first thing on screen in a portrait browser, before the
	# scene that owns the HUD has run, so install the CJK fallback here too --
	# install() is idempotent.
	UiFont.install()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var needed: bool = WebUtil.is_touch() and WebUtil.is_portrait()
	visible = needed
	# While hidden the hint must not swallow taps aimed at the game underneath.
	mouse_filter = MOUSE_FILTER_STOP if needed else MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return

	draw_rect(Rect2(Vector2.ZERO, size), DIM, true)

	var side: float = minf(size.x, size.y)
	var centre_x: float = size.x * 0.5
	var glyph: float = side * 0.22
	var glyph_centre := Vector2(centre_x, size.y * 0.5 - glyph * 0.9)
	_draw_rotate_glyph(glyph_centre, glyph * 0.5, maxf(side * 0.012, 3.0))

	var title_px: int = int(clampf(side * 0.076, 18.0, 76.0))
	var subtitle_px: int = int(clampf(side * 0.040, 12.0, 34.0))

	var title_baseline: float = glyph_centre.y + glyph * 0.5 + side * 0.11 + float(title_px) * 0.8
	draw_string(FONT, Vector2(0.0, title_baseline), TITLE, HORIZONTAL_ALIGNMENT_CENTER,
		size.x, title_px, TITLE_COLOR)

	var subtitle_baseline: float = title_baseline + float(title_px) * 0.55 + float(subtitle_px) * 0.95
	draw_string(FONT, Vector2(0.0, subtitle_baseline), SUBTITLE, HORIZONTAL_ALIGNMENT_CENTER,
		size.x, subtitle_px, SUBTITLE_COLOR)


## A three-quarter arc with an arrowhead on one end -- the usual "rotate" symbol.
## The arc is drawn anti-aliased because nothing about a thin curve stays legible
## without it, unlike the blocky sprites elsewhere in the UI.
func _draw_rotate_glyph(centre: Vector2, radius: float, width: float) -> void:
	var start_deg: float = -55.0
	var end_deg: float = 200.0
	draw_arc(centre, radius, deg_to_rad(start_deg), deg_to_rad(end_deg), 64, ACCENT, width, true)

	# Arrowhead sitting on the arc's start, pointing along the tangent. The base is
	# deliberately narrower than the reach -- a wider base reads as a leaf, not an arrow.
	var angle := deg_to_rad(start_deg)
	var radial := Vector2(cos(angle), sin(angle))
	var tangent := Vector2(-sin(angle), cos(angle))
	var anchor: Vector2 = centre + radial * radius
	var arm: float = width * 2.1
	var back: Vector2 = anchor - tangent * arm * 0.28
	var half: float = arm * 0.52
	draw_colored_polygon(PackedVector2Array([
		anchor + tangent * arm * 0.92,
		back - radial * half,
		back + radial * half,
	]), ACCENT)
