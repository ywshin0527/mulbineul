# Dive — Claude Code 작업 규칙

게임 이름은 **Dive** (기획서 가제였던 "물비늘 식당"에서 변경). 게임 안 식당은 "우리 식당"으로 부른다.

낮엔 잠수해 물고기를 잡고, 밤엔 그 물고기로 요리해 파는 3D 싱글플레이 경영 시뮬레이션.
전체 기획: `docs/design.md`. 작업 전 해당 마일스톤 절을 읽는다.

## 엔진·실행
- CI(GitHub Actions)가 실제 Godot 4.3 헤드리스로 단위 테스트·스모크 테스트(`tests/smoke.tscn`)·Web/Windows/Linux 빌드를 한다. 로컬에 Godot이 없으면 푸시 후 CI 결과로 검증.
- 태그 `v*`를 푸시하면 GitHub Release에 zip이 올라가고, 저장소가 공개 + Pages 소스가 GitHub Actions면 main 푸시마다 웹 배포.
- Godot 4.3+ / GDScript. 렌더러 Forward+.
- 테스트: `godot --headless --path . --script res://tests/run_tests.gd` (실패 시 종료 코드 1)
- 시작 씬: `scenes/main.tscn`

## 구조
- `data/*.json` — 물고기·레시피·손님·업그레이드·구역. **밸런스 수치는 전부 여기.** 코드에 숫자 하드코딩 금지.
- `data/dive.json` — 잠수 밸런스: 월드 띠 4개(구역별 z 범위·바닥 수심), 산소·이동·도구 4종·덫 어종·전복 줍기·위험 요소·물고기 AI·고양이. 조작감 튜닝은 여기서.
- `data/restaurant.json` — 영업 밸런스(시간, 손님 등장 간격·비율, 팁, 테스트 재고).
- `data/cooking.json` — 레시피 8종의 조리 단계와 미니게임 수치(손질·굽기·튀기기·썰기·끓이기·플레이팅·화재).
- `data/economy.json` — 시작 자금, 일일 빚 상환액, 평판 반영 비율, 메뉴판 제한, 특선 기준, 저장 경로.
- `scripts/autoload/data_db.gd` (DataDB) — JSON 로드 + 참조 검증. 새 필드/파일 추가 시 `_validate()`도 갱신.
- `scripts/autoload/game_state.gd` (GameState) — 날짜·돈·아이스박스·평판·빚·업그레이드·도감 + `today`(오늘 기록)·`today_menu`. 전역 상태는 여기에만. `save_game()/load_game()` → `user://save.json`.
- `scripts/autoload/sfx.gd` (Sfx) — 효과음·배경음을 코드로 합성. `Sfx.play("perfect")`, `Sfx.loop("bgm", "bgm_night")`. 실제 음원으로 바꿀 땐 같은 이름으로 streams에 넣기.
- `scripts/autoload/look.gd` (Look) — 전역 UI 테마, `Look.mat(color)` 툰 재질, `Look.caustics(color)` 바닥 물결 빛 셰이더.
- `scripts/autoload/settings.gd` (Settings) — 볼륨·마우스 감도·전체화면·튜토리얼 본 여부. `user://settings.json` (게임 저장과 별개).
- `scripts/autoload/overlay.gd` (Overlay) — 페이드 전환(`change_scene`), 타이틀 카드, Esc 일시정지·설정·조작법, 튜토리얼 카드(`show_card`), 떠오르는 글자(`popup`), 화면 번쩍임(`flash`). 씬은 `Overlay.paused_allowed = true`로 Esc 일시정지를 허용.
- `scripts/autoload/day_cycle.gd` (DayCycle) — 씬 전환. `go("morning"|"prep"|"night"|"settlement"|"contest")` — Overlay를 통해 페이드 전환. `active == false`면 단독 테스트 모드(저장 안 함, 결과 화면에서 재시작).
- `scripts/core/` — 판정·점수·신선도 등 **순수 함수**. Node/씬에 의존하지 않는다. `preload`로 사용.
- `scenes/ocean/`(낮), `scenes/restaurant/`(밤), `scenes/ui/`. 낮/밤은 별도 씬, DayCycle이 전환.
  - `ocean.gd` 잠수 씬 컨트롤러: 보트(z=+20)에서 -z로 갈수록 깊어지는 띠 4개, 수심 제한(장비), 도구 1~4(뜰채·작살총·덫·맨손), 위험 요소, 덫 회수, 고양이 힌트.
  - `diver.gd` 이동(관성, FLOATING)·3인칭 카메라·해류 밀림·느려짐·랜턴. `fish.gd` 무리·놀람·도망 AI(희귀도 발광, 아귀 미끼).
  - `jellyfish.gd` 해파리(산소 감소+느려짐), `predator.gd` 곰치·상어(영역에 머물면 추격, 물리면 가방 1마리 손실).
  - `scenes/ui/dive_hud.gd` 잠수 HUD(코드로 생성).
  - `restaurant.gd` 영업 씬 컨트롤러(고정 쿼터뷰, 손님 생성·주문표·조리·서빙·계산·결과).
  - `customer.gd` 손님 이동·인내심·식사. `cook_overlay.gd` 단계별 미니게임 진행 + 탄 요리 대처 메뉴 + 소화기 연타.
  - 미니게임: `prep_game`(칼선, cuts개), `grill_game`(빨강 3초 안 꺼내면 살리기 가능, 5초면 불), `fry_game`(Space 누르고 있기), `slice_game`(rhythm/gauge), `boil_game`(order/stir/reduce), `plate_game`.
  - 미니게임 결과 규약: 판정 문자열 | 판정 배열 | `{ burnt, rescue, fire }`.
  - `scenes/ui/restaurant_hud.gd` 식당 HUD(주문표 버튼, 아이스박스, 결과).
