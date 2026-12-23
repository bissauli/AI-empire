# FEEL_SPEC.md — Build Loop Feel & Interaction Grammar

> **Status:** v1.1 (Phase 1 — playtester choices applied; ready for final sign-off)  
> **Platform:** Desktop (Mouse + Keyboard only — no gamepad/controller support)  
> **Scope:** All PC, server-chassis, 42U rack, and cabling build interactions.  
> **Rule:** Every numbered item (`FS-X.Y`) must be directly testable in-engine. Any tunable number below lives in a `FeelConfig` Resource or `@export` variable — never hardcoded in logic.

---

## Workshop prototype

The workshop uses a fixed view of the bench. The contract panel exposes the next action and shows GPU, AC and server status as the hardware changes.

## 1. Unified Control Scheme & Interaction Grammar

All buildable objects — loose PC parts, server blades, racks, props, internal cables, and external cables — share **one non-overlapping desktop control grammar** across two seamless modes:
- **Room Mode (First-Person):** Move around the workspace, pick up/place loose parts, cables, PCs, and racks on any valid surface, connect external cables, toggle external power/switches, and focus into Inspect/Build Mode.
- **Inspect / Build Mode (Close-Up Orbit — Primary Building Mode):** Focused close-up view of a container (PC case, server chassis, or 42U rack) for installing/removing internal parts, blades, panels, and internal cables. Supports nesting (e.g., Room → Rack → Server Chassis inside Rack).

### Control Table (Default Bindings — all stored in `project.godot` InputMap)

| ID | Action | Default Input | Room Mode Behavior | Inspect / Build Mode Behavior |
| :--- | :--- | :--- | :--- | :--- |
| **FS-1.1** | **Primary Action** (`build_primary`) | `Left-Click` (`LMB`) | • Empty hands + loose item/cable → **Pick up (toggle grab)**<br>• Carrying item/cable + valid surface → **Place there**<br>• Carrying cable + valid port → **Start / finish routing**<br>• Empty hands + switch/button/door/monitor → **Interact / Toggle** | • Empty hands + tray/bench item → **Pick up / select**<br>• Empty hands + installed part / blade / cable → **Detach & pick up into hand** (with dependency check)<br>• Carrying/selected part + valid slot → **Snap & Install**<br>• Carrying/selected part + valid surface → **Place there**<br>• Carrying cable + valid port → **Start / finish routing**<br>• Empty hands + removable panel/latch → **Toggle open/close** |
| **FS-1.2** | **Inspect / Build Focus** (`build_inspect`) | `F` | Aim at PC, server chassis, or rack → **Enter Inspect Mode** (smooth camera blend) | Step into nested container (if hovering one) or **Exit one level** back toward Room Mode |
| **FS-1.3** | **Pick Up Container / Quick Unplug** (`build_remove`) | `X` | Aim at connected external cable → **Unplug into hand** (ready to re-route or place on a surface); aim at movable PC/rack container → **Pick up container** (shows small red hover warning if cables are still connected) | Optional shortcut: detach aimed installed part, blade, or cable directly (identical to empty-hands `LMB`) |
| **FS-1.4** | **Rotate** (`build_rotate`) | `R` (`Shift+R` reverse / fine) | Rotate carried item or placement ghost by **+90° Y** (`Shift+R`: -90°; `Alt+R`: +15° fine) | Rotate selected/carried part if slot supports multiple orientations (never removes parts!) |
| **FS-1.5** | **Cancel / Orbit** (`build_cancel` / `cam_orbit`) | `Right-Click` (`RMB`) / `Esc` | `RMB` or `Esc`: cancel active cable routing (returns cable to hand) or cancel moving a container (restores original pose) | `RMB + Drag` (or `MMB + Drag`): **Orbit camera**. `RMB` quick tap (< 180 ms, < 4 px drag) or `Esc`: cancel current selection/cable routing; `Esc` with nothing active exits one level |
| **FS-1.6** | **Undo / Redo** (`build_undo` / `build_redo`) | `Ctrl+Z` / `Ctrl+Y` (`Ctrl+Shift+Z`) | Undoes / redoes last build, place, move, remove, or cable command | Identical — works seamlessly across mode transitions |
| **FS-1.7** | **Move / Pan** (`move_*`, `sprint`) | `WASD` + `Shift` | Walk (`4.4 m/s`) / Sprint (`7.0 m/s`) | Pan / vertical elevator along tall containers (e.g., slide orbit pivot along 42U rack height `U1`–`U42`) |
| **FS-1.8** | **Zoom** (`cam_zoom_in` / `out`) | `Scroll Wheel` | Optional placement distance nudge when holding `Ctrl` | Smooth orbit zoom (`0.35 m` – `1.60 m`, scaled to container bounds) |
| **FS-1.9** | **Camera View Presets** (`view_preset_1..4`) | `1` / `2` / `3` / `4` | *(Unused in Room Mode)* | Snap/blend orbit to Front / Interior / Rear I/O / Top views of active container |
| **FS-1.10** | **Parts Tray / Help / Debug** | `Tab` / `H` / `F3` | `Tab`: inventory/parts tray · `H`: controls overlay · `F3`: Feel/Perf debug overlay | Identical |

