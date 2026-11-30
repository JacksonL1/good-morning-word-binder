extends Node2D
var combo_count: int = 0
var last_collect_time: float = 0.0
var voice_delay_timer: Timer
const LEVEL_TIME_LIMIT: float = 50.0 # 50 秒校车发车
var elapsed_time: float = 0.0
var _audio_unlocked: bool = false
var is_stunned: bool = false
var warning_triggered: bool = false

@export var clean_bubble_tex: Texture2D
@export var dirty_bubble_textures: Array[Texture2D] = []
@export var intro_slides: Array[Texture2D] = []
@export var outro_slides: Array[Texture2D] = []
@export var outro_lyrics: Array[String] = [] # 与上面的照片一一对应填歌词
@export var intro_dialogues: Array[String] = [
	"Hi! I'm Gulu! Good morning!",
	"The school bus is coming soon. Let's get ready for school!",
	"First, I'm thirsty! Tap the clean water bubbles, and watch out for dirty water!",
	"Ready? Let's find some water to drink!"
]
@export var intro_voices: Array[AudioStream] = [] # 可选：与上面台词一一对应的配音

@onready var story_panel = $CanvasLayer2/StoryIntroPanel
@onready var dialogue_label = $CanvasLayer2/StoryIntroPanel/SpeechBubble/DialogueLabel
@onready var story_voice = $CanvasLayer2/StoryIntroPanel/VoicePlayer
@onready var countdown_label = $CanvasLayer2/CountdownLabel
@onready var parallax_bg = $ParallaxBackground
@onready var score_board = $CanvasLayer/ScoreBoard
@onready var score_label = $CanvasLayer/ScoreBoard/HBoxContainer/ScoreLabel

@onready var bus_timer_bar = $CanvasLayer/BusTimerBar
@onready var bus_icon = $CanvasLayer/BusTimerBar/BusIcon
@onready var start_button = $CanvasLayer2/IntroOverlay/VBoxContainer/StartButton
@onready var intro_overlay = $CanvasLayer2/IntroOverlay
@onready var slide_image = $CanvasLayer2/IntroOverlay/SlideImage
@onready var outro_overlay = $CanvasLayer2/OutroOverlay
@onready var outro_slide_image = $CanvasLayer2/OutroOverlay/SlideImage
@onready var lyric_label = $CanvasLayer2/OutroOverlay/VBoxContainer/LyricLabel
@onready var tip_label = $CanvasLayer2/OutroOverlay/VBoxContainer/TipLabel

var current_slide_index: int = 0
var slide_timer: Timer
var current_outro_index: int = 0
var outro_slide_timer: Timer
var scroll_speed = 300.0
var score = 0
var star_burst_scene = preload("res://StarBurst.tscn")

var bubble_scene = preload("res://Bubble.tscn")
var is_game_over = false
var dialogue_index: int = 0
var is_in_story_intro: bool = false
var bubble_spawn_timer: Timer


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# 1. 先隐藏所有弹窗和遮罩
	get_viewport().physics_object_picking_sort = true
	get_viewport().physics_object_picking_first_only = true
	$CanvasLayer2/CelebrationLabel.hide()
	outro_overlay.hide()
	story_panel.hide()
	countdown_label.hide()
	# 2. 初始化文本与校车进度条
	score_label.text = "0"
	tip_label.text = ""
	bus_timer_bar.max_value = LEVEL_TIME_LIMIT
	bus_timer_bar.value = 0.0
	elapsed_time = 0.0
	
	# 3. 把所有计时器全部先创建好，再决定走哪个流程
	voice_delay_timer = Timer.new()
	voice_delay_timer.wait_time = 0.35
	voice_delay_timer.one_shot = true
	voice_delay_timer.timeout.connect(_play_word_voice)
	add_child(voice_delay_timer)
	
	slide_timer = Timer.new()
	slide_timer.wait_time = 3.5
	slide_timer.autostart = false
	slide_timer.timeout.connect(_next_slide)
	add_child(slide_timer)
	
	outro_slide_timer = Timer.new()
	outro_slide_timer.wait_time = 3.5
	outro_slide_timer.autostart = false
	outro_slide_timer.timeout.connect(_next_outro_slide)
	add_child(outro_slide_timer)
	
	bubble_spawn_timer = Timer.new()
	bubble_spawn_timer.one_shot = true
	bubble_spawn_timer.timeout.connect(_spawn_bubble_loop)
	add_child(bubble_spawn_timer)
	
	# 4. 最后再决定是播开场轮播，还是重玩直接进倒计时
	if not Global.has_played_intro:
		Global.has_played_intro = true
		start_intro_slideshow()
	else:
		intro_overlay.hide()
		start_countdown()

		
