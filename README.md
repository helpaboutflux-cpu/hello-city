# Hello City — v0.2.0

**Tomorrow Games (`투모로우 게임즈`)** · Godot 4.3 native Android open-world city sandbox
(`com.tomorrowgames.hellocity`).

Hello City is the Godot 4 successor to the web prototype *Vice Open World*: a clean, grounded
**modern city in daylight, sunset and night** — no neon, no cyberpunk.

## Download

- **APK (arm64, signed):** GitHub Actions artifact & Release `v0.2.0` → `HelloCity-v0.2.0.apk`
  (see the latest [Actions run](../../actions) or [Releases](../../releases)).

## What's new in v0.2.0

### Real trees + GPU wind sway
- **48 real trees** replace the blocky Kenney palms:
  - **tevy.dev Plane Tree** (`trees/tevy_plane_tree.glb` LOD1 × 8 along the central avenue,
    `trees/tevy_plane_tree_lod2.glb` LOD2 × 20 along the secondary streets) — round street trees.
  - **Grab3D Date Palm** (`trees/grab3d_date_palm.glb`, simplified 0.35 → 6,904 tris, 1024px) × 20
    along the avenue sidewalks and plaza.
- **`scripts/tree_wind.gdshader`** — custom Godot 4 vertex shader (`ShaderMaterial`) on every tree
  foliage / branch / trunk surface: height-weighted world-space sway with layered sine gusts,
  subtle per-vertex leaf flutter, trunk base pinned at the ground and a **per-tree phase seeded
  from world position** so no two trees sway in unison. 4 shared shader materials total.
- Self-test verifies every tree spot is clear of roads, the police forecourt/driveway and the
  overpass ramps (0 bad spots).

### Dense city & skyline (real-device feedback)
- **226 buildings** (was 50): the 6 downtown blocks are packed with 40+ varied Mint CC0 buildings
  (glass skyscraper tower, modern office, Japanese city building) around the 60 m landmark, every
  outer block is rejection-packed with 10–12 cheap Kenney fillers, and an **86-building distant
  skyline ring (MultiMesh, 92.7k tris, 1 batch per model)** fills the horizon from every angle.
- **Per-instance architectural colour tints** — warm cream/limestone, sandstone, cool slate blue,
  silver glass, charcoal concrete, terracotta brick, soft sage grey, taupe, pale ochre — so
  neighbouring buildings read clearly apart (no neon). Realistic matte vs. glass gloss contrast
  (glass towers roughness 0.16 / metallic 0.55, stone/brick matte 0.76).
- Roads, overpass / ramps, police station forecourt & driveway, plaza, tower entrance and the two
  helipads stay clear (all covered by self-test checks: buildings overlap 0, pillars clean, trees 0
  bad spots).

### Rooftop access & skyfall
- The 60 m glass landmark now has a **glowing ground-floor elevator door** (`ROOF · 옥상` ring on the
  plaza side): stand on the ring and press `E` / **옥상** button → fade-teleport to the **rooftop
  deck** (waist-high 0.55 m safety ledges you can jump over). A rooftop **return elevator hut**
  (`1층` ring) brings you back to the plaza.
- **Skyfall feel**: while falling fast from height > 5 m the camera FOV widens + tilts slightly down
  and 26 world-space wind-streak particles rush upward past the camera. Landing triggers camera
  shake, a one-shot dust puff, and **cushioned fall damage** (hurts & flashes HP, leaves at least
  1 HP — falls never kill outright).

### Flyable helicopter + engine failure & explosion VFX
- **tevy.dev Light Helicopter** (CC0 LOD1, 21,926 tris) parked on the **rooftop helipad** and on a
  **ground plaza helipad** (east of the fountain, easy to find on foot).
- Enter/exit with `E` / **탑승·하차** (exit only when near the ground). Spinning main + tail rotors,
  body tilt (nose dips with speed, banks into turns), smooth chase camera, HUD `ALT m · km/h`,
  dedicated mobile **상승 / 하강 / 엔진고장** buttons + joystick (pitch/roll) while piloting.
