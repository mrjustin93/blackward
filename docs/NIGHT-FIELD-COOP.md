# Night Field with friends

One Windows player hosts Night Field and up to two friends join the same team. Each person runs the same game build on their own PC. The host simulates enemies, damage, pickups, power, the samurai and extraction.

## Play

1. Start Blackward and choose **Play with friends** on the main menu, or press **Y**. On the host PC choose **Host on this PC**.
2. Share the host address and the invite code displayed in the host’s game privately with the other players. Each guest chooses **Play with friends**, enters both and selects **Join team**.
3. Meet at the chapel, restore power, and return to the relay. Standing within two metres of a downed teammate for two seconds revives them. Shooting teammates does no damage. Pausing the host pauses the encounter for everyone.

If the team wipes, the host can retry with the same connected players and invite code. After leaving the powered chapel, a retry restores the team checkpoint at the chapel exit. The host must keep the game open for the session. The invitation changes when a new host session starts. A guest can leave and rejoin an ongoing game. All players can still select Night Field from the ordinary level menu for an offline solo run.

## Existing Saganweb tunnel

The existing site uses the local web origin on port 8776. The included route installer places a path-specific rule for **/team** before that existing site rule and routes WebSocket upgrades to the team host on **127.0.0.1:8777**. The game host and tunnel run on the same PC.

From PowerShell in the project folder:

1. Run `.\tools\Set-BlackwardTeamRoute.ps1 -Preview` to validate the candidate configuration and check both paths.
2. Run `.\tools\Set-BlackwardTeamRoute.ps1` to apply it. The script saves a backup beside the existing tunnel config.
3. Restart the shared tunnel using the Saganweb launcher when convenient. Other sites on that tunnel may briefly reconnect during the restart.
4. Host a game. Guests can then enter `wss://blackward.saganweb.com/team` and the current invite code.

For two instances on the same PC, use `ws://127.0.0.1:8777`. The old standalone connection prototype and a playable host cannot share a listening port. A host running with a custom `BLACKWARD_TEAM_PORT` needs the matching origin in its tunnel route.

## Verification

`friends_simulation_checks.gd` runs three separate game worlds through Godot’s RPC serializer using an in-memory transport. It exercises movement, a shared kill, revival, the chapel switch, the outdoor boss, extraction and a connected checkpoint retry. `friends_field_checks.gd` exercises the actual WebSocket listener with three game processes. Run it once with `-- --host-friends` and twice without that argument, using the same `BLACKWARD_TEAM_CODE`. The route preview validates configuration. A successful guest join over a second internet connection verifies public hosting.
