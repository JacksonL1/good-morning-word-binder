extends CharacterBody2D

func _ready() -> void:
	$AnimatedSprite2D.play("run")

func hurt() -> void:
	$AnimatedSprite2D.play("hurt")
			
