extends CanvasLayer
## HUD：首頁、結算、暫停、設定、教學、判定字樣，以及開發者模式的除錯數值與參數滑桿。
## 給玩家看的文字都寫英文原文，顯示時由翻譯換成中文（見 i18n.gd）；開發者面板維持英文。

@onready var _game: Node2D = get_parent()
@onready var _sensor: Node = get_parent().get_node("SensorBridge")
@onready var _combo: Label = $Top/Combo
@onready var _score: Label = $Top/Score
@onready var _judge: Label = $Top/Judge
@onready var _msg: Label = $Top/Msg
@onready var _debug: Label = $Top/Debug
@onready var _panel: PanelContainer = $Panel
@onready var _sliders_box: VBoxContainer = $Panel/VBox/Sliders
@onready var _tune_btn: Button = $Buttons/Tune
@onready var _zero_btn: Button = $Buttons/Zero
@onready var _results: Control = $Results
@onready var _again_btn: Button = $Results/VBox/PlayAgain
@onready var _menu_btn: Button = $Results/VBox/Menu
@onready var _menu: Control = $Menu
@onready var _menu_box: VBoxContainer = $Menu/VBox
@onready var _dev_toggle: CheckButton = $Menu/VBox/DevRow/Dev
@onready var _menu_best: Label = $Menu/VBox/BestRow
var dev_mode: bool = false
@onready var _endless_btn: Button = $Menu/VBox/Endless
@onready var _zen_btn: Button = $Menu/VBox/Zen
@onready var _zone_mode_btn: Button = $Menu/VBox/Zone
@onready var _rubber_red: Button = $Menu/VBox/Card/CardV/Rubber/Red
@onready var _rubber_black: Button = $Menu/VBox/Card/CardV/Rubber/Black
@onready var _rubber_alt: Button = $Menu/VBox/Card/CardV/Rubber/Alt
@onready var _ball_yellow: Button = $Menu/VBox/Card/CardV/Ball/Yellow
@onready var _ball_white: Button = $Menu/VBox/Card/CardV/Ball/White
@onready var _r_reason: Label = $Results/VBox/Reason
@onready var _r_count: Label = $Results/VBox/Count
@onready var _r_best: Label = $Results/VBox/Best
@onready var _r_grades: HBoxContainer = $Results/VBox/Grades
@onready var _r_dev: Label = $Results/VBox/DevStats
@onready var _test_haptic: Button = $Panel/VBox/Tests/TestHaptic
@onready var _show_switch: Button = $Panel/VBox/Tests/ShowSwitch
@onready var _test_sound: Button = $Panel/VBox/Tests/TestSound
@onready var _zone_btn: Button = $Panel/VBox/Tests/ZoneToggle
@onready var _lat_btn: Button = $Panel/VBox/Tests/Latency
@onready var _move_btn: Button = $Panel/VBox/Tests/MoveToggle
## 暫停 / 設定 / 教學
@onready var _gear_btn: Button = $Menu/Gear
@onready var _pause_btn: Button = $PauseBtn
@onready var _countdown: Label = $Countdown
@onready var _pause: Control = $Pause
@onready var _pause_resume: Button = $Pause/VBox/Resume
@onready var _pause_menu: Button = $Pause/VBox/Menu
@onready var _settings: Control = $Settings
@onready var _settings_done: Button = $Settings/VBox/Done
@onready var _settings_howto: Button = $Settings/VBox/HowTo
@onready var _haptic_note: Label = $Settings/VBox/Card/CardV/HapticNote
@onready var _tutorial: Control = $Tutorial
## 冥想結束頁
@onready var _zen_end: Control = $ZenEnd
@onready var _zen_headline: Label = $ZenEnd/VBox/Headline
@onready var _zen_time: Label = $ZenEnd/VBox/Time
@onready var _zen_again: Button = $ZenEnd/VBox/Again
@onready var _zen_menu: Button = $ZenEnd/VBox/Menu
## 音效、震動開關各有兩顆（暫停頁、設定頁），狀態同步
@onready var _sound_toggles: Array = [
	$Pause/VBox/Card/CardV/SoundRow/Toggle, $Settings/VBox/Card/CardV/SoundRow/Toggle]
@onready var _haptic_toggles: Array = [
	$Pause/VBox/Card/CardV/HapticRow/Toggle, $Settings/VBox/Card/CardV/HapticRow/Toggle]

