extends Node
# 所有音乐与音效的统一入口。
# 短音效用 playback_type = 0（默认：桌面 Stream / Web Sample），
# 长音乐固定 Stream，避免把整首曲子解码进内存。

@onready var bgm: AudioStreamPlayer = $BGMPlayer
@onready var intro_bgm: AudioStreamPlayer = $IntroBGMPlayer
@onready var outro_bgm: AudioStreamPlayer = $OutroBGMPlayer
@onready var collect_sound: AudioStreamPlayer = $CollectSound
@onready var word_voice: AudioStreamPlayer = $WordVoice
@onready var cheer_sound: AudioStreamPlayer = $CheerSound
@onready var ready_go_sound: AudioStreamPlayer = $ReadyGoSound
@onready var warning_sound: AudioStreamPlayer = $WarningSound
@onready var dirty_sound: AudioStreamPlayer = $DirtySound

var _voice_timer: Timer


func _ready() -> void:
	_voice_timer = Timer.new()
	_voice_timer.wait_time = 0.35
	_voice_timer.one_shot = true
	_voice_timer.timeout.connect(_on_word_voice_timeout)
	add_child(_voice_timer)


func play_bgm() -> void:
	if not bgm.playing:
		bgm.play()


func stop_bgm() -> void:
	bgm.stop()


func play_intro_bgm() -> void:
	intro_bgm.volume_db = 0.0
	if not intro_bgm.playing:
		intro_bgm.play()


# Web 端自动播放被拦截时，首次用户手势后调用补播
func ensure_intro_bgm() -> void:
	if not intro_bgm.playing:
		play_intro_bgm()


func stop_intro_bgm(fade: bool = true) -> void:
	if not fade:
		intro_bgm.stop()
		return
	var tween = create_tween()
	tween.tween_property(intro_bgm, "volume_db", -40.0, 0.35)
	tween.tween_callback(intro_bgm.stop)


func play_outro_bgm() -> void:
	outro_bgm.volume_db = 0.0
	# 结算音乐循环播放，歌词按播放位置跟着循环，不会出现音乐停了字幕还在走
	if outro_bgm.stream is AudioStreamOggVorbis:
		outro_bgm.stream.loop = true
	elif outro_bgm.stream is AudioStreamWAV:
		outro_bgm.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	outro_bgm.play()


func stop_outro_bgm() -> void:
	outro_bgm.stop()


# 连击升调：1.8 秒内连续吃到就逐级升高，最多 6 级
func play_collect(combo_count: int) -> void:
	collect_sound.pitch_scale = 1.0 + combo_count * 0.08
	collect_sound.play()


func play_dirty() -> void:
	dirty_sound.play()


func play_cheer() -> void:
	cheer_sound.play()


func play_ready_go() -> void:
	ready_go_sound.play()


func play_warning() -> void:
	warning_sound.play()


func stop_warning() -> void:
	warning_sound.stop()


# 连吃时不播报，停下 0.35 秒后说一次 "water"
func schedule_word_voice() -> void:
	_voice_timer.start()


func _on_word_voice_timeout() -> void:
	if not word_voice.playing:
		word_voice.play()


# 切后台时统一暂停/恢复声音（剧情配音在 StoryIntroPanel 里，由 Main 单独处理）
func set_streams_paused(paused: bool) -> void:
	for player in [bgm, intro_bgm, outro_bgm, collect_sound, word_voice, cheer_sound, ready_go_sound, warning_sound, dirty_sound]:
		player.stream_paused = paused


# 家长静音开关：直接静音 Master 总线，音乐、音效、配音一起生效
func set_muted(muted: bool) -> void:
	AudioServer.set_bus_mute(0, muted)


func is_muted() -> bool:
	return AudioServer.is_bus_mute(0)
