extends CharacterBody2D

var direction:Vector2=Vector2.ZERO
var speed:int=100
var p:bool=false

## Direction coming from the on-screen D-pad. Zero means "no touch input", in
## which case the keyboard is polled as usual. This is a plain override rather
## than an InputMap action because injecting actions from a Control would fight
## with the real key state on the next frame.
var touch_direction:Vector2=Vector2.ZERO
var touch_active:bool=false

## Mercy state, driven by game.gd after a hit. While `movement_locked` is true
## the frog ignores both the keyboard and the on-screen stick, and while
## `invulnerable` is true a car entering its hitbox is ignored -- without that
## the "blink" would just re-collect the same lane and chain the run to death.
var movement_locked:bool=false
var invulnerable:bool=false

## Half of the blink cycle: alpha flips every BLINK_PERIOD seconds.
const BLINK_PERIOD := 0.16
## Seconds of blink still to run. Counted in _process so it freezes on pause.
var _blink_left:float=0.0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$AnimatedSprite2D.play("down")


## Called by the game when the touch pad is pressed or released.
func set_touch_direction(value:Vector2) -> void:
	touch_active = value != Vector2.ZERO
	touch_direction = value


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta: float) -> void:
	# Mercy window: stand still and drop the animation back to its idle frame so
	# the frog does not slide off the rebirth marker while it blinks.
	if movement_locked:
		direction = Vector2.ZERO
		velocity = Vector2.ZERO
		animation()
		return

	direction = touch_direction if touch_active else Input.get_vector("left","right","up","down");
	velocity=direction*speed;
	animation()
	move_and_slide()


## Mercy timer and blink. Runs in _process rather than _physics_process so that
## pausing the tree (state == PAUSED keeps HUD alive) freezes it too, and so the
## alpha flip is smooth at the display rate.
func _process(delta: float) -> void:
	if _blink_left <= 0.0:
		return
	_blink_left -= delta
	var on := int(_blink_left / BLINK_PERIOD) % 2 == 0
	modulate.a = 1.0 if on else 0.2
	if _blink_left <= 0.0:
		# Always end fully visible: leaving the frog half-transparent after a
		# mercy window would look like a bug and hurt readability on the road.
		modulate.a = 1.0
		movement_locked = false
		invulnerable = false


## Start the post-hit mercy window: `duration` seconds of blinking, no control
## and no collisions. Called by game.gd right after it moves the frog onto its
## rebirth marker.
func start_mercy(duration: float) -> void:
	_blink_left = maxf(duration, 0.0)
	movement_locked = _blink_left > 0.0
	invulnerable = movement_locked
	# A run restart calls this with 0.0; clearing the alpha here makes sure a
	# mercy window that was cut short cannot leave the frog invisible.
	if _blink_left <= 0.0:
		modulate.a = 1.0


## True while a car should be ignored. game.gd asks this before charging a life.
func is_invulnerable() -> bool:
	return invulnerable


func animation():
	if direction:
		$AnimatedSprite2D.flip_h=direction.x>0
		if direction.x!=0:
			$AnimatedSprite2D.animation='left'
		else:
			$AnimatedSprite2D.animation='up'if direction.y<0 else 'down'
	else: 
		$AnimatedSprite2D.frame=0;
		
