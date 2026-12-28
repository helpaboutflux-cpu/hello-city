# Hello City — v0.1.0 (Phase 1)

**Tomorrow Games (`투모로우 게임즈`)** · Godot 4.3 native Android open-world city sandbox
(`com.tomorrowgames.hellocity`).

Hello City is the Godot 4 successor to the web prototype *Vice Open World*: a clean, grounded
**modern city in daylight, sunset and night** — no neon, no cyberpunk. Phase 1 is a playable
skeleton district ready to grow district by district.

## Download

- **APK (arm64, signed):** GitHub Actions artifact & Release `v0.1.0` → `HelloCity-v0.1.0.apk`
  (see the latest [Actions run](../../actions) or [Releases](../../releases)).

## What's in Phase 1

### City
- **Layered roads**: 30 m avenue (two carriageways + grass median), 4 cross streets, 2 secondary
  streets, 20 city blocks with raised sidewalks, lane dashes, edge lines, crosswalks & stop lines.
- **Curved elevated overpass (8 m)**: S-curved deck above the avenue with driveable ramps at both
  ends (x = ±120 → ±165), jersey barriers, deck lane markings and highway gantry signs.
  Pillars are placed **only where their footprint sits on the avenue median and touches no ground
  road or building** (13 piers placed, 4 candidates skipped at the cross-street intersections).
- **Downtown blocks** with the approved Mint CC0 buildings:
  - `glass-skyscraper-tower` (central plaza landmark, 60 m) + `modern-office-skyscraper` (54–58 m) + `japanese-city-building` (14–24 m) + Kenney skyline filler.
  - `cyberpunk-city-building` is intentionally **not** included.
- **Police Station landmark** (tevy.dev CC0 police-station model) on the central-south block,
  with **4 police cars parked neatly nose-out in the forecourt**:
  Mint Black & White Police Car, Mint Police SUV, tevy.dev Police Patrol Car (LOD1), Mint Futuristic Police Car.
  Two static Mint police officers stand guard at the entrance.
- **Street life**: 6 traffic cars driving lanes, 8 sidewalk pedestrians (tevy CC0 citizens), 4
  patrolling police officers (rigged, navy uniform + cap), trees, street lamps (night point
  lights), traffic lights, fountain, and re-used CC0 / CC BY 4.0 props (construction yards, plaza
  furniture, cones, barricades, containers).

### Gameplay
- **Third-person player** (`Grab3D Casual Man`, rigged Walk/Run): WASD + Shift sprint + Space jump,
  smooth orbit camera (SpringArm collision), curb/sidewalk step-up, mobile virtual joystick.
- **Arm-raised aiming & shooting** on real skeleton bones: both arms raise toward the target with
  procedural skeleton-space bone rotation (upper arm + forearm, minimal-arc quaternion), a pistol
  is placed in the right hand, **recoil kick** springs the arms up/back on every shot, with muzzle
  flash, tracer and raycast hit detection.
- **Police officers**: patrol → chase → combat (stop, two-hand aim pose, recoil shooting with
  spread), take damage, go down and respawn; **wanted level 0–5** pips with heat decay.
- **Vehicles**: enter/exit any of the 10 cars (`E` / touch button). Arcade car physics with
  4-wheel ground ray sampling (drives up the ramp onto the curved overpass and along the 8 m deck),
  steering, slope gravity, handbrake, spinning/steering wheels, head/tail lamps and night
  headlight spot lights, camera follow, `km/h` HUD.
- **Time of day**: `낮 / 노을 / 밤` toggle (HUD buttons or `T`) with smooth transitions; at night
  street lamps, headlights and window/sign glow switch on.

### HUD
Minimal: `HELLO CITY · TOMORROW GAMES` chip, WANTED pips, health bar, time toggle, speedometer,
contextual prompt (`탑승 · E` / `하차 · E`), title card, pause overlay (`Esc` / `II`) with control
help. Touch UI: left joystick, right-drag camera, buttons 발사 / 조준 / 점프 / 탑승 / 달리기.

## Controls

