extends SceneTree

# Visual check for the HUD and its overlays. Needs a real renderer (no --headless):
#   godot --path <project> --script res://tests/hud_shot.gd
# Writes user://shot_playing.png, shot_pause.png and shot_result.png, and
# prints the measured rects so layout can be judged as numbers too.

const GAME := "res://scenes/game.tscn"

func _initialize() -> void:
	_run()

func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		print("[shot] %s viewport texture was null" % name)
		return
	var path := "user://%s.png" % name
	var err := img.save_png(path)
	print("[shot] %s saved=%s err=%d size=%dx%d" % [
		name, ProjectSettings.globalize_path(path), err, img.get_width(), img.get_height()])

func _run() -> void:
	var game: Node = (load(GAME) as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await create_timer(0.6).timeout

	var hud: Node = game.get_node("HUD")
	# Drive the HUD into a realistic mid-run state instead of showing zeros.
	game.set("elapsed", 12.34)
	hud.call("set_score", 12.34)
	game.call("_lose_life")
	await create_timer(0.25).timeout

	for path in [
		"HUD/TopBar",
		"HUD/TopBar/Row/ScoreBlock/ScoreValue",
		"HUD/TopBar/Row/BestBlock/BestValue",
		"HUD/TopBar/Row/Lives",
		"HUD/TopBar/Row/PauseButton",
	]:
		var c := hud.get_node_or_null(path) as Control
		if c != null:
			print("[shot] rect %-46s pos=%s size=%s" % [path, c.global_position, c.size])

	await _shot("shot_playing")

	game.call("toggle_pause")
	await create_timer(0.25).timeout
	await _shot("shot_pause")

	game.call("toggle_pause")
	await process_frame
	game.set("elapsed", 12.34)
	game.call("_finish", "过关")
	await create_timer(0.25).timeout
	await _shot("shot_result")

	paused = false
	quit(0)
