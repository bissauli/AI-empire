# AGENTS.md

## Layout

| Path | Contents |
| --- | --- |
| `sim/` | All game state and rules (`GameSim`, `Rig`, `PartDB`, `ai/`). No nodes. |
| `game/` | 3D view and UI. Reads the sim; changes it only through `GameSim` methods. |
| `data/parts.json` | Part catalog. A new part is one entry plus `assets/models/<id>.glb`. |
| `tools/blender/` | Generates the part, plug and server models and their textures. |
| `assets/audio/` | The game's sounds. `game/sfx.gd` maps each event to its recordings. |
| `tests/` | One suite per file: `sim` (rules, saves), `parts` (real sizes, cables, sounds), `game`, `rack` and `demo` (play the scene). |

## Rules

- A rule belongs in `sim/`. Actions return `""` or a reason shown to the player.
- UI text is English. GDScript is typed.
- WebGL 2 only: no SDFGI, SSR, SSAO or volumetric fog.
- `COL_*` meshes in the `.glb` files are collision hulls; `Build3D.model` removes them.
- Models are 1:1 in metres and stay that way in the game. A part's origin is where it seats;
  `PORT_*` nodes are connectors (Y points out along the cable), `SLOT_*` nodes are seats.
- Do not edit the generated `.glb` files by hand: change `build_parts.py` and rebuild.
- Use only the recordings in `assets/audio/` for sound; do not replace them with generated ones.
- This branch is the browser demo (`Edition.is_demo()`: export feature `demo`, or `-- --demo`). The
  downloadable game is `main`. Shared work goes there first, then `git merge main` here.
- Shaders and effects first seen during play belong in `Build3D.warm_up`, or a browser stalls.
- Never `git add -A`: there are untracked local assets under `assets/ui` and `assets/props`.

## Models

```powershell
python tools\blender\make_textures.py
blender -b --python tools\blender\build_parts.py -- gpu_varro_spark
blender -b --python tools\blender\render.py -- out.png bench
```

`build_parts.py` without ids rebuilds everything.

## Test

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

Add `-Suites demo,rack` to run only some.

Expected: `SUITES FAILED: 0 of 5`, exit code 0. Headless tests do not check how things look.
