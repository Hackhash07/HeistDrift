# Browser edition: Heist Drift police chase

[Play in your browser](https://hackhash07.github.io/HeistDrift/) · [Public source](https://github.com/Hackhash07/HeistDrift).

The website opens straight into Rival Chase: pursue the identical blue LaFerrari in your red Ferrari, while all 156 police pursue only the player. No room creation, weapons, loot, multiplayer arena or police/thief selection. Remain within 7 metres of the moving blue Ferrari for 0.65 seconds to win. Real police collision damage reaching 100% ends the round in defeat; restart to try again. The Hard rival starts 52m ahead and maintains a fast, varying pace around 100 km/h with the same 108 km/h game speed cap as your Ferrari; it never teleports. The target HUD reports actual speed, distance and bearing. Same red LaFerrari asset, golden sky, arcade steering with updated braking and line interceptions and 156-car fleet. The dry PBR asphalt now has actual rolling 3D geometry, weathered surface finish, world-anchored small debris, and grade-aligned tires, camera, smoke and skid marks. No blocking debris or barriers; the horizontal simulation remains arcade. Distant police retain recognizable red/blue roof lamps and progressively dissolve at 335–415m; render cull 430m stays well inside the existing 550m off-screen dispatch bounds. Their physical motion and Hard rival remain unchanged.

The fleet includes 36 core police, 84 inbound units and 36 flank units. See [current measurements and limitations](OPEN-ASPHALT-HANDOFF.md).

Graphics update: solar-aligned golden daylight, graded photographic sky, realistic PBR car materials, close-detail/distant police meshes, textured asphalt grit and contact shadows, layered smoke/dust, and suspension-responsive chase camera. V/F6 optionally enables restrained speed blur and distant heat shimmer on desktop; disabled by default in WebGL and always disabled for mobile. P/F7 shows recent frame times. Native-only screen-space bounce/reflections/AO require Forward+ and the opt-in --cinematic flag.

Desktop keyboard: W/S or up/down drive/brake; A/D or left/right steer; Space drift; Shift rear camera; Q/E side view; R restart; M mute; Tab radar. Phone: hold LEFT and RIGHT on the lower left to steer. Hold GAS above BRAKE on the lower right to accelerate or brake. Steering and pedals support simultaneous touches. Tap the end-of-round message to restart.

A sharp dodge at speed can make nearby police cars collide. A hard physical collision within the dodge window wrecks both cars. Turbulent fire rises from the impact, followed by drifting smoke and brief sparks. The blast causes no damage to the player. Wrecks remain at their world locations as physical obstacles until the game restarts. Replacement police can enter from beyond view.

## Hosting and limitations

Godot 4.8 WebGL 2 Compatibility single-threaded browser build from an isolated source copy, with capped CSS-pixel framebuffer and versioned resources. Native Metal Forward+ project unchanged by renderer/export adaptations. Browser graphics and FPS can differ; first-time load approximately 75 MB. No installation/account required for solo play. No room service is used by this build. The previous arena source is archived in Git history and no longer in main or the browser export. Existing asset notices retained; no new paid services, downloads or installations requested.

See assets/CREDITS.md, assets/74782-license.txt and the published credits page. Source LaFerrari is the attributed artist model; not an official Ferrari-licensed game. Police fan-art not used.
