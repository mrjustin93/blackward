# Night Field with friends

## Two players on one PC

Connect an Xbox controller and choose **Multiplayer → Split-Screen Field** in the desktop game. Player one uses the keyboard and mouse or a second controller. Player two uses the first controller. Each player has their own aim, health, ammunition and flashlight. Either player can pause, revive their teammate or operate the church breaker.

The views stack on a standard screen and sit side by side on ultrawide displays. Open **Controls** for the Xbox button diagram.

## Online co-op

One Windows player hosts Night Field and up to two friends join the same team. Each person runs the same game build on their own PC. The host simulates enemies, damage, pickups, power, the samurai and extraction.

## Play

1. Start Blackward on the PC serving the team address. Choose **Multiplayer → Host the Field**.
2. Guests choose **Multiplayer → Join Field Host → Join Game**. The Saganweb team address is prefilled. Enter a different address if the host uses another tunnel. Anyone running a compatible build can join an open slot.
3. Meet at the chapel, restore power, and return to the relay. Standing within two metres of a downed teammate for two seconds revives them. Shooting teammates does no damage. Pausing the host pauses the encounter for everyone.

If the team wipes, the host can retry with the same connected players. After leaving the powered chapel, a retry restores the team checkpoint at the chapel exit. The host must keep the game open for the session. A guest can leave and rejoin an ongoing game. All players can still select Night Field from the ordinary level menu for an offline solo run.

## Existing Saganweb tunnel

The existing site uses the local web origin on port 8776. The included route installer places a path-specific rule for **/team** before that existing site rule and routes WebSocket upgrades to the team host on **127.0.0.1:18779**. The game host and tunnel run on the same PC.

From PowerShell in the project folder:

1. Run `.\tools\Set-BlackwardTeamRoute.ps1 -Preview` to validate the candidate configuration and check both paths.
2. Run `.\tools\Set-BlackwardTeamRoute.ps1` to apply it. The script saves a backup beside the existing tunnel config.
3. Restart the shared tunnel using the Saganweb launcher when convenient. Other sites on that tunnel may briefly reconnect during the restart.
4. Host a game. Guests can then join at `wss://blackward.saganweb.com/team`.

For two instances on the same PC, use `ws://127.0.0.1:18779`. The playable host uses its own port, separate from the old connection prototype and other applications. For a custom port, set `BLACKWARD_TEAM_PORT` before opening Play.cmd and pass the same value as `-TeamPort` to the route installer. The installer updates an existing exact `/team` route instead of adding a duplicate; it preserves the web, shared-room, and other-hostname routes. If hosting reports that its port is unavailable, close another Field host or choose an unused port.

## Verification

`friends_simulation_checks.gd` runs three separate game worlds through Godot's RPC serializer using an in-memory transport. It exercises movement, a shared kill, revival, the chapel switch, the outdoor boss, extraction and a connected checkpoint retry. `friends_field_checks.gd` exercises the actual WebSocket listener with three game processes. Run it once with `-- --host-friends` and twice without that argument. The route preview validates configuration. A successful guest join over a second internet connection verifies public hosting.
