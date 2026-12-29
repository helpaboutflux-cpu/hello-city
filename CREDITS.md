# Hello City — Credits & Asset Licenses

Hello City v0.9.0 by **Tomorrow Games (`투모로우 게임즈`)**.

All 3D models and textures below are re-distributed under their original free licenses.
Third-party files are kept as-is apart from format normalization (see «Processing notes»).

## CC0 1.0 Universal (public domain)

### Mint (mint.gg) — CC0, no attribution required
| In-game file | Source | Notes |
|---|---|---|
| `buildings/mint_glass_skyscraper.glb` | https://mint.gg/free-3d-models/glass-skyscraper-tower | 19,172 tris, 3× 1024px textures |
| `buildings/mint_modern_office.glb` | https://mint.gg/free-3d-models/modern-office-skyscraper | 19,700 tris |
| `buildings/mint_japanese_building.glb` | https://mint.gg/free-3d-models/japanese-city-building | 19,490 tris |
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
| `vehicles/tevy_taxi.glb` | `city-taxi` (City Taxi) | 113.5 KB | 4,215 | 4.7 m |
| `vehicles/tevy_muscle.glb` | `muscle-car` (Muscle Car) | 116.1 KB | 4,939 | 4.9 m |
| `vehicles/tevy_ambulance.glb` | `ambulance` (Ambulance) | 249.5 KB | 5,362 | 7.3 m |

All ten models are CC0 1.0 (no attribution required; credited here for clarity).


### tevy.dev — CC0 1.0 · v0.5.0 real landmark buildings & street-detail props (https://tevy.dev/models)
Downloaded as `https://tevy.dev/models/<slug>/v1/lod1.glb` (hero landmarks) and `/lod2.glb` (outer districts,
skyline, street props), normalized with the same pipeline (`copy` → `ktxdecompress` → `dequantize` → textures ≤ 1024 px).
All CC0 1.0 (no attribution required; credited for clarity).

