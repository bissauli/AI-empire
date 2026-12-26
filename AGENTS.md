# AGENTS.md

## Layout

| Path | Contents |
| --- | --- |
| `sim/` | All game state and rules (`GameSim`, `Rig`, `PartDB`, `ai/`). No nodes. |
| `game/` | 3D view and UI. Reads the sim; changes it only through `GameSim` methods. |
| `sim/crew.gd`, `sim/mascot.gd`, `sim/upkeep.gd` | The girls and their roles, Blubi (stages, jobs, advice, pranks), and dust, wear, mess and the router. |
| `sim/hiring.gd`, `data/resumes.json` | Applications: résumés, visits, questions, doubts, coming back improved. The contract itself is `GameSim.hire`. |
| `game/interview.gd`, `game/resume_sheet.gd`, `game/signature.gd` | The interview on the stools and the contract, the paper of each résumé, and how each girl signs. |
| `sim/bounties.gd`, `game/mailbox.gd`, `data/clients.json` | Letters from clients: jobs that use part of the PC, with deadlines, reputation and shady ones. |
| `game/extras.gd`, `game/lab_view.gd` | The MORE sheet of the computer and its two labs. |
| `sim/market.gd`, `events.gd`, `used.gd`, `inbox.gd`, `history.gd`, `odd_job.gd`, `lab.gd` | Rivals and reputation, events, used and dead parts, users' lines, graphs and archive, odd work, vision and maze. |
| `sim/delivery.gd`, `game/delivery_view.gd` | Parts on their way, and the courier (Hiyori) who brings them and takes the signature. |
| `sim/tasks.gd`, `game/notebook.gd` | The folder (key T): the state of the garage with the build checklist, and the tasks with what each one asks for and its prize. |
| `sim/places.gd`, `game/homes.gd` | The places one can own, where their racks and fittings stand, buying and moving, and their screen on the computer. |
| `sim/moving.gd`, `game/moving_view.gd` | Moving day: Hiyori's truck, what there is to carry and in which order, who carries it, and how it is shown. |
| `sim/rack.gd`, `game/rack_view.gd` | All the server racks. Bays are numbered through every frame: `frame * Rack.BAYS + bay`. One `RackView` per frame. |
| `sim/power.gd`, `game/panel_sheet.gd`, `game/lamps.gd` | The circuits of each place, each with its breaker; the sheet at the breaker box; and the lamps that go out. |
| `sim/fittings.gd`, `game/hall_view.gd`, `game/fitting_view.gd` | What is bolted to the warehouse: air conditioners, coolers, batteries, generator and cold aisle. |
| `sim/loose.gd`, `game/loose_view.gd` | What is left anywhere (parts, delivery boxes, moved things), the bin and the ghost of where the hands' load would land. |
| `sim/cheats.gd`, `game/debug_menu.gd` | The F2 shortcuts for testing. Only in debug builds. |
| `game/paper.gd` | The look of the interface: torn paper, school sheets, folders and the theme. `cutout.gd` makes titles of cut-out letters, `polaroid.gd` the photos. |
| `data/es.json` | Spanish text, keyed by the English text. |
| `data/parts.json` | Part catalog. A new part is one entry plus `assets/models/<id>.glb`. |
| `tools/import_pack.py` | Turns the PC parts pack into the game's models: three levels of detail and shared WebP textures. |
| `tools/blender/` | Generates the bench, server and workshop models, Blubi, the crew (`crew_kit.py` fits every face to the same measures), their hand tools, the garage, the street (`build_street.py`), the warehouse (`build_warehouse.py`), its equipment (`build_hall.py`) and moving day (`build_moving.py`). |
| `game/figure.gd` | A crew model: poses, hands on tools (IK), faces and ears. `game/tail.gd` swings the tail. `game/worker.gd` moves her; `game/crew_view.gd` says where each job is done. |
| `game/grasp.gd` | Closes the fingers on what a hand holds, joint by joint until they touch it. The shape of each tool is in `Figure.SHAPES`. |
| `game/station_screen.gd` | What the monitor on the desk shows while nobody uses it. |
| `game/sitting.gd` | Sitting down at the computer and going into its screen; getting up is the same clock backwards. The chair is a model of its own (`chair.glb`, made by `build_garage.py`). |
| `assets/audio/` | The game's sounds. `game/sfx.gd` maps each event to its recordings. |
| `tests/` | One suite per file: `sim` (rules, saves), `parts` (real sizes, cables, sounds), `game`, `rack`, `controls`, `crew`, `hall` (the warehouse), `move` (moving day) and `panel` (electricity), which play the scene. |

## Rules

- A rule belongs in `sim/`. Actions return `""` or a reason shown to the player.
- The UI is in English and Spanish. Write the text in English inside `Lang.t("... %s", [args])` and add it to `data/es.json`;
  fixed texts of labels and buttons translate by themselves. The `sim` suite lists what is missing. GDScript is typed.
