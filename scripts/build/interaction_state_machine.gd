class_name InteractionStateMachine
extends RefCounted

enum State {
	IDLE,
	HOVERING,
	CARRYING,
	PLACING,
	ROUTING_CABLE,
	INSPECTING
}

signal state_changed(prev_state: State, new_state: State, context: Dictionary)
signal inspect_stack_changed(active_container: ContainerModel, depth: int)

var current_state: State = State.IDLE
var inspect_stack: Array[ContainerModel] = []
var active_context: Dictionary = {}


static func state_name(s: State) -> StringName:
	match s:
		State.IDLE: return &"idle"
		State.HOVERING: return &"hovering"
		State.CARRYING: return &"carrying"
		State.PLACING: return &"placing"
		State.ROUTING_CABLE: return &"routing_cable"
		State.INSPECTING: return &"inspecting"
		_: return &"unknown"


func can_transition(from_state: State, to_state: State) -> bool:
	if from_state == to_state:
		return true
	match from_state:
		State.IDLE:
			return to_state in [State.HOVERING, State.CARRYING, State.INSPECTING]
		State.HOVERING:
			return to_state in [State.IDLE, State.CARRYING, State.INSPECTING]
		State.CARRYING:
			return to_state in [State.IDLE, State.HOVERING, State.PLACING, State.ROUTING_CABLE, State.INSPECTING]
		State.PLACING:
			return to_state in [State.IDLE, State.HOVERING, State.CARRYING, State.INSPECTING]
		State.ROUTING_CABLE:
			return to_state in [State.IDLE, State.CARRYING, State.INSPECTING]
		State.INSPECTING:
			return to_state in [State.IDLE, State.HOVERING, State.CARRYING, State.PLACING, State.ROUTING_CABLE]
	return false


func transition_to(next_state: State, context: Dictionary = {}) -> bool:
	if not can_transition(current_state, next_state):
		return false
	var prev := current_state
	current_state = next_state
	active_context = context
	if prev != next_state:
		state_changed.emit(prev, next_state, context)
		if GameEvents != null:
			GameEvents.interaction_state_changed.emit(state_name(prev), state_name(next_state))
	return true


func enter_inspect(container: ContainerModel) -> bool:
	if container == null or not can_transition(current_state, State.INSPECTING):
		return false
	if inspect_stack.is_empty() or inspect_stack[inspect_stack.size() - 1] != container:
		inspect_stack.append(container)
	var ok := transition_to(State.INSPECTING, {"container": container})
	if ok:
		inspect_stack_changed.emit(get_active_inspect_container(), inspect_stack.size())
	return ok


func get_active_inspect_container() -> ContainerModel:
	if inspect_stack.is_empty():
		return null
	return inspect_stack[inspect_stack.size() - 1]


func is_inspecting() -> bool:
	return not inspect_stack.is_empty()


## Guarantees FS-4.1: pressing Esc / cancel repeatedly ALWAYS unwinds cleanly to IDLE.
func step_back() -> State:
	match current_state:
		State.ROUTING_CABLE:
			transition_to(State.CARRYING, {"returned_from_routing": true})
		State.PLACING:
			if is_inspecting():
				transition_to(State.INSPECTING, {"container": get_active_inspect_container()})
			else:
				transition_to(State.CARRYING)
		State.CARRYING:
			if is_inspecting():
				transition_to(State.INSPECTING, {"container": get_active_inspect_container()})
			else:
				transition_to(State.IDLE)
		State.INSPECTING:
			if not inspect_stack.is_empty():
				inspect_stack.pop_back()
				inspect_stack_changed.emit(get_active_inspect_container(), inspect_stack.size())
			if inspect_stack.is_empty():
				transition_to(State.IDLE)
			else:
				active_context = {"container": get_active_inspect_container()}
		State.HOVERING:
			transition_to(State.IDLE)
		State.IDLE:
			pass
	return current_state


func force_reset_to_idle() -> void:
	if not inspect_stack.is_empty():
		inspect_stack.clear()
		inspect_stack_changed.emit(null, 0)
	if current_state != State.IDLE:
		var prev := current_state
		current_state = State.IDLE
		active_context = {}
		state_changed.emit(prev, State.IDLE, {})
		if GameEvents != null:
			GameEvents.interaction_state_changed.emit(state_name(prev), state_name(State.IDLE))