| In-game file | Source slug | LOD | Tris | Native size W×H×D (m) |
|---|---|---|---|---|
| `buildings/tevy_hospital.glb` | `hospital-building` | LOD1 | 16,790 | 54 × 32.3 × 38.5 (rooftop helipad lights) |
| `buildings/tevy_fire_station.glb` | `fire-station` | LOD1 | 6,304 | 30.8 × 18.4 × 32 (16 m hose tower) |
| `buildings/tevy_town_hall.glb` | `town-hall` | LOD1 | 13,678 | 36 × 31.2 × 34 (30 m clock tower, copper dome) |
| `buildings/tevy_korean_apartment_tower.glb` | `korean-apartment-tower` | LOD1 | 24,452 | 42.2 × 63.2 × 17.2 (20 floors) |
| `buildings/tevy_apartment_block.glb` | `apartment-block` | LOD1 | 20,050 | 30.2 × 22.3 × 17.3 |
| `buildings/tevy_korean_villa_block.glb` | `korean-villa-block` | LOD1 | 11,966 | 12.6 × 15.7 × 11.9 |
| `buildings/tevy_mixed_tenant_block.glb` | `mixed-tenant-block` | LOD1 | 9,337 | 12.3 × 25.5 × 11.6 |
| `buildings/tevy_pencil_building.glb` | `pencil-building` | LOD1 | 11,964 | 8.2 × 36.4 × 13.8 |
| `buildings/tevy_corner_shop_block.glb` | `corner-shop-block` | LOD1 | 8,261 | 20 × 14.8 × 20 |
| `buildings/tevy_supermarket_shell.glb` | `supermarket-shell` | LOD1 | 9,360 | 30.5 × 5.2 × 21.9 |
| `buildings/tevy_village_shop.glb` | `village-shop` | LOD1 | 1,668 | 15.1 × 5.6 × 13.9 (community center) |
| `buildings/tevy_storefront_module.glb` | `storefront-module` | LOD1 | 1,128 | 12 × 6 × 2.7 |
| `buildings/tevy_office_tower.glb` | `office-tower` | LOD1 | 18,696 | 46.6 × 70.9 × 28.3 |
| `buildings/tevy_harbour_office.glb` | `harbour-office` | LOD2 | 7,492 | 18.8 × 23.7 × 12.3 |
| `buildings/tevy_fire_engine.glb` | `fire-engine` | LOD2 | 6,628 | 3.2 × 3.7 × 10.5 (parked in fire-station bays) |
| `buildings/tevy_korean_apartment_tower_l2.glb` | `korean-apartment-tower` | LOD2 | 1,928 | outer / skyline MultiMesh |
| `buildings/tevy_apartment_block_l2.glb` | `apartment-block` | LOD2 | 4,614 | outer / skyline MultiMesh |
| `buildings/tevy_korean_villa_block_l2.glb` | `korean-villa-block` | LOD2 | 860 | outer MultiMesh |
| `buildings/tevy_mixed_tenant_block_l2.glb` | `mixed-tenant-block` | LOD2 | 976 | outer / skyline MultiMesh |
| `buildings/tevy_pencil_building_l2.glb` | `pencil-building` | LOD2 | 2,337 | outer / skyline MultiMesh |
| `buildings/tevy_corner_shop_block_l2.glb` | `corner-shop-block` | LOD2 | 3,121 | outer / skyline MultiMesh |
| `buildings/tevy_supermarket_shell_l2.glb` | `supermarket-shell` | LOD2 | 2,796 | outer MultiMesh |
| `buildings/tevy_village_shop_l2.glb` | `village-shop` | LOD2 | 954 | outer MultiMesh |
| `buildings/tevy_storefront_module_l2.glb` | `storefront-module` | LOD2 | 350 | outer MultiMesh |
| `buildings/tevy_office_tower_l2.glb` | `office-tower` | LOD2 | 8,705 | outer MultiMesh |
| `buildings/tevy_school_building_l2.glb` | `school-building` | LOD2 | 568 | 42 × 9.2 × 24 — outer MultiMesh |
| `buildings/tevy_playground_rubber_floor.glb` | `playground-rubber-floor` | LOD1 | 236 | 8.2 × 6.2 × 0.1 (×4 safety tiles) |
| `buildings/tevy_playground_slide_tower.glb` | `playground-slide-tower` | LOD1 | 1,906 | 3.4 × 3.6 × 4.9 |
| `buildings/tevy_playground_swing.glb` | `playground-swing` | LOD1 | 480 | 3.9 × 2.5 × 2.1 |
| `buildings/tevy_playground_seesaw.glb` | `playground-seesaw` | LOD1 | 536 | 3.1 × 1.2 × 0.5 |
| `buildings/tevy_playground_leg_swing.glb` | `playground-leg-swing` | LOD1 | 788 | 1.5 × 1.7 × 0.8 |
| `buildings/tevy_park_bench.glb` | `park-bench` | LOD1 | 1,880 | 1.8 × 0.9 × 0.7 |
| `buildings/tevy_clipped_hedge.glb` | `clipped-hedge` | LOD1 | 622 | 2 × 1.7 × 1.1 |
| `buildings/tevy_concrete_planter.glb` | `concrete-planter` | LOD1 | 2,206 | 2 × 1.2 × 1.0 |

### Mint (mint.gg) — CC0 1.0 · v0.5.0 landmark buildings
Single-mesh PBR GLBs (`https://mint.gg/free-3d-models/download/<slug>.glb`), normalised in-engine to a
real height (h = 8–30 m) with 1024 px textures. All CC0 1.0.