- `scripts/core/dive_rules.gd` — 산소 소모, 놀람, 뜰채 판정, 가방, 시계 순수 함수.
- `scripts/core/kitchen_rules.gd` — 손질·굽기 판정, 재고·인분 계산, 가격·팁·만족도 순수 함수.
- `scripts/core/npc_rules.gd` — 단골 고르기·호감도·대사·보상 시점 순수 함수. 데이터는 `data/npcs.json`.
- `scenes/ocean/fish_model.gd` — 물고기·포식자 로우폴리 모델 조립(shape: fish/deep/flat/shrimp/squid/angler/eel/shark).
- `scripts/core/economy_rules.gd` — 평판 반영, 빚 상환, 신선도 하락·폐기, 레시피 해금, 특선 조건 순수 함수.
- `scenes/ui/menu_board.gd` 저녁 준비(메뉴 최대 4개 + 특선), `scenes/ui/settlement.gd` 정산(적용 후 다음 날로 넘기고 저장) + 업그레이드 상점.

## 하루 흐름 (M3)
새 게임/이어하기 → ocean(아침) → menu_board(저녁 준비) → restaurant(밤) → settlement(정산) → 다음 날 ocean.
- 저장 시점은 **하루 시작 직전(정산 끝)** 한 번. 하루 도중 나가면 그날 아침부터 다시.
- 오늘 기록 흐름: ocean이 `today.caught`, restaurant가 served/angry/burnt/sales/tips/sat를 채우고 settlement가 읽는다.
- 정산 순서: 빚 상환 → 평판 반영 → 신선도 하락·상한 재료 폐기 → 레시피 해금 → advance_day → 저장.
- `tests/` — 순수 함수와 데이터 검증 테스트.

