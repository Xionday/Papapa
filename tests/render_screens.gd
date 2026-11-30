extends SceneTree
## 離線渲染各個畫面的檢查圖：首頁、設定、教學三步、遊戲中（含暫停鈕）、暫停、倒數、結算。
## 輸出到 build/screen_*.png。存檔改寫到測試用的檔案，不碰真正的存檔。
## 用法：xvfb-run -a godot --path . --rendering-driver opengl3 -s tests/render_screens.gd [-- 720x1560]

const SaveData := preload("res://scripts/save_data.gd")

var _vp: SubViewport
var _game: Node2D
var _hud: Node
var _i := -1
var _wait := 0
var _size := Vector2i(720, 1280)
var _shots: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("x"):
			var p := a.split("x")
			_size = Vector2i(int(p[0]), int(p[1]))
	SaveData.override_path = "user://test_render_save.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.override_path))
	_vp = SubViewport.new()
	_vp.size = _size
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_game = load("res://scenes/main.tscn").instantiate()
	_vp.add_child(_game)
	_hud = _game.get_node("HUD")
	_shots = [
		["menu", _shot_menu],
		["settings", _shot_settings],
		["tutorial_1a", _shot_tutorial.bind(0, 0.2)],
		["tutorial_1b", _shot_tutorial.bind(0, 1.0)],
		["tutorial_1c", _shot_tutorial.bind(0, 2.5)],
		["tutorial_2a", _shot_tutorial.bind(1, 1.5)],
		["tutorial_2b", _shot_tutorial.bind(1, 2.2)],
		["tutorial_2c", _shot_tutorial.bind(1, 0.1)],
		["tutorial_3a", _shot_tutorial.bind(2, 1.7)],
		["tutorial_3b", _shot_tutorial.bind(2, 2.1)],
		["tutorial_3c", _shot_tutorial.bind(2, 0.1)],
		["game", _shot_game],
		["pause", _shot_pause],
		["countdown", _shot_countdown],
		["results", _shot_results],
	]


func _shot_menu() -> void:
	_game.best_score = 128
	_game.idle_pos = Vector2(520, 900)


func _shot_settings() -> void:
	_hud.get_node("Menu/Gear").pressed.emit()


func _shot_tutorial(step: int, at: float) -> void:
	_hud.get_node("Settings").visible = false
	var tut: Control = _hud.get_node("Tutorial")
	if not tut.visible:
		tut.open(true)
	while tut.step < step:
		tut._on_next()
	## 動畫停在指定的時刻再截圖（離線渲染每幀花的時間不固定）
	var view: Control = tut.get_node("VBox/View")
	view.set_process(false)
	view._time = at
	view.queue_redraw()
	view._screen.queue_redraw()


func _shot_game() -> void:
	_hud.get_node("Tutorial").visible = false
	_hud.get_node("Menu").visible = false
	_game.start_game("endless")
	_game.debug_freeze = true
	_game.state = "air"
	_game.ball_h = 0.25
	_game.v_up = -1.0
	_game._t_apex = _game._now() - 0.4
	_game._t_land_pred = _game._now() + 0.25
	_game.ball_pos = Vector2(-60.0, 150.0)
	_game.score = 47
	_game.streak = 23
	_game.best_score = 128


func _shot_pause() -> void:
	_game.debug_freeze = false
	_game.pause_game()


func _shot_countdown() -> void:
	_game.resume_game()


func _shot_results() -> void:
	_game.paused = false
	_game.state = "dead"
	_game.best_before = 128
	_game.best_score = 131
	_hud._on_stopped(31, 131, {"counts": {"perfect": 38, "good": 17, "bad": 3, "miss": 2}, "hits": 58,
		"dt_avg": -0.04, "dt_med": -0.05, "dt_min": -0.2, "dt_max": 0.06, "peak_avg": 7.1})


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			var name: String = "screen_%s.png" % _shots[_i][0]
			_vp.get_texture().get_image().save_png("res://build/" + name)
			print("saved ", name)
		return false
	_i += 1
	if _i >= _shots.size():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.override_path))
		quit()
		return true
	(_shots[_i][1] as Callable).call()
	_wait = 4
	return false
