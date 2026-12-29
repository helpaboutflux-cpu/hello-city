# Hello City — Credits & Asset Licenses

Hello City v0.4.0 by **Tomorrow Games (`투모로우 게임즈`)**.

All 3D models and textures below are re-distributed under their original free licenses.
Third-party files are kept as-is apart from format normalization (see «Processing notes»).

## CC0 1.0 Universal (public domain)

### Mint (mint.gg) — CC0, no attribution required
| In-game file | Source | Notes |
|---|---|---|
| `buildings/mint_glass_skyscraper.glb` | https://mint.gg/free-3d-models/glass-skyscraper-tower | 19,172 tris, 3× 1024px textures |
| `buildings/mint_modern_office.glb` | https://mint.gg/free-3d-models/modern-office-skyscraper | 19,700 tris |
| `buildings/mint_japanese_building.glb` | https://mint.gg/free-3d-models/japanese-city-building | 19,490 tris |
| `vehicles/police_bw.glb` | https://mint.gg/free-3d-models/black-and-white-police-car | 19,778 tris |
| `vehicles/police_suv.glb` | https://mint.gg/free-3d-models/police-suv | 19,160 tris |
| `vehicles/police_futuristic.glb` | https://mint.gg/free-3d-models/futuristic-police-car | 19,082 tris |
| `characters/police_officer_mint.glb` | https://mint.gg/free-3d-models/police-officer-character | static mesh, 18,860 tris, 2048px source → 1024px |

`cyberpunk-city-building` (also Mint CC0) was **deliberately left out** — neon/cyberpunk is not the
theme of Hello City.

### tevy.dev — CC0 1.0 (https://tevy.dev/models)
| In-game file | Source |
|---|---|
| `buildings/tevy_police_station.glb` | https://tevy.dev/models/police-station (LOD1, 6,902 tris, 30×18 m, 8.7 m tall) |
| `vehicles/police_patrol_tevy.glb` | https://tevy.dev/models/police-car (LOD1, 13,864 tris) |
| `characters/citizen_hiker.glb` | https://tevy.dev/models/hiker (LOD1, 8,999 tris, idle/walk/wave/look_around) |
| `characters/citizen_cyclist.glb` | https://tevy.dev/models/cyclist (LOD1, 9,000 tris) |
| `characters/citizen_road_worker.glb` | https://tevy.dev/models/road-worker (LOD1, 8,999 tris) |
| `characters/citizen_casual_walker.glb` | https://tevy.dev/models/casual-walker (LOD0, 27,997 tris) |
| `characters/citizen_dog_walker.glb` | https://tevy.dev/models/dog-walker (LOD1, 8,999 tris) — also the base for the **rigged police officer** (navy uniform tint + procedural cap) |
| `props/traffic_cone.glb` | https://tevy.dev/models/traffic-cone (775 tris) |
| `props/shipping_container.glb` | https://tevy.dev/models/shipping-container-20ft (5,752 tris) |
| `props/cafe_chair.glb` | https://tevy.dev/models/bentwood-cafe-chair (2,124 tris) |
| `props/picnic_table.glb` | https://tevy.dev/models/picnic-table (240 tris) |
| `trees/tevy_plane_tree.glb` | https://tevy.dev/models/plane-tree (LOD1, 20,272 tris, 22.4 m tall mature London plane street tree) |
| `trees/tevy_plane_tree_lod2.glb` | https://tevy.dev/models/plane-tree (LOD2, 4,736 tris — secondary-street distance trees) |
| `vehicles/helicopter_light.glb` | https://tevy.dev/models/light-helicopter (LOD1, 21,926 tris, 9.8 m long, 10.4 m three-blade main rotor + tail rotor; separate `main_rotor` / `tail_rotor` parts spun in game) |

### tevy.dev — CC0 1.0 · v0.4.0 new vehicle fleet (https://tevy.dev/models)
Downloaded as LOD2 GLBs (lowest-poly LOD, 3.2k–7.6k tris each) from `https://tevy.dev/models/<slug>/v1/lod2.glb`,
normalized with gltf-transform (`copy` → `ktxdecompress` → `dequantize`) exactly like the v0.2 tevy assets.
Colour variants are made in-engine by tinting each model's `paint` material (the GLB files are unchanged).

