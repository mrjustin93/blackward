# BLACKWARD: Neural Quarantine

A fast first-person horror shooter set in ten enclosed wards of an abandoned,
slightly futuristic asylum. Built for fast runs, with infected patients and staff,
shotgun and rifle combat, abilities, rechargeable grenades, and jump scares.

Current update: **v0.5.5**, with new encounters in The Field: the opening hare waits for your first steps before leaping toward your face, hidden treeline zombies rush when approached, three infected enter the Japanese Church after power is restored, and two more flank from the far side as you leave. Hares now have a 10% chance to drop supplies, and the samurai pursues much farther along the relay-to-Japanese Church trail, including when provoked by a shot.

The v0.5.4 improvements remain: darker Field nights, attacking/leaping hares whose dead eyes stop glowing, fast boss sprints and sword swings, larger frag visuals and silent player footsteps in both maps. The compact horror HUD, illustrated menus, darker minimaps and supply drops are retained. The original Wards layout, enemy balance and progression remain unchanged.

![Gameplay preview](docs/Preview.png)

## Play or edit

1. Clone this repository (or download and extract its ZIP).
2. Install **Godot 4.7.2 Standard**, the version used to build and validate this project.
   C#/.NET is not required. Get Godot from https://godotengine.org/download/.
3. In Godot's project manager, import `project.godot`. Allow the first asset import to finish.
4. Open the project and press **F6** on `main.tscn`, or **F5** to run the game.

The project uses Forward+ rendering and needs a compatible GPU. Engine binaries,
exported games, and `.godot` caches are intentionally excluded. All required source
models, textures, and audio are included; Git LFS and external asset downloads are not required.

Alternatively, with Godot on your PATH, run `godot --path .` or `godot --editor --path .`.
On Windows, open `Play.cmd` to reach the menu for **The Wards** and **The Field**.
Choose a map, then Play. This is the single launcher for both games; hosting and
joining are also available through Multiplayer on the same menu.

The launcher runs the current project files. It uses `GODOT_BIN` when set,
then checks for an adjacent Godot executable, Godot on PATH, and an engine
bundled in an existing build. It borrows only the engine from a build, so
older game packs cannot replace your current source. Set `GODOT_BIN` to the
full path of Godot 4.7.2 Standard if needed. `Edit-in-Godot.cmd` and `Build.cmd`
remain development tools and accept the same optional `GODOT_BIN` setting.

### Choose a map

Double-click `Play.cmd` and choose **The Wards** or **The Field** directly on the main menu. Click a map or use Left/Right (Xbox D-pad) to preview it; Up/Down selects a menu action, and Enter/A confirms. Controls includes keyboard/controller help and controller settings. The shared rooms Windows playtest adds **Multiplayer**: join The Field or The Wards, with three human slots per room and no player required to host. See [SHARED-ROOMS.md](docs/SHARED-ROOMS.md) for the new package, server, and public routing setup.

Joining an active multiplayer game places you beside a living teammate when there is safe space nearby; an empty room uses its normal start or checkpoint. The shared pause menu and north-up minimap show you in teal, numbered teammates in blue, downed teammates in red, and the objective in amber. Teammates beyond the minimap stay marked at its edge in their direction. To revive a downed teammate, stay within 2 metres for 2 seconds; both players see a progress bar. Progress resets if no living teammate stays close. Health pouches and ammo cases are collected automatically nearby; health restores up to 24 HP and each ammo case gives 6 shells plus 25 rifle rounds.

The playable field is 80 by 240 metres, ending at the treeline. The survey map is an overhead render of the level. Infected encounters surround the Japanese Church mission and relay, six additional groups occupy the southern meadow as you explore, and 67 hares inhabit the meadow and its southern extension.

Each hare rolls for a supply drop once on death: a 10% total chance, with health chosen one third of the time and ammo two thirds. Checkpoint state preserves the random sequence and dead hares, preventing duplicate death rewards.

The Field shares the original weapons, abilities, grenades, infected, supplies and combat sounds. From the southern spawn, head north across the tall grass to reach the timber Japanese Church, throw the breaker with **E / A**, then return to the field relay. To switch maps mid-run, pause with **Esc / Start**, then choose **Level select**. Controller settings and control help are available from both the main and pause menus.

![In-game views of the meadow, Japanese Church, and infected hare](docs/Night-Field.jpg)

## Controls