func _process(delta):
	if is_game_over: return
	
	elapsed_time += delta
	bus_timer_bar.value = elapsed_time
	
	# 让小校车图标精准跟着进度条前端跑
	var progress = clamp(elapsed_time / LEVEL_TIME_LIMIT, 0.0, 1.0)
	bus_icon.position.x = progress * bus_timer_bar.size.x - (bus_icon.size.x / 2.0)
	
	# 最后 10 秒：校车轻微颠簸，提醒宝宝“快发车啦！”
	if LEVEL_TIME_LIMIT - elapsed_time <= 10.0:
		bus_icon.position.y = -14.0 + sin(elapsed_time * 28.0) * 3.0
		
		# 进度条在红色与浅红之间呼吸闪烁
		var flash = (sin(elapsed_time * 12.0) + 1.0) * 0.5
		bus_timer_bar.self_modulate = Color(1.0, 0.25, 0.25).lerp(Color(1.0, 0.75, 0.75), flash)
		
		if not warning_triggered:
			warning_triggered = true
			if has_node("WarningSound"):
				$WarningSound.play()
	
	# 时间到，校车开走了！
	if elapsed_time >= LEVEL_TIME_LIMIT:
		level_clear()
		
func add_score(item_pos):
	if is_game_over: return
	
	score += 1
	score_label.text = str(score)
	$Player.jump_happy()
	# 1. 短音效：每次吃都立刻响，保留连击升调
	var now = Time.get_ticks_msec() / 1000.0
	if now - last_collect_time < 1.8:
		combo_count = min(combo_count + 1, 6)
	else:
		combo_count = 0
	last_collect_time = now
	
	$CollectSound.pitch_scale = 1.0 + combo_count * 0.08
	$CollectSound.play()
	
	# 2. 每次吃到都重置倒计时：还在连吃就不说话，一吃完立刻播报
	voice_delay_timer.start()
	
	# 计分板弹跳与星星爆炸（保留你原本的代码）
	score_board.pivot_offset = score_board.size / 2.0
	var tween = create_tween()
	tween.tween_property(score_board, "scale", Vector2(1.18, 1.18), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(score_board, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func level_clear():
	if has_node("WarningSound"):
		$WarningSound.stop()
	if is_game_over: return
	is_game_over = true
	bubble_spawn_timer.stop()
	$BGMPlayer.stop()
	$Player.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().call_group("bubbles", "queue_free")
	
	# 1. 播放欢呼音效
	if has_node("CheerSound"):
		$CheerSound.play()
	var is_new_record = Global.update_best_score(score)
	# 2. 弹出大号庆祝横幅（Q 弹放大）
	var banner = $CanvasLayer2/CelebrationLabel
	if is_new_record and score > 0:
		banner.text = "NEW BEST!\nYou got " + str(score) + " drops!"
	else:
		banner.text = "Great Job! " + str(score) + " drops!\nBest: " + str(Global.best_score)
	banner.show()
	
	var b_tween = create_tween()
	b_tween.tween_property(banner, "scale", Vector2(1.15, 1.15), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b_tween.tween_property(banner, "scale", Vector2(1.0, 1.0), 0.15)
	
	# 3. 咕噜原地开心连跳两下
	var p_tween = create_tween()
	var start_y = $Player.position.y
	for i in range(2):
		p_tween.tween_property($Player, "position:y", start_y - 60, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		p_tween.tween_property($Player, "position:y", start_y, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	
	# 4. 屏幕各处连续炸开星星礼花（直接复用你的 StarBurst！）
	for i in range(6):
		var burst = star_burst_scene.instantiate()
		burst.position = Vector2(randf_range(200, 1080), randf_range(150, 500))
		add_child(burst)
		await get_tree().create_timer(0.25).timeout
	
	# 5. 庆祝结束后，隐藏横幅，平滑进入照片 + 歌词 + 主题曲界面
	await get_tree().create_timer(1.0).timeout
	banner.hide()
	start_outro_slideshow()
	
func _on_button_pressed() -> void:
	# 重新加载当前场景，一切从零开始
	get_tree().call_deferred("reload_current_scene")

func _play_word_voice():
	if not $WordVoice.playing:
		$WordVoice.play()

func _unhandled_input(event):
	if not _audio_unlocked and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		if event.is_pressed():
			_audio_unlocked = true
			if intro_overlay.visible and not $IntroBGMPlayer.playing:
				$IntroBGMPlayer.play()

	if is_in_story_intro and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		if event.is_pressed():
			dialogue_index += 1
			if dialogue_index < intro_dialogues.size():
				_show_current_dialogue()
			else:
				is_in_story_intro = false
				story_voice.stop()
				story_panel.hide()
				start_countdown()
			return

func start_countdown() -> void:
	is_game_over = true
	countdown_label.show()
	for text in ["3", "2", "1", "GO!"]:
		countdown_label.text = text
		countdown_label.pivot_offset = countdown_label.size / 2.0
		countdown_label.scale = Vector2(0.3, 0.3)
		var t = create_tween()
		t.tween_property(countdown_label, "scale", Vector2(1.2, 1.2), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(countdown_label, "scale", Vector2(1.0, 1.0), 0.15)
		await get_tree().create_timer(0.8).timeout
	countdown_label.hide()
	$Player.show()
	start_game()
	
func start_game() -> void:
	is_game_over = false
	$Player.process_mode = Node.PROCESS_MODE_INHERIT # 恢复咕噜跑步动画
	$IntroBGMPlayer.stop()
	if not $BGMPlayer.playing:
		$BGMPlayer.play()
	for i in range(3):
		_spawn_one_bubble(false, 1.0)
	_spawn_bubble_loop()
	
func start_intro_slideshow() -> void:
	is_game_over = true
	$Player.process_mode = Node.PROCESS_MODE_DISABLED
	
	intro_overlay.modulate.a = 1.0
	intro_overlay.show()
	
	# 停掉游戏 BGM，播放开场主题曲
	$BGMPlayer.stop()
	$IntroBGMPlayer.volume_db = 0.0
	$IntroBGMPlayer.play()
		
	if intro_slides.size() > 0:
		current_slide_index = 0
		slide_image.texture = intro_slides[0]
		if intro_slides.size() > 1:
			slide_timer.start()

func _next_slide() -> void:
	if intro_slides.size() <= 1: return
	current_slide_index = (current_slide_index + 1) % intro_slides.size()
	
	# 平滑淡出 -> 换图 -> 淡入
	var tween = create_tween()
	tween.tween_property(slide_image, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func(): slide_image.texture = intro_slides[current_slide_index])
	tween.tween_property(slide_image, "modulate:a", 1.0, 0.4)

func _on_start_button_pressed() -> void:
	slide_timer.stop()
	var tween = create_tween().set_parallel(true)
	tween.tween_property(intro_overlay, "modulate:a", 0.0, 0.35)
	tween.tween_property($IntroBGMPlayer, "volume_db", -40.0, 0.35)
	
	tween.chain().tween_callback(func():
		intro_overlay.hide()
		$IntroBGMPlayer.stop()
		if not Global.has_played_story:
			Global.has_played_story = true
			start_story_intro()
		else:
			start_countdown()
	)
	
func start_story_intro() -> void:
	$Player.hide()
	is_in_story_intro = true
	dialogue_index = 0
	story_panel.show()
	_show_current_dialogue()
	
func _show_current_dialogue() -> void:
	dialogue_label.text = intro_dialogues[dialogue_index]
	
	# 咕噜说话时配合蹦一下
	$Player.jump_happy()
	
	# 气泡从左下角小尾巴处 Q 弹弹出（更有“从嘴里说出来”的感觉）
	var bubble = $CanvasLayer2/StoryIntroPanel/SpeechBubble
	bubble.pivot_offset = Vector2(40, bubble.size.y)
	bubble.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(bubble, "scale", Vector2(1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	if dialogue_index < intro_voices.size() and intro_voices[dialogue_index] != null:
		story_voice.stream = intro_voices[dialogue_index]
		story_voice.play()
		
func start_outro_slideshow() -> void:
	$CanvasLayer2/OutroOverlay/VBoxContainer/BestScoreLabel.text = "Best Score: " + str(Global.best_score)
	tip_label.text = ""
	outro_overlay.modulate.a = 0.0
	outro_overlay.show()
	
	# 整个过关界面柔和淡入
	var fade_in = create_tween()
	fade_in.tween_property(outro_overlay, "modulate:a", 1.0, 0.4)
	
	# 播放主题曲选段
	$OutroBGMPlayer.volume_db = 0.0
	$OutroBGMPlayer.play()
	
	# 显示第一张图和第一句歌词
	current_outro_index = 0
	_update_outro_content()
	if outro_slides.size() > 1 or outro_lyrics.size() > 1:
		outro_slide_timer.start()

func _next_outro_slide() -> void:
	var max_count = max(outro_slides.size(), outro_lyrics.size())
	if max_count <= 1: return
	current_outro_index = (current_outro_index + 1) % max_count
	
	# 照片和歌词同步淡出 -> 切换 -> 淡入
	var tween = create_tween().set_parallel(true)
	tween.tween_property(outro_slide_image, "modulate:a", 0.0, 0.35)
	tween.tween_property(lyric_label, "modulate:a", 0.0, 0.35)
	
	tween.chain().tween_callback(_update_outro_content)
	
	var tween_in = tween.chain().set_parallel(true)
	tween_in.tween_property(outro_slide_image, "modulate:a", 1.0, 0.35)
	tween_in.tween_property(lyric_label, "modulate:a", 1.0, 0.35)

func _update_outro_content() -> void:
	if outro_slides.size() > 0:
		outro_slide_image.texture = outro_slides[current_outro_index % outro_slides.size()]
	if outro_lyrics.size() > 0:
		lyric_label.text = outro_lyrics[current_outro_index % outro_lyrics.size()]

# 按钮 1：重新玩第一段（因为 Global.has_played_intro 已经是 true，会直接秒开跑酷）
func _on_replay_button_pressed() -> void:
	outro_slide_timer.stop()
	$OutroBGMPlayer.stop()
	get_tree().call_deferred("reload_current_scene")

# 按钮 2：进入下一段（暂未完成，给出温柔提示）
func _on_next_button_pressed() -> void:
	tip_label.text = "正在准备第二段，敬请期待！"
	tip_label.pivot_offset = tip_label.size / 2.0
	tip_label.scale = Vector2(0.85, 0.85)
	var tween = create_tween()
	tween.tween_property(tip_label, "scale", Vector2(1.0, 1.0), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _spawn_bubble_loop() -> void:
	if is_game_over: return
	
	var difficulty = clamp(elapsed_time / LEVEL_TIME_LIMIT, 0.0, 1.0)
	
	# 1. 速度倍率：从 1.0 倍逐渐加快到 1.8 倍
	var speed_mult = lerp(1.0, 1.8, difficulty)
	# 2. 脏水泡泡概率：从 15% 逐渐提高到 45%
	var dirty_chance = lerp(0.15, 0.45, difficulty)
	# 3. 生成间隔：从 1.2 秒逐渐加快到 0.55 秒
	var next_wait = lerp(1.2, 0.55, difficulty)
	
	# 限制同屏最多 12 个泡泡，避免太乱点不到
	if get_tree().get_nodes_in_group("bubbles").size() < 12:
		var is_dirty = (dirty_bubble_textures.size() > 0) and (randf() < dirty_chance)
		_spawn_one_bubble(is_dirty, speed_mult)
		
	bubble_spawn_timer.start(next_wait)
	
func _spawn_one_bubble(is_dirty: bool, speed_mult: float) -> void:
	var b = bubble_scene.instantiate()
	b.add_to_group("bubbles")
	var screen = get_viewport_rect().size
	
	# 随机选择从哪条边飞进来：0左、1右、2上、3下
	var side = randi() % 4
	var start_pos = Vector2.ZERO
	match side:
		0: start_pos = Vector2(-60, randf_range(120, screen.y - 80))
		1: start_pos = Vector2(screen.x + 60, randf_range(120, screen.y - 80))
		2: start_pos = Vector2(randf_range(80, screen.x - 80), -60)
		3: start_pos = Vector2(randf_range(80, screen.x - 80), screen.y + 60)
	
	# 瞄准屏幕中间区域的一个随机点，保证泡泡一定会穿过屏幕
	var target_pos = Vector2(
		randf_range(screen.x * 0.25, screen.x * 0.75),
		randf_range(screen.y * 0.25, screen.y * 0.75)
	)
	var move_dir = (target_pos - start_pos).normalized()
	
	b.position = start_pos
	var tex = dirty_bubble_textures.pick_random() if is_dirty else clean_bubble_tex
	add_child(b)
	b.setup(tex, is_dirty, speed_mult, move_dir)

# 泡泡被戳破时的统一回调
func on_bubble_popped(bubble: Area2D) -> void:
	if is_stunned: return # 晕眩期间忽略一切点击
	
	var burst = star_burst_scene.instantiate()
	burst.position = bubble.position
	add_child(burst)
	
	if not bubble.is_dirty:
		add_score(bubble.position)
	else:
		_trigger_dirty_penalty()
		
func _trigger_dirty_penalty() -> void:
	is_stunned = true
	
	# 1. 扣除 1 分（最低为 0，不出现负数）
	score = max(0, score - 1)
	score_label.text = str(score)
	
	# 2. 播放脏水提示音 + 计分板闪红提醒
	if has_node("DirtySound"):
		$DirtySound.play()
	var s_tween = create_tween()
	score_board.modulate = Color(1.0, 0.45, 0.45) # 闪红
	s_tween.tween_property(score_board, "modulate", Color.WHITE, 0.4)
	
	# 3. 咕噜切换受伤表情 + 左右抖动
	$Player.hurt()
	var p_tween = create_tween()
	var orig_x = $Player.position.x
	for i in range(3):
		p_tween.tween_property($Player, "position:x", orig_x - 10, 0.06)
		p_tween.tween_property($Player, "position:x", orig_x + 10, 0.06)
	p_tween.tween_property($Player, "position:x", orig_x, 0.06)
	
	# 4. 静止/晕眩 1.2 秒后恢复正常
	await get_tree().create_timer(1.2).timeout
	if not is_game_over:
		is_stunned = false
		$Player.get_node("AnimatedSprite2D").play("idle")
