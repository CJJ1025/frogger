extends SceneTree

## Captures the decoration/buildings layout from several player viewpoints.
##
##   godot --path . --script res://tests/decor_shot.gd    (needs a real renderer)
##
## Writes user://decor_<name>.png. Used to eyeball building placement and to
## confirm that the buildings never cover the crossing corridor.

const VIEWS := [
	{ name = "start",     pos = Vector2(-103, 302) },
	{ name = "sidewalk",  pos = Vector2(-103, 190) },
	{ name = "finish",    pos = Vector2(-103, -140) },
	{ name = "left",      pos = Vector2(-160, 250) },
	{ name = "right",     pos = Vector2(140, 250) }
]

func _initialize() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		print("[decor] FAIL null image for %s" % name)
		return
	img.save_png("user://decor_%s.png" % name)
	print("[decor] saved=user://decor_%s.png size=%dx%d" % [name, img.get_width(), img.get_height()])

func _run() -> void:
	await process_frame
	await process_frame
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.get_node("Timer/CarTimer").stop()

	var player: CharacterBody2D = game.get_node("Objects/stuff/Player")
	var cam: Camera2D = player.get_node("Camera2D")
	# Smoothing would blend between viewpoints; shots need the exact framing.
	cam.position_smoothing_enabled = false

	for v in VIEWS:
		player.position = v.pos
		cam.force_update_scroll()
		await _shot(v.name)

	# Whole-map overview with a dedicated camera. Using a separate Camera2D
	# keeps the frog at the start: moving it into the finish area would end the
	# run and stack the result panel over the screenshot.
	var wide := Camera2D.new()
	wide.zoom = Vector2(1.2, 1.2)
	wide.position = Vector2(0, -20)
	wide.limit_left = -10000
	wide.limit_top = -10000
	wide.limit_right = 10000
	wide.limit_bottom = 10000
	game.add_child(wide)
	wide.make_current()
	await _shot("overview")

	paused = false
	print("[decor] done")
	quit(0)
