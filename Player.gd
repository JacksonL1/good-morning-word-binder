extends CharacterBody2D

var base_y: float = 0.0
var jump_tween: Tween

func _ready() -> void:
	base_y = position.y
	play_idle()

func play_idle() -> void:
	$AnimatedSprite2D.play("idle")

func jump_happy() -> void:
	$AnimatedSprite2D.play("jump")
	if jump_tween:
		jump_tween.kill()
	# 开心向上蹦一下，落地后自动恢复 idle
	jump_tween = create_tween()
	jump_tween.tween_property(self, "position:y", base_y - 45.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	jump_tween.tween_property(self, "position:y", base_y, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	jump_tween.tween_callback(play_idle)

func hurt() -> void:
	if jump_tween:
		jump_tween.kill()
	position.y = base_y
	$AnimatedSprite2D.play("hurt")
