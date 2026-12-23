extends Node

# Balance and player settings
@warning_ignore("unused_signal")
signal money_changed(new_amount: float)
@warning_ignore("unused_signal")
signal input_bindings_changed()
@warning_ignore("unused_signal")
signal ui_settings_changed()

# Interaction and construction
@warning_ignore("unused_signal")
signal interaction_state_changed(prev_state: StringName, new_state: StringName)
@warning_ignore("unused_signal")
signal part_picked_up(part_id: String, instance_id: String)
@warning_ignore("unused_signal")
signal part_placed(part_id: String, instance_id: String, world_pos: Vector3)
@warning_ignore("unused_signal")
signal slot_part_attached(container_id: String, slot_id: String, part_id: String)
@warning_ignore("unused_signal")
signal slot_part_detached(container_id: String, slot_id: String, part_id: String)
@warning_ignore("unused_signal")
signal slot_attach_rejected(container_id: String, slot_id: String, part_id: String, reason: String)
@warning_ignore("unused_signal")
signal command_history_changed(can_undo: bool, can_redo: bool, undo_label: String, redo_label: String)

# Connections and power
@warning_ignore("unused_signal")
signal cable_connected(cable_id: String, from_port_id: String, to_port_id: String)
@warning_ignore("unused_signal")
signal cable_disconnected(cable_id: String, from_port_id: String, to_port_id: String)
@warning_ignore("unused_signal")
signal container_power_changed(container_id: String, powered: bool)

# Player feedback. Audio requests remain unconsumed until Phase 6 Step 9.
@warning_ignore("unused_signal")
signal notification_pushed(message: String, severity: String)
@warning_ignore("unused_signal")
signal vfx_requested(event_name: StringName, world_pos: Vector3, color: Color)
@warning_ignore("unused_signal")
signal sfx_requested(event_name: StringName, world_pos: Vector3, is_spatial: bool, pitch_scale: float)

# Compatibility contract checked by verify_phase2. No current gameplay emitters.
@warning_ignore("unused_signal")
signal rig_updated(rig_id: String, stats: Dictionary)
@warning_ignore("unused_signal")
signal part_ordered(part_id: String)
@warning_ignore("unused_signal")
signal build_mode_requested(rig_node: Node)
@warning_ignore("unused_signal")
signal hover_target_changed(target: Node, prompt: String, warning_text: String)
