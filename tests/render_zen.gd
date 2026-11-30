extends SceneTree
## 離線渲染冥想模式的檢查圖：首頁（多一顆「冥想」）、各種花、開花過程、打到一半的花園（紅拍面／黑拍面）、
## 暫停頁（第二顆按鈕變「結束」）、結束頁（黑拍面／紅拍面）。輸出到 build/zen_*.png。存檔改寫到測試用的檔案，不碰真正的存檔。
## 用法：xvfb-run -a godot --path . --rendering-driver opengl3 -s tests/render_zen.gd [-- 720x1560]

const SaveData := preload("res://scripts/save_data.gd")

var _vp: SubViewport
var _game: Node2D
var _hud: Node
var _i := -1
var _wait := 0
var _size := Vector2i(720, 1280)
var _shots: Array = []


func _initialize() -> void:
	seed(11)
	for a in OS.get_cmdline_user_args():
		if a.contains("x"):
			var p := a.split("x")
			_size = Vector2i(int(p[0]), int(p[1]))
	SaveData.override_path = "user://test_render_zen_save.cfg"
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
		["types_red", _shot_types.bind("red")],
		["types_black", _shot_types.bind("black")],
		["open_a", _shot_opening.bind(0.10)],
		["open_b", _shot_opening.bind(0.24)],
		["open_c", _shot_opening.bind(0.60)],
		["play_red", _shot_play.bind("red", 30)],
		["play_black", _shot_play.bind("black", 30)],
		["pause", _shot_pause],
		["end_black", _shot_end],
		["end_red", _shot_end_red],
	]


func _shot_menu() -> void:
	_game.best_score = 128
	_game.idle_pos = Vector2(_size.x * 0.72, _size.y * 0.72)


## 進冥想模式，球凍在半空中（方便擺花）
func _prep(rubber: String) -> void:
	_game.save.tutorial_seen = true
	_game.paused = false
	_hud.get_node("ZenEnd").visible = false
	_hud.get_node("Menu").visible = false
	_game.rubber_mode = rubber
	_game.start_game("zen")
	_game.debug_freeze = true
	_game._flash = 0.0


## 四組配色 × 三種判定，各開一朵落點的花（不含周圍的小花），看形狀與顏色
func _shot_types(rubber: String) -> void:
	_prep(rubber)
	var g = _game._garden
	var vp := Vector2(_size)
	var y := vp.y * 0.15
	for pal in 4:
		g._palette = g.PALETTES[pal]
		var x := 130.0
		for grade in ["perfect", "good", "bad"]:
			var n0: int = g.flowers.size()
			g.bloom(Vector2(x, y), grade, vp)
			while g.flowers.size() > n0 + 1:
				g.flowers.pop_back()
			x += 230.0
		y += vp.y * 0.185
	g.specks.clear()
	for f in g.flowers:
		f["age"] = 3.0
	_game.ball_pos = Vector2(0, vp.y * 0.36)
	_game.ball_h = 0.0


## PERFECT 開花後第 age 秒的樣子
func _shot_opening(age: float) -> void:
	_prep("red")
	var g = _game._garden
	g._palette = g.PALETTES[0]
	g.bloom(Vector2(_size) * 0.5, "perfect", Vector2(_size))
	g.step(age, true)
	_game.ball_pos = Vector2.ZERO
	_game.ball_h = 0.05


## 打了 hits 下之後的畫面：每一下隔 2 秒，所以舊的花比較淡；球正在往下掉、判定環正在收
func _shot_play(rubber: String, hits: int) -> void:
	_prep(rubber)
	var g = _game._garden
	var vp := Vector2(_size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in hits:
		var grade: String = ["perfect", "good", "perfect", "good", "bad", "perfect"][i % 6]
		var n0: int = g.flowers.size()
		g.bloom(vp * 0.5 + Vector2(rng.randf_range(-70, 70), rng.randf_range(-90, 90)), grade, vp)
		for k in range(n0, g.flowers.size()):
			g.flowers[k]["age"] = float(hits - i) * 2.0 + 0.9
	g.specks.clear()
	g.step(0.0, true)
	_game.zen_hits = hits
	_game.zen_time = 187.0
	_game.ball_pos = Vector2(30, 60)
	_game.ball_h = 0.3
	_game.v_up = -1.0
	_game.state = "air"
	_game._t_apex = _game._now() - 0.5
	_game._t_land_pred = _game._now() + 0.3


func _shot_pause() -> void:
	_game.debug_freeze = false
	_game.pause_game()


func _shot_end() -> void:
	_hud.get_node("Pause/VBox/Menu").pressed.emit()


func _shot_end_red() -> void:
	_shot_play("red", 30)
	_game.debug_freeze = false
	_game.pause_game()
	_hud.get_node("Pause/VBox/Menu").pressed.emit()


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			var name: String = "zen_%s.png" % _shots[_i][0]
			_vp.get_texture().get_image().save_png("res://build/" + name)
			print("saved ", name, "  flowers=", _game._garden.flowers.size())
		return false
	_i += 1
	if _i >= _shots.size():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.override_path))
		quit()
		return true
	(_shots[_i][1] as Callable).call()
	_wait = 4
	return false
