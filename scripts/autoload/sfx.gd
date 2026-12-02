extends Node
## 효과음·배경음 (오토로드 이름: Sfx). 음원 파일 없이 시작할 때 코드로 합성한다.
## Sfx.play("perfect") — 한 번 재생, Sfx.loop("bgm", "bgm_night") / Sfx.stop("bgm") — 반복 재생.
## 합성음은 M5 임시 사운드. 나중에 같은 이름으로 실제 음원(.ogg)으로 바꿔 끼우면 된다.

const RATE := 22050
const POOL := 8

var streams: Dictionary = {}
var _pool: Array = []
var _next := 0
var _loops: Dictionary = {}      # key -> AudioStreamPlayer
var _pending: Dictionary = {}    # 아직 합성 중인 소리를 loop() 했을 때: key -> [sound, volume_db]
var ready_all := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_short()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_build_long()   # 배경음 등 긴 소리는 여러 프레임에 나눠 합성 (웹에서 시작 시 멈춤 방지)


func play(sound: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % POOL
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func loop(key: String, sound: String, volume_db: float = -14.0) -> void:
	if not streams.has(sound):
		_pending[key] = [sound, volume_db]
		return
	_pending.erase(key)
	var p: AudioStreamPlayer = _loops.get(key)
	if p == null:
		p = AudioStreamPlayer.new()
		p.bus = "Music" if key == "bgm" else "SFX"
		add_child(p)
		_loops[key] = p
	if p.stream == streams[sound] and p.playing:
		p.volume_db = volume_db
		return
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.play()


func stop(key: String) -> void:
	_pending.erase(key)
	var p: AudioStreamPlayer = _loops.get(key)
	if p != null:
		p.stop()


func stop_all_loops() -> void:
	for k in _loops:
		_loops[k].stop()


# --- 합성 ---------------------------------------------------------------------

func _build_short() -> void:
	streams["perfect"] = _wav(_notes([1047.0, 1319.0, 1568.0], 0.07, 0.25, 0.35))
	streams["good"] = _wav(_notes([880.0, 1047.0], 0.07, 0.2, 0.3))
	streams["bad"] = _wav(_sweep(300.0, 140.0, 0.3, 0.35, true))
	streams["coin"] = _wav(_notes([1568.0, 2093.0], 0.06, 0.18, 0.3))
	streams["pickup"] = _wav(_sweep(500.0, 900.0, 0.12, 0.3, false))
	streams["bubble"] = _wav(_sweep(300.0, 1200.0, 0.15, 0.25, false))
	streams["splash"] = _wav(_noise(0.4, 0.5, 2500.0, 0.0))
	streams["hurt"] = _wav(_sweep(220.0, 80.0, 0.4, 0.5, true))
	streams["fire"] = _wav(_alarm(1.2))
	streams["angry"] = _wav(_sweep(400.0, 200.0, 0.5, 0.35, true))
	streams["heartbeat"] = _wav(_heartbeat(), true)


func _build_long() -> void:
	await get_tree().process_frame
	_add_long("sizzle", await _sizzle(2.0))
	_add_long("ocean", await _noise_async(4.0, 0.25, 350.0, 0.25))
	_add_long("bgm_day", await _bgm_day())
	_add_long("bgm_night", await _bgm_night())
	ready_all = true


func _add_long(sound: String, samples: PackedFloat32Array) -> void:
	streams[sound] = _wav(samples, true)
	for key in _pending.keys():
		if _pending[key][0] == sound:
			loop(key, sound, float(_pending[key][1]))


## 합성 루프 중간중간 프레임을 양보한다
func _yield(i: int) -> void:
	if i % 6000 == 0:
		await get_tree().process_frame


func _noise_async(dur: float, amp: float, cutoff: float, lfo: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := clampf(TAU * cutoff / RATE, 0.0, 1.0)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		await _yield(i)
		y += a * (rng.randf_range(-1.0, 1.0) - y)
		var t := float(i) / RATE
		out[i] = y * amp * (0.6 + 0.4 * sin(TAU * lfo * t)) * 3.0
	return out


func _wav(samples: PackedFloat32Array, looped: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## 짧은 음을 차례로 (아르페지오)
func _notes(freqs: Array, gap: float, tail: float, amp: float) -> PackedFloat32Array:
	var total := int((gap * freqs.size() + tail) * RATE)
	var out := PackedFloat32Array()
	out.resize(total)
	for n in freqs.size():
		var start := int(n * gap * RATE)
		var f := float(freqs[n])
		for i in range(start, total):
			var t := float(i - start) / RATE
			out[i] += sin(TAU * f * t) * exp(-t * 9.0) * amp
	return out


func _sweep(f0: float, f1: float, dur: float, amp: float, square: bool) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var k := float(i) / n
		phase += TAU * lerpf(f0, f1, k) / RATE
		var v := sin(phase)
		if square:
			v = signf(v) * 0.6
		out[i] = v * amp * (1.0 - k) * minf(1.0, i / 200.0)
	return out


## 저역 통과한 잡음 (cutoff Hz). lfo > 0 이면 천천히 출렁임.
func _noise(dur: float, amp: float, cutoff: float, lfo: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := clampf(TAU * cutoff / RATE, 0.0, 1.0)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		y += a * (rng.randf_range(-1.0, 1.0) - y)
		var t := float(i) / RATE
		var env := 1.0
		if lfo > 0.0:
			env = 0.6 + 0.4 * sin(TAU * lfo * t)   # 4초에 한 번 = 루프 이음매가 자연스럽다
		else:
			env = exp(-t * 6.0)
		out[i] = y * amp * env * 3.0
	return out


func _sizzle(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var prev := 0.0
	for i in n:
		await _yield(i)
		var w := rng.randf_range(-1.0, 1.0)
		var hp := w - prev          # 고역 통과 → 지글지글
		prev = w
		var crackle := 1.0 if rng.randf() < 0.002 else 0.0
		out[i] = hp * 0.12 + crackle * rng.randf_range(-0.5, 0.5)
	return out


func _heartbeat() -> PackedFloat32Array:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	for beat in [0.0, 0.22]:
		var s := int(beat * RATE)
		for i in range(s, mini(n, s + int(0.15 * RATE))):
			var t := float(i - s) / RATE
			out[i] += sin(TAU * 55.0 * t) * exp(-t * 25.0) * 0.8
	return out


func _alarm(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var f := 880.0 if int(t * 6.0) % 2 == 0 else 660.0
		out[i] = signf(sin(TAU * f * t)) * 0.15 * (1.0 - t / dur)
	return out


## 낮: 부드러운 펜타토닉 아르페지오 (8초)
func _bgm_day() -> PackedFloat32Array:
	var n := 8 * RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]
	var pattern := [0, 2, 4, 3, 1, 3, 5, 2, 0, 4, 3, 1, 2, 4, 5, 3]
	var step := 0.5
	for k in pattern.size():
		var f: float = notes[pattern[k]]
		var s := int(k * step * RATE)
		await get_tree().process_frame
		for i in range(s, mini(n, s + int(1.2 * RATE))):
			var t := float(i - s) / RATE
			out[i] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-t * 3.0) * 0.08
	# 루프 끝에서 넘치는 꼬리를 앞으로 접지 않으려 마지막 음은 짧게 둔다
	return out


## 밤: 기타 느낌(카플러스-스트롱) 코드 아르페지오 (8초)
func _bgm_night() -> PackedFloat32Array:
	var n := 8 * RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var chords := [[196.0, 246.94, 293.66, 392.0], [174.61, 220.0, 261.63, 349.23], [164.81, 196.0, 246.94, 329.63], [174.61, 220.0, 261.63, 349.23]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for c in chords.size():
		for k in 4:
			var f: float = chords[c][k]
			var start := int((c * 2.0 + k * 0.25) * RATE)
			var period := int(RATE / f)
			var buf := PackedFloat32Array()
			buf.resize(period)
			for j in period:
				buf[j] = rng.randf_range(-1.0, 1.0)
			var idx := 0
			await get_tree().process_frame
			for i in range(start, mini(n, start + int(1.3 * RATE))):
				var nxt := (idx + 1) % period
				var v := 0.497 * (buf[idx] + buf[nxt])
				buf[idx] = v
				idx = nxt
				out[i] += v * 0.12
	return out
