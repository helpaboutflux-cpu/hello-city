# Hello City — v1.0.1

**Tomorrow Games (`투모로우 게임즈`)** · Godot 4.3 native Android open-world city sandbox
(`com.tomorrowgames.hellocity`).

Hello City is the Godot 4 successor to the web prototype *Vice Open World*: a clean, grounded
**modern city in daylight, sunset and night** — no neon, no cyberpunk.

## Download

- **APK (arm64, signed):** GitHub Actions artifact & Release `v1.0.1` → `HelloCity-v1.0.1.apk` (versionCode 12)
  (see the latest [Actions run](../../actions) or [Releases](../../releases)).

## What's new in v1.0.1 — Vulkan Bloom 폭발 수정 · 해변 바다/모래 · 센트럴 파크 카페 · 경찰차 먼저 출동 → 하차 · 창문 판자 제거

> 실기기 피드백: **"이런 건물이 여러개 있어"(5656/5638 공중 부양 창문 판자) · "그리고 해변가의 바다와 모래를 좀 개선해줘" · "센트럴 파크에는 나무나 벤치, 가로등, 카페도 배치해줘" · "수배가 되자마자 경찰이 바로 나타나는게 아니라 경찰차가 먼저 오고 거기서 경찰이 내리는거야"** + `5638` 영상 버그 3건 + `5639` **P0 Vulkan Glow/Bloom 청백색 화면 폭발**(구급차 `s05`, 헬기 `s42`) + 박물관 간판 겹침(`s20`).
> v1.0.0 기능(29종 PNG 아이콘 HUD, 스티어링 휠·페달·속도계, 설정, 스마트폰)과 v0.9.0/v0.8.0/v0.7.0 그래픽·시스템은 **그대로 보존**했습니다.

### 1) [P0] Mobile Vulkan Glow/Bloom 폭발 차단 (`environment_controller.gd`, 신규 `emissive_guard.gd`, `car_materials.gd`, `vehicle.gd`, `helicopter.gd`, `world_builder.gd`, `interiors.gd`, `traffic_light.gd`, `rig_character.gd`, `main.gd`)
- **원인**: tevy GLB의 `KHR_materials_emissive_strength`(구급차 `blue` 3·`beacon` 2·`lamp` 3, 경찰 `bar_blue` **8**·`bar_white` 4·`light_front_body` 6, 헬기 `strobe_white`/`beacon_red`/`nav_*` **4**, `tevy_village_shop` `canopy_light` **20**, 병원 `lamp_green` 6, 경찰서 `lamp_blue` 6, `tevy_walk_signal` 4, 세단 `light_rear` 12) + 3.2~3.4로 잡혀 있던 경찰 경광등·헬기 비콘. Godot의 넓은 glow mip(레벨 3+5, additive, luminance cap 12)이 그 HDR 픽셀을 화면 70% 크기의 시안/흰 원형 구름으로 번지게 했다.
- **Environment 안전 상한** (프리셋·`_apply_state()`에서 강제 클램프): `glow_hdr_threshold` **1.85/1.75/1.65** (≥1.6), `glow_hdr_luminance_cap` **2.2** (≤2.5), `glow_hdr_scale` 1.0, `glow_intensity` 0.22/0.26/0.30 (≤0.35), `glow_bloom` 0/0/0.02 (≤0.04), **glow 레벨 4~7 끔**(레벨 2=0.55, 레벨 3=0.35만).
- **발광 전수 상한 1.6** (`EmissiveGuard.EMISSION_CAP`): GLB의 emissive strength 20 → 1.6, 경찰 경광등 3.2→**1.6**, 헬기 비콘 3.4→**1.5**, 전조등 2.6→**1.6**(트래픽 1.5), 후미등 1.0, 브레이크 1.5, 구급차/소방차 `blue`/`beacon`은 **0.30(낮)→1.30(밤)** 비콘으로 직접 구동, 가로등 3.3→1.6, 건물 창문 2.3→1.45, 실내등 2.4→1.55, 신호등 3.4→1.6, 예광탄 3.0→1.5, 총구 화염 4.0→1.5, 폭발 플래시 11→4.0, 헬기 수색등 7.5→3.0. 월드 `build()` 끝(`_clamp_all_emissive`)에서 `MeshInstance3D`+`MultiMeshInstance3D` 전체를 스캔해 클램프하고, 차량·헬기·NPC 무기 리그도 각자 생성 직후 `EmissiveGuard`로 클램프.
- **T84**가 낮/노을/밤 전수 스캔으로 **최대 발광 1.60**·glow 상한·넓은 mip 꺼짐을 검증합니다.

### 2) 공중 부양 `interior_mapping` 판자 — 최종 패널 **0개** (`scripts/interiors.gd`)
- 96개였던 파사드 후보를 실제 모델 정점의 높이 슬라이스 외곽(`WorldBuilder._window_profile`)으로 재검증: 각 후보 면의 높이 밴드에서 표면 편차 `var`가 0.25 m 이하이고 폭이 충분하며 0.06 m 간격으로 정확히 밀착할 때만 유지.
- 시네마·호텔(차양/아르데코 외곽), 유리 타워(테이퍼), 아파트 타워(발코니), 외곽 빌딩 전부 편차 2 m 이상 → **386개 후보 전부 탈락, `InteriorMappingWindows` MultiMesh 제거**(하늘에 뜬 흰 스티커 0건). 셰이더의 낮 톤도 차분하게(벽 0.46~0.50, 실내 0.26~0.44, 야간 1.05 이하) 낮춰 두어 재활성화 시에도 번쩍이지 않습니다.

### 3) 박물관 실내 간판 (`interiors.gd::_build_museum`)
- `HELLO 뮤지엄 전시홀` 간판을 뒷벽 상단 오른쪽(로컬 x 5.15, y 4.46, 3.4×0.68 m)으로 올려, 입구에서 보이는 공룡 실루엣(뒷벽 투영 폭 ±1.2 m)과 겹치지 않게 정돈(액자 상단 3.975 m 위, 천장 5.2 m 아래).

### 4) 해변 — `water.gdshader` 바다 · `sand.gdshader` 모래 · 소품 (`world_builder.gd`)
- **바다**: 1900×640 m `PlaneMesh`(40×14 분할) 1장에 `water.gdshader` — 정현 스웰 버텍스 파동, 해석적 리플 노멀(PBR 태양 스페큘러), 해안→먼바다 **터콰이즈↔틸↔딥 네이비** 그라데이션, 밀려오는 흰 **파도 거품**(shore foam) 2중 밴드 + 원거리 거품, 프레넬 하늘 반사(텍스처·루프 없는 Mobile Vulkan 호환).
- **모래**: `sand.gdshader` — 해안선 근처 **젖은 모래**(어둡고 광택, roughness 0.20) ↔ 마른 따뜻한 모래(roughness 0.90) 그라데이션 + 밀물/썰물 경계(swash) + 그레인/능선 노멀.
- **소품**(모래사장 z 322~354, |x|≤396, 부두 통로 |x|≤10 제외 — 침범 **0건**): 파라솔 **50** + 썬베드 **100**(머지 1 메시 7서피스), 야자수 **25**(MultiMesh), 해변 안내판(한글 Label3D `해변 안내 · BEACH GUIDE`).

### 5) 센트럴 파크 — 나무·벤치·가로등·**PARK CAFE** (`world_builder.gd::_build_park_details`)
- **나무**: 플라타너스 추가 **50그루**(`tevy_plane_tree_lod2`, 기존 바람 셰이더 MultiMesh) + 히어로 4그루(`tevy_plane_tree` LOD1) — 공원 나무 총 62그루(기존 12 + 50).
- **벤치 48개**(기존 광장 8 + 산책로 40), **공원 가로등 33기**(같은 curved lamp 모델, `_add_lamp_anchor`로 밤 점등 풀에 연결).
- **PARK CAFE**: 11×7×3.4 m 키오스크(크림 벽·목재 데크·차양·전면 유리·지붕 간판), 간판 텍스처 `assets/textures/signs/park_cafe.png`(768×154, `PARK CAFE` + `파크 카페 · 커피 & 베이커리`), 테라스 테이블 4·의자 8(`cafe_chair.glb`)·파라솔 2·따뜻한 조명 3기(밤 1.6). 산책로·광장·수직 보행로와 겹치지 않음.

### 6) 경찰차 먼저 출동 → 정차 → 문 열림 → 경찰 하차 (`scripts/police_chase.gd`)
- 수배가 오를 때 도보 경찰을 플레이어 옆에 즉시 스폰하던 동작을 **제거**(즉시 스폰 0명).
- 경찰차가 먼 도로(46~84 m)에서 경광등·사이렌으로 달려와 `stop_dist(14~19 m) + v²/2a` 지점에서 제동 → **14~19 m에 정차** → `open_driver_door(0.42 s)` + `door_open.wav` → 운전석·조수석에서 **1~2명** 하차(예약 인원 계산으로 총 목표 인원 준수) → 추격/조준. 차량별 상태 `enroute → stopping → dismount → deployed`. 로드블록·★5 헬기 유지.

### 7) 영상 버그 정리
- **헤드라이트 원뿔**: `night_factor > 0.6`(밤 전용)에서만 표시, 셰이더 강도 0.62→**0.22**(최대 알파 ~0.13) — 노을에서 차 앞·경찰서 앞 주차 차량의 뿌연 흰 원뿔(`5638 s05`의 하얀 덩어리 = 주차된 경찰차들의 헤드라이트 원뿔) 제거.
- **스피드 라인**: 화면 중심에서 가장자리까지 거리의 **66~88% 지점에서 시작**해 가장자리로 뻗도록(`EDGE_INNER_MIN 0.66`) — 고속 낙하 시 캐릭터 몸을 관통하던 흰 막대(`5638 s55`) 제거.

### Self-test (v1.0.1)
- Headless `--touch-ui --selftest`: **85 checks** T1–T85 — 신규 **T81** interior_mapping 0패널(386 후보 탈락)·낮 톤·박물관 간판, **T82** 물/모래 셰이더·해변 소품·침범 0, **T83** 공원 나무 50+4·벤치 48·가로등 33·PARK CAFE, **T84** glow 상한·발광 1.60 전수 상한(낮/노을/밤)·밤 전용 원뿔·외곽 스피드라인, **T85** 경찰차 정차(19m)·문 열림·하차 3명(즉시 0명). 기존 T1–T80 유지(발광 상한에 맞춰 T34/T37/T39/T67/T71/T74/T24/T42의 기준값만 조정).
- **로컬 검증**: `--upto63` 63/63 PASS, `--only-new` 22/22 PASS (T64–T85). Render budget `mesh_instances=3048`, `triangles=2,786,088`, `multimesh_triangles=1,802,254`, **total 4,588,342** (한도 5.2M / 3200 / 1.9M).
- **CI build (run `52532364505`, commit `eb5764e`, success)**: headless `--import` → **85/85 PASS** (T1–T85) → signed release export → APK verify (`apksigner verify` + `aapt dump badging` + new shader/guard/sign asserts) → Release. Release asset **`HelloCity-v1.0.1.apk` — 166,717,916 B (159.0 MiB)**, SHA-256 `55e096f6b72aa67029bee7d6356c38f14660758dec9de9d3b0578a2def42b85c` (matches `SHA256SUMS-v1.0.1.txt` and `/workspace/downloads/HelloCity-v1.0.1.apk`). Published 2026-12-29 22:43 KST (`v1.0.1`). (간선 run `52531125546`에서 T79 버전 문자열·검증 스크립트 assert를 고침 → `52532364505` 성공; 구 워크플로 run `52528512671`·초기 실패 run `52528887154`은 취소/실패 기록만 남김.)
- **Velo Store**: `cream-ai-hub-android` `gh-pages` `velo-store/apps.json` (`0147bd2`) · `velo-store/data/apps.json` (`b42cded`) → hello-city `1.0.1 / versionCode 12 / 166717916 B / sha256 55e096f6…`. raw.githubusercontent 라이브 확인 완료.
- **헤드리스 검증 한계 (정직)**: 실기기 Vulkan에서의 bloom 잔존 여부(구급차·헬기 접근 시), 물결·거품·모래 그라데이션의 시각 품질, 카페·해변 소품 배치 감각, 경찰차 정차 거리·하차 타이밍 체감, 실기기 60fps는 헤드리스 dummy 렌더러로 측정할 수 없습니다.


