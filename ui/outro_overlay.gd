extends Control
# 通关结算：成绩卡片（得分 / 星级 / 历史最佳 / 新纪录徽章）+ 照片歌词。
# 歌词跟随音乐播放位置切换，不再用固定间隔轮播（解决“音乐快、字幕慢”）。

signal replay_pressed
signal next_pressed

@export var slides: Array[Texture2D] = []
@export var lyrics: Array[String] = []
# 每句歌词在音乐里的开始秒数，与 lyrics 一一对应。
# 留空 = 按音乐总长均分，保证歌词与音乐同起同落；要逐句精确对齐就填这个数组。
@export var lyric_timings: Array[float] = []
# 整体偏移（秒）：字幕偏晚就填正值让它提前，偏早就填负值让它延后
@export var lyric_offset: float = 0.0
# 打开后每次切词都在控制台打印当前音乐时间，方便逐句校准 lyric_timings
@export var debug_lyric_sync: bool = false

@export var two_star_score: int = 15
@export var three_star_score: int = 30

@onready var card: PanelContainer = $Center/VBox/ResultCard
@onready var card_vbox: VBoxContainer = $Center/VBox/ResultCard/CardVBox
@onready var title_label: Label = $Center/VBox/ResultCard/CardVBox/TitleLabel
@onready var new_best_badge: Label = $Center/VBox/ResultCard/CardVBox/NewBestBadge
@onready var score_label: Label = $Center/VBox/ResultCard/CardVBox/ScoreRow/ScoreLabel
@onready var best_label: Label = $Center/VBox/ResultCard/CardVBox/BestLabel
@onready var lyric_label: Label = $Center/VBox/LyricLabel
@onready var tip_label: Label = $Center/VBox/TipLabel
@onready var slide_image: TextureRect = $SlideImage
@onready var stars_row: HBoxContainer = $Center/VBox/ResultCard/CardVBox/StarsRow

# 由 Main 注入的结算音乐播放器（AudioDirector/OutroBGMPlayer）
var music_player: AudioStreamPlayer

var _index: int = -1
var _timings: PackedFloat32Array = []
var _syncing: bool = false
var _tween: Tween


func _ready() -> void:
	$Center/VBox/ButtonRow/ReplayButton.pressed.connect(func(): replay_pressed.emit())
	$Center/VBox/ButtonRow/NextButton.pressed.connect(func(): next_pressed.emit())
	_build_stars()
	hide()


func open(score: int, best: int, is_new_record: bool) -> void:
	_set_result(score, best, is_new_record)
	tip_label.text = ""

	modulate.a = 0.0
	show()
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4)

	# 卡片居中弹入
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.8, 0.8)
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 先立即显示第一句，之后交给 _process 按音乐时间驱动
	_build_timings()
	_index = 0
	_set_lyric_content(0)
	_syncing = true


func close() -> void:
	_syncing = false
	if _tween and _tween.is_running():
		_tween.kill()
	hide()


func _process(_delta: float) -> void:
	if not _syncing or music_player == null or lyrics.is_empty():
		return

	# 音乐循环时播放位置会回到 0，歌词因此同步回到第一句
	var pos = music_player.get_playback_position() + lyric_offset
	var idx = _lyric_index_at(pos)
	if idx >= 0 and idx != _index:
		_transition_to_lyric(idx)


func _build_timings() -> void:
	_timings.clear()
	if lyrics.is_empty():
		return

	if lyric_timings.size() == lyrics.size():
		_timings = PackedFloat32Array(lyric_timings)
		return

	# 默认按音乐总长均分：12 句歌词与整段音乐等长，不再出现音乐唱完字幕还没走完
	var duration = 0.0
	if music_player and music_player.stream:
		duration = music_player.stream.get_length()
	if duration <= 0.0:
		duration = 3.0 * lyrics.size()
	for i in range(lyrics.size()):
		_timings.append(duration * i / float(lyrics.size()))


func _lyric_index_at(pos: float) -> int:
	var idx = -1
	for i in range(_timings.size()):
		if pos >= _timings[i]:
			idx = i
		else:
			break
	return idx


func _transition_to_lyric(idx: int) -> void:
	_index = idx # 先记录，避免过渡期间每帧重复触发
	if debug_lyric_sync:
		print("[lyric] #%d @ %.2fs  %s" % [idx, music_player.get_playback_position(), lyrics[idx]])

	if _tween and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(slide_image, "modulate:a", 0.0, 0.15)
	_tween.tween_property(lyric_label, "modulate:a", 0.0, 0.15)
	_tween.chain().tween_callback(_set_lyric_content.bind(idx))
	_tween.chain().set_parallel(true)
	_tween.tween_property(slide_image, "modulate:a", 1.0, 0.2)
	_tween.tween_property(lyric_label, "modulate:a", 1.0, 0.2)


func _set_lyric_content(idx: int) -> void:
	if lyrics.size() > 0:
		lyric_label.text = lyrics[idx % lyrics.size()]
	if slides.size() > 0:
		slide_image.texture = slides[idx % slides.size()]


func show_next_tip() -> void:
	tip_label.text = "正在准备第二段，敬请期待！"
	tip_label.pivot_offset = tip_label.size / 2.0
	tip_label.scale = Vector2(0.85, 0.85)
	var tween = create_tween()
	tween.tween_property(tip_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_result(score: int, best: int, is_new_record: bool) -> void:
	var has_new_record = is_new_record and score > 0
	title_label.text = "Amazing!" if has_new_record else "Great Job!"
	new_best_badge.visible = has_new_record
	score_label.text = str(score)
	best_label.text = "Best Score: " + str(best)

	# 0 分也给一句鼓励，不让宝宝面对一张空卡片
	var caption = card_vbox.get_node("ScoreCaption") as Label
	if score <= 0:
		caption.text = "try again, you can do it!"
	else:
		caption.text = "drops of clean water"

	var stars = _calc_stars(score)
	for i in range(3):
		# 点亮的星原色，未点亮的星淡化，而不是直接藏起来
		stars_row.get_child(i).modulate = Color.WHITE if i < stars else Color(1, 1, 1, 0.25)

	if has_new_record:
		new_best_badge.pivot_offset = new_best_badge.size / 2.0
		new_best_badge.scale = Vector2(0.6, 0.6)
		create_tween().tween_property(new_best_badge, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# 星星用代码绘制：不依赖图片素材，也不依赖字体是否含 ★ 字形
func _build_stars() -> void:
	for i in range(stars_row.get_child_count()):
		var host = stars_row.get_child(i)
		var poly = Polygon2D.new()
		poly.polygon = _star_points(Vector2(30, 30), 28.0, 12.5)
		poly.color = Color(0.96078431, 0.7254902, 0.2)
		host.add_child(poly)


func _star_points(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	for i in range(10):
		var angle = -PI / 2.0 + i * PI / 5.0
		var radius = outer if i % 2 == 0 else inner
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _calc_stars(score: int) -> int:
	if score >= three_star_score:
		return 3
	if score >= two_star_score:
		return 2
	if score >= 1:
		return 1
	return 0