| In-game file | Source slug | Tris | Placed as | Height |
|---|---|---|---|---|
| `buildings/mint_shopping_mall.glb` | `modern-shopping-mall` | 19,466 | Shopping Mall (core) | 15 m |
| `buildings/mint_museum.glb` | `natural-history-museum` | 19,308 | Natural History Museum | 14 m |
| `buildings/mint_library.glb` | `modern-library-building` | 19,494 | Modern Library | 11 m |
| `buildings/mint_hotel.glb` | `hotel-building` | 19,330 | Hotel | 30 m |
| `buildings/mint_school.glb` | `modern-school-building` | 18,934 | Modern School | 12 m |
| `buildings/mint_cinema.glb` | `movie-theater-building` | 19,474 | Movie Theater | 22 m |
| `buildings/mint_convenience_store.glb` | `convenience-store-building` | 19,448 | 아파트 정문 편의점 | 5.2 m |
| `buildings/mint_corner_cafe.glb` | `corner-cafe-building` | 18,598 | 아파트 정문 카페 · downtown cafe | 9 m |
| `buildings/mint_supermarket.glb` | `supermarket-building` | 19,690 | 아파트 후문 마트 · downtown mart | 8 m |
| `buildings/mint_restaurant.glb` | `restaurant-building` | 19,406 | 아파트 후문 레스토랑 · downtown restaurant | 9 m |
| `buildings/mint_small_retail.glb` | `small-retail-shop-building` | 19,936 | 아파트 정문 상가 | 6.2 m |

(Existing `mint_glass_skyscraper`, `mint_modern_office`, `mint_japanese_building` from v0.1 are kept.)

### Korean sign textures — original work (this project)
`assets/textures/signs/*.png` (22 files, 768 px wide, Pretendard Bold, original Korean/English lettering) are
generated by `tools/gen_signs.py` for Hello City — no third-party artwork.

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
- ~~`buildings/kenney_*.glb` — City Kit (Commercial) low-detail buildings & skyscrapers~~ — **REMOVED in v0.5.0** (all 12 boxy filler buildings + colormap textures deleted from the repo and replaced by real CC0 architecture)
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

- **v0.5.0 building GLBs**: downloaded from tevy.dev (`/v1/lod1.glb` or `/v1/lod2.glb`) and mint.gg (single GLB),
  normalized offline with `gltf-transform` (`copy` → `ktxdecompress` → `dequantize` → `resize --width 1024 --height 1024`)
  so Godot 4.3 imports them without meshopt/KTX2 extensions. Metric tevy models are placed at native scale;
  mint unit models are scaled to a target real height per landmark. All tevy buildings keep their self-emissive
  window/lamp materials (day energy 0 → night ×1.15); mint buildings use the procedural facade window quads.


## v0.9.0 additions

### Original procedural assets (made in-repo, no external downloads)
- `assets/audio/siren.wav` — 3.60 s phase-locked police siren wail loop (640 ↔ 1320 Hz, two 1.8 s wails),
  synthesised by `tools/gen_audio.py` (`siren()`), 16-bit mono 22,050 Hz, 158,804 bytes. No samples used.
- `scripts/police_chase.gd` (wanted-star pursuit director, procedural roadblock barrier boxes, original) and the
  AI-chase mode / searchlight / belly beacons / `take_damage` added to `scripts/helicopter.gd` (original).
- ReflectionProbe nodes and the clear-coat StandardMaterial3D properties are engine settings — no assets.

### Third-party
- No new third-party models, textures or audio were downloaded for v0.9.0. The police SUVs / patrol sedans used by
  the chase reuse the existing CC0 tevy.dev GLBs already listed above (`tevy_offroad_4x4.glb`, `tevy_sedan.glb`,
  `police_patrol_tevy.glb`, `helicopter_light.glb`).

## v0.8.0 additions

### Original procedural assets (made in-repo, no external downloads)
- `textures/fx/smoke_puff.png` (128 × 128 RGBA fBm smoke-cloud puff, white RGB, border alpha 0) and
  `textures/fx/fx_glow.png` (128 × 128 RGBA round gaussian glow) — made by `tools/make_fx_textures.py`
  (numpy value-noise fBm + radial falloff), imported with mipmaps. Used by every vehicle / helicopter smoke,
  fire, spark and explosion particle material (`scripts/fx_materials.gd`).
- Five interior signs — `textures/signs/in_hospital.png`, `in_mall.png`, `in_museum.png`, `in_apt.png`,
  `in_model.png` — baked with the OFL Pretendard Black / ExtraBold fonts by `tools/gen_signs.py`.
