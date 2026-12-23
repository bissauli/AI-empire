# CHANGELOG.md

All notable changes to the AI Empire build loop and architecture are documented in this file.

## [Unreleased]

- Open the guided workshop on startup. Install a GPU, connect the server to AC power, run a short training job and claim the first contract reward.

### Phase 6 — Unified Architecture & UI (`phase-6-refactor-ui`)
- **Step 5 (UI/UX Overhaul):** Added English CSV localization ([ui_strings.csv](resources/localization/ui_strings.csv), [Loc](scripts/ui/loc.gd)), unified dark-lab [ai_empire_theme.tres](resources/ui/ai_empire_theme.tres), editable `.tscn` scenes ([vs_hud.tscn](scenes/ui/vs_hud.tscn), [diagnostics_panel.tscn](scenes/ui/diagnostics_panel.tscn), [pause_menu.tscn](scenes/ui/pause_menu.tscn), [tutorial_overlay.tscn](scenes/ui/tutorial_overlay.tscn)), Input Map bindings in `project.godot` + `user://input_bindings.cfg` rebinding in [BuildInput](scripts/build/build_input.gd), [PlayerSettings](scripts/ui/player_settings.gd) (`user://player_prefs.cfg`), dynamic bound-key labels + rich hover tooltips in [HudPresenter](scripts/interaction/hud_presenter.gd), enhanced cable meter, tray search/category/compatibility filters, and [verify_step5_ui.tscn](scenes/verify_step5_ui.tscn). All 9 suites pass (`TOTAL FAILURES: 0`).
- **Step 3 (Legacy Cleanup, Modern Dev Palace & `AGENTS.md`):** Created `legacy-prototype` branch from `pre-phase-6`, removed all legacy scripts (`scripts/ai`, `hardware`, `ui`, `player`, `sim`, `garage_*`, `part_catalog.gd`, `main.gd`, `verify_prototype.gd`) and legacy scenes (`main.tscn`, `verify_runner.tscn`) from `phase-6-refactor-ui`, removed `PartCatalog` autoload from `project.godot`, rebuilt [DevPalace](scripts/dev/dev_palace.gd) cleanly on the active stack (`CameraRig`, `RoomMovement`, `PartRegistry`, `PartAssetLoader`, `LabPropDresser`), and added [AGENTS.md](AGENTS.md) at the repo root. All 8 suites pass (`TOTAL FAILURES: 0`).
- **Step 2 (Split Controllers into Components):** Extracted 8 shared single-responsibility components in `scripts/interaction/` (`CameraRig`, `RoomMovement`, `TargetingService`, `PlacementGhostController`, `InspectModeController`, `HeldItemController`, `CableRoutingController`, `HudPresenter`) plus [CLQuickCatalogUI](scripts/cable_lab/cl_quick_catalog_ui.gd), refactored [VSBuildController](scripts/vertical_slice/vs_build_controller.gd) (1477 → 562 lines) and [CableLabController](scripts/cable_lab/cable_lab_controller.gd) (855 → 336 lines) into thin orchestrators with zero duplicated interaction code, and moved `PlaceLooseActorCommand` / `PlaceLooseCableCommand` into [BuildCommands](scripts/build/build_commands.gd). All 8 suites pass (`TOTAL FAILURES: 0`).
- **Step 1 (Unify the Cable System):** Migrated `vertical_slice.tscn`, [VSPartActor](scripts/vertical_slice/vs_part_actor.gd), and [VSBuildController](scripts/vertical_slice/vs_build_controller.gd) onto `ConnectionGraph` + `CLPortNode` + `CablePhysicsSim` + `CLCableActor` + `CLCableVisual`, with pull-to-unplug overstretch safety, recoverable coiled drops on wired rack move, `BuildCommands.MoveContainerCommand` graph Undo/Redo, and `BuildSerializer` unified build+graph Save/Load. Wired `PortData` on [ConnectorDef](scripts/build/connector_def.gd) and active rack/chassis `.tres` parts, deleted retired `vs_cable_port.gd` and `vs_cable_visual.gd`, and added [verify_cables_unified.tscn](scenes/verify_cables_unified.tscn) (`TOTAL FAILURES: 0`).
- **Asset Integration & Dev Palace Fix:** Added 4 decimated/rebranded buildable hardware `.glb`/`.tres` parts (`gpu_varro_titanx`, `cooler_glacier_aio360`, `fan_breeze_halo120`, `chassis_stanza_glass`) and 14 unified PBR lab props (`LabPropDresser`), fixed `dev_palace.gd` overexposed studio lighting/albedos, and added `verify_asset_integration.tscn`.

