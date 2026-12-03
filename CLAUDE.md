# RIVAL ZERO — Claude Code 작업 규칙

웹(Three.js + Vite)으로 만드는 3D 1v1 경쟁 FPS. 이전 프로젝트(Godot "Dive")는 git 기록에만 남아 있다 (`8f04edf` 이전).

## 명령
- `npm run dev` / `npm run build` / `npm test` (node:test, `tests/*.test.js`)
- CI: `.github/workflows/ci.yml` — 테스트 → 빌드 → main 푸시 시 GitHub Pages 배포.

## 구조
- `src/core/` — **순수 함수·데이터** (three/DOM 의존 금지, 테스트 대상): `weapons.js`(무기·스킨 수치), `rules.js`(피해·탄퍼짐·라운드·랭크·봇 난이도), `collision.js`(AABB 이동·레이캐스트), `maps.js`(맵 3종), `story.js`(대사·챕터), `progress.js`(저장 로직).
- `src/engine/` — Three.js 렌더링: `render.js`(컴포저·블룸·색수차), `materials.js`(절차적 PBR 텍스처), `arena.js`, `humanoid.js`, `viewmodel.js`, `fx.js`, `audio.js`(WebAudio 합성).
- `src/game/` — 게임 로직: `game.js`(라운드·사격·카메라), `player.js`, `bot.js`, `shoot.js`, `input.js`, `hud.js`, `ui.js`(메뉴·컷신), `touch.js`(모바일 조이스틱·버튼, `Input.axis`/마우스 값으로 흘려 넣음).
- `src/main.js` — 연결. `window.__rz`는 디버그/자동화용 훅.

## 무기·모델
- 체력 200. 스나이퍼 헤드 200(원킬)/몸통 70, 돌격소총 탄창 20. 수치는 `core/weapons.js`·`core/rules.js`.
- 주무기 7종(돌격소총·스나이퍼·조총·에어소프트·에너지 캐논·빔 캐논·산탄총) + 보조 권총 1종이 **동작 중**. 숫자키 1~8.
- GLB는 `public/models/`. 주무기 7종은 `tools/gen_weapons.py`(참고 사진 → 실루엣 → 볼륨 + 사진 텍스처). 보조·근접·투척 모델은 `tools/gen_sidearms.py`(절차적 모델링, 사진 미사용).
- **모델만 있고 아직 게임에 연결 안 됨**: 대형 권총(eagle), 투척 단검(dagger), 근접(axe·knife·katana), 유틸리티(dynamite·molotov). 던지기·근접 판정·폭발·화염 로직이 필요하다.

## 규칙
- 밸런스 수치는 `core/weapons.js`·`core/rules.js`·`core/maps.js`에만. 코드에 숫자 하드코딩 금지.
- 계산 로직은 `core/`에 순수 함수로 넣고 `tests/core.test.js`에 테스트 추가.
- 좌표계: 카메라 전방 = (-sin yaw, 0, -cos yaw), 맵은 z축 대칭(스폰 z=±24).
- 수정 후 `npm test`와 `npm run build`가 통과해야 한다.

## 다음 후보
온라인 멀티(WebSocket), 모바일 터치, 맵·무기 추가, 실제 에셋(glTF·HDRI) 교체, 봇 경로 탐색 개선.
