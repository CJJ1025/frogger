extends SceneTree

# Headless self-test for the HUD and the run state machine added on top of it.
# Everything here is measured, not eyeballed: node paths, label text, heart
# textures, pause flags and the record file.
# Run: godot --headless --path <project> --script res://tests/hud_test.gd

const GAME := "res://scenes/game.tscn"
const HEART_FULL := "heart_full.png"
const HEART_EMPTY := "heart_empty.png"

var _failures: Array[String] = []

## Resolved at runtime instead of by name: under `--script` this file compiles
## before autoload singletons are registered, so the `Global` identifier is not
## available yet.
var _global: Node

func _initialize() -> void:
	_global = root.get_node("Global")
	_run()

func _check(label: String, actual, expected) -> void:
	var ok := str(actual) == str(expected)
	if not ok:
		_failures.append("%s expected=%s actual=%s" % [label, expected, actual])
	print("[hud] %s=%s (expect %s) %s" % [label, actual, expected, "ok" if ok else "MISMATCH"])

func _new_game() -> Node:
	var game: Node = (load(GAME) as PackedScene).instantiate()
	root.add_child(game)
	# Stop the autostart timer so no car appears during the assertions.
	(game.get_node("Timer/CarTimer") as Timer).stop()
	return game

func _heart_paths(hud: Node) -> Array:
	var out: Array = []
	for heart in hud.get_node("TopBar/Row/Lives").get_children():
		var tex: Texture2D = (heart as TextureRect).texture
		out.append(tex.resource_path.get_file() if tex != null else "none")
	return out

func _run() -> void:
	_global.reset_best()

	# --- HUD starts in a clean, playing state -----------------------------
	var game := _new_game()
	await process_frame

	var hud: Node = game.get_node_or_null("HUD")
	_check("hud_present", hud != null, true)
	if hud == null:
		_finish_test()
		return

	_check("score_text", hud.get_node("TopBar/Row/ScoreBlock/ScoreValue").text, "0.00")
	_check("lives_count", hud.get_node("TopBar/Row/Lives").get_child_count(), 3)
	_check("lives_all_full", _heart_paths(hud), [HEART_FULL, HEART_FULL, HEART_FULL])
	_check("pause_overlay_hidden", hud.get_node("PauseOverlay").visible, false)
	_check("result_overlay_hidden", hud.get_node("ResultOverlay").visible, false)
	_check("best_text_no_record", hud.get_node("TopBar/Row/BestBlock/BestValue").text, "--")
	_check("state_playing", game.get("state"), 0)

	# --- Score formatting through the HUD --------------------------------
	hud.call("set_score", 62.5)
	_check("score_minutes", hud.get_node("TopBar/Row/ScoreBlock/ScoreValue").text, "1:02.50")
	hud.call("set_score", 12.345)
	_check("score_seconds", hud.get_node("TopBar/Row/ScoreBlock/ScoreValue").text, "12.35")

	# --- Losing lives: hearts drain, run ends on the last one ------------
	game.call("_lose_life")
	_check("lives_after_one_hit", game.get("lives"), 2)
	_check("hearts_after_one_hit", _heart_paths(hud), [HEART_FULL, HEART_FULL, HEART_EMPTY])
	_check("still_playing_after_one_hit", game.get("state"), 0)

	game.call("_lose_life")
	_check("lives_after_two_hits", game.get("lives"), 1)
	_check("still_playing_after_two_hits", game.get("state"), 0)

	game.call("_lose_life")
	_check("lives_after_three_hits", game.get("lives"), 0)
	_check("state_result", game.get("state"), 2)
	_check("tree_paused_on_result", paused, true)
	_check("result_overlay_shown", hud.get_node("ResultOverlay").visible, true)
	_check("result_title", hud.get_node("ResultOverlay/Center/Panel/Box/Title").text, "被撞了")
	_check("no_record_on_death", _global.has_best(), false)

	# Esc must not resurrect a finished run.
	game.call("toggle_pause")
	_check("state_still_result", game.get("state"), 2)

	root.remove_child(game)
	game.free()
	paused = false

	# --- Pause toggle on a fresh run -------------------------------------
	var game2 := _new_game()
	await process_frame
	game2.call("toggle_pause")
	_check("paused_state", game2.get("state"), 1)
	_check("tree_paused", paused, true)
	_check("pause_overlay_shown", game2.get_node("HUD/PauseOverlay").visible, true)
	game2.call("toggle_pause")
	_check("resumed_state", game2.get("state"), 0)
	_check("tree_unpaused", paused, false)
	_check("pause_overlay_hidden_again", game2.get_node("HUD/PauseOverlay").visible, false)
	root.remove_child(game2)
	game2.free()

	# --- Winning records the fastest crossing ----------------------------
	_global.reset_best()
	var game3 := _new_game()
	await process_frame
	game3.set("elapsed", 5.0)
	game3.call("_finish", "过关")
	_check("record_saved", _global.best_time, 5.0)
	_check("win_result_title", game3.get_node("HUD/ResultOverlay/Center/Panel/Box/Title").text, "过关")
	_check("new_record_shown", game3.get_node("HUD/ResultOverlay/Center/Panel/Box/NewRecordLabel").visible, true)
	_check("win_final_text", game3.get_node("HUD/ResultOverlay/Center/Panel/Box/FinalLabel").text, "用时  5.00")
	_check("win_best_text", game3.get_node("HUD/TopBar/Row/BestBlock/BestValue").text, "5.00")
	root.remove_child(game3)
	game3.free()
	paused = false

	# A slower crossing must not replace the record.
	var game4 := _new_game()
	await process_frame
	game4.set("elapsed", 9.0)
	game4.call("_finish", "过关")
	_check("record_kept", _global.best_time, 5.0)
	_check("new_record_hidden", game4.get_node("HUD/ResultOverlay/Center/Panel/Box/NewRecordLabel").visible, false)
	root.remove_child(game4)
	game4.free()
	paused = false

	_global.reset_best()
	_finish_test()

func _finish_test() -> void:
	if _failures.is_empty():
		print("[hud] RESULT=PASS")
		quit(0)
		return
	for f in _failures:
		print("[hud] FAILURE %s" % f)
	print("[hud] RESULT=FAIL failures=%d" % _failures.size())
	quit(1)
