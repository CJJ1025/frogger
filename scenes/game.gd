extends Node2D

## Game flow. This script is the single owner of run state: the HUD only
## displays what it is told, and the scene file holds no logic.

enum State { PLAYING, PAUSED, RESULT }

const MAX_LIVES := 3

## Where the frog is put on every (re)spawn: the pavement at the bottom.
const START_POSITION := Vector2(-103, 302)

## How far the previous car in a lane must have travelled from its spawn marker
## before that lane may spawn again. Cars are at most 24 px wide, so 70 px
## leaves a clear gap between bumpers instead of stacking two cars on one spot.
const MIN_GAP_PX := 70.0

## Per-lane traffic speed (pixels/second), indexed by the marker's child index.
## Speed is constant WITHIN a lane and never re-rolled per car: two cars sharing
## a lane must move at the same rate or the faster one would rear-end the slower
## one inside a lane, reintroducing the overlap this project just fixed.
const LANE_SPEEDS := [72.0, 108.0, 84.0, 96.0, 66.0, 90.0, 114.0, 78.0, 102.0]

const TITLE_SCENE := "res://scenes/Titel.tscn"

## Seconds of blinking + no-control grace the frog gets after surviving a hit.
## Long enough to read the new position, short enough not to be a free pass.
const MERCY_SECONDS := 1.0

var car_scene: PackedScene = preload("res://scenes/car.tscn")

var state: State = State.PLAYING
var lives: int = MAX_LIVES
## Seconds spent in the current crossing. Only advances while PLAYING.
var elapsed: float = 0.0

## Last car spawned per lane, keyed by Marker2D name. Used to gate re-spawning:
## a lane stays busy until its car has driven clear of the spawn point.
var _lane_last_car := {}
var _leaving := false

@onready var _player: CharacterBody2D = $Objects/stuff/Player
@onready var _hud: CanvasLayer = $HUD
@onready var _touch_pad: CanvasLayer = $TouchPad
@onready var _car_timer: Timer = $Timer/CarTimer
@onready var _music: AudioStreamPlayer = $Music
@onready var _hit_sound: AudioStreamPlayer = $HitSound

func _ready() -> void:
	_hud.pause_pressed.connect(toggle_pause)
	_hud.toggle_pause_requested.connect(toggle_pause)
	_hud.resume_pressed.connect(toggle_pause)
	_hud.restart_pressed.connect(restart)
	_hud.retry_pressed.connect(restart)
	_hud.menu_pressed.connect(back_to_menu)
	_setup_touch_pad()
	# The ogg is imported with loop=false, so loop it here instead of touching
	# the import settings.
	if _music.stream != null and not _music.finished.is_connected(_music.play):
		_music.finished.connect(_music.play)
	_start_run()

## The on-screen pad only makes sense in a browser on a touchscreen; a desktop
## player has a keyboard and would only see clutter. The pad decides its own
## visibility in _ready(), so this only wires the signal.
func _setup_touch_pad() -> void:
	_touch_pad.direction_changed.connect(_on_touch_direction_changed)

func _on_touch_direction_changed(direction: Vector2) -> void:
	_player.set_touch_direction(direction)

func _process(delta: float) -> void:
	# The tree is not paused while PLAYING, so this is the only place the
	# crossing clock advances. Using a Timer here would drift and would keep
	# counting through hit-stop style freezes.
	if state != State.PLAYING:
		return
	elapsed += delta
	_hud.set_score(elapsed)

func _start_run() -> void:
	state = State.PLAYING
	elapsed = 0.0
	lives = MAX_LIVES
	_hud.hide_result()
	_hud.show_pause(false)
	_hud.set_lives(lives, MAX_LIVES)
	_hud.set_score(0.0)
	_hud.refresh_best()
	_player.position = START_POSITION
	# A restart can happen while the previous frog was still blinking (restart
	# from the pause overlay), so clear the mercy state explicitly instead of
	# trusting the timer to have run out.
	_player.start_mercy(0.0)
	_player.set_touch_direction(Vector2.ZERO)
	_touch_pad.set_controls_visible(true)
	_touch_pad.release_all()
	_car_timer.start()

## True when nothing is still sitting on this lane's spawn point.
func _lane_is_free(marker: Marker2D) -> bool:
	var last = _lane_last_car.get(marker.name)
	if last == null:
		return true
	# The car may already be freed (it drove off the map), so there is nothing
	# left to wait for.
	if not is_instance_valid(last) or last.is_queued_for_deletion():
		return true
	return (last as Node2D).global_position.distance_to(marker.global_position) >= MIN_GAP_PX

func _on_car_timer_timeout() -> void:
	if state != State.PLAYING:
		return
	# Only consider lanes whose previous car has already cleared the spawn point.
	# Picking blindly from every marker is what made cars spawn inside each other.
	var free_lanes: Array = []
	for marker in $CarStartPositions.get_children():
		if _lane_is_free(marker as Marker2D):
			free_lanes.append(marker)
	if free_lanes.is_empty():
		return

	var pos_maker: Marker2D = free_lanes.pick_random()
	var car = car_scene.instantiate() as Area2D
	# Set the lane speed BEFORE add_child so it is already correct when the car's
	# _ready() runs.
	var lane_index: int = pos_maker.get_index()
	car.speed = LANE_SPEEDS[lane_index % LANE_SPEEDS.size()]
	# Markers are children of CarStartPositions, which is NOT at the origin,
	# so marker.position is local to that node. Convert the marker's global
	# position into $Objects' local space before assigning it.
	car.position = $Objects.to_local(pos_maker.global_position)
	$Objects.add_child(car)
	_lane_last_car[pos_maker.name] = car
	# The car reports the body it overlapped; the handler decides whether that
	# body was the frog.
	car.body_entered.connect(_on_car_body_entered)

