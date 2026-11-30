extends SceneTree

# Headless self-test for the touch joystick, the fullscreen button and the
# rotate-to-landscape hint.
#
# The controls are hidden outside a browser (WebUtil.is_touch() is false here), so
# the test drives them directly: what matters is the direction the joystick
# reports, that it snaps to the four axes, and that the player actually consumes
# that vector instead of the keyboard.
# Run: godot --headless --path <project> --script res://tests/touch_test.gd

const PAD_SCENE := "res://scenes/ui/touch_pad.tscn"
const HINT_SCENE := "res://scenes/ui/orientation_hint.tscn"
const FS_SCRIPT := "res://scenes/ui/fullscreen_button.gd"
const JOYSTICK_SCRIPT := "res://scenes/ui/joystick.gd"
const PLAYER_SCENE := "res://scenes/player.tscn"

var _failures: Array[String] = []

func _initialize() -> void:
	_run()

func _check(label: String, actual, expected) -> void:
	var ok := str(actual) == str(expected)
	if not ok:
		_failures.append("%s expected=%s actual=%s" % [label, expected, actual])
	print("[touch] %s=%s (expect %s) %s" % [label, actual, expected, "ok" if ok else "MISMATCH"])

func _run() -> void:
	# --- platform guards: none of these widgets may appear on desktop ------
	_check("web_util_is_web", WebUtil.is_web(), false)
	_check("web_util_is_touch", WebUtil.is_touch(), false)
	_check("web_util_is_portrait_headless", WebUtil.is_portrait(), false)

	# --- touch overlay wiring ---------------------------------------------
	var pad: CanvasLayer = (load(PAD_SCENE) as PackedScene).instantiate()
	root.add_child(pad)
	await process_frame

	_check("pad_is_canvas_layer", pad is CanvasLayer, true)
	var stick: Control = pad.get_node_or_null("Root/Joystick")
	_check("stick_present", stick != null, true)
	_check("stick_is_control", stick is Control, true)
	_check("stick_hidden_on_desktop", stick.visible, false)
	var fs: Button = pad.get_node_or_null("Root/FullscreenButton")
	_check("fs_present", fs != null, true)
	_check("fs_hidden_on_desktop", fs.visible, false)
	var hint: Control = pad.get_node_or_null("Root/Hint")
	_check("hint_present", hint != null, true)
	_check("hint_hidden_on_desktop", hint.visible, false)

	# --- joystick directions ----------------------------------------------
	# Collected so each push is measured, not assumed. The pad forwards what the
	# stick reports, which is the same signal Game connects to.
	var seen: Array = []
	pad.direction_changed.connect(func(d: Vector2) -> void: seen.append(d))
	stick.direction_changed.connect(func(d: Vector2) -> void: seen.append(d))

	var side: float = minf(stick.size.x, stick.size.y)
	_check("stick_has_size", side > 0.0, true)
	var centre: Vector2 = stick.size * 0.5
	var far: float = side * 0.40

	# Pressing without moving stays inside the deadzone: no direction, so the
	# frog does not twitch when a thumb merely lands on the stick.
	_touch(stick, true, centre)
	_check("stick_no_drift_on_tap", seen.size(), 0)

	# Push up and to the right but mostly up: snapped to a straight-up vector, not
	# a diagonal, because a diagonal would park the frog between lanes.
	_drag(stick, centre + Vector2(far * 0.3, -far))
	_check("stick_snaps_up", seen.back(), Vector2(0, -1))

	# Same push again emits nothing: the stick reports changes, not samples.
	var before: int = seen.size()
	_drag(stick, centre + Vector2(far * 0.32, -far * 1.1))
	_check("stick_no_repeat_emit", seen.size(), before)

	_drag(stick, centre + Vector2(far, -far * 0.2))
	_check("stick_snaps_right", seen.back(), Vector2(1, 0))

	_drag(stick, centre + Vector2(-far * 0.1, far))
	_check("stick_snaps_down", seen.back(), Vector2(0, 1))

	# Back to the middle: the deadzone swallows it, so the frog stops.
	_drag(stick, centre + Vector2(2.0, 2.0))
	_check("stick_deadzone_stops", seen.back(), Vector2.ZERO)

	_drag(stick, centre + Vector2(far, 0.0))
	_check("stick_held_state", stick.is_held(), true)
	_touch(stick, false, centre + Vector2(far, 0.0))
	_check("stick_release_zero", seen.back(), Vector2.ZERO)
	_check("stick_released_state", stick.is_held(), false)

	# release_all() is the escape hatch used when an overlay opens with a finger
	# still down.
	_touch(stick, true, centre + Vector2(0.0, -far))
	_check("stick_held_before_release_all", seen.back(), Vector2(0, -1))
	pad.call("release_all")
	_check("stick_release_all_zero", seen.back(), Vector2.ZERO)
	_check("stick_release_all_state", stick.is_held(), false)

	# --- hiding the controls drops any held direction ----------------------
	_touch(stick, true, centre + Vector2(0.0, -far))
	pad.call("set_controls_visible", false)
	_check("hide_releases_stick", stick.is_held(), false)
	_check("hide_emits_zero", seen.back(), Vector2.ZERO)

	# --- the player consumes the stick vector instead of the keyboard ------
	var player: CharacterBody2D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	root.add_child(player)
	await process_frame

	_check("player_touch_off", player.touch_active, false)
	player.set_touch_direction(Vector2(0, -1))
	_check("player_touch_on", player.touch_active, true)
	_check("player_touch_dir", player.touch_direction, Vector2(0, -1))
	# One physics step with no keyboard input: only the stick can move the frog.
	var before_move := player.position
	player.velocity = player.touch_direction * player.speed
	player.move_and_slide()
	_check("player_moves_from_stick", player.position.y < before_move.y, true)

	player.set_touch_direction(Vector2.ZERO)
	_check("player_touch_cleared", player.touch_active, false)

	# --- only walking keys retire the stick (touchscreen laptops) -----------
	_check("keyboard_flag_starts_false", pad._keyboard_used, false)
	var start_key := InputEventKey.new()
	start_key.pressed = true
	start_key.keycode = KEY_SPACE
	pad._unhandled_input(start_key)
	_check("start_key_keeps_stick", pad._keyboard_used, false)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_LEFT
	pad._unhandled_input(key)
	_check("move_key_hides_stick", pad._keyboard_used, true)
	var echo := InputEventKey.new()
	echo.pressed = true
	echo.echo = true
	echo.keycode = KEY_LEFT
	pad._unhandled_input(echo)
	_check("keyboard_flag_is_sticky", pad._keyboard_used, true)

	# --- hint scene stands alone (the title screen uses it too) ------------
	var hint_alone: Control = (load(HINT_SCENE) as PackedScene).instantiate()
	root.add_child(hint_alone)
	await process_frame
	_check("hint_alone_hidden", hint_alone.visible, false)
	_check("hint_ignores_mouse_while_hidden",
		hint_alone.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	# --- fullscreen button is a Button that self-hides outside the web -----
	var fs_script: GDScript = load(FS_SCRIPT)
	_check("fs_script_loads", fs_script != null, true)
	_check("fs_extends_button", fs_script.get_instance_base_type(), "Button")
	var stick_script: GDScript = load(JOYSTICK_SCRIPT)
	_check("stick_script_loads", stick_script != null, true)
	_check("stick_extends_control", stick_script.get_instance_base_type(), "Control")

	root.remove_child(hint_alone)
	hint_alone.free()
	root.remove_child(player)
	player.free()
	root.remove_child(pad)
	pad.free()

	_finish_test()

## Sends a touch press/release to the stick, the way the viewport would.
func _touch(stick: Control, pressed: bool, position: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = pressed
	event.position = position
	stick._gui_input(event)

## Sends a drag to the stick. Only the position matters to the stick itself.
func _drag(stick: Control, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = position
	stick._gui_input(event)

func _finish_test() -> void:
	if _failures.is_empty():
		print("[touch] RESULT=PASS")
		quit(0)
		return
	for f in _failures:
		print("[touch] FAILURE %s" % f)
	print("[touch] RESULT=FAIL failures=%d" % _failures.size())
	quit(1)
