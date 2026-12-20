# RAZzle-dazzle

Use Godot 4.7.2 Standard. Start Blackward with Play.cmd, F5 in Godot, or Play.sh from the unpacked Linux bundle. Toggle to RAZzle-dazzle beside The Wards and The Field, then press Play. The Linux archive includes the official x86-64 editor binary to run the source offline. It imports local assets on first launch. Extract into a writable folder. If your desktop removes executable flags, run `bash Play.sh`. Use `bash Play.sh --rendering-method gl_compatibility` for the renderer used for review captures.

## Co-op

Select RAZzle-dazzle, then Multiplayer. Choose Host RAZ LAN and enter your LAN IPv4 address. Guests choose Join RAZ LAN and enter the host’s address. 127.0.0.1 is for two instances on one computer. Use the same build on all peers. This is Field-style direct WebSocket co-op for up to three players, with the host simulating gameplay. The default port is 18779. Use only on a trusted local network. No public relay, NAT traversal or split-screen mode is included in RAZ. Move next to a downed teammate for two seconds to revive them.

## Survive

Hold the lot or explore beyond it. After six waves, kill the alpha and clear the remaining hunters. Walk down the southwest gravel road and press X at the beacon to extract the team. The host can instead press N to start endless play. The final three threats are marked on the map.

- WASD to move, mouse to aim and fire, right mouse to focus, Space to jump, Ctrl to crouch, F for the light.
- 1 and 2 select shotgun or rifle. Collect the flamethrower at the bus station for slot 3. Q cycles abilities and Shift uses one. E cycles grenades and G throws.
- Walk near bottles to collect them. T throws beer, or unlit liquor if out of beer. V lights and throws liquor. Glass shatters on impact. Each run scatters 28 beer and four liquor bottles across the ditch, path, station and forest trail.
- During a break, press X to claim one random team offer per player. Z buys armor for four shared credits. C buys ammunition for two. Shock removes armor. The forest ghost cannot be killed. Leave the woods to break pursuit.
- B opens the bestiary. Use arrows to browse and B or Escape to close. The world continues in a live session.
- Controller shortcuts use Back plus LB or RB for glass or fire, A to claim or extract, D-pad left or right to buy armor or ammo, X for endless. Left stick click opens the bestiary. Other combat bindings follow Field.

## Build notes

The original project files retain their notices. See CREDITS.txt, GODOT-LICENSE.txt, embedded model credits, the fonts' OFL notices and assets/night_field/PROMPT.txt. The existing project's texture atlas, audio, sky, combat, fonts and networking are reused. The repository does not give an explicit blanket open-source license for its original content. This review copy assumes permission for internal collaboration only. No new third-party artwork was downloaded. New procedural scenery, sign and glass meshes are original. The launch backdrop is a Godot capture of the district.

The six character forms adapt the credited vinish.dev rigged assets under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Changes include vertex deformation, fur, an animated wolf morph, coloring, clothing, police insignia, ghost materials and animation timing. The portraits depict the same in-engine models.

Integration touches game.gd (map selection), hud.gd (objective), ui_checks.gd (navigation), friends_field.gd (guest bounds), field_flamer.gd (hunter type), rifle_optic.gd (hunter highlights), and menu_ui.gd (objectives, survey and results). New content is grouped under raz/. No existing level is replaced.

## Verification

Run `godot --headless --import` first from the project root. Use `godot --headless --fixed-fps 60 -s raz/run_checks.gd` and repeat with world_checks, hunter_checks, portrait_checks and bottles_checks. For the network check start `godot --headless -s raz/network_checks.gd -- --host-raz` then, once HOST_READY appears, run the same command with --join-raz in another terminal. Use the same unused BLACKWARD_TEAM_PORT for both.

For a fresh inspection run `godot -s raz/review.gd` with RAZ_CAPTURES set to an absolute output folder. contact_review.gd uses a fixed enemy lineup for comparisons. portrait_review.gd uses RAZ_PORTRAITS. The survey alone disables distance fog and extends far-tree visibility for orientation.

## Playability audit revision

Use the same revision for every participant. RAZ uses a different scene and replication protocol from The Field. Exit all old copies before starting the new host. If a host cannot bind, confirm the IP belongs to the selected machine and the port is unused.

### Gameplay fixes

- Register hunters at their actual spawn locations and exclude characters from moving-platform inheritance. Previously a fresh enemy could displace the player before its first visible frame.
- Assign separate guest positions when rebuilding the team after a wipe. Restore standing collision, pitch, aim, weapon, ammunition, and cooldowns on restart.
- Send unmodified movement input to the host. Apply ghost fear once on the host and once in each client's local prediction.
- Block guest firing while reading the bestiary, while the host is paused and before the initial authoritative snapshot. Close the journal on game-state transitions.

### Reproducing the tests

Run these from Blackward/ after the first import. Replace ../godot47 with your Godot 4.7.2 Standard path when running outside the Linux bundle.

```bash
../godot47 --headless --fixed-fps 60 -s raz/playthrough_checks.gd
../godot47 --headless --fixed-fps 30 -s raz/playthrough_checks.gd -- --endless-test
../godot47 --headless --fixed-fps 60 -s raz/equipment_checks.gd
```

The playthrough driver chooses solo in the launcher, uses fixed spawn randomness, aims automatically and sends mouse and keyboard events. It uses the live encounter timers, hit detection, ammo, rewards and collision. It never calls direct damage, advances the wave manually or teleports to the exit. The endless variant continues through wave seven. Automated aim is more accurate than a typical player's. These runs establish a playable route, not a difficulty rating.

For the three-player restart check, run the following in three terminals, waiting for HOST_READY before starting either guest.

```bash
../godot47 --headless -s raz/team_checks.gd -- --host-raz
../godot47 --headless -s raz/team_checks.gd -- --join-raz
../godot47 --headless -s raz/team_checks.gd -- --join-raz
```

This test deliberately downs the host and the team to exercise revival, death, a synchronized round reset and independent movement. Network checks use loopback. They do not measure real LAN latency or packet loss. Graphics were checked on the software Compatibility renderer. A physical controller, cross-machine networking and performance on Intel Arc hardware remain untested.

### Perimeter waves

The host shuffles four outer approaches and rolls a new position within each. The north street, east station boundary, south end of the gravel road and west store ditch are all within four meters of the playable border. Hunters are queued if all attempted entrances are blocked. A candidate must clear scenery, existing enemies and a 24-meter exclusion radius around each party member. The ghost stays in its original forest territory.

Hunters close the long initial distance at a faster pace beyond 65 meters. A brute's 13-second transformation clock begins when it can see a player within 58 meters. This preserves the chance to shoot it before it turns. Run the path and movement checks with `../godot47 --headless --fixed-fps 20 -s raz/perimeter_checks.gd`.
