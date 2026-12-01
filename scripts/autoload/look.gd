extends Node
## 보이는 것 담당 (오토로드 이름: Look): 전역 UI 테마, 툰 셰이딩 재질, 물속 물결 빛 셰이더.
## 폰트는 둥근 계열 시스템 폰트를 우선 찾고, 없으면 기본 폰트로 떨어진다.

const CREAM := Color("fbf3e4")
const BROWN := Color("5b3a29")
const ORANGE := Color("f4a259")
const SEA := Color("2e86ab")

const CAUSTICS_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_toon;
uniform vec4 base_color : source_color = vec4(0.85, 0.76, 0.56, 1.0);
uniform float strength = 0.35;
uniform float scale = 0.35;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float wave(vec2 p, float t) {
	return sin(p.x + t) * sin(p.y * 1.3 - t * 0.8) + sin((p.x + p.y) * 0.7 + t * 1.2);
}
void fragment() {
	vec2 p = world_pos.xz * scale;
	float t = TIME * 0.8;
	float c = abs(wave(p, t) + wave(p * 1.7 + 3.1, -t * 0.7));
	c = pow(clamp(1.0 - c * 0.5, 0.0, 1.0), 6.0);
	// 깊을수록 물결 빛이 약해진다
	float depth_fade = clamp(1.0 + world_pos.y / 60.0, 0.0, 1.0);
	ALBEDO = base_color.rgb + vec3(0.8, 0.95, 1.0) * c * strength * depth_fade;
}
"""

var theme: Theme
var _caustics: Shader


func _ready() -> void:
	theme = _make_theme()
	get_tree().root.theme = theme
	_caustics = Shader.new()
	_caustics.code = CAUSTICS_SHADER


## 툰 셰이딩 단색 재질 (로우폴리 + 툰)
static func mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


## 바닥용 물결 빛(코스틱) 재질
func caustics(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _caustics
	m.set_shader_parameter("base_color", color)
	return m


func _make_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Jua", "NanumSquareRound", "Nanum Gothic", "Apple SD Gothic Neo", "Malgun Gothic", "Noto Sans CJK KR", "Noto Sans KR"])
	t.default_font = font
	t.default_font_size = 18

	var panel := _box(Color(0.16, 0.1, 0.07, 0.88), 12)
	panel.border_color = Color(0.96, 0.64, 0.35, 0.6)
	panel.set_border_width_all(2)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	t.set_stylebox("normal", "Button", _box(Color("8a5a3b"), 10))
	t.set_stylebox("hover", "Button", _box(Color("a8714b"), 10))
	t.set_stylebox("pressed", "Button", _box(Color("d98c4a"), 10))
	t.set_stylebox("disabled", "Button", _box(Color(0.35, 0.3, 0.27, 0.7), 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.45))
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_color", "CheckBox", CREAM)

	var bar_bg := _box(Color(0, 0, 0, 0.4), 6)
	var bar_fill := _box(Color("4cd3a5"), 6)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	return t


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.content_margin_left = 12
	b.content_margin_right = 12
	b.content_margin_top = 6
	b.content_margin_bottom = 6
	return b
