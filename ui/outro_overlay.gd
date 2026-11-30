extends Control
# 通关结算：成绩卡片（得分 / 星级 / 历史最佳 / 新纪录徽章）+ 照片歌词轮播。

signal replay_pressed
signal next_pressed

@export var slides: Array[Texture2D] = []
@export var lyrics: Array[String] = []
@export var slide_interval: float = 3.5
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

var _index: int = 0
var _timer: Timer


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = slide_interval
	_timer.timeout.connect(_next_slide)
	add_child(_timer)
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

	_index = 0
	_update_content()
	if max(slides.size(), lyrics.size()) > 1:
		_timer.start()


func close() -> void:
	_timer.stop()
	hide()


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


func _next_slide() -> void:
	var max_count = max(slides.size(), lyrics.size())
	if max_count <= 1:
		return
	_index = (_index + 1) % max_count

	var tween = create_tween().set_parallel(true)
	tween.tween_property(slide_image, "modulate:a", 0.0, 0.35)
	tween.tween_property(lyric_label, "modulate:a", 0.0, 0.35)
	tween.chain().tween_callback(_update_content)

	var tween_in = tween.chain().set_parallel(true)
	tween_in.tween_property(slide_image, "modulate:a", 1.0, 0.35)
	tween_in.tween_property(lyric_label, "modulate:a", 1.0, 0.35)


func _update_content() -> void:
	if slides.size() > 0:
		slide_image.texture = slides[_index % slides.size()]
	if lyrics.size() > 0:
		lyric_label.text = lyrics[_index % lyrics.size()]