## What's new in v1.0.0 — 아이콘 기반 모던 HUD · 운전 핸들/페달 · 설정 화면 · 스마트폰 UI 대개편

> User request: **"인터페이스를 다듬자 버튼보다는 아이콘으로 운전할땐 조이스틱이 아니라 핸들, 오른쪽에 가속과 후진페달, 설정, 폰 화면 등"**
> v0.9.0의 그래픽·기능(Forward Mobile/Vulkan, 골든아워 조명, 클리어코트, ReflectionProbe 3개, 실내 5곳, 시민 51명, SAT OBB 충돌/전복/폭발, ★1~5 경찰 추격전+헬기)은 **그대로 보존**했습니다.

### 1) 고해상도 PNG 아이콘 29종 (`tools/make_ui_icons.py` → `assets/icons/ui_*.png`)
- Pillow로 1024 px 슈퍼샘플링 후 256×256 RGBA(LANCZOS)로 내려 쓴 **흰색 알파 아이콘 29종**, 전부 밉맵 가져오기(`mipmaps/generate=true`) — 이모지 0건.
- 도보 `jump · sprint · crosshair · enter_door · car_enter` / 운전 `steering_wheel · pedal_gas · pedal_brake · car_exit · horn · headlight` / 공통 `sun · sunset · moon · settings · phone · pause · sound_on · sound_off · close · back · home · joystick` / 스마트폰 앱 `app_time · app_map · app_garage · app_camera · app_shield · app_settings`.

### 2) 운전 모드 HUD 자동 전환 (`scripts/hud.gd`, `touch_steering_wheel.gd`, `touch_pedal.gd`, `speedometer.gd`)
- 차량에 탑승(`player.driving != null`)하면 도보용 조이스틱·점프·달리기·공격·탑승 버튼을 자동으로 숨기고 전용 운전 컨트롤을 표시합니다(헬기 비행 모드는 기존 조이스틱 + 상승/하강/엔진고장 버튼 그대로 호환).
- **왼쪽 하단 — 회전 스티어링 휠(248 px)**: `_input()`에서 멀티터치 `InputEventScreenTouch`/`ScreenDrag` 직접 수신. 좌우 드래그로 `steer_value` −1.0(좌)…+1.0(우), 휠 시각은 **±120°**까지 부드럽게 회전하며 손을 떼면 스프링 감쇠로 0° 복귀. 조향 부호는 기존 `vehicle.gd`(+steer = 좌회전)와 일치.
- **오른쪽 하단 — 가속·브레이크/후진 페달**: 세로로 긴 **가속 페달(94×228)**, 그 왼쪽의 넓은 **브레이크/후진 페달(106×152)**. 누르면 안쪽으로 들어가며 강조색으로 물드는 촉감 피드백 + 페달별 독립 손가락 인덱스로 핸들과 동시 조작(멀티터치) 지원. **하차 아이콘 버튼**(72 px)은 가속 페달 위, **경적 아이콘 버튼**(64 px)은 브레이크 페달 위에 겹침 없이 배치.
- **하단 중앙 속도계(240×144)**: 반원 아크 게이지 + 디지털 `km/h` + 기어 칩(`P`/`D`/`R`). 휠(끝 x=268)·페달(시작 x=1048)과 겹치지 않는 중앙 빈 공간에 위치.

### 3) 도보 HUD 아이콘화 (`scripts/touch_button.gd`, `scripts/hud.gd`)
- 텍스트 알약 버튼을 PNG 아이콘 원형 버튼으로 교체: 공격/조준=`crosshair`(짧게 탭=즉시 발사, 0.22초 이상 누름=조준 후 떼면 발사 동작 **100% 보존**), 점프=`jump`, 달리기=`sprint`(토글 강조), 상황 버튼=`car_enter`/`car_exit`/`enter_door` + 2~4자 캡션(탑승·하차·들어가기·옥상·1층·복구).
- 상단 우측: **날씨 아이콘 3개(낮/노을/밤)** · **설정(톱니)** · **스마트폰** · **일시정지** 아이콘 버튼. 미니맵(y 72~260)과 겹치지 않게 y 14~58 한 줄에 배치하고, 기존 다크 글래스 알약 스타일(`StyleBoxFlat` 어두운 배경 + 흰 아이콘)을 유지.

### 4) 설정 화면 (`scripts/settings_ui.gd`, 신규)
- 상단 톱니 아이콘 또는 스마트폰 설정 앱에서 부드럽게 열리는 **모던 다크 글래스 패널**(620×612, 페이드+스케일 트윈, 뒤 배경 딤). 열려 있는 동안 월드 일시정지(셀프테스트 제외).
- **운전 조작 방식**: `핸들 + 페달`(기본) ↔ `조이스틱` 즉시 전환(운전 중에도 바로 적용 — 조이스틱 방식에서는 왼쪽 조이스틱 + 오른쪽 페달).
- **사운드**: ON/OFF 아이콘 토글(`sound_on`/`sound_off`) + **마스터 음량 슬라이더**(`sound_manager.set_master_volume`, Master 버스 dB).
- **시간대**: 낮/노을/밤 아이콘 버튼 · **카메라 감도** 슬라이더(0.4×~2.0×, `player.look_sensitivity`가 터치 시점 드래그·마우스 시점에 반영) · **수배 해제** 실드 버튼 · **버전 표시** `Hello City v1.0.0 · Tomorrow Games · Vulkan` · **계속하기**/닫기(X).
- 모든 버튼은 `PhoneButton`(raw `InputEventScreenTouch`), 슬라이더는 `touch_slider.gd`(raw 터치 드래그)라 실기기에서 에뮬레이션 마우스 없이 동작.

### 5) 인게임 스마트폰 대개편 (`scripts/phone_ui.gd`, `phone_button.gd`, `phone_status_draw.gd`)
- **다크 베젤 + 둥근 모서리(반경 50/41) + 다이나믹 아일랜드 노치 + 상태바**(게임 시각, 신호 바 4칸, 배터리 아이콘·잔량) + 하단 홈 인디케이터 바.
- **홈 화면 3×2 PNG 앱 아이콘 그리드**(6앱): 날씨(시간/날씨) · 이동(빠른 이동 10곳) · 차고(차량 소환) · 카메라 · 수배(원탭 수배 해제, 신규) · 설정. 내부 페이지도 다크 카드/아이콘 칩으로 정리.
- 스마트폰 `설정` 앱의 **게임 설정 열기** → 폰을 닫고 HUD 설정 패널로 연결. 기존 5개 앱 ID/버튼 이름은 그대로 유지해 T35가 계속 검증합니다.

### Self-test (v1.0.0)
- Headless: **80 checks** T1–T80 — 신규 **T76** 아이콘 29종 PNG 로드·256px·투명 배경·밉맵·UI 슬롯 사용·이모지 0건, **T77** 탑승 시 도보 UI 숨김 → 스티어링 휠·페달·하차·경적·속도계 표시/비겹침/복귀/헬기 호환, **T78** 멀티터치(휠 좌 드래그 + 가속 페달 동시) → 실제 차량 가속·좌회전·휠 ±120° 클램프·손 뗌 센터 복귀·브레이크 감속→후진(기어 R), **T79** 설정 열기/닫기·핸들↔조이스틱(운전 중 전환)·사운드/음량(0.35 → −9.1 dB)·감도(1.60×, 시점 Δyaw −0.416 rad)·시간대·수배 해제, **T80** 스마트폰 노치/상태바/6앱 그리드/앱 전환/수배 해제/설정 연결/닫기. 기존 T1–T75 전부 유지.
- **CI build (run `52519207415`, commit `64a7b61`, success)**: headless `--import` → **80/80 PASS** → signed release export. Release asset `HelloCity-v1.0.0.apk` **166,668,237 B (158.95 MiB)**, SHA-256 `8beb5b3eeabd2669aec138d90cb5d699e43878df8aff15f1b6dcc6bdc8c79b4d`, versionName `1.0.0` · versionCode `11` · arm64-v8a · 1,454 zip entries · 29 `ui_*.png` ctex packed. Render budget unchanged from v0.9.0: `mesh_instances=3055`, `triangles=2,695,996`, `multimesh_triangles=1,528,570`, **total 4,224,566** (limit 5.2 M / 3200 / 1.9 M).
- **Not measurable headless**: Galaxy S26 실기기 터치 감각(핸들 회전·페달 눌림 촉감), 핸들/페달/속도계의 실제 화면 크기·여백, 폰 베젤·노치 시인성, 실기기 60fps는 실기기 확인이 필요합니다.

## What was new in v0.9.0 — Forward Mobile (Vulkan) · 골든아워 조명 · 클리어코트·반사 프로브 · 수배 별 단계별 경찰 추격전

> User request: **"🚨 Hello City v0.9.0 Vulkan·골든아워·경찰추격전"** — ① `Godot Mobile (Vulkan)` 렌더러 시험 전환 ② 골든아워 조명(레퍼런스 6071)·차체 클리어코트 광택·`ReflectionProbe`·차분한 원거리 공기감 ③ *"수배가 되면 경찰차나 경찰이나 막 엄청많이 따라와될거같아"* — 수배 ★1–2 / ★3–4 / ★5 단계별 대규모 경찰 추격전.

### 1) Forward Mobile (Vulkan) renderer (`project.godot`)
- `rendering/renderer/rendering_method = "mobile"` and `rendering_method.mobile = "mobile"`, feature tag **`"Mobile"`** (was `gl_compatibility` / `"GL Compatibility"`). The Android arm64 export uses the Godot 4.3 mobile renderer (Vulkan) — same export template, same CI steps.
- All custom shaders (`interior_mapping.gdshader` — 96-panel facade MultiMesh, `tree_wind.gdshader`, `sky_shader.gdshader` fallback), the HDRI `PanoramaSkyMaterial` sky and every `StandardMaterial3D` FX material parse/load cleanly with the mobile renderer selected. Headless `--import`, the 75-check self-test and the signed export succeed (CI run **52505057775**, 75/75 PASS).
- **Honest limit**: headless Godot only parses shader source; real Vulkan GPU driver compilation, first boot and 60 fps on the Galaxy S26 are **not** measurable in CI and still need a device check.

### 2) Golden-hour lighting + clear-coat + ReflectionProbes (reference 6071)
- **Low warm sun vs cool sky fill** (`scripts/environment_controller.gd`, day preset): sun pitch −49° → **−24°**, azimuth 150°, sun colour `(1.00, 0.84, 0.62)` (warm ivory-gold), energy 1.15 → **1.42**. New shadowless cool fill `DirectionalLight3D` `"SkyFill"` from the opposite side: colour `(0.46, 0.64, 1.00)`, energy **0.34** (~4.2 : 1 key/fill) → warm sunlit faces, cool blue shaded faces. Sunset gets a faint violet fill (0.14), night 0.
- **Day sky kept**: the v0.8.0 light sky-blue HDRI (`sky_day.hdr`, `dark_navy 0 %`) and `sky_energy 1.05` / `exposure 0.80` are untouched (T53 still enforces `dark_navy < 2 %`). Ambient energy 0.78 → 0.64 so the warm key reads.
- **Softer distance air · calmer asphalt**: day fog colour `(0.80, 0.86, 0.94)`, density 0.32 → **0.24**, begin 120 → **95 m**, end 780 → **860 m**; asphalt albedo `(0.72, 0.73, 0.76)` → **`(0.66, 0.672, 0.69)`** (HSV saturation ≈ 4.3 %, neutral cool grey).
- **Clear-coat car paint** (`scripts/car_materials.gd`): every `paint` / `paint_body` surface now has `clearcoat_enabled = true`, `clearcoat = 0.92`, `clearcoat_roughness = 0.08` over roughness 0.28–0.38 and metallic 0.42 (gloss trim 0.60 / textured bodies 0.55). **155–164 paint surfaces** (full CI run: **164 / 164**) pass in T73.
- **3 ReflectionProbes** (`world_builder.gd` → `ReflectionProbes`): downtown fountain plaza `(0, 10, −26)` 92×40×78 m · HELLO MALL front `(−70, 10, −22)` 86×38×72 m · beach road `(0, 9, 296)` 260×34×104 m. `box_projection = true`, `update_mode = UPDATE_ONCE`, shadows OFF, `intensity 1.0`, `max_distance 120 m` — rendered once at load, no per-frame cost. Clear-coat bodies, glass and glossy trim reflect nearby buildings + the golden-hour sky inside each box; the HDRI sky stays the fallback outside.

