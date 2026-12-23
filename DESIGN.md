# DESIGN.md — Build Loop Architecture & Engineering Spec

> **Engine:** Godot 4.8 (GL Compatibility / WebGL 2, Jolt Physics)  
> **Asset Pipeline:** Blender → glTF 2.0 (`.glb`)  
> **Target Hardware:** Desktop Browser (WebGL 2) & Ryzen 5 5600X · RX 5500 XT (8 GB VRAM) · 16 GB RAM  
> **Performance Budget:** **≥ 60 FPS @ 1920×1080** in the heaviest fully populated rack scene (single-threaded WebGL 2 compatible, shared PBR materials, no SDFGI/SSR/SSAO/volumetric fog).

---

## Workshop prototype

The startup scene follows one server from assembly through a timed training job and a single payment to the session balance. It uses the existing build commands, boot diagnostics and connection graph.

## 1. Strategic Scope & Gate

Before expanding gameplay (economy, AI training progression, contracts, or "Build an AI Dog Go Brrr" meta-loop), the **physical PC & server-rack building layer** must be rock-solid, data-driven, and tactile.

**Legacy Archive Policy:**  
The pre-Phase-6 prototype (`main.tscn`, `GarageWorld`, `PCRig`, `HardwareItem`, `AIEmpireOS`, `PartCatalog`, `scripts/ai/*`, `scripts/hardware/*`, `scripts/ui/*`, `scripts/player/*`, `scripts/sim/*`) has been archived on branch `legacy-prototype` (from tag `pre-phase-6`) and removed from `phase-6-refactor-ui` so the active codebase remains clean and lean for WebGL 2.

---

## 2. Target Core Architecture (Phase 2 Blueprint)

### Phase 2 Task Breakdown
- **Task 2.1 (Done):** `PartData`, `SlotDef`, `ConnectorDef`, `PartSoundProfile`, `FeelConfig`, `PartRegistry` autoload, typed build-loop `GameEvents`, initial 4 vertical-slice `.tres` parts + `default_feel_config.tres`, and `verify_phase2.tscn`.
- **Task 2.2 (Done):** `ContainerModel` (unified PC + 42U rack data graph), `CableConnectionData`, `BuildSlot` (`Node3D`), `CompatibilityEngine` + `CompatibilityResult`, and `BuildSerializer` (Save/Load).
- **Task 2.3 (Done — Phase 2 exit checks verified):** `InteractionStateMachine`, `CommandHistory` + `BuildCommands` (50-step Undo/Redo + wired container move), `BuildInput` desktop bindings, and zero-code `.tres` + rack Save/Load exit checks.

### Phase 3 Task Breakdown
- **Task 3.1 (Done):** Playable grey-box vertical slice (`scenes/vertical_slice.tscn`) with `VSGreyboxMesh`, `VSCablePort`, `VSCableVisual`, `VSPartActor`, `VSHUD`, `VSBuildController`, and headless `verify_vertical_slice.tscn`.
- **Task 3.2 (Done — Ready for Playtest Approval):** Fixed loose 4U server pickup/bench strip, added realistic dropped cables on wired move + clean Undo, added Inspect Lid/Power buttons & smooth magnetic pull, added `F3` live feel-tuning panel (`VSDebugOverlay`), and wired `F5`/`F9` 3D Save/Load + `F1` Reset (audio deferred to Phase 5 per user request).

### Phase 4 Task Breakdown
- **Phase 4 (Done — Ready for Review):** Documented Blender → Godot pipeline in `ASSET_PIPELINE.md`; added `use_glb_visual` on `PartData`, `PartImportPostProcessor` (`EditorScenePostImport`), `PartAssetValidator`, `PartAssetLoader`, `VSPartActor` auto-wiring, and `verify_phase4.tscn` (`TOTAL FAILURES: 0`).

### Phase 5 Task Breakdown
- **Phase 5 (Done — Ready for Playtest Approval; Audio deferred):** Added `VSVFXDirector` (WebGL 2-safe `CPUParticles3D` + ring pulses), pickup/place/lid/cable/boot animations, subtle camera kick, GL Compatibility ACES + Glow post-processing, live `F3` Juice sliders, and `verify_phase5.tscn` (`TOTAL FAILURES: 0`).

