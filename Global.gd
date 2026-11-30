extends Node

const SAVE_PATH: String = "user://save_data.cfg"

var has_played_intro: bool = false
var has_played_story: bool = false
var best_score: int = 0

func _ready() -> void:
	load_best_score()

func load_best_score() -> void:
	var config = ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		best_score = config.get_value("level1", "best_score", 0)

func update_best_score(new_score: int) -> bool:
	if new_score > best_score:
		best_score = new_score
		var config = ConfigFile.new()
		config.load(SAVE_PATH) # 先读取已有配置，方便以后存第二关成绩
		config.set_value("level1", "best_score", best_score)
		config.save(SAVE_PATH)
		return true # 刷新了纪录
	return false
