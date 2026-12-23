extends SceneTree
## 驗證廣告試裝（scripts/ads.gd ＋ 開發者面板的兩顆測試按鈕）。
## 在電腦上跑的時候，外掛給的是「假廣告」（Mock）：流程與回報和真的 SDK 一樣，所以這裡驗的是
## 我們自己這一段有沒有接對（載入 → 播放 → 暫停遊戲 → 關閉 → 獎勵），不是 Google 的 SDK。
## iPhone 上真的 SDK 能不能用，只能在實機上確認。
## 這支測試結束時如果當掉（結束碼 134），多半是又把 lambda 交給了外掛的 static 變數，見 ads.gd 的 start()。
## 用法：godot --headless --path . -s tests/sim_ads.gd   （有任何一項不過，結束碼是 1）

var game: Node2D
var hud: Node
var ads: Node
var _fails := 0
var _done := false
var _seen: Array[String] = []     ## 依序收到的進度文字
var _closed: Array = []           ## 依序收到的 closed(kind, rewarded)


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	hud = game.get_node("HUD")
	_run.call_deferred()


func _process(_d: float) -> bool:
	return _done


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 等到 cond() 成立，最多等 secs 秒（遊戲內時間）
func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await process_frame
		t += root.get_process_delta_time()
	return cond.call()


func _mock(plugin_name: String) -> Node:
	return MobileSingletonPlugin._get_plugin(plugin_name) as Node


func _first_button(n: Node) -> Button:
	if n is Button:
		return n
	for c in n.get_children():
		var b := _first_button(c)
		if b:
			return b
	return null


func _panel_fits(label: String) -> void:
	var panel: Control = hud.get_node("Panel")
	var r: Rect2 = panel.get_global_rect()
	var vp: Vector2 = root.get_visible_rect().size
	_check(r.position.y >= 0.0 and r.end.y <= vp.y and r.position.x >= 0.0 and r.end.x <= vp.x,
		"%s：開發者面板在畫面內（上緣 %.0f、下緣 %.0f，畫面高 %.0f）" % [label, r.position.y, r.end.y, vp.y])


