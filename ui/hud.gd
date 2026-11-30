extends CanvasLayer
# HUD：计分板、校车倒计时进度条、开场倒数、通关横幅、静音开关、暂停遮罩。
# 只负责显示，不持有游戏规则。hud.tscn 里 process_mode = ALWAYS，
# 所以游戏暂停时「继续」和「静音」仍然可以点。

signal resume_requested
signal mute_toggled(muted: bool)

@onready var score_board: PanelContainer = $ScoreBoard
@onready var score_label: Label = $ScoreBoard/HBoxContainer/ScoreLabel
@onready var bus_timer_bar: ProgressBar = $BusTimerBar
@onready var bus_icon: TextureRect = $BusTimerBar/BusIcon
@onready var countdown_label: Label = $CountdownLabel
@onready var banner: Label = $CelebrationLabel
@onready var paused_overlay: Control = $PausedOverlay
@onready var sound_button: Button = $SoundButton

var _muted: bool = false


func _ready() -> void:
	countdown_label.hide()
	banner.hide()
	paused_overlay.hide()
	$PausedOverlay/Center/VBox/ContinueButton.pressed.connect(func(): resume_requested.emit())
	sound_button.pressed.connect(_on_sound_button_pressed)


func reset(level_time: float) -> void:
	set_score(0)
	bus_timer_bar.max_value = level_time
	bus_timer_bar.value = 0.0
	bus_timer_bar.self_modulate = Color.WHITE
	show_pause(false)


func set_score(value: int) -> void:
	score_label.text = str(value)


# 吃到清水时计分板 Q 弹一下
func bounce_score() -> void:
	score_board.pivot_offset = score_board.size / 2.0
	var tween = create_tween()
	tween.tween_property(score_board, "scale", Vector2(1.18, 1.18), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(score_board, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


# 点到脏水时计分板闪红
func flash_score_penalty() -> void:
	score_board.modulate = Color(1.0, 0.45, 0.45)
	var tween = create_tween()
	tween.tween_property(score_board, "modulate", Color.WHITE, 0.4)


# 每帧由 Main 调用，返回是否已进入最后 10 秒（供 Main 决定要不要播提示音）
func update_timer(elapsed: float, limit: float) -> bool:
	bus_timer_bar.value = elapsed
	var progress = clamp(elapsed / limit, 0.0, 1.0)
	bus_icon.position.x = progress * bus_timer_bar.size.x - (bus_icon.size.x / 2.0)

	if limit - elapsed > 10.0:
		return false

	# 校车颠簸 + 进度条呼吸闪红
	bus_icon.position.y = -14.0 + sin(elapsed * 28.0) * 3.0
	var flash = (sin(elapsed * 12.0) + 1.0) * 0.5
	bus_timer_bar.self_modulate = Color(1.0, 0.25, 0.25).lerp(Color(1.0, 0.75, 0.75), flash)
	return true


# 3 / 2 / 1 / GO!，播完自动隐藏
func play_countdown() -> void:
	countdown_label.show()
	for text in ["3", "2", "1", "GO!"]:
		countdown_label.text = text
		countdown_label.pivot_offset = countdown_label.size / 2.0
		countdown_label.scale = Vector2(0.3, 0.3)
		var tween = create_tween()
		tween.tween_property(countdown_label, "scale", Vector2(1.2, 1.2), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(countdown_label, "scale", Vector2.ONE, 0.15)
		await get_tree().create_timer(0.8).timeout
	countdown_label.hide()


func show_celebration(score: int, best: int, is_new_record: bool) -> void:
	if is_new_record and score > 0:
		banner.text = "NEW BEST!\nYou got " + str(score) + " drops!"
	else:
		banner.text = "Great Job! " + str(score) + " drops!\nBest: " + str(best)
	banner.pivot_offset = banner.size / 2.0
	banner.scale = Vector2(0.6, 0.6)
	banner.show()

	var tween = create_tween()
	tween.tween_property(banner, "scale", Vector2(1.15, 1.15), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.15)


func hide_celebration() -> void:
	banner.hide()


# ---------- 暂停与静音 ----------

func show_pause(visible: bool) -> void:
	paused_overlay.visible = visible


func is_pause_shown() -> bool:
	return paused_overlay.visible


func set_muted(muted: bool) -> void:
	_muted = muted
	sound_button.text = "Sound: Off" if muted else "Sound: On"


func _on_sound_button_pressed() -> void:
	set_muted(not _muted)
	mute_toggled.emit(_muted)
