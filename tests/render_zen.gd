extends SceneTree
## 離線渲染冥想模式的檢查圖：首頁（多一顆「冥想」）、各種花、開花過程、打到一半的花園（紅拍面／黑拍面）、
## 暫停頁（第二顆按鈕變「結束」）、結束頁（黑拍面／紅拍面）。輸出到 build/zen_*.png。存檔改寫到測試用的檔案，不碰真正的存檔。
## 「打到一半」那兩張會順便檢查留邊：球外面那一圈、判定環兩側，底下就算有花，畫出來也要是桌面色（有不對的結束碼是 1）。
## 用法：xvfb-run -a godot --path . --rendering-driver opengl3 -s tests/render_zen.gd [-- 720x1560]

const SaveData := preload("res://scripts/save_data.gd")

var _vp: SubViewport
var _game: Node2D
var _hud: Node
var _i := -1
var _wait := 0
var _size := Vector2i(720, 1280)
var _shots: Array = []
var _freeze := false      ## 這一張要不要把遊戲時間停住（要檢查像素的那幾張：環的位置才算得準）
var _wrong := 0           ## 留邊檢查不對的點數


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
		["flash", _shot_flash],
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
	_freeze = false
	_game.set_process(true)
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
	var y := vp.y * 0.14
	for pal in 4:
		g._palette = g.PALETTES[pal]
		for col in [["perfect", 170.0], ["good", 445.0], ["bad", 630.0]]:
			var n0: int = g.flowers.size()
			g.bloom(Vector2(col[1], y), col[0], vp)
			while g.flowers.size() > n0 + 1:
				g.flowers.pop_back()
		y += vp.y * 0.215
	g.specks.clear()
	for f in g.flowers:
		f["age"] = 3.0
	## 球放到最高（看不到），影子擺在右下角，不要擋到花
	_game.ball_pos = Vector2(vp.x * 0.5 - 70.0, vp.y * 0.5 - 70.0)
	_game.ball_h = 1.7


## PERFECT 開花後第 age 秒的樣子
func _shot_opening(age: float) -> void:
	_prep("red")
	var g = _game._garden
	g._palette = g.PALETTES[0]
	g.bloom(Vector2(_size) * 0.5, "perfect", Vector2(_size))
	g.step(age, true)
	_game.ball_pos = Vector2.ZERO
	_game.ball_h = 0.05


## 打了 hits 下之後的畫面：每一下隔 1.28 秒（冥想的節奏），所以舊的花比較淡；球正在往下掉、判定環正在收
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
			g.flowers[k]["age"] = float(hits - i) * 1.28 + 0.9
	g.specks.clear()
	g.step(0.0, true)
	_game.zen_hits = hits
	_game.zen_time = 187.0
	_game.ball_pos = Vector2(30, 60)
	_game.ball_h = 0.3
	_game.v_up = -1.0
	_game.state = "air"
	## 球快落地：判定環已經收到花最密的地方（留邊檢查才取得到夠多點）。時間停在這一刻，環的位置才算得準。
	_game._t_apex = _game._now() - 0.54
	_game._t_land_pred = _game._now() + 0.06
	_freeze = true
	_game.set_process(false)


## PERFECT 的閃光亮到一半、球在空白的桌面上：留邊要跟著桌面一起變亮，不能看得出一個圓
func _shot_flash() -> void:
	_prep("red")
	_game.zen_hits = 7
	_game.ball_pos = Vector2(0, 260)
	_game.ball_h = 0.3
	_game._flash_color = Color(1.0, 0.9, 0.6)
	_game._flash = 0.5
	_freeze = true
	_game.set_process(false)


func _check_flash(img: Image) -> void:
	var sp: Vector2 = Vector2(_size) * 0.5 + _game.ball_pos
	var ball_r: float = lerpf(_game.BALL_R_LAND, _game.BALL_R_HIGH, clampf(_game.ball_h / _game.show_height, 0.0, 1.0))
	var edge_r: float = ball_r * 1.02 + _game.zen_rim
	var on_band: Color = img.get_pixelv(Vector2i(sp + Vector2(edge_r + _game.zen_keyline * 0.5, ball_r * 0.06)))
	var far: Color = img.get_pixelv(Vector2i(60, 300))
	var same: bool = absf(on_band.r - far.r) < 0.012 and absf(on_band.g - far.g) < 0.012 and absf(on_band.b - far.b) < 0.012
	var lit: bool = not _close(far, _game.RUBBER_RED)
	if not (same and lit):
		_wrong += 1
	print("  zen_flash.png 閃光時的留邊：球外圈 %s、遠處的桌面 %s → %s" % [on_band.to_html(false), far.to_html(false),
		"一樣，看不出圓" if same and lit else ("顏色不一樣" if lit else "這張沒有閃光，沒檢查到")])