### Mandatory Grammar Invariants
- **FS-1.11 (Click-to-Place Everywhere — Including Cables):** Any loose item **including coiled power and network cables** can be picked up with `LMB` and placed onto **any valid horizontal surface** (floor, workbench, rack shelf, top of a case) by aiming there and pressing `LMB`. Cables are never "trapped" in connect-only mode.
- **FS-1.12 (Cable Routing Cancel Returns Cable to Hand):** Pressing `RMB` or `Esc` after clicking Port A cancels the live cable preview and returns the cable to the player's hand so they can either pick a different port or `LMB`-place the cable down on a surface.
- **FS-1.13 (Single-Purpose Keys):** `R` **only** rotates (never removes parts or unplugs cables). `RMB` **only** cancels (tap) or orbits (drag in Inspect Mode). `LMB` with empty hands always picks up/detaches; `LMB` while carrying always places/installs/connects. `X` handles Room-Mode container pickup & quick cable unplugging. No key has contradictory side effects across modes.
- **FS-1.14 (Unified Recursive Container Grammar):** Installing a GPU into a PC motherboard, a motherboard into a server chassis, or a 4U server chassis into a 42U rack uses the **exact same** Hover → Ghost Preview → Magnetic Snap → `LMB` Install → Empty-Hands `LMB` Remove → `Ctrl+Z` Undo loop.

---

## 2. Feedback Matrix (Every Interaction State)

Every state must provide **clear visual + text/icon + motion + audio** feedback. Color is **never** the sole indicator (always paired with text/icon for colorblind readability).

