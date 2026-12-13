class_name SlotDef
extends Resource

## Unique identifier of this slot within its parent container/part (e.g., "gpu_0", "cpu").
@export var slot_id: String = ""
## Human-readable label shown in tooltips and compatibility messages (e.g., "PCIe x16 Slot 1").
@export var display_name: String = ""
## Any part carrying at least one matching tag is eligible.
@export var accepted_tags: Array[String] = []
## Maximum rack-unit or slot-width size accepted here (e.g., 1, 2, 4).
@export_range(1, 48, 1) var size_u: int = 1
## Optional 1-based rack unit index (0 for non-rack slots).
@export_range(0, 60, 1) var unit_index: int = 0
## Fallback local transform relative to parent when no Blender Empty overrides it.
@export var local_position: Vector3 = Vector3.ZERO
@export var local_rotation_deg: Vector3 = Vector3.ZERO
## Optional Blender Empty name bound automatically during Phase 4 import (e.g., "SOCK_GPU_0").
@export var socket_empty_name: String = ""
## Slot IDs on the same container that must be occupied before installing here (e.g., ["motherboard"]).
@export var required_parent_slots: Array[String] = []
## Whether the container's access panel must be open to install/remove this slot.
@export var requires_panel_open: bool = true
## Whether this slot must be filled for the container to boot.
@export var required_for_boot: bool = false
