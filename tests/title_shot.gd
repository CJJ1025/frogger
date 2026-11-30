extends SceneTree

## Visual + functional check for the title screen.
##
##   godot --path . --script res://tests/title_shot.gd     (needs a real renderer)
##
## Writes:
##   user://title_check.png        -- no saved record
##   user://title_check_record.png -- with a saved record
## and then verifies that pressing "start" really switches to game.tscn.

const TITLE_SCENE := "res://scenes/Titel.tscn"
const GAME_SCENE := "res://scenes/game.tscn"

var _global: Node


func _initialize() -> void:
	_global = root.get_node("Global")
	_run()


func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		print("[title_shot] FAIL null image for %s" % path)
		quit(1)
		return
	var err := img.save_png(path)
	print("[title_shot] saved=%s err=%d size=%dx%d" % [path, err, img.get_width(), img.get_height()])


func _run() -> void:
	# Autoload _ready() (Global.load_best) runs after _initialize() in script
	# mode, so wait one frame before overriding the in-memory record.
	await process_frame
	await process_frame
	_global.set("best_time", 0.0)

	var node: Node = load(TITLE_SCENE).instantiate()
	root.add_child(node)
	await process_frame
	await process_frame

	var btn := node.get_node_or_null("Page/ContentArea/Content/RecordPanel/PanelBox/StartButton")
	var best := node.get_node_or_null("Page/ContentArea/Content/RecordPanel/PanelBox/BestLabel")
	if btn == null or best == null:
		print("[title_shot] FAIL missing StartButton/BestLabel")
		quit(1)
		return
	print("[title_shot] no_record.text=[%s]" % best.text)
	await _shot("user://title_check.png")

	_global.set("best_time", 62.34)
	node.call("_refresh_record")
	print("[title_shot] with_record.text=[%s]" % best.text)
	await _shot("user://title_check_record.png")

	# Functional: the focused button must really load the game scene.
	node.call("_start_game")
	for i in 4:
		await process_frame
	var scene := current_scene
	var path := ""
	if scene != null:
		path = scene.scene_file_path
	print("[title_shot] after_start scene=[%s] expected=[%s]" % [path, GAME_SCENE])

	if path != GAME_SCENE:
		print("[title_shot] FAIL did not switch to the game scene")
		quit(1)
		return

	if paused:
		paused = false
	print("[title_shot] PASS")
	quit(0)