### 3) Wanted-star police pursuit — GTA style (`scripts/police_chase.gd`, new)
| Wanted | Patrol cars / SUV | Foot officers | Roadblock | Helicopter |
|---|---|---|---|---|
| ★1 | 1 patrol | 2 | — | — |
| ★2 | 2 patrol | 3 | — | — |
| ★3 | 4 (patrol + SUV mix) | 4 | 1 | — |
| ★4 | 6 (patrol + SUV mix) | 6 | 2 | — |
| ★5 | 8 (patrol + SUV mix) | 6 | 2 | 1 police helicopter |

- **Chase cars** are ordinary `Vehicle` instances driven by a small `ChaseDriver` (throttle + steer AI, 1.1 s stuck-reverse recovery, max ~22.5 m/s). They use the existing SAT OBB vehicle collisions, knock-back, rollover, glass shatter, smoke → fire → fuse → explosion pipeline and hitting people adds wanted; destroyed chase cars count as wrecks and are replaced while still wanted. ★3+ mixes in white police SUVs (`tevy_offroad_4x4.glb`) and patrol sedans (`tevy_sedan.glb`) — all with the pulsing red/blue roof light bar.
- **Siren**: new procedural 3.6 s siren wail loop (`assets/audio/siren.wav`, 640 ↔ 1320 Hz, phase-locked, `tools/gen_audio.py`) — plays only while wanted > 0 and scales −28 → −7 dB with the nearest unit's distance (sound manager 13 WAVs / 4 loops; T38).
- **Roadblocks (★3+)**: placed on the nearest real road ~58–142 m ahead of the player's travel direction — **3 parked patrol cars** side by side across the carriageway (solid SAT OBB obstacle for the player's car) + **10 striped yellow/black barricade slats**. Removed when passed (> 210 m) or when below ★3. The second roadblock keeps ≥ 26 m from the first.
- **★5 helicopter** (`helicopter.gd` → `enable_ai_chase()`): orbits 30 m around the player at +40 m altitude, blue-white searchlight tracking the player, alternating red/blue belly beacons, on the police collision layer (4) so the player's aiming ray hits it — 3 bullets (34 dmg each) → engine fail → crash explosion (a replacement can be dispatched while still ★5). `take_damage()`, `ai_hp`, `ai_chase` added without touching the two parked helicopters.
- **Stand-down & cleanup**: wanted 0 → drivers pull over (`handbrake`), officers go back to PATROL, roadblocks are removed at 2 s, the helicopter flies away and is freed at 4 s, any unit farther than 70 m is freed on the next tick and the remaining cars after a 10 s grace. Hard caps (8 chase cars, 6 roadblock cars, 6 officers, 1 heli) and far-straggler reaping (260 m cars / 110 m officers / 210 m roadblocks) keep the frame budget at the baseline. Player death or `clear_wanted()` wipes every spawned unit at once (T75: baseline vehicles/officers unchanged — 36 → 36 and 4 → 4 in the full CI run).
- The director is paused during the selftest except T74/T75 (`chase.test_active = true`) so the T1–T70 checks stay deterministic.

### Self-test (v0.9.0)
- Headless: **75 checks** T1–T75 — new **T71** Forward Mobile renderer + shader parse, **T72** golden-hour warm sun / cool fill / soft fog / calm asphalt with the day sky untouched, **T73** 155/155 clear-coat paints + 3 ReflectionProbes, **T74** ★2 → ★4 → ★5 escalation (cars, SUV, officers, roadblock ahead on road, helicopter airborne with searchlight on the police layer), **T75** siren, helicopter shoot-down (damage → ENGINE_FAIL → crash), chase-car damage → explosion reuse, wanted-0 stand-down + far cleanup + baseline restored. T38 now checks 13 WAVs / 4 loops including siren.
- Render budget: unchanged baseline (ReflectionProbes add no MeshInstances; chase units exist only while wanted > 0).
- **Not measurable headless**: Galaxy S26 Vulkan first boot, real-GPU shader compile, 60 fps with a ★5 chase, actual clear-coat / reflection-probe visuals, siren volume.

## What was new in v0.8.0 — 실내 진입 · 투명 창문 · 인테리어 매핑 · 맑은 하늘색 · 6068 수정 · 부드러운 연기 · 51 시민

> User request: **"🏢 실내 진입 · 투명 창문 · 인테리어 매핑(병원·쇼핑몰·박물관·아파트)"** + real-device Galaxy S26 feedback 6068:
> *"하늘에 진한 남색은 빼줘 그냥 하늘색으로만"*, *"화면 중앙을 가로막은 검은/노란 거대 구조물 + 차량/카메라 끼임 버그"*, *"연기가 사각형이네"*, *"Npc를 좀 곳곳에 배치해줘"*.

### 1) Enterable interiors with transparent glass fronts (5 spaces, 15 merged MeshInstances)
| Key | Space | Highlights |
|---|---|---|
| `hospital` | 병원 응급의료센터 로비 (앞 유리 별관 22 × 8 × 3.6 m) | 접수 카운터 · 대기 의자 8 · 안내 데스크 · 붉은 십자가 · 응급실 문 · 자동문 · 쿨 화이트 천장등 |
| `mall` | HELLO MALL 아트리움 (26 × 8.5 × 7.4 m, 2층) | 메자닌 갤러리 · 에스컬레이터 2기 · 푸드코트 테이블 4 · 카페 카운터/메뉴판 · 의류 매대 2 + 마네킹 · 안내 키오스크 · 유리 난간 · 따뜻한 천장등 |
| `museum` | HELLO 뮤지엄 전시홀 (20 × 8 × 5.2 m) | 중앙 공룡 골격/조각 전시대 · 로프 차단봉 · 현대미술 사이드 전시 2 · 벽면 액자 8 + 설명 패널 · 스포트라이트 트랙 · 벤치 · 안내 데스크 |
| `apt_lobby` | 101동 로비 (12 × 4.8 × 3.4 m) | 엘리베이터 2기(층 표시등·호출 버튼) · 우편함 9 · 인터폰 · 입주민 안내판 · 벤치 · 화분 |
| `model_house` | 101동 모델하우스 84㎡ (16 × 11 × 3.8 m) | 현관 → 거실(소파·TV·러그·커피 테이블·식탁 4) → 주방 아일랜드+스툴 → 침실(침대·협탁·옷장·화장대) → **큰 통유리 베란다**로 Hello City 전경·HDRI 하늘 조망 |

- **Transparent glass**: `TRANSPARENCY_ALPHA` (α 0.20), cull disabled, roughness 0.06, soft warm night emission 0.42 — you can see the city from inside and the lit lobby from outside. 439 m² of glass in total (T66).
- **Walk-in UX**: walk straight through the open automatic door (real collider gap) **or** press E / the touch button (`들어가기 · E` / `나가기 · E`). Floor slab (step 0.14 m), walls with door gap, ceiling slab and big furniture are real colliders on world layer 1 → the player and the SpringArm3D camera both collide (no wall/ceiling clipping). Indoors the camera arm shortens 5.2 → 2.45 m (`player.set_indoor`). 12 interior OmniLights, `실내 · <name>` toast, mini-map & big-map interior door icons (5), Enterable buildings' `OccluderInstance3D` pulled 2 m back from their front face (HELLO MALL keeps its single `mall` occluder; T56).
- **Performance**: each space = 3 merged meshes (shell / furnish / glass) → 15 MeshInstances, 9.6k interior tris; furniture culled at **60 m** (`visibility_range_end`), glass 220 m, shell 240 m (T64/T69). Four new CC0-style announcements signs (Pretendard): `in_hospital`, `in_mall`, `in_museum`, `in_apt`, `in_model`.

### 2) Interior-mapping facade windows (`scripts/interior_mapping.gdshader`, GLES3, unshaded, arithmetic only)
- ONE `MultiMeshInstance3D` draws **96 facade quads**: 4 apartment towers × front+back (8), 84 tall outer-district buildings (h ≥ 13 m, face looking toward downtown), hotel / cinema / glass skyscraper front+back (4). `INSTANCE_CUSTOM` = (seed, lit_ratio, cols, rows).
- Per window cell a tiny room box is ray-marched from the camera through the glass (back wall + side wall + floor/ceiling + ceiling lamp), with desk/shelf silhouette, picture frame and curtain edges; four room palettes. Day = daylight-dimmed room behind glass; night (`night_factor` uniform driven by `apply_night_factor`) ≈ 50 % warm lit rooms + deep-blue dark ones (T67).
- No textures, no loops, no derivatives — single unshaded pass for `gl_compatibility`. Headless Godot 4.3 parses the shader without any `SHADER ERROR`; driver-level GLES3 compilation on the phone is NOT measured in CI.

### 3) Real-device 6068 fixes
- **No deep navy day sky** — `tools/sky_lighten.py` recolours ONLY the clear-sky pixels of `sky_day.hdr` to a bright sky-blue gradient (zenith → horizon linear 0.20/0.52/1.36 → 0.66/0.84/1.30; clouds, their shading and the sun disc untouched). Raw dark-navy pixel fraction in the upper half 16.8 % → **0.0 %** (T53 `dark_navy=0.00%`, day mean sRGB ≈ (184,211,233)), day ambient energy 0.85 → 0.78.
- **Giant yellow/black sheet & car trap on the expressway ramp** — the hazard band interpolation at low ramp piers divided by a collapsed column height and exploded to 30–60 m wide striped quads covering the road. Ramp piers whose column would be shorter than 1.2 m are now skipped (39 → 37 piers, T43 37/37) and the band interpolation is clamped 0..1. Nothing black/yellow sits at car height over any lane.

### 4) Soft smoke / fire / explosion particles (real-device "연기가 사각형이네")
- New 128×128 mipmapped RGBA textures: `assets/textures/fx/smoke_puff.png` (fBm smoke cloud, border alpha 0) and `assets/textures/fx/fx_glow.png` (round gaussian glow) via `tools/make_fx_textures.py`.
- `scripts/fx_materials.gd` → every vehicle smoke / fire / blast and helicopter engine-smoke / sparks / fireball / explosion-plume `QuadMesh` material now has `albedo_texture` (smoke_puff / fx_glow), `TRANSPARENCY_ALPHA`, `SHADING_MODE_UNSHADED`, `BILLBOARD_PARTICLES`, vertex colour ramp; smoke puffs also rotate randomly. all vehicle + helicopter particle materials verified in T70 (104+ in the run) — zero flat-colour square quads left.

### 5) 51 city-wide citizens (was 29) with mobile FPS guards
- Routes added in HELLO MALL atrium & front plaza, hospital lobby + forecourt, museum hall + plaza, 101동 lobby, model house, playground, park cross-path, community plaza, east garden, boardwalk centre, pier, east beach, west midtown, avenue gaps: **51 pedestrians** spread over 7 zones (downtown 13 · mall/museum 9 · hospital 4 · apartment 10 · park 4 · beach 6 · outer 5 in T69).
- Low-poly **9k-tri citizens** mostly (the 28k walker only at 2 legacy indices), **`visibility_range_end = 105 m`** on every pedestrian mesh and **shadow casting OFF** (T69).

