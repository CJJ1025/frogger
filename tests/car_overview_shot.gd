extends SceneTree

# Visual check for the car spawn fix. Needs a real renderer (no --headless):
#   godot --path <project> --script res://tests/car_overview_shot.gd
# Writes user://car_overview.png and prints the lane occupancy it saw.

const GAME := "res://scenes/game.tscn"
const WARMUP_S := 6.0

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

	await create_timer(WARMUP_S).timeout

	var objects: Node2D = game.get_node("Objects")
	var cars := _cars(objects)
	var lanes := {}
	for c in cars:
		var k := "%.0f" % (c as Node2D).global_position.y
		lanes[k] = int(lanes.get(k, 0)) + 1
	var keys: Array = lanes.keys()
	keys.sort()
	print("[shot] cars=%d lanes=%d" % [cars.size(), keys.size()])
	for k in keys:
		print("[shot] lane_y=%s cars=%d" % [k, lanes[k]])

	# Pull the camera back so the whole road is visible in one frame.
	var cam: Camera2D = game.get_node_or_null("Objects/stuff/Player/Camera2D")
	if cam != null:
		cam.zoom = Vector2(1.2, 1.2)
		cam.position_smoothing_enabled = false
		cam.global_position = Vector2(0, 0)
	await process_frame
	await process_frame

	if DisplayServer.get_name() != "headless":
		await create_timer(0.4).timeout
		var img := root.get_texture().get_image()
		if img != null:
			var err := img.save_png("user://car_overview.png")
			print("[shot] saved=%s err=%d size=%dx%d" % [
				ProjectSettings.globalize_path("user://car_overview.png"), err, img.get_width(), img.get_height()])
		else:
			print("[shot] viewport texture was null")
	else:
		print("[shot] headless: skipping screenshot")

	quit(0)
