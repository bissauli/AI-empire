extends Node3D

var garage_world: GarageWorld
var power_thermal_sim: PowerThermalSim
var ai_manager: AIManager
var ollama_bridge: OllamaBridge
var player: PlayerController
var ai_empire_os: AIEmpireOS
var player_hud: PlayerHUD
var pc_workbench_mode: PCWorkbenchMode
var pc_build_overlay: PCBuildOverlay

func _ready() -> void:
	garage_world = GarageWorld.new()
	garage_world.name = "GarageWorld"
	add_child(garage_world)

	power_thermal_sim = PowerThermalSim.new()
	power_thermal_sim.name = "PowerThermalSim"
	add_child(power_thermal_sim)

	ai_manager = AIManager.new()
	ai_manager.name = "AIManager"
	add_child(ai_manager)

	ollama_bridge = OllamaBridge.new()
	ollama_bridge.name = "OllamaBridge"
	add_child(ollama_bridge)

	player = PlayerController.new()
	player.name = "PlayerController"
	player.position = Vector3(0.0, 0.1, 1.6)
	add_child(player)

	ai_empire_os = AIEmpireOS.new()
	ai_empire_os.name = "AIEmpireOS"
	add_child(ai_empire_os)
	ai_empire_os.setup(ai_manager, ollama_bridge)

	player_hud = PlayerHUD.new()
	player_hud.name = "PlayerHUD"
	add_child(player_hud)
	player_hud.setup(player)

	pc_workbench_mode = PCWorkbenchMode.new()
	pc_workbench_mode.name = "PCWorkbenchMode"
	add_child(pc_workbench_mode)
	pc_workbench_mode.setup(player)

	pc_build_overlay = PCBuildOverlay.new()
	pc_build_overlay.name = "PCBuildOverlay"
	add_child(pc_build_overlay)
	pc_build_overlay.setup(player, pc_workbench_mode)

	GameEvents.part_ordered.connect(_on_part_ordered)

func _on_part_ordered(part_id: String) -> void:
	var box := DeliveryBox.new()
	box.part_id = part_id
	var spawn_pos := garage_world.get_delivery_spawn_pos()
	spawn_pos += Vector3(randf_range(-0.35, 0.35), 0.35, randf_range(-0.35, 0.35))
	box.position = spawn_pos
	garage_world.add_child(box)