func _run() -> void:
	await _frames(3)
	ads = hud.get_node_or_null("Ads")
	Engine.time_scale = 6.0   ## 假廣告的載入與倒數用的是遊戲內時間，調快省時間

	print("A. 開發者面板多了兩顆測試按鈕，面板沒有被撐出畫面")
	var b_int: Button = hud.get_node_or_null("Panel/VBox/Tests/AdInterstitial")
	var b_rew: Button = hud.get_node_or_null("Panel/VBox/Tests/AdRewarded")
	_check(ads != null and b_int != null and b_rew != null, "有 Ads 節點與「ad: interstitial」「ad: rewarded」兩顆按鈕")
	if ads == null or b_int == null or b_rew == null:
		_finish()
		return
	var ref: Button = hud.get_node("Panel/VBox/Tests/TestSound")
	_check(b_int.custom_minimum_size == ref.custom_minimum_size
		and b_int.get_theme_font_size("font_size") == ref.get_theme_font_size("font_size"), "按鈕的大小、字級和其他測試按鈕一樣")
	ads.status_changed.connect(func(t: String): _seen.append(t))
	ads.closed.connect(func(kind: String, rewarded: bool): _closed.append([kind, rewarded]))
	game.save.tutorial_seen = true
	hud.dev_mode = true
	hud.get_node("Menu").visible = false
	game.start_game("zen")
	await _frames(2)
	hud.get_node("Buttons/Tune").pressed.emit()
	await _frames(3)
	_check(hud.get_node("Panel").visible, "遊戲中打開開發者面板")
	_panel_fits("冥想模式（滑桿最多的模式）")

	print("B. 還沒按測試按鈕之前：什麼都沒啟動")
	_check(ads.status == "" and ads.busy == "" and not ads._started and not ads.sdk_ready, "廣告沒有初始化、沒有載入")
	_check(ads.backend() == "mock", "在電腦上執行：用外掛的假廣告（backend = %s）" % ads.backend())
	_check(not _mock("PoingGodotAdMob")._is_initialized, "SDK 沒有被初始化")

	print("C. 插頁廣告：載入 → 播放前暫停遊戲 → 關掉")
	_check(game.state == "air" and not game.paused, "球正在打")
	b_int.pressed.emit()
	_check(ads.busy == "interstitial" and ads._started and _seen[-1].begins_with("interstitial: loading"), "按下去 → %s" % _seen[-1])
	b_rew.pressed.emit()
	_check(_seen[-1] == "interstitial: still busy" and ads.busy == "interstitial", "載入中再按另一顆 → 不會重複載入（%s）" % _seen[-1])
	var shown: bool = await _until(func(): return _seen.has("interstitial: on screen"), 5.0)
	_check(shown and _seen.has("interstitial: loaded, showing"), "載入完成並播放")
	_check(game.paused, "廣告蓋上來時遊戲已經暫停")
	var m_int: Node = _mock("PoingGodotAdMobInterstitialAd")
	var close_btn: Button = _first_button(m_int)
	_check(close_btn != null and close_btn.is_visible_in_tree(), "假廣告畫面有關閉鈕")
	var hits_before: int = game.zen_hits
	var t_before: float = game.zen_time
	await _frames(30)
	_check(is_equal_approx(game.zen_time, t_before) and game.zen_hits == hits_before, "廣告播放期間遊戲時間沒有走")
	if close_btn:
		close_btn.pressed.emit()
	var closed_ok: bool = await _until(func(): return _closed.size() == 1, 3.0)
	_check(closed_ok and _closed[0] == ["interstitial", false] and ads.busy == "" and ads.status == "interstitial: closed",
		"關掉 → %s，回到閒置" % ads.status)
	_check(ads.sdk_ready, "SDK 回報初始化完成")
	await _frames(2)
	_check(game.paused and hud.get_node("Pause").visible, "關掉廣告後停在暫停頁（由玩家按「繼續」）")
	_check(hud.get_node("Panel/VBox/Title").text == "ads: interstitial: closed" and hud.get_node("Panel").visible,
		"面板標題顯示結果：%s" % hud.get_node("Panel/VBox/Title").text)
	_check(String(hud.get_node("Top/Debug").text).contains("ads: interstitial: closed"), "除錯文字最後一行也有")
	_panel_fits("顯示廣告進度時")
	game.resume_game()
	await _until(func(): return game.state == "air" and not game.paused, 6.0)
	_check(game.state == "air" and not game.paused, "按繼續 → 倒數完球重新彈起")

	print("D. 獎勵廣告：看完才有獎勵")
	_seen.clear()
	b_rew.pressed.emit()
	shown = await _until(func(): return _seen.has("rewarded: on screen"), 5.0)
	_check(shown and game.paused, "載入、播放，遊戲暫停")
	var m_rew: Node = _mock("PoingGodotAdMobRewardedAd")
	var earned: bool = await _until(func(): return m_rew._reward_earned, 12.0)
	_check(earned, "假廣告倒數 8 秒結束")
	m_rew._close_btn_node.pressed.emit()
	closed_ok = await _until(func(): return _closed.size() == 2, 3.0)
	_check(closed_ok and _closed[1] == ["rewarded", true] and ads.status == "rewarded: closed, reward yes",
		"看完再關 → %s" % ads.status)
	_check(_seen.has("rewarded: reward earned (10 coins)"), "收到獎勵內容（假廣告給的是 10 coins）")

	print("E. 獎勵廣告：中途關掉沒有獎勵")
	_seen.clear()
	b_rew.pressed.emit()
	shown = await _until(func(): return _seen.has("rewarded: on screen"), 5.0)
	await _until(func(): return m_rew._time_elapsed >= 5.5, 8.0)
	m_rew._close_btn_node.pressed.emit()     ## 還沒看完就按關閉 → 假廣告會先問「確定要關嗎」
	await _frames(2)
	_check(ads.busy == "rewarded" and m_rew._popup_visible, "還沒看完按關閉：先跳確認，廣告還在")
	m_rew._on_close_video_confirmed()
	closed_ok = await _until(func(): return _closed.size() == 3, 3.0)
	_check(closed_ok and _closed[2] == ["rewarded", false] and ads.status == "rewarded: closed, reward no",
		"確定關掉 → %s" % ads.status)
	_check(not _seen.has("rewarded: reward earned (10 coins)"), "沒有收到獎勵")

	print("F. 一般模式的面板也放得下；沒有廣告的平台會說明原因")
	game.resume_game()
	await _until(func(): return not game.paused and game.state == "air", 6.0)
	game.to_menu()
	game.start_game("endless")
	hud._refresh_sliders(true)
	await _frames(3)
	_panel_fits("一般模式")
	_check(ads.why_none().contains(OS.get_name()), "Web 版按了會顯示：%s" % ads.why_none())

	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("")
	print("全部通過" if _fails == 0 else "有 %d 項沒過" % _fails)
	_done = true
	quit(1 if _fails > 0 else 0)