- `scripts/interior_mapping.gdshader` (original GLES3 interior-mapping facade shader) and the five walk-in
  interiors in `scripts/interiors.gd` (procedural oriented-box geometry, original).
- Interior furniture is built from code (boxes) — no external interior models or textures were downloaded;
  no new third-party licences apply to v0.8.0.

### Modified CC0 asset
- `textures/hdri/sky_day.hdr` (Poly Haven CC0 1.0 — Kloofendal 48d Partly Cloudy, see the v0.7.0 table) is
  **recoloured** by `tools/sky_lighten.py`: only the clear-sky pixels in the upper hemisphere are remapped to a
  bright light sky-blue gradient (user request 6068 — no deep navy zenith); clouds, cloud shading, the sun disc
  and the lower hemisphere are untouched. The modified file is written back as a flat Radiance RGBE `.hdr`.

## v0.7.0 additions

### Poly Haven — CC0 1.0 · real HDRI skies (https://polyhaven.com/hdris)
Radiance `.hdr` (1K equirectangular, 1024 × 512, half-float HDR) downloaded from Poly Haven and imported unmodified
as Godot `CompressedTexture2D` (RGBH → ETC/lossless, `compress/mode=0`):

| In-game file | Poly Haven asset (CC0) | Source URL | Bytes | MD5 |
|---|---|---|---|---|
| `textures/hdri/sky_day.hdr` | Kloofendal 48d Partly Cloudy (Pure Sky) | `https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/kloofendal_48d_partly_cloudy_puresky_1k.hdr` | 1,435,119 | `c69498687e876bf68d2a8b8a62234eb9` |
| `textures/hdri/sky_sunset.hdr` | Qwantani Sunset (Pure Sky) | `https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/qwantani_sunset_puresky_1k.hdr` | 1,061,624 | `fe79b1b213166a70871eaddf7fce8c4e` |
| `textures/hdri/sky_night.hdr` | Kloppenheim 02 (Pure Sky) — moonlit night, stars | `https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/kloppenheim_02_puresky_1k.hdr` | 1,393,622 | `283ef04d37153527e5407df494eaf339` |

The sun / moon pixel position of each panorama was measured offline (`tools/hdr_tool.py`, RGBE decode → brightest
weighted pixel) so the `DirectionalLight3D` pitch/yaw matches the HDRI sun (day: elevation 49.0° · u 0.5985;
sunset: 2.7° → light clamped to 8° · u 0.6018; night: 11.5° · u 0.5993). `tools/hdr_tool.py` is also the tonemap
preview tool used to tune the per-preset `PanoramaSkyMaterial.energy_multiplier` (1.05 / 0.30 / 0.50).

