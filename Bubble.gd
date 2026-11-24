extends Area2D

var is_dirty: bool = false
var move_velocity: Vector2 = Vector2.ZERO
var wobble_time: float = 0.0
var base_scale: Vector2 = Vector2.ONE

func setup(tex: Texture2D, dirty: bool, speed_mult: float) -> void:
	is_dirty = dirty
	$Sprite2D.texture = tex
	base_scale = $Sprite2D.scale
	
	# 随机生成飞行方向（斜向飘动，充满整个屏幕）
	var dir_x = [-1.0, 1.0].pick_random() * randf_range(0.6, 1.0)
	var dir_y = randf_range(-0.6, 0.6)
	var base_speed = randf_range(110.0, 180.0) * speed_mult
	move_velocity = Vector2(dir_x, dir_y).normalized() * base_speed
	
	# 出生时 Q 弹变大
	scale = Vector2(0.1, 0.1)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if get_parent().is_game_over:
		return
		
	position += move_velocity * delta
	
	# 碰到屏幕上下左右边缘自动反弹（留出顶部 HUD 空间）
	var screen = get_viewport_rect().size
	if position.x < 60 or position.x > screen.x - 60:
		move_velocity.x = -move_velocity.x
		position.x = clamp(position.x, 60, screen.x - 60)
	if position.y < 120 or position.y > screen.y - 80:
		move_velocity.y = -move_velocity.y
		position.y = clamp(position.y, 120, screen.y - 80)
		
	# 泡泡呼吸感微晃
	wobble_time += delta
	$Sprite2D.scale = base_scale * (1.0 + sin(wobble_time * 6.0) * 0.06)

# 手指触屏或鼠标点击戳破泡泡
func _input_event(_viewport, event, _shape_idx) -> void:
	if get_parent().is_game_over:
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		get_parent().on_bubble_popped(self)
		queue_free()
