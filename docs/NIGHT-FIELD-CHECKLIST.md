# Night Field improvement checklist

Build in this order. Play the route after each pass. Keep two crawlers across the level and one unarmored samurai who appears at the relay after the player powers the chapel and leaves it.

## 1. Give the walk to the chapel a rhythm

- [x] Rework the six southern spawn bands. Leave the opening stretch quiet, introduce one standing figure at a broken gate, then stage a small group where the player has space to fight. Trigger encounters from authored positions so a player looking across the meadow can spot enemies before they move.
- [ ] Give the two crawlers different introductions. Let the first cross a gap in a fence, briefly visible in profile. Hide the second beside the chapel approach and give it a hand-scrape sound before it moves. Check that the flashlight catches its hands and that shots aimed low connect.
- [x] Use the hares’ glowing red eyes for an early scare. Place one still hare beside the trail with its eyes above the grass. Let it turn and bound through the reeds as the player approaches. Keep the next stretch quiet enough to hear where it went.
- [ ] Frame the chapel tower through a break in the trees and give the relay mast a recognizable silhouette as the player passes it. Walk the route once with the map closed and check whether both landmarks are recognizable on the return.

## 2. Make restoring power the turning point

- [ ] Give the breaker a visible cable run. Use chipped paint, a worn handle and a small bare patch on the floor to draw the flashlight toward the cabinet. Check the view from the chapel doorway before adding more props.
- [x] Sequence the sounds already in the level. On the switch throw, play the contactor, let the hum settle, then ring the bell outside. Dip the music briefly so the bell tail can be heard from inside.
- [ ] Compose a return view from the doorway. Let the warm porch lamp catch the nearest fence rails, leave the meadow blue, and give the relay a faint amber power indicator. Reserve its green extraction signal for the boss defeat.
- [ ] Give the player one optional decision on the return. Put a visible ammo cache at a fence gap slightly off the direct path. The direct route should still be winnable with reasonable accuracy.

## 3. Make the samurai fight worth reaching

- [x] Stage the reveal from the return trail. Turn the swordsman side-on beside the relay so the robe and curved blade separate from the mast. Let the player see him standing still before entering his pursuit range.
- [x] Give him one distinctive attack first. Have him plant his lead foot and raise the blade, strike once, then recover with the blade low. Apply damage during the visible swing. Verify that stepping sideways during the wind-up works and that the recovery gives time to fire.
- [ ] Clear a loop around the relay for dodging. Walk it backward while facing the boss to find ankle-high props and fence ends that catch the player. Keep a clear sightline to the blade from either side.
- [x] Make victory readable outdoors. When the samurai falls, switch the relay to green and play a short radio acknowledgment from the mast. Check that a player facing away can turn toward the sound and find extraction.

## 4. Finish with a visual and playtest pass

- [ ] Capture the same four views before and after the changes: first sight of the tower, a crawler at grass height, the powered chapel doorway, and the samurai at the relay. Check each with the flashlight on and off. Adjust foliage and local light wherever the important silhouette disappears.
- [ ] Preview the chapel approach and boss reveal with volumetric fog disabled as well as enabled. Keep mist in the low spots and the crawler’s face and sword arm readable in both renderers.
- [ ] Run one blind playtest with headphones and one with speakers. Record where the player loses the route, first notices each crawler, and understands the samurai’s swing. Use those moments to tune placement, sound and attack timing.
- [ ] Re-run the Night Field checks after encounter edits. Verify the two-crawler limit, the chapel-exit trigger, the single boss spawn, and extraction after his defeat. Measure frame time in the meadow while the flashlight, mist, hares and boss are visible together.

## More ideas to prototype

- [x] **Give the flashlight a tradeoff.** Try one standing zombie that turns its head toward a sustained beam, then follows if the player keeps the light on it. A quick sweep should be enough to spot it safely. Test whether a new player notices the head turn and deliberately switches the light off.
- [x] **Make the grass give away movement.** Bend a narrow trail of reeds ahead of a moving crawler. Let the player track it by watching the grass, then see its hands emerge at the edge. Use the same effect at hare height for a smaller, quicker disturbance.
- [x] **Put a chain on a loose gate.** Let the player push through for a noisy shortcut or go around quietly. Have one nearby zombie turn toward the rattle. Make the longer path visible from the gate so the choice is apparent before the player commits.
- [x] **Let power change the route home.** Put a locked maintenance gate where the player can see the relay on the way to the chapel. Restoring power releases its latch. On the return, the newly open gate frames the samurai from a fresh angle. Verify the original trail and shortcut both lead into the outdoor encounter.
- [x] **Give the player an eerie discovery inside the chapel.** Lay muddy bare footprints from the doorway to a pew. Put a pair of clean shoes neatly underneath it. Leave enough space around them for the flashlight to reveal the detail in one sweep.
- [x] **Put a retry point at the chapel exit.** If the samurai kills the player, restart just outside with the breaker on and the ammo and health they had when they left. Check that retries restore a single living boss and that supplies cannot be collected repeatedly across retries.

## Bunny encounters

- [x] **Let the first bunny teach the player what the eyes mean.** Place one beside a pale fence post on the opening trail. Let its ears turn, then have it hop sideways across the flashlight beam and disappear into cover. Give this first hare a retreat-only encounter.
- [ ] **Give most hares a reason to flee.** Mark a small number of grass pockets as territorial. Hares elsewhere scatter when approached. Test a full trip to the chapel and back and count forced bites and lunges, especially while the player is already fighting zombies.
- [ ] **Make the leap readable at player height.** Before a territorial hare launches, flatten its ears, drop its glowing eyes toward the grass, and shuffle its hind feet. Try the dodge with sound muted and again with the flashlight off. Tune the existing wind-up until both cues leave time to sidestep.
- [ ] **Check the eyes from the trail.** Inspect a still hare from the front and side at 5, 10 and 15 metres. Keep the glow fixed to its moving head, let reeds interrupt the sightline, and check that a fence post fully hides it. Adjust only as much as needed to spot the animal before lunge range.
- [x] **Let the hares announce the samurai.** On the player's first approach to the powered relay, have two nearby hares break cover and run across the path away from the waiting boss. Trigger the flight from either return route, once per encounter. Give the player a moment to follow their escape direction back to the swordsman.

## Playtest notes, December 5

- Captured the lookout hare at 5, 10 and 15 metres. The first five-metre view showed it buried in grass. Thinning a narrow strip and adding eye glints attached to the skull made both eyes visible at five metres. The glints use normal depth testing.
- Only five grass pockets can initiate a hare lunge. The first hare flees and two others scatter near the relay. The warning lasts 0.64 seconds before the committed leap.
- The route check covers the full chapel-to-relay return, one samurai, the locked swing direction, two crawler spawns, chapel retries and the inventory restored on a retry.
- The first Forward+ frame-time sample at 1280×720 on the RTX 4080 used four stationary views, 36 frames per view. Median GPU readings were about 1.8–2.0 ms. Wall-clock 95th percentiles varied from 5.4 to 28.9 ms. These short samples do not establish sustained frame rate during combat.
- A three-hour headless route test is in progress. It drives the character through the level and records extraction, damage, object counts and stuck positions. The test character has extra health to measure incoming damage along the whole route.
- Friends mode has an in-memory three-player gameplay check. Real network play and the public tunnel still require an external connection test. Setup and test instructions are in NIGHT-FIELD-COOP.md.