| ID | State | Visual Feedback | HUD / Prompt Feedback | Motion / Animation | Audio Event |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **FS-2.1** | **Hover** | Subtle cyan outline/overlay (`alpha 0.22`) on hovered item, port, or container; world/cursor tooltip | Crosshair expands (5→8 px); prompt shows item/slot name + valid key hint (`[LMB] Pick up`, `[F] Inspect`). **If hovering a wired PC/rack to pick up, display a small red warning line:** *"Picking up now will disconnect plugged-in cables."* | Subtle 60 ms highlight ease-in | `hover_tick` (very soft, rate-limited ≥ 60 ms) |
| **FS-2.2** | **Selected (Inspect)** | Active slot/part badge highlighted; compatible empty slots on the container softly pulse | Cursor pill shows selected part name + key stats (e.g., `2U · 250W`) | Subtle pulse (1.5 Hz, low amplitude) | `ui_select` |
| **FS-2.3** | **Carrying** | Item held cleanly in lower-right hand offset (or translucent placement ghost for large rigs/racks); valid surfaces show landing ghost; valid ports show pulsing beacons | Bottom-center pill shows held item name + `[LMB] Place · [R] Rotate · [RMB] Cancel` | Gently damped follow lag (never wobbles over crosshair) | `pickup` (weight-tiered: small / medium / heavy) |
| **FS-2.4** | **Valid Slot / Surface** | Translucent **emerald/cyan** ghost seated flush in the target slot or on the target surface; magnetic preview pulls smoothly into slot alignment | Prompt switches to action confirmation (`[LMB] Install into PCIe Slot 1` / `[LMB] Place here`) | Smooth magnetic pull toward slot center (`≤ 80 ms` glide) | `slot_magnet_enter` (soft magnetic click) |
| **FS-2.5** | **Invalid Slot / Blocked Placement** | Translucent **red** ghost/tint with warning icon (`!`) | **Plain-language reason** displayed directly beside cursor/crosshair (e.g., *"Needs 2U free (only 1U at U14)"*, *"Remove Side Panel first"*, *"Cable too short: 3.4m / 2.6m"*, *"Blocked by Workbench"*) | No magnetic snap; if clicked, 150 ms micro-shake (`≤ 4 mm`) | `error_reject` (soft low thud — never harsh buzz) |
| **FS-2.6** | **Snapped / Installed** | Ghost replaced by solid part; brief 180 ms rim/emissive confirmation flash; slot beacon turns off | Optional compact confirmation toast (only for notable events; no toast spam on routine installs) | Slide-in along slot axis (`140 ms`, `TRANS_CUBIC`) + micro-settle (`≤ 40 ms` seat lock) | `part_snap_install` (tactile click + latch/thud scaled by part size) |
| **FS-2.7** | **Connected (Cable)** | Plug seats flush into port; Verlet cable drapes & settles; port LED transitions amber → energized green (power) or cyan (network) | Prompt updates to port status; cable stretch meter clears | Plug seat tween (`100 ms`); Verlet settles cleanly to sleep (`≤ 1.5 s`) | `cable_plug_in` (crisp connector click) |
| **FS-2.8** | **Powered On** | Emissive status LEDs illuminate green/cyan (emissive materials, **not** real lights); fans ramp up smoothly | Container status badge reads `ONLINE` + live watts/temp | Fans accelerate smoothly over `600 ms` | `power_on_beep` + `fan_spinup` → attenuated 3D `fan_loop` |
| **FS-2.9** | **Unpowered / Removed** | Emissive LEDs dim; fans spin down smoothly; detached part slides cleanly out of slot | Plain-language status (`OFF`, `NO POWER`, `BREAKER TRIPPED`) | Slide-out (`120 ms`) / fan spindown (`800 ms`) | `part_remove` / `cable_unplug` / `power_off_spindown` |
| **FS-2.10** | **Error / Boot Failure** | Failing part/port/breaker pulses amber/red when inspected | Plain-language diagnostic checklist ordered by fix priority (e.g., *"1. Connect 24-pin ATX cable"*) | 150 ms micro-shake on failed action | `error_reject` (or `breaker_trip` clunk for overload) |

---

## 3. Timing & Tuning Targets

