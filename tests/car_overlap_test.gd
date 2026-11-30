extends SceneTree

# Headless self-test: no two cars sharing a lane may overlap.
# The spawn path is driven by hand (fixed step, timer emulated) so the
# measurement is deterministic instead of depending on real-time frames.
# Run: godot --headless --path <project> --script res://tests/car_overlap_test.gd

const GAME := "res://scenes/game.tscn"
const SIM_SECONDS := 60.0
const STEP := 1.0 / 60.0
## Touching bumpers is fine; interpenetration is not.
const TOL := 0.5

func _initialize() -> void:
	_run()

func _cars(objects: Node) -> Array:
	var out: Array = []
	for c in objects.get_children():
		if c is Area2D and c.scene_file_path.ends_with("car.tscn"):
			out.append(c)
	return out

func _len(c: Node) -> float:
	var s := c.get_node_or_null("Sprite2D") as Sprite2D
	if s == null or s.texture == null:
		return 24.0
	return float(s.texture.get_width())

func _run() -> void:
	var game: Node = (load(GAME) as PackedScene).instantiate()
	root.add_child(game)
	# Under `--script` _ready() runs on the first processed frame, and game.gd
	# starts the CarTimer there — stop it only after that frame.
	await process_frame

	var timer: Timer = game.get_node("Timer/CarTimer")
	timer.stop()
	var objects: Node2D = game.get_node("Objects")

	# Drop authored cars so only the spawned population is judged.
	for c in _cars(objects):
		objects.remove_child(c)
		c.queue_free()

	var wait: float = timer.wait_time
	print("[overlap] timer_wait=%.3f sim=%.0fs step=%.4f tol=%.1f" % [wait, SIM_SECONDS, STEP, TOL])

	var next_spawn := 0.0
	var t := 0.0
	var max_cars := 0
	var bad_frames := 0
	var frames := 0
	var worst_pen := 0.0
	var worst_at := "none"
	var max_pair_hits := 0

	while t < SIM_SECONDS:
		t += STEP
		if t >= next_spawn:
			next_spawn += wait
			game.call("_on_car_timer_timeout")

		var cars := _cars(objects)
		for c in cars:
			c.set_process(false)
			c.call("_process", STEP)
			if c.is_queued_for_deletion():
				objects.remove_child(c)
				c.queue_free()
		cars = _cars(objects)
		max_cars = max(max_cars, cars.size())

		var hits := 0
		for i in cars.size():
			var a: Node2D = cars[i]
			for j in range(i + 1, cars.size()):
				var b: Node2D = cars[j]
				if absf(a.position.y - b.position.y) > 1.0:
					continue
				var need: float = (_len(a) + _len(b)) * 0.5
				var pen: float = need - absf(a.position.x - b.position.x)
				if pen > TOL:
					hits += 1
					if pen > worst_pen:
						worst_pen = pen
						worst_at = "t=%.2fs lane_y=%.1f x=%.1f vs %.1f" % [t, a.position.y, a.position.x, b.position.x]
		if hits > 0:
			bad_frames += 1
			max_pair_hits = max(max_pair_hits, hits)
		frames += 1

	var lane_counts := {}
	var keys: Array = []
	for c in _cars(objects):
		var k := "%.0f" % (c as Node2D).position.y
		if not lane_counts.has(k):
			lane_counts[k] = 0
			keys.append(k)
		lane_counts[k] += 1
	keys.sort()

	print("[overlap] frames=%d bad_frames=%d (%.1f%%)" % [frames, bad_frames, 100.0 * float(bad_frames) / maxf(1.0, float(frames))])
	print("[overlap] max_cars=%d max_overlapping_pairs=%d" % [max_cars, max_pair_hits])
	print("[overlap] worst_penetration=%.1fpx at %s" % [worst_pen, worst_at])
	for k in keys:
		print("[overlap] lane_y=%s cars=%d" % [k, lane_counts[k]])
	print("[overlap] RESULT=%s" % ("PASS" if bad_frames == 0 else "FAIL"))
	quit(0 if bad_frames == 0 else 1)