### Ground texture recolour (Poly Haven CC0, modified)
- `textures/grass-albedo.jpg` is the Poly Haven CC0 `leafy_grass` albedo hue-shifted from dry savanna yellow-brown to
  fresh emerald turf by `tools/make_grass_green.py` (mean sRGB 151/131/89 → 72/163/50). Source: `_dl/ph/leafy_grass_diff_1k.jpg`
  (https://polyhaven.com/a/leafy_grass). Normal / roughness maps unchanged.
- `asphalt-normal.jpg`, `pavers-normal.jpg`, `grass-normal.jpg`, `concrete-normal.jpg` are now imported with mipmaps
  (`mipmaps/generate=true`) and sampled with 16× anisotropic filtering (`anisotropic_filtering_level=4`).

### Procedural FX textures — original, made by `tools/make_fx_textures.py` (no external assets)
- `textures/blob_shadow.png` (128 × 128 RGBA radial contact-shadow decal)
- `textures/glass_crack.png` (256 × 256 RGBA spider-web cracked-glass chart for broken vehicle windows)

### Procedural audio — original, synthesized by `tools/gen_audio.py` (Python stdlib, 16-bit PCM WAV)
- `audio/crash.wav` (0.55 s, 24,298 B) · `audio/glass_break.wav` (0.75 s, 33,118 B) · `audio/explosion.wav` (2.20 s, 97,064 B)
- No external audio samples were used; all 12 clips are generated from scratch.

### Removed in v0.7.0
- Legacy small `textures/signs/mall.png` ("HELLO MALL · SHOPPING MALL") sign texture and its `_build_signs()` placement —
  it duplicated / overlapped the wide HELLO MALL logo of `_build_hello_mall()` (real-device screenshot 6061).
  `tools/gen_signs.py` no longer generates it. HELLO MALL building, 4 posters, logo and Pretendard Black typography are kept.

## v0.6.0 additions

### tevy.dev — CC0 1.0 · new door-equipped LOD2 vehicles (https://tevy.dev/models)
Downloaded as `https://tevy.dev/models/<slug>/v1/lod2.glb` (all retain real `door_*` pivots in LOD2),
normalized with gltf-transform (`copy` → `ktxdecompress` → `dequantize` → texture resize 1024 px).

| In-game file | Source slug | Size (processed) |
|---|---|---|
| `vehicles/tevy_fire_engine.glb` | `fire-engine` | 495 KB |
| `vehicles/tevy_minivan.glb` | `family-minivan` | 439 KB |
| `vehicles/tevy_supercar.glb` | `supercar` | 196 KB |
| `vehicles/tevy_classic_coupe.glb` | `classic-coupe` | 191 KB |
| `vehicles/tevy_offroad_4x4.glb` | `offroad-4x4` | 440 KB |
| `vehicles/tevy_kei_van.glb` | `kei-van` | 174 KB |
| `vehicles/tevy_tow_truck.glb` | `tow-truck` | 499 KB |
| `vehicles/tevy_garbage_truck.glb` | `garbage-truck` | 490 KB |
| `vehicles/tevy_rally_car.glb` | `rally-car` | 216 KB |
| `vehicles/tevy_motorhome.glb` | `motorhome` | 346 KB |
| `vehicles/tevy_semi_truck.glb` | `semi-truck` | 535 KB |

### tevy.dev — CC0 1.0 · street props & greenery (https://tevy.dev/models)
`buildings/tevy_fire_hydrant.glb` (fire-hydrant) · `buildings/tevy_mailbox.glb` (mailbox LOD2) ·
`buildings/tevy_walk_signal.glb` (walk-signal) · `buildings/tevy_blue_hydrangea.glb` (blue-hydrangea) ·
`buildings/tevy_lavender_clump.glb` (lavender-clump) · `buildings/tevy_hazel_shrub.glb` (hazel-shrub) ·
`buildings/tevy_red_rose_bush.glb` (red-rose-bush LOD2).

### Poly Haven — CC0 1.0 ground textures (https://polyhaven.com/textures)
1K JPG albedo / normal / roughness: `asphalt-albedo/normal/rough.jpg` (asphalt_02),
`grass-albedo/normal/rough.jpg` (leafy_grass), `pavers-albedo/normal/rough.jpg` (patterned_paving_02).

### Fonts — SIL Open Font License 1.1
Pretendard (© Kil Hyung-jin) — `assets/fonts/Pretendard-Black.otf` (900) and `Pretendard-ExtraBold.otf` (800)
added for sign / banner textures; HUD keeps Pretendard Bold/Medium. See `assets/fonts/LICENSE-Pretendard.txt`.

### Removed in v0.6.0
15 door-less vehicles deleted (Mint `police_bw`, `police_suv`, `police_futuristic`; zuujis `sports_bluehour`,
`sports_broadside`, `sports_longnote`, `sports_quickstep`, `sports_skipjack`, `sports_windshift`;
`tevy_hatchback`, `tevy_suv`, `tevy_pickup`, `tevy_van`, `tevy_bus`, `tevy_taxi_yellow`) and the static
`buildings/tevy_fire_engine.glb` prop (replaced by two drivable fire engines). No new external audio —
`door_open.wav` / `door_close.wav` are synthesized by `tools/gen_audio.py` (Python stdlib).