All values below are **starting defaults** exposed in a tunable `FeelConfig` Resource (adjustable live in Phase 3's debug overlay):

| ID | Metric | Default | Hard Budget / Rule |
| :--- | :--- | :--- | :--- |
| **FS-3.1** | Input-to-visual response | **≤ 33 ms** (1–2 frames @ 60 FPS) | Must never exceed **100 ms** |
| **FS-3.2** | Snap pull radius (small PC parts) | **0.18 m** (world) / **48 px** (screen cone in Inspect Mode) | Must feel forgiving without hijacking neighboring slots |
| **FS-3.3** | Snap pull radius (rack blades / chassis) | **0.28 m** (world) | Snaps cleanly to nearest valid `U` alignment |
| **FS-3.4** | Snap pull radius (cable ports) | **0.14 m** (world) | Targets port even when aiming slightly off-center |
| **FS-3.5** | Snap slide-in duration | **140 ms** (`TRANS_CUBIC`, `EASE_OUT`) | Range `100–180 ms` |
| **FS-3.6** | Settle / latch duration | **40 ms** (total snap + settle = **180 ms**) | Total settle must stay **< 200 ms** |
| **FS-3.7** | Rotation step interpolation | **90 ms** visual ease (logical angle updates immediately) | Rapid `R` taps must never be dropped |
| **FS-3.8** | Room ↔ Inspect camera blend | **250 ms** (`TRANS_CUBIC`, `EASE_IN_OUT`) | Interruptible; never teleports abruptly |
| **FS-3.9** | Side-panel / rack-rail slide | **240 ms** (`TRANS_CUBIC`, `EASE_OUT`) | Does not block input after `120 ms` |
| **FS-3.10** | Error shake duration | **150 ms**, amplitude `≤ 4 mm` | Damped sine; never shifts final transform |
| **FS-3.11** | Cable Verlet sleep threshold | Settles in **≤ 1.5 s** (displacement `< 4 mm` for `0.5 s`) | Zero per-frame mesh rebuilds once settled |

---

## 4. Safety & Recovery Rules

| ID | Rule | Verification Test |
| :--- | :--- | :--- |
| **FS-4.1** | **Player can never get stuck in a mode or cursor state.** | Pressing `Esc` repeatedly from any nested state (cable routing, Inspect Mode, nested chassis, UI overlay) always returns cleanly to Room Mode with captured mouse and zero active ghosts. |
| **FS-4.2** | **Parts can never fall out of the world.** | Placing uses surface-aligned ghost validation (no wild physics throws). A bounds watchdog (`y < -1.0` or outside room AABB) automatically recovers any stray `RigidBody3D` to the workbench recovery zone with a notification. |
| **FS-4.3** | **No permanent clipping / interpenetration.** | Before confirming any surface placement (`LMB`), an overlap check verifies the bounding volume is clear of walls, benches, and other objects; blocked placements stay red with a plain-language reason. |
| **FS-4.4** | **Every build action is undoable & redoable.** | Install, Remove, Place, Move Container, Toggle Panel, Connect Cable, and Disconnect Cable all push onto a `CommandHistory` stack (default depth **50**). `Ctrl+Z` / `Ctrl+Y` leaves zero orphaned nodes, ghost meshes, or stale power/network states. |
| **FS-4.5** | **Invalid hardware states are prevented or clearly recoverable.** | Dependency rules block illegal removals (e.g., CPU under Cooler, Motherboard with parts mounted) with a plain-language message naming the blocker. Powering on with incomplete/overloaded hardware never crashes; diagnostics list exact missing steps. |
| **FS-4.6** | **Moving a container never corrupts its build.** | Hovering a wired PC or rack shows a small red warning (*"Picking up now will disconnect plugged-in cables"*). Picking it up without unplugging first preserves 100% of installed internal parts and realistically unplugs connected external cables (with unplug SFX + Verlet drop/drape into recoverable loose cable items on the surface). The entire move + cable disconnect is fully undoable (`Ctrl+Z`). |
| **FS-4.7** | **Zero silent failures.** | Every rejected click (`LMB` or `X`) produces both an audio cue (`error_reject`) and a plain-language reason on screen. |

---

## 5. Camera & Movement Rules

- **FS-5.1 (Room Mode Camera):** First-person camera (`FOV 74°`, tunable `65°–90°`; `near 0.05 m`; pitch clamped `-82°` to `+82°`). Zero forced head-bob. Movement stops smoothly (`damping`) with no ice-skating.
- **FS-5.2 (Carrying Visibility):** Small held items sit at lower-right `HoldPoint` with damped spring follow so the center crosshair and target slot/surface remain 100% unobstructed. Large items (PC cases, server blades, racks) hide the opaque carry mesh and show a translucent ghost at the aimed placement surface.
- **FS-5.3 (Inspect Mode Framing):** Entering Inspect Mode smoothly blends the camera (`250 ms`) to frame the container's bounding box (`FOV 56°`, `near 0.03 m`, default distance derived from container size).
- **FS-5.4 (Tall Rack Inspection):** When inspecting a tall container (e.g., 42U rack), `W`/`S` (or `Middle-Drag` vertical) smoothly pans the orbit pivot vertically along the container height (`bottom` to `top`) so bottom U1 and top U42 slots are equally comfortable to work on.
- **FS-5.5 (Auto-Clear Obstructions):** Any world prop sitting directly between the Inspect camera and the active container is temporarily hidden/dithered using a clean visibility/occluder check (never hardcoded node names) and guaranteed restored on exit.
- **FS-5.6 (HUD Hygiene):** When entering Inspect Mode, the FPS center crosshair hides immediately and the free desktop cursor + cursor-attached hover pill takes over.

---

## 6. Audio Rules

- **FS-6.1 (Event-Driven Decoupling):** All sound playback is triggered by subscribing to `GameEvents` signals in a dedicated `BuildAudioController` — zero `AudioStreamPlayer` calls inside `Slot`, `Rack`, or `PartData`.
- **FS-6.2 (Anti-Robotic Variation):** Every repeatable SFX event uses **3–4 sample variations** (or procedural pitch/filter variants in Phase 3 grey-box) with randomized pitch (`±6%` to `±8%`) and subtle volume jitter (`±1 dB`).
- **FS-6.3 (Rate Limiting & Voice Cap):** Rapid hover events have a minimum cooldown of **60 ms**; simultaneous identical SFX are capped at **4 voices** to prevent distortion during undo/batch operations.
- **FS-6.4 (Spatialization & Mix):** World actions (snap, cable plug, fan loop, breaker clunk) play through 3D `AudioStreamPlayer3D` at the slot/port position; UI/error/undo cues play 2D on the `UI` bus.
- **FS-6.5 (Required Event Coverage):** Minimum sound hooks wired from Phase 3 onward:
  `hover_tick`, `pickup_small`, `pickup_heavy`, `place_surface`, `rotate_click`, `slot_magnet_enter`, `part_snap_small`, `part_snap_heavy`, `part_remove`, `cable_plug_in`, `cable_unplug`, `panel_slide`, `power_on`, `power_off`, `fan_loop`, `error_reject`, `undo_redo`.

---

## 7. Accessibility & Live Tuning (Desktop)

- **FS-7.1 (Full Key Rebinding):** Zero hardcoded `KEY_*` checks in gameplay scripts; all actions live in `InputMap` and persist to a user settings file (`user://settings.cfg`).
- **FS-7.2 (Sensitivity Controls):** Independent sliders for **Room Mouse Sensitivity** (`0.2×`–`3.0×`), **Inspect Orbit Sensitivity** (`0.2×`–`3.0×`), and **Invert Y** toggle.
- **FS-7.3 (Audio Bus Sliders):** Separate `Master`, `SFX`, `Ambience/Fans`, and `UI` volume sliders (`0%`–`100%`) plus Mute toggle.
- **FS-7.4 (Readable Text & Colorblind Safety):** Minimum `13 px` body / `14 px` prompt font at 1080p, dark semi-opaque backing pills (`≥ 0.85` alpha) with crisp contrast, UI scale setting (`100%`–`150%`), and icon + text paired with every color state.
- **FS-7.5 (Live Feel Tuning Panel):** `F3` opens a lightweight live-tweak overlay (Phase 3+) exposing `snap_pull_radius`, `snap_duration_ms`, `settle_duration_ms`, `orbit_sensitivity`, and `camera_blend_ms` for instant playtest iteration.

---

## 8. Phase Gate Checklist (Re-Run After Phases 3, 5, 7, 8)

- [ ] **Control Consistency:** `LMB` picks up, places on surfaces, snaps into slots, and connects cables (including picking up & placing coiled cables on any surface).
- [ ] **Zero Key Collisions:** `R` only rotates, `LMB` empty-hands picks up/detaches installed parts in Inspect Mode, `X` picks up containers / quick-unplugs, `RMB` only cancels/orbits, `F` only toggles Inspect Mode.
- [ ] **Feedback Completeness:** All 10 states (`FS-2.1`–`FS-2.10`) produce visual + plain-language text + motion + audio feedback.
- [ ] **Timing Targets Met:** Input response `< 100 ms`, snap + settle `< 200 ms`, zero input drop during animations.
- [ ] **Safety Verified:** `Esc` recovers from every state; no part falls out of bounds or clips permanently; 50-step Undo/Redo works cleanly across installs, moves, removals, and cables.
- [ ] **Fresh Playtester Check (Phase 3 Exit):** 3–5 unguided testers complete a full rack + chassis + GPU + power + remove + undo loop without verbal instructions.

---

## 9. Phase 5B — Cables, Ports & Connections Rules (`FS-9.x`)

- **FS-9.1 — Assisted Alignment Default:** Assisted mode is enabled by default so compatible plugs auto-orient to the target port keying on hover and seat cleanly on `LMB` (optional manual alignment mode remains toggleable).
- **FS-9.2 — Real Physical Length & Over-Stretch Unplug:** `1 Godot unit = 1 meter`. Every cable simulates its true `length_m` (showing real slack when shorter than max length). Pulling/walking past `length_m` visually tenses the cable and safely unplugs the carried/stretched end back into hand (never breaking state; fully undoable).
- **FS-9.3 — Simple Dust Caps:** Empty fiber/SFP+ ports display a protective dust cap that pops off automatically with a single click when plugging in a compatible connector.
- **FS-9.4 — Realistic Plugs & Headers:** Internal PC power/data cables (ATX 24-pin, EPS 8-pin, PCIe 6+2, 12V-2x6, SATA) and Front Panel headers use distinct keyed plugs and realistic insertion feedback.
- **FS-9.5 — Cable Dispenser:** Looking at the Cable Dispenser and clicking selects the desired cable family & length, deducts its price, and spawns the coiled cable ready to pick up.
- **FS-9.6 — English UI & Compatibility Reasons:** All port tooltips, speed/link states, and rejection reasons are displayed in clear English (e.g., `"This connector is RJ45 Modular Plug, but port 'LC Duplex Fiber' requires Optical Fiber."`).
- **FS-9.7 — Unified Cable Experience in Vertical Slice (Phase 6 Step 1):** `vertical_slice.tscn` shares the exact `CLPortNode`, `CLCableActor`, `CLCableVisual` (`CablePhysicsSim`), and pull-to-unplug overstretch behavior as `cable_lab.tscn`, while preserving red wired-rack move warnings, recoverable coiled cable drops, Undo/Redo, and Save/Load.
- **FS-9.8 — Inspect routing.** Select a loose coil in the tray. Port beacons reflect compatibility and routed distance. Preview follows the cursor independently of the room hand. V adds a guide, Backspace removes one and G toggles the rear rack channel on racks and mounted containers. These actions are rebindable. F3 adjusts rack_channel_clearance_m (default 0.04 m). Right-click cancels routing, then returns the coil.
- **FS-9.9 — Consistent interaction.** Cancel a route to keep the coil in hand. Cancel the grab to return it to its original pose. A successful install releases the hand and preserves Inspect. Blocked redo stays available. The tutorial waits for both power links and a GPU before asking for startup.
- **FS-9.10 — Room persistence.** Saving while carrying or moving an object prompts the player to finish the action. A rejected load leaves the current room intact.