### Phase 5B — Cables, Ports & Connections (`phase-5b-cables-ports`)
- **Block E + F (Physical Cables, Interaction & Dispenser):** Added `CablePhysicsSim` (`1u = 1m` true length, bend-radius detection, sleep), `CableMaterialCache` (shared materials), `CLPortNode`, `CLCableActor`, `CLCableVisual` (distance LOD + active-sim cap), `CLCableDispenser` (buys & dispenses coiled cables), `CableLabController`, and [cable_lab.tscn](scenes/cable_lab.tscn) with over-stretch auto-unplug, `F` close-up port inspect, `Tab` Quick Catalog, and live `F3` cable settings. Added `verify_phase5b_physics.tscn` (all 7 suites pass with `TOTAL FAILURES: 0`).
- **Block B + C (Starter Data Model & Catalog):** Added `PortData`, `ConnectorData`, `CableData`, and `ConnectionGraph` (`scripts/build/cables/`) with gender/keying/variant validation, power propagation, network speed negotiation, fiber polarity checks, `BuildCommands` Undo/Redo, and `BuildSerializer` JSON round-trip. Added 21 `PortData`, 18 `ConnectorData`, and 16 starter `CableData` `.tres` resources under `resources/cables_v2/` with `PartRegistry` auto-discovery and `verify_phase5b_graph.tscn` (`TOTAL FAILURES: 0`).
- **Block A (Audit):** Audited existing cable/port data model, Verlet simulation, compatibility rules, serialization, Undo/Redo, WebGL 2 draw-call cost, and legacy `.glb` models; documented findings and prioritized roadmap in [DESIGN.md](DESIGN.md) (zero code changes yet).

### Phase 5 — Juice (`phase-5-juice`)
- Added tunable Juice parameters to [FeelConfig](scripts/build/feel_config.gd) and [default_feel_config.tres](resources/config/default_feel_config.tres) (`vfx_enabled`, `vfx_intensity`, `camera_feedback_enabled`, `camera_kick_strength`, `pickup_lift_duration_s`, `place_settle_duration_s`, `led_pulse_speed`, `glow_intensity`).
- Added WebGL 2-safe [VSVFXDirector](scripts/vertical_slice/vs_vfx_director.gd) using `CPUParticles3D` + expanding unshaded pulse rings (zero `Light3D` nodes) for `snap_confirm`, `cable_spark`, `place_dust`, `power_boot`, and `error_flash`.
- Enhanced [VSPartActor](scripts/vertical_slice/vs_part_actor.gd), [VSCableVisual](scripts/vertical_slice/vs_cable_visual.gd), and [VSBuildController](scripts/vertical_slice/vs_build_controller.gd) with pickup lift, subtle carry sway, surface drop settle, lid unlatch lift, cable plug settle whip, power button press + 3-beat LED boot sequence, and camera micro-kick.
- Enabled GL Compatibility ACES tonemapping, subtle HDR glow, and contrast/saturation tuning in [VerticalSliceScene](scripts/vertical_slice/vertical_slice_scene.gd), plus live `F3` Juice sliders and toggles in [VSDebugOverlay](scripts/vertical_slice/vs_debug_overlay.gd). Audio stays deferred per user direction.
- Added headless verification suite [verify_phase5.tscn](scenes/verify_phase5.tscn) / [verify_phase5.gd](scripts/tests/verify_phase5.gd) (`TOTAL FAILURES: 0`).

