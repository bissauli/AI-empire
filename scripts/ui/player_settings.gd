class_name PlayerSettings
extends RefCounted

const SETTINGS_PATH: String = "user://player_prefs.cfg"

var mouse_sensitivity: float = 0.0022
var graphics_quality: int = 1  # 0=Low (WebGL 2), 1=Medium, 2=High
var master_volume: float = 0.8
var tutorial_completed: bool = false


func load_settings(path: String = SETTINGS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", 0.0022)), 0.0005, 0.008)
	graphics_quality = clampi(int(cfg.get_value("graphics", "quality", 1)), 0, 2)
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
	tutorial_completed = bool(cfg.get_value("onboarding", "tutorial_completed", false))
	return true


func save_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("graphics", "quality", graphics_quality)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("onboarding", "tutorial_completed", tutorial_completed)
	return cfg.save(path)


func apply_to_scene(tree: SceneTree, feel: FeelConfig) -> void:
	if feel != null:
		feel.room_mouse_sensitivity = mouse_sensitivity
		match graphics_quality:
			0:
				feel.cable_max_active_sims = 3
			1:
				feel.cable_max_active_sims = 6
			2:
				feel.cable_max_active_sims = 10
	if tree != null and tree.root != null:
		var vp := tree.root.get_viewport()
		if vp != null:
			match graphics_quality:
				0:
					vp.msaa_3d = Viewport.MSAA_DISABLED
				1:
					vp.msaa_3d = Viewport.MSAA_2X
				2:
					vp.msaa_3d = Viewport.MSAA_4X
		if tree.current_scene != null:
			for child in tree.current_scene.get_children():
				if child is DirectionalLight3D:
					var dl := child as DirectionalLight3D
					if dl.light_energy > 0.5:
						dl.shadow_enabled = graphics_quality > 0
	if GameEvents != null:
		GameEvents.ui_settings_changed.emit()
