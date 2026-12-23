# AGENTS.md

## Layout

| Path | Contents |
| --- | --- |
| `sim/` | All game state and rules (`GameSim`, `Rig`, `PartDB`, `ai/`). No nodes. |
| `game/` | 3D view and UI. Reads the sim; changes it only through `GameSim` methods. |
| `data/parts.json` | Part catalog. A new part is one entry plus `assets/models/<id>.glb`. |
| `tests/` | `test_sim.gd` (rules, learning, saves), `test_game.gd` (plays the scene). |

## Rules

- A rule belongs in `sim/`. Actions return `""` or a reason shown to the player.
- UI text is English. GDScript is typed.
- WebGL 2 only: no SDFGI, SSR, SSAO or volumetric fog.
- `COL_*` meshes in the `.glb` files are collision hulls; `Build3D.model` removes them.
- Never `git add -A`: there are untracked local assets under `assets/`.

## Test

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

Expected: `TOTAL FAILURES: 0`, exit code 0. Headless tests do not check how things look.