## name, property, min, max, step [, 哪個模式才顯示]
## 第六欄：不寫 = 每個模式都顯示；"zone" / "zen" = 只在那個模式顯示；
## "-zen" = 冥想模式不顯示（那個參數在冥想裡不起作用，或是和冥想無關的位移參數，讓出位置給冥想的滑桿）
const PARAMS := [
	["zone size x", "zone_scale", 0.5, 2.0, 0.1, "zone"],
	["zone distance x", "zone_dist_scale", 0.3, 2.0, 0.1, "zone"],
	["hit threshold m/s²", "hit_threshold", 0.5, 10.0, 0.25],
	["perfect gap px", "judge_perfect_gap", 20.0, 300.0, 10.0],
	["good gap px", "judge_good_gap", 100.0, 500.0, 10.0],
	["bad gap px", "judge_bad_gap", 200.0, 700.0, 10.0],
	["max swings per fall", "max_swings", 1.0, 6.0, 1.0],
	["grace after land s", "grace_after", 0.0, 0.3, 0.01],
	["screen width cm", "screen_width_cm", 5.0, 10.0, 0.1],
	["move px per m", "px_per_m", 1000.0, 16000.0, 250.0, "-zen"],
	["move damping", "move_damping", 0.0, 6.0, 0.25, "-zen"],
	["move deadzone m/s²", "move_deadzone", 0.2, 2.0, 0.1, "-zen"],
	["move zupt s", "move_zupt", 0.05, 0.5, 0.01, "-zen"],
	["center strength", "center_strength", 0.0, 1.0, 0.05],
	["bad launch x", "bad_launch", 0.3, 0.95, 0.05, "-zen"],
	["full launch m/s (this mode)", "full_launch", 3.0, 9.0, 0.1, "-zen"],
	["lateral gain (this mode)", "lateral_gain", 0.0, 400.0, 10.0, "-zen"],
	["wall bounce", "wall_bounce", 0.0, 1.0, 0.05],
	["show height m", "show_height", 0.2, 1.5, 0.05],
	["haptic roll strength", "haptic_roll", 0.0, 1.0, 0.05],
	["haptic roll step px", "haptic_roll_step", 20.0, 160.0, 4.0],
	["haptic wall strength", "haptic_wall", 0.0, 1.0, 0.05],
	["zen airtime s", "zen_airtime", 1.0, 3.0, 0.02, "zen"],
	["zen lateral gain", "zen_lateral_gain", 0.0, 300.0, 5.0, "zen"],
	["zen flower life s", "zen_flower_life", 15.0, 180.0, 5.0, "zen"],
	["zen fade from", "zen_fade_from", 0.0, 0.9, 0.05, "zen"],
	["zen flower size x", "zen_flower_size", 0.5, 3.0, 0.05, "zen"],
	["zen keyline px", "zen_keyline", 0.0, 30.0, 1.0, "zen"],
	["zen rim px", "zen_rim", 0.0, 14.0, 1.0, "zen"],
]

const GRADE_COLOR := {
	"perfect": Color(0.36, 0.79, 0.65),
	"good": Color(0.53, 0.72, 0.92),
	"bad": Color(0.98, 0.78, 0.46),
	"miss": Color(0.98, 0.6, 0.3),
}

var _msg_timer: float = 0.0
var _judge_timer: float = 0.0
var _last_event: String = ""
var _safe_timer: float = 0.0
var _menu_covered: bool = false       ## 首頁上面正蓋著設定或教學
var _tutorial_from_settings: bool = false
var _pending_mode: String = "endless" ## 看完第一次的教學之後要開始哪個模式
var _slider_rows: Array = []          ## 開發者面板的每一列：[列, 模式標記, 滑桿, 參數名, 數值標籤]
var _slider_mode: String = "?"        ## 面板目前是照哪個模式顯示的
const Ads := preload("res://scripts/ads.gd")
var _ads: Node                        ## 廣告（試裝階段：只有開發者面板的測試按鈕會用到，見 ads.gd）
var _ad_line: String = ""             ## 除錯文字裡的廣告進度；還沒按過測試按鈕時是空的
## 首頁內容與畫面邊緣的距離（和 main.tscn 裡 Menu/VBox 的 offset 一致）
const MENU_TOP := 120.0
const MENU_BOTTOM := 60.0
const MENU_SIDE := 44.0