### Self-test (v0.8.0)
- Headless: **70 checks** T1–T70 — new **T64** (5 interiors: merged meshes, 475 furniture pieces, 82 colliders, 12 lamps, 60 m culling), **T65** (walk through every doorway, floor/ceiling/back-wall/front-glass rays, blocked inside), **T66** (glass alpha + night glow), **T67** (interior-mapping shader tokens, 96 panels with tower-face flush check, custom data, night_factor 0→1), **T68** (enter/exit E UX for all 5, indoor camera arm 2.45 m, lamps, 4 cleared occluders, map icons), **T69** (interior budget, lamp night energy, 51 citizens / 105 m / zones), **T70** (smoke/glow textures on every particle material). T53 adds `dark_navy < 2 %`.
- Render budget: **≈ 3,032–3,055 MeshInstance · ≈ 4.22 M raw triangles** (limit 5.2 M / 3200 / 1.9 M).

## What was new in v0.7.0 — HDRI Sky · 충돌/전복/유리깨짐/폭발 · NPC 치기 · 빛줄기/접촉그림자/속도감 · 오클루전 컬링 · 실기기 P0 수정 · 고가도로

> User requests: *"난 HDRI SKY가 꼭 되면 좋겠거든"*, *"충돌도 나고 차도 부셔지고 폭발도 되고 창문도 깨지고 차도 밀리고 뒤집어지고 npc 사람도 칠 수 있게 해줘"*, plus real-device Galaxy S26 feedback
> (6058 / 6061 / 6064): *"그래픽은 괜찮은데 움직일때 자글자글한거랑 하늘이 안보이는 문제, 프레임이 좀 떨어지는 문제, 잔디를 초록색으로 바꿔줘"*, *"흰색을 또렷하게"*, *"다리도 좀 개선해줘"*.

### 1) Real Poly Haven CC0 HDRI sky (day / sunset / night) — replaces the white-blown procedural sky
- **3 real HDRI panoramas** (1024 × 512 Radiance HDR, half-float, CC0 — see `CREDITS.md`): `sky_day.hdr` (Kloofendal 48d Partly Cloudy: blue sky + cumulus + sun), `sky_sunset.hdr` (Qwantani Sunset: deep-blue zenith + golden-orange horizon), `sky_night.hdr` (Kloppenheim 02: dark navy night, stars, moon glow) on a **`PanoramaSkyMaterial`** (the `gl_compatibility`-safe path; the v0.6 procedural sky shader rendered pure white on the S26 and is kept only as automatic fallback).
- **`background_mode = BG_SKY`, `ambient_light_source = AMBIENT_SOURCE_SKY`, `reflected_light_source = REFLECTION_SOURCE_SKY`** — car paint / glass / windows now mirror the real HDRI sky.
- **Exposure / glow / fog retuned per preset** so the sky never blows out: day exposure 0.80 · sky energy 1.05 · glow threshold 1.30 · fog from 120 m / density 0.32 / `fog_sky_affect 0.04`; sunset energy 0.30 · exposure 0.95; night energy 0.50 · exposure 1.05. T53 tone-maps the actual HDR pixels per preset: day sky mean sRGB ≈ (153,168,197) blue with 2.9 % white cloud (was 100 % white), sunset horizon pixel warm (R>B) + deep-blue top, night mean ≈ (66,79,99) navy with 0.1 % white.
- **Sun/moon direction matches the HDRI sun** (measured offline with `tools/hdr_tool.py`): day pitch −49° yaw 144.5°, sunset −8° yaw 176.4°, night −11.5° yaw 144.3°.
- **Crisp whites**: ACES exposure ≤ 1.05, `glow_hdr_threshold ≥ 1.20` (walls/signs no longer bloom), saturation 1.18, contrast 1.10, depth fog starts at 120 m.
- **HUD `낮 / 노을 / 밤 / II` buttons** now sit on translucent dark pills (active = emerald-dark with accent ring, white text) — always readable against the bright sky (T63).

### 2) Anti-shimmer PBR ground + fresh emerald grass (real-device 6058 "자글자글")
- **Mipmaps enabled on every world texture** (asphalt / pavers / grass / concrete albedo + normal + rough, and all 34 sign PNGs; they were `mipmaps/generate=false`) + **16× anisotropic filtering** (`texture_filter = LINEAR_WITH_MIPMAPS_ANISOTROPIC`, project `anisotropic_filtering_level = 4`) (T54).
- **Normal strength softened 1.1–1.25 → 0.40–0.45**, ground tile scale relaxed (asphalt 5 → 6.2 m, pavers 3.2 → 4.2 m, grass 4.5 → 5.5 m, concrete 3.6 → 5 m); `msaa_3d` 1 → 0 (frame-rate first: mipmaps + aniso do the real anti-aliasing work).
- **Fresh emerald grass**: `grass-albedo.jpg` hue-shifted from dry yellow-brown savanna (mean sRGB 151/131/89) to vivid spring green (mean 72/163/50) by `tools/make_grass_green.py`; median strips share the new turf (T54).

### 3) Frame-rate pass (real-device "프레임이 좀 떨어지는 문제")
- **`OccluderInstance3D` (`BoxOccluder3D`) × 220** behind core landmarks, HELLO MALL, outer districts and the skyline ring; `rendering/occlusion_culling/use_occlusion_culling = true` (T56).
- **Distance culling everywhere**: street props 70 / 115 m, lamp poles & small furniture 70–150 m, hedges 120 m, trees 210 m, buildings 170–300 m, outer districts 280 m (was 560), ring 420 m, tree groves 220 m, benches 130 m, street lamps 320 m (was 540) — 718 world meshes culled (T56).
- **Shadows only where they matter**: all 230 street props + 49 light poles + every ground slab / road marking no longer cast shadows (956 casters switched off); buildings / trees / vehicles keep them; **shadow range 220 → 160 m** (4-split PSSM, 2048 map, tighter near split).
- **Merges**: 39 T-piers rebuilt into 5 merged meshes (overpass 90 → 22 MeshInstances), 96 clipped-hedge modules → 1 MultiMesh, headlight cones + vehicle blob shadows are 1 dynamic MultiMesh each. MeshInstance 3150 → ~3008.

### 4) Vehicle crash physics: knock-back · rollover · glass · smoke → fire → explosion
- **Vehicle ↔ vehicle collisions (SAT OBB)**: player car vs 28 NPC traffic cars and every parked/driven vehicle — impulse + yaw spin pushes the other car away (`knock_vel`, `knock_spin`, up to 7.4 m/s in T57), both take impact damage, `crash.wav` plays; no more "-12 % and stop".
- **HP 0–100 with stages**: ≤ 55 grey-white smoke → ≤ 25 black smoke + flames → 0 HP starts a **3 s fuse** → **explosion**: pre-placed `OmniLight3D` flash (energy 11, decays 0.4 s), one-shot blast + shard `CPUParticles3D`, scorched charcoal body, **shockwave** (8 m: neighbour cars pushed + damaged, citizens/officers knocked down), `explosion.wav`, and the driving player is thrown out (+burn damage) (T59).
- **Glass shatter** ≥ 8.5 m/s: every `glass` surface swaps to the spider-web `glass_crack.png` chart, shards burst, `glass_break.wav` (T58).
- **Rollover**: strong lateral impact (> 4.5 m/s lateral impulse) or a high-speed wall hit tips the car past 58°, it flips (roll 180°), throttle is ignored while flipped, toast warns, and **E or 4 s auto-recovery** rights it upright (T60).
- **Run over citizens / officers** (≥ 3.2 m/s): knocked down + thrown (slides ~2 m), `crash.wav`, wanted +1, car hit counter (T61).

### 5) Mobile-friendly visuals: light cones · blob shadows · speed sensation
- **Headlight light cones**: one additive `blend_add` Fresnel/distance-fade cone per headlamp in a single MultiMesh (220 instances), visible only at sunset / night, follows every car & traffic car (T62).
- **Contact blob shadows**: one static MultiMesh of soft radial decals under 193 trees & props (`blob_shadow.png`, +0.035 m) + a dynamic MultiMesh under every vehicle (128 slots), replacing SSAO (T62).
- **High-speed feel**: FOV opens +up to 10° from 50 km/h (full at 100 km/h) + subtle radial speed lines at the screen edges from the HUD (T62: 93 km/h → FOV 74.7° from 68°).

### 6) Vehicle paint fix (real-device 6058/6061 "검은 차 완전 실루엣")
- Paint albedo now has a guaranteed minimum brightness (cool graphite floor 0.115), `roughness` clamped 0.26–0.40, `metallic` 0.42; combined with HDRI sky reflections the dark-Navy police car and black 4×4 read as painted metal with highlights instead of `#000000` (T55).

### 7) Night sign / HELLO MALL / duplicate sign fixes (real-device 6064 / 6061)
- **Sign & poster material**: `emission_operator = EMISSION_OP_MULTIPLY` × the sign PNG (white-ADD had turned every poster/logo into a blank white sheet at night); night energy 0.95, day 0 — logos and posters stay sharp and colourful when backlit (T63).
- **HELLO MALL curtain wall / show window**: soft warm interior glow (base 0.24 / 0.40 → 0.28 / 0.46 at night) instead of white wallpaper (T63).
- **Duplicate small "HELLO MALL SHOPPING MALL" sign removed** (`mall.png` + `_build_signs` placement) — only the big HELLO MALL logo + 4 posters + side banners remain (T63).

### 8) Expressway (고가도로) detail upgrade
- **Box-girder deck**: 3 longitudinal concrete girders under the slab (4,896 tris), edge fascia lips, cross diaphragms, 23 expansion-joint bands on the deck.
- **New-Jersey barriers + railings**: sloped concrete barriers, 2 rows of steel safety pipe + 1,088 posts (one merged mesh), 182 night reflector delineators.
- **T-piers**: footing → chamfered collar → tapered column → cap beam → 4 rubber bearing pads, yellow/black hazard band, merged into 5 meshes (no per-pier nodes); colliders and `pillar_positions` unchanged (T43 still 39/39).
- **Overpass lighting**: 180 symmetric railing lamp masts (emissive at night via `mat_ov_lamp`) + 39 under-bridge downlight strips; no extra real-time OmniLights. Deck asphalt uses the mipmapped 16× aniso material (T56).

### Self-test (v0.7.0)
- Headless `-- --selftest --touch-ui`: **63 checks** T1–T63 (T38/T42/T49 updated for the new tracks / HDRI sky / 160 m shadow range; new T53 HDRI sky + environment + per-preset tone-mapped colours, T54 mipmap/aniso/normal/grass green, T55 paint brightness + sky reflection, T56 occluders/culling/shadows/overpass detail, T57 collision knock-back, T58 glass break, T59 damage stages + explosion + shockwave, T60 rollover + recovery, T61 citizen hit + wanted, T62 light cones/blob shadows/FOV/speed lines, T63 night signs + no dup mall sign + HUD pills).
- Render budget: ~3,008 MeshInstance · ~2.54 M tris + ~1.47 M MultiMesh ≈ 4.01 M raw triangles (limit 5.2 M / 3200 / 1.9 M).
- Verified **headless only** (Godot 4.3 dummy renderer): real-device Galaxy S26 frame rate, visual appearance and audio loudness are NOT measured here.

## What was new in v0.6.0 — 문 열리는 차 · 큰 지도 · 거리 디테일 · 한국형 신호등 · 촘촘한 NPC · 3인칭 사격

> User requests: *"문 열리는 차"*, *"미니맵 눌러서 크게 보기"*, *"실제 거리처럼 만들어봐"*, *"Npc랑 차도 더 곳곳에 많이 돌아다니게 해줘"*, *"Npc차는 탑승이 안돼?"*, *"신호등도 한국 신호등처럼 가로등에 합쳐서"*, *"전체적으로 다 색을 또렷하게"*, *"도로에 잔디가 있어"*, *"캐릭터 머리 위 흰 막대기"* + 7 screenshot bugs.

