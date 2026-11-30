extends SceneTree
# 冒烟测试：godot --headless --path . --script tests/smoke_test.gd
# 驱动完整流程，验证节点结构、音效调用链、-1 飘字与结算卡片。

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func check(cond: bool, label: String) -> void:
	if cond:
		print("PASS  ", label)
	else:
		failures.append(label)
		print("FAIL  ", label)


func _run() -> void:
	# 存档隔离：开场/剧情标记现在会持久化，测试必须从未看过的状态开始，结束后还原。
	# 注意：--script 主脚本里不能直接用 autoload 标识符 Global，要从根节点取。
	var g = root.get_node("Global")
	var old_intro = g.has_played_intro
	var old_story = g.has_played_story
	g.has_played_intro = false
	g.has_played_story = false

	var packed = load("res://scenes/main/main.tscn")
	check(packed != null, "main.tscn 加载成功")
	var m = packed.instantiate()
	root.add_child(m)
	await process_frame
	await process_frame

	check(m.has_node("HUD"), "HUD 实例存在")
	check(m.has_node("Screens/IntroOverlay"), "IntroOverlay 实例存在")
	check(m.has_node("Screens/StoryIntroPanel"), "StoryIntroPanel 实例存在")
	check(m.has_node("Screens/OutroOverlay"), "OutroOverlay 实例存在")
	check(m.has_node("AudioDirector"), "AudioDirector 实例存在")

	var audio = m.get_node("AudioDirector")
	for n in ["BGMPlayer", "IntroBGMPlayer", "OutroBGMPlayer", "CollectSound", "WordVoice", "CheerSound", "ReadyGoSound", "WarningSound", "DirtySound"]:
		var p = audio.get_node(n)
		check(p.stream != null, n + " 已配置音频流")

	check(m.state == m.State.INTRO, "初始状态为 INTRO")
	check(m.get_node("Screens/IntroOverlay").visible, "开场覆盖层可见")
	check(m.get_node("HUD/CountdownLabel").visible == false, "倒数标签初始隐藏")

	m.start_countdown()
	await process_frame
	check(audio.get_node("ReadyGoSound").playing, "倒计时 readyGo 正在播放")
	await create_timer(3.6).timeout
	check(m.state == m.State.PLAYING, "倒计时结束进入 PLAYING")

	# 切后台暂停 / 继续 / 静音 / 总线 / 角色类型
	m.pause_game()
	check(paused, "切后台暂停生效")
	check(m.get_node("HUD/PausedOverlay").visible, "暂停遮罩显示")
	m.resume_game()
	check(not paused, "点击继续恢复游戏")
	m._on_mute_toggled(true)
	check(audio.is_muted(), "静音开关生效")
	m._on_mute_toggled(false)
	check(not audio.is_muted(), "取消静音")
	check(audio.bgm.bus == &"Music", "BGM 走 Music 总线")
	check(audio.collect_sound.bus == &"SFX", "短音效走 SFX 总线")
	check(audio.word_voice.bus == &"Voice", "配音走 Voice 总线")
	check(AudioServer.get_bus_count() >= 4, "总线布局包含 Music/SFX/Voice")
	check(not (m.get_node("Player") is CharacterBody2D), "角色不再使用物理刚体")

	m.add_score(Vector2(400, 300))
	await process_frame
	check(m.score == 1, "吃清水加 1 分")
	check(audio.get_node("CollectSound").playing, "CollectSound 正在播放")
	check(m.get_node("HUD/ScoreBoard/HBoxContainer/ScoreLabel").text == "1", "HUD 分数同步")

	m._trigger_dirty_penalty(Vector2(500, 300))
	await process_frame
	check(m.score == 0, "脏水扣分且不为负")
	var found_ft = false
	for c in m.get_children():
		if c.name.begins_with("FloatingText"):
			found_ft = true
	check(found_ft, "生成了 -1 飘字")
	check(audio.get_node("DirtySound").playing, "DirtySound 正在播放")

	m.add_score(Vector2.ZERO)
	m.level_clear()
	await process_frame
	check(audio.get_node("CheerSound").playing, "CheerSound 正在播放")
	await create_timer(3.2).timeout

	var outro = m.get_node("Screens/OutroOverlay")
	check(outro.visible, "结算界面已打开")
	check(m.state == m.State.OUTRO, "进入 OUTRO 状态")
	var card = "Center/VBox/ResultCard/CardVBox/"
	check(outro.get_node(card + "ScoreRow/ScoreLabel").text == str(m.score), "结算卡片分数正确")
	print("结算标题: ", outro.get_node(card + "TitleLabel").text)
	print("最佳成绩: ", outro.get_node(card + "BestLabel").text)
	print("星级判定(1 分应为 1 星): ", outro._calc_stars(1))
	check(outro._calc_stars(0) == 0 and outro._calc_stars(1) == 1 and outro._calc_stars(15) == 2 and outro._calc_stars(30) == 3, "星级阈值正确")

	var star_nodes = outro.get_node(card + "StarsRow")
	check(star_nodes.get_child_count() == 3, "三颗星级容器存在")
	var stars_drawn = true
	for i in range(star_nodes.get_child_count()):
		var host = star_nodes.get_child(i)
		if host.get_child_count() == 0 or not (host.get_child(0) is Polygon2D):
			stars_drawn = false
		elif host.get_child(0).polygon.size() != 10:
			stars_drawn = false
	check(stars_drawn, "三颗星均为代码绘制的十顶点五角星")

	# 歌词时间轴与切词（播放位置驱动在 headless Dummy 声卡下无法验证，单列说明）
	outro._build_timings()
	var music = audio.outro_bgm
	var duration = music.stream.get_length()
	check(outro._timings.size() == outro.lyrics.size(), "歌词时间轴句数一致")
	check(abs(outro._timings[1] - duration / outro.lyrics.size()) < 0.01, "时间轴按音乐长度均分")
	check(outro._lyric_index_at(0.0) == 0, "0 秒对应第 1 句")
	check(outro._lyric_index_at(duration * 0.5) == 6, "音乐过半对应第 7 句")
	check(outro._lyric_index_at(duration - 0.01) == 11, "音乐结尾对应最后一句")
	check(music.stream.loop, "结算音乐已设置循环")
	outro._syncing = false # 先停掉音乐驱动，否则 _process 会立刻按播放位置切回去
	outro._transition_to_lyric(3)
	await create_timer(0.6).timeout
	check(outro.lyric_label.text == outro.lyrics[3], "切词后字幕内容正确")
	print("音乐播放位置(headless 为 Dummy 声卡，仅供参照): ", music.get_playback_position())

	# 释放场景，避免退出时的对象泄漏告警
	m.queue_free()
	await process_frame
	await process_frame

	g.has_played_intro = old_intro
	g.has_played_story = old_story
	g.save_progress()

	print()
	if failures.is_empty():
		print("全部冒烟测试通过")
		quit(0)
	else:
		print("失败项: ", failures)
		quit(1)