func _shot_pause() -> void:
	_freeze = false
	_game.set_process(true)
	_game.debug_freeze = false
	_game.pause_game()


func _shot_end() -> void:
	_hud.get_node("Pause/VBox/Menu").pressed.emit()


func _shot_end_red() -> void:
	_shot_play("red", 30)
	_freeze = false
	_game.set_process(true)
	_game.debug_freeze = false
	_game.pause_game()
	_hud.get_node("Pause/VBox/Menu").pressed.emit()


## p 這個點底下有沒有花（落在某朵花的花心附近才算，花瓣之間的縫不算）
func _flower_under(p: Vector2) -> bool:
	for f in _game._garden.flowers:
		if f["age"] > f["travel"] + 0.5 and p.distance_to(f["pos"]) < 0.3 * f["r"]:
			return true
	return false


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.035 and absf(a.g - b.g) < 0.035 and absf(a.b - b.b) < 0.035


## 留邊的檢查：沿著球和判定環各取一圈點，只看底下有花的那些 —
## 球外面那一圈、環的內外兩側要是桌面色；球自己的細邊要是淺色。
func _check_keyline(img: Image, name: String) -> void:
	var table: Color = _game.RUBBER_RED if _game.rubber_mode == "red" else _game.RUBBER_BLACK
	var sp: Vector2 = Vector2(_size) * 0.5 + _game.ball_pos
	var ball_r: float = lerpf(_game.BALL_R_LAND, _game.BALL_R_HIGH, clampf(_game.ball_h / _game.show_height, 0.0, 1.0))
	var edge_c := sp + Vector2(0, ball_r * 0.06)
	var edge_r: float = ball_r * 1.02 + _game.zen_rim
	var ring_r: float = ball_r + _game._ring_gap_at(_game._now())
	var band: float = 3.0 + _game.ZEN_RING_KEYLINE * 0.5
	var seen := {"球外圈": 0, "球細邊": 0, "環外側": 0, "環內側": 0}
	var wrong := 0
	for i in 192:
		var dir := Vector2.from_angle(TAU * i / 192.0)
		var checks := [
			["球外圈", edge_c + dir * (edge_r + _game.zen_keyline * 0.5), table],
			["球細邊", edge_c + dir * (edge_r - _game.zen_rim * 0.5), _game.ZEN_RIM_COL],
			["環外側", sp + dir * (ring_r + band), table],
			["環內側", sp + dir * (ring_r - band), table],
		]
		for c in checks:
			var p: Vector2 = c[1]
			if p.x < 3.0 or p.y < 3.0 or p.x > _size.x - 4.0 or p.y > _size.y - 4.0:
				continue
			if p.x > _size.x - 140.0 and p.y < 150.0:
				continue   ## 右上角的暫停鈕蓋在最上面
			if not _flower_under(p):
				continue
			seen[c[0]] += 1
			if not _close(img.get_pixelv(Vector2i(p)), c[2]):
				wrong += 1
	_wrong += wrong
	var enough: bool = seen["球外圈"] >= 16 and seen["球細邊"] >= 16 and seen["環外側"] >= 8 and seen["環內側"] >= 8
	if not enough:
		_wrong += 1
	print("  %s 留邊檢查：底下有花的取樣點 %s，顏色不對 %d 個%s" % [name, seen, wrong, "" if enough else "（取樣點太少，這張沒有檢查到）"])


func _process(_delta: float) -> bool:
	if _wait > 0:
		if _freeze:
			_game.set_process(false)
			_game.queue_redraw()
		_wait -= 1
		if _wait == 0:
			var name: String = "zen_%s.png" % _shots[_i][0]
			var img: Image = _vp.get_texture().get_image()
			img.save_png("res://build/" + name)
			print("saved ", name, "  flowers=", _game._garden.flowers.size())
			if _shots[_i][0] == "flash":
				_check_flash(img)
			elif _freeze:
				_check_keyline(img, name)
		return false
	_i += 1
	if _i >= _shots.size():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.override_path))
		print("留邊檢查通過" if _wrong == 0 else "留邊檢查有 %d 處不對" % _wrong)
		quit(1 if _wrong > 0 else 0)
		return true
	(_shots[_i][1] as Callable).call()
	_wait = 4
	return false
