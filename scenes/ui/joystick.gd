extends Control

## On-screen analogue stick for touch devices.
##
## Drawn in _draw() instead of being assembled from Panel nodes: the base is a
## circle, and a StyleBoxFlat circle needs a corner radius equal to half the
## widget size -- a number that only exists once the layout has run. Drawing
## gives exact geometry at any size, with anti-aliasing off so the silhouette
## stays as crisp as the rest of the pixel-art UI.
##
## The stick reports a *snapped* four-way vector, not the raw thumb angle.
## Frogger is a lane game: a half-diagonal push would slide the frog diagonally
## and park it between lanes, where the car tests do not model it. Snapping keeps
## the feel of the arrow keys the stick replaces while still reading as analogue
## to the thumb, which is what makes it comfortable to hold.
##
## The whole control is the grab zone, which is deliberately larger than the
## drawn circle: players put their thumb roughly where the stick is, not exactly
## on its centre.

signal direction_changed(direction: Vector2)

## Fraction of the travel that still counts as "no direction".
const DEADZONE := 0.26

const BASE_FILL := Color(0.043137256, 0.03137255, 0.0627451, 0.3529412)
const BASE_RING := Color(0.21960784, 0.79607844, 0.67058825, 0.47843137)
const KNOB_IDLE := Color(0.21960784, 0.79607844, 0.67058825, 0.3529412)
const KNOB_HELD := Color(0.21960784, 0.79607844, 0.67058825, 0.78431374)
const KNOB_RING := Color(0.8509804, 1, 0.9607843, 0.74509805)

## Touch index driving the stick; -1 means the mouse is driving it (editor,
## desktop browser with a mouse).
var _pointer: int = -1
var _active: bool = false
## Last vector handed to the player, kept so repeated drags emit only changes.
var _direction: Vector2 = Vector2.ZERO

var _centre: Vector2 = Vector2.ZERO
var _knob_pos: Vector2 = Vector2.ZERO
var _base_radius: float = 0.0
var _knob_radius: float = 0.0
## How far the knob may travel from the centre: the base radius minus the knob's
## own radius, so the knob never hangs over the rim.
var _travel: float = 1.0


func _ready() -> void:
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var side: float = minf(size.x, size.y)
	if side <= 0.0:
		# A browser canvas can report a zero-sized control on the frame the scene
		# becomes ready; retry once the real size lands.
		call_deferred("_layout")
		return
	_base_radius = side * 0.5 - 3.0
	_knob_radius = maxf(side * 0.19, 8.0)
	_centre = size * 0.5
	_travel = maxf(_base_radius - _knob_radius, 1.0)
	if _active:
		# Keep the knob where the thumb has it after a resize.
		_knob_pos = _centre + (_knob_pos - _centre).limit_length(_travel)
	else:
		_knob_pos = _centre
	queue_redraw()


func _draw() -> void:
	if _base_radius <= 0.0:
		return
	draw_circle(_centre, _base_radius, BASE_FILL, true, -1.0, false)
	draw_arc(_centre, _base_radius, 0.0, TAU, 48, BASE_RING, 2.0, false)
	draw_circle(_knob_pos, _knob_radius, KNOB_HELD if _active else KNOB_IDLE, true, -1.0, false)
	draw_arc(_knob_pos, _knob_radius, 0.0, TAU, 36, KNOB_RING, 2.0, false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not _active:
			_begin(touch.index, touch.position)
		elif not touch.pressed and _active and touch.index == _pointer:
			_end()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _active and drag.index == _pointer:
			_aim(drag.position)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed and not _active:
			_begin(-1, button.position)
		elif not button.pressed and _active and _pointer == -1:
			_end()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _active and _pointer == -1 and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_aim(motion.position)


## Starts dragging from the point the finger landed on. The knob jumps there
## rather than easing out from the centre: with a stick this small, waiting for
## a drag feels unresponsive.
func _begin(pointer: int, at: Vector2) -> void:
	_pointer = pointer
	_active = true
	_aim(at)


func _aim(at: Vector2) -> void:
	var offset: Vector2 = at - _centre
	_knob_pos = _centre + offset.limit_length(_travel)

	var direction: Vector2 = Vector2.ZERO
	if offset.length() / _travel > DEADZONE:
		if absf(offset.x) > absf(offset.y):
			direction = Vector2(signf(offset.x), 0.0)
		else:
			direction = Vector2(0.0, signf(offset.y))

	queue_redraw()
	if direction != _direction:
		_direction = direction
		direction_changed.emit(direction)


func _end() -> void:
	_active = false
	_pointer = -1
	_knob_pos = _centre
	queue_redraw()
	if _direction != Vector2.ZERO:
		_direction = Vector2.ZERO
		direction_changed.emit(Vector2.ZERO)


## Drops the held direction. Called when an overlay opens: the tree is paused
## then, so the finger lifting off would never arrive as a release and the frog
## would keep walking after the game resumes.
func release_all() -> void:
	if not _active and _direction == Vector2.ZERO:
		return
	_end()


func is_held() -> bool:
	return _active


func direction() -> Vector2:
	return _direction
