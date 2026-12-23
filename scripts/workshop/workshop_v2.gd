extends Node3D

const FEEL := preload("res://resources/config/default_feel_config.tres")
const GPU_SLOT := "gpu_0"
const REWARD := 120.0
const TRAINING_SECONDS := 8.0
const WALL_ID := "workshop_wall"
const CABLE_ID := "workshop_ac"

enum Step { OPEN, INSTALL, CLOSE, CONNECT, BOOT, TRAIN, RUNNING, CLAIM, PAID }

const INSTRUCTIONS: Array[String] = [
	"Abrí la tapa del servidor para acceder a la ranura PCIe.",
	"Montá la GPU de la mesa en la primera ranura PCIe.",
	"Cerrá la tapa antes de encender el equipo.",
	"Conectá el cable del tomacorriente a la entrada del servidor.",
	"Encendé el servidor. La GPU y la alimentación deben estar listas.",
	"Iniciá el entrenamiento de prueba desde la terminal.",
	"El servidor está procesando el trabajo.",
	"El cliente aceptó el resultado. Ya podés cobrar.",
	"Recibiste $120 por completar el primer contrato.",
]
const ACTIONS: Array[String] = [
	"Abrir servidor", "Instalar GPU", "Cerrar tapa", "Conectar alimentación",
	"Encender servidor", "Iniciar entrenamiento", "Entrenando…", "Cobrar $120",
	"Contrato cobrado",
]

var graph := ConnectionGraph.new()
var server: VSPartActor
var gpu: VSPartActor
var supply: CLPortNode
var coil: CLCableActor
var step := Step.OPEN
var remaining := 0.0

@onready var camera: Camera3D = $Camera
@onready var summary: Label = %Summary
@onready var balance: Label = %Balance
@onready var details: Label = %Details
@onready var action: Button = %Action
@onready var progress: ProgressBar = %Progress
@onready var feedback: Label = %Feedback


func _ready() -> void:
	camera.look_at(Vector3(0.02, 0.82, -0.05))
	LabPropDresser.spawn_prop(self, "prop_lab_workbench.glb", "Workbench", Vector3.ZERO)
	LabPropDresser.spawn_prop(self, "prop_lab_power_panel.glb", "PowerPanel", Vector3(-0.83, 0.82, -0.57))
	server = _spawn_part("server_node_4u_gpu", "workshop_server", Vector3(0.06, 0.80, -0.09))
	gpu = _spawn_part("gpu_varro_apex40", "workshop_gpu", Vector3(0.75, 0.81, 0.05))
	var outlet_data := PartRegistry.get_port_data("port_wall_nema_5_15")
	graph.register_port(WALL_ID, "outlet", outlet_data)
	supply = CLPortNode.new()
	supply.configure(WALL_ID, "outlet", outlet_data, graph)
	supply.position = Vector3(-0.78, 1.02, -0.47)
	add_child(supply)
	coil = CLCableActor.new()
	coil.setup(PartRegistry.get_cable_data("cable_wall_nema_c13_2_0m"), CABLE_ID)
	coil.position = Vector3(-0.55, 0.80, 0.06)
	add_child(coil)
	action.pressed.connect(_perform_action)
	GameEvents.money_changed.connect(_update_balance)
	_update_balance(GameState.money)
	_refresh()


func _spawn_part(part_id: String, instance_id: String, at: Vector3) -> VSPartActor:
	var model := ContainerModel.create(part_id, instance_id)
	model.world_position = at
	var actor := VSPartActor.new()
	actor.setup(model, FEEL, true, graph)
	add_child(actor)
	return actor


func _perform_action() -> void:
	feedback.text = ""
	match step:
		Step.OPEN:
			_set_panel(true, Step.INSTALL)
		Step.INSTALL:
			var result := BuildCommands.InstallPartCommand.new(server.model, GPU_SLOT, gpu.model).execute()
			if _succeeded(result):
				server.attach_child_actor(GPU_SLOT, gpu)
				step = Step.CLOSE
		Step.CLOSE:
			_set_panel(false, Step.CONNECT)
		Step.CONNECT:
			_connect_power()
		Step.BOOT:
			var errors := CompatibilityEngine.diagnose_boot(server.model, server.is_container_energized())
			if errors.is_empty():
				server.model.set_powered(true)
				server.sync_power_visual()
				server.play_power_boot_sequence()
				GameEvents.container_power_changed.emit(server.model.instance_id, true)
				step = Step.TRAIN
			else:
				feedback.text = errors[0]
		Step.TRAIN:
			if server.model.is_powered and server.is_container_energized():
				remaining = TRAINING_SECONDS
				step = Step.RUNNING
			else:
				feedback.text = "El servidor necesita alimentación para entrenar."
		Step.CLAIM:
			step = Step.PAID
			GameState.add_money(REWARD)
	_refresh()


func _set_panel(open: bool, next: Step) -> void:
	if _succeeded(BuildCommands.TogglePanelCommand.new(server.model, open).execute()):
		server.sync_panel_visual()
		step = next


func _connect_power() -> void:
	var inlet := server.ports.get("psu_ac_in") as CLPortNode
	var edge := ConnectionGraph.CableEdge.create(
		CABLE_ID, coil.cable_data.id, supply.container_id, supply.port_id, inlet.container_id, inlet.port_id
	)
	var distance := supply.get_plug_global_position().distance_to(inlet.get_plug_global_position())
	if not _succeeded(BuildCommands.ConnectGraphCableCommand.new(graph, edge, coil.cable_data, distance).execute()):
		return

	var cable := CLCableVisual.new()
	cable.configure(coil.cable_data, FEEL)
	add_child(cable)
	cable.attach_ports(supply, inlet, edge)
	coil.queue_free()
	step = Step.BOOT


func _succeeded(result: CompatibilityResult) -> bool:
	if not result.ok:
		feedback.text = result.reason
	return result.ok


func _process(delta: float) -> void:
	if step != Step.RUNNING:
		return
	remaining = maxf(0.0, remaining - delta)
	progress.value = 1.0 - remaining / TRAINING_SECONDS
	details.text = "Entrenamiento en curso · %d s" % ceili(remaining)
	if remaining == 0.0:
		step = Step.CLAIM
		_refresh()


func _update_balance(amount: float) -> void:
	balance.text = "SALDO  $%s" % String.num(amount, 2)


func _refresh() -> void:
	summary.text = "GPU %s  ·  CA %s  ·  SERVIDOR %s" % [
		"LISTA" if server.model.is_slot_occupied(GPU_SLOT) else "PENDIENTE",
		"LISTA" if server.is_container_energized() else "PENDIENTE",
		"ENCENDIDO" if server.model.is_powered else "APAGADO",
	]
	details.text = INSTRUCTIONS[step]
	action.text = ACTIONS[step]
	action.disabled = step == Step.RUNNING or step == Step.PAID
	progress.visible = step >= Step.RUNNING
	if step == Step.RUNNING:
		progress.value = 0.0
