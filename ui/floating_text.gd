extends Node2D
# 点击反馈飘字：在被点中的位置弹出，放大 -> 上升 -> 淡出 -> 自动释放。

@onready var label: Label = $Label


func _ready() -> void:
	label.hide()


func show_text(text: String, color: Color = Color(1.0, 0.32, 0.3)) -> void:
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.show()

	scale = Vector2(0.6, 0.6)
	var tween = create_tween().set_parallel(true)
	# 先 Q 弹放大，同时向上飘，最后淡出并销毁
	tween.tween_property(self, "scale", Vector2(1.1, 1.1), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", position.y - 90.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.45).set_delay(0.45)
	tween.chain().tween_callback(queue_free)