### Phase 5B — Cables, Ports & Connections (Block A Audit)
- **Current Cable & Port Implementation:**
  - Data: `ConnectorDef` (5 coarse `Kind` enums, `Role`, `max_watts`, `socket_empty_name`), `CableConnectionData` (endpoints + `part_id`), single `part_cable_power_std.tres` (`2.6m`).
  - Scene/Visuals: `VSCablePort` (`StaticBody3D` layer 4, 5 sub-meshes + 5 materials), `VSCableVisual` (`VerletCableSim` 18-node chain, 8-sided `SurfaceTool` tube, 2 plug `BoxMesh`es), coiled loose cable `VSPartActor` (`VSGreyboxMesh`).
  - Interaction, Undo/Redo & Save/Load: Click-to-pick-up/place loose cables, 2-click port routing with distance check, `ConnectCableCommand` / `DisconnectCableCommand` / `MoveContainerCommand` (drops recoverable loose coiled cables on wired move), JSON round-trip in `BuildSerializer`.
- **Key Realism Limiters:**
  - `VerletCableSim.step()` computes `rest_len = clampf(dist * 1.12, dist, max_length)` instead of real `max_length`, hiding slack/service loops; only 1 cable `.tres` exists.
  - `ConnectorDef` lacks port family/variant, gender, keying/orientation, clip/latch, max speed (Gbps), link/activity LED state, dust caps, and hot-swap flags.
  - `CompatibilityEngine.can_connect_cable()` checks only `Kind`, `Role`, self-link, occupancy, and straight-line distance — no bend radius, tension unplug, network speed negotiation, amperage breakers, redundant PSU A/B, or cable-management airflow penalties.
- **Performance Baseline (Cables & Ports):**
  - Per `VSCableVisual`: ~3 draw calls, 2 unique materials, 272 tris, 16 raycasts/tick while awake (0 when sleeping after `0.5s`).
  - Per `VSCablePort`: ~4–5 draw calls and 5 unique `StandardMaterial3D` instances. A populated 20-server rack (~80 ports, ~40 cables) creates ~480 draw calls -> needs shared materials, LOD segment reduction, and an active-simulation cap for WebGL 2 while keeping high desktop visual quality.
- **Legacy `.glb` Inventory:** 0 standalone cable/connector `.glb`s; 13+ existing device `.glb`s (`prop_net_switch`, `prop_garage_router`, `prop_power_strip`, PSUs, rack, servers, mobos, GPUs, SSDs, fan) have visible port zones but 0 `PORT_*` Empties yet.
- **Block B + C (Done — Starter Catalog & Graph Verified):** Added `PortData`, `ConnectorData`, `CableData`, `ConnectionGraph` (power propagation, speed negotiation, fiber polarity checks, Undo/Redo commands, JSON serialization), `PartRegistry` auto-discovery under `resources/cables_v2/`, and 21 ports / 18 connectors / 16 starter cables (`verify_phase5b_graph.tscn`, `TOTAL FAILURES: 0`).
- **Block E + F (Done — Physical Cables, Interaction & Dispenser Verified):** Added `CablePhysicsSim` (true `1u = 1m` length, slack, bend-radius check, sleep), `CableMaterialCache`, `CLPortNode` (link/activity LEDs, dust caps, English tooltips), `CLCableActor` (length-scaled coil + keyed plugs), `CLCableVisual` (LOD + active-sim cap), `CLCableDispenser` (charges `GameState.money` & spawns coiled cables), and `cable_lab.tscn` with over-stretch auto-unplug, `F` close-up inspect, `Tab` Quick Catalog, `F3` live sliders, `Ctrl+Z`/`Ctrl+Y`, and `F5`/`F9` (`verify_phase5b_physics.tscn`, `TOTAL FAILURES: 0`).
- **Phase 6 Step 1 (Done — Unified Cable System):** Migrated `vertical_slice.tscn`, `VSPartActor`, and `VSBuildController` onto `ConnectionGraph` + `CLPortNode` + `CablePhysicsSim` + `CLCableActor` + `CLCableVisual`, wired `PortData` onto `ConnectorDef` / `.tres` parts, extended `MoveContainerCommand` and `BuildSerializer` for `ConnectionGraph` round-trip, added pull-to-unplug safety, deleted `VSCablePort` and `VSCableVisual`, and verified all 8 suites (`verify_cables_unified.tscn`, `TOTAL FAILURES: 0`).
- **Phase 6 Step 2 (Done — Componentized Interaction Layer):** Extracted 8 shared single-responsibility components under `scripts/interaction/` (`CameraRig`, `RoomMovement`, `TargetingService`, `PlacementGhostController`, `InspectModeController`, `HeldItemController`, `CableRoutingController`, `HudPresenter`) plus `CLQuickCatalogUI`, reducing `VSBuildController` (1477 → 562 lines) and `CableLabController` (855 → 336 lines) to thin orchestrators with zero duplicated interaction logic and 8/8 suites green.
- **Phase 6 Step 3 (Done — Legacy Cleanup, Modern Dev Palace & `AGENTS.md`):** Archived the old prototype to branch `legacy-prototype` (`pre-phase-6`), removed all legacy scripts/scenes and the `PartCatalog` autoload from `phase-6-refactor-ui`, rebuilt `dev_palace.gd` on the active `CameraRig`/`RoomMovement`/`PartRegistry`/`PartAssetLoader`/`LabPropDresser` stack with zero legacy dependencies, and added `AGENTS.md` at the repo root.
- **Phase 6 Step 5 (Done — UI/UX Overhaul):** Added English CSV translation table (`resources/localization/ui_strings.csv` + `Loc`), unified `Theme` (`resources/ui/ai_empire_theme.tres`), editable `.tscn` UI scenes (`vs_hud.tscn`, `diagnostics_panel.tscn`, `pause_menu.tscn`, `tutorial_overlay.tscn`), Input Map persistence & rebinding (`BuildInput`, `PlayerSettings`), live key labels in prompts, rich hover tooltips, tension/bend cable meter, bench tray search/category/compatibility filters, system diagnostics modal, and interactive 5-step onboarding (`verify_step5_ui.tscn`, `TOTAL FAILURES: 0`).

