extends Control

## Title screen: shows the best survival time and starts the game on a click,
## Space/Enter (ui_accept) or the project's "confirm" action.

const GAME_SCENE := "res://scenes/game.tscn"

@onready var _best_label: Label = $Page/ContentArea/Content/RecordPanel/PanelBox/BestLabel
@onready var _start_button: Button = $Page/ContentArea/Content/RecordPanel/PanelBox/StartButton

var _starting := false


func _ready() -> void:
	UiFont.install()
	_refresh_record()
	_start_button.pressed.connect(_start_game)
	_start_button.grab_focus()


func _refresh_record() -> void:
	if Global.has_best():
		_best_label.text = "最佳时间  %s" % Global.format_time(Global.best_time)
	else:
		_best_label.text = "暂无记录"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("confirm"):
		_start_game()


func _start_game() -> void:
	if _starting:
		return
	_starting = true
	var err := get_tree().change_scene_to_file(GAME_SCENE)
	if err != OK:
		_starting = false
		push_error("Titel: could not open %s (error %d)" % [GAME_SCENE, err])
