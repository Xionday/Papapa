extends SceneTree
## 驗證觸覺回饋的邏輯（實際震起來的手感只能在手機上試）：
## 擊球分級、回合結束三連震、撞牆強度隨速度、首頁滾動越快越密越強、靠在牆邊不會一直震、開關關掉就全停。
## 用法：godot --headless --path . -s tests/sim_haptic.gd   （有任何一項不過，結束碼是 1）

var game: Node2D
var sensor: Node
var DT := 1.0 / 60.0
var _ran := false
var _fails := 0


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	sensor = game.get_node("SensorBridge")


func _process(_d: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run()
	return true


## 推進一幀。tilt = 手機傾斜（m/s²，螢幕座標：x 右、y 下）
func _feed(up: float, tilt: Vector2 = Vector2.ZERO) -> void:
	game._on_sample(Vector3(0, 0, up), Vector3(tilt.x, -tilt.y, -9.8))
	game._process(DT)
	sensor._step_queue(DT)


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


## 首頁：用固定傾斜滾 seconds 秒，回傳這段期間的震動紀錄
func _roll(tilt: Vector2, seconds: float) -> Array:
	sensor.buzz_log.clear()
	var out: Array = []
	var t := 0.0
	while t < seconds:
		_feed(0.0, tilt)
		out.append_array(sensor.buzz_log)
		sensor.buzz_log.clear()
		t += DT
	return out


func _reset_idle(pos: Vector2) -> void:
	game.to_menu()
	_feed(0.0)
	game.idle_pos = pos
	game.idle_vel = Vector2.ZERO
	sensor.buzz_log.clear()


func _run() -> void:
	## headless 沒有真正的視窗，畫面大小不是 720×1280，所以一律用實際的畫面大小算牆的位置
	var vp: Vector2 = game.get_viewport_rect().size
	print("A. 擊球分級：打得越準震得越重")
	var got := {}
	for c in [["perfect", 40.0], ["good", 150.0], ["bad", 300.0], ["miss", -2.0]]:
		game.start_game("endless")
		sensor.buzz_log.clear()
		var grade := _play_one_gap(c[1])
		var hits: Array = sensor.buzz_log.filter(func(b): return not b["texture"])
		got[c[0]] = hits[-1]["strength"] if hits.size() > 0 else -1.0
		_check(grade == c[0] and hits.size() == 1, "%-7s → 震 1 下，強度 %.2f、%d ms" % [grade, got[c[0]], hits[-1]["ms"] if hits.size() > 0 else 0])
	_check(got["perfect"] > got["good"] and got["good"] > got["bad"] and got["bad"] > got["miss"], "強度 perfect > good > bad > miss")
	_check(is_equal_approx(got["perfect"], 1.0) and is_equal_approx(got["good"], 0.6) and is_equal_approx(got["bad"], 0.3), "perfect 1.0 / good 0.6 / bad 0.3")

	print("B. 回合結束：三連震，不和最後一球的擊球震動疊在一起")
	game.start_game("endless")
	sensor.buzz_log.clear()
	var guard := 0
	while game.state != "dead" and guard < 2000:
		_feed(0.0)
		guard += 1
	var n_at_end: int = sensor.buzz_log.size()   ## 第一球 miss 的 1 下 + 結束三連震的第 1 下
	for i in 30:
		_feed(0.0)
	_check(n_at_end == 2 and sensor.buzz_log.size() == 4, "第一球 miss 震 1 下，結束時 3 下（共 %d 下）" % sensor.buzz_log.size())
	_check(is_equal_approx(sensor.buzz_log[-1]["strength"], 0.8), "三連震每下強度 0.8")

	print("C. 遊戲中撞牆：撞得越快越強")
	var wall := {}
	for speed in [150.0, 400.0, 900.0]:
		game.start_game("endless")
		_feed(0.0)
		sensor.buzz_log.clear()
		game.ball_pos = Vector2(vp.x * 0.5 - game.edge_margin - 20.0, 0.0)   ## 離右牆 20 px
		game.v_lat = Vector2(speed, 0.0)
		for i in 20:
			_feed(0.0)
		wall[speed] = sensor.buzz_log[0]["strength"] if sensor.buzz_log.size() > 0 else -1.0
		_check(sensor.buzz_log.size() == 1, "速度 %4.0f px/s → 震 1 下，強度 %.2f" % [speed, wall[speed]])
	_check(wall[150.0] < wall[400.0] and wall[400.0] < wall[900.0], "強度隨速度增加")
	_check(wall[900.0] <= game.haptic_wall + 0.001, "最強不超過 haptic_wall（%.2f）" % game.haptic_wall)

	print("D. 首頁滾動：越快震得越密、越強")
	## 斜著滾（同時有 x、y 分量）會一直撞牆，所以只測水平方向、在牆之間來回的那段
	var stats := {}
	for tilt_x in [0.3, 1.0, 3.0]:
		_reset_idle(Vector2(80.0, vp.y * 0.5))
		var log := _roll(Vector2(tilt_x, 0.0), 0.6)
		var ticks: Array = log.filter(func(b): return b["texture"])
		var avg := 0.0
		for b in ticks:
			avg += b["strength"]
		avg = avg / ticks.size() if ticks.size() > 0 else 0.0
		stats[tilt_x] = [ticks.size(), avg]
		print("     傾斜 %.1f m/s²：0.6 秒內細震 %d 下，平均強度 %.2f，球速 %.0f px/s" % [tilt_x, ticks.size(), avg, game.idle_vel.length()])
	_check(stats[0.3][0] < stats[1.0][0] and stats[1.0][0] < stats[3.0][0], "傾斜越大（滾越快）下數越多")
	_check(stats[0.3][1] < stats[3.0][1], "滾越快每一下越強")
	_check(stats[3.0][0] <= int(ceil(0.6 * game.haptic_roll_max_hz)) + 1, "不超過每秒 %d 下的上限" % int(game.haptic_roll_max_hz))

	print("E. 手機平放不動：球停著，完全不震")
	_reset_idle(vp * 0.5)
	var still := _roll(Vector2.ZERO, 2.0)
	_check(still.size() == 0, "2 秒內 0 下")
	## 手拿著會有的微小晃動（±0.05 m/s² ≈ 0.3°）也不該觸發
	_reset_idle(vp * 0.5)
	sensor.buzz_log.clear()
	var jitter: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 180:
		_feed(0.0, Vector2(rng.randfn(0.0, 0.05), rng.randfn(0.0, 0.05)))
		jitter.append_array(sensor.buzz_log)
		sensor.buzz_log.clear()
	_check(jitter.size() == 0, "手持微晃 3 秒 0 下")

	print("F. 手機立著拿（球被壓在下緣）：撞上去震一兩下之後就安靜")
	for fps in [30.0, 60.0, 120.0]:
		DT = 1.0 / fps
		_reset_idle(Vector2(vp.x * 0.5, vp.y * 0.4))
		var first := _roll(Vector2(0.0, 9.2), 2.0)     ## 約 70° 直立
		var later := _roll(Vector2(0.0, 9.2), 3.0)     ## 之後繼續拿著 3 秒
		var first_wall: Array = first.filter(func(b): return not b["texture"])
		_check(first_wall.size() >= 1 and later.size() == 0,
			"%3.0f fps：落到底時撞牆 %d 下、滾動細震 %d 下，之後 3 秒 %d 下" % [fps, first_wall.size(), first.size() - first_wall.size(), later.size()])
	DT = 1.0 / 60.0

	print("G. 首頁撞牆：強度隨速度")
	_reset_idle(Vector2(vp.x - 200.0, vp.y * 0.5))
	game.idle_vel = Vector2(300.0, 0.0)
	var soft: Array = _roll(Vector2.ZERO, 1.0).filter(func(b): return not b["texture"])
	_reset_idle(Vector2(vp.x - 200.0, vp.y * 0.5))
	game.idle_vel = Vector2(1500.0, 0.0)
	var hard: Array = _roll(Vector2.ZERO, 1.0).filter(func(b): return not b["texture"])
	_check(soft.size() >= 1 and hard.size() >= 1 and soft[0]["strength"] < hard[0]["strength"],
		"慢撞 %.2f < 快撞 %.2f" % [soft[0]["strength"] if soft.size() > 0 else -1.0, hard[0]["strength"] if hard.size() > 0 else -1.0])

	print("H. 設定關掉震動：全部不震")
	game.set_haptics(false)
	_reset_idle(Vector2(80.0, vp.y * 0.5))
	var off_roll := _roll(Vector2(3.0, 0.0), 1.0)
	game.start_game("endless")
	sensor.buzz_log.clear()
	_play_one_gap(40.0)
	_check(off_roll.size() == 0 and sensor.buzz_log.size() == 0, "滾動 0 下、擊球 0 下")
	game.set_haptics(true)
	game.start_game("endless")
	sensor.buzz_log.clear()
	_play_one_gap(40.0)
	_check(sensor.buzz_log.size() == 1, "再打開就恢復")

	print("")
	print("全部通過" if _fails == 0 else "有 %d 項沒過" % _fails)
	quit(1 if _fails > 0 else 0)
