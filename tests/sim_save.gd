extends SceneTree
## 驗證存檔：最佳成績、外觀選擇、音效/震動設定、看過教學，關掉重開之後都還在；壞掉的存檔不會帶壞資料進遊戲。
## 用法：godot --headless --path . -s tests/sim_save.gd   （有任何一項不過，結束碼是 1）

const SaveData := preload("res://scripts/save_data.gd")
const TEST_FILE := "user://plpl_test_sim_save.cfg"

var game: Node2D
var DT := 1.0 / 60.0
var _ran := false
var _fails := 0


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
	SaveData.override_path = TEST_FILE
	_remove_file()
	_boot()


func _remove_file() -> void:
	if FileAccess.file_exists(TEST_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))


## 模擬「打開 App」：重新載入整個場景
func _boot() -> void:
	if game != null:
		root.remove_child(game)
		game.free()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run()
	return true


func _feed(up: float) -> void:
	game._on_sample(Vector3(0, 0, up), Vector3(0, 0, -9.8))
	game._process(DT)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func _play_one_gap(gap: float) -> String:
	var swung := false
	var n0: int = game.round_log.size()
	var frames := 0
	while game.round_log.size() == n0 and game.state != "dead" and frames < 400:
		frames += 1
		var falling: bool = game.state == "air" and game._now() >= game._t_apex
		if not swung and gap >= 0.0 and falling and game._ring_gap_at(game._now()) <= gap:
			swung = true
			for i in 3:
				_feed(6.0)
			continue
		_feed(0.0)
	return game.round_log[-1]["grade"] if game.round_log.size() > n0 else "timeout"


## 打 n 球 perfect，然後放著不揮直到回合結束
func _play_round(perfects: int) -> void:
	game.start_game("endless")
	for i in perfects:
		_play_one_gap(40.0)
	var guard := 0
	while game.state != "dead" and guard < 2000:
		_feed(0.0)
		guard += 1


func _run() -> void:
	var master: int = AudioServer.get_bus_index("Master")
	var sensor: Node = game.get_node("SensorBridge")

	print("A. 第一次開：沒有存檔，全部是預設值")
	_check(game.best_score == 0 and game.best_streak == 0, "最佳成績 0")
	_check(game.rubber_mode == "red" and game.ball_color_mode == "yellow", "紅拍面、黃球")
	_check(game.save.sound_on and game.save.haptics_on and not game.save.tutorial_seen, "音效開、震動開、還沒看過教學")
	_check(not AudioServer.is_bus_mute(master) and sensor.haptics_enabled, "設定已套用：沒靜音、震動可用")
	_check(not FileAccess.file_exists(TEST_FILE), "還沒有東西要存，不會憑空建檔")

	print("B. 打一局：4 球 perfect = 12 分，回合結束時自動存檔")
	_play_round(4)
	_check(game.score == 12 and game.state == "dead", "這局 %d 分" % game.score)
	_check(game.best_before == 0 and game.score > game.best_before, "判定為新紀錄（開局前最佳 %d）" % game.best_before)
	_check(FileAccess.file_exists(TEST_FILE), "存檔寫出來了")

	print("C. 改外觀與設定")
	var hud: Node = game.get_node("HUD")
	hud.get_node("Menu/VBox/Card/CardV/Rubber/Black").pressed.emit()
	hud.get_node("Menu/VBox/Card/CardV/Ball/White").pressed.emit()
	hud.get_node("Settings/VBox/Card/CardV/SoundRow/Toggle").toggled.emit(false)
	hud.get_node("Pause/VBox/Card/CardV/HapticRow/Toggle").toggled.emit(false)
	_check(AudioServer.is_bus_mute(master), "關音效 → 立刻靜音")
	_check(not sensor.haptics_enabled, "關震動 → 立刻停用")
	_check(hud.get_node("Pause/VBox/Card/CardV/SoundRow/Toggle").button_pressed == false
		and hud.get_node("Settings/VBox/Card/CardV/HapticRow/Toggle").button_pressed == false,
		"暫停頁與設定頁的兩組開關同步")
	game.mark_tutorial_seen()

	print("D. 關掉重開：全部都還在")
	_boot()
	sensor = game.get_node("SensorBridge")
	_check(game.best_score == 12, "最佳成績 %d" % game.best_score)
	_check(game.best_streak >= 4, "最佳連擊 %d" % game.best_streak)
	_check(game.rubber_mode == "black" and game.ball_color_mode == "white", "黑拍面、白球")
	_check(game.get_node("HUD/Menu/VBox/Card/CardV/Rubber/Black/Icon").selected, "首頁的選擇框停在黑拍面")
	_check(not game.save.sound_on and AudioServer.is_bus_mute(master), "音效仍是關的，而且真的靜音")
	_check(not game.save.haptics_on and not sensor.haptics_enabled, "震動仍是關的")
	_check(game.save.tutorial_seen, "記得看過教學")

	print("E. 再打一局：平紀錄不算新紀錄，破紀錄才算")
	_play_round(4)
	_check(game.score == 12 and not (game.score > game.best_before), "12 分 = 平紀錄，不顯示新紀錄")
	_play_round(5)
	_check(game.score == 15 and game.score > game.best_before, "15 分 > 12，新紀錄")
	_boot()
	_check(game.best_score == 15, "重開後最佳成績 %d" % game.best_score)

	print("F. 打到一半 App 被切到背景：當下的最佳成績先存起來")
	game.start_game("endless")
	for i in 6:
		_play_one_gap(40.0)
	_check(game.score == 18 and game.state == "air", "打到 18 分，球還在空中")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_boot()
	_check(game.best_score == 18, "直接重開（沒打完）最佳成績 %d" % game.best_score)

	print("G. 存檔被改壞：不合理的值不會帶進遊戲")
	var cf := ConfigFile.new()
	cf.set_value("records", "best_score", -50)
	cf.set_value("records", "best_streak", "abc")
	cf.set_value("look", "rubber_mode", "pink")
	cf.set_value("look", "ball_color_mode", 7)
	cf.set_value("settings", "sound_on", true)
	cf.save(TEST_FILE)
	_boot()
	_check(game.best_score == 0 and game.best_streak == 0, "負的、非數字的成績 → 0")
	_check(game.rubber_mode == "red" and game.ball_color_mode == "yellow", "不認得的外觀 → 預設")
	var f := FileAccess.open(TEST_FILE, FileAccess.WRITE)
	f.store_buffer(PackedByteArray([91, 91, 91, 255, 254, 1, 2, 61, 61, 10, 200, 3]))   ## 一串不是設定檔的位元組
	f.close()
	_boot()
	_check(game.best_score == 0 and game.state == "menu", "整個檔案是垃圾 → 當成沒有存檔，正常開到首頁")

	_remove_file()
	## 還原全域狀態，免得影響同一個行程裡的其他東西
	AudioServer.set_bus_mute(master, false)
	print("")
	print("全部通過" if _fails == 0 else "有 %d 項沒過" % _fails)
	quit(1 if _fails > 0 else 0)
