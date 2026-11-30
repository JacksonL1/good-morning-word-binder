extends Area2D

var is_dirty: bool = false
var move_velocity: Vector2 = Vector2.ZERO
var wobble_time: float = 0.0
var base_scale: Vector2 = Vector2.ONE
var popped: bool = false # 防止触屏同时产生 touch + 模拟鼠标事件导致重复计分

func setup(tex: Texture2D, dirty: bool, speed_mult: float, move_dir: Vector2) -> void:
	is_dirty = dirty
	$Sprite2D.texture = tex
	base_scale = $Sprite2D.scale
	
	var base_speed = randf_range(120.0, 200.0) * speed_mult
	move_velocity = move_dir.normalized() * base_speed
	
	scale = Vector2(0.1, 0.1)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if get_parent().is_game_over:
		return
		
	position += move_velocity * delta
	
	# 飞出屏幕外一定距离后自动销毁
	var screen = get_viewport_rect().size
	if position.x < -150 or position.x > screen.x + 150 or position.y < -150 or position.y > screen.y + 150:
		queue_free()
		
	wobble_time += delta
	$Sprite2D.scale = base_scale * (1.0 + sin(wobble_time * 6.0) * 0.06)

# 手指触屏或鼠标点击戳破泡泡
func _input_event(_viewport, event, _shape_idx) -> void:
	if popped:
		return
	if get_parent().is_game_over or get_parent().is_stunned:
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		popped = true # queue_free 只是标记，同帧的第二次事件必须在这里挡掉
		get_parent().on_bubble_popped(self)
		queue_free()
