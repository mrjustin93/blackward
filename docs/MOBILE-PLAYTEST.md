# Mobile browser playtest

Open **https://blackward.saganweb.com/mobile/** on the phone, rotate to landscape,
then tap **Enter Blackward**. Choose The Wards or The Field and tap Play.
The initial download is about 61 MB with compression. Use Wi-Fi for the first load.
The PC hosting the existing Saganweb tunnel and web origin must remain on.

## Touch controls

- Drag in the lower left to move. The movement stick appears beneath the thumb.
- Drag the right side to aim. Your weapon fires automatically when an enemy
  is in your sights; the other thumb can keep moving.
- Tap the weapon button to cycle weapons, including the flamethrower once found.
- The flashlight stays on automatically while it has battery power. Collecting
  a battery turns it back on if it ran out; charge is shown at the top in The Field.
- **Use** appears beside The Field's power switch.
- The upper-right pause button opens Resume, Settings, Controls, Restart and
  Main Menu. Touch sensitivity is adjustable under Settings → Controls.

Rotating to portrait or switching apps pauses a solo run and releases held input.
Return to landscape, then Resume. On iPhone, Safari's Share → Add to Home Screen
can provide more screen space. This build does not install an offline cache.

## Build and serve

Run `tools/Build-Mobile.ps1` with Godot 4.7.2 and its single-threaded web export
templates installed. It exports the Web preset to `build/mobile`, creates `.gz`
copies of the engine and pack, and checks export errors. Optional `-Engine`,
`-Templates`, and `-ReviewRoot` parameters override local paths.

`python tools/serve-mobile.py --port 18976` serves a local preview. To serve the
existing public origin with the additive `/mobile/` folder, use
`python tools/serve-mobile.py --port 8776 --root build/web`. The server binds
loopback; the existing tunnel handles HTTPS. Do not run two listeners on 8776.
Existing native releases and the root web export do not need to be replaced.

## Verification and limits

Automated checks cover independent movement and aiming fingers, cancellation,
contextual use, touch GUI input, resizing, pause, and device switching. Phone menu
targets are at least 44 pixels at tested landscape sizes. Desktop menu, controller
and flight-device checks are retained.

Auto-fire checks cover real damage and ammo consumption, walls, hidden/dead
targets, weapon cooldowns, and rifle/flamethrower range. The flame trigger shares
its range, cone and cover rules with flame damage, including the Field hares.

The first build worked on an iPhone 14 in The Wards, with some lag reported.
This revision renders the mobile world at 85% scale (about 28% fewer pixels at
usual phone sizes), preserves full-resolution UI, removes spill/muzzle shadows,
and keeps the main flashlight shadows. Static menus and idle touch controls no
longer redraw every frame. The Field also uses nearer foliage detail limits.

Browser startup and landscape/portrait layouts were checked on desktop Chromium;
these do not establish physical iPhone/Android compatibility or sustained FPS.
The next phone playtest should check aiming and automatic fire, weapon switching,
audio, both maps, the power switch, rotating, switching apps and returning.
Field lighting still differs from
the native Forward+ renderer, and performance needs measurements on the phone.
