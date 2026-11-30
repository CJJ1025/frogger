class_name WebUtil

## Small helpers for the two browser-only affordances: knowing whether the
## player is on a touchscreen, and toggling browser fullscreen.
##
## Everything is guarded so the same code runs on desktop exports and in the
## editor: `is_web()` is false there and the callers simply hide their buttons.

const FULLSCREEN_ICON := preload("res://graphics/ui/icon_expand.png")

## The page is asked directly for its touch capability. `DisplayServer` alone is
## not enough: in a mobile-emulated Chromium it reports no touchscreen even with
## navigator.maxTouchPoints > 0, which would leave phone players without a
## control stick. Both signals are OR-ed, so a real device works whichever one
## the engine gets right.
##
## Only `maxTouchPoints` is consulted on purpose. Media queries such as
## `(pointer: coarse)` would be the textbook "is this a phone" test, but a
## touchscreen laptop reports maxTouchPoints > 0 *and* a fine primary pointer --
## there the stick is unwanted clutter for someone sitting at a keyboard. Rather
## than guess, the pad hides itself as soon as the player presses a key (see
## touch_pad.gd), which needs no unreliable signal here.
const TOUCH_PROBE := "(navigator.maxTouchPoints || 0) > 0"


static func is_web() -> bool:
	return OS.has_feature("web")


## True only in a browser on a device that reports touch support. Desktop
## browsers report false, so the on-screen D-pad stays hidden for mouse players
## who already have a keyboard.
static func is_touch() -> bool:
	if not is_web():
		return false
	if DisplayServer.is_touchscreen_available():
		return true
	return bool(_page_eval(TOUCH_PROBE))


## Runs a JS expression in the page's global scope, or returns null off the web.
## Going through Engine/get_singleton instead of naming JavaScriptBridge keeps
## this file compiling for desktop targets, where that singleton is absent.
static func _page_eval(expression: String):
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	var bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return null
	return bridge.call("eval", expression)


static func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


## True when the canvas is taller than it is wide. Read from the root viewport so
## it works the same in a scene, in a test and before any layout has run.
static func is_portrait() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var canvas: Vector2 = tree.root.get_visible_rect().size
	return canvas.x > 0.0 and canvas.y > canvas.x


## Toggles browser fullscreen and returns the mode it ended up in.
##
## The request only succeeds inside a user gesture (a real click/tap), which is
## why this is called straight from a Button's `pressed` handler and never from
## `_ready()`. On web, DisplayServer maps FULLSCREEN onto the Fullscreen API.
##
## Entering fullscreen is also the only moment a browser will accept an
## orientation lock, so the game asks for landscape right after: a phone that was
## held upright then rotates by itself instead of showing the "turn your phone"
## hint. Both calls are best-effort -- desktop browsers and older mobile ones
## reject them, and the hint covers that case.
static func toggle_fullscreen() -> bool:
	if is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_lock_orientation(false)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_lock_orientation(true)
	return is_fullscreen()


static func _lock_orientation(landscape: bool) -> void:
	if not is_web():
		return
	var script: String = (
		"try { if (screen.orientation && screen.orientation.lock) {"
		+ "  if (" + ("true" if landscape else "false") + ") {"
		+ "    screen.orientation.lock('landscape').catch(function(){});"
		+ "  } else { screen.orientation.unlock(); }"
		+ "} } catch (e) {}")
	_page_eval(script)
