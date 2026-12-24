# AGENTS.md

## Layout

| Path | Contents |
| --- | --- |
| `sim/` | All game state and rules (`GameSim`, `Rig`, `PartDB`, `ai/`). No nodes. |
| `game/` | 3D view and UI. Reads the sim; changes it only through `GameSim` methods. |
| `sim/crew.gd`, `sim/mascot.gd`, `sim/upkeep.gd` | The girls and their roles, Blubi (stages, jobs, advice, pranks), and dust, wear, mess and the router. |
| `sim/delivery.gd`, `game/delivery_view.gd` | Parts on their way, and the courier (Hiyori) who brings them and takes the signature. |
| `data/es.json` | Spanish text, keyed by the English text. |
| `data/parts.json` | Part catalog. A new part is one entry plus `assets/models/<id>.glb`. |
| `tools/import_pack.py` | Turns the PC parts pack into the game's models: three levels of detail and shared WebP textures. |
| `tools/blender/` | Generates the bench, server and workshop models, Blubi, the crew (`crew_kit.py` fits every face to the same measures), their hand tools, and the garage with the town outside. |
| `game/figure.gd` | A crew model: poses, hands on tools (IK), faces, ears and tail. `game/worker.gd` moves her; `game/crew_view.gd` says where each job is done. |
| `assets/audio/` | The game's sounds. `game/sfx.gd` maps each event to its recordings. |
| `tests/` | One suite per file: `sim` (rules, saves), `parts` (real sizes, cables, sounds), `game`, `rack`, `controls` and `crew` (play the scene). |

## Rules

- A rule belongs in `sim/`. Actions return `""` or a reason shown to the player.
- The UI is in English and Spanish. Write the text in English inside `Lang.t("... %s", [args])` and add it to `data/es.json`;
  fixed texts of labels and buttons translate by themselves. The `sim` suite lists what is missing. GDScript is typed.
- Saves: raise `SAVE_VERSION` or give new keys a default. Old saves must keep loading.
- What a role or Blubi does is a rule and lives in `sim/`; `game/` only shows it. Everything they do can also be done by hand.
- The crew are adults in work clothes. Blubi's look follows the author's reference images; no names or logos of real products on her.
- Whoever works holds what she works with: `Figure.held_error` stays under 2 cm (the `crew` suite checks it).
- Walks go forwards: the planted foot goes back at her speed and the knee folds only while the foot comes forward (the `crew` suite checks it).
- The garage's soft shadows are baked into its vertex colours: after moving furniture, rebuild it. Its collisions are in `garage.gd`.
- WebGL 2 only: no SDFGI, SSR, SSAO or volumetric fog.
- `COL_*` meshes in the `.glb` files are collision hulls; `Build3D.model` removes them.
- The pack has no `COL_*` meshes: `Hotspot` boxes and `StaticBody3D` boxes do that job.
- Near models show `LOD0`, farther ones `LOD1` and `LOD2` (`Build3D.LOD_NEAR`, `LOD_FAR`). Use `Build3D.meshes` to skip the copies.
- Models are 1:1 in metres and stay that way in the game. A part's origin is where it seats;
  `PORT_*` nodes are connectors (Y points out along the cable), `SLOT_*` nodes are seats.
- Do not edit the generated `.glb` files by hand: change their script and rebuild. Parts, plugs and cases come from the pack.
- Use only the recordings in `assets/audio/` for sound; do not replace them with generated ones.
- `main` is the downloadable game. The browser demo lives in the branch `demo`; keep its code out of `main`.
- Shared work goes to `main` first, then `git merge main` into `demo`.
- Shaders and effects first seen during play belong in `Build3D.warm_up`, or a browser stalls.
- Never `git add -A`: there are untracked local assets under `assets/ui` and `assets/props`.

## Models

```powershell
python tools\blender\make_textures.py
blender -b --python tools\blender\build_parts.py -- gpu_varro_spark
blender -b --python tools\blender\render.py -- out.png bench
```

`build_parts.py` without ids rebuilds everything it makes, including older versions of the parts: do not run it without ids,
or the pack's parts are lost.

```powershell
python tools\import_pack.py C:\path\to\pc-parts-pack\dist
python tools\blender\make_blubi_face.py
blender -b --factory-startup --python tools\blender\build_blubi.py
blender -b --factory-startup --python tools\blender\build_crew.py -- path\to\sources engineer
python tools\blender\paint_crew.py path\to\sources engineer
blender -b --factory-startup --python tools\blender\build_props.py
python tools\blender\paint_garage.py
blender -b --factory-startup --python tools\blender\build_garage.py
```

`make_blubi_face.py` draws her expressions and the cloth of her dress. `build_mess.py` (same way as `build_blubi.py`) makes the `mess_*` models, the air duster and Blubi's bed, tablet and feather duster.
Her colours are painted in sRGB and `faithful` in `game/toon.gd` undoes the garage's AgX (contrast 1.25, white 16.29): change both together.

## Test

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

Add `-Suites game,rack` to run only some.

Expected: `SUITES FAILED: 0 of 6`, exit code 0. Headless tests do not check how things look.
