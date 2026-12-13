# CHANGELOG.md

All notable changes to the AI Empire build loop and architecture are documented in this file.

## [Unreleased]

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
