extends SceneTree

# Verifies cars despawn by map bounds (not screen visibility) and that the
# population reaches a stable steady state instead of growing without bound.
# Run with a REAL renderer:  godot --path <project> --script res://tests/car_lifetime_test.gd

const GAME := "res://scenes/game.tscn"
const SAMPLE_S := 30.0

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
	await process_frame
	await process_frame

	var objects: Node2D = game.get_node("Objects")
	var timer: Timer = game.get_node("Timer/CarTimer")
	var cam: Camera2D = game.get_node("Objects/stuff/Player/Camera2D")
	var vp: Vector2 = root.get_visible_rect().size
	var vis_w: float = vp.x / cam.zoom.x

	print("[life] viewport=%s zoom=%s visible_world_w=%.1f" % [vp, cam.zoom, vis_w])
	print("[life] visible_world_x=%.1f..%.1f" % [
		cam.global_position.x - vis_w / 2.0, cam.global_position.x + vis_w / 2.0])
	print("[life] timer_wait_time=%.2f autostart=%s" % [timer.wait_time, timer.autostart])
	print("[life] authored_cars_at_load=%d (expect 0)" % _cars(objects).size())

	var probe: Node2D = (game.car_scene.instantiate() as Node2D)
	var speed: float = probe.get("speed")
	var despawn: float = probe.get("DESPAWN_X")
	probe.free()
	print("[life] speed=%.1f px/s despawn_x=%.0f" % [speed, despawn])
	print("[life] cross_time_s=%.1f expected_steady_cars=%.1f" % [
		(despawn * 2.0) / speed, ((despawn * 2.0) / speed) / timer.wait_time])

	var t0 := Time.get_ticks_msec()
	var samples: Array = []
	var last_sample := -1.0
	var max_cars := 0
	while (Time.get_ticks_msec() - t0) / 1000.0 < SAMPLE_S:
		await process_frame
		var el: float = (Time.get_ticks_msec() - t0) / 1000.0
		if el - last_sample >= 5.0:
			last_sample = el
			var n: int = _cars(objects).size()
			max_cars = max(max_cars, n)
			var min_x := INF
			var max_x := -INF
			for c in _cars(objects):
				min_x = min(min_x, (c as Node2D).global_position.x)
				max_x = max(max_x, (c as Node2D).global_position.x)
			samples.append([snappedf(el, 1.0), n, (0.0 if n == 0 else snappedf(min_x, 1.0)), (0.0 if n == 0 else snappedf(max_x, 1.0))])
			print("[life] t=%5.1fs cars=%2d x_range=%s..%s" % [
				el, n, ("n/a" if n == 0 else "%.0f" % min_x), ("n/a" if n == 0 else "%.0f" % max_x)])

	# Cars outside the despawn bound must never survive.
	var out_of_bounds := 0
	for c in _cars(objects):
		if absf((c as Node2D).global_position.x) > despawn + 1.0:
			out_of_bounds += 1

	print("[life] max_cars_seen=%d" % max_cars)
	print("[life] out_of_bounds_cars=%d (expect 0)" % out_of_bounds)
	print("[life] steady_state_ok=%s" % (max_cars <= 20))
	print("[life] RESULT=%s" % ("PASS" if out_of_bounds == 0 and max_cars <= 20 else "FAIL"))
	quit(0 if (out_of_bounds == 0 and max_cars <= 20) else 1)