## 코딩 규칙
- 씬끼리 직접 참조하지 말고 GameState 시그널로 통신한다.
- 계산 로직을 추가하면 `scripts/core/`에 순수 함수로 넣고 `tests/run_tests.gd`에 테스트를 추가한다.
- 정적 타입 사용(`var x: int`, `-> void`). 들여쓰기는 탭.
- ID 규칙: `fish_###`, `rcp_###`, 업그레이드/구역/손님은 snake_case.
- 3D 모델은 초반엔 박스·캡슐 프리미티브. 에셋은 M5에서 교체.

## 핵심 수치 (기획서 요약)
- 하루: 잠수 → 메뉴판 → 영업 → 정산. 엔딩은 30일 차 요리 대회.
- 산소 0 → 강제 귀환, 잡은 것 50% 손실. 가방 초기 8칸, 물고기 크기 1~3칸.
- 신선도: 포획 시 100%, 영업 후 하루 -30%, 40% 미만 사용 불가. 최종 품질 = 판정 별점 × 신선도.
- 판정 Perfect/Good/Bad 평균 → 1~5성. 오늘의 특선 +30%. 탄 요리 살리기 → 최대 2성, -30%.
- 메뉴 최대 4개, 동시 테이블 4개, 시작 레시피 rcp_001~003.

## 요리 대회·엔딩 (M6)
- `economy.json` contest: 30일 차에 영업 대신 `scenes/ui/contest.gd`. 대표 요리 1개를 한 번 조리(다시 만들기 없음, 타면 1성).
- 점수 = 도감 30% + 평판 30% + 요리 품질 40% (`scripts/core/contest_rules.gd`). 라이벌 52·66·80점과 순위 → 순위별 엔딩 문구.
- 대회 뒤 `contest_done = true`, 다음 날로 넘겨 저장하고 자유 플레이 계속.

## 단골 NPC (M5)
- 순자 할머니(좋아함: 새우 소금구이, 보상: 해물탕 레시피), 박 선장(고등어구이, 덫 또는 300G), 맛집 블로거 하은(도미회, 평판 +0.3).
- 영업 중 30% 확률로 하루 한 번씩 방문. 만족도에 따라 호감도 ±, 3 이상이면 보상 1회. 호감도는 저장된다.

## 마일스톤
M0 세팅(완료) → M1 잠수 프로토(완료) → M2 식당 프로토(완료) → M3 하루 사이클·저장(완료) → M4 콘텐츠 확장(완료) → M5 아트·사운드·단골(완료) → M6 밸런스·엔딩(완료).
한 번에 한 마일스톤만 작업하고, 끝나면 만든 것과 에디터에서 확인하는 방법을 정리한다.

## 미확정 사항
- 잠수/영업 실제 시간: 2장(각 8분)과 3·5장(각 약 4분)이 다름.
- 업그레이드 가격, 손님 인내심 초 단위 값은 임시 수치.
- 강제 귀환 시 50% 손실은 **가방(아직 보트에 안 맡긴 것)** 에만 적용. 보트에 보관한 물고기는 안전.
- 아침 시간은 `dive.json` morning_real_sec=240(4분)으로 시작.
- M4에서 아직 안 한 것: 날씨(맑음/흐림/폭풍)와 요일별 출현 확률, 취향 힌트 주문("매콤한 거"), 
- 문어·장어는 덫 전용이라 바다에 헤엄치는 모습은 없다(덫 결과로만 획득). 전복은 바닥에서 맨손으로 줍는 오브젝트.
- 황금 금눈돔은 `day % 7 == 0`인 날만 출현.
- 식당을 바로 시작했는데 아이스박스가 비어 있으면 `test_stock`으로 채운다(개발용).
- 빚: 매일 `min(80 + 10×(날-1), 300)`G 자동 상환, 못 갚은 돈은 다음 날로 누적. **3일 연속** 다 못 갚으면 파산(게임 오버) → 마지막 저장에서 다시 / 새 게임.
- 해물탕의 "조개류"는 `category: shellfish`로 처리 — 현재 해당 종은 전복뿐(조개 종 추가 검토).
