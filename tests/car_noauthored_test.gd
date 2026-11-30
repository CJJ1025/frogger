extends SceneTree

# Proves game.gd spawns cars WITHOUT any car instance authored in game.tscn.
# Run: godot --headless --path <project> --script res://tests/car_noauthored_test.gd

const GAME := "res://scenes/game.tscn"
# Cars move every frame, so allow for one frame of travel at the current speed.
const TOL := 6.0

func _initialize() -> void:
	_run()

func _cars(objects: Node) -> Array:
	var out: Array = []
	for c in objects.get_children():
		if c is Area2D and c.scene_file_path.ends_with("car.tscn"):
			out.append(c)
	return out

func _run() -> void:
	var game: Node = (load(GAME) as PackedScene).instantiate()
	root.add_child(game)
	# Under `--script` the scene's _ready() runs on the first processed frame,
	# not inside add_child(), and game.gd starts the CarTimer there. So the
	# timer can only be stopped reliably once that frame has passed.
	await process_frame

	var objects: Node2D = game.get_node("Objects")
	print("[noauth] authored_cars_at_load=%d" % _cars(objects).size())

	var timer: Timer = game.get_node("Timer/CarTimer")
	timer.stop()

	# Remove every car that came from the scene file, as the user would by
	# pressing Delete on Objects/car.
	for c in _cars(objects):
		objects.remove_child(c)
		c.queue_free()
	await process_frame
	print("[noauth] authored_cars_after_delete=%d" % _cars(objects).size())

	# Now run the real spawn path, with no car instance anywhere in the tree.
	var markers: Array = game.get_node("CarStartPositions").get_children()
	for i in 5:
		game.call("_on_car_timer_timeout")

	var spawned: Array = _cars(objects)
	print("[noauth] spawned_without_authored=%d" % spawned.size())
	var on_marker := 0
	for c in spawned:
		var gp: Vector2 = (c as Node2D).global_position
		var best := INF
		for m in markers:
			best = min(best, gp.distance_to((m as Node2D).global_position))
		if best <= TOL:
			on_marker += 1
		print("[noauth] car global=%s nearest_marker_dist=%.2f" % [gp, best])
	print("[noauth] on_marker=%d/%d (tol=%.1f)" % [on_marker, spawned.size(), TOL])
	print("[noauth] RESULT=%s" % ("PASS" if spawned.size() == 5 and on_marker == 5 else "FAIL"))
	quit(0 if (spawned.size() == 5 and on_marker == 5) else 1)
