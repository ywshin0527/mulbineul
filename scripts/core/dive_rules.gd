extends RefCounted
## 잠수 파트 계산 순수 함수 모음. 수치는 data/dive.json 에서 받아 인자로 넘긴다.
## 사용: const DiveRules = preload("res://scripts/core/dive_rules.gd")


## 초당 산소 소모량. 깊을수록, 대시 중일수록 빨리 준다.
static func oxygen_drain(base: float, depth: float, depth_factor: float, dashing: bool, dash_mult: float) -> float:
	var rate := base * (1.0 + maxf(depth, 0.0) * depth_factor)
	return rate * dash_mult if dashing else rate


## 산소통 업그레이드를 반영한 최대 산소
static func max_oxygen(base: float, tank_level: int, pct_per_level: float) -> float:
	return base * (1.0 + tank_level * pct_per_level / 100.0)


## 가방 업그레이드를 반영한 칸 수
static func bag_capacity(base: int, bag_level: int, per_level: int) -> int:
	return base + bag_level * per_level


## 가방 사용 칸 수. items: [{ "size": int }, ...]
static func bag_used(items: Array) -> int:
	var used := 0
	for it in items:
		used += int(it.get("size", 1))
	return used


static func can_fit(items: Array, size: int, capacity: int) -> bool:
	return bag_used(items) + size <= capacity


## 이번 프레임의 놀람 게이지 변화량.
## 감지 반경 밖이면 감소, 안이면 가까울수록·플레이어가 빠를수록 크게 증가.
static func startle_delta(dist: float, notice_radius: float, speed_ratio: float, sensitivity: float,
		base_gain: float, speed_gain: float, decay_per_sec: float, delta: float) -> float:
	if dist > notice_radius:
		return -decay_per_sec * delta
	var proximity := 1.0 - dist / notice_radius
	return sensitivity * (base_gain + speed_gain * clampf(speed_ratio, 0.0, 1.0)) * (0.5 + proximity) * delta


## 뜰채 판정 구간 폭 (0~1). 놀란 물고기일수록 좁다.
static func net_zone_width(startle: float, calm_width: float, startled_width: float) -> float:
	return lerpf(calm_width, startled_width, clampf(startle, 0.0, 1.0))


## 바늘 위치(0~1)가 판정 구간 안 어디에 있는지 -> "perfect" / "good" / "bad"
static func judge_timing(needle: float, zone_center: float, zone_width: float, perfect_ratio: float) -> String:
	var d := absf(needle - zone_center)
	var half := zone_width / 2.0
	if d <= half * perfect_ratio:
		return "perfect"
	if d <= half:
		return "good"
	return "bad"


static func is_caught(judgment: String) -> bool:
	return judgment == "perfect" or judgment == "good"


## 아침 진행도(0~1) -> "HH:MM"
static func clock_text(progress: float, start_min: int, end_min: int) -> String:
	var m := int(lerpf(start_min, end_min, clampf(progress, 0.0, 1.0)))
	return "%02d:%02d" % [m / 60, m % 60]
