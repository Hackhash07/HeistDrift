# Hard Rival — difficulty retune, 29 Dec 2026
User found initial rival easy and full-throttle Elite/Nightmare too difficult. Asked for Hard, not Nightmare. Base 355b84f.

Only rival controller affects difficulty; original red/blue models, player/police physics, 156 police deployment, HUD speed display and 7m for 0.65s capture are unchanged. Hard starts 52m ahead (initial 44, Elite 60). It aims for a variable 26.4–28.8m/s, modest near-pressure increase, smooth steering and same exact Car API, no teleport or speed boost. Elite full-throttle release remains in Git history, no new mode/menu.

Compared multiple actual full-fleet probes. Selected intermediate controller, Mac native: direct tracking won at 26.45s, 66.58% police damage, closest 6.32m and 710.38m rival path. Straight driving lost at 35.10s (closest 51.36m). Lookahead and close-follow profiles lost at 34.78s and 31.25s (closest 20.46m and 21.97m). Rival peaks 28.91–29.43m/s (104–106 km/h). Direct target average after 3s 27.93m/s (100.56km/h). One full-run win and three police defeats: appreciably harder than original 13–16s wins and less punishing than Elite closest >=58m. Human skill varies; not a claim of universal win rates. No foreground launch/new downloads.

Current default test still verifies actual rival identity, police trajectory independence, attainable pace, full chase, close-contact win, defeat, restart, ground contacts. Prior easier and elite evidence remain in earlier handoffs. Final compatibility and published URL pending.
