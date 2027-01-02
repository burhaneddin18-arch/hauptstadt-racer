extends Node
## Einstellungen und Bestzeiten, dauerhaft auf dem Gerät gespeichert.

const PATH := "user://spielstand.cfg"
var opt := {
	"track": "tehran", "time": "day", "laps": 3, "difficulty": 0, "car": 0, "control": 0, "auto_gas": false, "assist": true,
	"math": true, "math_level": 0, "quality": 1, "music": 0.55, "sfx": 0.9, "camera": 0,
	"mode": "race", "theme": "buchstaben", "fly_help": true,
}
var best := {}

func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		for k in opt:
			var v = c.get_value("opt", k, opt[k])
			if typeof(v) == typeof(opt[k]):
				opt[k] = v
		best = c.get_value("best", "laps", {})

func store() -> void:
	var c := ConfigFile.new()
	for k in opt:
		c.set_value("opt", k, opt[k])
	c.set_value("best", "laps", best)
	c.save(PATH)

func set_opt(k: String, v: Variant) -> void:
	opt[k] = v
	store()

## Liefert true bei neuer Bestzeit.
func report_lap(track: String, t: float) -> bool:
	if not best.has(track) or t < best[track]:
		best[track] = t
		store()
		return true
	return false

static func fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
