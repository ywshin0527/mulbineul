# RIVAL ZERO

브라우저에서 바로 플레이하는 3D 1v1 경쟁 FPS (Three.js). 근미래 "듀얼 서킷"의 최하위 결투사 **나인**이 챔피언 **ZERO**에게 도전하는 이야기.

**플레이:** https://ywshin0527.github.io/rival-zero/

## 실행
```bash
npm install
npm run dev      # http://localhost:5173
npm test         # 순수 로직 테스트
npm run build    # dist/ 정적 빌드 (GitHub Pages 배포 가능)
```

## 조작
WASD 이동 · Space 점프 · Shift/C 슬라이드 · 좌클릭 사격 · 우클릭 조준 · R 재장전 · 1~8 / 휠 무기 교체 · Esc 일시정지

## 모바일(터치)
스마트폰·태블릿은 가로 화면으로 열면 자동으로 터치 조작이 켜진다. 왼쪽 조이스틱 이동, 오른쪽 화면 드래그로 시점, FIRE / AIM(탭으로 켜고 끔) / JUMP / SLIDE / R(재장전) / ◀ ▶(무기 교체) / Ⅱ(일시정지). PC에서 확인하려면 주소 뒤에 `?touch`를 붙인다.

## 모드
- **스토리** 6챕터: 라이벌 보스 연전(선승 3라운드). 클리어하면 무기·맵이 열린다.
- **퀵 매치**: 맵·상대 무기·난이도(5단계) 선택.
- **무기고**: 코인으로 스킨 구매. 랭크(RP)는 매치 결과로 오르내린다.

저장은 브라우저 localStorage. 온라인 멀티플레이는 아직 없고, 지금은 AI 봇 대전이다.