- **Engine failure** triggers: `K` key / **엔진고장** test button, flying above 112 m, or leaving the
  232 m map bounds (also hard crashes > 13 m/s). Failure → engine smoke + spark trail, wobbling
  pitch-down descent → on impact: **explosion** = fireball burst + dark smoke plume (pre-warmed
  `CPUParticles3D`, GL Compatibility safe), pre-existing `OmniLight3D` flash (kept at energy 0 until
  the blast — no runtime light creation), strong camera shake, charred wreck. The player respawns at
  the ground pad after 3 s, and the helicopter reappears at its original pad after 6.5 s.
- Explosion VFX uses `CPUParticles3D` instead of `GPUParticles3D` (counts are tiny: 16–30) for
  guaranteed rendering in the **GL Compatibility** renderer on Android.

### Real-device bug fixes (v0.1.0 on Galaxy S26)
- **`낮/노을/밤`, `II` pause & `계속하기` now respond to touch**: `project.godot`
  `pointing/emulate_mouse_from_touch=true`. Custom `touch_button.gd` / `touch_joystick.gd` ignore
  emulated mouse events (`InputEvent.DEVICE_ID_EMULATION`) so mobile touches never double-fire.
- **No more stuck buttons / joystick**: touch controls reset on focus loss, app pause, visibility
  change, pause toggle and on stray releases; look-drag never steals a touch that started on a
  control.
- **Legs stop when standing still**: Grab3D Casual Man has no `idle` clip — the rig now samples the
  walk cycle for a neutral passing pose and freezes/blends to it when stopped (previously the walk
  cycle kept creeping). Joystick deadzone 0.12 returns exact `Vector2.ZERO` for thumb tremor, and
  horizontal velocity snaps to 0 on the floor.
- **Police SUV wheels**: all four police cars verified grounded; Mint SUV gets a 5 cm contact lift
  (others 2 cm) so tyres sit cleanly on top of the paving.
- **HUD title readability**: translucent dark rounded backdrop behind `HELLO CITY · TOMORROW GAMES`
  plus dark outlines on all bold HUD text.
- **Daytime exposure & gloss**: ACES tonemapping (GL Compatibility), day sun 1.45 → 1.12, ambient
  0.62 → 0.44, exposure 0.95; darker cobblestone/pavers/concrete/grass albedos; glossy asphalt
  (roughness 0.68); vehicle paint/glass PBR tuning (`scripts/car_materials.gd`); sky reflections.
- **Traffic cars collide instead of ghosting through**: forward-cone braking/spacing behind other
  traffic, parked/driven vehicles and the player; hard overlap separation; priority-by-index
  intersection yield so no deadlocks; player vehicle & on-foot player also collide/push out of
  traffic.

### Other
- **Steering sign confirmed**: LEFT input turns LEFT (+heading), RIGHT turns RIGHT (−heading) —
  covered by self-test T16.
- Version `0.2.0` (`versionCode = 2`), package `com.tomorrowgames.hellocity`.
- Headless self-test extended from 12 to **22 checks** — all PASS.

## Controls

| | PC | Android |
|---|---|---|
| Move / tilt | WASD / arrows | left joystick |
| Sprint / descend | Shift (or Q / Ctrl) | 달리기 / 하강 |
| Jump / ascend | Space | 점프 / 상승 |
| Aim | hold right mouse | hold 조준 |
| Fire | left mouse | hold 발사 |
| Enter / exit vehicle, helicopter, elevator | E (or F) | 탑승 / 하차 / 옥상 / 1층 |
| Helicopter | W/S fwd-back · A/D yaw · Space up · Shift down · K engine fail | joystick + 상승/하강/엔진고장 |
| Camera | mouse (captured) | drag anywhere |
| Time of day | T or 낮/노을/밤 | 낮/노을/밤 |
| Pause | Esc | II |

## Project layout