### 1) Every vehicle has real opening doors (100%)
- **All 32 parked + 28 traffic cars + 2 helicopters carry a real `door_*` pivot** in the GLB (T45): `police_patrol_tevy` (`door_FL`), `tevy_ambulance` (`door_L`), `tevy_sedan` (`door_FL`), `tevy_taxi` (`door_FL`), `tevy_muscle` (`door_L`), `helicopter_light` (`door_FL`), and the 11 new CC0 tevy.dev LOD2 models — `tevy_fire_engine` (`door_FL`), `tevy_minivan` (`door_FL`), `tevy_supercar` (`door_FL`), `tevy_classic_coupe` (`door_FL`), `tevy_offroad_4x4` (`door_L`), `tevy_kei_van` (`door_FL`), `tevy_tow_truck` (`door_L`), `tevy_garbage_truck` (`door_L`), `tevy_rally_car` (`door_FL`), `tevy_motorhome` (`door`), `tevy_semi_truck` (`door_L`).
- **Retired 15 door-less models** (Mint `police_bw/police_suv/police_futuristic`, zuujis `sports_*` ×6, `tevy_hatchback/tevy_suv/tevy_pickup/tevy_van/tevy_bus/tevy_taxi_yellow`) — files removed.
- **Door animation + sound** (`vehicle.gd`, `helicopter.gd`, `player.gd`): enter → driver door swings open (58°, 0.30 s tween) + `door_open.wav` → player seated → door slams shut (0.28 s) + `door_close.wav`; exit is the mirror. Two new Python-synthesized WAVs (`tools/gen_audio.py`: `door_open`, `door_close`) → 9 WAVs / 6 one-shots.
- **Catalog**: 30 garage entries (5 pages × 6) over 16 door-equipped tevy models, **realistic paint only** (no hot-pink/neon). **Two drivable fire engines** in the fire-station bays, 2 ambulances at the hospital.
- **NPC traffic cars are boardable (탑승)**: walk up to any of the 28 NP cars (≤ 4.5 m) → `탑승 · E` → the NPC car is swapped for a drivable `Vehicle` with the same model/colour/position/heading (door animation + sound), wanted +1, a fresh NPC car respawns far along the same route (density unchanged) (T52).

### 2) Big city map (tap the mini-map)
- Tap the HUD mini-map (real `InputEventScreenTouch`) → full-screen **지도 overlay** (1024 px baked base map, live NPC traffic/officer/helicopter dots, player arrow).
- Landmark markers **P·F·H·C·S·M·L·A** + Korean labels (경찰서 · 소방서 · 병원 · 시청 · 쇼핑몰 · 박물관 · 도서관 · 아파트 단지) + 센트럴 파크 / 해변 부두 — **tap a marker → `fade_teleport` quick travel + map closes**. ✕ button or backdrop tap closes; joystick/buttons/crosshair hidden while open (T47).

### 3) Real street detail (light MultiMesh)
- **Junction asphalt boxes** at all 4 avenue × cross-street intersections — fixes the grass showing through the junction centre (6046) — plus theming crosswalks / stop lines / **32 lane arrows** and apartment 정문 · 후문 zebra crosswalks + stop lines.
- **Fire hydrants** ×8, **mailboxes** ×4, **pedestrian signal poles** ×8, **Korean direction signs** (시청 → · 병원 → · 소방서 → · 해변 → · 아파트 → · 경찰서 →) ×6, **glowing night bollards** ×12 (MultiMesh).
- **Clipped hedge MultiMesh** (70+ spots) + blue hydrangea / lavender / red rose / hazel shrubs, planters & benches as MultiMesh.
- **Prop-vs-road clearance audit**: every bench/bin/dumpster/planter/bollard/bus stop/hydrant/… AABB is checked against every road slab (+0.8 m) and crosswalk → `road_prop_intrusion_count == 0` (T48).

### 4) Korean integrated traffic signal + street-lamp poles
- `traffic_light.gd` rebuilt: sidewalk charcoal pole (6.4 m) → **5.4 m cantilever arm** over the carriageway → **horizontal black housing with RED · YELLOW · GREEN lenses and visors** facing the approaching lane → integrated **street-lamp arm at 7.5 m with warm LED head** (night-linked). 4 poles per junction on the sidewalk corners; old thin stick signals removed. 20 s cycle + `traffic_car.gd` stop logic untouched.

### 5) More citizens & traffic across the whole city
- **30 citizens** (tevy hiker/cyclist/road-worker/dog-walker, 9k tris) over downtown, avenue sidewalks, HELLO MALL front, civic plaza, hospital/fire station, Central Park, boardwalk/beach, Korean apartment complex, outer midtown — `visibility_range_end = 140 m`.
- **28 NPC traffic cars** on the avenue, cross streets, Coastal Blvd, outer roads, **Hello Ring loop (8 cars)** and the outer N–S boulevard in front of the apartment complex — no overlaps (T22/T27/T36).

### 6) Third-person shooting + crosshair + citizen/police hit reactions
- `_fire()`: camera-centre ray (120 m) → `target_point` → body turns to face it → muzzle → target ballistic ray → tracer; aim zoom + over-the-shoulder.
- HUD crosshair (thin dark outline, white dot, 4 ticks; tighter & brighter while aiming; 0.14 s hit-marker ✕, red for citizens) — hidden in vehicle/helicopter/title/pause/phone/big map (T51).
- Citizens + officers `take_damage()` → flinch → fall (rig 85°, body lifted 0.30 m) → respawn ~13 s; citizen hit → wanted +1.

### 7) Crisp colours, sky & building shadows
- **Custom sky shader** (`scripts/sky_shader.gdshader`): gradient atmosphere + drifting fbm cumulus + sun disc/halo + night stars; presets day / sunset / night.
- **ACES tonemap**, `adjustment_contrast 1.12`, `adjustment_saturation 1.18`, exposure 0.84/0.92/1.02, subtle additive glow; **depth fog** starts at 80–90 m (density 0.48–0.55, far 470–720 m) so buildings keep colour.
- **Building shadows**: 4-split PSSM, `directional_shadow_max_distance = 220 m`, bias 0.04, normal_bias 0.8, shadow map 2048; outer building MultiMesh cast shadows ON.
- **Poly Haven CC0 PBR ground**: asphalt_02 / leafy_grass / patterned_paving_02 (albedo + normal + roughness) at 5 / 4.5 / 3.2 m tiles.

### 8) HELLO MALL redesign · typography · screenshot bug fixes
- **HELLO MALL**: new wide low-rise department-store box **47 × 30 × 15.5 m** (whole west block) — stone podium + long glass show window + entrance canopy + 3-storey dark glass curtain wall with stone piers, floor spandrels, rooftop plant; **large `HELLO MALL` logo + 4 vertical posters (FASHION·BEAUTY / FOOD COURT·CAFE / CINEMA·LOUNGE / HELLO GRAND OPEN)** on the front, banners on both sides; glass + signs glow warm at night (T50).
- **Typography**: all sign PNGs now baked with **Pretendard Black (900)** main + **Pretendard ExtraBold (800)** sub-line, larger sizes; `assets/fonts/Pretendard-Black.otf` + `Pretendard-ExtraBold.otf` added (OFL).
- **Fixes**: paper-thin `tevy_storefront_module` facade sheets removed (replaced by the mall / removed); bus shelters turned 180° so the bench/open side faces the road and `BUS · 버스` uses two single-sided labels (no mirrored text); 4 benches that stood in the carriageway moved/removed; dumpsters/trash cans/hydrants moved off road+0.8 m zone; palm base “white disc” covered with a dark soil tree-pit; **the white vertical rod at screen centre** was the `WindStreaks` CPUParticles3D rest quad on `cam_pivot` — now `visible=false` unless falling fast.
- **No fake lens boxes**: vehicle/traffic head & tail lamps are now the GLB's own lamp materials (`light_front*`, `lamp_red*`, `light_rear*`, `lamp`, `headlamp.002`, `tail_lamp.002` …) — day 0 → night ON → brake brighter (T37/T44). `tevy_sedan` LOD2 has no separate headlamp lens material (tail only, stated honestly).

### Self-test (v0.6.0)
- Headless `-- --selftest --touch-ui`: **52 checks** (T1–T44 kept/updated + T45 doors 100 %, T46 door tween + WAV, T47 mini-map tap → big map → marker quick travel, T48 street detail + zero road intrusion, T49 PBR/sky/grade/shadows, T50 HELLO MALL + banners + typography, T51 shooting/crosshair/citizen down, T52 NPC traffic boarding swap).
- Render budget: ~3,190 MeshInstance · ~2.5 M tris + ~1.46 M MultiMesh ≈ 4.0 M raw triangles (limit 5.2 M / 3200 / 1.9 M).
- Verified **headless only** (Godot 4.3 dummy renderer); Galaxy S26 real-device frame rate / visuals not measured in this environment.

## What was new in v0.5.0 — Real CC0 landmark architecture · Korean apartment complex · Korean signs · Street detail pass

> User request (v0.4.0 play-test): *"빌딩이 너무 성의가 없어 그냥 평범히 도형을 배치하지말고 건물을 배치해줘 꼭 빌딩이 아니어도 돼 다른 건물이나 경찰서, 소방서, 병원, 시청, 쇼핑몰, 박물관 뭐 이런식으로"*
> + follow-up steering: Korean apartment complex with playground · park · community center · gates · gate shops, Korean sign panels, and the 5 real-device graphics bugs from the Galaxy S26 video review.

### 1) Every boxy Kenney filler building is gone — 0 placements, files removed
- `kenney_low_detail_building_*` and `kenney_building_skyscraper_*` (12 models + colormap textures) were **deleted from the repo**; `boxy_building_count == 0` and no `kenney*` node exists (T40).
- **Core landmarks (tevy.dev CC0 1.0, metric LOD1 — real scale, self-emissive night windows):** Town Hall (6-column portico · 30 m clock tower · copper dome), Hospital (6 floors · emergency canopy · rooftop helipad, roof collider plane at 32.46 m so the helicopter can land), Fire Station (16 m hose tower · 3 red bays), Shopping Mall, Natural History Museum, Modern Library, Hotel, Modern School, Movie Theater, Pencil Building, Korean Apartment Towers ×4 (20-storey, 101–104동), Apartment Blocks, Korean Villa Blocks, Mixed-tenant Blocks, Corner Shop Blocks, Supermarket Shell, Village Shop, Storefront Modules, Office Tower, Harbour Offices + a parked **fire-engine** model (2 in the fire-station bays).
- **Outer districts (409 buildings, MultiMesh of tevy LOD2):** midtown · residential · waterfront · hills are all real architecture picked by district (apartment tower, villa, mixed-tenant, office tower, harbour office, corner shop, supermarket shell, school, village shop, pencil building).
- **Skyline ring (96 towers)** rebuilt from real LOD2 towers (apartment tower / mixed-tenant / pencil / apartment block / corner shop) instead of boxy placeholders.
- **Hospital forecourt:** 2 parked ambulances (`ambulance` catalog); **fire station bay:** 2 fire engines (10.5 m) + yellow bay lines.

### 2) Korean apartment complex (east parcel x 307..420, z −293..−81)
- 4 × 20-storey **korean-apartment-tower** (101–104동), **community center** (village-shop building ×1.25) with front plaza.
- **Central park:** lawn, N-S and E-W walks, circular plaza, pond with concrete rim + centre jet, wooden **pergola**, 9 benches, 12 plane trees (tevy LOD2 + GPU wind), 96 clipped hedges, 8 concrete planters, 10 warm garden lamps.
- **Children's playground:** 4 rubber safety tiles + slide tower, swing, seesaw, leg swing, 2 benches.
- **Perimeter:** low concrete walls with hedges, **정문** (south, z = −85, side street) and **후문** (north, z = −289.2, outer road) arch gates (pillars + beam + double-sided `HELLO 아파트` sign), **guard house** by the south gate.
- **Gate shops:** 정문 — convenience store · corner cafe · small retail shop; 후문 — restaurant · supermarket (mint.gg PBR models).

