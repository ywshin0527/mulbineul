# 물비늘 식당

> 낮엔 잠수, 밤엔 요리. 바닷가 마을의 낡은 식당을 물려받아, 직접 잡은 물고기로 마을 최고의 맛집을 만드는 3D 코지 경영 시뮬레이션.

- 엔진: Godot 4.3+
- 기획서: [docs/design.md](docs/design.md)
- 작업 규칙: [CLAUDE.md](CLAUDE.md)

## 실행

1. [Godot 4.3 이상](https://godotengine.org/download)을 설치한다.
2. Godot 프로젝트 매니저에서 **가져오기** → 이 폴더의 `project.godot` 선택.
3. F5로 실행하면 데이터 로딩 결과 화면이 뜬다.

## 테스트

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

## 진행 상황

- [x] M0 프로젝트 세팅
- [ ] M1 잠수 프로토타입
- [ ] M2 식당 프로토타입
- [ ] M3 하루 사이클 연결
- [ ] M4 콘텐츠 확장
- [ ] M5 아트·사운드·UI
- [ ] M6 밸런스·엔딩
