# Heist Drift — fair challenge balance and route guidance (28 Dec 2026)

Continues `DOT-CITY-HANDOFF.md`, `DOT-HARD-HANDOFF.md`, and `DOT-HANDOFF.md`. The user's independent playtest reported one completed delivery at 26.60 s, three units tracking at one point, and an earlier capture at 13.28 s; these are observations, not a win-rate or performance benchmark. User clarified the difficulty should be challenging, not almost impossible. This pass therefore makes rolling close contact more forgiving without reducing squad count, pursuit range, dispatch schedule or escape time. No interactive window, renderer or benchmark launched or controlled; open project game process remained running throughout. No downloads, software installations, third-party code or asset/license changes. Original `HANDOFF.md`, coupe, notices and all four concept image SHA-256s verified unchanged. Old source backups `.checks/dot-balance-original/`.

## 1. Fair contact and coordinated game-agent spacing

- `ai/pursuit.gd`: optional contact weight, default 1.0 keeps Classic rule unchanged. Hard `ai/squad.gd` calls pressure rate `lerp(1.0,0.36,smoothstep(7.0,18.0,speed))`. A single cruiser still needs continuous close *visible* contact within 5.8 m; no pressure through walls, no additive contact across separate cruisers, and a gap or sight loss resets that unit's meter. Full-rate low-speed hold remains 1.25 s; fast rolling contact builds more slowly but is still dangerous. `CLOSE CONTACT` reads the actual meter percentage at speed, `BOXED IN` at low speed. No arbitrary automatic capture or escape on wall hits.
- Existing dispatch is retained (0/0.6/1.4/2.1 s, actual fourth at 2.117 s), with four game cruisers, individual visibility, real delayed/expiring radio reports, and 4 s continuous loss by the whole team before escape. Early capture can occur before some or all units arrive near the player; dispatched is not the same as close or tracking. No hidden player-position sharing or new omniscient targeting.
- `ai/chaser.gd`: optional per-tick team speed limit, unrestricted by default. Backup units yield when another cruiser is within 7.5 m directly ahead, lateral offset <2.1 m and aligned heading; speed cap based solely on friendly movement and separation. This helps prevent same-lane dogpiling without changing target selection. Local synthetic test verifies yield and no yield for separate lane/opposite heading. No yield frames happened on the five fixed balance profiles; this is a guard, not a proven improvement to full-route traffic flow. Existing genuine delayed radio coordination is exercised by the squad test.
- Wet handling remains the already-tested speed and location-dependent grip model. Added matched control test to quantify skill: after the same half-second wet handbrake drift at 16 m/s, release/recovery after another 0.5 s yielded 12.92 m/s with 1.23° residual slip, grip 1.0; prolonged handbrake yielded 11.70 m/s and 40.50° slip, grip 0.11. No collision in either. This demonstrates input-dependent recovery, not measured real tire physics. The measured wet braking distance still 12.29 m vs Classic 10.30 m.

### Balance regression evidence (headless, no poses teleported in profiles)

Fixed 4 m visible contact synthetic probe: stationary 1.250 s, rolling 12 m/s 1.733 s, fast 20 m/s 3.483 s. Classic hold remains exactly the previous rule.

| Predeclared deterministic control profile | Outcome | total time | peak independently tracking |
|---|---|---:|---:|
| Existing clean hard route/controller | DELIVERED | 31.92 s | 2 |
| Same route, 15-frame accelerator lift | DELIVERED | 32.03 s | 2 |
| Same route, mild ±0.035 steering disturbance | DELIVERED | 31.90 s | 2 |
| Full accelerator, no steering | CAUGHT | 8.60 s | 3 |
| Braking at pickup | CAUGHT | 5.15 s | 1 |

Existing alternate-route audit still captures inner-west at 32.23s (all four independently observed player) and south-loop at 29.68s (three direct observers). Fixed successful hard delivery ticks 131 pickup, 1288 escape, 1914 delivered unchanged; benchmark still 1915 frames/route, not run. These profiles demonstrate tolerance for small execution errors yet poor control still loses. They are not a random sample of human driving, an estimate of human win rate, or proof of perfect difficulty. Real skilled play needs independent feedback.

## 2. Route prompt and counterplay HUD

`game/hud.gd`, `game/main.gd`: the reported apparent left/right mismatch could be reproduced headlessly. Car-relative steer cue sign was correct; an offset/yawed chase camera projected the same car-left waypoint screen-right (car x=1176.832px, waypoint x=1252.668px in 1920×1080 design coordinates). Cue now explicitly says `CAR: STEER LEFT/RIGHT` and `TURN RELATIVE TO CAR, NOT CAMERA`; actual next waypoint gets a small projected diamond when visible and unobstructed, a matching diamond on minimap, and is suppressed off-camera/behind a building. A near waypoint may be skipped only if the next point has direct clear line; missing blocked path says `ROUTE UPDATING`. Fast-contact versus low-speed labels and actual meter percentage distinguish threat state. No change to A* route graph or cargo/safehouse coordinates. Camera from prior iteration unchanged; user observed no visible clip in short run, and prior footprint tests retained. Rain and city art unchanged this pass.

## Final native results

Logs `.checks/dot-balance-final/`. All **13** native test suites, import and 120-frame headless smoke passed; no SCRIPT ERROR/SHADER ERROR/ERROR matches in final headless logs. Existing tests preserved: run 40, routes 3000+300, scene 20, handling 10, mission 11, continuation 9, hard_mode 15, wet_handling 4, architecture 8, camera_beacon 10, squad_participation 12. Added `balance` 12 checks and `route_guidance` 24 checks, zero failures each. `capture`, `hard_capture`, `benchmark` parse-only passed. New user-window appearance, GPU shaders, performance and HUD fit unverified; previous 59.95 FPS applied only to the old build.

## Reopen for independent testing (only after closing current game)

```sh
cd ~/projects/HeistDrift
G=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p .checks/next-balance
"$G" --headless --path . --log-file .checks/next-balance/import.log --import
for t in run routes scene handling mission continuation hard_mode wet_handling architecture camera_beacon squad_participation balance route_guidance; do
  "$G" --headless --path . --log-file ".checks/next-balance/$t.log" --script "res://tests/$t.gd" || exit $?
done
"$G" --headless --path . --log-file .checks/next-balance/smoke.log --quit-after 120
```

For Skydive's next independent human runs: check whether high-speed contact warning gives adequate reaction time without making close contact harmless, test wet-release recovery vs prolonged skid, ensure route diamond/steer wording remains readable in small window, and count actual wins/catches across several ordinary attempts without selecting only successful ones. Do not evaluate FPS from transient HUD. Isolated 1080p benchmark needs all other game windows closed and no focus/competing work, same `tests/benchmark.gd` command as previous handoff. No new art or code dependencies requested; respect approval boundaries.