### Recursive `Container → Slot → Part` Model
Desktop PC cases, 1U/4U server chassis, and 42U server racks share **one unified recursive architecture**:
- **`PartData` (`Resource`, `.tres`):** Pure data definition — `id`, `display_name`, `category`, `size_u` / `slot_footprint`, `power_draw_w`, `power_capacity_w`, `heat_w`, `cooling_power`, `compatibility_tags`, `provided_slots` (for containers/motherboards/racks), `connectors` (power/network/internal ports), `scene_or_mesh`, `sound_profile`, `price`. **Adding a new part = adding a `.tres` (zero code).**
- **`ContainerData` / `RackData` (`Resource` / serializable model):** Pure data graph storing container ID, transform, slot occupancy map (`slot_id → PartInstanceData`), internal/external cable graph, and computed power/thermal stats. Kept strictly separate from 3D `Node3D` visuals for deterministic **Save/Load** and headless unit testing.
- **`Slot` (reusable `Node3D`):** Reads its transform from Blender Empties (or editor placement), exposes `slot_id`, `accepted_tags`, `size_u`, `occupied_part`, `magnetic_radius`, and emits typed signals: `part_attached(slot, part)`, `part_detached(slot, part)`, `attach_rejected(slot, part, reason)`.
- **`CompatibilityEngine` (stateless rules service):** Single source of truth for install, removal-dependency, rack-U fit, power capacity, and cable compatibility checks. Always returns `{ ok: bool, reason: String }` in plain language.
- **`InteractionStateMachine`:** Explicit state machine (`Idle`, `Hovering`, `Carrying`, `Placing`, `RoutingCable`, `Inspecting`) replacing ad-hoc booleans on `PlayerController` and unifying Room Mode + Inspect Mode.
- **`GameEvents` (typed Event Bus autoload):** Typed signals for interaction, slot, cable, power, undo/redo, audio, VFX, and UI — zero hard node paths between systems.
- **`CommandHistory` (Undo / Redo):** Command pattern (`InstallPartCommand`, `RemovePartCommand`, `PlaceItemCommand`, `MoveContainerCommand`, `ConnectCableCommand`, `DisconnectCableCommand`, `TogglePanelCommand`).
- **`BuildSerializer` (Save / Load):** Serializes and reconstructs any built PC or 42U rack purely from the data model (JSON or `Resource` format), guaranteeing round-trip identity.

---

## 3. Performance Baseline & Budgets

