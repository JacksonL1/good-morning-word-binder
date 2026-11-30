extends Node2D
# 游戏主控：流程状态机、计时、泡泡生成、计分与惩罚。
# UI 拆在 ui/ 下（HUD / 开场 / 剧情 / 结算 / 飘字），音效统一走 systems/audio_director.gd。

enum State { INTRO, STORY, COUNTDOWN, PLAYING, CLEAR, OUTRO }
var state: State = State.INTRO

# 只有 PLAYING 才计时、才响应泡泡点击；Bubble.gd 也读这个属性
var is_game_over: bool:
	get:
		return state != State.PLAYING

const LEVEL_TIME_LIMIT: float = 50.0 # 50 秒校车发车
const MAX_BUBBLES: int = 12 # 同屏泡泡上限，避免太乱点不到

@export var clean_bubble_tex: Texture2D
@export var dirty_bubble_textures: Array[Texture2D] = []

@onready var player = $Player
@onready var hud = $HUD
@onready var intro_overlay = $Screens/IntroOverlay
@onready var story_panel = $Screens/StoryIntroPanel
@onready var outro_overlay = $Screens/OutroOverlay
@onready var audio = $AudioDirector

var bubble_scene = preload("res://scenes/bubble/Bubble.tscn")
var star_burst_scene = preload("res://scenes/effects/StarBurst.tscn")
var floating_text_scene = preload("res://ui/floating_text.tscn")

var score: int = 0
var last_is_new_record: bool = false
var elapsed_time: float = 0.0
var combo_count: int = 0
var last_collect_time: float = 0.0
var is_stunned: bool = false
var warning_triggered: bool = false
var dialogue_index: int = 0
var last_dialogue_advance_ms: int = 0 # 触屏会同时派发 touch 与模拟鼠标事件，用于去抖
var _audio_unlocked: bool = false
var bubble_spawn_timer: Timer


func _ready() -> void:
	get_viewport().physics_object_picking_sort = true
	get_viewport().physics_object_picking_first_only = true

	hud.reset(LEVEL_TIME_LIMIT)
	elapsed_time = 0.0

	bubble_spawn_timer = Timer.new()
	bubble_spawn_timer.one_shot = true
	bubble_spawn_timer.timeout.connect(_spawn_bubble_loop)
	add_child(bubble_spawn_timer)

	# 结算歌词要跟着音乐走，把播放器交给结算界面
	outro_overlay.music_player = audio.outro_bgm

	intro_overlay.start_pressed.connect(_on_intro_start_pressed)
	outro_overlay.replay_pressed.connect(_on_replay_button_pressed)
	outro_overlay.next_pressed.connect(_on_next_button_pressed)
	hud.resume_requested.connect(resume_game)
	hud.mute_toggled.connect(_on_mute_toggled)

	# 首次进游戏播开场，重玩直接倒计时（看过会写进存档，刷新页面也记得）
	if not Global.has_played_intro:
		Global.mark_intro_played()
		start_intro_slideshow()
	else:
		start_countdown()


func _process(delta: float) -> void:
	if is_game_over:
		return

	elapsed_time += delta
	# 最后 10 秒只播一次提示音，HUD 自己负责颠簸与闪红
	if hud.update_timer(elapsed_time, LEVEL_TIME_LIMIT) and not warning_triggered:
		warning_triggered = true
		audio.play_warning()

	if elapsed_time >= LEVEL_TIME_LIMIT:
		level_clear()


# ---------- 开场 / 剧情 / 倒计时 ----------

func start_intro_slideshow() -> void:
	state = State.INTRO
	player.process_mode = Node.PROCESS_MODE_DISABLED
	audio.play_intro_bgm()
	intro_overlay.open()


func _on_intro_start_pressed() -> void:
	audio.stop_intro_bgm()
	await intro_overlay.close()
	if not Global.has_played_story:
		Global.mark_story_played()
		start_story_intro()
	else:
		start_countdown()