```
project.godot            Godot 4.3 project (gl_compatibility renderer, mobile)
export_presets.cfg       Android preset (arm64-v8a, com.tomorrowgames.hellocity, signed release)
android/hellocity-release.keystore   self-signed release key used by CI (see note below)
scenes/main.tscn         entry scene (script: scripts/main.gd)
scripts/
  main.gd                bootstrap: input map, world, vehicles, helicopters, officers, peds, HUD,
                         interaction dispatch (cars / helis / elevators), wanted level
  world_builder.gd       procedural city: roads, markings, blocks, dense tinted buildings, skyline
                         ring (MultiMesh), overpass, rooftop deck + helipads, trees, props
  tree_wind.gdshader     GPU tree wind sway vertex shader (height-weighted, per-instance phase)
  environment_controller.gd   day/sunset/night presets, ACES tonemap, sky reflections, lighting
  rig_character.gd       rigged GLB driver: manual animation stepping + neutral standing pose +
                         aim/recoil skeleton pose + gun/cap
  player.gd              third-person controller, camera, shooting, vehicle/heli/elevator enter-exit,
                         skyfall FOV/wind streaks, landing dust/shake, cushioned fall damage
  vehicle.gd             arcade car with 4-wheel ground ray sampling (ramps/overpass) + traffic collision
  helicopter.gd          arcade helicopter flight, rotors, chase cam, engine failure, explosion VFX
  traffic_car.gd         kinematic lane traffic with forward braking, spacing, yield, separation
  car_materials.gd       shared PBR gloss tuning for imported car materials
  police_officer.gd      patrol / chase / combat AI, aim+recoil shooting, damage/down/respawn
  pedestrian.gd          sidewalk walkers
  hud.gd, touch_button.gd, touch_joystick.gd   HUD & touch controls (flight HUD, fade, toast)
  mesh_builder.gd        SurfaceTool quad accumulator for markings / deck / barriers
  selftest.gd            headless automated test (22 checks) — `godot --headless --path . -- --selftest`
assets/
  models/{buildings,vehicles,characters,props,trees}   normalised GLBs (see CREDITS.md)
  textures/              ambientCG CC0 PBR textures
  fonts/                 Pretendard (OFL)
  ui/                    launcher icons
CREDITS.md               CC0 vs CC BY 4.0 attribution
.github/workflows/android-apk.yml   CI: Godot 4.3 + Android SDK/JDK17 → signed APK artifact + Release
```

## Build (Android APK, 0 KRW — GitHub Actions)

`.github/workflows/android-apk.yml` runs on every push to `main`:

1. Downloads Godot **4.3-stable** + Android export templates.
2. Sets up JDK 17 and uses the runner's Android SDK; creates the standard debug keystore for the
   editor settings.
3. Runs `godot --headless --import` then the **headless self-test** (`-- --selftest`, 22/22 checks:
   grounding, walking, aim pose, shooting, driving, overpass ramp, night toggle, officer AI,
   officer down, pillar clearance, building overlaps, police parking, tree assets + wind shader +
   clear tree spots, dense skyline, police car ground contact, steering left/right, emulated touch
   buttons + joystick deadzone, idle legs stop, rooftop elevator teleport, helicopter fly + rotors,
   engine-fail → explosion → recovery, traffic collision avoidance).
4. Exports a **signed release APK** `HelloCity-v0.2.0.apk` (arm64-v8a) with `--export-release`,
   uploads it as the `HelloCity-v0.2.0-apk` artifact and attaches it to the `v0.2.0` GitHub Release.

Local rebuild (same as CI):

```bash
godot --headless --path . --import
godot --headless --path . -- --selftest
godot --headless --path . --export-release "Android" dist/HelloCity-v0.2.0.apk
```

> **Release keystore note:** `android/hellocity-release.keystore` (alias `hellocity`) is a
> self-signed key generated for this project so CI can sign consistent updates without paid
> services. It is committed to this repo (password `hellocity-release`). If Hello City is ever
> published on Google Play, generate a new private keystore outside the repo before the first upload.

## Self-test output (headless, Godot 4.3.stable, v0.2.0)

