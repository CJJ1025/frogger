extends SceneTree

# Headless self-test for car spawn positions.
# Run: godot --headless --path <project> --script res://tests/car_spawn_test.gd

const GAME := "res://scenes/game.tscn"
const EPS := 0.5
const SPAWNS := 40

func _initialize() -> void:
	_run()

func _run() -> void:
	var game: Node = (load(GAME) as PackedScene).instantiate()
	root.add_child(game)
	# Under `--script` _ready() runs on the first processed frame, and game.gd
	# starts the CarTimer there — stop it only after that frame.
	await process_frame

	var timer: Timer = game.get_node("Timer/CarTimer")
	timer.stop()

	var markers: Array = game.get_node("CarStartPositions").get_children()
	print("[spawn] marker_count=%d" % markers.size())
	var marker_globals: Array = []
	for m in markers:
		var gp: Vector2 = (m as Node2D).global_position
		marker_globals.append(gp)
		print("[spawn] marker=%s local=%s global=%s" % [m.name, (m as Node2D).position, gp])

	var objects: Node2D = game.get_node("Objects")
	var before := objects.get_child_count()
	for i in SPAWNS:
		game.call("_on_car_timer_timeout")
	var cars: Array = []
	for c in objects.get_children():
		if c.scene_file_path.ends_with("car.tscn"):
			cars.append(c)
	print("[spawn] spawns=%d objects_before=%d cars_now=%d" % [SPAWNS, before, cars.size()])

	# Only judge cars created by this test (skip the one authored in game.tscn).
	var fresh: Array = cars.slice(cars.size() - SPAWNS)
	var on_marker := 0
	var off_marker := 0
	var min_x := INF
	var max_x := -INF
	for c in fresh:
		var gp: Vector2 = (c as Node2D).global_position
		min_x = min(min_x, gp.x)
		max_x = max(max_x, gp.x)
		var hit := false
		for mg in marker_globals:
			if gp.distance_to(mg) <= EPS:
				hit = true
				break
		if hit:
			on_marker += 1
		else:
			off_marker += 1
		if off_marker <= 5 and not hit:
			print("[spawn] OFF_MARKER car_global=%s (nearest=%s)" % [gp, _nearest(gp, marker_globals)])
	print("[spawn] on_marker=%d off_marker=%d x_range=%.1f..%.1f" % [on_marker, off_marker, min_x, max_x])

	var map_left: float = -192.0
	var map_right: float = 192.0
	print("[spawn] map_x=%0.1f..%0.1f" % [map_left, map_right])
	print("[spawn] RESULT=%s" % ("PASS" if off_marker == 0 else "FAIL"))
	quit(0 if off_marker == 0 else 1)

func _nearest(p: Vector2, pts: Array) -> Vector2:
	var best: Vector2 = pts[0]
	var bd := p.distance_to(best)
	for q in pts:
		var d: float = p.distance_to(q)
		if d < bd:
			bd = d
			best = q
	return best
