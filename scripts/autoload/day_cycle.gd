extends Node
## 하루 사이클 전환. 오토로드 이름: DayCycle
## 아침 잠수(ocean) → 저녁 준비(menu_board) → 밤 영업(restaurant) → 정산(settlement) → 다음 날
## active == false 이면 각 씬을 단독 테스트 중이라는 뜻(시작 화면의 개발용 버튼).

const SCENES := {
	"menu": "res://scenes/main.tscn",
	"morning": "res://scenes/ocean/ocean.tscn",
	"prep": "res://scenes/ui/menu_board.tscn",
	"night": "res://scenes/restaurant/restaurant.tscn",
	"settlement": "res://scenes/ui/settlement.tscn",
	"contest": "res://scenes/ui/contest.tscn",
}

var active := false


func new_game() -> void:
	GameState.reset()
	GameState.save_game()
	active = true
	go("morning")


func continue_game() -> bool:
	if not GameState.load_game():
		return false
	active = true
	go("morning")
	return true


## 단독 테스트용으로 씬 하나만 연다
func test_scene(phase: String) -> void:
	active = false
	go(phase)


func go(phase: String) -> void:
	var card := ""
	if active:
		match phase:
			"morning":
				card = "Day %d · 아침" % GameState.day
			"night":
				card = "Day %d · 밤 영업" % GameState.day
			"contest":
				card = "바다 축제 요리 대회"
	var overlay = get_node_or_null("/root/Overlay")
	if overlay == null:
		get_tree().change_scene_to_file(SCENES[phase])
		return
	if card != "":
		overlay.call_deferred("title_card", card)
	overlay.change_scene(SCENES[phase])


func quit_to_menu() -> void:
	active = false
	go("menu")
