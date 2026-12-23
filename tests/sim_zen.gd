extends SceneTree
## 驗證冥想模式：節奏和一般模式一樣（約 1.3 秒一下）、不會失敗、各判定開什麼花、花的壽命與上限、
## 暫停／結束流程、不影響一般模式的分數與物理、首頁入口與結束頁。
## 用法：godot --headless --path . -s tests/sim_zen.gd   （有任何一項不過，結束碼是 1）

var game: Node2D
var hud: Node
var DT := 1.0 / 60.0
var _ran := false
var _fails := 0
var _stopped_count := 0
var _finished: Array = []


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	hud = game.get_node("HUD")
	game.stopped.connect(_on_stopped)
	game.zen_finished.connect(_on_finished)


func _on_stopped(_streak: int, _score: int, _st: Dictionary) -> void:
	_stopped_count += 1


func _on_finished(hits: int, seconds: float, counts: Dictionary) -> void:
	_finished.append([hits, seconds, counts])


func _process(_d: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run()
	return true


var _lean := Vector2.ZERO   ## 手機歪向哪邊（m/s²，螢幕座標）；歪著拿球就會往那邊飄


func _feed(up: float) -> void:
	game._on_sample(Vector3(0, 0, up), Vector3(_lean.x, -_lean.y, -9.8))
	game._process(DT)


func _all_inside(vp: Vector2) -> bool:
	for f in game._garden.flowers:
		var p: Vector2 = f["pos"]
		if p.x < 0.0 or p.y < 0.0 or p.x > vp.x or p.y > vp.y:
			return false
	return true


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


## 在環離球 <= gap 時揮一下（gap < 0 = 不揮），回傳這一球的判定
func _play_one_gap(gap: float) -> String:
	var swung := false
	var n0: int = game.round_log.size()
	var frames := 0
	while game.round_log.size() == n0 and frames < 600:
		frames += 1
		var falling: bool = game.state == "air" and game._now() >= game._t_apex
		if not swung and gap >= 0.0 and falling and game._ring_gap_at(game._now()) <= gap:
			swung = true
			for i in 3:
				_feed(6.0)
			continue
		_feed(0.0)
	return game.round_log[-1]["grade"] if game.round_log.size() > n0 else "timeout"


func _mains() -> int:
	return game._garden.flowers.filter(func(f): return f["kind"] == "main").size()


func _smalls() -> int:
	return game._garden.flowers.filter(func(f): return f["kind"] == "small").size()


func _buds() -> int:
	return game._garden.flowers.filter(func(f): return f["kind"] == "bud").size()


## 所有某一種花的半徑是不是都在 lo..hi 之間
func _radii_within(kind: String, lo: float, hi: float) -> bool:
	for f in game._garden.flowers:
		if f["kind"] == kind and (f["r"] < lo or f["r"] > hi):
			return false
	return true


func _run() -> void:
	var garden = game._garden
	var best0: int = game.best_score

	print("A. 節奏：和一般模式全力一球一樣，約 1.3 秒一下")
	game.start_game("zen")
	_check(game.zen_mode and game.state == "air", "進入冥想模式")
	_check(abs(game.gravity_m - 8.0 * game.zen_apex / (game.zen_airtime * game.zen_airtime)) < 0.001,
		"重力 %.2f m/s²（一般模式 %.1f）" % [game.gravity_m, game.endless_gravity])
	## 一般模式全力一球（PERFECT）在空中多久：2v/g
	var normal_air: float = 2.0 * game.endless_launch / game.endless_gravity
	_check(abs(game.zen_airtime / normal_air - 1.0) < 0.01 and abs(game.full_launch / game.endless_launch - 1.0) < 0.01
		and abs(game.gravity_m / game.endless_gravity - 1.0) < 0.01,
		"滯空 %.2f 秒、起跳 %.2f m/s，和一般模式（%.2f 秒、%.1f m/s）差不到 1%%" % [game.zen_airtime, game.full_launch, normal_air, game.endless_launch])
	_check(is_equal_approx(game.lateral_gain, game.endless_lateral_gain), "傾斜係數 %.0f，和一般模式一樣" % game.lateral_gain)
	var apex: float = game.full_launch * game.full_launch / (2.0 * game.gravity_m)
	_check(abs(apex - game.zen_apex) < 0.001, "彈的高度 %.2f m，和一般模式全力一球（%.2f m）一樣" % [apex, 5.9 * 5.9 / 19.6])
	var frames := 0
	var n0: int = game.round_log.size()
	while game.round_log.size() == n0 and frames < 600:
		_feed(0.0)
		frames += 1
	_check(abs(frames * DT - (game.zen_airtime + game.grace_after)) < 0.05, "一下 %.2f 秒" % (frames * DT))

	print("B. 不會失敗：連續 10 球都不揮，球照樣彈")
	var launch0: float = game.full_launch
	for i in 10:
		_play_one_gap(-1.0)
	_check(game.state == "air" and _stopped_count == 0, "11 次 MISS 之後還在打，沒有結束")
	_check(is_equal_approx(game.v_up + game.gravity_m * 0.0, game.v_up) and is_equal_approx(game.last_launch, launch0),
		"每一球的力道都一樣（%.2f m/s），節奏不會越來越快" % game.last_launch)
	_check(game.zen_hits == 0 and garden.flowers.size() == 0, "沒揮到：下數 0、沒有花")

	print("C. 開花：PERFECT 大朵＋5 朵小的、GOOD 中朵＋3 朵小的、BAD 一個花苞")
	_check(_play_one_gap(40.0) == "perfect", "打一球 PERFECT")
	_check(_mains() == 1 and _smalls() == 5 and garden.flowers[0]["glow"], "落點 1 朵大花（有金色光暈）、周圍 5 朵小花")
	var big_r: float = garden.flowers[0]["r"]
	_check(_play_one_gap(150.0) == "good", "打一球 GOOD")
	_check(_mains() == 2 and _smalls() == 8, "多 1 朵中花、3 朵小花")
	var mid_r: float = garden.flowers.filter(func(f): return f["kind"] == "main")[1]["r"]
	_check(big_r > mid_r, "PERFECT 的花（半徑 %.0f）比 GOOD（%.0f）大" % [big_r, mid_r])
	var k: float = game.zen_flower_size
	_check(is_equal_approx(k, 1.25) and big_r >= 94.0 * k and big_r <= 108.0 * k and mid_r >= 62.0 * k and mid_r <= 74.0 * k
		and _radii_within("small", 15.0 * k, 38.0 * k), "大小是 1.25 倍：大花直徑約 %.0f px、中花約 %.0f px" % [big_r * 2.0, mid_r * 2.0])
	_check(_play_one_gap(300.0) == "bad", "打一球 BAD")
	_check(_buds() == 1 and _mains() == 2 and _smalls() == 8, "只多一個花苞")
	_check(_play_one_gap(-1.0) == "miss" and garden.flowers.size() == 11, "MISS 不開花")
	_check(game.zen_hits == 3, "下數 3（PERFECT、GOOD、BAD 各算一下，MISS 不算）")
	var vp: Vector2 = game.get_viewport_rect().size
	_check(_all_inside(vp), "所有的花都在畫面內")

	print("D. 不動到一般模式的分數與最佳紀錄")
	_check(game.score == 0 and game.streak == 0 and game.best_score == best0, "分數 0、連擊 0、最佳成績沒變")

	print("E. 介面：不顯示判定字樣")
	_check(hud.get_node("Top/Judge").text == "", "PERFECT / GOOD 等字樣沒有出現")

	print("F. 暫停：計時停住，繼續之後照樣用同樣的力道彈起")
	for i in 30:
		_feed(0.0)
	var t_before: float = game.zen_time
	_check(game.pause_game(), "可以暫停")
	hud._process(DT)
	_check(hud.get_node("Pause").visible and hud.get_node("Pause/VBox/Menu").text == "END", "暫停頁的第二顆按鈕是「結束」")
	for i in 200:
		_feed(0.0)
	game.resume_game()
	while game.state == "ready":
		_feed(0.0)
	_check(is_equal_approx(game.zen_time, t_before), "暫停與倒數期間不計時（%.1f 秒）" % game.zen_time)
	_check(is_equal_approx(game.v_up, launch0), "倒數完用冥想的力道彈起")
	_check(_play_one_gap(40.0) == "perfect" and game.zen_hits == 4, "繼續後照常判定與計數")

	print("G. 花慢慢淡出：一開好就開始變淡，約 %d 秒淡到消失；畫面上最多 %d 朵" % [int(game.zen_flower_life), garden.MAX_FLOWERS])
	var life_s: float = game.zen_flower_life
	_check(is_equal_approx(game.zen_fade_from, 0.0) and is_equal_approx(garden.fade_from, 0.0), "預設從一開好就開始變淡（zen_fade_from = 0）")
	garden.clear()
	garden.bloom(vp * 0.5, "perfect", vp)
	garden.bloom(vp * 0.5, "bad", vp)
	var main: Dictionary = garden.flowers[0]
	var t := 0.0
	var prev := 1.0          ## 大花上一步的不透明度
	var biggest_drop := 0.0  ## 相鄰兩步（半秒）之間最多淡了多少
	var never_back := true   ## 不透明度只會往下，不會忽然變回來
	var last_seen := 1.0     ## 大花被拿掉之前最後一次畫出來的不透明度
	var at_10 := -1.0
	var at_half := -1.0
	var half_counts: Array = []
	while t < life_s * 1.1:
		garden.step(0.5, true)
		t += 0.5
		if main["age"] < main["life"]:
			var now_a: float = garden._fade(main["age"], main["life"])
			biggest_drop = maxf(biggest_drop, prev - now_a)
			if now_a > prev + 0.000001:
				never_back = false
			prev = now_a
			last_seen = now_a
			if is_equal_approx(t, 10.0):
				at_10 = now_a
			if is_equal_approx(t, life_s * 0.5):
				at_half = now_a
				half_counts = [_mains(), _smalls(), _buds()]
	_check(at_10 < 0.9 and abs(at_10 - (1.0 - 10.0 / life_s)) < 0.03, "開了 10 秒：已經看得出變淡（剩 %d%%）" % int(round(at_10 * 100.0)))
	_check(half_counts == [1, 5, 0] and abs(at_half - 0.5) < 0.03,
		"過了一半（%d 秒）：大花小花都還在，淡到剩 %d%%；BAD 的花苞只留四成時間，已經消失" % [int(life_s * 0.5), int(round(at_half * 100.0))])
	_check(never_back and biggest_drop < 0.5 / life_s * 1.2 and biggest_drop < 0.02,
		"整段都是慢慢淡：每半秒最多淡 %.1f%%，沒有突然變淡的那一下" % (biggest_drop * 100.0))
	_check(last_seen < 0.02, "被拿掉之前已經淡到看不見（剩 %.1f%%），不會「啪」一下不見" % (last_seen * 100.0))
	_check(garden.flowers.size() == 0, "超過壽命：全部消失")
	garden.fade_from = 0.7
	_check(garden._fade(life_s * 0.5, life_s) == 1.0 and abs(garden._fade(life_s * 0.85, life_s) - 0.5) < 0.001,
		"zen fade from 調回 0.7 = 第一版的做法（前七成不變、最後三成才淡）")
	garden.fade_from = 0.0
	for i in 80:
		garden.bloom(vp * 0.5, "perfect", vp)
	_check(garden.flowers.size() == garden.MAX_FLOWERS, "一口氣開 480 朵 → 只留最新的 %d 朵" % garden.flowers.size())

	print("H. 結束：停在花園，回報下數與時間")
	game.pause_game()
	hud.get_node("Pause/VBox/Menu").pressed.emit()
	_check(game.state == "zen_end" and not game.paused, "按「結束」→ 進入結束頁（state = zen_end）")
	_check(_finished.size() == 1 and _finished[0][0] == 4 and abs(_finished[0][1] - game.zen_time) < 0.001,
		"回報：拍了 %d 下、%.0f 秒" % [_finished[0][0], _finished[0][1]])
	hud._process(DT)
	_check(hud.get_node("ZenEnd").visible and not hud.get_node("Pause").visible and not hud.get_node("PauseBtn").visible,
		"結束頁出現，暫停頁與暫停鈕收起來")
	_check(hud.get_node("ZenEnd/VBox/Headline").text.contains("4"), "結束頁標題：%s" % hud.get_node("ZenEnd/VBox/Headline").text)
	var kept: int = garden.flowers.size()
	for i in 600:
		_feed(0.0)
	_check(garden.flowers.size() == kept and game.state == "zen_end", "結束頁放 10 秒，花不會繼續變老消失")
	_check(_stopped_count == 0, "全程沒有觸發一般模式的結算")

	print("I. 再來一次／回主選單")
	hud.get_node("ZenEnd/VBox/Again").pressed.emit()
	_check(game.state == "air" and game.zen_mode and game.zen_hits == 0 and garden.flowers.size() == 0 and game.zen_time == 0.0,
		"再來一次：下數、時間、花都歸零，仍是冥想模式")
	hud._process(DT)
	_check(not hud.get_node("ZenEnd").visible, "結束頁收起來")
	game.pause_game()
	game.zen_finish()
	hud.get_node("ZenEnd/VBox/Menu").pressed.emit()
	hud._process(DT)
	_check(game.state == "menu" and not game.zen_mode and hud.get_node("Menu").visible, "主選單：回到首頁")

	print("J. 回一般模式：物理與規則都還原")
	game.save.tutorial_seen = true
	hud.get_node("Menu/VBox/Endless").pressed.emit()
	_check(not game.zen_mode and is_equal_approx(game.gravity_m, 9.8) and is_equal_approx(game.full_launch, 5.9)
		and is_equal_approx(game.lateral_gain, 150.0), "重力 9.8、起跳 5.9、傾斜係數 150")
	_check(_play_one_gap(40.0) == "perfect" and game.score == 3 and garden.flowers.size() == 0, "PERFECT +3 分，不開花")
	hud._process(DT)
	_check(hud.get_node("Top/Judge").text == "PERFECT", "判定字樣照常顯示")
	game.pause_game()
	hud._process(DT)
	_check(hud.get_node("Pause/VBox/Menu").text == "menu", "暫停頁的第二顆按鈕是「主選單」")
	game.quit_to_menu()
	game.start_game("endless")
	_play_one_gap(-1.0)
	_play_one_gap(-1.0)
	_check(game.state == "dead" and _stopped_count == 1, "連續兩球沒接好照樣結束")
	game.to_menu()

	print("K. 第一次玩就按「冥想」：先看教學，看完直接進冥想")
	game.save.tutorial_seen = false
	hud.get_node("Menu/VBox/Zen").pressed.emit()
	_check(hud.get_node("Tutorial").visible and game.state == "menu", "跳出教學，還沒開始")
	hud.get_node("Tutorial/VBox/Skip").pressed.emit()
	_check(game.state == "air" and game.zen_mode and game.save.tutorial_seen, "略過後直接進冥想模式")
	hud.get_node("Menu").visible = true
	game.to_menu()
	hud.get_node("Menu/VBox/Zen").pressed.emit()
	_check(not hud.get_node("Tutorial").visible and game.zen_mode and game.state == "air", "第二次按就直接開始")

	print("L. 木魚聲準備好了")
	var sfx: Node = game.get_node("Sfx")
	var ok_sfx: bool = sfx._zen_todo.is_empty()
	var made := 0
	for nm in sfx.MUYU:
		var got: Array = sfx._streams[nm]
		made += got.size()
		if got.size() != sfx.MUYU[nm].size():
			ok_sfx = false
		for w in got:
			if not (w is AudioStreamWAV) or (w as AudioStreamWAV).data.size() < 1000:
				ok_sfx = false
	_check(ok_sfx, "四種木魚聲都已合成（含變化版共 %d 個）" % made)

	print("L2. 花的大小可以調（tune 面板的 zen flower size x），下一朵就生效")
	garden.clear()
	game.zen_flower_size = 2.0
	_check(_play_one_gap(40.0) == "perfect" and _radii_within("main", 188.0, 216.0) and _radii_within("small", 30.0, 76.0),
		"調成 2 倍：下一朵大花半徑 %.0f px" % garden.flowers[0]["r"])
	game.zen_flower_size = 1.0
	garden.clear()
	_check(_play_one_gap(40.0) == "perfect" and _radii_within("main", 94.0, 108.0), "調成 1 倍：半徑 %.0f px（第一版的大小）" % garden.flowers[0]["r"])
	game.zen_flower_size = 1.25
	garden.clear()
	_check(_play_one_gap(300.0) == "bad" and _buds() == 1 and _radii_within("bud", 17.0 * 1.25, 22.0 * 1.25), "調回預設的 1.25 倍：花苞也跟著變")
	var rows_shown: Array = []
	hud._refresh_sliders(true)
	for r in hud._slider_rows:
		if (r[0] as Control).visible:
			rows_shown.append(r[3])
	_check(rows_shown.has("zen_flower_size") and rows_shown.has("zen_fade_from") and rows_shown.has("zen_keyline") and rows_shown.has("zen_rim")
		and not rows_shown.has("move_damping") and rows_shown.size() <= 20,
		"冥想模式的 tune 面板有大小、淡出、留邊的滑桿，共 %d 列（16:9 的螢幕放得下 20 列）" % rows_shown.size())

	print("M. 球落在牆邊、角落：周圍的小花不會跑出畫面")
	var spots := [Vector2(40, 40), Vector2(vp.x - 40, 40), Vector2(40, vp.y - 40), Vector2(vp.x - 40, vp.y - 40),
		Vector2(vp.x * 0.5, 40), Vector2(40, vp.y * 0.5)]
	var edge_ok := true
	var edge_total := 0
	for sp in spots:
		garden.clear()
		for i in 30:
			garden.bloom(sp, "perfect", vp)
		edge_total += garden.flowers.size()
		if not _all_inside(vp):
			edge_ok = false
	_check(edge_ok, "四個角落＋兩個邊各開 30 次（共 %d 朵）全部在畫面內" % edge_total)

	print("N. 連續打 3 分鐘：判定隨機、手機一直歪向右下讓球去撞牆")
	game.to_menu()
	game.start_game("zen")
	var best1: int = game.best_score   ## J 段在一般模式拿過分，所以和開頭的 best0 不一樣
	_lean = Vector2(2.0, 1.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var want_hits := 0
	var most := 0
	var balls := 0
	var soak_inside := true
	while game.zen_time < 180.0 and balls < 200:
		balls += 1
		if _play_one_gap([40.0, 150.0, 300.0, -1.0][rng.randi() % 4]) != "miss":
			want_hits += 1
		most = maxi(most, garden.flowers.size())
		if not _all_inside(vp):
			soak_inside = false
	_lean = Vector2.ZERO
	_check(game.state == "air" and game.zen_mode and _stopped_count == 1, "%d 球之後還在打（沒有結束、沒有卡住）" % balls)
	_check(abs(game.zen_time / balls - (game.zen_airtime + game.grace_after)) < 0.06, "平均 %.2f 秒一下" % (game.zen_time / balls))
	_check(game.zen_hits == want_hits, "下數 %d，和實際打到的次數一致" % game.zen_hits)
	_check(most <= garden.MAX_FLOWERS and most > 60, "畫面上的花最多 %d 朵（上限 %d）" % [most, garden.MAX_FLOWERS])
	_check(soak_inside, "撞牆時開的花也都在畫面內")
	_check(game.score == 0 and game.streak == 0 and game.best_score == best1, "分數、連擊、最佳成績都沒動")

	print("O. 每一球都 PERFECT 連打 80 秒：花的數量碰不到上限（碰到的話，還看得到的花會突然被拿掉）")
	game.to_menu()
	game.start_game("zen")
	var most_p := 0
	var balls_p := 0
	while game.zen_time < 80.0 and balls_p < 200:
		balls_p += 1
		_play_one_gap(40.0)
		most_p = maxi(most_p, garden.flowers.size())
	_check(game.zen_hits == balls_p and most_p < garden.MAX_FLOWERS,
		"%d 球全 PERFECT，畫面上的花最多 %d 朵（上限 %d）" % [balls_p, most_p, garden.MAX_FLOWERS])

	print("")
	print("全部通過" if _fails == 0 else "有 %d 項沒過" % _fails)
	quit(1 if _fails > 0 else 0)
