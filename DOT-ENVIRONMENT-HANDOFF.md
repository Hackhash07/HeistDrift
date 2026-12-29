# Heist Drift — imported environment, rain and front-pursuit upgrade

29 Dec 2026. User asked to adapt all 13 specifically named downloaded environment sources, make falling rain legible, improve front-facing police approaches, preserve responsiveness and fair pursuit. Read prior DOT-DYNAMICS-HANDOFF.md and current source. Pure chase, sport target 108 km/h, 20 mobile police plus two anchored cars, R restart; no cargo/delivery. No foreground game/benchmark/render/audio opened. Only idle Godot editor PID 43507 before/after. Existing approved Blender used solely in background, factory startup, no autoexec, offline mode, scripts disabled when opening source files. No downloads/install/embedded model scripts executed. All eleven named ZIP CRCs passed; both standalone files present, including completed hydrant/rollershutter downloads. Original source files unchanged. No unrelated projects/schedules touched.

## All 13 source families in actual game

Separate compact derived GLBs, textures and dim sky under assets/environment; [credits](assets/environment/ENVIRONMENT-CREDITS.md), preserved archive notices, initial_environment_manifest.json and polyhaven_extra_manifest.json record provenance, source/output hashes and measured geometry. Private source inspections/export scripts/staged archives in .checks/asset-city/ and .checks/polyhaven-extra/. Runtime asset folder including extracted Godot images/import metadata is approximately 6 MB on disk, not hundreds of MB of scenes. Existing player/Drone City rights notices unchanged, unapproved police fan art excluded.

| Source | Actual adaptation and final native triangles |
|---|---|
| Trees & Bushes (Painkiller5555) | Three actual reduced source trees/bush descriptions, 4,195 / 4,191 / 1,796 tris rather than 1,523,878 scene tris; decimation, component thinning, scaled and original muted foliage shader. Stylized low-detail greenery, not photorealistic claim. |
| Simple Realistic Grass (raphaelmartines) | 640-triangle actual cluster; no source scatter, terrain photos/HDRI. |
| Muddy River (nickbrunner) | 2,482-triangle actual raw two banks/water mesh; cheap original animated water shader, four designated occupied landscaped basin lots. Neither drivable water nor full simulation. Separate derivative geometry CC BY-SA 3.0; no tutorial foliage, photos, textures, embedded Text, particles or ocean simulation. |
| Broadway (Rendars) | 5,460-triangle actual unbranded storefront group, selected from 680,719 source triangles. Original clean palette; no cars, brand/text/photo/sign images or whole scene. |
| Street Lamp 01 (Josh Dean) | 2,294 tris vs 30,610; 768px clean diffuse and warm separate bulb/glass finishes. Replaces primitive core poles in Metro, existing limited light pools remain. |
| Rollershutter Window (MP) | 552 tris, clean diffuse, no graffiti; mounted on architectural backing. |
| Modular Chainlink Fence | 1,957 tris, source wire alpha mask/posts and UVs retained; 30 alpha-wire faces; within occupied lots. |
| Grass Medium 01 | 334-triangle native small LOD vs ~2M source listing; no geometry-node scatter. Mixed with Simple Realistic Grass in beds. |
| Concrete Road Barrier | 1,250-triangle selected LOD; decorative off-road placement, no added police barricades. |
| Modular Urban Apartments Facade | 5,121 tris, actual two-story source door/window/trim module and source textures; selected panels not entire 170 MB archive. |
| Clean Asphalt | 1024² diffuse and 512² normal, 2.1m tile modulates near wet road color/ripples, lane paint/reflections remain; only sample within 95m. |
| Overcast Soil Pure Sky | 512×256 cool/dim EXR; subtle 128 radiance reflection source, existing night background color preserved. |
| Fire Hydrant | 1,164 tris, reduced from 3,970 initial compact export; source texture/bounds retained. |