func _ready() -> void:
	_panel.visible = false
	_tune_btn.pressed.connect(func():
		_panel.visible = not _panel.visible
		if _panel.visible:
			_refresh_sliders(true))
	_zero_btn.pressed.connect(func():
		_game.calibrate_tilt()
		_show_msg("tilt zeroed"))
	## tune 面板與按鈕排在最上層，結算與選單都蓋不住它
	move_child($Buttons, -1)
	move_child(_panel, -1)
	_results.visible = false
	_menu.visible = true
	_pause.visible = false
	_settings.visible = false
	_zen_end.visible = false
	_pause_btn.visible = false
	_countdown.visible = false
	_place_corner_buttons()
	for pair in [[_rubber_red, "red"], [_rubber_black, "black"], [_rubber_alt, "alternate"]]:
		var b: Button = pair[0]
		var m: String = pair[1]
		b.pressed.connect(func():
			_game.rubber_mode = m
			_game.persist()
			_refresh_rubber_buttons())
	for pair in [[_ball_yellow, "yellow"], [_ball_white, "white"]]:
		var b: Button = pair[0]
		var m: String = pair[1]
		b.pressed.connect(func():
			_game.ball_color_mode = m
			_game.persist()
			_refresh_rubber_buttons())
	_refresh_rubber_buttons()
	_dev_toggle.button_pressed = dev_mode
	_dev_toggle.toggled.connect(func(on: bool):
		dev_mode = on
		if not on:
			_panel.visible = false)
	_endless_btn.pressed.connect(_on_play_pressed)
	_zen_btn.pressed.connect(func(): _request_start("zen"))
	_game.zen_finished.connect(_on_zen_finished)
	_zen_again.pressed.connect(func():
		_zen_end.visible = false
		_game.play_again())
	_zen_menu.pressed.connect(func():
		_zen_end.visible = false
		_game.to_menu()
		_menu.visible = true)
	_zone_mode_btn.pressed.connect(func():
		_menu.visible = false
		_game.start_game("zone"))
	_menu_btn.pressed.connect(func():
		_results.visible = false
		_game.to_menu()
		_menu.visible = true)
	_again_btn.pressed.connect(func():
		_results.visible = false
		_game.play_again())
	_game.judged.connect(_on_judged)
	_game.stopped.connect(_on_stopped)
	_setup_pause_and_settings()
	_test_haptic.pressed.connect(func():
		## 依序震 PERFECT → GOOD → BAD，感受三級強度
		_sensor.buzz_pattern([
			[_game.haptic_perfect, _game.HIT_MS["perfect"], 0],
			[_game.haptic_good, _game.HIT_MS["good"], 450],
			[_game.haptic_bad, _game.HIT_MS["bad"], 450]])
		_show_msg("haptic: perfect > good > bad (%s)" % _sensor.haptic_mode))
	_show_switch.pressed.connect(func():
		_sensor.show_haptic_switch()
		_show_msg("tap the switch at bottom-left"))
	_move_btn.text = "move: on" if _game.move_enabled else "move: off"
	_move_btn.pressed.connect(func():
		_game.move_enabled = not _game.move_enabled
		_move_btn.text = "move: on" if _game.move_enabled else "move: off")
	_lat_btn.pressed.connect(func():
		_game.latency_test = not _game.latency_test
		_game.latency_samples.clear()
		_lat_btn.text = "latency: on" if _game.latency_test else "latency test"
		if _game.latency_test:
			_show_msg("tap the screen firmly 10 times"))
	_zone_btn.text = "zone: on" if _game.zone_mode else "zone: off"
	_zone_btn.pressed.connect(func():
		if _game.zen_mode:
			_show_msg("no zone in meditation")
			return
		_game.zone_mode = not _game.zone_mode
		_zone_btn.text = "zone: on" if _game.zone_mode else "zone: off")
	_test_sound.pressed.connect(func():
		_game.get_node("Sfx").play("perfect")
		_show_msg("sound: perfect"))
	_setup_ad_tests()
	_build_sliders()


## ---- 廣告試裝（開發者面板）----
## 兩顆按鈕各載入並播放一支 Google 的測試廣告（ads.gd），確認外掛在實機上能用。
## 進度寫在面板最上面那一行標題（面板在最上層，暫停頁也蓋不住，關掉廣告後一眼看得到結果），
## 同時印到主控台（Xcode 的 Console 看得到 "[ads] ..."）與除錯文字。
## 面板只有遊戲進行中才打得開，所以廣告蓋上來之前先把遊戲暫停；關掉廣告後停在暫停頁。
func _setup_ad_tests() -> void:
	_ads = Ads.new()
	_ads.name = "Ads"
	add_child(_ads)
	var title: Label = $Panel/VBox/Title
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   ## 錯誤訊息可能很長，要看得到全文
	title.max_lines_visible = 3
	_ads.status_changed.connect(func(t: String):
		_ad_line = "ads: " + t
		title.text = _ad_line
		_show_msg(_ad_line))
	_ads.about_to_show.connect(func(_kind: String): _game.pause_game())
	for pair in [["ad: interstitial", "interstitial"], ["ad: rewarded", "rewarded"]]:
		var b: Button = _test_sound.duplicate(0)
		var kind: String = pair[1]
		b.name = "Ad" + kind.capitalize()
		b.text = pair[0]
		b.pressed.connect(func(): _ads.test(kind))
		_test_sound.get_parent().add_child(b)