func _on_car_body_entered(body: Node2D) -> void:
	if state != State.PLAYING:
		return
	if body != _player:
		return
	# During the mercy blink the frog sits still on a lane line and must not be
	# charged again by a car that happens to graze it.
	if _player.is_invulnerable():
		return
	_lose_life()

## Marker the frog retreats to after surviving a hit.
##
## The markers sit ON the dashed lane lines -- the one place a car's hitbox is
## authored never to reach -- so parking the frog there cannot chain a second
## hit. The rule is the one the level design implies: among the markers BELOW
## the frog (a larger y, i.e. further back towards the start) take the nearest
## one, so a hit costs one lane of progress instead of the whole run. Only the y
## is taken from the marker; the frog keeps its own x.
##
## The pavement at the very bottom is below every marker, so there is nothing
## behind it there; that case falls back to the nearest marker overall.
func _nearest_rebirth_point(from_y: float) -> Marker2D:
	var best_behind: Marker2D = null
	var best_any: Marker2D = null
	for child in $RebirthPoint.get_children():
		var marker := child as Marker2D
		if marker == null:
			continue
		# RebirthPoint sits at the origin, but compare globally so moving the
		# node in the editor cannot silently skew the pick.
		var marker_y := marker.global_position.y
		if best_any == null or absf(marker_y - from_y) < absf(best_any.global_position.y - from_y):
			best_any = marker
		# Behind = below on screen = larger y. Nearest behind = smallest such y.
		if marker_y <= from_y:
			continue
		if best_behind == null or marker_y < best_behind.global_position.y:
			best_behind = marker
	return best_behind if best_behind != null else best_any

func _lose_life() -> void:
	lives -= 1
	_hud.set_lives(lives, MAX_LIVES)
	# Feedback first, so it still fires on the run-ending hit.
	_hud.flash_damage()
	if _hit_sound.stream != null:
		_hit_sound.play()
	if lives > 0:
		# Surviving a hit costs a life and shoves the frog back one lane line
		# instead of all the way to the pavement: the clock keeps running, so
		# the real penalty is the time lost re-crossing, not the respawn.
		_move_to_rebirth_point()
		return
	_finish("被撞了")

## Snap the frog onto its rebirth marker and give it the mercy window so it
## cannot be charged twice for the same lane while it stands still.
func _move_to_rebirth_point() -> void:
	var marker := _nearest_rebirth_point(_player.global_position.y)
	_player.velocity = Vector2.ZERO
	if marker == null:
		# No markers authored at all: keep the old, always-safe behaviour.
		_player.global_position = START_POSITION
	else:
		_player.global_position = Vector2(_player.global_position.x, marker.global_position.y)
	_player.set_touch_direction(Vector2.ZERO)
	_player.start_mercy(MERCY_SECONDS)

func _on_finish_area_2d_body_entered(body: Node2D) -> void:
	if state != State.PLAYING or body != _player:
		return
	_finish("过关")

## Ends the run either way: the clock stops, the record is updated and the
## result card is shown. `title` only changes the wording.
func _finish(title: String) -> void:
	if state != State.PLAYING:
		return
	state = State.RESULT
	_car_timer.stop()
	_touch_pad.set_controls_visible(false)
	var improved := Global.save_best(elapsed) if title == "过关" else false
	_hud.set_score(elapsed)
	_hud.show_result(title, elapsed, improved)
	get_tree().paused = true

func toggle_pause() -> void:
	match state:
		State.PLAYING:
			state = State.PAUSED
			_hud.show_pause(true)
			_stop_touch_input()
			_touch_pad.set_controls_visible(false)
			get_tree().paused = true
		State.PAUSED:
			state = State.PLAYING
			_hud.show_pause(false)
			_touch_pad.set_controls_visible(true)
			get_tree().paused = false
		_:
			# RESULT already froze the tree; Esc must not resume a finished run.
			pass

## A finger left on the pad must not keep the frog walking while an overlay is
## up: the tree is paused, so the release event may never arrive.
func _stop_touch_input() -> void:
	_player.set_touch_direction(Vector2.ZERO)
	_touch_pad.release_all()

func restart() -> void:
	_leave_to(null)

func back_to_menu() -> void:
	_leave_to(TITLE_SCENE)

## Any scene switch has to clear `paused` first, otherwise the next scene
## inherits a frozen SceneTree.
func _leave_to(path) -> void:
	if _leaving:
		return
	_leaving = true
	_car_timer.stop()
	get_tree().paused = false
	if path == null:
		get_tree().call_deferred("reload_current_scene")
	else:
		get_tree().call_deferred("change_scene_to_file", path)
