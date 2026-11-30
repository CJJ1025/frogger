extends Node

## Durable progression, shared by every scene through the Global autoload.
##
## The record is the FASTEST crossing of the road, measured in seconds. That
## direction matters: a longest-survival score can be farmed by standing still
## on the pavement, while a fastest-crossing record cannot. 0.0 is the "no run
## recorded yet" sentinel because a real crossing always takes more than zero
## seconds.

const SAVE_PATH := "user://save.cfg"

## Best (fastest) crossing time in seconds. 0.0 means "no record".
var best_time: float = 0.0

func _ready() -> void:
	load_best()

## Read the record from disk. A missing or corrupt file simply means "no
## record", so a first launch never fails loudly.
func load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		best_time = 0.0
		return
	best_time = maxf(0.0, float(cfg.get_value("progress", "best_time", 0.0)))

## Store a crossing if it is faster than the current record.
## Returns true only when the record actually improved.
func save_best(time: float) -> bool:
	if time <= 0.0:
		return false
	if best_time > 0.0 and time >= best_time:
		return false
	best_time = time
	_write()
	return true

func reset_best() -> void:
	best_time = 0.0
	_write()

func _write() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_time", best_time)
	cfg.save(SAVE_PATH)

func has_best() -> bool:
	return best_time > 0.0

## "12.34" or "1:02.34" — used by the HUD, the title screen and the result card.
func format_time(seconds: float) -> String:
	var t := maxf(0.0, seconds)
	var minutes: int = int(t / 60.0)
	var rest := fmod(t, 60.0)
	if minutes > 0:
		return "%d:%05.2f" % [minutes, rest]
	return "%.2f" % rest
