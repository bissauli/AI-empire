# AGENTS.md — AI Empire Web (`ai-empire-web`)

Repository guide for AI coding agents and contributors working on **ai-empire-web** (Godot 4.8, GL Compatibility / WebGL 2, Jolt Physics, Blender `.glb` pipeline).

---

## 1. Active Architecture

- **Autoloads (`project.godot`):**
  - `GameEvents` (`scripts/core/game_events.gd`) — typed global signal bus (no hard node paths between systems).
  - `GameState` (`scripts/core/game_state.gd`) — economy (`money`), progression, and input action bootstrap.
  - `PartRegistry` (`scripts/build/part_registry.gd`) — auto-discovers all `PartData` (`resources/parts/`) and cable catalog (`resources/cables_v2/`).
- **Data & Model Layer (`scripts/build/`):**
  - `PartData`, `SlotDef`, `ConnectorDef`, `FeelConfig`, `ContainerModel`, `BuildSlot`, `CompatibilityEngine`, `InteractionStateMachine`, `CommandHistory`, `BuildCommands`, `BuildSerializer`, `BuildInput`.
  - Asset pipeline: `PartImportPostProcessor` (`EditorScenePostImport`), `PartAssetValidator`, `PartAssetLoader`.
- **Unified Cable System (`scripts/build/cables/` + `scripts/cable_lab/`):**
  - `PortData`, `ConnectorData`, `CableData`, `ConnectionGraph`, `CablePhysicsSim`, `CableMaterialCache`.
  - Scene actors: `CLPortNode`, `CLCableActor`, `CLCableVisual`, `CLCableDispenser`, `CLQuickCatalogUI`.
- **Shared Interaction Components (`scripts/interaction/`):**
  - `CameraRig`, `RoomMovement`, `TargetingService`, `PlacementGhostController`, `InspectModeController`, `HeldItemController`, `CableRoutingController`, `HudPresenter`.
  - Components communicate via callbacks/signals and `InteractionStateMachine` — **no cross-references between components**.
- **Active Playable Scenes (`scenes/`):**
  - `scenes/workshop_v2.tscn` (`run/main_scene`) — guided server assembly and first training contract.
  - `scenes/vertical_slice.tscn` — first-person build loop room (`VerticalSliceScene` + `VSBuildController` + `VSPartActor` + `VSHUD` + `VSDebugOverlay` + `VSVFXDirector`).
  - `scenes/cable_lab.tscn` — cable & port sandbox (`CableLabScene` + `CableLabController`).
  - `scenes/dev_palace.tscn` — clean active asset & prop showcase (`DevPalace`).
- **Environment Dressing (`scripts/world/`):**
  - `LabPropDresser` (`scripts/world/lab_prop_dresser.gd`) — spawns unified PBR lab props from `res://assets/props/lab/`.

---

## 2. What NOT to Touch

- **NEVER run `git add -A` at the repo root.** Untracked local assets (`assets/props/` root `.glb`s, `assets/audio/`, `assets/ui/`) sit in the working tree. Always stage explicit file paths.
- **Do NOT touch `legacy-prototype` branch or `pre-phase-6` tag.** The old Phase 0–1 prototype (`PCRig`, `HardwareItem`, `AIEmpireOS`, `PartCatalog`, `PlayerController`, `GarageWorld`, `main.tscn`) is archived there for reference only.
- **Audio is deferred until Phase 6 Step 9.** `GameEvents.sfx_requested` is emitted by build/cable interactions and intentionally has no consumer yet.
- **No Forward+-only features.** Keep everything compatible with GL Compatibility / single-threaded WebGL 2: no SDFGI, SSR, SSAO, volumetric fog, or `Light3D` nodes inside `.glb` files.

---

## 3. Conventions

- **Typed GDScript** everywhere; keep controllers thin (`<= ~400` lines target) and components single-responsibility.
- **Data-driven & signal-driven:** new parts/cables belong in `.tres` files under `resources/`; cross-system events go through `GameEvents`.
- **Tunable feel parameters:** place in `FeelConfig` (`resources/config/default_feel_config.tres`) / `@export` and expose in the `F3` debug panel when they affect game feel.
- **Blender → Godot pipeline:** follow `ASSET_PIPELINE.md` (`1u = 1m`, `SOCK_*`, `PORT_*`, `SCREW_*`, `PANEL_*`, `LED_*`, `FAN_*`, `COL_*`, `_LOD0..2`, `PartImportPostProcessor`).
- **Documentation:** update `DESIGN.md`, `FEEL_SPEC.md`, `ASSET_PIPELINE.md`, and `CHANGELOG.md` as changes land.

---

## 4. How to Run Tests

Run all 9 headless verification suites in Windows PowerShell 5.1 (no `&&`/`||`, check `$LASTEXITCODE`):

```powershell
$godot = 'C:\Users\nahuel\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = 'c:\Users\nahuel\Documents\ai-empire-web'
$suites = @(
  'scenes/verify_phase2.tscn',
  'scenes/verify_phase4.tscn',
  'scenes/verify_phase5.tscn',
  'scenes/verify_phase5b_graph.tscn',
  'scenes/verify_phase5b_physics.tscn',
  'scenes/verify_vertical_slice.tscn',
  'scenes/verify_asset_integration.tscn',
  'scenes/verify_cables_unified.tscn',
  'scenes/verify_step5_ui.tscn'
)
foreach ($s in $suites) {
  & $godot --headless --path $proj $s
  if ($LASTEXITCODE -ne 0) { throw "Suite failed: $s (exit $LASTEXITCODE)" }
}
```

Every suite must print `TOTAL FAILURES: 0` and exit with code `0`.

---

## 5. Directory Map

| Path | Purpose |
| :--- | :--- |
| `scenes/` | Active playable scenes (`vertical_slice.tscn`, `cable_lab.tscn`, `dev_palace.tscn`) and `verify_*.tscn` suites |
| `resources/parts/` | Data-driven `PartData` `.tres` definitions (`chassis`, `coolers`, `fans`, `gpus`, `racks`, `cables`) |
| `resources/cables_v2/` | `PortData`, `ConnectorData`, and `CableData` `.tres` catalog |
| `resources/config/` | `FeelConfig` tuning presets (`default_feel_config.tres`) |
| `scripts/core/` | Autoloads (`GameEvents`, `GameState`) |
| `scripts/build/` | Core build loop, `PartRegistry`, `ContainerModel`, `CompatibilityEngine`, `CommandHistory`, `BuildSerializer`, asset pipeline, and `cables/` |
| `scripts/interaction/` | Shared first-person & inspect interaction components |
| `scripts/vertical_slice/` | `vertical_slice.tscn` scene builder, thin controller, HUD, VFX, debug overlay |
| `scripts/cable_lab/` | `cable_lab.tscn` scene builder, thin controller, cable actors, dispenser, quick catalog |
| `scripts/world/` | `LabPropDresser` for shared lab prop placement |
| `scripts/dev/` | `DevPalace` active asset & prop showcase gallery |
| `scripts/tests/` | Automated headless verification suites (`verify_*.gd`) |
| `assets/models/` | Tracked `.glb` hardware models (`parts/` for pipeline-migrated parts) |
| `assets/props/lab/` | Tracked unified PBR lab environment props (`prop_lab_*.glb`) |
