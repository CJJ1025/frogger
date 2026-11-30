extends SceneTree

## Verifies that the decoration bodies actually collide with the frog.
##
##   godot --headless --path . --script res://tests/collision_test.gd
##
## player.gd polls Input every physics frame, so the test disables
## _physics_process and drives move_and_slide() itself. The walk advances one
## real physics frame per step -- calling move_and_slide() many times between
## frames is not equivalent (the engine's physics delta does not advance, so the
## frog crawls). The tree is paused during the walk so passing cars cannot hit
## the frog and reset it to the start.

const BARRIER_X := 14.0        ## Prop_barrier_b: base strip y 184..192
const START_Y := 196.0         ## just below that barrier
const CLEAR_X := 100.0         ## corridor with no decoration on it
const WIN_Y := -158.0          ## where FinishArea2D starts overlapping the frog
const SPEED := 140.0           ## px/s: one frame moves about 2.33px

var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run()

func _check(name: String, ok: bool, detail: String) -> void:
	_checks += 1
	if ok:
		print("[collision] PASS %s (%s)" % [name, detail])
	else:
		_failed += 1
		print("[collision] FAIL %s (%s)" % [name, detail])

func _walk(player: CharacterBody2D, x: float, from_y: float, frames: int) -> float:
	player.position = Vector2(x, from_y)
	for i in frames:
		player.velocity = Vector2(0, -SPEED)
		player.move_and_slide()
		await physics_frame
	return player.position.y

func _run() -> void:
	await process_frame
	await process_frame
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.get_node("Timer/CarTimer").stop()
	game.call("toggle_pause")
	await process_frame

	var stuff: Node2D = game.get_node("Objects/stuff")
	var player: CharacterBody2D = stuff.get_node("Player")
	player.set_physics_process(false)

	var bad_layer: Array = []
	var decorated := 0
	for c in stuff.get_children():
		if not (c.name.begins_with("Bld_") or c.name.begins_with("Prop_")):
			continue
		decorated += 1
		if c.collision_layer != 8 or c.collision_mask != 0:
			bad_layer.append(c.name)
	_check("decoration_count", decorated == 12, "found %d generated bodies" % decorated)
	_check("decoration_layers", bad_layer.is_empty(), "layer=8 mask=0 on all, bad=%s" % str(bad_layer))
	_check("player_masks_walls", (player.collision_mask & 8) != 0, "mask=%d" % player.collision_mask)

	# 1. a barrier stops the frog (120 frames = 280px of travel if unobstructed)
	var blocked_y: float = await _walk(player, BARRIER_X, START_Y, 120)
	_check("blocked_by_barrier", blocked_y >= 191.5,
		"walked up from y=%.1f and stopped at y=%.1f (barrier base ends at 192)" % [START_Y, blocked_y])

	# 2. the corridor beside it stays open all the way to the win line
	#    (200 frames = 466px, more than the 354px from START_Y to WIN_Y)
	var clear_y: float = await _walk(player, CLEAR_X, START_Y, 200)
	_check("corridor_is_open", clear_y < 100.0,
		"walked up from y=%.1f to y=%.1f at x=%.1f" % [START_Y, clear_y, CLEAR_X])
	_check("corridor_reaches_win_line", clear_y <= WIN_Y,
		"reached y=%.1f (the win fires once the frog overlaps y=%.1f)" % [clear_y, WIN_Y])

	print("[collision] checks=%d failed=%d" % [_checks, _failed])
	print("[collision] RESULT=%s" % ("PASS" if _failed == 0 else "FAIL"))
	paused = false
	quit(0 if _failed == 0 else 1)
