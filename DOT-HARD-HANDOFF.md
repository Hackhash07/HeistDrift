# Heist Drift — hard pursuit and weather pass, 28 Dec 2026

This continues the verified first pass in `DOT-HANDOFF.md`, preserving `HANDOFF.md`, all four reference images, original player glTF and license/credit notices (hashes matched). **No interactive game, rendered capture, or benchmark was launched in this pass**, respecting the correction that Skydive will play. Headless import, simulation tests, smoke and GDScript parse checks run successfully. No downloads, installation, third-party code or model-script execution. Existing running player window was not closed or controlled. Other projects and scheduled tasks untouched. Public repository evaluation is in `REPOSITORY-RESEARCH.md` (14 candidates, no integration).

## Player-facing changes

- **Default Hard**: four cruisers total, with three staged reinforcements at 1.2, 2.7 and 4.0 seconds after pursuit start. Separate A* drivers, visibility and last sighting states, vehicle separation. Primary cruiser top pursuit speed 22.2 m/s, reinforcements 18.4 m/s. All active cruisers must be blind continuously for 4.0 s; any visible unit resets the countdown. One cruiser must maintain the original 5.8 m visible proximity for 1.25 s to cause capture, not a wall hit or additive brief contacts. No hidden target tracking. All four units are rendered using original procedural cruiser geometry with distinct pulsing reflections. The original fan-art police asset remains excluded. `1` switches to Classic (original single-unit dynamics), `2` to Hard; either resets the current mode. C still switches mission/chase; R restarts current mode.
- **Escape feedback**: pursuit-ended / units-disengaged banner and safehouse unlock message, route remains visible. Hard-mode cruisers stop chasing, their dynamic lights go off, cars coast to a stop and remain visible and physical during return rather than vanishing. Capture now freezes velocity to 0; the result panel separately records speed at capture. A moving captured car was possible under the existing continuous-contact rule, so the reported 37 km/h was not proof of a logic bug.
- **Wet model**: original 60 Hz planar arcade solver adds location/speed-dependent wet grip, reduced steering/braking traction and lateral relaxation under combined braking/steering demand, bounded slip and extra scrub on sliding. Puddles use a corresponding broad spatial pattern in asphalt. Reduced mist opacity/plume size, speed-dependent light road spray and reduced squeal; visible animated two-layer rain streaks via original screen-space shader (not volumetric/weather simulation), disabled in overhead view. UI displays wet grip in hard mode. These are plausible arcade approximations, not calibrated real tire physics.
- **Navigation**: larger north-up minimap, four cruiser markers, next heading cue and distance, locked safehouse status during pursuit. F3 route detail explicitly identifies primary cruiser. Playtest HUD and readability need visual/manual review.
- **Architecture**: six original procedural archetypes instantiated across district: stepped heritage hotel, glass office, industrial hall, residential twins with balcony rails, corporate crown and civic slab. Distinct heights, footprints within blocked building area, materials, window pitch, cornices, pilasters, canopies, roller doors and rooftop plant. Original deck/road/collision topology unchanged. Still a procedural, traffic-free arcade district; not a claim of photo-real buildings.

## Verified native simulations

Final logs `.checks/dot-hard-final-v2/` (no SCRIPT ERROR, SHADER ERROR or ERROR in these final headless logs; headless does not exercise GPU rendering). Prior source snapshots are in `.checks/dot-hard-original/`; original 720p screenshots and original 1080p benchmark remain from first pass and are NOT evidence for this version.

| Test | Result |
|---|---|
| run | 40 checks, 0 failures |
| routes | 3,000 routes + 300 stationary reports, 0 failures |
| scene | 20 original assertions, 0 failures; explicitly selects Classic before original regression |
| handling | 10 checks, 0 failures; legacy dry/arcade baseline unchanged |
| mission | 11 checks, 0 failures; classic ticks 122/564/580 unchanged |
| continuation | 9 checks, 1,792 sampled camera poses, 0 failures |
| hard_mode | 15 checks, 0 failures; default four units and rain wiring, all six architectural types, complete hard delivery, all-eyes escape and no hidden report updates, retained disengaged units and lights-off, capture, wall-contact alone not capture, clean restart |
| wet_handling | 4 checks, 0 failures; matching initial speed and position |
| smoke | 120 frames, exit 0 |

Hard regression uses real simulation inputs from `tests/hard_lap.gd`, no teleport/reset mid-route: pickup tick 131, escape 1237, delivered 1914 = **31.92 s**. Earlier routes were caught; difficulty is not impossible under scripted control. This does not establish human win rate or tuning quality.

Wet matched probes:

| Quantity | Classic | Wet hard |
| --- | ---: | ---: |
| Brake distance from 18 m/s | 10.30 m | 12.29 m |
| Brake ticks at 60 Hz | 70 | 82 |
| 0.5 s handbrake turn from 16 m/s retained speed | 14.30 m/s | 14.05 m/s |
| Slip angle | 37.33° | 40.57° |
| Remaining slip after 0.5 s recovery | 0.58° | 1.23° |

Longer modeled stopping distance (~19.3%), increased residual slide yet recovery under 3°, more skid speed loss. Human controllability and sound balance still need direct feedback. No new FPS measured.

## Independent play and next gates

Open `project.godot` / F5 or `G=/Applications/Godot.app/Contents/MacOS/Godot; "$G" --path ~/projects/HeistDrift`. Reopen any old running game to load the changed scripts. Do not start a second game window. Hard mode default; classic available via key 1. User requested Skydive play, so no new launch by Dot. Suggested human checks: rain legibility without obstruction, cue/map at travel junctions, visible backup arrival, both escape and capture clarity, speed HUD, braking at corners, skid recovery, spray/sound, actual buildings/lighting. Do not claim visual quality or render stability until inspected.

```sh
cd ~/projects/HeistDrift
G=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p .checks/next-hard
"$G" --headless --path . --log-file .checks/next-hard/import.log --import
for t in run routes scene handling mission continuation hard_mode wet_handling; do
  "$G" --headless --path . --log-file ".checks/next-hard/$t.log" --script "res://tests/$t.gd" || exit $?
done
"$G" --headless --path . --log-file .checks/next-hard/smoke.log --quit-after 120
# Graphics-only tests after authorizing and closing all play windows:
"$G" --path . --log-file .checks/next-hard/capture.log --script res://tests/hard_capture.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/next-hard/benchmark.log --script res://tests/benchmark.gd
```

`hard_capture` and revised `benchmark` GDScript parse-only passed; never run rendered in this pass. Hard benchmark is two 1,915-tick hard deliveries, focus/resolution checks retained; cannot be compared directly to earlier shorter classic benchmark. `capture.gd` retains the classic scripted replay. Confirm actual new images and FPS before sharing claims. Original 59.95 FPS only first pass. If performance drops, profile four cruiser draw calls and light costs, shader and rain; consider LOD within current resources before third-party plugins. Human play feedback comes before adding more units/traffic or replacing physics. Respect original rights and no-download/install boundary.
