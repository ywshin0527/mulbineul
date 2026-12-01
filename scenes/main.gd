extends Control
## M0 확인용 시작 화면: 데이터 로딩 결과를 보여준다.

@onready var label: Label = $Label


func _ready() -> void:
	var db = get_node("/root/DataDB")
	var lines := PackedStringArray([
		"물비늘 식당 — M0",
		"구역 %d · 물고기 %d · 레시피 %d · 손님 %d · 업그레이드 %d" % [
			db.zones.size(), db.fish.size(), db.recipes.size(),
			db.customers.size(), db.upgrades.size()],
	])
	if db.errors.is_empty():
		lines.append("데이터 검증: OK")
	else:
		lines.append("데이터 오류 %d건:" % db.errors.size())
		lines.append_array(db.errors)
	label.text = "\n".join(lines)