### 3) Korean sign panels — 22 PNG textures, 38 in-world panels
- `tools/gen_signs.py` (Pretendard-Bold, 768 px) generates: `police`, `fire`, `hospital`, `emergency`, `cityhall`, `mall`, `museum`, `library`, `hotel`, `school`, `cinema`, `convenience`, `cafe`, `mart`, `restaurant`, `shop`, `apt_gate` (HELLO 아파트), `dong101`–`dong104`, `community`.
- Thin dark frame + printed face; emission energy 0 in daylight → 0.6 → 1.1 backlight at sunset / night.

### 4) Minimap + smartphone 빠른 이동
- **Minimap:** landmark markers **P · F · H · C · S · M · L · A** (colour-coded, letter badge) + apartment complex district with park / playground / drive drawn in the base map.
- **빠른 이동 app:** 10 destinations in a clean 2-column grid — 경찰서 · 소방서 · 병원 · 시청 · 쇼핑몰 · 박물관 · 아파트 단지 · 센트럴 파크 · 해변 부두 · 옥상 전망대.

### 5) Street detail pass ("맵이 너무 허전하네")
- Concrete **curbs** on all 19 core blocks + 23 outer parcels; trimmed **hedge borders** along block sidewalk edges (76 stripes) + greenbelt hedge dashes (24).
- **Parking bays:** fire station (yellow), hospital ambulance bay (white), curbside bays on both side streets (3 ranges × both sides).
- **5 bus shelters** (posts + roof + glass back + bench + `BUS · 버스` label) on the avenue sidewalks; **crosswalk bollards** at the 4 signal intersections + avenue corners; **14 concrete planters**, **14 tevy benches**, **13 bins**.
- **29 extra plane trees** (MultiMesh wind): greenbelt ring 16 + hills frontage 11 + outer roadside.

### 6) Real-device graphics fixes (Galaxy S26 v0.4.0 video review)
1. **White needle pole on the car roof** — investigation (node dump of every Vehicle / TrafficCar / camera child + full MeshInstance world-AABB scan) proved **no mesh is attached to the vehicle or camera**: the white rod is the 6.4 m light-grey street-lamp pole directly ahead on the driving line (lamp rows are collinear and the pole is occluded by the car roof). Fix: lamp poles recoloured to **charcoal metal** (`LAMP_POLE_DARK`) in both placed and MultiMesh lamps, and ring-lamp rows get a small deterministic zig-zag.
2. **Head/tail lens boxes protruding from the body** — lenses shrunk from 0.20·width × 0.09·height to **0.12·width × 0.055·height**, centre moved to 0.30·width (outer edge 0.36·width) and tucked flush inside the bumper plane (z = ±(length/2 − 0.022)); applied to `vehicle.gd` and `traffic_car.gd` (T44 verifies all 200 lenses inside the model AABB).
3. **Overpass piers detached from the deck** — the old lateral ±4.8 m sine wobble made the deck weave off the median while piers stayed behind. The deck centerline is now **straight over the median (z = 0)**; deck and T-piers are sampled from the same `_ov_frame(x)`; pier caps (±5.2 m) stay inside the median (±6 m) and never block the carriageways. T43: 39/39 pillars have deck above (physics ray), 0 off-centre, 0 lane-blocking caps, 0 deck vertices outside |z| ≤ 6.
4. **Empty-looking map** — see the street detail pass + real landmark architecture above.
5. **HUD speedometer / `하차 · E` overlap** — speed readout and prompt are now two separate opaque dark pill chips (0.84 alpha, 1 px border) with a 14 px gap; the speed chip hides on foot (`hud.gd`).

## v0.4.0 — In-game smartphone · 20 vehicle models · Night car lights · Procedural sound · Working traffic signals

### 1) In-game smartphone (`scripts/phone_ui.gd`, `scripts/phone_button.gd`, `hud.gd`)
- Clean **폰** toggle button below the mini-map (top-right, 80 px, raw `InputEventScreenTouch` in `_input()` with finger-index tracking — never dropped on a real phone, emulated mouse ignored, desktop mouse still works).
- Tapping it slides a modern dark translucent phone frame up from the bottom-right (status-bar clock `HH:MM`, `Hello City 5G`, close ✕, back/home bar). While the phone is open the game touch controls hide so no tap falls through; closing restores them (including flight buttons).
- **5 apps** (all real taps, UI tap sound on every press):
  1. **시간/날씨** — `낮` · `노을` · `밤` pills, synced with the top HUD toggle and `environment_controller`.
  2. **빠른 이동** — `경찰서` · `센트럴 파크` · `해변 부두` · `옥상 전망대` one-tap fade teleport (`hud.fade_teleport`). Exits a car / grounded helicopter first; an airborne helicopter is set back on its pad before the jump.
  3. **차고** — 24-entry vehicle catalog over 20 distinct GLB models (4 police, 10 new tevy CC0 vehicles with colour variants, 6 sports cars), 6 per page with prev/next. Tapping summons the car on flat clear ground in front of the player; **max 3 summoned cars** (oldest is replaced), checked against vehicles / traffic / obstacles / ground slope.
  4. **카메라** — hides HUD + phone, plays the shutter sound, white flash, then `촬영 완료!` toast. On a real device it captures the viewport to `user://shots/hellocity_<timestamp>.png` (app-private, no storage permission needed); when capture is unavailable (headless) it degrades gracefully to flash + sound.
  5. **설정** — `사운드 음소거` toggle, `경찰 수배 해제` (clears wanted + sends officers home), controls summary.

### 2) 10 new CC0 vehicle models — 20 distinct models in total, 18 NPC traffic cars
- New **CC0 1.0** models from **tevy.dev** (LOD2, metric scale, normalized with gltf-transform; see CREDITS.md):
  `family-sedan`, `hatchback`, `suv`, `city-taxi`, `yellow-taxi`, `delivery-van`, `pickup-truck`, `muscle-car`, `city-bus` (12.4 m), `ambulance` (7.3 m).
- **Realistic body-colour palette** swaps the tevy `paint` material: silver / white / navy / black / beige / deep green / burgundy / taxi yellow (no neon).
- Metric tevy vehicles keep their true size (sedan 4.9 m, van 5.9 m, pickup 5.3 m, ambulance 7.3 m, bus 12.4 m); only tiny unit models (Mint police cars) are normalized to 4.7 m. Traffic obstacle / separation math now uses each car's real length & width.
- **NPC traffic 7 → 18 cars** (9 distinct models): core avenue both directions (2 per lane), cross streets x = ±40, Coastal Blvd, Hello Ring loop, and the outer x = +300 boulevard (bus) — keeping the intersection spacing / yield / overlap rules.
- **Parked cars 10 → 25**: 4 police + 6 sports + 15 new (side streets, beach sand parking, park edge, residential north road). The `차고` app can summon any catalog entry.

### 3) Night car lights + police light bars
- Every vehicle (player-driven, parked, NPC traffic) has emissive **headlight lenses** (day 0 → night 2.6) and **red tail lenses** (day 0.06 → night 1.3) that brighten to **2.1 when braking / coasting to a stop / waiting at a red light**.
- **Shared 8-SpotLight3D headlight pool** (4 cars × 2 beams, `shadow_enabled=false`, 30 m range) owned by `main` — repositioned every 0.25 s to the player's car + nearest 3 vehicles/traffic cars at night; no per-vehicle spotlight nodes, zero beams in daylight.
- **Police light bars**: red (left) / blue (right) roof bars on all 4 police cars, alternating every 0.35 s (per-car phase offset); deterministic phase helper `set_lightbar_time()` for tests.

### 4) Procedural sound (`scripts/sound_manager.gd`, `tools/gen_audio.py`)
- 7 WAV clips synthesized from scratch in Python (16-bit PCM mono, **281,334 bytes total** — no external audio, license-clean):
  `footstep.wav` 0.16 s · `gunshot.wav` 0.38 s · `shutter.wav` 0.17 s · `engine_loop.wav` 1.50 s · `heli_loop.wav` 1.20 s · `city_ambient.wav` 4.00 s · `ui_tap.wav` 0.06 s. Loops use integer-cycle harmonics so they repeat without a seam.
- `SoundManager`: footsteps follow walk / run cadence; gunshot on fire; shutter on phone camera; engine loop pitch & volume follow car speed; helicopter rotor loop while piloting; city-breeze ambient whose volume rises as the player nears the beach (z > 250 m); UI tap on HUD & phone buttons.
- `muted` switch (Master bus mute) in phone **설정** and in the **pause overlay** (`사운드: 켜짐/음소거`).

### 5) Working traffic signals (`scripts/traffic_light.gd`)
- 4 intersections downtown: cross streets **x = −40 and x = +40** × both avenue carriageways (z ∈ 6..15 and −15..−6), where the E-W lanes (z = ±8.7) cross the N-S lanes (x = ∓43.2 / ∓36.8). Each has 2 signal masts with 3 emissive lamp spheres (visible from every side) on a dark housing + pole.
- 20 s cycle: **E-W green 8 s → yellow 2 s → red 10 s**; N-S is complementary (red 10 s → green 8 s → yellow 2 s). Lamp emission 3.4 active / 0.06 dim.
- `traffic_car.gd` asks `state_for_axis()` / `stop_distance()`: on red (or late yellow within 5 m) it brakes smoothly to the stop line (dead-band at 2.2 m — stops ~2 m before the line), brake lights brighten, and the follower keeps its gap; it pulls away on green.
- The old decorative Kenney lights at x = ±40 were removed (real ones replace them); x = ±100 keeps the static props.

### Version & tests
- Version **`0.4.0` (`versionCode = 5`)**, package `com.tomorrowgames.hellocity`.
- Headless self-test **34 → 39 checks — 39/39 PASS**: T35 smartphone (open/close by touch + all 5 apps), T36 catalog (24 entries / 20 distinct loaded models / 10 new tevy / 18 traffic cars / 9 types / 0 overlaps / real sizes), T37 night vehicle lights (head 0→2.6, brake tail 2.1, 8 pooled beams, light-bar red/blue swap), T38 SoundManager (7/7 WAVs valid, mute bus, trigger counts, engine/heli loops), T39 traffic signals (green→yellow→red, red stop 2.2 m before the line, follower gap, green departure). T1–T34 kept passing (T22 isolates itself from the signals).
- Render budget: 1.70 k MeshInstance (~2.03 M tris) + 0.30 M MultiMesh = **2.33 M raw** (+0.4 % vs v0.3.1). New vehicle GLBs ~1.8 MB total, audio 275 KiB.

## v0.3.1 — Touch joystick hotfix · Night lighting · Unified attack/aim button

### Touch joystick / buttons actually work on the Galaxy S26 (3 stacked bugs fixed)
- **Missing link (`scripts/hud.gd`)**: `move_vec` was declared but **never assigned from `joystick.value`**,
  so Player / Vehicle / Helicopter (which all read `hud.move_vec`) never saw any stick input. HUD
  `_process()` now copies `joystick.value` → `move_vec` (and `Vector2.ZERO` while paused/hidden).
- **Y axis inversion (`scripts/touch_joystick.gd`)**: screen Y grows downward while the game expects
  up = +1 forward — `value` is now `Vector2(d.x, -d.y).normalized() * mag` (up = forward, down = back,
  left/right as expected).
- **Raw touch delivery**: `touch_joystick.gd` and `touch_button.gd` now listen to real
  `InputEventScreenTouch` / `InputEventScreenDrag` in **`_input()`** with `get_global_rect().has_point()`
  hit-testing, one tracked finger index (multi-touch safe) and `set_input_as_handled()` so a stick /
  button touch never leaks into the camera look-drag. Emulated mouse events from touch are still
  ignored (no double fire) and desktop mouse (device 0) still works. Standard `낮/노을/밤`, `II`,
  `계속하기` buttons keep working through `emulate_mouse_from_touch=true`.
- Verified directions: walk up=forward / down=back / left=left / right=right; car up=accelerate /
  down=reverse / left=left turn / right=right turn; helicopter up=nose forward / left=left yaw / right=right yaw.