- Saves: raise `SAVE_VERSION` or give new keys a default. Old saves must keep loading.
- What a role or Blubi does is a rule and lives in `sim/`; `game/` only shows it. Everything they do can also be done by hand.
- The crew are adults in work clothes. Blubi is adapted from maha0525's model (CC BY-NC-SA 4.0, credits beside it): keep the credit in every build, and do not sell one with her; no names or logos of real products on her.
- Nobody works before both have signed. Each girl is between 18 and 24, and her résumé and signature are hers alone: no generic text.
- Seated, the front of a skirt follows the thighs (`Figure._add_lap`, `_skirts`), or it sinks into them.
- Whoever works holds what she works with: `Figure.held_error` stays under 2 cm (the `crew` suite checks it).
- Fingers touch what they hold and never go into it: a new tool needs its shape in `Figure.SHAPES` (the `crew` suite checks it).
- Walks go forwards: the planted foot goes back at her speed and the knee folds only while the foot comes forward (the `crew` suite checks it).
- The garage's soft shadows are baked into its vertex colours: after moving furniture, rebuild it. Its collisions are in `garage.gd`.
- The street is one closed block, `Loose.FRONT`, and nobody walks out of it: one gets elsewhere by buying a place and moving.
  `build_street.py` makes it and writes `data/street.json`, what stops the player there; its own check keeps the doors, the buttons and the truck's place free.
- Every place has the same room in front, with the same furniture in the same spots: `Garage`'s positions serve them all.
  A hall is added beside and behind it. `build_warehouse.py` writes `data/warehouse.json`, its walls and columns.
- The roof of the warehouse is in two models, outside (`build_street.py`) and inside (`build_warehouse.py`): change both together.
- Fittings and wiring stay with the building. Racks, parts and what is lying about move; racks that do not fit stay behind, off.
- What lies about is packed as the truck arrives and waits in the piles of `Moving.PILES`, out of the way of those who carry.
- A move is instant while `sim.moving.enabled` is off, as in most suites. Nothing can be installed or switched on while one is on.
- WebGL 2 only: no SDFGI, SSR, SSAO or volumetric fog.
- `COL_*` meshes in the `.glb` files are collision hulls; `Build3D.model` removes them.
- The pack has no `COL_*` meshes: `Hotspot` boxes and `StaticBody3D` boxes do that job.
- Near models show `LOD0`, farther ones `LOD1` and `LOD2` (`Build3D.LOD_NEAR`, `LOD_FAR`). Use `Build3D.meshes` to skip the copies.
- Models are 1:1 in metres. The game shows PC parts bigger, or they are lost in the room: `Build3D.GROWN` for the whole bench
  (`BenchView` still works in real metres inside) and `Build3D.GROWS` for parts on the shelf, in the hands and lying around.
  Rack gear stays 1:1. A part's origin is where it seats;
  `PORT_*` nodes are connectors (Y points out along the cable), `SLOT_*` nodes are seats.
- Do not edit the generated `.glb` files by hand: change their script and rebuild. Parts, plugs and cases come from the pack.
- Tails hang and swing by physics. They are stiff only in a fright, hide when she is sad and wag when she is happy (the `crew` suite checks it).
- The HUD keeps only the money and one line of news. Hints pass and leave; anything to consult goes in the folder (`game/notebook.gd`).
- No list of controls anywhere on screen (title, HUD, menus).
- The player looks at Blubi from above: her bangs end over her brows and she raises her head, or her face is lost.
- Interface pieces come from `Paper` (`strip`, `sheet`, `card`, `cut`, `folder`); do not add flat dark boxes. Text on them is dark: `Paper.ink_on` picks it.
- A new thing to do in the game gets a task in `sim/tasks.gd` and, if it is slow to reach, a shortcut in `sim/cheats.gd`.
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
blender -b --factory-startup --python tools\blender\build_blubi.py -- path\to\DeepSeek-chan-Chibi.vrm
blender -b --factory-startup --python tools\blender\build_crew.py -- path\to\sources engineer
python tools\blender\paint_crew.py path\to\sources engineer
blender -b --factory-startup --python tools\blender\build_props.py
python tools\blender\paint_garage.py
blender -b --factory-startup --python tools\blender\build_garage.py
blender -b --factory-startup --python tools\blender\build_street.py
blender -b --factory-startup --python tools\blender\build_warehouse.py
blender -b --factory-startup --python tools\blender\build_hall.py -- hall_crac hall_wall_ac
blender -b --factory-startup --python tools\blender\build_moving.py
```

```powershell
blender -b --factory-startup --python tools\blender\build_station.py -- workstation van parcel
blender -b --factory-startup --python tools\blender\build_items.py -- router mess_can
python tools\make_paper.py
godot --path . --script res://tools/portraits.gd
```

`build_station.py` makes the player's computer, the van and the parcel; `build_items.py` the router, the care kit and what ends up on the floor.
`portraits.gd` photographs the crew for the dialogues: run it again (with a window) after changing a face.

`build_blubi.py` turns the source model into Blubi: skeleton, expressions and pictures. `game/blubi.gd` turns her bones about the axes of the model (`_bend`).
`build_mess.py` (same way as `build_blubi.py`) makes Blubi's bed, tablet and feather duster.
Her colours are in sRGB and `faithful` in `game/toon.gd` undoes the garage's AgX (contrast 1.25, white 16.29): change both together.

## Test

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

Add `-Suites game,rack` to run only some.

Expected: `SUITES FAILED: 0 of 9`, exit code 0. Headless tests do not check how things look.
