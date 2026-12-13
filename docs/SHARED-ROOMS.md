# Shared rooms Windows playtest

Open `Play.cmd`, choose **Multiplayer**, and join **The Field** or **The Wards**.
Each map has one shared room with three human slots. A dedicated headless process
runs each world, so no player needs to host and the server consumes no player slot.
Single-player remains available from the main menu.

For a player-hosted Field session on Windows, choose **Host the Field** or
**Join Field Host** below the shared rooms. Guests join by host address while
there is space. See [Night Field with friends](NIGHT-FIELD-COOP.md) for setup.

A disconnected player's slot and inventory are reserved for 30 seconds; choosing
Leave releases the slot immediately. A previously occupied room resets after
35 seconds empty. A team wipe returns to its checkpoint after eight seconds;
completion starts a fresh run after eight seconds.

The two public WebSocket addresses are:

- `wss://blackward.saganweb.com/rooms/field`
- `wss://blackward.saganweb.com/rooms/wards`

The desktop playtest must match the server version. The existing mobile release
is published separately; exporting this Windows build does not update it.

## Build a new Windows package

From the project root, use Godot 4.7.2 Standard:

```powershell
./tools/Build-Shared-Rooms.ps1 -Engine 'C:/path/to/Godot.exe' -OutputName 'Blackward-Shared-Rooms-v1'
```

This imports the project and exports the `Windows Desktop` PCK, then bundles the
engine, credits, launchers, server scripts, and this guide into a new folder and
ZIP under `build`. Existing outputs are never overwritten. It uses a private
AppData folder for the build; logs and SHA-256 manifests are in
`build/shared-rooms-review/<OutputName>`. A failed build retains its logs and
partial folder; use a different output name after fixing the failure.

No native export template is required for the bundled-engine PCK package. The
builder does not launch a server, publish files, or change the tunnel.

## Run the rooms on the server PC

The PC, room supervisor, and existing Cloudflare tunnel must remain running.
Starting the rooms does not register a Windows service or a login/startup task.
After a reboot, start them again. Run only one chosen release at a time.

In an extracted package, open `Start-Rooms.cmd`. From source, run:

```powershell
./tools/Start-SharedRooms.ps1 -Engine 'C:/path/to/Godot.exe'
./tools/Get-SharedRoomsStatus.ps1
./tools/Stop-SharedRooms.ps1
```

The package uses its bundled `Godot.exe` and `Blackward.pck`. Source launches use
`shared_room.tscn`. An optional `-RuntimeRoot 'C:/path/to/runtime'` selects a common
runtime location; pass the same value to Start, Status, and Stop. Default runtime
is `build/shared-rooms` within the project or extracted package.

The hidden PowerShell supervisor runs two hidden headless Godot processes bound
to loopback only: Field on `127.0.0.1:18777`, Wards on `127.0.0.1:18778`. It restarts
a crashed room with increasing delays, up to 30 seconds. Restarting a room starts
a fresh world; players must reconnect if their connection was lost. The two rooms
are independent. Runtime logs are retained per session and restart attempt under
`build/shared-rooms/sessions`; status prints the current session path.

Start refuses occupied ports and never stops their owners. An exclusive runtime
lock prevents duplicate supervisors. Stop verifies the saved supervisor's PID,
start time, script, and config path, then requests graceful room shutdown. If a
child ignores that request, only the supervisor's held child process handle is
terminated. It does not stop other Godot games or cloudflared. If the supervisor
was forcibly killed, inspect its saved child identities and occupied ports before
starting another copy; the scripts will not guess which unrelated PID to stop.

## Prepare public routing

```powershell
./tools/Prepare-SharedRoomRoutes.ps1 -ConfigPath "$env:USERPROFILE/.cloudflared/config.yml"
```

This writes a candidate config, addition-only diff, validation log, and hashes
under `build/shared-room-routing`. It never changes the live tunnel config or
restarts any process. It inserts exact `/rooms/field` and `/rooms/wards` paths
(with an optional trailing slash) before the existing Blackward web route to
port 8776. It validates the candidate with cloudflared and checks that `/`,
`/mobile/`, existing `/team` behavior, and other configured hostnames are preserved.
The route preparer and room starter both accept `-FieldPort` and `-WardsPort`;
keep their values consistent if overriding the defaults of 18777 and 18778.

Review the candidate and coordinate a reload of the existing shared tunnel before
applying it. That tunnel also serves other sites. Keep a backup of the live config
and verify its hash still matches `routes.json` before replacing it. No new tunnel,
firewall opening, public listener, or browser build is needed for these routes.

## Validation limits

The native package and both public rooms need an actual join check before sharing
the playtest. Automated protocol checks cover connections and room authority, but
do not establish internet latency or replace a session with multiple people.
