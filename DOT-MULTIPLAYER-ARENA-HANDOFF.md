# Heist Drift online arena handoff

## Scope
New web entry arena_menu.tscn, with original lobby, rule simulation, WebRTC transport, arena view and real HTTPS signaling worker (multiplayer/room_server). Native main.tscn police chase remains unchanged; only the isolated Pages export changes entry and renderer. Identical red Coupe source, existing dry asphalt and graded sky, old responsive arcade movement, visual tire slip/smoke/marks. No police, cargo, scenery or bots in browser arena. Player input and score authoritative at host, 60Hz simulation, 15Hz remote snapshots, 20Hz input plus reliable countdown/results. Six touch controls track individual finger indices. All source/asset notices preserved.

## Evidence as of first deployment
- First arena source: d411d1025f61e07fd6921dd9f8682046c9353d5a. GitHub Pages run 52468008945 successful. Actual published WebGL browser game loaded in two independent tabs, host created real room, guest used invite query, real connection status on both, host started countdown, both rendered 3D game and matching timer/roster; host drove, picked up shield and spread weapons, guest saw host position update, host fired (ammo 4 -> 2). No browser kill/respawn or round winner observed in that manual run.
- Live HTTPS signal service tested real create, join, relay, start and leave. Node built-in SQLite integration 18/18. No new account/paid relay or installations.
- Native headless arena rules 33/33, network protocol 20/20, view 35/35, lobby 8/8. Rules checks actual damage/elimination/score/respawn/winner; view checks authoritative HUD, actual screen touch and drag event path and simultaneous steering, throttle, drift and fire across 844x390 landscape and 390x844 portrait, per-finger release and focus reset.
- Responsive UI and cache-busting revision d4d785d19069f9d5232713b1fdb425c43f3b24d7; same native tests rerun, all pass. Pages run 52468665254 triggered.

## Limits and next steps
No claim of cross-network or actual phone hardware verification, competitive security, eight-driver load validation, sustained FPS benchmark or AAA graphics. STUN-only WebRTC may fail on restrictive networks; host must keep tab open. Source assets/road are preserved, WebGL materials may look different from native Forward+. Native game still available from its project file. Do not launch native foreground tests or install tools without approval. Use hidden browser checks; keep test-only data and credentials private.
