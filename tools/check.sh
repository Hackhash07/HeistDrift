#!/bin/bash
set -eu
G=/Applications/Godot.app/Contents/MacOS/Godot
D=${HEIST_CHECK_DIR:-.checks/current}
mkdir -p "$D"
"$G" --headless --path . --log-file "$D/import.log" --import > "$D/import.out"
if grep ERROR "$D/import.log"; then exit 1; fi
for t in run routes scene handling mission continuation hard_mode wet_handling architecture camera_beacon squad_participation balance route_guidance realism metro metro_navigation metro_pursuit metro_systems endless_chase sport_dynamics front_pursuit environment_pack damage_capture spatial_audio oncoming_dispatch pressure_director scenic_world pursuit_persistence opposing_waves source_waterfront opening_waterfront car_source_art natural_sky "$@"; do
 "$G" --headless --path . --log-file "$D/$t.log" --script "res://tests/$t.gd" -- --legacy-city > "$D/$t.out" || { tail -14 "$D/$t.out"; exit 1; }
 tail -1 "$D/$t.out"
done
"$G" --headless --path . --log-file "$D/open_road.log" --script res://tests/open_road.gd -- --golden-highway > "$D/open_road.out" || { tail -14 "$D/open_road.out"; exit 1; }
tail -1 "$D/open_road.out"
"$G" --headless --path . --log-file "$D/plain_asphalt.log" --script res://tests/plain_asphalt.gd > "$D/plain_asphalt.out" || { tail -14 "$D/plain_asphalt.out"; exit 1; }
tail -1 "$D/plain_asphalt.out"
for t in rolling_dynamics approach coverage dry_tire_physics plain_asphalt_pbr dry_tire_effects dry_tire_scene plain_front_waves manual_steering plain_large_fleet chase_touch phone_performance pursuit_crashes persistent_wrecks road_profile road_surface road_contact cinematic_daylight cinematic_camera surface_fx_realism vehicle_realism rival_chase patrol_visibility; do
 "$G" --headless --path . --log-file "$D/$t.log" --script "res://tests/$t.gd" > "$D/$t.out" || { tail -14 "$D/$t.out"; exit 1; }
 tail -1 "$D/$t.out"
done
"$G" --headless --path . --log-file "$D/smoke.log" --quit-after 120
"$G" --headless --path . --log-file "$D/legacy_smoke.log" --quit-after 120 -- --legacy-city
if grep -E 'ERROR|WARNING' "$D"/*.log; then exit 1; fi
