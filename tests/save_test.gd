extends SceneTree

# Headless self-test for the save / best-time system in scenes/global.gd.
# Run: godot --headless --path <project> --script res://tests/save_test.gd
#
# Contract under test (fastest crossing wins; SMALLER seconds are better):
#   best_time == 0.0 means "no record".
#   save_best(t) returns true only when t > 0 and (best_time <= 0.0 or t < best_time).
#
# Coverage:
#   1  first launch, no record        (file deleted -> has_best()==false)
#   2  first stored run               (save_best(12.5) -> true)
#   3  a FASTER run replaces it       (save_best(8.0)  -> true,  best == 8.0)
#   4  a slower run is rejected       (save_best(9.0)  -> false, best stays 8.0)
#   5  an equal run is rejected       (save_best(8.0)  -> false)
#   6  non-positive runs rejected     (0.0 and -3.0 -> false, best stays 8.0)
#   7  persisted value + reload       (ConfigFile on disk == 5.0, load_best() == 5.0)
#   8  corrupt file tolerance         (garbage text -> load_best() == 0.0, no crash)
#   9  format_time formatting         (0.00 / 12.35 / 1:02.50 / 2:05.00)
#  10  cleanup                        (reset_best() leaves a clean save)
#
# Exit code: 0 = every check passed, 1 = at least one failed.

const SAVE_PATH := "user://save.cfg"

var failures: Array = []
var checks := 0
var g: Node = null
var mode := ""

func _initialize() -> void:
	_run()

func _run() -> void:
	# Let the SceneTree finish setting itself up so autoloads (if any) exist.
	await process_frame
	await process_frame

	_resolve_global()
	print("[save] mode=%s" % mode)
	print("[save] save_path=%s" % ProjectSettings.globalize_path(SAVE_PATH))

	_test_first_launch()
	_test_first_save()
	_test_save_faster()
	_test_reject_slower()
	_test_reject_equal()
	_test_reject_non_positive()
	_test_persist_and_reload()
	_test_corrupt_tolerance()
	_test_format_time()
	_test_cleanup()

	if failures.is_empty():
		print("[save] checks=%d failed=0" % checks)
		print("[save] RESULT=PASS")
		quit(0)
	else:
		print("[save] failed_checks=%d names=%s" % [failures.size(), ", ".join(failures)])
		print("[save] RESULT=FAIL")
		quit(1)

# ---------------------------------------------------------------------------
# Resolve the object under test: prefer the Global autoload when it is really
# present, otherwise instantiate scenes/global.gd directly (its _ready does not
# run outside the tree, so load_best() is called by hand).
# ---------------------------------------------------------------------------
func _resolve_global() -> void:
	var autoload := root.get_node_or_null("Global")
	if autoload != null and autoload.has_method("save_best") and autoload.has_method("load_best"):
		g = autoload
		mode = "autoload Global found at %s" % g.get_path()
		g.load_best()
		return
	var script: GDScript = load("res://scenes/global.gd")
	if script == null:
		print("[save] ERROR cannot load res://scenes/global.gd")
		print("[save] RESULT=FAIL")
		quit(1)
		return
	g = script.new()
	mode = "autoload Global NOT available -> preload(global.gd).new() (manual load_best)"
	g.load_best()  # _ready() never runs for a node outside the SceneTree

func check(name: String, ok: bool, expected: String, actual: String) -> void:
	checks += 1
	if ok:
		print("[save] PASS %s expected=%s actual=%s" % [name, expected, actual])
	else:
		failures.append(name)
		print("[save] FAIL %s expected=%s actual=%s" % [name, expected, actual])

func num(v: float) -> String:
	return "%.4f" % v

func best() -> float:
	return float(g.get("best_time"))

func set_best(v: float) -> void:
	g.set("best_time", v)

# 1 -- first launch with no save file: no record, best_time 0.0.
func _test_first_launch() -> void:
	print("[save] --- 1 first launch, no record ---")
	var abs_path := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		var err := DirAccess.remove_absolute(abs_path)
		print("[save] removed existing save err=%d path=%s" % [err, abs_path])
	else:
		print("[save] no existing save at %s" % abs_path)
	g.reset_best()
	print("[save] after reset_best: best_time=%s file_exists=%s" % [num(best()), str(FileAccess.file_exists(SAVE_PATH))])
	check("1.reset.has_best_false", not g.has_best(), "false", str(g.has_best()))
	check("1.reset.best_time_zero", is_equal_approx(best(), 0.0), "0.0", num(best()))

# 2 -- the first finished crossing becomes the record.
func _test_first_save() -> void:
	print("[save] --- 2 store the first run (12.5) ---")
	var accepted: bool = g.save_best(12.5)
	print("[save] save_best(12.5)=%s best_time=%s has_best=%s" % [str(accepted), num(best()), str(g.has_best())])
	check("2.first.return_true", accepted == true, "true", str(accepted))
	check("2.first.best_time_12.5", is_equal_approx(best(), 12.5), "12.5", num(best()))
	check("2.first.has_best_true", g.has_best() == true, "true", str(g.has_best()))

# 3 -- a FASTER run (smaller seconds) must replace the record.
func _test_save_faster() -> void:
	print("[save] --- 3 save a faster run (8.0) ---")
	var accepted: bool = g.save_best(8.0)
	print("[save] save_best(8.0)=%s best_time=%s" % [str(accepted), num(best())])
	check("3.faster.return_true", accepted == true, "true", str(accepted))
	check("3.faster.best_time_8.0", is_equal_approx(best(), 8.0), "8.0", num(best()))

