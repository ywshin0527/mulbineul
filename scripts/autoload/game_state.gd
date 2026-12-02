extends Node
## 전역 게임 상태. 오토로드 이름: GameState
## 날짜·돈·재고·평판·업그레이드·빚은 여기에만 둔다. 씬은 시그널로만 통신한다.
## 저장은 하루가 시작될 때(아침 직전) 자동으로 한다. 하루 도중 종료하면 그날 아침부터 다시.

signal money_changed(value: int)
signal reputation_changed(value: float)
signal inventory_changed
signal day_changed(day: int)

const START_RECIPES := ["rcp_001", "rcp_002", "rcp_003"]
const DEFAULT_SAVE := "user://save.json"

var day: int = 1
var money: int = 100
var reputation: float = 1.0          # 1.0 ~ 5.0 (별점)
var arrears: int = 0                 # 밀린 상환금
## 아이스박스 재고: [{ "fish": "fish_001", "freshness": 100.0 }, ...]
var icebox: Array = []
var upgrade_levels: Dictionary = {}  # upgrade id -> level
var dex: Dictionary = {}             # fish id -> 처음 잡은 날짜
var unlocked_recipes: Array = START_RECIPES.duplicate()
## 설치한 덫: [{ "pos": [x, y, z], "zone": id, "day": 설치한 날, "catch": 물고기 id 또는 "" , "resolved": bool }]
var traps: Array = []
## 길고양이에게 탄 생선을 준 횟수 (일정 횟수면 단골이 되어 희귀 물고기 위치를 알려줌)
var cat_fed: int = 0
## 단골 NPC 상태: id -> { "affinity": float, "rewarded": bool, "visits": int }
var npc_state: Dictionary = {}
var missed_streak: int = 0           # 빚을 다 못 갚은 연속 일수
var contest_done: bool = false
var contest_result: Dictionary = {}  # { rank, total, recipe, ... }

## 오늘 하루 기록 (저장하지 않음)
var today: Dictionary = {}
## 오늘 메뉴판: [{ "recipe": id, "special": bool }]
var today_menu: Array = []


func _ready() -> void:
	reset()


func reset() -> void:
	day = 1
	money = int(_economy().get("start_money", 100))
	reputation = 1.0
	arrears = 0
	icebox = []
	upgrade_levels = {}
	dex = {}
	unlocked_recipes = START_RECIPES.duplicate()
	traps = []
	cat_fed = 0
	npc_state = {}
	missed_streak = 0
	contest_done = false
	contest_result = {}
	begin_day()


## 하루 기록 초기화
func begin_day() -> void:
	today = {
		"caught": [], "served": 0, "angry": 0, "burnt": 0,
		"sales": 0, "tips": 0, "sat": [], "sat_w": [],
		"fires": 0, "side_dishes": 0, "cat_fed": 0, "regulars": [],
	}
	today_menu = []


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


func add_fish(fish_id: String, freshness: float = 100.0) -> void:
	icebox.append({ "fish": fish_id, "freshness": freshness })
	register_dex(fish_id)
	inventory_changed.emit()


## 도감 등록. 처음 잡은 경우 true.
func register_dex(fish_id: String) -> bool:
	if dex.has(fish_id):
		return false
	dex[fish_id] = day
	return true


func npc(id: String) -> Dictionary:
	if not npc_state.has(id):
		npc_state[id] = { "affinity": 0.0, "rewarded": false, "visits": 0 }
	return npc_state[id]


## 오늘이 요리 대회 날인지
func is_contest_day() -> bool:
	return not contest_done and day >= int(_economy().get("contest", {}).get("day", 30))


## 대회까지 남은 날 (지났으면 -1)
func days_to_contest() -> int:
	if contest_done:
		return -1
	return int(_economy().get("contest", {}).get("day", 30)) - day


func set_reputation(value: float) -> void:
	reputation = clampf(value, 1.0, 5.0)
	reputation_changed.emit(reputation)


func advance_day() -> void:
	day += 1
	begin_day()
	day_changed.emit(day)


func to_dict() -> Dictionary:
	return {
		"version": 1,
		"day": day, "money": money, "reputation": reputation, "arrears": arrears,
		"icebox": icebox, "upgrade_levels": upgrade_levels,
		"dex": dex, "unlocked_recipes": unlocked_recipes,
		"traps": traps, "cat_fed": cat_fed, "npc_state": npc_state,
		"missed_streak": missed_streak, "contest_done": contest_done, "contest_result": contest_result,
	}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	money = int(d.get("money", 100))
	reputation = float(d.get("reputation", 1.0))
	arrears = int(d.get("arrears", 0))
	icebox = d.get("icebox", [])
	upgrade_levels = {}
	var levels: Dictionary = d.get("upgrade_levels", {})
	for k in levels:
		upgrade_levels[k] = int(levels[k])
	dex = d.get("dex", {})
	unlocked_recipes = d.get("unlocked_recipes", START_RECIPES.duplicate())
	traps = d.get("traps", [])
	cat_fed = int(d.get("cat_fed", 0))
	npc_state = d.get("npc_state", {})
	missed_streak = int(d.get("missed_streak", 0))
	contest_done = bool(d.get("contest_done", false))
	contest_result = d.get("contest_result", {})
	begin_day()


# --- 저장 / 불러오기 ---------------------------------------------------------

func save_path() -> String:
	return String(_economy().get("save_path", DEFAULT_SAVE))


func has_save() -> bool:
	return FileAccess.file_exists(save_path())


func save_game() -> bool:
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		push_error("저장 실패: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("저장 파일을 읽을 수 없어요: " + save_path())
		return false
	from_dict(parsed)
	return true


## 저장 파일의 날짜 (없으면 0) — 시작 화면 표시용
func peek_save_day() -> int:
	if not has_save():
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	return int(parsed.get("day", 0)) if typeof(parsed) == TYPE_DICTIONARY else 0


func _economy() -> Dictionary:
	var db = get_node_or_null("/root/DataDB")
	return db.economy if db != null else {}
