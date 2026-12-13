class_name PowerThermalSim
extends Node

const AMBIENT_TEMP_C: float = 20.0
const TICK_INTERVAL: float = 0.2

var _accum: float = 0.0

func _process(delta: float) -> void:
	_accum += delta
	if _accum < TICK_INTERVAL:
		return
	var dt: float = _accum
	_accum = 0.0
	_step_sim(dt)

func _step_sim(dt: float) -> void:
	var rigs := get_tree().get_nodes_in_group("pc_rigs")
	var fans := get_tree().get_nodes_in_group("cooling_props")

	var total_watts: float = 0.0
	var total_heat_w: float = 0.0
	var total_cooling_power: float = 0.0
	var any_rig_powered: bool = false
	var active_tf: float = 0.0
	var active_ram: int = 0

	for node in rigs:
		var rig := node as PCRig
		if rig == null:
			continue
		if rig.is_powered and not rig.is_power_energized():
			rig.force_shutdown("Power connection lost!")
			continue
		if rig.is_powered:
			any_rig_powered = true
			var stats: Dictionary = rig.get_stats()
			total_watts += float(stats["total_watts"])
			total_heat_w += float(stats["heat_w"])
			total_cooling_power += float(stats["cooling_power"])
			if rig.is_network_connected():
				active_tf += float(stats["compute_tf"])
				active_ram = maxi(active_ram, int(stats["ram_gb"]))

	for node in fans:
		var fan := node as BoxFanProp
		if fan == null:
			continue
		if fan.is_on and not GameState.breaker_tripped:
			total_watts += fan.watts
			total_cooling_power += fan.cooling_power

	GameState.circuit_current_watts = total_watts
	GameState.active_rig_powered = any_rig_powered
	GameState.active_rig_tf = active_tf
	GameState.active_rig_ram_gb = active_ram

	if total_watts > GameState.circuit_max_watts and not GameState.breaker_tripped:
		GameState.breaker_tripped = true
		for node in rigs:
			var rig := node as PCRig
			if rig != null and rig.is_powered:
				rig.force_shutdown("Circuit breaker tripped!")
		GameState.active_rig_powered = false
		GameState.circuit_current_watts = 0.0
		GameEvents.breaker_state_changed.emit(true, total_watts, GameState.circuit_max_watts)
		GameEvents.notification_pushed.emit(
			"Circuit breaker tripped! Load (%dW) exceeded %dW limit." % [int(total_watts), int(GameState.circuit_max_watts)],
			"error"
		)

	var passive_mult: float = 2.6 if GameState.garage_door_open else 1.0
	var passive_cool: float = (GameState.room_temp_c - AMBIENT_TEMP_C) * 0.08 * passive_mult
	var active_cool: float = (GameState.room_temp_c - AMBIENT_TEMP_C) * (total_cooling_power * 0.0025)
	var heat_rise: float = total_heat_w * 0.012

	GameState.room_temp_c = clampf(
		GameState.room_temp_c + (heat_rise - passive_cool - active_cool) * dt,
		AMBIENT_TEMP_C,
		105.0
	)

	var temp: float = GameState.room_temp_c
	if temp <= 70.0:
		GameState.throttle_factor = 1.0
	else:
		GameState.throttle_factor = clampf(1.0 - ((temp - 70.0) / 25.0) * 0.75, 0.25, 1.0)

	if temp >= 98.0:
		for node in rigs:
			var rig := node as PCRig
			if rig != null and rig.is_powered:
				rig.force_shutdown("Thermal shutdown! Room reached %.1f°C" % temp)
		GameState.active_rig_powered = false

	GameEvents.room_temp_changed.emit(GameState.room_temp_c, GameState.throttle_factor)