# 4 -- a slower run must never overwrite the faster record.
func _test_reject_slower() -> void:
	print("[save] --- 4 reject a slower run (9.0) ---")
	var accepted: bool = g.save_best(9.0)
	print("[save] save_best(9.0)=%s best_time=%s" % [str(accepted), num(best())])
	check("4.slower.return_false", accepted == false, "false", str(accepted))
	check("4.slower.best_unchanged", is_equal_approx(best(), 8.0), "8.0", num(best()))

# 5 -- an equal run is not an improvement.
func _test_reject_equal() -> void:
	print("[save] --- 5 reject an equal run (8.0) ---")
	var accepted: bool = g.save_best(8.0)
	print("[save] save_best(8.0)=%s best_time=%s" % [str(accepted), num(best())])
	check("5.equal.return_false", accepted == false, "false", str(accepted))
	check("5.equal.best_unchanged", is_equal_approx(best(), 8.0), "8.0", num(best()))

# 6 -- zero and negative times are not records.
func _test_reject_non_positive() -> void:
	print("[save] --- 6 reject non-positive runs (0.0, -3.0) ---")
	var zero: bool = g.save_best(0.0)
	print("[save] save_best(0.0)=%s best_time=%s" % [str(zero), num(best())])
	check("6.zero.return_false", zero == false, "false", str(zero))
	check("6.zero.best_unchanged", is_equal_approx(best(), 8.0), "8.0", num(best()))
	var negative: bool = g.save_best(-3.0)
	print("[save] save_best(-3.0)=%s best_time=%s" % [str(negative), num(best())])
	check("6.negative.return_false", negative == false, "false", str(negative))
	check("6.negative.best_unchanged", is_equal_approx(best(), 8.0), "8.0", num(best()))

# 7 -- the value really reaches disk, and load_best() reads it back.
func _test_persist_and_reload() -> void:
	print("[save] --- 7 persist 5.0 and reload ---")
	var accepted: bool = g.save_best(5.0)
	print("[save] save_best(5.0)=%s best_time=%s" % [str(accepted), num(best())])
	check("7.save5.return_true", accepted == true, "true", str(accepted))
	check("7.save5.best_time", is_equal_approx(best(), 5.0), "5.0", num(best()))

	var cfg := ConfigFile.new()
	var load_err := cfg.load(SAVE_PATH)
	print("[save] ConfigFile.load(%s)=%d" % [SAVE_PATH, load_err])
	check("7.disk.config_load_ok", load_err == OK, "0 (OK)", str(load_err))
	var stored := float(cfg.get_value("progress", "best_time", -1.0))
	print("[save] disk progress/best_time=%s" % num(stored))
	check("7.disk.stored_5.0", is_equal_approx(stored, 5.0), "5.0", num(stored))

	set_best(0.0)
	print("[save] forced in-memory best_time=0.0, calling load_best()")
	g.load_best()
	print("[save] load_best() -> best_time=%s" % num(best()))
	check("7.reload.best_time_5.0", is_equal_approx(best(), 5.0), "5.0", num(best()))

# 8 -- garbage in the save file must degrade to "no record", not crash.
func _test_corrupt_tolerance() -> void:
	print("[save] --- 8 corrupt file tolerance ---")
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		check("8.corrupt.write_open", false, "FileAccess", "null")
		return
	f.store_string("not a config file")
	f.flush()
	f = null
	print("[save] wrote garbage to %s" % SAVE_PATH)
	g.load_best()
	print("[save] load_best() on garbage -> best_time=%s has_best=%s" % [num(best()), str(g.has_best())])
	check("8.corrupt.best_time_zero", is_equal_approx(best(), 0.0), "0.0", num(best()))
	check("8.corrupt.has_best_false", not g.has_best(), "false", str(g.has_best()))

# 9 -- format_time output contract.
func _test_format_time() -> void:
	print("[save] --- 9 format_time ---")
	var cases := [
		[0.0, "0.00"],
		[12.345, "12.35"],
		[62.5, "1:02.50"],
		[125.0, "2:05.00"],
	]
	for c in cases:
		var seconds: float = c[0]
		var expected: String = c[1]
		var got: String = g.format_time(seconds)
		print("[save] format_time(%s)=%s" % [num(seconds), got])
		check("9.format_time(%s)" % num(seconds), got == expected, expected, got)

# 10 -- leave a clean save behind so the test does not pollute a real record.
func _test_cleanup() -> void:
	print("[save] --- 10 cleanup ---")
	g.reset_best()
	print("[save] cleanup reset_best() -> best_time=%s has_best=%s" % [num(best()), str(g.has_best())])
	check("10.cleanup.best_time_zero", is_equal_approx(best(), 0.0), "0.0", num(best()))
	check("10.cleanup.has_best_false", not g.has_best(), "false", str(g.has_best()))
	var cfg := ConfigFile.new()
	var load_err := cfg.load(SAVE_PATH)
	var stored := float(cfg.get_value("progress", "best_time", -1.0))
	print("[save] cleanup disk progress/best_time=%s load_err=%d" % [num(stored), load_err])
	check("10.cleanup.disk_zero", load_err == OK and is_equal_approx(stored, 0.0), "0.0", num(stored))