### Night lighting — street lamps + warm building windows
- **Street-lamp bulbs**: every lamp head (141: 27 avenue/secondary + 114 MultiMesh highway lamps) gets
  an emissive warm bulb (`MultiMesh`, emission 0 at day → 1.07 at sunset → 3.30 at night).
- **Pooled road lighting**: only **12 `OmniLight3D`** (`shadow_enabled=false`, range 24 m, energy
  0.84 sunset → 2.60 night) exist; `environment_controller.gd` repositions them every 0.2 s to the
  12 lamp anchors nearest the player so the road under nearby lamps actually lights up on mobile.
- **Building window lights**: **9,296 warm window quads** (5,080 early + 4,216 late) in 4 MultiMesh
  batches, placed on the real per-floor facade silhouette of every building (height-sliced profile of
  each model — tapered glass towers and stepped Japanese buildings never get floating/clipping quads).
  Tones are warm yellow / cream / soft off-white only (no neon). Day: all off. Sunset: early subset at
  ~0.9 emission. Night: all windows at 2.3 emission. The police station's own emissive windows/lamps
  follow the same day-off / night-on curve.
- `visibility_range_end = 360 m` on window batches; lamp bulbs and windows are hidden in daylight so
  they cost nothing during the day.

### Unified 공격/조준 button (replaces separate 조준 + 발사)
- One large **148 px** hold button at the bottom-right thumb position; separate 조준 button removed and
  점프 / 탑승 / 달리기 re-spaced neatly around it (flight controls 상승/하강/엔진고장 re-aligned to match).
- **Short tap (< 0.22 s)** → one immediate shot. **Hold ≥ 0.22 s** → aim state while held
  (`btn_aim_held = true`, character raises arm, button turns white + label changes to `조준`).
  **Release after aiming** → exactly one shot, then aim ends (label back to `발사`).
  Cancel paths (focus loss, pause, helicopter switch, reset) clear the state without firing.
- Uses the same raw `_input()` ScreenTouch path as the hotfix above, so the touch can never be dropped.

### Version & tests
- Version `0.3.1` (`versionCode = 4`), package `com.tomorrowgames.hellocity`.
- Headless self-test extended **28 → 34 checks** — all PASS (T29 joystick up→forward + release stop,
  T30 joystick left→strafe, T31 점프 button via ScreenTouch, T32 attack short-tap single shot,
  T33 attack long-press aim → release single shot, T34 day/sunset/night lamp + window lighting).
  Selftest now runs with `-- --selftest --touch-ui` so the touch controls exist in headless CI.
- Render budget: 1.99 M MeshInstance triangles + 0.30 M MultiMesh triangles = **2.29 M raw** (+1.3 %
  vs v0.3.0: +18.6k window tris + 7.9k lamp bulb tris, all night-only).

## v0.3.0 — Massive map expansion

### 840 m × 840 m city (`±420 m`, 2.2× linear scale, ~4.7× area)
- **Hello Ring** — a 16 m wide rectangular loop boulevard around downtown (centerline `±185 / ±170`)
  that connects the central avenues to every new district, plus **outer N-S boulevards** (`x = ±300`),
  an **outer north road** (`z = -300`) and the **Coastal Boulevard** (`z = +300`).
- **Central Downtown unchanged** — the 60 m glass landmark, rooftop elevator, police station, plaza,
  helipad and original blocks all stay exactly where they were (all v0.2 clearances kept).
- **Central Park (Greenbelt District)** — a 586 × 115 m park north of the ring: promenade +
  cross paths, circular plaza with fountain, 12 tevy plane-tree grove trees (MultiMesh, wind shader),
  8 benches and a `HELLO CENTRAL PARK` entrance sign. The 22–27 m greenbelt ring around downtown
  gets 4 more plane trees.
- **Harbor Waterfront / Coastline District** (south) — 11 m wooden **boardwalk** (35 palms,
  benches, `HELLO PIER · 바다` arch), 42 m **beach sand** strip, layered **ocean** planes (foam /
  shallow turquoise / mid / deep) out to 1,000 m, and a drivable **wooden pier** (102 m into the bay).
  The walking player & cars are held at the shoreline (the pier stays walkable/drivable).
- **Outer Residential / Midtown blocks** — 24 parcels between the ring, outer roads and waterfront are
  filled with **388 colourful low/mid-rise buildings in 7 `MultiMeshInstance3D` batches** (~54k tris
  total, `visibility_range_end = 560 m`), plus 114 MultiMesh street lamps (`visibility_range_end = 540 m`)
  and 35 MultiMesh palms (`440 m`).
- **Hello City Expressway extended** — the curved 8 m overpass now runs **-340 → +340 m** (flat
  -295..295, both ramps landing on the avenue median): 39 median pillars (8 skipped at junctions,
  0 clashes), 16 new junction breaks in the avenue lane markings, highway signs moved to `±350 m`.
- **Skyline ring re-fitted** — 96 distant MultiMesh buildings (118.5k tris) now wrap the expanded
  city's east / west / north horizon (the south side opens onto the bay).

### Mini-map HUD & expanded traffic
- **`scripts/minimap.gd`** (top-right, 188 × 188): baked base map (districts, park, boardwalk, beach,
  ocean bands, 624 building footprints, all roads, pier) + live markers redrawn at ~12 Hz — player
  facing arrow (flips to the vehicle / helicopter heading), amber helicopter pips, blue `P` police
  station dot, district labels and compass `N`.
- **Traffic 4 → 7 cars**: 2 new cars patrol the **Coastal Boulevard** (full -410..410 m sweep, both
  directions) and 1 loops the **Hello Ring south segment** — same braking / yield / hard-separation
  collision avoidance as v0.2 (no ghosting).
- **Helicopter out-of-bounds** engine-failure radius 232 → **460 m**; player safety bound 320 → 470 m.
- Version `0.3.0` (`versionCode = 3`), package `com.tomorrowgames.hellocity`.
- Headless self-test extended **22 → 28 checks** — all PASS (T23 expanded bounds, T24 districts +
  MultiMesh, T25 extended expressway + zero pillar/outer-building overlaps, T26 mini-map,
  T27 expanded traffic, T28 district ground + shoreline).

## v0.2.0 — Expansion release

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
- Version `0.3.0` (`versionCode = 3`), package `com.tomorrowgames.hellocity`.
- Headless self-test now **28 checks** — all PASS.

## Controls

| | PC | Android |
|---|---|---|
| Move / tilt | WASD / arrows | left joystick |
| Sprint / descend | Shift (or Q / Ctrl) | 달리기 / 하강 |
| Jump / ascend | Space | 점프 / 상승 |
| Aim | hold right mouse | hold 공격/조준 ≥ 0.22 s |
| Fire | left mouse | tap 공격 (< 0.22 s) · release after aiming |
| Enter / exit vehicle, helicopter, elevator | E (or F) | 탑승 / 하차 / 옥상 / 1층 |
| Helicopter | W/S fwd-back · A/D yaw · Space up · Shift down · K engine fail | joystick + 상승/하강/엔진고장 |
| Camera | mouse (captured) | drag anywhere |
| Time of day | T or 낮/노을/밤 | 낮/노을/밤 |
| Pause | Esc | II |
| In-game phone | click 폰 below the mini-map | tap 폰 |
| Phone apps | mouse click | tap (시간/날씨 · 빠른 이동 · 차고 · 카메라 · 설정) |

## Project layout

