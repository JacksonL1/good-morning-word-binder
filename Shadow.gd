extends Node2D


func _draw():
	# 压扁坐标系，画一个柔和的深棕色椭圆
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 36.0, Color(0.35, 0.22, 0.15, 0.35))
