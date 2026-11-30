extends SceneTree
## 驗證暫停：凍結、倒數後重新彈起、落地寬限中暫停先結算、切到背景自動暫停、單幀時間上限。
## 用法：godot --headless --path . -s tests/sim_pause.gd   （有任何一項不過，結束碼是 1）

var game: Node2D
var DT := 1.0 / 60.0
var _ran := false
var _fails := 0


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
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


## 在環離球 <= gap 時揮一下，回傳這一球的判定
func _play_one_gap(gap: float) -> String:
	var swung := false
	var n0: int = game.round_log.size()
	var frames := 0
	while game.round_log.size() == n0 and game.state != "dead" and frames < 400:
		frames += 1
		var falling: bool = game.state == "air" and game._now() >= game._t_apex
		if not swung and falling and game._ring_gap_at(game._now()) <= gap:
			swung = true
			for i in 3:
				_feed(6.0)
			continue
		_feed(0.0)
	return game.round_log[-1]["grade"] if game.round_log.size() > n0 else "timeout"


func _run() -> void:
	print("A. 首頁與結算時按暫停沒有作用")
	_check(game.pause_game() == false and not game.paused, "首頁：pause_game() 回傳 false")

	print("B. 打球中暫停：整個模擬凍結")
	game.start_game("endless")
	_check(_play_one_gap(40.0) == "perfect", "先打一球 perfect（分數 %d）" % game.score)
	for i in 20:
		_feed(0.0)
	_check(game.pause_game() and game.paused, "pause_game() 回傳 true")
	var h0: float = game.ball_h
	var t0: float = game._now()
	var n0: int = game._up_hist.size()
	var score0: int = game.score
	var streak0: int = game.streak
	for i in 180:
		_feed(6.0 if i % 20 < 3 else 0.0)   ## 暫停中亂晃 3 秒
	_check(game.ball_h == h0, "球的高度沒動（%.3f m）" % game.ball_h)
	_check(game._now() == t0, "遊戲時鐘沒走")
	_check(game._up_hist.size() == n0, "暫停中的晃動沒有記進揮擊歷史")
	_check(game.state == "air" and game.round_log.size() == 1, "沒有多判定任何一球")

	print("C. 繼續：球回到拍面、倒數、再用原本的力道彈起")
	var launch0: float = game.last_launch
	game.resume_game()
	_check(game.state == "ready" and not game.paused and game.ball_h == 0.0, "進入倒數（state = ready），球在拍面上")
	var frames := 0
	var saw := {}
	while game.state == "ready" and frames < 400:
		saw[int(ceil(game.ready_left / game.READY_STEP))] = true
		_feed(0.0)
		frames += 1
	_check(saw.has(3) and saw.has(2) and saw.has(1), "倒數經過 3、2、1")
	_check(abs(frames * DT - game.resume_countdown) < 0.05, "倒數 %.2f 秒（設定 %.2f）" % [frames * DT, game.resume_countdown])
	_check(game.state == "air" and is_equal_approx(game.v_up, launch0), "倒數完球用原本的力道彈起（%.2f m/s）" % game.v_up)
	_check(game.score == score0 and game.streak == streak0, "分數 %d、連擊 %d 都保留" % [game.score, game.streak])
	_check(_play_one_gap(40.0) == "perfect", "彈起後照常判定：這球 perfect")

	print("D. 倒數中再按暫停，繼續後倒數重來")
	for i in 30:
		_feed(0.0)
	game.pause_game()
	game.resume_game()
	for i in 30:
		_feed(0.0)
	_check(game.pause_game() and game.state == "ready", "倒數中可以再暫停")
	game.resume_game()
	_check(is_equal_approx(game.ready_left, game.resume_countdown), "倒數從頭開始")
	while game.state == "ready":
		_feed(0.0)

	print("E. 球已落地、寬限中暫停：先結算這一球，不能當成免費重來")
	var guard := 0
	while game.state != "settle" and guard < 600:
		_feed(0.0)
		guard += 1
	var logn: int = game.round_log.size()
	var paused_ok: bool = game.pause_game()
	_check(game.round_log.size() == logn + 1 and game.round_log[-1]["grade"] == "miss", "暫停前先判定了這一球（miss）")
	_check(paused_ok and game.paused and game.state == "air", "然後才暫停")

	print("F. 暫停中選主選單")
	game.quit_to_menu()
	_check(game.state == "menu" and not game.paused, "回到首頁，不再暫停")

	print("G. App 切到背景 / 失去焦點 → 自動暫停")
	for what in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		game.start_game("endless")
		for i in 10:
			_feed(0.0)
		game.notification(what)
		_check(game.paused, "通知 %d → 暫停" % what)
		game.quit_to_menu()
	game.start_game("endless")
	for i in 10:
		_feed(0.0)
	game._on_backgrounded()
	_check(game.paused, "Web 分頁切到背景 → 暫停")
	game.quit_to_menu()
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not game.paused, "在首頁失去焦點不會進入暫停")

	print("H. 單幀時間上限：卡頓或剛回到前景時球不會一下飛掉")
	game.start_game("endless")
	var t1: float = game._now()
	game._process(5.0)
	_check(abs(game._now() - t1 - game.MAX_FRAME) < 0.0001, "一幀給 5 秒，遊戲只前進 %.2f 秒" % (game._now() - t1))
	_check(game.state == "air", "球還在空中")

	print("")
	print("全部通過" if _fails == 0 else "有 %d 項沒過" % _fails)
	quit(1 if _fails > 0 else 0)
