# Heist Drift — architectural rebuild and presentation audit (28 Dec 2026)

Continues `DOT-HARD-HANDOFF.md` and `DOT-HANDOFF.md`. The user's open Godot game process remained running; no interactive window/capture/benchmark launched or manipulated. This pass uses headless imports, tests and script checks only. **New visual appearance, GPU shader execution, human playability and FPS are unverified.** Do not present old captures/59.95 FPS as this build. No downloads, installations, third-party code or embedded model execution; all four concept files, original `HANDOFF.md`, original coupe binary and asset notices verified unchanged by SHA-256. Original procedural police cars remain in use; fan-art model remains out. Prior files backed up under `.checks/dot-city-original/`.

## 1. City — substantial new near-field geometry, not a storefront shader tweak

`art/architecture.gd` builds actual independent street-front lots over all nine playable blocks. Width and height profiles vary by category/elevation, recessed ground-floor doors and entrance canopies, projected window frames/sills and balcony slabs, distinct roof setbacks/crowns/parapets, storefront roller doors and equipment, clustered greenery and selective landmark signage. Six types remain coherent: modern office lobby, stepped stone hotel, industrial night market, residential balcony towers, financial glass tower and civic gallery/slab. Near geometry uses real PBR materials and original `art/architecture_surface.gdshader` with cut-stone/brick course variation, subtle grain and weathering. `art/tower.gdshader` uses shaded skyline material plus window emission instead of fully unshaded mass. `art/facade.gdshaderinc` suppresses the ubiquitous uninterrupted neon strips. Six non-shadowed street light pools; unplayable background retained as cheap skyline. No changes to road graph or collision footprint.

Actual final `architecture` test: **100 individual façade lots, 100 entrances, 2,488 physical aperture modules, 13,024 box instances in 67 material batches, 136 greenery instances, 52 signs, zero new box boundary violations**. Box instances are about 156,288 triangles before foliage/other scene geometry; instancing bounds draw-call growth, but this count is not a GPU measurement. Existing street topology/curbs are unchanged; buildings do not invade the simulated road. True photographic textures, individual shop interiors and surface shadows are still limited; visual quality awaits isolated render.

## 2. Police — root cause and telemetry

Previous successful 31.917s hard replay: all four physically moved 386/184/154/179 m, but only the primary actually saw the runner for 14.13s. The backups' respective closest distances 144.43/71.36/144.17m were beyond the 45m perception range; short stationary capture occurred 2.30s into pursuit with only 2/4 deployed. The user's observation of two was valid, not a UI misunderstanding. Separate individual 3.25s terminal blindness also impeded normal searching.

`ai/squad.gd`: adjusted fixed map dispatch positions, staged activation at 0.0/0.6/1.4/2.1 seconds, corrected individual search continuation under squad-level timer, backup speed 19.4 for unit 4; genuinely observed radio reports delay at least 1.25s and expire after age 4.0s, never propagate hidden current runner position. Independent sight remains required for capture and search timer; no wall vision, teleporting or additive capture contact. Escape remains 4.0s all blind. `game/hud.gd`: dispatched/4, count tracking the runner, each unit's pending timer/status/distance, numbered/color map markers and all active paths in debug map. Four deployed does not mean all four are within the same camera view or directly see the player at any instant.

Final `squad_participation` regression (12 checks, 0 failures), successful hard delivery:

| Unit | Activation (s after pickup) | distance travelled (m) | closest (m) | direct sight (s) | delayed report follow (s) |
|---|---:|---:|---:|---:|---:|
| 1 | 0.017 | 399.43 | 18.64 | 15.10 | 0.00 |
| 2 | 0.600 | 304.78 | 2.82 | 5.00 | 8.85 |
| 3 | 1.400 | 281.92 | 68.65 | 0.00 | 17.72 |
| 4 | 2.117 | 295.41 | 45.24 | 0.00 | 16.65 |

This route has two direct observers, two actual moving/report-following backups. In a separate inner-west simulated driving test **all four directly observed the runner** (closest 4.61/2.90/14.76/34.95m, sight 29.77/2.35/8.97/2.28s, caught 32.17s). Alternative south loop caught 29.67s with three observers. Stationary cargo capture at pursuit 2.30s now has 4/4 dispatched. Genuine participation has improved without making every run impossible: final hard delivery ticks pickup 131, escape 1288, delivered 1914 (31.92s), classic replay unchanged. These are deterministic simulated runs, not human win-rate evidence.

## 3. Presentation

`game/chase_camera.gd`, `game/main.gd`: project optical pivot outside padded footprints; clamp both rear/trailing camera arm and the aim ray, protect near-plane corners and vertical look singularity; lock a safe capture angle and limit capture lift instead of overhead jump. No movement change. `art/beacon.gd`: marker is top-level and independent of ring scale, distance-bounded angular size, hidden in overview/finished state and within radius+2m; ground ring and HUD continue as guide. `tests/camera_beacon.gd`: 10 checks pass, 25,088 camera poses incl. 21,504 capture transition samples; zero blocked camera/16:9 near-plane corners, blocked aim, or capture heights above 5.1m. Footprint checks are not individual mesh collision or visual confirmation; test at the original capture corner in a clean graphical session. Existing 1,792 sampled continuation poses still pass.

## Verified final gates (logs `.checks/dot-city-final-v2/`)

All eleven native suites, import, and 120-frame headless smoke passed. No SCRIPT ERROR, SHADER ERROR or ERROR: matches in final logs. `capture`, `hard_capture`, `benchmark` script parse checks passed; not launched/rendered. Run/route/scene/handling/mission/continuation/hard_mode/wet_handling/architecture/camera_beacon/squad_participation respectively 40, 3,000+300 routes, 20, 10, 11, 9, 15, 4, 8, 10, 12 checks with zero failures. Wet model is unchanged (12.29 m vs 10.30 m matched braking).

```sh
cd ~/projects/HeistDrift
G=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p .checks/next-city
"$G" --headless --path . --log-file .checks/next-city/import.log --import
for t in run routes scene handling mission continuation hard_mode wet_handling architecture camera_beacon squad_participation; do
  "$G" --headless --path . --log-file ".checks/next-city/$t.log" --script "res://tests/$t.gd" || exit $?
done
"$G" --headless --path . --log-file .checks/next-city/smoke.log --quit-after 120
```

Next, when independent visual review is authorized and all running game windows are closed, reopen the project to load updated scripts; verify small-window architectural appearance, actual rain, safehouse ring, camera capture corner, HUD readability and sound. Use `tests/hard_capture.gd` and `tests/benchmark.gd` individually after closing play windows as in earlier handoff. Hard benchmark still 1,915 frames per delivery, two repeats; don't compare it directly to the shorter previous classic run. If GPU budget fails, consider spatially chunked façade batches, reduce far projected aperture density, and profile non-shadowed illumination. The original 14-repo research remains in `REPOSITORY-RESEARCH.md`; no new dependency approved. No claims of photorealism or sustained 60 FPS ahead of actual render evidence.
