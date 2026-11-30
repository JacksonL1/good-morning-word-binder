extends Control
# 剧情对话面板：台词、气泡弹跳、配音。点按推进由 Main 统一处理（含触屏去抖）。

@export var dialogues: Array[String] = [
	"Hi! I'm Gulu! Good morning!",
	"The school bus is coming soon. Let's get ready for school!",
	"First, I'm thirsty! Tap the clean water bubbles, and watch out for dirty water!",
	"Ready? Let's find some water to drink!"
]
@export var voices: Array[AudioStream] = []

@onready var dialogue_label: Label = $SpeechBubble/DialogueLabel
@onready var voice: AudioStreamPlayer = $VoicePlayer

var dialogue_count: int:
	get:
		return dialogues.size()


func _ready() -> void:
	hide()


func open() -> void:
	show()


func show_dialogue(index: int) -> void:
	if index < 0 or index >= dialogues.size():
		return
	dialogue_label.text = dialogues[index]

	# 气泡从尾巴处 Q 弹弹出
	var bubble = $SpeechBubble
	bubble.pivot_offset = Vector2(40, bubble.size.y)
	bubble.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(bubble, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if index < voices.size() and voices[index] != null:
		voice.stream = voices[index]
		voice.play()


func close() -> void:
	voice.stop()
	hide()
