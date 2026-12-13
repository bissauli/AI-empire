# DESIGN.md — Build Loop Architecture & Engineering Spec

> **Engine:** Godot 4.8 (GL Compatibility / WebGL 2, Jolt Physics)  
> **Asset Pipeline:** Blender → glTF 2.0 (`.glb`)  
> **Target Hardware:** Desktop Browser (WebGL 2) & Ryzen 5 5600X · RX 5500 XT (8 GB VRAM) · 16 GB RAM  
> **Performance Budget:** **≥ 60 FPS @ 1920×1080** in the heaviest fully populated rack scene (single-threaded WebGL 2 compatible, shared PBR materials, no SDFGI/SSR/SSAO/volumetric fog).

---

## 1. Strategic Scope & Gate

Before expanding gameplay (economy, AI training progression, contracts, or "Build an AI Dog Go Brrr" meta-loop), the **physical PC & server-rack building layer** must be rock-solid, data-driven, and tactile.

**Legacy / Frozen Systems Policy:**  
Existing prototype scenes and gameplay layers ([scenes/main.tscn](scenes/main.tscn), `GarageWorld`, `AIEmpireOS`, `scripts/ai/*`) remain frozen and compiling while we build and prove the new core build architecture in a dedicated vertical-slice scene (`Phase 2–3`) and migrate once the build gate passes.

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
