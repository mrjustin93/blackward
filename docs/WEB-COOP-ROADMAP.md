# Blackward web and co-op roadmap

Prioritize the native Windows game for solo and online co-op. Keep the web version available for solo play. Support one to three players total, each on a separate device, with any mix of controllers and keyboard/mouse. Keep solo play available. Host one shared co-op session on the existing PC and Cloudflare Tunnel. The three regular players join the same team directly. Skip accounts, matchmaking, room creation, and a lobby browser. A three-slot cap limits capacity only. If the group wants access restricted, use one shared invite secret checked by the server.

## Delivery order

1. Build the optional outdoor map as a native solo graybox. Start with an original meadow, wooded path, and fictional chapel. Provide a map choice, one short objective, and a finish trigger. Place three distinct spawn markers for later co-op. Verify the original campaign still starts normally.
2. Use that graybox for the two-player Windows connection and movement test, then synchronize one encounter and expand to three players.
3. Polish outdoor art and extend co-op through the campaign after the shared encounter works. Browser controller and performance improvements can be tested independently.

## Work items

### Outdoor map atmosphere

Set the entire route at night. In the moonlit meadow, tall grass should catch the flashlight and the chapel roof should be visible above the distant trees. Let the forest canopy dim the moonlight while leaving the trail readable. Use wind in the grass, branches shifting, and stretches of quiet to build tension. Restoring power lights a few chapel windows so the field looks different on the return trip. Playtest the route at default brightness with headphones and with speakers.

| Work item | Implementation | Playtest gate |
| --- | --- | --- |
| 1. Web controller | Show the browser's gamepad mapping, Godot device name, filter result, and last input in Controller Setup. Compare a working native session with the web export. If a standard-mapped browser pad is rejected by the Xbox name check, accept its verified mapping on web. Keep flight-device exclusions. | On the public site, use a physical Xbox pad to start, move, aim, fire, pause, disconnect, and resume after reconnecting. Repeat after switching to mouse. |
| 2. Web frame time | Record download, initialization, and in-game frame times separately. Repeat the same route in Admissions and a busy ward. Compare 720p with native viewport resolution, then vary shadows, active lights, and offscreen ward processing individually. Keep the changes that improve measurements. | On the host's RTX 4080 desktop, provisional target of 60 FPS at 1280×720 internal resolution, with 95% of frames under 20 ms during a ward fight. Repeat on both friends' devices and record their results separately. |
| 3. Two-player prototype | Extract per-player state and input commands from game.gd. Keep camera, HUD, audio listener, and controller selection local. Run one headless authoritative Godot server on the host PC. Use secure WebSocket through the tunnel. Start with a single room and one ward. | Two native Windows clients on different networks join one room, see each other move, fight the same enemy, and agree when the door unlocks. Test latency and jitter before building more features. |
| 4. Three-player campaign | Add a Join Friends button for the single shared session and enforce three active player slots on the server. Let the server decide damage, pickups, cooldowns, spawn points, and progression. Interpolate remote movement and add local movement prediction if the latency test calls for it. Start with friendly fire off, defeated teammates spectating until the next ward, and a team wipe restarting the ward. | Three players clear all ten wards. Simultaneous pickup attempts grant one reward. A disconnect never locks the exit. A fourth join receives a room-full message. Solo remains playable while the multiplayer server is offline. |
| 5. Hosting and releases | Add the headless server and static web origin to the Saganweb launcher. Give each build a version, reject incompatible clients, and preserve the last working export. | Restart the PC, launch services normally, and complete a three-player internet test on the public build. |
| 6. Optional outdoor map | Add a map selector. Build an original fictional meadow, wooded section, and chapel with invented terrain and geometry. First test scale and visibility with simple shapes. Add scenery after the outdoor performance test. | Players can choose either campaign or outdoor map. Repeat the solo and three-player tests, including the widest view across the field. |

### Native offline solo

Keep the existing Windows solo launch and Begin Run flow. Solo starts a local simulation directly. Initialize networking only when the player selects Join Friends. Scope browser-specific controller and graphics changes to the web build where appropriate.

Before each release, disconnect the test PC from the internet, stop the Blackward web and multiplayer servers, and launch the native game. Start a solo run, clear Admissions, advance to the next ward, and restart. Check keyboard/mouse and Xbox controller input against the current native behavior.

First playable milestone: finish the optional outdoor graybox in native offline solo. First multiplayer milestone: two Windows players on different networks can see each other move in that same map.
