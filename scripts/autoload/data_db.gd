extends Node
## 게임 데이터(JSON) 로더. 오토로드 이름: DataDB
## 밸런스 수치는 전부 data/*.json 에 있고, 코드는 여기서 읽기만 한다.

const DATA_DIR := "res://data/"
const FILES := ["zones", "fish", "recipes", "customers", "upgrades"]

var zones: Dictionary = {}      # id -> Dictionary
var fish: Dictionary = {}
var recipes: Dictionary = {}
var customers: Dictionary = {}
var upgrades: Dictionary = {}
var dive: Dictionary = {}       # data/dive.json 원본 (잠수 밸런스)
var restaurant: Dictionary = {} # data/restaurant.json 원본 (영업 밸런스)
var cooking: Dictionary = {}    # data/cooking.json 원본 (조리 미니게임)
var economy: Dictionary = {}    # data/economy.json 원본 (정산·저장)
var npc_cfg: Dictionary = {}    # data/npcs.json 원본 (단골)
var npcs: Dictionary = {}       # id -> 단골 NPC

## load_all() 이후 데이터 참조 오류 목록. 비어 있으면 정상.
var errors: PackedStringArray = []


func _ready() -> void:
	load_all()
	if not errors.is_empty():
		for e in errors:
			push_error("[DataDB] " + e)


func load_all(dir: String = DATA_DIR) -> bool:
	errors = PackedStringArray()
	zones = _index(_read_json(dir + "zones.json"), "zones")
	fish = _index(_read_json(dir + "fish.json"), "fish")
	recipes = _index(_read_json(dir + "recipes.json"), "recipes")
	customers = _index(_read_json(dir + "customers.json"), "customers")
	upgrades = _index(_read_json(dir + "upgrades.json"), "upgrades")
	var dive_raw: Variant = _read_json(dir + "dive.json")
	dive = dive_raw if typeof(dive_raw) == TYPE_DICTIONARY else {}
	var rest_raw: Variant = _read_json(dir + "restaurant.json")
	restaurant = rest_raw if typeof(rest_raw) == TYPE_DICTIONARY else {}
	var cook_raw: Variant = _read_json(dir + "cooking.json")
	cooking = cook_raw if typeof(cook_raw) == TYPE_DICTIONARY else {}
	var eco_raw: Variant = _read_json(dir + "economy.json")
	economy = eco_raw if typeof(eco_raw) == TYPE_DICTIONARY else {}
	var npc_raw: Variant = _read_json(dir + "npcs.json")
	npc_cfg = npc_raw if typeof(npc_raw) == TYPE_DICTIONARY else {}
	npcs = _index(npc_cfg, "npcs")
	_validate()
	return errors.is_empty()


func get_fish(id: String) -> Dictionary:
	return fish.get(id, {})


func get_recipe(id: String) -> Dictionary:
	return recipes.get(id, {})


## 재료 항목 {fish|category, count} 를 만족하는 물고기 id 목록.
func fish_matching(ingredient: Dictionary) -> Array:
	if ingredient.has("fish"):
		return [ingredient["fish"]] if fish.has(ingredient["fish"]) else []
	var out: Array = []
	for id in fish:
		if fish[id].get("category", "") == ingredient.get("category", ""):
			out.append(id)
	return out


# --- 내부 ---------------------------------------------------------------

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("파일 없음: " + path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		errors.append("JSON 파싱 실패: " + path)
	return parsed


func _index(root: Variant, key: String) -> Dictionary:
	var out := {}
	if typeof(root) != TYPE_DICTIONARY or not root.has(key):
		errors.append("'%s' 배열이 없음" % key)
		return out
	for entry in root[key]:
		var id: String = entry.get("id", "")
		if id.is_empty():
			errors.append("%s: id 없는 항목" % key)
		elif out.has(id):
			errors.append("%s: 중복 id %s" % [key, id])
		else:
			out[id] = entry
	return out


func _validate() -> void:
	for id in fish:
		var f: Dictionary = fish[id]
		if not zones.has(f.get("zone", "")):
			errors.append("%s: 알 수 없는 zone '%s'" % [id, f.get("zone")])
		if int(f.get("size", 0)) < 1:
			errors.append("%s: size는 1 이상" % id)
	for id in recipes:
		var r: Dictionary = recipes[id]
		for ing in r.get("ingredients", []):
			if fish_matching(ing).is_empty():
				errors.append("%s: 재료 %s 에 맞는 물고기가 없음" % [id, str(ing)])
		var unlock: Dictionary = r.get("unlock", {})
		if unlock.get("type") == "first_catch" and not fish.has(unlock.get("fish", "")):
			errors.append("%s: 해금 물고기 '%s' 없음" % [id, unlock.get("fish")])
	for id in zones:
		for req in zones[id].get("unlock", []):
			if not upgrades.has(req):
				errors.append("zone %s: 해금 업그레이드 '%s' 없음" % [id, req])
	for id in upgrades:
		for req in upgrades[id].get("requires", []):
			if not upgrades.has(req):
				errors.append("upgrade %s: 선행 '%s' 없음" % [id, req])
	for key in ["oxygen", "movement", "net", "startle", "world", "tools", "hazards", "fish_ai"]:
		if not dive.has(key):
			errors.append("dive.json: '%s' 없음" % key)
	for id in dive.get("fish_ai", {}):
		if not fish.has(id):
			errors.append("dive.json fish_ai: 알 수 없는 물고기 '%s'" % id)
	for s in dive.get("world", {}).get("strips", []):
		if not zones.has(s.get("zone", "")):
			errors.append("dive.json world: 알 수 없는 구역 '%s'" % s.get("zone"))
	for zid in dive.get("trap_yields", {}):
		for fid in dive["trap_yields"][zid]:
			if not fish.has(fid):
				errors.append("dive.json trap_yields: 알 수 없는 물고기 '%s'" % fid)
	for fid in dive.get("pickups", {}):
		if not fish.has(fid):
			errors.append("dive.json pickups: 알 수 없는 물고기 '%s'" % fid)
	for t in dive.get("tools", {}).values():
		var req := String(t.get("requires", ""))
		if req != "" and not upgrades.has(req):
			errors.append("dive.json tools: 알 수 없는 업그레이드 '%s'" % req)
	for id in restaurant.get("customer_weights", {}):
		if not customers.has(id):
			errors.append("restaurant.json: 알 수 없는 손님 '%s'" % id)
	for id in restaurant.get("test_stock", {}):
		if not fish.has(id):
			errors.append("restaurant.json test_stock: 알 수 없는 물고기 '%s'" % id)
	for id in cooking.get("recipes", {}):
		if not recipes.has(id):
			errors.append("cooking.json: 알 수 없는 레시피 '%s'" % id)
			continue
		var types: Array = []
		for st in cooking["recipes"][id]:
			types.append(st.get("type", ""))
		if types.size() != recipes[id].get("steps", []).size():
			errors.append("cooking.json %s: 단계 수가 recipes.json과 다름" % id)
	for id in npcs:
		var n: Dictionary = npcs[id]
		if not recipes.has(n.get("favorite", "")):
			errors.append("npc %s: 좋아하는 메뉴 '%s' 없음" % [id, n.get("favorite")])
		var rw: Dictionary = n.get("reward", {})
		if rw.get("type") == "recipe" and not recipes.has(rw.get("recipe", "")):
			errors.append("npc %s: 보상 레시피 없음" % id)
		if rw.get("type") == "upgrade" and not upgrades.has(rw.get("upgrade", "")):
			errors.append("npc %s: 보상 업그레이드 없음" % id)
