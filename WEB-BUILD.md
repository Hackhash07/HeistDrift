# Heist Drift browser arena

[Play online](https://hackhash07.github.io/HeistDrift/) · [Public source](https://github.com/Hackhash07/HeistDrift/).

The browser edition is an original friends-only free-for-all car combat arena. Create a room, choose elapsed round time, maximum drivers (2–8) and score target, then send the six-character room code or invite link. The host starts after at least one friend connects. All drivers use the same existing red LaFerrari model and arcade handling on continuous unmarked dry asphalt under the golden sky. Mystery loot grants fictional pulse/spread energy weapons or a temporary shield. Eliminations score a point, eliminated players respawn; first to score limit or leading player at the timer wins. Ties use fewer deaths, then damage inflicted, then a stable ID. No police, cargo, scenery or bots.

Controls: WASD/arrows drive, Shift drifts, Space/F fires (desktop also has mouse fire); T toggles touch buttons. Phones detect touch input and offer simultaneous LEFT, RIGHT, GO, BRAKE, DRIFT, FIRE. Landscape recommended; portrait lobby and game layout are supported. No installation required.

## Hosting and limits

GitHub Pages automatically builds an isolated Godot 4.8 WebGL 2 Compatibility copy. The native Forward+ project and original pursuit remain intact. Single-thread web export avoids requiring cross-origin isolation headers. Browser graphics and frame rate can differ from the native build. Main URL redirects to a versioned build folder with invite query preserved. First visit requires a substantial game download (~75 MB in the initial arena build); low-memory mobile devices may struggle.

Room signaling and roster coordination are hosted on a persistent HTTPS room service with expiring rooms and random membership tokens. The protocol and original server source are under multiplayer/room_server. Gameplay is real WebRTC peer-to-peer with the room host as authority. No paid relay server or TURN is provisioned, so restrictive NAT/firewalls can prevent room connection. The host must stay online, and browser tab background throttling can slow the host. Do not use this research/arcade prototype as a competitive anti-cheat hardened service. There is no public lobby browser, online ranking, chat, bots, accounts or guaranteed cross-network connection. No new paid account or install was authorized.

Source and adapted asset credits are preserved. Local caches, executables, reference images and QA screenshots are excluded. The source LaFerrari concept is an attributed CC BY-SA artist model, not an official Ferrari-licensed game. No uncleared police fan-art. See DOT-MULTIPLAYER-ARENA-HANDOFF.md for verified evidence and outstanding testing.