func start_story_intro() -> void:
	state = State.STORY
	player.hide()
	dialogue_index = 0
	story_panel.open()
	_show_current_dialogue()


func _show_current_dialogue() -> void:
	story_panel.show_dialogue(dialogue_index)
	# 配音期间不叠加跳跃音效
	player.jump_happy(false)


func start_countdown() -> void:
	state = State.COUNTDOWN
	audio.play_ready_go()
	await hud.play_countdown()
	player.show()
	start_game()


func start_game() -> void:
	state = State.PLAYING
	player.process_mode = Node.PROCESS_MODE_INHERIT
	audio.stop_intro_bgm(false)
	audio.play_bgm()
	for i in range(3):
		_spawn_one_bubble(false, 1.0)
	_spawn_bubble_loop()


# 用 _input 而不是 _unhandled_input：全屏 Control 会消费鼠标与触摸事件，
# _unhandled_input 在触屏设备上收不到，会卡在剧情页
func _input(event: InputEvent) -> void:
	var is_tap = (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey) and event.is_pressed()
	if not is_tap:
		return

	# Web 端需要首次用户手势后才允许出声
	if not _audio_unlocked:
		_audio_unlocked = true
		if state == State.INTRO:
			audio.ensure_intro_bgm()

	if state == State.STORY:
		# 不去抖的话，一次触屏会跳两句台词
		var now = Time.get_ticks_msec()
		if now - last_dialogue_advance_ms < 250:
			return
		last_dialogue_advance_ms = now
		dialogue_index += 1
		if dialogue_index < story_panel.dialogue_count:
			_show_current_dialogue()
		else:
			story_panel.close()
			start_countdown()


# ---------- 通关与结算 ----------

