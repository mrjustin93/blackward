# BLACKWARD: Neural Quarantine

A fast first-person horror shooter set in ten enclosed wards of an abandoned,
slightly futuristic asylum. Built for fast runs, with infected patients and staff,
shotgun and rifle combat, abilities, rechargeable grenades, and jump scares.

Current source baseline: **v0.5.1**, including Xbox hot swap and the flight-controller filter.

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
On Windows, `Play.cmd`, `Edit-in-Godot.cmd`, and `Build.cmd` accept an optional
`GODOT_BIN` environment variable pointing to your Godot executable.

## Controls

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
- `visuals.gd`: weapon visuals; `grenade.gd`: grenade behavior.
- `hud.gd` / `control_hints.gd`: interface and input-specific prompts.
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
```

These verify simulated input and game behavior. They do not replace visual review,
physical controller checks, or playing through the game.

## Windows export

Install export templates matching your Godot version. Create a `build` folder and
export the **Windows Desktop** preset to `build/Blackward.exe`, or run `Build.cmd`.
Share both the exported executable and its PCK. Exports stay out of Git.

## Collaboration and asset rights

See [CONTRIBUTING.md](CONTRIBUTING.md) for a short branch-and-pull-request workflow.
This public repository does not grant a general open-source license for the original
game code or original assets. Ask the project owner before redistributing those.

The five infected models by **vinish.dev** retain their **CC BY 4.0** license;
see [CREDITS.txt](CREDITS.txt) for attribution and adaptations. Environment texture
images were generated with AI and their preparation prompt is in `assets/materials/PROMPT.txt`.
Godot license and third-party notices are retained separately. No engine binary is bundled.

![Five infected appearances](docs/Infected-Lineup.png)