The separate [mobile browser playtest](https://blackward.saganweb.com/mobile/)
adds landscape touch controls for both maps. See [MOBILE-PLAYTEST.md](docs/MOBILE-PLAYTEST.md)
for controls, building, hosting, and current device-testing limits.

| Action | Keyboard / mouse | Xbox |
| --- | --- | --- |
| Move / aim | WASD / mouse | Left / right stick |
| Fire / aim down sights | Left / right mouse | RT / LT |
| Jump / crouch | Space / Ctrl | A / B |
| Flashlight | F | X |
| Cycle / execute ability | Q / Shift | D-pad left / LB |
| Cycle / throw grenade | E / G | D-pad right / RB |
| Shotgun / rifle | 1 / 2 | D-pad up / down |
| Pause | Esc | Start |
| Restart | R | Hold Y |

Input prompts switch automatically. Flight joysticks, throttles, HOTAS devices,
yokes, and pedals are ignored. Controller settings are accessible from the menu.

## Project map

- `game.gd`: game flow, player movement, combat, abilities, and controller routing.
- `level.gd`: ten-ward layout, props, collision, and navigation.
- `infected.gd` / `infected_visual.gd`: enemy behavior, rigged models, and animation.
- `field_encounters.gd`: Field treeline rushes, Japanese Church entry/flank encounters and their routing/checkpoint state.
- `visuals.gd`: weapon visuals; `grenade.gd`: grenade behavior.
- `hud.gd` / `hud_map.gd`: shared gameplay interface and actual map geography.
- `menu_ui.gd` / `ui_theme.gd` / `control_hints.gd`: menus, typography and input-specific prompts.
- `pickup_visual.gd`: cached health pouch and ammunition case meshes.
- `frag_visual.gd`: bounded contextual frag flash, dust, debris, sparks and grounded marks.
- `gamepad_filter.gd`: supported controller policy.
- `assets/` / `audio/`: editable runtime assets.
- `*_checks.gd`: automated behavior checks.

## Checks

Run these from the repository root after import. Replace `godot` with your Godot
console executable if needed. Each check must print its PASS result; inspect the
output for errors even if Godot returns exit code zero.

```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --quit-after 180 -- --smoke-test
godot --headless --path . --script res://flight_input_checks.gd --quit-after 1800
godot --headless --path . --script res://controller_checks.gd --quit-after 1800 -- --controller-test
godot --headless --path . --script res://mechanics_checks.gd --quit-after 900 -- --mechanics-test
godot --headless --path . --script res://infected_checks.gd --quit-after 900
godot --headless --path . --script res://night_field_checks.gd --quit-after 4800
godot --headless --path . --script res://hare_behavior_checks.gd --quit-after 2400
godot --headless --path . --script res://field_boss_checks.gd --quit-after 7200
godot --headless --path . --script res://field_encounter_checks.gd --quit-after 7200
```

These verify simulated input and game behavior. They do not replace visual review,
physical controller checks, or playing through the game.

## Windows export

Install export templates matching your Godot version. Create a `build` folder and
export the **Windows Desktop** preset to `build/Blackward.exe`, or run `Build.cmd`.
Share both the exported executable and its PCK. Exports stay out of Git.
For a portable playtest with a bundled engine, run `tools/Build-UI-Playtest.ps1 -Engine <path-to-Godot.exe>`. It creates a separate v0.5.5 folder and ZIP without overwriting earlier releases.

For the shared rooms playtest, run `tools/Build-Shared-Rooms.ps1 -Engine <path-to-Godot.exe>`.
It creates a new versioned folder and ZIP, preserving prior releases. The included
room supervisor runs unattended while the server PC is on; deployment instructions
are in [SHARED-ROOMS.md](docs/SHARED-ROOMS.md).

## Collaboration and asset rights

See [CONTRIBUTING.md](CONTRIBUTING.md) for a short branch-and-pull-request workflow.
This public repository does not grant a general open-source license for the original
game code or original assets. Ask the project owner before redistributing those.

The five infected models by **vinish.dev** retain their **CC BY 4.0** license;
see [CREDITS.txt](CREDITS.txt) for attribution and adaptations. Environment texture
images were generated with AI and their preparation prompt is in `assets/materials/PROMPT.txt`.
Godot license and third-party notices are retained separately. No engine binary is bundled.

![Five infected appearances](docs/Infected-Lineup.png)