```
project.godot            Godot 4.3 project (gl_compatibility renderer, mobile)
export_presets.cfg       Android preset (arm64-v8a, com.tomorrowgames.hellocity, signed release)
android/hellocity-release.keystore   self-signed release key used by CI (see note below)
scenes/main.tscn         entry scene (script: scripts/main.gd)
scripts/
  main.gd                bootstrap: input map, world, vehicles, helicopters, officers, peds, HUD,
                         interaction dispatch (cars / helis / elevators), wanted level
  world_builder.gd       procedural city: core roads + Hello Ring / outer boulevards / coast, blocks,
                         dense tinted buildings, MultiMesh outer districts & skyline ring, extended
                         expressway, rooftop deck + helipads, Central Park, boardwalk/beach/ocean/pier,
                         mini-map data, trees, props
  minimap.gd             baked base map + live player / helicopter / police markers (HUD overlay)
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
  phone_ui.gd, phone_button.gd   v0.4.0 in-game smartphone (5 apps) + rounded tap-target drawing/touch
  sound_manager.gd       v0.4.0 procedural audio player (7 WAVs, mute, engine/heli loops, ambient)
  traffic_light.gd       v0.4.0 working 20 s traffic-signal cycle + stop-line distance helper
  mesh_builder.gd        SurfaceTool quad accumulator for markings / deck / barriers
  selftest.gd            headless automated test (39 checks) — `godot --headless --path . -- --selftest --touch-ui`
assets/
  models/{buildings,vehicles,characters,props,trees}   normalised GLBs (see CREDITS.md)
  audio/                 7 procedurally generated WAVs (tools/gen_audio.py, 275 KiB total)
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
3. Runs `godot --headless --import` then the **headless self-test** (`-- --selftest --touch-ui`, 39/39 checks:
   grounding, walking, aim pose, shooting, driving, overpass ramp, night toggle, officer AI,
   officer down, pillar clearance, building overlaps, police parking, tree assets + wind shader +
   clear tree spots, dense skyline, police car ground contact, steering left/right, emulated touch
   buttons + joystick deadzone + real ScreenTouch, idle legs stop, rooftop elevator teleport,
   helicopter fly + rotors, engine-fail → explosion → recovery, traffic collision avoidance,
   expanded bounds, districts + MultiMesh, extended expressway cleanliness, mini-map active,
   expanded traffic, district ground + shoreline, joystick up→forward, joystick left→strafe,
   점프 button, attack tap single shot, attack long-press aim → release shot, day/sunset/night lighting,
   smartphone 5 apps, vehicle catalog + 18-car traffic, night vehicle lights + light bars, sound manager,
   traffic signals stop & go).
4. Exports a **signed release APK** `HelloCity-v0.4.0.apk` (arm64-v8a) with `--export-release`,
   uploads it as the `HelloCity-v0.4.0-apk` artifact and attaches it to the `v0.4.0` GitHub Release.

Local rebuild (same as CI):

```bash
godot --headless --path . --import
godot --headless --path . -- --selftest --touch-ui
godot --headless --path . --export-release "Android" dist/HelloCity-v0.4.0.apk
```

> **Release keystore note:** `android/hellocity-release.keystore` (alias `hellocity`) is a
> self-signed key generated for this project so CI can sign consistent updates without paid
> services. It is committed to this repo (password `hellocity-release`). If Hello City is ever
> published on Google Play, generate a new private keystore outside the repo before the first upload.

## Self-test output (headless, Godot 4.3.stable, v0.5.0, `-- --selftest --touch-ui`)

```
[SELFTEST] buildings=570 props=482 vehicles=29 officers=4 peds=8 traffic=18 pillars=39 pillars_skipped=8 building_rects=570
[SELFTEST] PASS T1 player_grounded  y=0.16 on_floor=true
[SELFTEST] PASS T2 walk  dist=6.04
[SELFTEST] PASS T3 aim_pose  before=(-0.252101, -0.942498, -0.219415) after=(0.318823, 0.049816, 0.946504)
[SELFTEST] PASS T4 shoot_hits_officer  shots 0->1 officer_hp 100.0->66.0
[SELFTEST] PASS T5 drive  kmh=70.7
[SELFTEST] PASS T6 overpass_ramp  y 0.19 -> 8.05 at x=-269.0
[SELFTEST] PASS T7 night_toggle  sun_energy=0.30 street_lights=true
[SELFTEST] PASS T8 officer_combat  state=2 shots=5 player_hp 100.0->72.4
[SELFTEST] PASS T9 officer_down  state=3 down_count=1
[SELFTEST] PASS T10 pillars_clean  pillars=39 bad=0 skipped=8
[SELFTEST] PASS T11 buildings_no_overlap  overlaps=0
[SELFTEST] PASS T12 police_parking  spots=4
[SELFTEST] PASS T13 trees_wind_shader  trees=60 palms=20 planes=40 mats=4 wind_surfaces=140 bad_spots=0
[SELFTEST] PASS T14 dense_skyline  buildings=570 ring=96 ring_tris=224237
[SELFTEST] PASS T15 police_cars_grounded   v0:0.020 v1:0.050 v2:0.020 v3:0.020
[SELFTEST] PASS T16 steering_left_right  left: heading 1.57->2.25 z 75.0->73.8 | right: heading ->0.89 z 75.0->76.2
[SELFTEST] PASS T17 touch_buttons_deadzone  emulate_mouse=true night_btn_tap=true emu_ignored=true screen_tap_once=true deadzone_zero=true drag_nonzero=true drag_up_plus_y=true release_zero=true
[SELFTEST] PASS T18 idle_legs_stop  stand_foot_drift=0.0000 standing=true walk_foot_move=39.760 has_stand=true
[SELFTEST] PASS T19 rooftop_elevator  prompt_up=true prompt_down=true roof_y=60.22 on_floor=true near_roof=true ground_y=0.16 uses=2
[SELFTEST] PASS T20 helicopter_fly  near=true entered=true alt=9.6 moved=13.2 main_rotor=77.5 tail_rotor=143.1 flight_hud=true
[SELFTEST] PASS T21 engine_fail_explosion_recovery  light_pre=true state_fail=2 smoke_spark=true exploded=true wreck=3 flash=8.1 dead=true override=true alive=true near_respawn=true heli_back=true t_explode=0.8
[SELFTEST] PASS T22 traffic_collision_avoidance  min_dist=6.3 overlaps=0 crossed(x=true z=true) follow_gap=11.5 stopped=true
[SELFTEST] PASS T23 expanded_bounds  playable=420 road_extent=420 ring_rects=4 heli_bound=460 player_bound=470
[SELFTEST] PASS T24 districts_multimesh  ocean=[P: (-950, 360), S: (1900, 640)] park=586x115 beach_h=42 board_h=11 water=4 outer_bld=409 outer_mm=36 mm_trees=80 park_trees=12 bw_palms=35 lamps=114 mm_tris=1350232
[SELFTEST] PASS T25 overpass_extension_clean  span=340 h(0)=8.00 h(300)=7.73 pillars=39 skipped=8 bad_pillars=0 outer_on_road=0
[SELFTEST] PASS T26 minimap_active  visible=true base_tex=true updated=true world=[P: (-470, -450), S: (940, 940)] player_px=(96.29787, 85.95744) station_px=(94, 100.1277) helis=2
[SELFTEST] PASS T27 traffic_expanded  traffic=18 coastal_limits=[-410,410] ring_limits=[-181,181] moved_coastal=13.8 moved_ring=11.0 overlaps=0
[SELFTEST] PASS T28 district_ground_shore   park(y=0.16 floor=true) beach(y=0.13 floor=true) boardwalk(y=0.34 floor=true) shore_z=353.0
[SELFTEST] PASS T29 joystick_up_forward  move_vec=(0.00,0.83) fwd=1.74 side=0.00 look_leak=0.000 released=(0, 0) active=false stop_drift=0.000 joy_rect=[P: (22, 1028), S: (230, 230)]
[SELFTEST] PASS T30 joystick_left_strafe  move_vec=(-0.83,-0.00) left=-1.74 fwd_drift=0.00 look_leak=0.000 released=(0, 0)
[SELFTEST] PASS T31 touch_button_jump  jump_y 0.16->1.39 airborne=true landed=true
[SELFTEST] PASS T32 attack_tap_fires_once  shots 1 -> hold 1 -> release 2 -> after 2 (aim_short=false)
[SELFTEST] PASS T33 attack_hold_aim_release_fire  aim_while_held=true btn_aim_held=true label=조준 highlight=true | shots hold 2 -> release 3 -> after 3 | aim_off=true
[SELFTEST] PASS T34 day_sunset_night_lighting  day: lamp_e=0.00 | sunset: lamp_e=1.07 win_e=0.91 pool_e=0.84 early=true late=false | night: lamp_e=3.30 win_e=2.30 pool_e=2.60 early=true late=true pool_visible=true pool_max_dist=87.2 | lamps=151 windows=288+249 tevy_emissive_mats=92
[SELFTEST] PASS T35 smartphone_5apps  open=true ctrls_hidden=true weather=true/true travel(police=0.4m/true harbor=true) garage=true[summoned=3 min_d=8.2 grounded=true] camera=true settings=true close=true photo=flash
[SELFTEST] PASS T36 vehicle_catalog_traffic  catalog=24 distinct_models=20 new_tevy=10/10 traffic=18 traffic_types=9 overlaps=0 | sizes: bus=12.4 sedan=4.9 pickup=5.3 ambulance=7.3 | parked+summoned=32 bad=[]
[SELFTEST] PASS T37 vehicle_lights_night  day: head=0.00 tail=0.06 traffic_head=0.00 beams=0 | night: head=2.60 tail=1.36 traffic_head=2.20 traffic_tail=2.00 beams=8 energy=3.2 max_d=78.7 | brake: braking=true tail=2.10 | lightbar a=[3.2,0.1] b=[0.1,3.2]
[SELFTEST] PASS T38 sound_manager_wavs  loaded=7/7 missing=[] loops=3 one_shots=4 mute=false bus_mute_ok=true restore=true triggers_ok=true engine_loop=true heli_loop=true | footstep=0.16s gunshot=0.38s shutter=0.17s engine_loop=1.50s heli_loop=1.20s city_ambient=4.00s ui_tap=0.06s
[SELFTEST] PASS T39 traffic_signals_stop_go  signals=4 state x:green→yellow→red (z=green) lamps g=3.4 y=3.4 r=3.4 dim=0.06 | red: x=-51.5 speed=0.0 front_gap=2.2 brake_tail=2.0 behind_gap=7.3 overlaps=0 | green: x=-42.6 speed=9.5
[SELFTEST] PASS T40 real_landmarks_apartment_no_boxy  boxy_placements=0 boxy_nodes=0 landmarks=20/20 loaded=20 grounded=20 road_hits=0 oob=0 distinct_models=17 hospital_roof_y=32.46 | apt: towers=4 shops=5 gates=2 tiles=4 slide=true swing=true seesaw=true leg=true | park: pond=true pergola=true benches=9 trees=12 hedges=96 planters=8 lamps=10 | community=true guard=true
[SELFTEST] PASS T41 landmark_markers_quick_travel  minimap_landmarks=7 letters=["F", "H", "C", "S", "M", "L", "A"] | travel_buttons=10 quick_travel 6/6: fire:0.0m/true hospital:0.0m/true city:0.0m/true mall:0.0m/true museum:0.0m/true apartment:0.0m/true
[SELFTEST] PASS T42 signs_night_emissive_render_budget  signs=38 loaded=22/22 energy day=0.00→night=1.10 | tevy emissive mats=92 energy day=0.00→night=23.00 | budget: mesh_instances=2632 triangles=2401878 multimesh_triangles=1350232 total=3752110 (limit 5.2M / 3200 / 1.9M)
[SELFTEST] PASS T43 overpass_deck_pier_alignment  pillars=39 deck_above_pier=39 off_center=0 lane_blocking_caps=0 deck_overhang_verts=0 | lamps mm=114 anchors=151 poles=charcoal((0.36, 0.39, 0.44, 1))
[SELFTEST] PASS T44 lens_flush_hud_pills_street_detail  lenses=200 outside_aabb=0 | hud prompt_rect=[P: (490, 1132), S: (300, 42)] speed_rect=[P: (548, 1188), S: (184, 61)] gap=14.0 styled=true hide_when_empty=true | detail: extra_trees=29 bus_stops=5
[SELFTEST] render_budget mesh_instances=2632 triangles=2401878 multimesh_triangles=1350232 total_triangles=3752110
[SELFTEST] RESULT 44/44
[SELFTEST] hud_time=day
```

## Known limits (v0.5.0)

- **v0.5.0 changes are headless-verified only** (Godot 4.3.stable dummy renderer + physics self-test 44/44):
  real-device rendering of the new buildings/signs, the fixed lenses, the charcoal lamp poles, the
  HUD pills and the overpass on Galaxy S26 are **not yet re-measured**. Raw triangles rose from
  2.33 M to 3.75 M (2,632 MeshInstance + 1.35 M MultiMesh) — 60 fps on the phone must be re-confirmed.
- **Hospital rooftop helipad**: the hospital building collider top is a flat 32.46 m plane at the roof
  surface (T40 ray hits 32.46 m), so the helicopter's ground ray can rest there, but an actual
  roof landing flight was not performed in the headless run.
- **Sign positions** are mounted on each landmark's front AABB plane at hand-picked heights (e.g.
  hospital main sign 7.7 m, town hall 16.2 m); on sculpted facades a sign may float a few decimetres
  in front of the wall — check on device.
- **Street lamp "pole" perception**: lamp poles are still 6.4 m posts (now charcoal) — driving
  straight along a lamp row can still show a pole above the roof in the distance.
- Built and verified **headlessly in the cloud** (import, scripts, physics, self-test, APK signature).
  On-device frame rate, touch feel, sound loudness/mix and the night-light look on the Galaxy S26
  have **not** been measured yet — do not assume 60 fps until it runs on the phone. arm64-v8a only.
- **Phone camera**: the headless self-test verifies the shutter flow (HUD hides → flash + shutter
  sound → HUD restores → `촬영 완료!`); the actual PNG capture (`user://shots/hellocity_*.png`) only
  runs with a real renderer and has not been checked on a device yet. If capture fails it falls back
  to flash + sound with no crash.
- **Traffic signals** exist at the 4 downtown intersections around x = ±40 only; other junctions
  (x = ±100, ring / coastal junctions) are uncontrolled. No pedestrian signals and no turn phases;
  cars stop/start kinematically (the red-light and spacing logic is in `traffic_car.gd`).
- **Garage summon** picks the first clear flat spot in front of the player (distances 7.5 / 12 / 9.5 /
  5.5 m × lateral offsets). If every candidate is blocked it falls back to directly in front of the
  player (may overlap); only 3 summoned cars are kept at once.
- **Vehicle sizes**: tevy.dev models keep metric dimensions (bus 12.4 m); the arcade handling uses
  one speed/steering model for all cars, so the bus turns as tightly as the sedan.
- **Sound**: all 7 WAVs are self-synthesized (274.7 KiB); pitch/volume curves are tuned numerically
  and by ear on desktop only — device speaker latency/levels are unmeasured. No siren sound yet
  (the police light bar flashes, but there is no audible siren).
- Render budget: 1.70 k MeshInstance triangles 2.03 M + 0.30 M MultiMesh = **2.33 M raw**
  (+0.4 % vs v0.3.1). Far MultiMesh layers carry `visibility_range_end` 440–560 m; window batches
  360 m. Night-only window/lamp layers are hidden in daylight.
- The ocean is a visual plane (no swimming / boats); helicopters may land on the invisible ground
  boundary above the bay, and the walking player / cars are stopped at the shoreline.
- Night lighting windows are placed from a height-sliced model silhouette, not from sampled wall
  triangles; on strongly sculpted facades a few quads may sit a few centimetres off the wall.
- Controls: the unified 공격/조준 button fires once per tap and once per aim-release; holding does
  not auto-fire (desktop left-mouse still auto-fires at 0.17 s cadence).
- Traffic cars brake and separate kinematically (no rigid-body physics); traffic cars do not damage
  the player on contact.
- The tree wind shader is height-based; trees are visual only (no trunk collision).
- Rooftop access is on the central 60 m glass landmark only; other skyscrapers have no interior
  elevators.
- The rigged police officer is the tevy CC0 citizen rig re-dressed with a navy tint + procedural cap.
- Explosion/smoke/dust VFX use `CPUParticles3D` (small counts) instead of `GPUParticles3D` for GL
  Compatibility reliability on Android.