Original archive HTML licenses: **CC BY 3.0** Trees & Bushes #78071; **CC BY-SA 3.0** Muddy River #76549, despite user summary naming 4.0. Preserve exact archival licenses, attribution and modification notices; river derivative remains separate under CC BY-SA 3.0 if distributed. No claim that other independent code shares that license. Broadway #84783 CC0, Simple Realistic Grass and all nine Poly Haven sources CC0; official sources/credits/links in environment credits. Third-party imagery and tutorial dependencies excluded, existing asset caveats unchanged.

## Budget and behavior

Actual downloaded PackedScenes are reduced and loaded into shared meshes/materials; MultiMesh batches per cell/type. Layered 5×5 tile window (25 max), 3×3 detailed tier, cheaper outer tier, rebuild/retier only on tile transitions. All mesh AABBs fit existing blocked lots; no collision/route/physics changes. Four river basins have visible retaining edges inside blocked land; nearby roads remain connected. Original procedural architecture remains, selected facades layered along street fronts, only expanded Metro primitive core lamps replaced. Existing optional Drone City shells preserved. No source particles, heavy geometry nodes, or extra shadow lights. Initial 25-cell design ~520k new loaded instance triangles, reduced to **331,822** final sampled peak before engine culling/distance/LOD. Max153 new mesh-batch/bed nodes, max11 new/retier cells per cardinal transition, 25 peak cells. 20 crossings environment-around CPU p95 **0.663ms**, max1.108ms; zero rejected footprint placements/missing resources. Disk sizes and headless CPU do not establish GPU FPS.

Rain: single CanvasItem shader still two sparse layers, elongated falling tapered streaks with fading tails, soft heads, varying brightness and pace-dependent stretch/lean. Analytical 720p far 28–43px, near46–69px, not actual rendered measurements. No added particles, loops, texture reads or scene nodes; shader resource/pace tested headlessly.

Police: modest 20% genuine delayed-radio age compensation extends predicted forward lead +10m at most (86m total delayed, live cap76m), existing report 1.25s delay/4s TTL. No teleport, fleet/capture inflation, or formation change. Same sport replay strict oncoming encounters **5→6**, 4 distinct oncoming units, broader front-visible units **8→9**, broader unit-time 4.83→5.58s (~15.5% up, ~12% duration-normalized); actual strict oncoming unit-time 2.37→2.33s, so not a claim of longer head-on periods. Tested 6,031 actual age-adjusted interceptor frames, no hidden targets or teleport. All 20 mobile and 2 parked remain, 12 ahead on reset. Survival 64.83→66.87s, six legs; up to seven interceptors, all mobile moved >=1323.88m. Genuine reckless/idle capture unchanged 5.17s/3.10s. More aggressive formations rejected for poor fairness.

## Full final native verification

22 suites passed (previous 20 plus six front-pursuit checks and fourteen environment pack checks), import and 120-frame smoke passed with no ERROR/WARNING in .checks/dot-environment-final/*.log. Runtime environment test checks model placement and shader bindings, reflection sky, river, road continuity, stream limits, fleet, rain shader. Thirteen mesh keys representing eleven mesh source families loaded and instantiated in opening district, both remaining sources asphalt/sky bound. Optional Drone City preview separately passed 23/23 with five placements; historical test-only mission 34.63s remains. Current chase replay CPU tick+sync p95 **2.286ms**, max36.031ms, versus prior sport p95 2.092ms (different length/conditions, no GPU inference). Legacy test scene p95 2.817ms/max40.45ms; optional preview p95 2.383ms/max4.589ms separate run, not significant comparison.

Run headless: cd ~/projects/HeistDrift && HEIST_CHECK_DIR=.checks/next-environment bash tools/check.sh

Pending independent user review: actual street-level camera rendered foliage/facades, road reflection/detail, rain legibility, police visibility and fair reaction time, river approach, human difficulty, full GPU performance. User may open game themselves. Foreground graphical/isolated 1080p benchmark only after specific permission; focus loss/resize invalidates. Previous interrupted benchmark remains invalid. No actual rendered appearance/audio or FPS claim from these tests.