func level_clear() -> void:
	if is_game_over:
		return
	state = State.CLEAR
	bubble_spawn_timer.stop()
	audio.stop_warning()
	audio.stop_bgm()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().call_group("bubbles", "queue_free")

	audio.play_cheer()
	last_is_new_record = Global.update_best_score(score)
	hud.show_celebration(score, Global.best_score, last_is_new_record)

	# 咕噜原地开心连跳两下
	var p_tween = create_tween()
	var start_y = player.position.y
	for i in range(2):
		p_tween.tween_property(player, "position:y", start_y - 60, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		p_tween.tween_property(player, "position:y", start_y, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# 屏幕各处连续炸开星星礼花（按视口比例取点）
	var screen_size = get_viewport_rect().size
	for i in range(6):
		var burst = star_burst_scene.instantiate()
		burst.position = Vector2(
			randf_range(screen_size.x * 0.15, screen_size.x * 0.85),
			randf_range(screen_size.y * 0.2, screen_size.y * 0.7)
		)
		add_child(burst)
		await get_tree().create_timer(0.25).timeout

	await get_tree().create_timer(1.0).timeout
	hud.hide_celebration()
	start_outro_slideshow()


func start_outro_slideshow() -> void:
	state = State.OUTRO
	audio.play_outro_bgm()
	outro_overlay.open(score, Global.best_score, last_is_new_record)


func _on_replay_button_pressed() -> void:
	outro_overlay.close()
	audio.stop_outro_bgm()
	get_tree().call_deferred("reload_current_scene")


func _on_next_button_pressed() -> void:
	outro_overlay.show_next_tip()


# ---------- 切后台暂停 / 静音 ----------

func _notification(what: int) -> void:
	# 切到别的窗口或浏览器标签页时自动暂停，避免孩子切回来就直接结束
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pause_game()


func pause_game() -> void:
	if state != State.PLAYING or get_tree().paused:
		return
	get_tree().paused = true
	hud.show_pause(true)
	audio.set_streams_paused(true)


func resume_game() -> void:
	if not get_tree().paused:
		return
	get_tree().paused = false
	hud.show_pause(false)
	audio.set_streams_paused(false)


func _on_mute_toggled(muted: bool) -> void:
	audio.set_muted(muted)


# ---------- 计分与惩罚 ----------

func add_score(_item_pos: Vector2) -> void:
	if is_game_over:
		return

	score += 1
	hud.set_score(score)
	hud.bounce_score()
	player.jump_happy()

	# 连击升调
	var now = Time.get_ticks_msec() / 1000.0
	if now - last_collect_time < 1.8:
		combo_count = min(combo_count + 1, 6)
	else:
		combo_count = 0
	last_collect_time = now

	audio.play_collect(combo_count)
	audio.schedule_word_voice()


func on_bubble_popped(bubble: Area2D) -> void:
	if is_stunned:
		return # 晕眩期间忽略一切点击

	var burst = star_burst_scene.instantiate()
	burst.position = bubble.position
	add_child(burst)

	if bubble.is_dirty:
		_trigger_dirty_penalty(bubble.position)
	else:
		add_score(bubble.position)


func _trigger_dirty_penalty(pos: Vector2) -> void:
	is_stunned = true

	score = max(0, score - 1) # 扣分但不出现负数
	hud.set_score(score)
	hud.flash_score_penalty()
	audio.play_dirty()

	# 红色 -1 从被点中的泡泡位置升起
	var floating = floating_text_scene.instantiate()
	floating.position = pos
	add_child(floating)
	floating.show_text("-1", Color(1.0, 0.32, 0.3))

	# 受伤表情 + 左右抖动
	player.hurt()
	var p_tween = create_tween()
	var orig_x = player.position.x
	for i in range(3):
		p_tween.tween_property(player, "position:x", orig_x - 10, 0.06)
		p_tween.tween_property(player, "position:x", orig_x + 10, 0.06)
	p_tween.tween_property(player, "position:x", orig_x, 0.06)

	await get_tree().create_timer(1.2).timeout
	if not is_game_over:
		is_stunned = false
		player.recover()


# ---------- 泡泡生成 ----------

func _spawn_bubble_loop() -> void:
	if is_game_over:
		return

	var difficulty = clamp(elapsed_time / LEVEL_TIME_LIMIT, 0.0, 1.0)
	var speed_mult = lerp(1.0, 1.8, difficulty) # 速度逐渐加快
	var dirty_chance = lerp(0.15, 0.45, difficulty) # 脏水概率逐渐提高
	var next_wait = lerp(1.2, 0.55, difficulty) # 生成间隔逐渐缩短

	if get_tree().get_nodes_in_group("bubbles").size() < MAX_BUBBLES:
		var is_dirty = (dirty_bubble_textures.size() > 0) and (randf() < dirty_chance)
		_spawn_one_bubble(is_dirty, speed_mult)

	bubble_spawn_timer.start(next_wait)


func _spawn_one_bubble(is_dirty: bool, speed_mult: float) -> void:
	var b = bubble_scene.instantiate()
	b.add_to_group("bubbles")
	var screen = get_viewport_rect().size

	# 0左、1右、2上、3下，从四条边随机飞入
	var side = randi() % 4
	var start_pos = Vector2.ZERO
	match side:
		0: start_pos = Vector2(-60, randf_range(120, screen.y - 80))
		1: start_pos = Vector2(screen.x + 60, randf_range(120, screen.y - 80))
		2: start_pos = Vector2(randf_range(80, screen.x - 80), -60)
		3: start_pos = Vector2(randf_range(80, screen.x - 80), screen.y + 60)

	# 瞄准屏幕中部，保证泡泡一定穿过屏幕
	var target_pos = Vector2(
		randf_range(screen.x * 0.25, screen.x * 0.75),
		randf_range(screen.y * 0.25, screen.y * 0.75)
	)
	var move_dir = (target_pos - start_pos).normalized()

	b.position = start_pos
	var tex = dirty_bubble_textures.pick_random() if is_dirty else clean_bubble_tex
	add_child(b)
	b.setup(tex, is_dirty, speed_mult, move_dir)
