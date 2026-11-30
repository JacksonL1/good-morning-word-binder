extends Control
# 开场照片轮播 + Let's Go 按钮。照片素材在本场景的 slides 里配置。

signal start_pressed

@export var slides: Array[Texture2D] = []
@export var slide_interval: float = 3.5

@onready var slide_image: TextureRect = $SlideImage

var _index: int = 0
var _timer: Timer


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = slide_interval
	_timer.timeout.connect(_next_slide)
	add_child(_timer)
	$VBoxContainer/StartButton.pressed.connect(func(): start_pressed.emit())
	hide()


func open() -> void:
	modulate.a = 1.0
	show()
	if slides.is_empty():
		return
	_index = 0
	slide_image.texture = slides[0]
	if slides.size() > 1:
		_timer.start()


# 淡出后隐藏，调用方可以 await
func close() -> void:
	_timer.stop()
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	await tween.finished
	hide()


func _next_slide() -> void:
	if slides.size() <= 1:
		return
	_index = (_index + 1) % slides.size()

	var tween = create_tween()
	tween.tween_property(slide_image, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func(): slide_image.texture = slides[_index])
	tween.tween_property(slide_image, "modulate:a", 1.0, 0.4)
