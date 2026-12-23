class_name Quality
extends Node
## Keeps the browser build smooth: after a slow stretch it lowers the image quality one step. If that
## does not raise the frame rate, the graphics card was not the limit (a capped or throttled
## browser), so the step is undone and nothing else is tried.

const TARGET := 50.0
const GAIN := 1.12 ## How much faster a lower level has to be to stay.
const WINDOW := 2.0
const LEVELS: Array[Dictionary] = [
	{"msaa": Viewport.MSAA_2X, "scale": 1.0, "shadows": true},
	{"msaa": Viewport.MSAA_DISABLED, "scale": 0.8, "shadows": true},
	{"msaa": Viewport.MSAA_DISABLED, "scale": 0.6, "shadows": false},
]

var level := 0
var settled := false
var _before := 0.0 ## Frame rate at the previous level, while its replacement is on trial.
var _time := -4.0 ## Loading and shader compilation do not count.
var _frames := 0


func _ready() -> void:
	set_process(OS.has_feature("web"))


func _process(delta: float) -> void:
	# A hidden tab stops the clock; that is not a slow computer.
	if delta > 0.3:
		_time = -1.0
		_frames = 0
		return
	_time += delta
	if _time < 0.0:
		return
	_frames += 1
	if _time >= WINDOW:
		observe(_frames / _time)
		_time = -0.5
		_frames = 0


## Decides on the next level from the frame rate just measured.
func observe(fps: float) -> void:
	if _before > 0.0 and fps < _before * GAIN:
		settled = true
		_before = 0.0
		apply(level - 1)
		return
	_before = 0.0
	if not settled and fps < TARGET and level < LEVELS.size() - 1:
		_before = fps
		apply(level + 1)


func apply(p_level: int) -> void:
	level = p_level
	if not is_inside_tree():
		return
	var view := get_viewport()
	view.msaa_3d = LEVELS[level].msaa
	view.scaling_3d_scale = LEVELS[level].scale
	for light: SpotLight3D in get_tree().root.find_children("*", "SpotLight3D", true, false):
		light.shadow_enabled = LEVELS[level].shadows