| In-game file | Source slug | LOD2 size | Tris | In-game length |
|---|---|---|---|---|
| `vehicles/tevy_sedan.glb` | `family-sedan` (Family Sedan) | 122.7 KB | 5,632 | 4.9 m |
| `vehicles/tevy_hatchback.glb` | `hatchback` (Five-Door Hatchback) | 77.4 KB | 4,086 | 4.1 m |
| `vehicles/tevy_suv.glb` | `suv` (Mid-Size SUV) | 73.4 KB | 3,581 | 4.65 m |
| `vehicles/tevy_taxi.glb` | `city-taxi` (City Taxi) | 113.5 KB | 4,215 | 4.7 m |
| `vehicles/tevy_taxi_yellow.glb` | `yellow-taxi` (Yellow Taxi Cab) | 77.1 KB | 3,408 | 5.05 m |
| `vehicles/tevy_van.glb` | `delivery-van` (High-Roof Delivery Van) | 66.9 KB | 3,253 | 5.95 m |
| `vehicles/tevy_pickup.glb` | `pickup-truck` (Crew-Cab Pickup) | 110.6 KB | 3,903 | 5.3 m |
| `vehicles/tevy_muscle.glb` | `muscle-car` (Muscle Car) | 116.1 KB | 4,939 | 4.9 m |
| `vehicles/tevy_bus.glb` | `city-bus` (Low-Floor City Bus) | 95.6 KB | 4,036 | 12.4 m |
| `vehicles/tevy_ambulance.glb` | `ambulance` (Ambulance) | 249.5 KB | 5,362 | 7.3 m |

All ten models are CC0 1.0 (no attribution required; credited here for clarity).

### Grab3D — CC0 1.0 (https://grab3d.com/models/nature/)
| In-game file | Source | Notes |
|---|---|---|
| `trees/grab3d_date_palm.glb` | Grab3D *Date Palm Tree* (`https://grab3d.com/dl/date-palm-tree/date-palm-tree.glb`, CC0 1.0, no login) | Avenue & plaza palm trees. Original: 19,728 tris, 3× 2048px JPEG textures, 1.7 MB. **Processed for mobile:** welded + simplified ratio 0.35 → **6,904 tris**, textures resized to **1024px** → 0.84 MB. |

### Grab3D — CC0 1.0 (https://grab3d.com/models/characters/man/)
| In-game file | Source | Notes |
|---|---|---|
| `characters/player_casual_man.glb` | Grab3D *Casual Man* rigged GLB (`/dl/man-rigged/man-rigged.glb`, CC0 1.0) | Player protagonist. Original: 244,257 tris, 3× 2048px textures, 54-joint skeleton, `walk` + `run` clips. **Processed for mobile:** welded + simplified to **73,275 tris / 65,987 verts** (gltf-transform `simplify` ratio 0.3, preserving skin weights & both animations), textures resized to **1024px JPEG** → 4.9 MB (from 13.05 MB). AI-assist disclosure from Grab3D's own license: base mesh/textures were AI image-to-3D generated (Meshy) then cleaned in Blender. |

### Kenney (kenney.nl) — CC0 1.0
Re-used from the earlier Vice Open World build (embeds Kenney colormap texture):
- `buildings/kenney_*.glb` — City Kit (Commercial) low-detail buildings & skyscrapers (skyline filler)
- `props/street_light_curved.glb`, `traffic_light.glb`, `road_sign_stop.glb`, `road_sign_street.glb`, `dumpster.glb`, `construction_barrier.glb` — City Kit / Roads
- `props/tree_palm.glb`, `tree_palm_tall.glb`, `tree_palm_short.glb`, `plant_bush.glb`, `rock_large_a.glb` — Nature Kit