### Phase 0 Static Baseline (Observed from Repo Audit)
| Scene | Lights | Shadow Casters | SubViewports | GLB Mesh Risk | Embedded Images |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `dev_palace.tscn` (heaviest) | 2 Directional | 1 Directional | 1 (`512×320`, `UPDATE_ALWAYS`) | 6 Station-3 enterprise GLBs = **175 `MeshInstance3D`s** (up to 45 meshes per 4U blade) | 0 |
| `main.tscn` (garage) | 1 Directional + 2 Omni | 1 Directional + **1 Omni** | 1 (`512×320`, `UPDATE_ALWAYS`) | Low (~25 meshes) | 0 |

### Live Hardware Baseline (1080p — Ryzen 5 5600X / RX 5500 XT)
*(To be filled in from Godot Debugger → Monitors & Visual Profiler)*

| Phase | Scene | Avg FPS | CPU (ms) | GPU (ms) | Draw Calls | Primitives | VRAM (MB) | Notes |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| Phase 0 | `dev_palace.tscn` | _TBD_ | _TBD_ | _TBD_ | _TBD_ | _TBD_ | _TBD_ | Initial prototype |
| Phase 3 | Vertical Slice | _TBD_ | _TBD_ | _TBD_ | _TBD_ | _TBD_ | _TBD_ | Grey-box loop |
| Phase 6 | Populated Rack | ≥ 60 | ≤ 10 | ≤ 14 | _Target_ | _Target_ | ≤ 2048 | GL Compatibility / WebGL 2 budget |

---

## 4. Phase Plan & Git Branches

| Phase | Branch | Goal | Exit Check |
| :--- | :--- | :--- | :--- |
| **0** | `main` | Audit & baseline | Audit report delivered (Done) |
| **1** | `phase-1-feel-spec` | Feel spec & interaction grammar | `FEEL_SPEC.md` approved by playtester |
| **2** | `phase-2-architecture` | Core data-driven architecture | Add new part via `.tres` only; save/load rack identically |
| **3** | `phase-3-vertical-slice` | One perfect grey-box build loop | 3–5 fresh testers complete build without instructions |
| **4** | `phase-4-asset-pipeline` | Blender → Godot pipeline & import script | New Blender part drops into working slot with zero manual fixes |
| **5** | `phase-5-juice` | Audio → Animation → VFX → Lighting | Tunable, satisfying feedback on every action |
| **6** | `phase-6-perf` | GL Compatibility / WebGL 2 optimization & profiling | ≥ 60 FPS @ 1080p in heaviest populated rack scene |
| **7** | `phase-7-ui-ux` | Tooltips, diagnostics, fast inventory, onboarding | Zero silent errors; fast part browsing |
| **8** | `phase-8-qa` | Test scenes, automated checks, `BUGS.md` | Full `FEEL_SPEC.md` pass; zero trap/corruption bugs |
## Phase 6.2 · Inspect cable routing

CableRoutingController keeps transient manual guides and an optional rack channel. CableRoutePlanner measures the world-space polyline and selects the shortest catalog entry accepted by ConnectionGraph. Preview, beacons and connection validation share this distance. Committed CableEdge.waypoints survive history and serialization. Guided visuals round the bends and constrain the spans. Free cables retain CablePhysicsSim.
## Phase 6 · Foundation review 1

The scene owns the room lifetime. RoomSnapshot captures the rack, each independent workbench hierarchy, loose coil IDs and poses, and the connection graph. The top-level container retains schema_version 1. room_version 2 adds bench and coils. Old rack-only saves rebuild missing starter inventory by catalog ID. Old saves cannot recover unrecorded loose builds. The current scenario requires its named starter actors.

Decode builds temporary models and validates identity, slot compatibility and graph topology before live nodes are cleared. Cable reach is checked at placement, not inferred from serialized transforms. Save writes and verifies a sibling .tmp file before replacement. A missing target can be read from .previous after an interrupted rename. No command history or temporary hand state is serialized.

The room checklist derives from the mounted server, its required GPU bay, power path and power state. Tutorial steps consume this state. Commands use stable cable IDs across the loose actor and graph edge representations. Tests inject separate save paths.

Remaining review areas include room-specific assumptions in the controller, physical placement on irregular surfaces, electrical and thermal rules, and exported browser interaction.
