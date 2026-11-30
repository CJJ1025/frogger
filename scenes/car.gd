extends Area2D

## Despawn threshold in global pixels. The map is 384 px wide (x: -192..192),
## so 220 leaves a small margin past the edge.
const DESPAWN_X := 220.0

## Pixels per second. This is multiplied by delta in _process, so it is a
## per-SECOND speed, not per-frame. It used to be 2, i.e. 2 px/s, which meant
## a car needed 192 s to cross the 384 px map.
var speed: float = 80.0

var direction: Vector2 = Vector2.LEFT

var colors=[
	preload("res://graphics/cars/green.png"),
	preload("res://graphics/cars/red.png"),
	preload("res://graphics/cars/yellow.png")
	]

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Cars spawned on the left half drive right; the right half drives left.
	# Use global_position: `position` is local to the parent, which may be offset.
	if global_position.x < 0:
		direction = Vector2.RIGHT
		$Sprite2D.flip_h = true
	$Sprite2D.texture=colors.pick_random()

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	position += direction * speed * delta
	# Despawn by map bounds rather than by screen visibility. A car that spawns
	# outside the camera view never emits screen_exited, so a visibility-based
	# check would leave it alive forever and cars would pile up without bound.
	if global_position.x < -DESPAWN_X or global_position.x > DESPAWN_X:
		queue_free()