### zuujis sports cars — CC0 1.0
`vehicles/sports_bluehour.glb`, `sports_broadside.glb`, `sports_longnote.glb`, `sports_quickstep.glb`,
`sports_skipjack.glb`, `sports_windshift.glb` — the 6 CC0 sports cars already present in
`work/vice-openworld/public/models/cars/`. They are used as **general traffic and parked cars**.
(Quaternius *LowPoly Cars* on itch.io has no direct static download link — the itch page requires
the interactive download flow — so the existing CC0 cars were reused instead.)

### ambientCG textures — CC0 1.0
`assets/textures/asphalt-*`, `concrete-*`, `grass-*`, `pavers-*` (albedo/normal/rough) from the
Vice Open World asset folder (ambientCG CC0).

## CC BY 4.0 (attribution required)

### NVIDIA SimReady assets via codepawl/simready-glb — CC BY 4.0
Original models: **NVIDIA SimReady** — https://huggingface.co/datasets/nvidia/simready-assets (CC BY 4.0,
https://creativecommons.org/licenses/by/4.0/). Web GLB conversion: https://huggingface.co/datasets/codepawl/simready-glb
(CC BY 4.0; models by NVIDIA SimReady, converted/compressed by that dataset).
| In-game file | Source asset | Notes |
|---|---|---|
| `props/barricade.glb` | `environment_barricade_a01` | simplified for mobile to 6,642 tris |
| `props/crate_plywood.glb` | `crate_plywood_a04` | 3,542 tris |
| `props/drum_steel.glb` | `drum_steel_a01` | simplified to 5,018 tris |
| `props/pallet.glb` | `pallet_a01` | 2,052 tris |
| `props/trashcan_blue.glb` | `trashCan_domed_blue_b01` | 7,332 tris |

## Fonts

- **Pretendard** (Bold / Medium) — © Kil Hyung-jin, SIL Open Font License 1.1
  (license text: `assets/fonts/LICENSE-Pretendard.txt`). Used for all HUD & menu text (Korean + Latin).

## Processing notes

- Embedded textures in tevy.dev / SimReady / tevy character GLBs use `EXT_meshopt_compression` +
  `KHR_texture_basisu` (KTX2) which Godot 4.3's glTF importer cannot read directly. Each file was
  normalized offline with `gltf-transform` (`copy` → `ktxdecompress` with KTX-Software 4.4.2 `ktx` →
  `dequantize` → resize/JPEG/PNG re-encode). Output GLBs carry no required extensions.
- **v0.2.0 trees & helicopter**: tevy.dev `plane-tree` (LOD1/LOD2) and `light-helicopter` (LOD1)
  went through the same meshopt/KTX2 → standard GLB pipeline and were resized to 1024px textures
  (`_tools/process_v02.sh`). The Grab3D date palm (plain glTF, no extensions) was resized to 1024px
  and welded + simplified (ratio 0.35) with `gltf-transform`.
- **Tree wind sway** is a custom Godot 4 vertex shader written for this project
  (`scripts/tree_wind.gdshader`): height-weighted world-space sway + per-vertex leaf flutter, with a
  per-instance phase taken from the tree's world position so trees never sway in unison. The tevy
  plane-tree source carries a `_WIND` custom attribute and `COLOR_0` wind mask; the in-game shader
  is a lightweight height-based approximation that runs on the GPU (GL Compatibility friendly).
- Mint GLBs are standard glTF 2.0 (2048px JPEG); they are resized to 1024px for the APK.
- **v0.4.0 audio**: every sound is synthesized from scratch by `tools/gen_audio.py` (Python standard
  library only: `wave`, `math`, `random`, `struct`) — `assets/audio/{footstep,gunshot,shutter,engine_loop,heli_loop,city_ambient,ui_tap}.wav`,
  16-bit PCM mono, 274.7 KiB total. No third-party samples, no external audio licence obligations.
- **v0.4.0 new vehicle GLBs**: tevy.dev LOD2 files decoded from `EXT_meshopt_compression` +
  `KHR_texture_basisu`/`KHR_mesh_quantization` to plain glTF 2.0; the ambulance keeps its 3 small
  embedded PNGs (~150 KB), the other nine carry only a normal-map PNG each. Total ~1.8 MB before
  Godot import.
