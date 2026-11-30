extends SceneTree

# Layout probe for the touch pad: prints the rects it computes and saves one PNG
# per viewport shape, so the adaptive sizing can be checked at a phone's aspect
# ratio instead of only at the desktop 1280x774 base size.
#
# Run without --headless (needs a real renderer):
#   godot --path <project> --script res://tests/pad_shot.gd
#
# The pad is hidden on desktop, so the probe forces it visible for the shot. That
# only overrides the visibility flag; the geometry comes from the real
# _apply_layout().

const PAD_SCENE := "res://scenes/ui/touch_pad.tscn"

func _initialize() -> void:
	_run()

func _run() -> void:
	var pad: CanvasLayer = (load(PAD_SCENE) as PackedScene).instantiate()
	root.add_child(pad)
	await process_frame

	pad.get_node("Root/Pad").visible = true
	pad.get_node("Root/FullscreenButton").visible = true

	for vp in [Vector2i(1280, 774), Vector2i(390, 844), Vector2i(844, 390)]:
		root.size = vp
		await process_frame
		pad.call("_apply_layout")
		await process_frame

		var pad_rect: Rect2 = (pad.get_node("Root/Pad") as Control).get_global_rect()
		var up_rect: Rect2 = (pad.get_node("Root/Pad/Up") as Control).get_global_rect()
		var fs_rect: Rect2 = (pad.get_node("Root/FullscreenButton") as Control).get_global_rect()
		var vis: Vector2 = root.get_visible_rect().size
		var scale: float = root.size.x / vis.x if vis.x > 0.0 else 1.0
		print("[pad] vp=%s logical=%s scale=%.3f" % [vp, vis, scale])
		print("[pad]   pad=%s -> %.0f physical" % [pad_rect, pad_rect.size.x * scale])
		print("[pad]   up=%s -> %.0f physical cell" % [up_rect, up_rect.size.x * scale])
		print("[pad]   fs=%s -> %.0f physical" % [fs_rect, fs_rect.size.x * scale])

		await process_frame
		var img := root.get_texture().get_image()
		var path := "user://pad_%dx%d.png" % [vp.x, vp.y]
		img.save_png(path)
		print("[pad] wrote %s (%dx%d)" % [path, img.get_width(), img.get_height()])

	pad.queue_free()
	quit(0)