## ---- 開始 / 教學 ----
func _on_play_pressed() -> void:
	_request_start("endless")


## 從首頁開始一個模式（endless 一般 | zen 冥想）。
## 第一次不管按哪一顆都先看教學，看完（或略過）直接開始剛才選的模式；之後就直接開始。
func _request_start(mode: String) -> void:
	_pending_mode = mode
	if not _game.save.tutorial_seen:
		_tutorial.open(true)
		return
	_start(mode)


func _start(mode: String) -> void:
	_menu.visible = false
	_game.start_game(mode)


func _on_tutorial_closed(start_game: bool) -> void:
	_game.mark_tutorial_seen()
	if _tutorial_from_settings:
		_tutorial_from_settings = false
		_settings.visible = true
	if start_game:
		_start(_pending_mode)


## ---- 冥想結束 ----
func _on_zen_finished(hits: int, seconds: float, _counts: Dictionary) -> void:
	_judge.text = ""
	_zen_headline.text = tr("%d hits") % hits
	var total: int = int(round(seconds))
	if total >= 60:
		_zen_time.text = tr("%d min %d s") % [total / 60, total % 60]
	else:
		_zen_time.text = tr("%d s") % total
	_zen_end.visible = true


## ---- 暫停 / 設定 ----
func _setup_pause_and_settings() -> void:
	_pause_btn.pressed.connect(func(): _game.pause_game())
	_pause_resume.pressed.connect(func(): _game.resume_game())
	## 暫停頁的第二顆按鈕：一般模式是「主選單」；冥想模式是「結束」（去看這次的花與下數）
	_pause_menu.pressed.connect(func():
		if _game.zen_mode:
			_game.zen_finish()
		else:
			_game.quit_to_menu()
			_menu.visible = true)
	_gear_btn.pressed.connect(func():
		_sync_toggles()
		_settings.visible = true)
	_settings_done.pressed.connect(func(): _settings.visible = false)
	_settings_howto.pressed.connect(func():
		## 教學蓋上來時先收起設定頁，看完再放回來（同一時間只畫一層毛玻璃）
		_tutorial_from_settings = true
		_settings.visible = false
		_tutorial.open(false))
	_tutorial.closed.connect(_on_tutorial_closed)
	for t in _sound_toggles:
		t.toggled.connect(_on_sound_toggled)
	for t in _haptic_toggles:
		t.toggled.connect(_on_haptic_toggled)
	_haptic_note.visible = not _sensor.haptics_supported()
	_sync_toggles()


func _on_sound_toggled(on: bool) -> void:
	_game.set_sound(on)
	_sync_toggles()
	if on:
		_game.get_node("Sfx").play("good")   ## 打開時響一聲當確認


func _on_haptic_toggled(on: bool) -> void:
	_game.set_haptics(on)
	_sync_toggles()
	if on:
		_sensor.buzz(_game.haptic_good, _game.HIT_MS["good"])   ## 打開時震一下當確認


func _sync_toggles() -> void:
	for t in _sound_toggles:
		if t.button_pressed != _game.save.sound_on:
			t.set_on(_game.save.sound_on)
	for t in _haptic_toggles:
		if t.button_pressed != _game.save.haptics_on:
			t.set_on(_game.save.haptics_on)


## 右上角的暫停鈕與設定鈕要避開瀏海／動態島：往下讓出系統回報的安全區。
## 剛開 App 時系統可能還沒算好安全區，所以 _process 每半秒會重算一次（轉向、分割畫面也一併處理）。
func _place_corner_buttons() -> void:
	var top: float = maxf(_safe_top(), 20.0) + 8.0
	for b in [_pause_btn, _gear_btn]:
		b.offset_top = top
		b.offset_bottom = top + 88.0
	_fit_menu()


