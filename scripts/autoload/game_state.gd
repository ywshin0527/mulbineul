extends Node
## 전역 게임 상태. 오토로드 이름: GameState
## 날짜·돈·재고·평판·업그레이드는 여기에만 둔다. 씬은 시그널로만 통신한다.

signal money_changed(value: int)
signal reputation_changed(value: float)
signal inventory_changed
signal day_changed(day: int)

const START_MONEY := 100
const START_BAG_SLOTS := 8

var day: int = 1
var money: int = START_MONEY
var reputation: float = 1.0          # 1.0 ~ 5.0 (별점)
## 아이스박스 재고: [{ "fish": "fish_001", "freshness": 100.0 }, ...]
var icebox: Array = []
var upgrade_levels: Dictionary = {}  # upgrade id -> level
var dex: Dictionary = {}             # fish id -> 처음 잡은 날짜
var unlocked_recipes: Array = ["rcp_001", "rcp_002", "rcp_003"]


func reset() -> void:
	day = 1
	money = START_MONEY
	reputation = 1.0
	icebox = []
	upgrade_levels = {}
	dex = {}
	unlocked_recipes = ["rcp_001", "rcp_002", "rcp_003"]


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


func set_reputation(value: float) -> void:
	reputation = clampf(value, 1.0, 5.0)
	reputation_changed.emit(reputation)


func advance_day() -> void:
	day += 1
	day_changed.emit(day)


func to_dict() -> Dictionary:
	return {
		"day": day, "money": money, "reputation": reputation,
		"icebox": icebox, "upgrade_levels": upgrade_levels,
		"dex": dex, "unlocked_recipes": unlocked_recipes,
	}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	money = int(d.get("money", START_MONEY))
	reputation = float(d.get("reputation", 1.0))
	icebox = d.get("icebox", [])
	upgrade_levels = d.get("upgrade_levels", {})
	dex = d.get("dex", {})
	unlocked_recipes = d.get("unlocked_recipes", ["rcp_001", "rcp_002", "rcp_003"])
