extends Node
# 全局存档：最高分 + 是否已看过开场/剧情（看过就不再强制重播，Web 刷新也有效）。

const SAVE_PATH: String = "user://save_data.cfg"

var has_played_intro: bool = false
var has_played_story: bool = false
var best_score: int = 0


func _ready() -> void:
	load_save()


func load_save() -> void:
	var config = ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		best_score = config.get_value("level1", "best_score", 0)
		has_played_intro = config.get_value("progress", "has_played_intro", false)
		has_played_story = config.get_value("progress", "has_played_story", false)


func save_progress() -> void:
	var config = ConfigFile.new()
	config.load(SAVE_PATH) # 先读已有内容，保留其它关卡的数据
	config.set_value("level1", "best_score", best_score)
	config.set_value("progress", "has_played_intro", has_played_intro)
	config.set_value("progress", "has_played_story", has_played_story)
	config.save(SAVE_PATH)


func mark_intro_played() -> void:
	if has_played_intro:
		return
	has_played_intro = true
	save_progress()


func mark_story_played() -> void:
	if has_played_story:
		return
	has_played_story = true
	save_progress()


func update_best_score(new_score: int) -> bool:
	if new_score > best_score:
		best_score = new_score
		save_progress()
		return true # 刷新了纪录
	return false