## 首頁的內容比畫面高的時候（16:9 的舊手機、平板、電腦瀏覽器），整塊等比例縮小到剛好放得下；
## 夠長的手機（現在大部分的 iPhone）內容本來就放得下，不受影響。
## 做法：把 VBox 的版面加大成 1/k 倍，再整個縮小 k 倍，所以縮完的外框和原本一樣寬、一樣貼邊。
func _fit_menu() -> void:
	if _menu_covered:
		return   ## 設定或教學蓋著的時候首頁內容是藏起來的，量不到高度；維持原樣
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var avail := Vector2(vp.x - MENU_SIDE * 2.0, vp.y - MENU_TOP - MENU_BOTTOM)
	var need: float = _menu_box.get_combined_minimum_size().y
	var k: float = clampf(avail.y / maxf(1.0, need), 0.75, 1.0)
	_menu_box.scale = Vector2(k, k)
	_menu_box.offset_right = avail.x / k + MENU_SIDE - vp.x
	_menu_box.offset_bottom = avail.y / k + MENU_TOP - vp.y


## 螢幕頂端不能放東西的高度，換算成遊戲畫面的單位
func _safe_top() -> float:
	var win: Vector2i = DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	return clampf(float(safe.position.y) * vp.y / float(win.y), 0.0, 200.0)


func _build_sliders() -> void:
	for p in PARAMS:
		var row := HBoxContainer.new()
		var name_l := Label.new()
		name_l.text = p[0]
		name_l.custom_minimum_size.x = 300
		name_l.add_theme_font_size_override("font_size", 22)
		var slider := HSlider.new()
		slider.min_value = p[2]
		slider.max_value = p[3]
		slider.step = p[4]
		slider.value = _game.get(p[1])
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.y = 44
		var val_l := Label.new()
		val_l.custom_minimum_size.x = 90
		val_l.add_theme_font_size_override("font_size", 22)
		val_l.text = _fmt(slider.value)
		var prop: String = p[1]
		slider.value_changed.connect(func(v: float):
			_game.set(prop, v)
			val_l.text = _fmt(v))
		row.add_child(name_l)
		row.add_child(slider)
		row.add_child(val_l)
		_sliders_box.add_child(row)
		_slider_rows.append([row, p[5] if p.size() > 5 else "", slider, prop, val_l])
	_refresh_sliders(true)


## 開發者面板只列出目前模式用得到的滑桿（全部列出來在 16:9 的螢幕上會超出畫面）。
## sync = true 時順便把滑桿對齊遊戲現在的數值：有些參數每個模式不一樣（例如起跳速度）。
func _refresh_sliders(sync: bool) -> void:
	var mode: String = "zen" if _game.zen_mode else ("zone" if _game.zone_mode else "endless")
	if not sync and mode == _slider_mode:
		return
	_slider_mode = mode
	_zone_btn.text = "zone: on" if _game.zone_mode else "zone: off"
	for r in _slider_rows:
		var tag: String = r[1]
		(r[0] as Control).visible = tag == "" or tag == mode or (tag == "-zen" and mode != "zen")
		var slider: HSlider = r[2]
		slider.set_value_no_signal(_game.get(r[3]))
		(r[4] as Label).text = _fmt(slider.value)


func _refresh_rubber_buttons() -> void:
	for pair in [[_rubber_red, "red"], [_rubber_black, "black"], [_rubber_alt, "alternate"]]:
		var b: Button = pair[0]
		b.get_node("Icon").selected = (_game.rubber_mode == pair[1])
	_ball_yellow.get_node("Icon").selected = _game.ball_color_mode == "yellow"
	_ball_white.get_node("Icon").selected = _game.ball_color_mode == "white"


func _fmt(v: float) -> String:
	return "%.2f" % v if v < 10.0 else "%.0f" % v


func _on_judged(grade: String, dt: float, streak: int, score: int) -> void:
	## 冥想模式不顯示判定字樣：打得好不好由花的大小來說
	if not _game.zen_mode:
		_judge.text = grade.to_upper()
		_judge.add_theme_color_override("font_color", GRADE_COLOR[grade])
		_judge_timer = 0.7
	_last_event = "%s  gap %.0f px  dt %+.0f ms  peak %.1f  swings %d" % [grade, _game.last_gap, dt * 1000.0, _game.last_peak, _game.last_swings]


