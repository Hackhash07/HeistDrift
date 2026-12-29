# Browser edition

Source and native game remain the Godot 4.8 project. The Web pipeline builds an isolated copy with Godot's WebGL 2 Compatibility renderer and single-threaded official Web release template; native Mac Forward+ settings are not changed. The browser may look different from native due to renderer limitations. Keyboard: W/S drive/brake, A/D or arrows steer, Space drift, Shift rear view, Q/E side view, R restart, M mute, Tab radar. The game opens directly into the ready-to-drive chase. Browsers can require the first click/tap/key interaction before audio plays.

Game sources, authorized adapted assets, and license notices are public in the repository. Local build caches, Blender and other executables, visual references and old QA screenshots are excluded. External files in Downloads are not uploaded. The separate browser build includes asset notices. The source LaFerrari concept is an attributed CC BY-SA artist model, not an official Ferrari-licensed game. Police fan-art is not included.

## Verified deployment

Public source: https://github.com/Hackhash07/HeistDrift

Playable web edition: https://hackhash07.github.io/HeistDrift/

Successful [official Godot 4.8 build and Pages deployment](https://github.com/Hackhash07/HeistDrift/actions/runs/52465903276) from commit c5577eb. Web artifacts returned HTTP 200 with correct content types; the actual index, JavaScript, WebAssembly, PCK and credits were reachable. Opened the published URL in ChatGPT's background browser and confirmed the car/sky/road rendered, W accelerated from rest to 76 km/h, timer advanced, oncoming police appeared, right input and collisions occurred. Browser HUD showed 60 FPS in that brief example (not a controlled browser performance benchmark). WebGL Compatibility differs visually from Metal Forward+ native renderer; browser playback may vary with browser and hardware. First load automatically transfers approximately 75 MB (43.0 MB PCK + 32.0 MB WASM) before the ready screen. No installation required. Start by clicking the canvas to ensure it receives keyboard/audio input.

All 41 native suites passed after restoration of the prior arcade handling. User authorized public source and official hosted build. No engine/templates downloaded to the user's Mac. Source and third-party asset credits retained. No new scheduled tasks.
