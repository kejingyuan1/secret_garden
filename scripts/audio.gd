extends Node
## 音频：全部原创合成素材（tools/make_audio.py 生成 OGG，无第三方音频版权）。
## 重要：不用 AudioStreamWAV 循环（实测 Android AudioTrack 线程会崩溃）；
## BGM 通过 finished 信号重新播放实现循环，SFX 为一次性 OGG 播放。

var streams: Dictionary = {}
var sfx: AudioStreamPlayer
var music: AudioStreamPlayer
var enabled: bool = true


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--silent")
	sfx = AudioStreamPlayer.new()
	sfx.volume_db = -4.0
	add_child(sfx)
	music = AudioStreamPlayer.new()
	music.volume_db = -14.0
	add_child(music)
	streams = {
		"click": preload("res://assets/audio/click.ogg"),
		"plant": preload("res://assets/audio/plant.ogg"),
		"drop": preload("res://assets/audio/drop.ogg"),
		"harvest": preload("res://assets/audio/harvest.ogg"),
		"feed": preload("res://assets/audio/feed.ogg"),
		"chime": preload("res://assets/audio/chime.ogg"),
		"deny": preload("res://assets/audio/deny.ogg"),
		"door": preload("res://assets/audio/door.ogg"),
	}
	if enabled:
		music.stream = preload("res://assets/audio/pastoral.ogg")
		music.finished.connect(_on_music_finished)
		music.play()


func _on_music_finished() -> void:
	if enabled:
		music.play()


func play(sound: String) -> void:
	if not enabled:
		return
	if streams.has(sound):
		sfx.stop()
		sfx.stream = streams[sound]
		sfx.play()