func _on_stopped(streak: int, score: int, st: Dictionary) -> void:
	_judge.text = ""
	_last_event = "STOPPED  last %s  peak %.1f" % [_game.last_grade, _game.last_peak]
	var c: Dictionary = st["counts"]
	_r_reason.text = "OUT OF THE ZONE" if _game.fell_outside else "TWO BAD HITS"
	_r_count.text = "%d" % score
	## 新紀錄 = 超過「這局開始前」的最佳成績（平紀錄不算）
	var is_best: bool = score > _game.best_before
	_r_best.text = (tr("NEW BEST   x%d") % streak) if is_best else (tr("BEST %d   x%d") % [_game.best_score, streak])
	_r_grades.get_node("Perfect/N").text = "%d" % c["perfect"]
	_r_grades.get_node("Good/N").text = "%d" % c["good"]
	_r_grades.get_node("Bad/N").text = "%d" % c["bad"]
	_r_grades.get_node("Miss/N").text = "%d" % c["miss"]
	_r_dev.visible = dev_mode
	_r_dev.text = "offset avg %+.0f  med %+.0f  min %+.0f  max %+.0f ms   peak %.1f\ngap thresholds P<=%.0f G<=%.0f B<=%.0f px" % [
		st["dt_avg"] * 1000.0, st["dt_med"] * 1000.0, st["dt_min"] * 1000.0, st["dt_max"] * 1000.0,
		st["peak_avg"], _game.judge_perfect_gap, _game.judge_good_gap, _game.judge_bad_gap]
	_results.visible = true


func _show_msg(t: String) -> void:
	_msg.text = t
	_msg_timer = 1.5


func _process(delta: float) -> void:
	_msg_timer -= delta
	if _msg_timer <= 0.0:
		_msg.text = ""
	_judge_timer -= delta
	if _judge_timer <= 0.0:
		_judge.text = ""
	_safe_timer -= delta
	if _safe_timer <= 0.0:
		_safe_timer = 0.5
		_place_corner_buttons()
	## 設定或教學蓋在首頁上時，首頁的內容不用畫：毛玻璃是整個畫面的模糊運算，疊兩層手機要算兩倍
	var covered: bool = _settings.visible or _tutorial.visible
	if covered != _menu_covered:
		_menu_covered = covered
		for c in _menu.get_children():
			c.visible = not covered
	if _panel.visible:
		_refresh_sliders(false)
	var st: String = _game.state
	var playing: bool = st == "air" or st == "settle" or st == "ready"
	_pause.visible = _game.paused
	if _pause.visible:
		_pause_menu.text = "END" if _game.zen_mode else "menu"
	_pause_btn.visible = playing and not _game.paused and not _results.visible and not _menu.visible
	_countdown.visible = st == "ready" and not _game.paused
	if _countdown.visible:
		_countdown.text = "%d" % maxi(1, int(ceil(_game.ready_left / _game.READY_STEP)))
	_debug.visible = dev_mode and not _results.visible and not _menu.visible
	$Top.visible = not _menu.visible
	$Buttons.visible = dev_mode and not _menu.visible
	_combo.text = "combo %d   (best %d)" % [_game.streak, _game.best_streak]
	_score.text = "%d" % _game.score
	## 倒數時把中央的大分數讓給倒數數字
	_game.counter_visible = not _menu.visible and not _results.visible and st != "ready"
	if _menu.visible:
		_menu_best.text = tr("BEST %d") % _game.best_score
	_debug.text = "\n".join([
		"sensor %s  %d Hz  fps %d  haptic %s" % [_sensor.status, _sensor.hz, Engine.get_frames_per_second(), _sensor.haptic_mode],
		"up accel %+5.1f   horiz %4.1f   h %.2f m   zone %d left %d" % [_game.up_accel, _game.horiz_accel.length(), _game.ball_h, _game.zone_index, _game.zone_left],
		"tilt %+4.1f %+4.1f   vel %+.2f %+.2f   last move %.0f px" % [_game.tilt.x, _game.tilt.y, _game.phone_vel.x, _game.phone_vel.y, _game.last_move_px],
		_last_event,
		_latency_line(),
		_ad_line,
	])


func _latency_line() -> String:
	if not _game.latency_test:
		return ""
	var n: int = _game.latency_samples.size()
	if n == 0:
		return "latency: tap firmly..."
	var sum := 0.0
	for v in _game.latency_samples:
		sum += v
	var sorted: Array[float] = _game.latency_samples.duplicate()
	sorted.sort()
	return "latency touch→accel: avg %+.0f ms  med %+.0f ms  (n=%d)" % [sum / n * 1000.0, sorted[n / 2] * 1000.0, n]