### Phase 4 — Blender → Godot Asset Pipeline (`phase-4-asset-pipeline`)
- Added [ASSET_PIPELINE.md](ASSET_PIPELINE.md) documenting units (`1m`), origin rules, `part_<category>_<name>_<variant>.glb` naming, Blender Empty prefixes (`SOCK_*`, `PORT_*`, `SCREW_*`, `PANEL_*`, `LED_*`, `FAN_*`, `COL_*`, `_LOD0..2`), glTF 2.0 export settings, WebGL 2 material/mesh budgets, and the import checklist.
- Added `use_glb_visual` toggle to [PartData](scripts/build/part_data.gd) so `.tres` parts can opt into `.glb`/scene visuals while preserving grey-box fallback.
- Added [PartImportPostProcessor](scripts/build/part_import_post_processor.gd) (`EditorScenePostImport`) to convert `COL_*` hulls into `CollisionShape3D`, assign `_LOD0`/`_LOD1`/`_LOD2` visibility ranges, and tag `SOCK_*`, `PORT_*`, `SCREW_*`, `PANEL_*`, `LED_POWER`, and `FAN_*` nodes automatically.
- Added [PartAssetValidator](scripts/build/part_asset_validator.gd) to check scale, material/submesh budgets, `Light3D` bans, and required socket/port Empties.
- Added [PartAssetLoader](scripts/build/part_asset_loader.gd) and wired [VSPartActor](scripts/vertical_slice/vs_part_actor.gd) to position slots/ports, attach custom `COL_*` colliders, and bind lids/LEDs/fans directly from Blender Empties.
- Added headless verification suite [verify_phase4.tscn](scenes/verify_phase4.tscn) / [verify_phase4.gd](scripts/tests/verify_phase4.gd) (`TOTAL FAILURES: 0`).

### Web Migration — GL Compatibility (`main`)
- Migrated project from Forward+ (`ai-empire`) to **GL Compatibility / WebGL 2** (`ai-empire-web`) for lightweight browser execution.
- Removed Forward+-only settings (`d3d12`, `multi_bounce_occlusion`) in `project.godot` and enabled ETC2/ASTC VRAM compression.
- Added [export_presets.cfg](export_presets.cfg) with a single-threaded WebGL 2 preset (`build/web/index.html`) that runs without COOP/COEP headers.
- Added browser pointer-lock hint (`"Click anywhere to look around & build"`) in [VSHUD](scripts/vertical_slice/vs_hud.gd) and [VSBuildController](scripts/vertical_slice/vs_build_controller.gd) for smooth HTML5 startup.

### Phase 3 — Vertical Slice (`phase-3-vertical-slice`)
- **Task 3.1:** Added the playable grey-box vertical slice room ([vertical_slice.tscn](scenes/vertical_slice.tscn)) with 1× 42U rack, 1× 4U server chassis, 1× GPU, 2× power cables, and energized wall power pillar.
- Implemented [VSBuildController](scripts/vertical_slice/vs_build_controller.gd), [VSPartActor](scripts/vertical_slice/vs_part_actor.gd), [VSHUD](scripts/vertical_slice/vs_hud.gd), [VSGreyboxMesh](scripts/vertical_slice/vs_greybox_mesh.gd), [VSCablePort](scripts/vertical_slice/vs_cable_port.gd), and [VSCableVisual](scripts/vertical_slice/vs_cable_visual.gd) supporting click-to-pick-up/place anywhere (including cables), nested Inspect Mode (`F`), magnetic slot snapping, wired-move warning + realistic unplug (`X`), and full `Ctrl+Z` / `Ctrl+Y` Undo/Redo.
- Added [verify_vertical_slice.tscn](scenes/verify_vertical_slice.tscn) headless verification (`TOTAL FAILURES: 0`).
- **Task 3.2:** Fixed loose 4U server pickup & Inspect bench strip; added realistic loose coiled cable drop on wired moves with clean Undo/Redo; added 2U rack bay steps, Inspect Lid/Power buttons, and smooth magnetic slot pull; added live feel-tuning overlay ([VSDebugOverlay](scripts/vertical_slice/vs_debug_overlay.gd), `F3`), 3D rack Save/Load (`F5`/`F9`), and Room Reset (`F1`). Audio deferred per user direction to focus on core mechanics.
- **Task 3.3 (Click-to-Pickup & Main Scene Fix):** Set [vertical_slice.tscn](scenes/vertical_slice.tscn) as `run/main_scene` in `project.godot` so Play (`F5`) launches the new build room directly; matched all input devices (`device = -1`) in [BuildInput](scripts/build/build_input.gd); moved loose 4U server lid/power pickers off Room Mode pickup raycasts so Left-Click picks up workbench parts reliably; allowed `RMB`/`Esc` to put down a carried part in Inspect Mode; and added real `InputEventMouseButton` + Room raycast pickup/place assertions in [verify_vertical_slice.gd](scripts/tests/verify_vertical_slice.gd).

