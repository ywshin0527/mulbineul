extends Node
## 플레이어 설정 (오토로드 이름: Settings): 볼륨, 마우스 감도, 전체화면, 튜토리얼 본 여부.
## 게임 저장과 별개로 user://settings.json 에 저장한다 (새 게임을 해도 유지).

const PATH := "user://settings.json"

var music_volume := 0.7          # 0~1
var sfx_volume := 0.8
var mouse_mult := 1.0            # 마우스 감도 배율 0.3~2.0
var fullscreen := false
var seen: Dictionary = {}        # 튜토리얼 키 -> true


func _ready() -> void:
	_ensure_bus("Music")
	_ensure_bus("SFX")
	load_settings()
	apply()


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")


func apply() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(music_volume, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sfx_volume, 0.0001)))
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)


## 튜토리얼을 처음 보는지 확인하고 본 것으로 기록
func first_time(key: String) -> bool:
	if seen.get(key, false):
		return false
	seen[key] = true
	save_settings()
	return true


func save_settings() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"music_volume": music_volume, "sfx_volume": sfx_volume,
		"mouse_mult": mouse_mult, "fullscreen": fullscreen, "seen": seen,
	}, "\t"))


func load_settings() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return
	music_volume = clampf(float(d.get("music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(d.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	mouse_mult = clampf(float(d.get("mouse_mult", mouse_mult)), 0.3, 2.0)
	fullscreen = bool(d.get("fullscreen", fullscreen))
	seen = d.get("seen", {})