| | PC | Android |
|---|---|---|
| Move | WASD / arrows | left joystick |
| Sprint | Shift | 달리기 toggle |
| Jump | Space | 점프 |
| Aim | hold right mouse | hold 조준 |
| Fire | left mouse | hold 발사 |
| Enter / exit vehicle | E (or F) | 탑승 / 하차 |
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
  main.gd                bootstrap: input map, world, vehicles, officers, pedestrians, HUD, wanted
  world_builder.gd       procedural city: roads, markings, blocks, buildings, overpass, pillars, props
  environment_controller.gd   day/sunset/night presets & lighting
  rig_character.gd       rigged GLB driver: manual animation stepping + aim/recoil skeleton pose + gun/cap
  player.gd              third-person controller, camera, shooting, vehicle enter/exit, step-up
  vehicle.gd             arcade car with 4-wheel ground ray sampling (ramps/overpass)
  police_officer.gd      patrol / chase / combat AI, aim+recoil shooting, damage/down/respawn
  pedestrian.gd          sidewalk walkers
  traffic_car.gd         kinematic lane traffic
  hud.gd, touch_button.gd, touch_joystick.gd   HUD & touch controls
  mesh_builder.gd        SurfaceTool quad accumulator for markings / deck / barriers
  selftest.gd            headless automated test (12 checks) — `godot --headless --path . -- --selftest`
assets/
  models/{buildings,vehicles,characters,props}   normalized GLBs (see CREDITS.md)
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
3. Runs `godot --headless --import` then the **headless self-test** (`-- --selftest`, 12/12 checks:
   grounding, walking, aim pose, shooting an officer, driving, **driving up the overpass ramp**,
   night toggle, officer AI combat, officer down, pillar clearance, building overlaps, parking).
4. Exports a **signed release APK** `HelloCity-v0.1.0.apk` (arm64-v8a) with `--export-release`,
   uploads it as the `HelloCity-v0.1.0-apk` artifact and attaches it to the `v0.1.0` GitHub Release.

Local rebuild (same as CI):

```bash
godot --headless --path . --import
godot --headless --path . -- --selftest
godot --headless --path . --export-release "Android" dist/HelloCity-v0.1.0.apk
```

> **Release keystore note:** `android/hellocity-release.keystore` (alias `hellocity`) is a
> self-signed key generated for this project so CI can sign consistent updates without paid
> services. It is committed to this repo (password `hellocity-release`). If Hello City is ever
> published on Google Play, generate a new private keystore outside the repo before the first upload.

## Self-test output (headless, Godot 4.3.stable)

```
[SELFTEST] buildings=50 props=160 vehicles=10 officers=4 peds=8 traffic=4 pillars=13 pillars_skipped=4 building_rects=50
[SELFTEST] PASS T1 player_grounded  y=0.16 on_floor=true
[SELFTEST] PASS T2 walk  dist=6.04
[SELFTEST] PASS T3 aim_pose  before=(-0.04, -0.84, -0.55) after=(0.32, 0.05, 0.95)
[SELFTEST] PASS T4 shoot_hits_officer  shots 0->1 officer_hp 100.0->66.0
[SELFTEST] PASS T5 drive  kmh=70.7
[SELFTEST] PASS T6 overpass_ramp  y 2.14 -> 8.05 at x=-83.3
[SELFTEST] PASS T7 night_toggle  sun_energy=0.30 street_lights=true
[SELFTEST] PASS T8 officer_combat  state=2 shots=5 player_hp 100.0->...
[SELFTEST] PASS T9 officer_down  state=3 down_count=1
[SELFTEST] PASS T10 pillars_clean  pillars=13 bad=0 skipped=4
[SELFTEST] PASS T11 buildings_no_overlap  overlaps=0
[SELFTEST] PASS T12 police_parking  spots=4
[SELFTEST] render_budget mesh_instances=565 triangles=1202896
[SELFTEST] RESULT 12/12
```

## Known limits (Phase 1)

- Built and verified **headlessly in the cloud** (import, scripts, physics, APK signature). On-device
  frame rate on the Galaxy S26 has **not** been measured yet — do not assume 60 fps until it runs
  on the phone. The build is arm64-v8a only.
- No audio yet; traffic cars are kinematic and do not collide with the player.
- The rigged police officer is the tevy CC0 citizen rig re-dressed with a navy tint + procedural cap
  (the Mint police officer GLB is a static mesh with no skeleton, so it is used for the two static
  guards at the station entrance).
- No on-device performance tuning (LODs for filler buildings, texture compression overrides) yet.
