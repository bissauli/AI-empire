class_name Sfx
extends Node
## Short interface and workshop sounds. The recordings in assets/audio are the game's sounds.

const ROOT := "res://assets/audio/"
const SOUNDS := { ## name -> recordings; one is picked at random
	"pickup": ["build/pickup_generic_01", "build/pickup_generic_02", "build/pickup_generic_03"],
	"seat": ["build/snap_battery_in"], "remove": ["build/remove_battery_out"],
	"shelve": ["build/impact_wood_01", "build/impact_wood_02"], "plug": ["build/rotate_click"],
	"slide_out": ["build/drawer_open"], "slide_in": ["build/chassis_slide_in"],
	"power_on": ["power/switch_on"], "power_off": ["power/switch_off"], "breaker": ["power/breaker_lever_down"],
	"door": ["build/panel_slide_open"], "click": ["ui/ui_click"],
	"error": ["ui/negative_beep"], "success": ["ui/positive_beep"], "done": ["ui/granted_beep"],
	"voice": ["ui/ui_select_01", "ui/ui_select_02"], "hire": ["ui/code_granted"], "wipe": ["build/impact_wood_01"],
	"step": ["footsteps/footstep_concrete_01", "footsteps/footstep_concrete_02", "footsteps/footstep_concrete_03"],
}
const VOICES := 8
const VOICE_DB := -17.0

static var _host: Sfx
static var volume := 1.0 ## The player's, from 0 (silent) to 1.

var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	_host = self
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_players.append(voice)


func _exit_tree() -> void:
	if _host == self:
		_host = null


## One syllable of someone's voice.
static func voice(pitch: float, volume_db: float = VOICE_DB) -> void:
	play("voice", volume_db, pitch * randf_range(0.92, 1.12))


static func play(sound: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if _host == null or volume <= 0.0:
		return
	var voice := _host._players[_host._next]
	_host._next = (_host._next + 1) % VOICES
	voice.stream = load("%s%s.ogg" % [ROOT, (SOUNDS[sound] as Array).pick_random()])
	voice.volume_db = volume_db + linear_to_db(volume)
	voice.pitch_scale = pitch * randf_range(0.96, 1.05)
	voice.play()
