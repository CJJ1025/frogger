extends SceneTree

## Headless checks for the post-hit rebirth + mercy behaviour.
##
##   godot --headless --path . --script res://tests/rebirth_test.gd
##
## What is asserted, all measured rather than eyeballed:
##   * a surviving hit parks the frog on the nearest lane-line marker BEHIND it
##     (larger y), keeping its own x
##   * the pavement below every marker falls back to the lowest marker
##   * mercy locks movement and absorbs a second car hit
##   * the blink ends fully visible and hands control back
##
## RebirthPoint markers sit on the dashed lane lines, i.e. at y = 152, 128, 104,
## 83, 14, -8, -40, -62, -83, -104. The car hitboxes are authored so they cannot
## reach those lines, which is why parking there is safe.

const GAME := "res://scenes/game.tscn"
const MERCY := 1.0

var _checks := 0
var _failed := 0
var _game: Node
var _player: CharacterBody2D

func _initialize() -> void:
	_run()

func _check(name: String, ok: bool, detail: String) -> void:
	_checks += 1
	if ok:
		print("[rebirth] PASS %s (%s)" % [name, detail])
	else:
		_failed += 1
		print("[rebirth] FAIL %s (%s)" % [name, detail])

func _restart() -> void:
	_game.call("_start_run")
	# _start_run starts the traffic timer; stop it so no car can interfere.
	_game.get_node("Timer/CarTimer").stop()
	await process_frame

## Drops the frog at (x, y) and runs one surviving hit.
func _hit_at(x: float, y: float) -> Vector2:
	_player.global_position = Vector2(x, y)
	_game.set("lives", 3)
	_game.set("state", 0)
	_game.call("_lose_life")
	return _player.global_position

func _run() -> void:
	await process_frame
	await process_frame
	_game = (load(GAME) as PackedScene).instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	_game.get_node("Timer/CarTimer").stop()

	_player = _game.get_node("Objects/stuff/Player")

	# --- the marker table the rest of the test leans on ---------------------
	var marker_ys: Array[float] = []
	for child in _game.get_node("RebirthPoint").get_children():
		marker_ys.append((child as Marker2D).global_position.y)
	_check("marker_count", marker_ys.size() == 10, "found %d markers" % marker_ys.size())

	# --- 1. inside a lane: retreat to the line just behind ------------------
	# y=60 sits in the gap between the 14 and 83 lines; the nearest line BEHIND
	# (below, larger y) is 83.
	var p := await _hit_at(-40.0, 60.0)
	_check("retreats_to_line_behind", is_equal_approx(p.y, 83.0),
		"hit at y=60 -> y=%.1f (expected 83.0)" % p.y)
	_check("keeps_own_x", is_equal_approx(p.x, -40.0),
		"hit at x=-40 -> x=%.1f (expected -40.0)" % p.x)

	# --- 2. standing on a line steps back exactly one line ------------------
	var p2 := await _hit_at(12.0, 104.0)
	_check("on_line_steps_back", is_equal_approx(p2.y, 128.0),
		"hit at y=104 -> y=%.1f (expected 128.0)" % p2.y)

	# --- 3. on the pavement: nothing behind, use the lowest line ------------
	var p3 := await _hit_at(77.0, 260.0)
	_check("pavement_falls_back_to_lowest", is_equal_approx(p3.y, 152.0),
		"hit at y=260 -> y=%.1f (expected 152.0)" % p3.y)

	# --- 4. past the top line: nearest above, not a teleport home -----------
	var p4 := await _hit_at(-150.0, -200.0)
	_check("above_top_uses_top_line", is_equal_approx(p4.y, -104.0),
		"hit at y=-200 -> y=%.1f (expected -104.0)" % p4.y)

	# --- 5. mercy: controls locked -----------------------------------------
	await _restart()
	_player.set_touch_direction(Vector2(1, 0))
	_player._physics_process(1.0 / 60.0)
	_check("mercy_not_yet", _player.movement_locked == false, "no mercy before a hit")
	_game.call("_lose_life")
	var mercy_pos := _player.global_position
	_check("mercy_locks_movement", _player.movement_locked == true,
		"movement_locked=%s after hit" % _player.movement_locked)
	_player._physics_process(1.0 / 60.0)
	_check("mercy_holds_position", _player.global_position.is_equal_approx(mercy_pos),
		"pos %s -> %s while locked" % [mercy_pos, _player.global_position])

	# --- 6. mercy: a second car hit is absorbed ----------------------------
	var lives_before: int = _game.get("lives")
	_game.call("_on_car_body_entered", _player)
	_check("mercy_absorbs_hit", _game.get("lives") == lives_before,
		"lives %d -> %d during mercy" % [lives_before, _game.get("lives")])

	# --- 7. the blink expires and hands control back -----------------------
	var t := 0.0
	while t < MERCY + 0.25:
		_player._process(1.0 / 60.0)
		t += 1.0 / 60.0
	_check("mercy_expires", _player.movement_locked == false and _player.invulnerable == false,
		"after %.2fs movement_locked=%s invulnerable=%s" % [t, _player.movement_locked, _player.invulnerable])
	_check("blink_ends_visible", is_equal_approx(_player.modulate.a, 1.0),
		"modulate.a=%.2f" % _player.modulate.a)

	# --- 8. once the mercy is over a hit counts again ----------------------
	var lives_after: int = _game.get("lives")
	_game.call("_on_car_body_entered", _player)
	_check("hit_counts_after_mercy", _game.get("lives") == lives_after - 1,
		"lives %d -> %d" % [lives_after, _game.get("lives")])

	# --- 9. a restart clears leftover mercy state --------------------------
	_game.call("_lose_life")
	_check("restart_clears_mercy_precondition", _player.movement_locked == true, "mercy active")
	await _restart()
	_check("restart_clears_mercy", _player.movement_locked == false and is_equal_approx(_player.modulate.a, 1.0),
		"after _start_run movement_locked=%s alpha=%.2f" % [_player.movement_locked, _player.modulate.a])
	_check("restart_puts_frog_home", _player.global_position.y > 290.0,
		"y=%.1f" % _player.global_position.y)

	print("[rebirth] checks=%d failed=%d" % [_checks, _failed])
	print("[rebirth] RESULT=%s" % ("PASS" if _failed == 0 else "FAIL"))
	paused = false
	quit(0 if _failed == 0 else 1)
