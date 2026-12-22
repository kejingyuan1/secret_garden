extends Node
## 程序化合成音效（运行时生成 PCM，原创无版权问题）：
## 点击 / 播种 / 浇水 / 收获 / 投喂 / 报时 / 拒绝 / 开门 / 白天环境音（微风 + 鸟鸣）。

const RATE := 22050

var sfx: AudioStreamPlayer
var amb: AudioStreamPlayer
var streams: Dictionary = {}
var enabled: bool = true


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"
	sfx = AudioStreamPlayer.new()
	sfx.volume_db = -3.0
	add_child(sfx)
	amb = AudioStreamPlayer.new()
	amb.volume_db = -14.0
	add_child(amb)
	streams["click"] = _synth_click()
	streams["plant"] = _synth_plant()
	streams["drop"] = _synth_drop()
	streams["harvest"] = _synth_harvest()
	streams["feed"] = _synth_feed()
	streams["chime"] = _synth_chime()
	streams["deny"] = _synth_deny()
	streams["door"] = _synth_door()
	if enabled:
		amb.stream = _synth_ambient()
		amb.play()


func play(sound: String) -> void:
	if not enabled:
		return
	if streams.has(sound):
		sfx.stop()
		sfx.stream = streams[sound]
		sfx.play()


# ------------------------------------------------------------------ 基础

func _to_wav(s: PackedFloat32Array, looped := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


func _tone(s: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float, decay: float) -> void:
	var i0: int = int(start * RATE)
	var n: int = int(dur * RATE)
	for i in n:
		var idx: int = i0 + i
		if idx < 0 or idx >= s.size():
			break
		var tt: float = float(i) / RATE
		var u: float = float(i) / float(n)
		var f: float = f0 + (f1 - f0) * u
		var env: float = exp(-tt * decay) * minf(1.0, float(i) / 60.0)
		s[idx] += sin(TAU * f * tt) * env * amp


# ------------------------------------------------------------------ 各音效

func _synth_click() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.07))
	_tone(s, 0.0, 0.07, 1250.0, 850.0, 0.35, 65.0)
	return _to_wav(s)


func _synth_plant() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.16))
	_tone(s, 0.0, 0.16, 200.0, 110.0, 0.5, 26.0)
	_tone(s, 0.0, 0.05, 520.0, 300.0, 0.16, 50.0)
	return _to_wav(s)


func _synth_drop() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.24))
	_tone(s, 0.0, 0.24, 980.0, 380.0, 0.34, 11.0)
	_tone(s, 0.05, 0.16, 1400.0, 700.0, 0.12, 22.0)
	return _to_wav(s)


func _synth_harvest() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.62))
	_tone(s, 0.00, 0.22, 523.25, 523.25, 0.32, 10.0)
	_tone(s, 0.07, 0.22, 659.25, 659.25, 0.32, 10.0)
	_tone(s, 0.14, 0.42, 783.99, 783.99, 0.36, 8.0)
	_tone(s, 0.14, 0.42, 1567.98, 1567.98, 0.10, 12.0)
	return _to_wav(s)


func _synth_feed() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.34))
	_tone(s, 0.00, 0.09, 380.0, 780.0, 0.30, 8.0)
	_tone(s, 0.08, 0.09, 460.0, 920.0, 0.27, 8.0)
	_tone(s, 0.17, 0.12, 520.0, 1040.0, 0.25, 8.0)
	return _to_wav(s)


func _synth_chime() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.9))
	_tone(s, 0.0, 0.9, 880.0, 880.0, 0.26, 4.5)
	_tone(s, 0.0, 0.9, 1318.5, 1318.5, 0.12, 5.5)
	_tone(s, 0.22, 0.5, 1174.7, 1174.7, 0.12, 6.0)
	return _to_wav(s)


func _synth_deny() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.2))
	_tone(s, 0.0, 0.09, 190.0, 150.0, 0.30, 18.0)
	_tone(s, 0.1, 0.1, 160.0, 120.0, 0.26, 18.0)
	return _to_wav(s)


func _synth_door() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var n: int = int(RATE * 0.42)
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var lp := 0.0
	for i in n:
		var tt: float = float(i) / RATE
		var u: float = float(i) / float(n)
		var f: float = 190.0 - 95.0 * u + 14.0 * sin(tt * 34.0)
		lp = lp * 0.86 + rng.randf_range(-1.0, 1.0) * 0.14
		var env: float = sin(PI * u)
		s[i] = (sin(TAU * f * tt) * 0.28 + lp * 0.5) * env * 0.7
	return _to_wav(s)


func _synth_ambient() -> AudioStreamWAV:
	## 8 秒无缝循环：低频风声（低通噪声）+ 几声中频鸟鸣
	var dur := 8.0
	var n: int = int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	# 风：低通噪声，幅度缓慢起伏
	var lp := 0.0
	for i in n:
		var tt: float = float(i) / RATE
		lp = lp * 0.985 + rng.randf_range(-1.0, 1.0) * 0.015
		var lfo: float = 0.55 + 0.45 * sin(TAU * tt / dur * 2.0)
		s[i] = lp * 0.55 * lfo
	# 鸟鸣：每声 2-3 个快速啁啾
	var birds := [[0.7, 2500.0, 0.10], [1.6, 3100.0, 0.07], [1.78, 2900.0, 0.07], [3.4, 2300.0, 0.12],
		[5.2, 3400.0, 0.08], [5.38, 3200.0, 0.06], [6.6, 2600.0, 0.11], [6.76, 2800.0, 0.08]]
	for b in birds:
		var start: float = float(b[0])
		var f0: float = float(b[1])
		var d: float = float(b[2])
		var i0: int = int(start * RATE)
		var m: int = int(d * RATE)
		for i in m:
			var idx: int = i0 + i
			if idx < 0 or idx >= n:
				continue
			var u: float = float(i) / float(m)
			var f: float = f0 * (1.0 + 0.22 * sin(PI * u)) * (1.0 + 0.04 * sin(u * 40.0))
			var env: float = sin(PI * u)
			s[idx] += sin(TAU * f * float(i) / RATE) * env * 0.17
	return _to_wav(s, true)
