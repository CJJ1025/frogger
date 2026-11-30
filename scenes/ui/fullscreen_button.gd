extends Button

## Self-contained browser fullscreen toggle. Lives in its own scene because both
## the title screen and the in-game touch pad need one, and the logic is identical.
##
## Hidden outside the browser: a desktop window has nothing meaningful to toggle,
## and F11 is the platform's own shortcut.

func _ready() -> void:
	visible = WebUtil.is_web()
	if not visible:
		return
	pressed.connect(_on_pressed)
	# The Fullscreen API only grants a request made from inside a user gesture,
	# which a Button's `pressed` signal is. Never call toggle from _ready().
	tooltip_text = "全屏"


func _on_pressed() -> void:
	WebUtil.toggle_fullscreen()