### Phase 2 — Core Architecture (`phase-2-architecture`)
- **Task 2.1:** Added typed Resource schemas ([part_data.gd](scripts/build/part_data.gd), [slot_def.gd](scripts/build/slot_def.gd), [connector_def.gd](scripts/build/connector_def.gd), [part_sound_profile.gd](scripts/build/part_sound_profile.gd), [feel_config.gd](scripts/build/feel_config.gd)) and [PartRegistry](scripts/build/part_registry.gd) autoload for zero-code `.tres` discovery.
- Extended [GameEvents](scripts/core/game_events.gd) with typed build-loop, slot, cable, power, undo/redo, SFX, and VFX signals.
- Added [default_feel_config.tres](resources/config/default_feel_config.tres) and initial vertical-slice `.tres` parts (`rack_corbel_n4`, `server_node_4u_gpu`, `gpu_varro_apex40`, `cable_power_std`).
- Added headless verification suite ([verify_phase2.tscn](scenes/verify_phase2.tscn) / [verify_phase2.gd](scripts/tests/verify_phase2.gd)).
- **Task 2.2:** Added unified recursive data model ([container_model.gd](scripts/build/container_model.gd), [cable_connection_data.gd](scripts/build/cable_connection_data.gd)), reusable [BuildSlot](scripts/build/build_slot.gd) node, centralized [CompatibilityEngine](scripts/build/compatibility_engine.gd) + [CompatibilityResult](scripts/build/compatibility_result.gd), and JSON Save/Load via [BuildSerializer](scripts/build/build_serializer.gd). Expanded `verify_phase2.gd` to cover rack U-bays, slot signals, cable rules, and round-trip serialization.
- **Task 2.3 (Phase 2 Complete):** Added [InteractionStateMachine](scripts/build/interaction_state_machine.gd), Undo/Redo system ([build_command.gd](scripts/build/build_command.gd), [command_history.gd](scripts/build/command_history.gd), [build_commands.gd](scripts/build/build_commands.gd)), and desktop [BuildInput](scripts/build/build_input.gd) key bindings. Verified Phase 2 exit checks (zero-code `.tres` part discovery + identical rack save/load) in `verify_phase2.tscn`.

### Phase 1 — Feel Spec & Interaction Grammar (`phase-1-feel-spec`)
- Added `FEEL_SPEC.md` defining numbered, testable rules (`FS-1.x` through `FS-7.x`) for desktop Mouse+Keyboard controls, click-to-pickup/click-anywhere-to-place (including cables), close-up Inspect/Build mode, unified recursive PC/rack grammar, state feedback matrix, timing targets, safety/undo rules, camera behavior, audio hooks, and accessibility.
- Added `DESIGN.md` documenting target Phase 2 architecture, hardware/Forward+ performance budget, frozen legacy policy, and phase branch roadmap.
- Added `CHANGELOG.md` to track per-task and per-phase changes.
- Updated `FEEL_SPEC.md` (`v1.1`) per playtester review: empty-hands `LMB` detaches/picks up installed parts in Inspect Mode; hovering a wired PC/rack displays a small red disconnect warning and picking it up realistically unplugs cables (fully undoable).

### Phase 0 — Audit & Baseline (`main`)
- Completed full read-only codebase and `.glb` asset audit (3 scenes, 3 autoloads, 28 scripts, 35 `.glb` models).
- Identified top 10 structural & UX priorities (control collisions, `PCRig` god object, missing `PartData`/rack model, broken `DevPalace` table replenishment, unmerged Wave-2 `.glb` sub-meshes, zero audio/undo/save-load).

## [0.1.0] - Prototype Baseline
- Initial Godot 4 prototype commit (`9c6b082`): Garage workbench, `PCRig`, `PCWorkbenchMode`, Verlet `PowerCable3D`, `DevPalace`, `PowerThermalSim`, `AIEmpireOS`, and real local ML models.
## Phase 6.2 · Cables and Inspect

Added Inspect port beacons, loose cable filtering and selection, required route length, shortest compatible catalog suggestions, manual guides and rear rack channels. Extended verify_cables_unified with Inspect, history and saved route checks.
## Phase 6 · Foundation review 1

- Added versioned room snapshots, legacy cable inventory recovery, verified writes and validation before scene replacement.
- Isolated test saves. Added real action coverage for tutorial, undo, redo, cancellation, interrupted saves, nested loose builds and malformed graphs.
- Unified horizontal placement, stopped stale grab animations, preserved cable identity through history and aligned tutorial progress with the active server.
