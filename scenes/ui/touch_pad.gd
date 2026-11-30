extends CanvasLayer

## Touch controls for phones: a joystick in the lower-left corner and a browser
## fullscreen toggle in the upper-right, plus the "turn your phone sideways" hint
## while the canvas is portrait.
##
## The root is a CanvasLayer, not a Control: a Control parented to a Node2D would
## live on the world canvas and scroll with the Camera2D, so the controls would
## drift away from the screen edge as the frog moves. The HUD uses the same trick
## for the same reason.
##
## Why runtime controls instead of an HTML overlay: player.gd already consumes a
## direction vector, and driving it from inside the engine keeps one code path for
## every export target -- no JS bridge, no duplicated input logic.

signal direction_changed(direction: Vector2)

## Height of the HUD's top bar in design units. The fullscreen button is parked
## just below it so it never covers the pause button in that bar.
const HUD_BAR_HEIGHT := 96.0

## The keys that actually walk the frog; only these retire the on-screen stick.
const MOVE_KEYS: Array[int] = [
	KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN,
	KEY_A, KEY_D, KEY_W, KEY_S,
]

## Whether the game currently wants the controls (false while paused/finished).
var _controls_enabled := true
## Cleared while the canvas is portrait, where the hint takes over instead.
var _landscape := true
## Set the first time a real key press arrives. A touchscreen laptop reports touch
## capability but its player is at a keyboard, so the stick steps aside instead of
## covering the map. A phone never sets this.
var _keyboard_used := false

@onready var _stick: Control = $Root/Joystick
@onready var _fs: Button = $Root/FullscreenButton


func _ready() -> void:
	get_viewport().size_changed.connect(_refresh_layout)
	# A browser canvas can report a zero-sized viewport on the frame this node
	# becomes ready; re-place everything once the real size is known, since
	# size_changed may not fire again for a canvas that was already sized.
	_refresh_layout()
	_refresh_layout.call_deferred()
	_stick.direction_changed.connect(_on_stick_direction)


func _on_stick_direction(direction: Vector2) -> void:
	direction_changed.emit(direction)


## Keyboard beats touch when both exist: one movement key is proof this player has
## a keyboard, so the stick retires for the rest of the run. Only the walking keys
## count -- Space/Enter are the title screen's start keys, and a touch player who
## tapped "开始游戏" must not lose their controls to a key that was never a move.
func _unhandled_input(event: InputEvent) -> void:
	if _keyboard_used:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		var physical: int = event.physical_keycode
		if MOVE_KEYS.has(key) or MOVE_KEYS.has(physical):
			_keyboard_used = true
			_refresh_visibility()


## Sizes the controls from the real screen, not from hardcoded pixels.
##
## Two traps this avoids. First, a fixed 300 px stick is right at the 1280x774
## base resolution but turns into a ~91 physical-pixel smear on a portrait phone:
## with `canvas_items` + `expand` stretch the logical viewport becomes something
## like 1280x2768 while the glass is 390 px wide. Second, sizing as a fraction of
## the *logical* viewport is not enough either -- the fraction has to be chosen
## for a phone, and then it is oversized on a tablet. So the sizes are decided in
## physical pixels and divided by the logical-to-physical scale.
func _refresh_layout() -> void:
	var vis: Vector2 = get_viewport().get_visible_rect().size
	# A canvas that reports nothing would place every control outside the screen;
	# fall back to the project's design size until a real one shows up.
	if vis.x < 64.0 or vis.y < 64.0:
		vis = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 774)))

	var win: Vector2 = Vector2(DisplayServer.window_get_size())

	# How many physical pixels one logical unit covers. Guards keep this sane in
	# headless runs, where the window size can be zero or meaningless.
	var px_scale: float = 1.0
	if vis.x > 0.0 and win.x > 0.0:
		px_scale = clampf(win.x / vis.x, 0.01, 100.0)

	var short_phys: float = minf(vis.x, vis.y)
	if win.x > 0.0 and win.y > 0.0:
		short_phys = minf(win.x, win.y)

	# ~34% of the short screen edge keeps the stick around 9 mm across on a phone,
	# which is the usual minimum comfortable size for a thumb target. It stays
	# clear of the frog's spawn in landscape: that sits about a quarter in from the
	# left edge, further than the stick's own width.
	var stick_phys: float = clampf(short_phys * 0.34, 132.0, 300.0)
	var side: float = stick_phys / px_scale
	var margin: float = side * 0.10
	_place(_stick, Vector2(margin, vis.y - side - margin), Vector2(side, side))

	# Upper-right, one bar-height down: the top-right corner itself belongs to the
	# pause button, and a stick-sized control must not cover it.
	var fs_phys: float = clampf(short_phys * 0.11, 40.0, 64.0)
	var fs_side: float = fs_phys / px_scale
	_place(_fs, Vector2(vis.x - fs_side - margin, HUD_BAR_HEIGHT + margin * 0.5),
		Vector2(fs_side, fs_side))

	_refresh_visibility()


## Decides what is on screen: the stick only in a browser on a touch device held
## landscape, and the fullscreen button only when it can actually do something.
## The hint instance decides its own visibility from the same two conditions.
func _refresh_visibility() -> void:
	_landscape = not WebUtil.is_portrait()
	var shown: bool = WebUtil.is_touch() and _landscape and _controls_enabled and not _keyboard_used
	_stick.visible = shown
	_fs.visible = WebUtil.is_web() and _landscape and _controls_enabled
	if not shown:
		# A hidden stick must not keep walking the frog.
		_stick.release_all()


## Shows or hides the controls as a group. Called when an overlay opens: leaving
## them visible over the pause panel invites taps on a game that is not running.
func set_controls_visible(shown: bool) -> void:
	_controls_enabled = shown
	_refresh_visibility()


## Positions a Control in absolute viewport pixels, dropping any anchor preset so
## the computed rect is what actually gets drawn.
func _place(control: Control, at: Vector2, control_size: Vector2) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.position = at
	control.size = control_size


## Drops every held direction. Called when an overlay appears: the tree is paused
## then, so a finger lifting off the stick would never deliver a release and the
## frog would keep walking after the game resumes.
func release_all() -> void:
	_stick.release_all()
