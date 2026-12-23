# ASSET_PIPELINE.md — Blender → Godot 4 (Web / GL Compatibility)

> **Goal:** Any new PC part, server blade, rack, or cable exported from Blender drops into Godot and works in-game **with zero manual node fixing and zero code changes**.

---

The workshop uses the existing lab workbench and power panel props. Its server and GPU load through `PartAssetLoader` using the visuals selected by their `PartData` definitions.

## 1. Units, Orientation & Transforms

- **Scale:** `1 Blender unit = 1 meter` (Scene Units = Metric, Unit Scale = `1.0`).
- **Apply Transforms:** Always run `Ctrl + A → All Transforms` before exporting so every object has `Scale = (1, 1, 1)` and clean rotation.
- **Up & Forward Axes:**
  - Godot uses **`+Y` Up**.
  - Front of racks, server chassis, and PC cases faces **`+Z`** (rear I/O and power ports face **`-Z`**).
  - Blender's glTF 2.0 exporter handles `+Y Up` automatically when the **+Y Up** option is checked.

---

## 2. Origin Rules per Part Type

| Part Type | Origin Placement | Why |
| :--- | :--- | :--- |
| **42U Rack / Server Chassis / PC Case / Coiled Cable** | **Bottom-Center** `(0, 0, 0)` | Rests flush on the floor, workbench, or rack U-rail without floating or sinking. |
| **Internal Parts (GPU, CPU, RAM, PSU, Fan, Cooler, SSD, Mobo)** | **Mount Point / Geometric Center** | Matches the parent container's `SOCK_*` Empty transform directly. |

---

## 3. File Naming Convention

Name exported files:
```text
part_<category>_<name>_<variant>.glb
```
Examples:
- `part_gpu_varro_apex40_v1.glb`
- `part_chassis_server_4u_v1.glb`
- `part_rack_corbel_n4_v1.glb`
- `part_cable_power_std_v1.glb`

Place `.glb` files under `res://assets/models/` (or `res://assets/models/<category>/`).

---

## 4. Blender Empty & Node Prefix Conventions (Auto-Read by Godot)

Godot's `PartImportPostProcessor` and `PartAssetLoader` automatically read node names with these prefixes:

| Prefix / Suffix | Blender Object Type | What Godot Does Automatically |
| :--- | :--- | :--- |
| `SOCK_<slot_id>` | **Empty** (Plain Axes / Arrows) | Snap transform for `BuildSlot` (matches `SlotDef.socket_empty_name`, e.g. `SOCK_GPU_0`). |
| `PORT_<connector_id>` | **Empty** | Cable plug position & facing for `CLPortNode` (matches `ConnectorDef.socket_empty_name`, e.g. `PORT_PWR_IN`). |
| `SCREW_<id>` | **Empty** | Fastener anchor point (used for Phase 5 screw animations). |
| `PANEL_<id>` | **Mesh / Empty** | Removable access lid or side panel (`_access_panel_node`). |
| `LED_POWER` / `LED_<id>` | **Mesh** (emissive material) | Status indicator controlled by power state. **Never export real Blender lights!** |
| `FAN_<id>` | **Mesh** | Automatically tagged to spin when powered on. |
| `COL_<name>` | **Low-poly Mesh** | Converted into `CollisionShape3D` under `AssetColliders` and hidden from rendering. |
| `<mesh>_LOD0` / `_LOD1` / `_LOD2` | **Mesh** | Auto-assigned WebGL-friendly visibility ranges: `LOD0` (`0–6m`), `LOD1` (`6–15m`), `LOD2` (`15–40m`). |

---

## 5. glTF 2.0 Export Settings (Blender)

In Blender (`File → Export → glTF 2.0 (.glb/.gltf)`):
1. **Format:** `glTF Binary (.glb)`
2. **Include:** Selected Objects (or Active Collection), **Punctual Lights = OFF**
3. **Transform:** **`+Y Up` = ON**
4. **Data → Mesh:** Apply Modifiers = ON, Normals = ON, UVs = ON
5. **Material:** Materials = Export, Images = Automatic (keep textures `<= 1024×1024`, or `2048×2048` for a shared trim sheet)
6. **Compression:** Leave Draco **OFF** unless tested with WebGL 2 export.

---

## 6. Materials & WebGL 2 Performance Budgets

Because this project targets **GL Compatibility (WebGL 2)** in the browser:
- **Shared PBR palette / trim sheets:** Reuse a small shared material set (`metal_dark`, `pcb_matte`, `plastic_abs`, `copper_heatsink`, `emissive_led`).
- **Max unique materials per part:** `<= 4`
- **Max sub-meshes per part:** `<= 12` (merge static chassis/heatsink geometry in Blender!)
- **No real `Light3D` nodes inside parts:** Use emissive materials on `LED_*` meshes only.

---

## 7. Zero-Code New Part Workflow

1. Export `part_<category>_<name>_<variant>.glb` from Blender into `res://assets/models/`.
2. In Godot's **Import** dock for that `.glb`, set **Import Script** → `res://scripts/build/part_import_post_processor.gd` and click **Reimport** (check Console for any `PartAssetValidator` warnings).
3. Duplicate an existing `.tres` in `res://resources/parts/<category>/`, update `id`, `display_name`, tags, stats, set `visual_scene_path` to the `.glb`, and enable **`use_glb_visual = true`**.
4. Done! `PartRegistry` auto-discovers the `.tres` on startup and `VSPartActor` wires sockets, ports, colliders, lid, LEDs, and fans automatically.

---

## 8. Asset Import Checklist

- [ ] Filename follows `part_<category>_<name>_<variant>.glb`
- [ ] `Ctrl + A → All Transforms` applied (`Scale = 1, 1, 1`)
- [ ] Origin follows Section 2 (Bottom-Center for containers, Mount-Center for internal parts)
- [ ] Front faces `+Z`, rear ports face `-Z`
- [ ] `SOCK_*` and `PORT_*` Empties match `SlotDef` / `ConnectorDef` names
- [ ] Low-poly `COL_*` collision mesh included
- [ ] `<= 4` materials, `<= 12` sub-meshes, `0` real `Light3D` nodes
- [ ] Reimported with `PartImportPostProcessor` and `PartAssetValidator` passed with `0` errors
## Inspect rack channels

Keep the rack rear at local -Z. The virtual rear channels follow PartData.bounds_offset and bounds_size, with rack_channel_clearance_m outside the rear and side faces. No additional GLB markers are required. Guides use world coordinates in meters.
## Placement origin contract

For horizontal placement the ghost and final actor use the same authored lower bound, bounds_offset.y minus half of bounds_size.y. Author centered components and base-origin chassis accordingly. Yaw rotates the bounds offset for clearance queries. Check the preview at 0 and 90 degrees after changing a model origin.
