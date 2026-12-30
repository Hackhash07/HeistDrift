# Heist Drift (Godot 4.8)

A solo arcade police-pursuit game, playable locally and in the browser. [Cinematic graphics handoff](DOT-CINEMATIC-GRAPHICS-HANDOFF.md) · [Pursuit handoff](OPEN-ASPHALT-HANDOFF.md) · [Research](ROAD-RESEARCH.md) · Previous work [DOT-ROAD-SURFACE-HANDOFF.md](DOT-ROAD-SURFACE-HANDOFF.md). [Pursuit intensity](DOT-PURSUIT-INTENSITY-HANDOFF.md). **Previous:** [DOT-ARCADE-GRAPHICS-HANDOFF.md](DOT-ARCADE-GRAPHICS-HANDOFF.md). [Graphics and experimental tire stage](DOT-DRY-TIRE-PBR-HANDOFF.md). [Unmarked asphalt baseline](DOT-PLAIN-ASPHALT-HANDOFF.md). [Previous shoulder-road stage](DOT-OPEN-ROAD-HANDOFF.md). [Previous city sky](DOT-NATURAL-SKY-HANDOFF.md). [Red car and actual waterfront](DOT-RED-RIVER-HANDOFF.md). [Persistence and scenery](DOT-PERSISTENCE-SCENIC-HANDOFF.md). [Damage and dispatch](DOT-DAMAGE-DISPATCH-HANDOFF.md). [Environment upgrade](DOT-ENVIRONMENT-HANDOFF.md). [Sport dynamics](DOT-DYNAMICS-HANDOFF.md). The chase-only overhaul is recorded in [DOT-CHASE-HANDOFF.md](DOT-CHASE-HANDOFF.md). Earlier work on architecture, wet handling, traffic, Metro navigation and the optional city model is documented in [DOT-METRO-HANDOFF.md](DOT-METRO-HANDOFF.md); the original mission prototype and its historical evidence remain in the older handoffs.

## Play

The default game is now **Rival Chase**, a dry daylight pursuit of the blue LaFerrari by your red LaFerrari, while 156 police chase only you on a single continuous unmarked surface. No buildings, trees, grass, river, traffic, rain, wet spray, shoulders, islands, road markings, parked roadblocks or invisible internal/outer walls. Actual full 2K CC0 clean-asphalt color, normal, roughness and displacement cues supply the charcoal dry surface with warm sky/neutral road lighting and red source LaFerrari. The original acceleration and unbraked steering remain. Allow longer braking distances, especially in turns. Rear slip generates smoke and fading marks. A gold ring warns of a cruiser committing to your predicted line. Change course and avoid hits to earn a clean dodge. The experimental traction model is retained only in native tests. The player may drive in any direction across the former map edge; the asphalt follows the player. 156 police simulate independently. The 36 core pursuers have 84 incoming reinforcements and 36 flank units. AHEAD counts cars within 230 m and more than 12 m forward. ONCOMING also requires opposing motion and an approach toward you. Turning can break the oncoming line. No nearby teleport: every recycled car leaves and returns at least 550m from the player. Far police use a shared flashing-lamp mesh, dissolve gradually over 335–415m and are culled at 430m, so the police can emerge naturally without visible respawns. Police damage alone fills the 0–100% capture meter. No cargo, pickup, delivery or safehouse objective. Catch the blue Ferrari by remaining within 7 metres for 0.65 seconds before police damage reaches 100%. Hard rival starts about 52m ahead and drives the identical vehicle profile with a fast, varying pace (typically about 100 km/h). The source model differs only in blue paint; the independent driving controller creates capture opportunities without speed boosts or teleporting. The blue diamond and bearing indicate its true position; it never belongs to the police fleet. The old survival-only mode is available locally with `-- --survival`.

- W/S accelerate/brake-reverse; A/D steer (arrows too); Space drift; Shift look back; hold Q/E to look left/right at roadside scenery.
- Tab police radar; F3 police route debug; V/F6 toggles optional desktop optical effects at driving speed. In the default, there is no fake street map or city zoom.
- R restart; M mute; Esc exit. The optional skyline control is disabled in the new default.
- Radar uses red dots for patrols, cyan for interceptors, orange for oncoming cars and a gold ring for the cruiser committed to a crossing. Incoming labels describe the threat relative to the car. Choose your own escape direction.
- The old C/1/2 mode shortcuts are removed. Old mission and compact logic are retained **only for native historical regressions**, not reachable from player controls.

Open `project.godot` then F5, or launch yourself from Terminal when other game windows are closed. Dot must not launch a foreground graphical run, listening sample or benchmark without specific user approval. All former city sources remain on disk, including notices. For the former shoulder-road version use `-- --golden-highway`; for the former city use `-- --legacy-city` (and optionally `--drone-city-preview`). Neither is active by default. See [Drone City asset notice](assets/DRONE-CITY-PREVIEW.md).

## Graphics quality

The default native mode and WebGL browser mode use the photographed HDR sky, sunlight aligned to its solar disk, PBR asphalt and car shading, detailed near cars, distance-based police geometry, bounded scattering and tire particles, and grade-aware camera animation. Mobile skips the optional optical pass and uses shorter shadow and detail ranges. Press P/F7 on desktop for a rolling frame-interval median, p95 and slow-frame count. Press V/F6 on desktop to enable/disable restrained peripheral speed blur and heat-haze approximation (no HUD blur).

Opt-in higher-quality native Forward+ mode, with screen-space ambient occlusion, visible-scene indirect light and moving object reflections, softer shadows and optical effects:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/HeistDrift -- --cinematic
```

The screen-space effects are not full ray tracing or unrestricted global illumination; higher graphics quality may cost FPS. Browser/mobile never enables costly native reflection or indirect passes. No foreground benchmark was run without permission.

## Native checks (no visible game window)

```sh
cd ~/projects/HeistDrift
HEIST_CHECK_DIR=.checks/next-chase bash tools/check.sh
```

The runner imports the project, tests archived modes separately, checks the current dry pursuit and runs two smoke checks. See [Open Asphalt handoff](OPEN-ASPHALT-HANDOFF.md) for measurements and limitations. Historical environments retain their [source notices](assets/environment/ENVIRONMENT-CREDITS.md). See the [sky credits](assets/environment/CITRUS-SKY-CREDITS.md), [asphalt credits](assets/environment/PLAIN-ASPHALT-PBR.md) and [vehicle credits](assets/CREDITS.md). Preserve assets/74782-license.txt. The police fan-art model is excluded.

## Online edition

[Play Heist Drift in your browser](https://hackhash07.github.io/HeistDrift/) · [Public repository](https://github.com/Hackhash07/HeistDrift). The browser edition opens directly into the original police chase: no rooms, loot or multiplayer arena. 156 real mobile police, damage-based capture, old keyboard controls, plus four portrait or landscape touchscreen controls: LEFT and RIGHT on the left, GAS above BRAKE on the right. Tap the result message to restart. Initial load is approximately 75 MB. It is generated from an isolated WebGL Compatibility copy, so the native Forward+ build remains unchanged. See [WEB-BUILD.md](WEB-BUILD.md).