```
[SELFTEST] buildings=226 props=228 vehicles=10 officers=4 peds=8 traffic=4 pillars=13 pillars_skipped=4 building_rects=226
[SELFTEST] PASS T1 player_grounded  y=0.16 on_floor=true
[SELFTEST] PASS T2 walk  dist=6.04
[SELFTEST] PASS T3 aim_pose  before=(-0.25, -0.94, -0.22) after=(0.32, 0.05, 0.95)
[SELFTEST] PASS T4 shoot_hits_officer  shots 0->1 officer_hp 100.0->66.0
[SELFTEST] PASS T5 drive  kmh=70.7
[SELFTEST] PASS T6 overpass_ramp  y 2.14 -> 8.05 at x=-82.6
[SELFTEST] PASS T7 night_toggle  sun_energy=0.30 street_lights=true
[SELFTEST] PASS T8 officer_combat  state=2 shots=5 player_hp 100.0->69.2
[SELFTEST] PASS T9 officer_down  state=3 down_count=1
[SELFTEST] PASS T10 pillars_clean  pillars=13 bad=0 skipped=4
[SELFTEST] PASS T11 buildings_no_overlap  overlaps=0
[SELFTEST] PASS T12 police_parking  spots=4
[SELFTEST] PASS T13 trees_wind_shader  trees=48 palms=20 planes=28 mats=4 wind_surfaces=104 bad_spots=0
[SELFTEST] PASS T14 dense_skyline  buildings=226 ring=86 ring_tris=92724
[SELFTEST] PASS T15 police_cars_grounded   v0:0.020 v1:0.050 v2:0.020 v3:0.020
[SELFTEST] PASS T16 steering_left_right  left: heading 1.57->2.27 z 75.0->73.7 | right: heading ->0.89 z 75.0->76.2
[SELFTEST] PASS T17 touch_buttons_deadzone  emulate_mouse=true night_btn_tap=true screen_tap_once=true deadzone_zero=true drag_nonzero=true
[SELFTEST] PASS T18 idle_legs_stop  stand_foot_drift=0.0000 standing=true walk_foot_move=39.836 has_stand=true
[SELFTEST] PASS T19 rooftop_elevator  prompt_up=true prompt_down=true roof_y=60.22 on_floor=true near_roof=true ground_y=0.16 uses=2
[SELFTEST] PASS T20 helicopter_fly  near=true entered=true alt=9.8 moved=13.2 main_rotor=77.5 tail_rotor=143.1 flight_hud=true
[SELFTEST] PASS T21 engine_fail_explosion_recovery  light_pre=true state_fail=2 smoke_spark=true exploded=true wreck=3 flash=8.6 dead=true override=true alive=true near_respawn=true heli_back=true t_explode=0.8
[SELFTEST] PASS T22 traffic_collision_avoidance  min_dist=6.3 overlaps=0 crossed(x=true z=true) follow_gap=6.4 stopped=true
[SELFTEST] render_budget mesh_instances=795 triangles=2006638 (+ ring MultiMesh 92,724 tris)
[SELFTEST] RESULT 22/22
```

## Known limits (v0.2.0)

- Built and verified **headlessly in the cloud** (import, scripts, physics, self-test, APK signature).
  On-device frame rate on the Galaxy S26 has **not** been measured yet — do not assume 60 fps until
  it runs on the phone. The build is arm64-v8a only.
- Render budget ≈ 2.10 M triangles (MeshInstance 2.01 M + MultiMesh ring 0.09 M) and ~800 mesh
  instances. Most extra triangles come from the dense downtown buildings and the real trees; if the
  S26 shows frame drops, the first knob to turn is plane-tree/date-palm LOD counts.
- No audio yet; siren/rotor/explosion sounds are not implemented.
- Traffic cars brake and separate kinematically (no rigid-body physics); traffic cars do not damage
  the player on contact.
- The tree wind shader is height-based (it ignores tevy's `_WIND` mask attribute for size); trees
  are visual only (no trunk collision).
- Rooftop access is on the central 60 m glass landmark only; other skyscrapers have no interior
  elevators.
- The rigged police officer is the tevy CC0 citizen rig re-dressed with a navy tint + procedural cap.
- Explosion/smoke/dust VFX use `CPUParticles3D` (small counts) instead of `GPUParticles3D` for GL
  Compatibility reliability on Android.
