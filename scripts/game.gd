extends Node2D
## 核心玩法。
## 螢幕就是球拍面（俯視）。球在拍面上方彈跳，影子畫在拍面上。
## 所有「往上」「水平」都相對重力向量計算，不寫死感測器正負號。
##
## 判定：從這次彈跳的最高點到「落地 + grace」之間，取最後一次揮擊的「起手」時刻，
## 看那一刻判定環離球還有多遠(px)：越近越好，PERFECT / GOOD / BAD / MISS。
## 一次下落揮太多次（亂晃）算 BAD。BAD 或 MISS 連兩次 → 球停住、回合結束。
##
## 狀態 state：menu（首頁）→ air（球在空中）→ settle（落地後的寬限）→ air …… → dead（結算）
##             ready = 暫停後按「繼續」的倒數，數完從拍面重新彈起。
##             zen_end = 冥想結束，畫面停在拍出來的花園。
## paused = true 時整個模擬凍結（遊戲時鐘 _game_time 不走）。
##
## 模式（start_game 的參數）：endless 一般玩法 | zen 冥想（不會失敗、節奏和一般模式一樣、落點開花，見 zen_garden.gd）
##                           | zone 光圈（暫停開發，首頁沒有入口）

signal judged(grade: String, dt: float, streak: int, score: int)
signal stopped(streak: int, score: int, stats: Dictionary)
signal zone_changed(index: int)
signal pushed(step: Vector2)
## 冥想結束：拍到幾下、經過幾秒（暫停不算）、各判定的次數
signal zen_finished(hits: int, seconds: float, counts: Dictionary)

const SaveData := preload("res://scripts/save_data.gd")
const I18n := preload("res://scripts/i18n.gd")
const ZenGarden := preload("res://scripts/zen_garden.gd")

## ---- 可調參數（HUD 的滑桿會改這些）----
@export var hit_threshold: float = 2.0      ## m/s²，向上加速度要超過這個才算有揮
@export var swing_merge: float = 0.22       ## s，兩段超過門檻的訊號間隔小於這個 = 同一次揮擊（揮完的回彈不另算）
## 判定環判定：揮擊那一刻「環的半徑 − 落地時球半徑」的距離(px)。環等速收縮，所以這等於時間，但跟玩家看到的一致。
@export var judge_perfect_gap: float = 70.0   ## 環離球 ≤ 這個 → perfect（含落地後寬限）
@export var judge_good_gap: float = 200.0     ## ≤ 這個 → good
@export var judge_bad_gap: float = 380.0      ## ≤ 這個 → bad；更遠 → miss(太早；之後再揮以最後一次為準)
@export var max_swings: int = 2               ## 一次下落裡揮超過這麼多次 = 亂晃，直接 bad
@export var timing_bias: float = -0.05      ## (舊的時間判定用，保留給 dev 面板參考)       ## s，perfect 的中心點相對落地的偏移（負 = 允許提早揮）
@export var grace_after: float = 0.08       ## s，落地後再等多久才結算（讓晚一點揮也算得到）
@export var perfect_dt: float = 0.05        ## s，|揮擊 − 落地| 在這之內 = PERFECT
@export var good_dt: float = 0.12           ## s，在這之內 = GOOD；再外面 = BAD
## 手機位移（衝量版）：水平加速度積分成速度、再強力阻尼，位移 = 速度 × px_per_m
@export var move_enabled: bool = false     ## 手機位移暫時關閉，先測傾斜彈跳
@export var move_deadzone: float = 0.7      ## m/s²，低於這個的水平加速度視為手持雜訊（靜止時不起步）
@export var move_damping: float = 0.0       ## 1/s，速度衰減（0 = 純積分，靠 ZUPT 歸零）
@export var move_lowpass: float = 0.05      ## s，加速度低通時間常數
@export var move_zupt: float = 0.15         ## s，連續安靜這麼久就把速度歸零（zero-velocity update）
@export var px_per_m: float = 10300.0       ## 由 screen_width_cm 算出：要讓球釘在世界，1 cm 的位移必須等於螢幕上 1 cm 的像素
@export var screen_width_cm: float = 7.0    ## 螢幕實體寬度（iPhone 約 6.5–7.2），start_game 時用它算 px_per_m
@export var center_strength: float = 0.0    ## 每次拍起，球在飛行中回到螢幕中心的比例（0 = 不回中）
@export var edge_margin: float = 40.0       ## px，球離螢幕邊緣最少保留（endless 模式）
@export var wall_bounce: float = 0.6        ## 撞牆回彈係數：0 = 停住，1 = 全反彈
## 拍面顏色：red | black | alternate（每次撞牆換面，模擬正反拍）
@export var rubber_mode: String = "red"
const RUBBER_RED := Color(0.91, 0.42, 0.40)
const RUBBER_BLACK := Color(0.16, 0.16, 0.17)
var rubber_is_red: bool = true
## 球色：yellow | white
@export var ball_color_mode: String = "yellow"
const BALL_YELLOW := Color(1.0, 0.87, 0.2)
const BALL_WHITE := Color(0.98, 0.98, 0.95)
var _flip_timer: float = -1.0
var counter_visible: bool = false
## 連擊特效
@export var combo_wave_at: int = 10         ## 邊緣白色波浪
@export var combo_smoke_at: int = 20        ## 球冒煙
@export var combo_gold_at: int = 30         ## 波浪變金黃
@export var combo_fire_at: int = 40         ## 小火
@export var combo_bigfire_at: int = 50      ## 大火
var _wave_phase: float = 0.0
var _wave_level: float = 0.0                ## 0~1，進入/離開時漸變
var _trail: Array = []                      ## 球的軌跡粒子 {p, v, life, max, r, kind}
## 待機球：首頁與結算頁上隨傾斜滾動的裝飾球（螢幕座標）
var idle_pos: Vector2 = Vector2.ZERO
var idle_vel: Vector2 = Vector2.ZERO
var idle_active: bool = false
@export var idle_gain: float = 900.0        ## px/s² per m/s² 的傾斜
@export var idle_friction: float = 1.2      ## 1/s，滾動摩擦
var _rubber_blend: float = 1.0              ## 0 = 黑，1 = 紅，換面時漸變
## ---- 觸覺回饋 ----
## 強度都是 0~1。原生 iOS 會照強度震（Core Haptics）；Web 沒有強度，sensor_bridge 會改用長短表示。
@export var haptic_perfect: float = 1.0     ## 擊球：PERFECT 重
@export var haptic_good: float = 0.6        ## GOOD 中
@export var haptic_bad: float = 0.3         ## BAD 輕
@export var haptic_miss: float = 0.2        ## MISS：沒揮到，球只是自己落在拍面上，最輕
const HIT_MS := {"perfect": 45, "good": 35, "bad": 25, "miss": 20}
@export var haptic_wall: float = 0.8        ## 撞牆：撞得最快時的強度（慢的時候按比例變輕）
@export var haptic_wall_ref: float = 700.0  ## px/s，遊戲中撞牆速度到這個值就是最強
@export var haptic_idle_wall_ref: float = 1400.0 ## px/s，首頁滾動球撞牆的對應值（它滾得比較快）
const WALL_MS := 28
@export var haptic_roll: float = 0.4        ## 滾動：滾得最快時每一下的強度
@export var haptic_roll_step: float = 56.0  ## px，每滾過這麼遠震一下 → 滾越快震越密
@export var haptic_roll_ref: float = 1200.0 ## px/s，滾到這個速度強度最大
@export var haptic_roll_min_speed: float = 60.0 ## px/s，慢於這個視為靜止，不震（靠在牆邊的微抖也濾掉）
@export var haptic_roll_max_hz: float = 24.0    ## 每秒最多幾下，避免灌爆觸覺引擎
const ROLL_MS := 16
var _roll_acc: float = 0.0                  ## 距離上一下已經滾了多遠
var _roll_cool: float = 0.0                 ## 距離可以震下一下還要等多久
## ---- 暫停 ----
var paused: bool = false                    ## true = 模擬凍結
var ready_left: float = 0.0                 ## state == "ready" 時倒數還剩幾秒
@export var resume_countdown: float = 1.8   ## 按「繼續」後倒數多久才把球彈起來
const READY_STEP := 0.6                     ## 倒數每一個數字的長度（1.8 / 0.6 = 3、2、1）
const MAX_FRAME := 0.1                      ## 單幀最多推進這麼久：卡頓或剛從背景回來時，球不會一下飛掉
## ---- 存檔 ----
var save := SaveData.new()
var best_before: int = 0                    ## 這局開始前的最佳成績（判斷是不是新紀錄）
## ---- 冥想模式 ----
## 不會失敗、不計分；球的速度和一般模式全力一球一樣（2026-12-23 以前是 1.92 秒、約 2 秒一下，Allan 實測覺得太慢）；每拍一下在落點開花。
var zen_mode: bool = false
@export var zen_airtime: float = 1.2        ## s，一球在空中多久（= 一般模式全力一球的 1.2 秒）；加上落地寬限 0.08 秒 ≈ 1.3 秒一下
@export var zen_apex: float = 1.78          ## m，彈多高（= 一般模式全力一球的高度）
@export var zen_lateral_gain: float = 150.0 ## 傾斜飄移（= 一般模式）。滯空調長的話要跟著調小，每一球飄的距離才會差不多
@export var zen_flower_life: float = 40.0   ## s，一朵花從開到完全淡掉（約 31 下；節奏調快時跟著從 60 秒縮短，畫面上的花才不會變多）
@export var zen_flower_size: float = 1.25   ## 花的大小倍率（1.0 = 第一版的大小；PERFECT 的大花直徑約 200 px × 這個倍率）
@export var zen_fade_from: float = 0.0      ## 花的壽命過了這個比例才開始變淡。0 = 一開好就開始慢慢淡，一路淡到消失；0.7 = 前七成不變、最後三成才淡
## 冥想模式的「留邊」：壓在花上面的東西（球、判定環、計數）外面都留一圈桌面色。
## 空白的桌面上看不出來，壓到花才會出現，所以不管花是什麼顏色、之後換成什麼圖，都分得開。
## 只留桌面色還不夠：球的顏色如果接近桌面色，會和那一圈黏成一塊，所以球自己再加一圈淺色細邊。
@export var zen_keyline: float = 14.0       ## px，球外面那一圈桌面色的寬度
@export var zen_rim: float = 6.0            ## px，球自己那一圈淺色細邊的寬度；0 = 不要
const ZEN_RIM_COL := Color(1.0, 0.96, 0.88)
const ZEN_RING_KEYLINE := 9.0               ## px，判定環兩側各留多寬的桌面色
const ZEN_COUNT_KEYLINE := 14               ## px，計數數字外面留多寬的桌面色
@export var endless_gravity: float = 9.8    ## 一般模式的重力（冥想模式會暫時改掉 gravity_m，回一般模式時用這個還原）
var zen_hits: int = 0                       ## 這次冥想拍到幾下（PERFECT / GOOD / BAD 都算，MISS 不算）
var zen_time: float = 0.0                   ## 這次冥想經過幾秒（暫停與倒數不算）
var _garden := ZenGarden.new()
@export var clamp_in_zone_mode: bool = false ## 光圈模式不鎖邊界：球釘在世界裡，鏡頭怎麼移都不會被推著走
@export var good_launch: float = 0.9        ## GOOD 的起跳速度倍率
@export var bad_launch: float = 0.6         ## BAD / MISS 的起跳速度倍率
@export var max_bad: int = 2                ## 連續幾次 BAD，球就停住
@export var full_launch: float = 5.9        ## m/s，PERFECT 的起跳速度（約 1.2 秒滯空）
@export var lateral_gain: float = 150.0     ## px/s per m/s² 的傾斜
@export var show_height: float = 0.6        ## m，球低於這個高度才看得到
@export var gravity_m: float = 9.8

## ---- 光圈模式 ----
@export var zone_mode: bool = true
## 依連擊數分階段；每階段：連擊門檻、每幾次彈跳換位置、半徑 px、出現距離最小/最大 px
const ZONE_STAGES := [
	[0, 2, 180.0, 150.0, 300.0],
	[10, 2, 140.0, 200.0, 400.0],
	[20, 1, 140.0, 200.0, 400.0],
	[30, 1, 110.0, 250.0, 500.0],
	[50, 1, 80.0, 300.0, 600.0],
]
## 光圈模式的物理：彈得更高（有時間瞄）、傾斜飄得更少（不會一下跑太遠）
@export var zone_launch: float = 7.2        ## m/s，滯空約 1.5 秒（endless 是 5.9 ≈ 1.2 秒）
@export var zone_lateral_gain: float = 0.0  ## 暫時關閉傾斜飄移，單獨測位移（endless 是 150）
@export var endless_launch: float = 5.9
@export var endless_lateral_gain: float = 150.0
@export var zone_scale: float = 1.0         ## 全部半徑的倍率（tune 用）
@export var zone_dist_scale: float = 1.0    ## 全部距離的倍率（tune 用）

const SCORE := {"perfect": 3, "good": 1, "bad": 0, "miss": 0}

## ---- 狀態 ----
var ball_pos: Vector2 = Vector2.ZERO        ## 世界座標，px
var ball_h: float = 0.0                     ## m
var v_up: float = 0.0                       ## m/s
var v_lat: Vector2 = Vector2.ZERO           ## px/s
var last_launch: float = 0.0
var paddle_pos: Vector2 = Vector2.ZERO      ## 球拍（螢幕中心）在世界裡的位置
var phone_vel: Vector2 = Vector2.ZERO       ## 估計的手機水平速度 m/s（螢幕座標）
var _accel_lp: Vector2 = Vector2.ZERO       ## 低通後的水平加速度
var _accel_buf: Array[Vector2] = []         ## 最近 0.2 秒被死區忽略的加速度（起步時補積分）
var _quiet_t: float = 0.0                   ## 連續安靜時間
var last_move_px: float = 0.0               ## 最近一次連續移動走了幾 px（HUD 用）
var _move_acc: float = 0.0
var streak: int = 0
var score: int = 0
var best_streak: int = 0
var best_score: int = 0
var bad_count: int = 0                      ## 連續 BAD/MISS 次數，PERFECT/GOOD 歸零
var ball_stopped: bool = false
var state: String = "serve"                 ## menu | air | settle | ready | dead
var _dead_timer: float = 0.0
var _settle_timer: float = 0.0
var _flash: float = 0.0
var _flash_color: Color = Color.WHITE

## 時機
var _t_visible: float = -1.0                ## 球這次下落「出現」的時刻；-1 = 還沒出現
var _t_land: float = 0.0                    ## 這次落地時刻
var _t_apex: float = 0.0                    ## 這次彈起的理論最高點時刻（收縮環從這裡開始）
var _t_land_pred: float = 0.0               ## 理論落地時刻
var _ash: Array = []                        ## PERFECT 的灰燼粒子 {p, v, life, r}
var zone_pos: Vector2 = Vector2.ZERO        ## 光圈「螢幕」座標：釘在畫面上、跟著鏡頭走
var zone_r: float = 180.0
var zone_left: int = 2                      ## 還有幾次彈跳會換位置
var zone_index: int = 0
var _zone_old_pos: Vector2 = Vector2.ZERO
var _zone_old_r: float = 0.0
var _zone_fade: float = 0.0                 ## 舊圈淡出剩餘時間
var _zone_grow: float = 0.0                 ## 新圈放大剩餘時間
var _zone_hit_flash: float = 0.0
var _wall_lights: Array = []                ## {side, at, t}  沿邊緣擴散的光
const WALL_LIGHT_T := 0.7                   ## 光跑完的時間
const WALL_LIGHT_SPEED := 2600.0            ## px/s，光沿邊緣跑的速度
const WALL_LIGHT_COL := Color(1.0, 0.92, 0.7)
var fell_outside: bool = false              ## 這局是因為落在圈外結束
var _ring_gold: float = 0.0                 ## PERFECT 後金環剩餘時間
var _ring_gold_total: float = 0.5           ## 金環總時長 = 這次彈起到最高點的時間
var _ring_gold_pos: Vector2 = Vector2.ZERO
var last_grade: String = ""
var last_dt: float = 0.0
var last_peak: float = 0.0
var last_h_ratio: float = -1.0              ## 最後一次揮擊時球高度/最高點（dev 用）
var last_gap: float = -1.0                  ## 最後一次揮擊時環離球的距離 px（dev 用）
var last_swings: int = 0                    ## 這次下落揮了幾次
var last_flail: bool = false                ## 這次是因為亂晃被判 bad
var round_log: Array = []                   ## 這局每一次判定 {grade, dt, peak}

## 感測器
var up_dir: Vector3 = Vector3(0, 0, 1)
var up_accel: float = 0.0
var horiz_accel: Vector2 = Vector2.ZERO
var tilt: Vector2 = Vector2.ZERO
var tilt_zero: Vector2 = Vector2.ZERO        ## 校正：把目前握持角度當成水平
var _up_hist: Array[Vector2] = []           ## (time, up_accel)，保留最近 2 秒
var _h_hist: Array[Vector2] = []            ## (time, ball_h)，每幀記，保留最近 2 秒
var _apex_h: float = 1.0                    ## 這次彈跳的理論最高點(m)
const HIST_KEEP := 2.0                      ## 要蓋得住「最高點到落地」整段判定視窗；冥想模式那段約 1 秒

@onready var _sensor: Node = $SensorBridge
@onready var _sfx: Node = $Sfx
var _apex_ticked: bool = false


## 場景根節點的 _init 比所有子節點的建立都早：
## 中文翻譯與字型要在 Label 建立前掛好，存檔要在 HUD 的 _ready 讀外觀選擇前讀好。
func _init() -> void:
	I18n.install()
	save.load_file()
	best_score = save.best_score
	best_streak = save.best_streak
	rubber_mode = save.rubber_mode
	ball_color_mode = save.ball_color_mode


func _ready() -> void:
	_sensor.sample.connect(_on_sample)
	_sensor.backgrounded.connect(_on_backgrounded)
	if OS.has_feature("web"):
		var cb := JavaScriptBridge.create_callback(_js_debug)
		JavaScriptBridge.get_interface("window").papapaDebug = cb
		_js_cb_keep = cb
	state = "menu"
	score = 0
	streak = 0
	ball_pos = paddle_pos
	ball_h = 0.0
	last_launch = full_launch
	_apply_settings()
	## 保險：翻譯是在 _init 掛的，這裡再通知一次，確保每個 Label 都換成中文
	propagate_notification(NOTIFICATION_TRANSLATION_CHANGED)


## ---- 設定與存檔 ----
func _apply_settings() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not save.sound_on)
	_sensor.haptics_enabled = save.haptics_on


func set_sound(on: bool) -> void:
	save.sound_on = on
	_apply_settings()
	persist()


func set_haptics(on: bool) -> void:
	save.haptics_on = on
	_apply_settings()
	persist()


func mark_tutorial_seen() -> void:
	save.tutorial_seen = true
	persist()


## 把目前的最佳成績與外觀選擇寫進存檔（內容沒變時 save_file 不會真的寫）
func persist() -> void:
	save.best_score = best_score
	save.best_streak = best_streak
	save.rubber_mode = rubber_mode
	save.ball_color_mode = ball_color_mode
	save.save_file()


## ---- 暫停 ----
## 回傳現在是不是暫停中。只有打球中（air / settle / ready）才暫停得了。
func pause_game() -> bool:
	if paused:
		return true
	if state == "settle":
		## 球已經落地、只差結算：先結算再暫停，不然暫停會變成免費重來一球
		_judge()
	if state != "air" and state != "ready":
		return false
	paused = true
	persist()
	return true


## 按「繼續」：不是從凍結的那一刻接著掉（可能只剩 0.1 秒就落地，根本來不及），
## 而是把球放回拍面、倒數 3-2-1，再用這一球原本的力道重新彈起。分數與連擊都保留。
func resume_game() -> void:
	if not paused:
		return
	paused = false
	state = "ready"
	ready_left = resume_countdown
	ball_h = 0.0
	v_up = 0.0
	v_lat = Vector2.ZERO
	_sfx.play("tick")


## 暫停中選「主選單」：這局作廢，但已經打出來的最佳成績照樣留著
func quit_to_menu() -> void:
	paused = false
	to_menu()
	persist()


func _relaunch() -> void:
	state = "air"
	ball_h = 0.0
	v_up = last_launch
	v_lat = Vector2.ZERO
	_t_visible = -1.0
	_apex_ticked = false
	_launch_timing()


## Web 分頁被切到背景（sensor_bridge 從瀏覽器事件得知）
func _on_backgrounded() -> void:
	pause_game()
	persist()


## 原生：App 被切到背景、來電、拉下通知中心……都會收到這些通知 → 自動暫停並存檔
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_node_ready():
			pause_game()
			persist()


## 從選單開始：mode = "endless" | "zen" | "zone"
func start_game(mode: String) -> void:
	zone_mode = (mode == "zone")
	zen_mode = (mode == "zen")
	px_per_m = get_viewport_rect().size.x / (screen_width_cm / 100.0)
	rubber_is_red = rubber_mode != "black"
	_rubber_blend = 1.0 if rubber_is_red else 0.0
	gravity_m = endless_gravity
	if zone_mode:
		full_launch = zone_launch
		lateral_gain = zone_lateral_gain
	elif zen_mode:
		_apply_zen_physics()
		_sfx.prepare_zen()
	else:
		full_launch = endless_launch
		lateral_gain = endless_lateral_gain
	paddle_pos = Vector2.ZERO
	phone_vel = Vector2.ZERO
	_serve()


## 冥想模式的物理：要在空中 zen_airtime 秒、最高到 zen_apex 公尺，反推重力與起跳速度。
## 預設的 1.2 秒、1.78 公尺算出來就是一般模式的重力與起跳速度（差不到 1%）；把 zen_airtime 調長，
## 高度不變、時間拉長，球就「飄得慢」，判定環也收得慢。每次起跳前都重算，tune 面板調了下一球就生效。
func _apply_zen_physics() -> void:
	var t: float = max(0.6, zen_airtime)
	gravity_m = 8.0 * zen_apex / (t * t)
	full_launch = gravity_m * t * 0.5
	lateral_gain = zen_lateral_gain
	_garden.life = zen_flower_life
	_garden.size = zen_flower_size
	_garden.fade_from = zen_fade_from


func to_menu() -> void:
	state = "menu"
	ball_stopped = false
	_ash.clear()
	_ring_gold = 0.0
	zen_mode = false
	_garden.clear()


var _game_time: float = 0.0                 ## 遊戲內時鐘（每幀累加 delta），不用壁鐘：暫停與模擬都正確


func _now() -> float:
	return _game_time


func _on_sample(linear: Vector3, gravity: Vector3) -> void:
	if gravity.length() < 1.0:
		return
	up_dir = -gravity.normalized()
	up_accel = linear.dot(up_dir)
	var h3: Vector3 = linear - up_dir * up_accel
	## 裝置座標：x 向右、y 向上(手機頂端)、z 出螢幕。螢幕座標 y 向下，所以 y 取負。
	horiz_accel = Vector2(h3.x, -h3.y)
	## 傾斜：重力在拍面上的分量，哪邊低就往哪邊飄
	tilt = Vector2(gravity.x, -gravity.y) - tilt_zero
	## 暫停中遊戲時鐘不走：這時候的晃動（按按鈕、放下手機）不能記進揮擊歷史
	if paused:
		return
	var now := _now()
	_up_hist.append(Vector2(now, up_accel))
	while _up_hist.size() > 0 and now - _up_hist[0].x > HIST_KEEP:
		_up_hist.pop_front()


func calibrate_tilt() -> void:
	tilt_zero += tilt


## 收縮環的起始半徑（螢幕外）
func _ring_start() -> float:
	return get_viewport_rect().size.length() * 0.5 + 20.0


## 某個時刻環離「落地時的球」多遠（px）；等速收縮所以是時間的線性函數
func _ring_gap_at(t: float) -> float:
	var u: float = clamp((t - _t_apex) / max(0.01, _t_land_pred - _t_apex), 0.0, 1.0)
	return (1.0 - u) * (_ring_start() - BALL_R_LAND)


## 某個時刻球的高度（從歷史內插）
func _height_at(t: float) -> float:
	if _h_hist.is_empty():
		return 0.0
	if t <= _h_hist[0].x:
		return _h_hist[0].y
	for i in range(1, _h_hist.size()):
		if _h_hist[i].x >= t:
			var a := _h_hist[i - 1]
			var b := _h_hist[i]
			var u: float = (t - a.x) / max(b.x - a.x, 0.0001)
			return lerp(a.y, b.y, u)
	return 0.0


## 把 [t0, t1] 之間超過門檻的樣本分成「揮擊」：連續段，且兩段間隔 < swing_merge 視為同一次。
## 回傳每次揮擊的 {onset, peak_t, peak}
func _swings_between(t0: float, t1: float, threshold: float) -> Array:
	var out: Array = []
	var cur: Dictionary = {}
	var last_above: float = -1.0
	for sm in _up_hist:
		if sm.x < t0 or sm.x > t1:
			continue
		if sm.y >= threshold:
			if cur.is_empty() or (sm.x - last_above) > swing_merge:
				if not cur.is_empty():
					out.append(cur)
				cur = {"onset": sm.x, "peak_t": sm.x, "peak": sm.y}
			elif sm.y > cur["peak"]:
				cur["peak"] = sm.y
				cur["peak_t"] = sm.x
			last_above = sm.x
	if not cur.is_empty():
		out.append(cur)
	return out


## 最後一次揮擊：以「起手」時刻為準（比峰值穩定：峰值會隨揮多用力而前後移）
func _last_swing_between(t0: float, t1: float, threshold: float) -> Vector2:
	var sw := _swings_between(t0, t1, threshold)
	if sw.is_empty():
		return Vector2(-1.0, 0.0)
	var last: Dictionary = sw[-1]
	return Vector2(last["onset"], last["peak"])


## [t0, t1] 之間有幾次獨立的揮擊（同一次揮擊的回彈不另算）
func _count_swings_between(t0: float, t1: float, threshold: float) -> int:
	return _swings_between(t0, t1, threshold).size()


## 在 [t0, t1] 之間找向上加速度最大的一筆，回傳 (時刻, 值)；沒有就 (−1, 0)
func _peak_between(t0: float, t1: float) -> Vector2:
	var best := Vector2(-1.0, 0.0)
	for s in _up_hist:
		if s.x >= t0 and s.x <= t1 and s.y > best.y:
			best = s
	return best


func _serve() -> void:
	if zen_mode:
		_apply_zen_physics()
	state = "air"
	ball_pos = paddle_pos
	ball_h = 0.0
	last_launch = full_launch
	v_up = full_launch
	v_lat = Vector2.ZERO
	streak = 0
	score = 0
	bad_count = 0
	ball_stopped = false
	last_grade = ""
	round_log = []
	fell_outside = false
	best_before = best_score
	zen_hits = 0
	zen_time = 0.0
	_garden.reset()
	_t_visible = -1.0
	_apex_ticked = false
	_launch_timing()
	_zone_reset()


func play_again() -> void:
	if state == "dead" or state == "zen_end":
		_serve()


## 冥想中從暫停頁按「結束」：畫面停在拍出來的花園，交給 HUD 顯示這次拍了幾下、多久
func zen_finish() -> void:
	if not zen_mode or state == "zen_end" or state == "menu":
		return
	paused = false
	state = "zen_end"
	ball_h = 0.0
	v_up = 0.0
	v_lat = Vector2.ZERO
	_ring_gold = 0.0
	_ash.clear()
	zen_finished.emit(zen_hits, zen_time, round_stats()["counts"])


## 這局的統計，給結算畫面
func round_stats() -> Dictionary:
	var counts := {"perfect": 0, "good": 0, "bad": 0, "miss": 0}
	var dts: Array[float] = []
	var peaks: Array[float] = []
	for e in round_log:
		counts[e["grade"]] += 1
		if e["grade"] != "miss":
			dts.append(e["dt"])
		if e["peak"] > 0.0:
			peaks.append(e["peak"])
	dts.sort()
	var st := {"counts": counts, "hits": dts.size(), "dt_avg": 0.0, "dt_med": 0.0, "dt_min": 0.0, "dt_max": 0.0, "peak_avg": 0.0}
	if dts.size() > 0:
		var sum := 0.0
		for d in dts:
			sum += d
		st["dt_avg"] = sum / dts.size()
		st["dt_med"] = dts[dts.size() / 2]
		st["dt_min"] = dts[0]
		st["dt_max"] = dts[dts.size() - 1]
	if peaks.size() > 0:
		var ps := 0.0
		for pk in peaks:
			ps += pk
		st["peak_avg"] = ps / peaks.size()
	return st


## ---- 光圈 ----
func _zone_stage() -> Array:
	var st: Array = ZONE_STAGES[0]
	for row in ZONE_STAGES:
		if streak >= row[0]:
			st = row
	return st


func _zone_reset() -> void:
	## 第一個圈放在拍面中心，讓開局不用追
	var st := _zone_stage()
	zone_index = 0
	zone_pos = get_viewport_rect().size * 0.5
	zone_r = st[2] * zone_scale
	zone_left = st[1]
	_zone_fade = 0.0
	_zone_grow = 0.25
	_zone_hit_flash = 0.0


func _zone_relocate() -> void:
	var st := _zone_stage()
	_zone_old_pos = zone_pos
	_zone_old_r = zone_r
	_zone_fade = 0.3
	_zone_grow = 0.3
	zone_r = st[2] * zone_scale
	## 新位置：螢幕上的隨機點，離球目前的螢幕位置 dist_min~dist_max，且整個圈要在畫面內
	var vp := get_viewport_rect().size
	var lo := Vector2(zone_r + 24.0, zone_r + 140.0)
	var hi := Vector2(vp.x - zone_r - 24.0, vp.y - zone_r - 150.0)
	var from := _to_screen(ball_pos)
	var best := zone_pos
	var best_err := INF
	for i in 24:
		var dist: float = randf_range(st[3], st[4]) * zone_dist_scale
		var ang: float = randf_range(0.0, TAU)
		var cand := from + Vector2(cos(ang), sin(ang)) * dist
		var cl := Vector2(clamp(cand.x, lo.x, hi.x), clamp(cand.y, lo.y, hi.y))
		var err: float = cand.distance_to(cl) + (100.0 if cl.distance_to(from) < st[3] * 0.6 else 0.0)
		if err < best_err:
			best_err = err
			best = cl
	zone_pos = best
	zone_left = st[1]
	zone_index += 1
	_sfx.play("zone")
	zone_changed.emit(zone_index)


func _in_zone() -> bool:
	return _to_screen(ball_pos).distance_to(zone_pos) <= zone_r


## 起跳瞬間算出理論最高點與落地時刻（收縮環用）
func _launch_timing() -> void:
	_apex_h = max(0.01, (v_up * v_up) / (2.0 * gravity_m))
	var t_half: float = v_up / gravity_m
	_t_apex = _now() + t_half
	_t_land_pred = _now() + 2.0 * t_half


func _process(delta: float) -> void:
	if paused:
		queue_redraw()
		return
	delta = min(delta, MAX_FRAME)
	_game_time += delta
	_flash = max(0.0, _flash - delta * 3.0)
	_ring_gold = max(0.0, _ring_gold - delta)
	_zone_fade = max(0.0, _zone_fade - delta)
	_zone_grow = max(0.0, _zone_grow - delta)
	_zone_hit_flash = max(0.0, _zone_hit_flash - delta)
	for w in _wall_lights:
		w["t"] += delta
	_wall_lights = _wall_lights.filter(func(w): return w["t"] < WALL_LIGHT_T)
	if _flip_timer >= 0.0:
		_flip_timer -= delta
		if _flip_timer < 0.0:
			rubber_is_red = not rubber_is_red
	var target_blend: float = 1.0 if rubber_is_red else 0.0
	_rubber_blend += (target_blend - _rubber_blend) * (1.0 - exp(-10.0 * delta))
	_step_move(delta)
	_step_ash(delta)
	_step_combo_fx(delta)
	## 冥想：花園每幀更新；結束頁（zen_end）花不再變老，畫面停在那裡。計時只算球在動的時候。
	_garden.step(delta, state != "zen_end")
	if zen_mode and (state == "air" or state == "settle"):
		zen_time += delta

	_step_idle(delta)
	_step_latency()
	match state:
		"air":
			if not debug_freeze:
				_step_air(delta)
		"settle":
			_settle_timer -= delta
			if _settle_timer <= 0.0:
				_judge()
		"ready":
			## 暫停後的倒數：每跨過一個數字 tick 一聲，數完把球彈起來
			var before: int = int(ceil(ready_left / READY_STEP))
			ready_left -= delta
			if ready_left <= 0.0:
				_relaunch()
			elif int(ceil(ready_left / READY_STEP)) != before:
				_sfx.play("tick")
		"dead", "menu", "zen_end":
			pass  ## 等 HUD 的按鈕
	queue_redraw()


## 待機球：首頁/結算頁上，傾斜就滾，撞邊反彈
func _step_idle(delta: float) -> void:
	var want: bool = state == "menu" or state == "dead"
	if want and not idle_active:
		idle_active = true
		idle_pos = get_viewport_rect().size * 0.5 + Vector2(0, 120)
		idle_vel = Vector2.ZERO
		_roll_acc = 0.0
	idle_active = want
	if not idle_active:
		return
	var vp := get_viewport_rect().size
	var acc: Vector2 = tilt * idle_gain
	idle_vel += acc * delta
	idle_vel *= exp(-idle_friction * delta)
	idle_pos += idle_vel * delta
	var r := BALL_R_LAND
	## 撞牆：記下「真的撞上去」那一刻垂直牆面的速度，震動強度跟著它走
	var impact := 0.0
	if idle_pos.x < r or idle_pos.x > vp.x - r:
		var into_x: float = abs(idle_vel.x)
		var out_x: float = _idle_rebound(into_x, abs(acc.x) * delta)
		idle_vel.x = out_x if idle_pos.x < r else -out_x
		idle_pos.x = clamp(idle_pos.x, r, vp.x - r)
		if out_x > 0.0:
			impact = max(impact, into_x)
	if idle_pos.y < r or idle_pos.y > vp.y - r:
		var into_y: float = abs(idle_vel.y)
		var out_y: float = _idle_rebound(into_y, abs(acc.y) * delta)
		idle_vel.y = out_y if idle_pos.y < r else -out_y
		idle_pos.y = clamp(idle_pos.y, r, vp.y - r)
		if out_y > 0.0:
			impact = max(impact, into_y)
	_haptic_wall(impact, haptic_idle_wall_ref, haptic_roll_min_speed * 1.5)
	_haptic_roll(delta)


## 待機球撞牆後離開牆的速率；0 = 貼著牆不彈。
## 手機立著拿的時候球會被傾斜一直壓在牆邊：每一幀都被推進牆裡一點點，那不是「撞」。
## 撞擊速度只比「這一幀被推出來的速度」大一點點就視為靠著牆 → 不彈，也不震。
const IDLE_REST_K := 2.5
const IDLE_REST_MIN := 5.0
func _idle_rebound(speed_in: float, push: float) -> float:
	if speed_in <= push * IDLE_REST_K + IDLE_REST_MIN:
		return 0.0
	return speed_in * 0.6


## 撞牆震一下：強度隨撞擊速度（到 ref_speed 就是最強）。比 min_speed 還慢的碰觸不震。
func _haptic_wall(impact: float, ref_speed: float, min_speed: float = 0.0) -> void:
	if impact <= 0.0 or impact < min_speed:
		return
	var k: float = clamp(impact / max(1.0, ref_speed), 0.0, 1.0)
	_sensor.buzz(haptic_wall * lerp(0.35, 1.0, k), WALL_MS)
	_roll_cool = max(_roll_cool, 0.06)   ## 撞牆那一下之後留一點空檔，不跟滾動的細震黏在一起


## 滾動的細震：每滾過 haptic_roll_step px 一下，所以滾越快越密；強度也隨速度增加。
func _haptic_roll(delta: float) -> void:
	_roll_cool = max(0.0, _roll_cool - delta)
	var speed: float = idle_vel.length()
	if speed < haptic_roll_min_speed:
		_roll_acc = 0.0
		return
	_roll_acc += speed * delta
	if _roll_acc < haptic_roll_step or _roll_cool > 0.0:
		return
	_roll_acc = fmod(_roll_acc, max(1.0, haptic_roll_step))
	_roll_cool = 1.0 / max(1.0, haptic_roll_max_hz)
	var k: float = clamp(speed / max(1.0, haptic_roll_ref), 0.0, 1.0)
	_sensor.buzz(haptic_roll * lerp(0.45, 1.0, k), ROLL_MS, true)


## 手機位移（衝量版 + 低通 + 遲滯 + ZUPT）
## 不是真的追蹤位置：加速度積分成速度，靠「安靜一段時間就把速度歸零」避免飄移。
## 一旦動起來，低於死區的加速度照樣積分，所以平穩的移動也會完整反映；
## 代價是超過 1 秒的極慢移動（峰值加速度 < 死區）不會起步。
func _step_move(delta: float) -> void:
	if not move_enabled:
		return
	_accel_lp += (horiz_accel - _accel_lp) * (1.0 - exp(-delta / max(0.001, move_lowpass)))
	var a := _accel_lp
	var moving := phone_vel != Vector2.ZERO
	if a.length() < move_deadzone:
		_quiet_t += delta
		if not moving:
			## 靜止中：不積分，但記下來，等真的動起來時補回去
			_accel_buf.append(a * delta)
			if _accel_buf.size() > 12:   ## 約 0.2 秒
				_accel_buf.pop_front()
			a = Vector2.ZERO
	else:
		_quiet_t = 0.0
		if not moving:
			## 起步：把剛才被死區吃掉的那段一次補進速度
			for d in _accel_buf:
				phone_vel += d
			_accel_buf.clear()
	phone_vel += a * delta
	if move_damping > 0.0:
		phone_vel *= exp(-move_damping * delta)
	if _quiet_t > move_zupt:
		phone_vel = Vector2.ZERO
		if _move_acc > 0.0:
			last_move_px = _move_acc
			_move_acc = 0.0
	var step := phone_vel * px_per_m * delta
	if step != Vector2.ZERO:
		paddle_pos += step
		_move_acc += step.length()
		pushed.emit(step)


func _step_air(delta: float) -> void:
	var now_h := _now()
	_h_hist.append(Vector2(now_h, ball_h))
	while _h_hist.size() > 0 and now_h - _h_hist[0].x > HIST_KEEP:
		_h_hist.pop_front()
	ball_h += v_up * delta
	v_up -= gravity_m * delta
	ball_pos += v_lat * delta
	_clamp_to_screen()

	## 最高點：收縮環出現的那一刻給一個 tick（用身體數拍子）。冥想模式保持安靜，只留擊球的木魚聲。
	if not _apex_ticked and _now() >= _t_apex:
		_apex_ticked = true
		if not zen_mode:
			_sfx.play("tick")

	## 下落中第一次進入可見高度 → 判定視窗開始
	if _t_visible < 0.0 and v_up < 0.0 and ball_h <= show_height:
		_t_visible = _now()

	if ball_h <= 0.0 and v_up < 0.0:
		ball_h = 0.0
		_t_land = _now()
		if _t_visible < 0.0:
			_t_visible = _t_land
		state = "settle"
		_settle_timer = grace_after


func _judge() -> void:
	## 光圈模式：沒落在圈內就直接結束
	if zone_mode and not _in_zone():
		fell_outside = true
		last_grade = "outside"
		round_log.append({"grade": "miss", "dt": 0.0, "peak": 0.0})
		_end_round(Color(0.89, 0.29, 0.29))
		return

	## 判定視窗：從最高點到落地 + 寬限；取「最後一次」揮擊
	var peak := _last_swing_between(_t_apex, _t_land + grace_after, hit_threshold)
	last_peak = peak.y
	var grade: String
	last_h_ratio = -1.0
	last_gap = -1.0
	last_flail = false
	last_swings = _count_swings_between(_t_apex, _t_land + grace_after, hit_threshold)
	if peak.x < 0.0:
		grade = "miss"
		last_dt = 0.0
	else:
		last_dt = peak.x - _t_land
		last_h_ratio = (0.0 if peak.x >= _t_land else _height_at(peak.x)) / _apex_h
		## 揮擊那一刻環的半徑（和畫面上畫的同一條公式）；落地後 = 0
		last_gap = 0.0 if peak.x >= _t_land else _ring_gap_at(peak.x)
		if last_gap > judge_bad_gap:
			grade = "miss"
		elif last_gap > judge_good_gap:
			grade = "bad"
		elif last_gap > judge_perfect_gap:
			grade = "good"
		else:
			grade = "perfect"
		## 亂晃：一次下落揮太多次，不管時機都算 bad
		if last_swings > max_swings:
			grade = "bad"
			last_flail = true
	last_grade = grade
	round_log.append({"grade": grade, "dt": last_dt, "peak": last_peak, "h": last_h_ratio, "gap": last_gap})

	if zen_mode:
		_judge_zen(grade)
		return

	match grade:
		"perfect":
			bad_count = 0
			last_launch = full_launch
			_flash_color = Color(0.36, 0.79, 0.65)
			_sfx.play("perfect")
			_spawn_ash()
		"good":
			bad_count = 0
			last_launch = full_launch * good_launch
			_flash_color = Color(0.53, 0.72, 0.92)
			_sfx.play("good")
		_:
			bad_count += 1
			last_launch = last_launch * bad_launch
			_flash_color = Color(0.98, 0.78, 0.46)
			_sfx.play("miss" if grade == "miss" else "bad")
	_flash = 1.0
	## 擊球震動分級：打得越準越重。最後一球（回合結束）改由 _end_round 的三連震負責。
	if bad_count < max_bad:
		_sensor.buzz(_hit_strength(grade), HIT_MS[grade])

	if bad_count >= max_bad:
		_end_round(Color(0.89, 0.29, 0.29))
		return

	if rubber_mode == "alternate":
		_flip_timer = 0.5
	if zone_mode:
		_zone_hit_flash = 0.3
		zone_left -= 1
		if zone_left <= 0:
			_zone_relocate()

	streak += 1
	score += SCORE[grade]
	best_streak = max(best_streak, streak)
	best_score = max(best_score, score)
	v_up = last_launch
	v_lat = tilt * lateral_gain
	## 回中：這次飛行結束時，球要回到螢幕中心 center_strength 的距離
	var flight_t: float = 2.0 * v_up / gravity_m
	v_lat += (paddle_pos - ball_pos) * center_strength / flight_t
	_t_visible = -1.0
	_apex_ticked = false
	_launch_timing()
	state = "air"
	judged.emit(grade, last_dt, streak, score)


## 冥想模式的結算：沒有失敗、不計分。判定只決定「開什麼花、敲多響」，球每次都用同樣的力道彈起來，
## 所以節奏是固定的（約 1.3 秒一下，和一般模式連續 PERFECT 一樣）。不動到一般模式的分數與最佳紀錄。
func _judge_zen(grade: String) -> void:
	bad_count = 0
	_apply_zen_physics()
	last_launch = full_launch
	if grade != "miss":
		zen_hits += 1
	_garden.bloom(_to_screen(ball_pos), grade, get_viewport_rect().size)
	## 整個畫面的閃光比一般模式淡很多，打不好的時候完全不閃
	match grade:
		"perfect":
			_flash_color = Color(1.0, 0.9, 0.6)
			_flash = 0.55
			_spawn_ash()
		"good":
			_flash_color = Color(1.0, 0.95, 0.85)
			_flash = 0.35
		_:
			_flash = 0.0
	_sfx.play("muyu_" + grade)
	_sensor.buzz(_hit_strength(grade), HIT_MS[grade])
	if rubber_mode == "alternate":
		_flip_timer = 0.5
	v_up = last_launch
	v_lat = tilt * lateral_gain
	_t_visible = -1.0
	_apex_ticked = false
	_launch_timing()
	state = "air"
	judged.emit(grade, last_dt, 0, zen_hits)


func _hit_strength(grade: String) -> float:
	match grade:
		"perfect": return haptic_perfect
		"good": return haptic_good
		"bad": return haptic_bad
	return haptic_miss


func _end_round(col: Color) -> void:
	state = "dead"
	v_up = 0.0
	v_lat = Vector2.ZERO
	ball_stopped = true
	_flash = 1.0
	_flash_color = col
	## 回合結束：三連震（和擊球的單發區分開）
	_sensor.buzz_pattern([[0.8, 40, 0], [0.8, 40, 110], [0.8, 40, 110]])
	_sfx.play("stop")
	best_streak = max(best_streak, streak)
	best_score = max(best_score, score)
	persist()
	stopped.emit(streak, score, round_stats())


## PERFECT：環變金色，碎成灰燼飄散
func _spawn_ash() -> void:
	## 金環與粒子用螢幕座標，固定在畫面上
	_ring_gold_total = 1.1
	_ring_gold = _ring_gold_total
	_ring_gold_pos = _to_screen(ball_pos)
	_ash.clear()
	var n := 72
	for i in n:
		var a: float = TAU * i / n
		_ash.append({
			"ang": a,
			"p": _ring_gold_pos,
			"v": Vector2.ZERO,
			"detach": randf_range(0.30, 0.55),  ## 這顆粒子何時脫離環
			"r": randf_range(2.5, 4.5),
			"jit": randf_range(0.6, 1.4),
		})


## 金環半徑隨時間擴大（ease-out）
func _gold_ring_r(t: float) -> float:
	var u: float = clamp(t / 0.6, 0.0, 1.0)
	u = 1.0 - (1.0 - u) * (1.0 - u)
	return lerp(BALL_R_LAND + 12.0, 130.0, u)   ## 影子最大 90、球最大 120，略超過一點


## 連擊特效的更新：波浪相位、球軌跡粒子
func _step_combo_fx(delta: float) -> void:
	var want: float = 1.0 if (state == "air" or state == "settle") and streak >= combo_wave_at else 0.0
	_wave_level += (want - _wave_level) * (1.0 - exp(-4.0 * delta))
	_wave_phase += delta * 2.2
	## 軌跡：球可見且在空中才噴
	var emitting: bool = state == "air" and ball_h <= show_height and streak >= combo_smoke_at
	if emitting:
		var sp := _to_screen(ball_pos)
		var k: float = clamp(ball_h / show_height, 0.0, 1.0)
		var br: float = lerp(BALL_R_LAND, BALL_R_HIGH, k)
		if streak >= combo_bigfire_at:
			for i in 6:
				_emit_trail(sp, br, "fire", 1.6)
		elif streak >= combo_fire_at:
			for i in 4:
				_emit_trail(sp, br, "fire", 1.15)
		else:
			_emit_trail(sp, br, "smoke", 1.0)
	var alive: Array = []
	for d in _trail:
		d["life"] -= delta
		if d["life"] <= 0.0:
			continue
		d["p"] += d["v"] * delta
		if d["kind"] == "smoke":
			d["v"] = d["v"] * exp(-1.0 * delta) + Vector2(randf_range(-25.0, 25.0), -30.0) * delta
			d["r"] += 22.0 * delta
		else:
			d["v"] = d["v"] * exp(-2.0 * delta) + Vector2(randf_range(-60.0, 60.0), -140.0) * delta
		alive.append(d)
	_trail = alive
	if _trail.size() > 220:
		_trail = _trail.slice(_trail.size() - 220)


func _emit_trail(sp: Vector2, br: float, kind: String, scale: float) -> void:
	var a: float = randf_range(0.0, TAU)
	var off := Vector2(cos(a), sin(a)) * br * randf_range(0.2, 0.7)
	if kind == "fire":
		off.y = -abs(off.y) - br * 0.3   ## 火從球的上半冒出
	if kind == "smoke":
		_trail.append({"p": sp + off, "v": Vector2(randf_range(-30.0, 30.0), randf_range(-110.0, -60.0)),
			"life": randf_range(0.7, 1.0), "max": 1.0, "r": randf_range(10.0, 16.0), "kind": "smoke"})
	else:
		_trail.append({"p": sp + off, "v": Vector2(randf_range(-70.0, 70.0), randf_range(-220.0, -120.0)) * scale,
			"life": randf_range(0.3, 0.5) * scale, "max": 0.5 * scale, "r": randf_range(7.0, 12.0) * scale, "kind": "fire"})


func _step_ash(delta: float) -> void:
	if _ash.is_empty():
		return
	var t: float = _ring_gold_total - _ring_gold
	var alive: Array = []
	for d in _ash:
		var dir := Vector2(cos(d["ang"]), sin(d["ang"]))
		if t < d["detach"]:
			d["p"] = _ring_gold_pos + dir * _gold_ring_r(t)
			d["v"] = dir * 90.0 + Vector2(0, -60.0)
		else:
			d["p"] += d["v"] * delta
			d["v"] = d["v"] * exp(-1.2 * delta) + Vector2(randf_range(-40.0, 40.0) * d["jit"], -40.0) * delta
		if t < d["detach"] + 0.6:
			alive.append(d)
	_ash = alive


## 球限制在螢幕內：撞到邊就停在邊上，橫向速度歸零
func _clamp_to_screen() -> void:
	if zone_mode and not clamp_in_zone_mode:
		return
	var half := get_viewport_rect().size * 0.5 - Vector2(edge_margin, edge_margin)
	var d := ball_pos - paddle_pos
	var c := Vector2(clamp(d.x, -half.x, half.x), clamp(d.y, -half.y, half.y))
	var hit_wall := false
	var impact := 0.0                       ## 撞上去那一刻垂直牆面的速度 px/s
	if c.x != d.x:
		impact = max(impact, abs(v_lat.x))
		v_lat.x = -v_lat.x * wall_bounce
		hit_wall = true
	if c.y != d.y:
		impact = max(impact, abs(v_lat.y))
		v_lat.y = -v_lat.y * wall_bounce
		hit_wall = true
	ball_pos = paddle_pos + c
	if hit_wall and v_lat.length() > 20.0:
		var spn := _to_screen(ball_pos)
		## 撞點投影到螢幕外框（邊界矩形）上，記成「沿周長的距離」
		_wall_lights.append({"s": _perimeter_pos(spn, get_viewport_rect().size), "t": 0.0})
		_sfx.play("wall")
		_haptic_wall(impact, haptic_wall_ref)


## ---- 畫面 ----
func _to_screen(world: Vector2) -> Vector2:
	return get_viewport_rect().size * 0.5 + (world - paddle_pos)


const BALL_R_LAND := 46.0
const BALL_R_HIGH := 120.0
const RING_R_MAX := 150.0


func _draw() -> void:
	var vp := get_viewport_rect().size
	var bg := RUBBER_BLACK.lerp(RUBBER_RED, _rubber_blend)
	draw_rect(Rect2(Vector2.ZERO, vp), bg)
	## table = 桌面現在看起來的顏色（底色＋閃光）。冥想模式的「留邊」要用一模一樣的顏色，空白的地方才看不出來。
	var table := bg
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(_flash_color, 0.35 * _flash))
		table = bg.lerp(Color(_flash_color, 1.0), 0.35 * _flash)
	if state == "menu":
		_draw_idle_ball()
		return
	if state == "zen_end":
		## 冥想結束：只留花園，文字由 HUD 蓋在上面
		_garden.draw(self)
		return
	## 格線：讓推動時看得出世界在動（位移關閉時不畫）
	var grid := 160.0
	if not move_enabled:
		grid = 0.0
	var off := Vector2(fposmod(-paddle_pos.x, grid), fposmod(-paddle_pos.y, grid)) if grid > 0.0 else Vector2.ZERO
	var gc := Color(1, 1, 1, 0.06)
	if grid > 0.0:
		var x := off.x
		while x < vp.x:
			draw_line(Vector2(x, 0), Vector2(x, vp.y), gc, 1.0)
			x += grid
		var y := off.y
		while y < vp.y:
			draw_line(Vector2(0, y), Vector2(vp.x, y), gc, 1.0)
			y += grid
	## 連擊邊緣波浪
	if _wave_level > 0.01:
		_draw_edge_wave(vp)
	## 撞牆的光：從撞到的點沿邊緣往兩側跑、漸暗
	for w in _wall_lights:
		_draw_wall_light(vp, w)
	if zone_mode:
		_draw_zone(vp)

	## 冥想：花畫在背景之上、計數與球之下
	if zen_mode:
		_garden.draw(self)

	## 置中計數：畫在球和影子之下、半透明
	if counter_visible and zen_mode:
		## 冥想只顯示「第幾下」，會疊在花上面。留邊的做法：數字整個從花裡挖出來 —
		## 外面一圈桌面色、裡面也是桌面色，再蓋一層半透明的白。空白的桌面上就是淡淡的白字；
		## 壓到花的地方，字和花之間隔著一圈桌面色，什麼顏色的花上都讀得到。
		var zfont := ThemeDB.fallback_font
		var ztxt := "%d" % zen_hits
		var zfs := 220
		var zw: float = zfont.get_string_size(ztxt, HORIZONTAL_ALIGNMENT_CENTER, -1, zfs).x
		var zp := Vector2(vp.x * 0.5 - zw * 0.5, vp.y * 0.5 + zfs * 0.35)
		draw_string_outline(zfont, zp, ztxt, HORIZONTAL_ALIGNMENT_LEFT, -1, zfs, ZEN_COUNT_KEYLINE, table)
		draw_string(zfont, zp, ztxt, HORIZONTAL_ALIGNMENT_LEFT, -1, zfs, table)
		draw_string(zfont, zp, ztxt, HORIZONTAL_ALIGNMENT_LEFT, -1, zfs, Color(1, 1, 1, 0.5))
	elif counter_visible:
		var font := ThemeDB.fallback_font
		var c := vp * 0.5
		var txt := "%d" % score
		var fs := 260
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, Vector2(c.x - w * 0.5, c.y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.45))
		var bt := tr("x%d   BEST %d") % [streak, best_score]
		var bw: float = font.get_string_size(bt, HORIZONTAL_ALIGNMENT_CENTER, -1, 30).x
		draw_string(font, Vector2(c.x - bw * 0.5, c.y + fs * 0.35 + 70.0), bt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1, 0.35))

	var sp := _to_screen(ball_pos)
	var max_h: float = max(0.01, (last_launch * last_launch) / (2.0 * gravity_m))
	var t: float = clamp(ball_h / max_h, 0.0, 1.0)

	## 影子：頭頂燈的模型 — 球越高影子越大越淡，落地時最小最實
	var shadow_r: float = lerp(28.0, 90.0, t)
	var shadow_a: float = lerp(0.55, 0.12, t)
	if state != "dead":
		draw_circle(sp, shadow_r, Color(0, 0, 0, shadow_a))

	var visible_ball: bool = ball_h <= show_height and state != "dead"
	var k: float = clamp(ball_h / show_height, 0.0, 1.0)
	var ball_r: float = lerp(BALL_R_LAND, BALL_R_HIGH, k)

	## 冥想的留邊（球）：球底下先墊一塊桌面色、再墊球自己的淺色細邊，球最後才畫上去。
	## 球的外形是「主體＋往下偏一點的暗面」，合起來約是圓心往下 0.06 r、半徑 1.02 r 的圓；照這個圓加邊，上下才會一樣寬。
	if zen_mode and visible_ball:
		var edge_c := sp + Vector2(0, ball_r * 0.06)
		var edge_r: float = ball_r * 1.02 + zen_rim
		draw_circle(edge_c, edge_r + zen_keyline, table)
		if zen_rim > 0.0:
			draw_circle(edge_c, edge_r, ZEN_RIM_COL)

	## 收縮環：從最高點開始、由螢幕外等速縮進來，落地瞬間剛好貼住球與影子
	## 冥想的留邊（環）：白線底下墊的不是淡淡的暗邊，而是一圈桌面色。
	var ring_col := Color(1, 1, 1, 0.85)
	var ring_under := Color(0, 0, 0, 0.18)
	var ring_under_w := 11.0
	if zen_mode:
		ring_col = Color(1, 1, 1, 0.95)
		ring_under = table
		ring_under_w = 6.0 + ZEN_RING_KEYLINE * 2.0
	var now := _now()
	if state == "air" and now >= _t_apex:
		var u: float = clamp((now - _t_apex) / max(0.01, _t_land_pred - _t_apex), 0.0, 1.0)
		## 環 = 球「目前」的邊緣 + gap，所以永遠在球外面、落地時剛好貼住球
		var ring_r: float = ball_r + _ring_gap_at(now)
		_draw_ring(sp, ring_r, ring_col, u, ring_under, ring_under_w)
	elif state == "settle":
		_draw_ring(sp, ball_r, ring_col, 1.0, ring_under, ring_under_w)

	## PERFECT：金環擴大、線逐漸變淡，環上的點脫離成光點飄散
	if _ring_gold > 0.0:
		var gp := _ring_gold_pos
		var gt: float = _ring_gold_total - _ring_gold
		var gr: float = _gold_ring_r(gt)
		var line_a: float = clamp(1.0 - gt / 0.45, 0.0, 1.0)
		if line_a > 0.0:
			draw_arc(gp, gr, 0.0, TAU, 72, Color(0, 0, 0, 0.2 * line_a), 12.0)
			draw_arc(gp, gr, 0.0, TAU, 72, Color(1.0, 0.84, 0.3, 0.9 * line_a), 6.0)
			draw_arc(gp, gr, 0.0, TAU, 72, Color(1.0, 0.97, 0.8, 0.9 * line_a), 2.0)
		for d in _ash:
			var age: float = gt - d["detach"]
			var a: float
			if age > 0.0:
				a = clamp(1.0 - age / 0.6, 0.0, 1.0)
			else:
				a = clamp(1.0 - line_a, 0.0, 1.0)
			if a <= 0.0:
				continue
			draw_circle(d["p"], d["r"] * (0.6 + 0.4 * a), Color(1.0, 0.86, 0.4, 0.95 * a))
			draw_circle(d["p"], d["r"] * 0.45, Color(1.0, 0.98, 0.85, a))

	## 球的落點在畫面外：邊緣箭頭指向它
	if sp.x < 0.0 or sp.x > vp.x or sp.y < 0.0 or sp.y > vp.y:
		_draw_edge_arrow(vp, sp, _ball_col())

	## 連擊軌跡：煙 / 火，畫在球後面
	for d in _trail:
		var f: float = d["life"] / d["max"]
		if d["kind"] == "smoke":
			draw_circle(d["p"], d["r"], Color(0.97, 0.97, 0.95, 0.4 * f))
		else:
			draw_circle(d["p"], d["r"] * (0.5 + 0.5 * f), Color(1.0, 0.45, 0.1, 0.55 * f))
			draw_circle(d["p"], d["r"] * 0.5 * f, Color(1.0, 0.85, 0.3, 0.9 * f))
	## 大火：球本身帶光暈
	if visible_ball and streak >= combo_bigfire_at and state == "air":
		var pulse: float = 0.85 + 0.15 * sin(_wave_phase * 6.0)
		draw_circle(sp, ball_r * 1.9 * pulse, Color(1.0, 0.5, 0.15, 0.18))
		draw_circle(sp, ball_r * 1.4 * pulse, Color(1.0, 0.7, 0.25, 0.25))

	## 球：只有低於 show_height 才看得到，越高(越靠近眼睛)越大
	if visible_ball:
		var bc := _ball_col()
		draw_circle(sp + Vector2(0, ball_r * 0.08), ball_r, bc.darkened(0.25))
		draw_circle(sp, ball_r * 0.96, bc)
		draw_circle(sp + Vector2(-ball_r * 0.3, -ball_r * 0.32), ball_r * 0.28, Color(1, 1, 1, 0.55))
	if state == "dead":
		_draw_idle_ball()


func _draw_idle_ball() -> void:
	if not idle_active:
		return
	var r := BALL_R_LAND
	var bc := _ball_col()
	draw_circle(idle_pos + Vector2(6, 10), r * 1.05, Color(0, 0, 0, 0.25))
	draw_circle(idle_pos + Vector2(0, r * 0.08), r, bc.darkened(0.25))
	draw_circle(idle_pos, r * 0.96, bc)
	draw_circle(idle_pos + Vector2(-r * 0.3, -r * 0.32), r * 0.28, Color(1, 1, 1, 0.55))


func _ball_col() -> Color:
	return BALL_WHITE if ball_color_mode == "white" else BALL_YELLOW


## ---- 光圈繪製 ----
const ZONE_COL := Color(0.55, 0.85, 1.0)


func _draw_zone(vp: Vector2) -> void:
	## 舊圈淡出（螢幕座標）
	if _zone_fade > 0.0:
		var f: float = _zone_fade / 0.3
		draw_arc(_zone_old_pos, _zone_old_r * (1.0 + (1.0 - f) * 0.3), 0.0, TAU, 64, Color(ZONE_COL, 0.4 * f), 3.0)
	## 現在的圈：剛出現時從小放大
	var zp := zone_pos
	var g: float = 1.0 - _zone_grow / 0.3
	g = 1.0 - (1.0 - g) * (1.0 - g)   ## ease-out
	var r: float = zone_r * clamp(g, 0.05, 1.0)
	var hit: float = _zone_hit_flash / 0.3
	draw_circle(zp, r, Color(ZONE_COL, 0.08 + 0.25 * hit))
	draw_arc(zp, r, 0.0, TAU, 64, Color(ZONE_COL, 0.7 + 0.3 * hit), 4.0 + 4.0 * hit)
	## 剩幾次換位置：圈下方小點
	for i in zone_left:
		draw_circle(zp + Vector2(-14.0 * (zone_left - 1) + 28.0 * i, r + 22.0), 5.0, Color(ZONE_COL, 0.9))


## 畫面邊緣的箭頭，指向畫面外的某個螢幕座標
func _draw_edge_arrow(vp: Vector2, target: Vector2, col: Color) -> void:
	var c := vp * 0.5
	var dir := (target - c).normalized()
	var margin := 36.0
	var half := c - Vector2(margin, margin)
	var tx: float = half.x / max(abs(dir.x), 0.0001)
	var ty: float = half.y / max(abs(dir.y), 0.0001)
	var ep: Vector2 = c + dir * min(tx, ty)
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([ep + dir * 24.0, ep - dir * 10.0 + perp * 18.0, ep - dir * 10.0 - perp * 18.0])
	draw_colored_polygon(tri, col)
	draw_circle(ep - dir * 30.0, 8.0, Color(col, 0.6))


## 除錯：在指定螢幕座標製造一次撞牆光（截圖用）
var debug_freeze: bool = false
## 延遲測試：點螢幕的時刻 vs 接下來加速度峰值的時刻
var latency_test: bool = false
var _lat_touch_t: float = -1.0
var latency_samples: Array[float] = []


func _unhandled_input(event: InputEvent) -> void:
	if not latency_test:
		return
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
		_lat_touch_t = _now()


## 每幀：若 0.4s 內有觸控，找這段時間內 |linear| 的峰值時刻
func _step_latency() -> void:
	if not latency_test or _lat_touch_t < 0.0:
		return
	var now := _now()
	if now - _lat_touch_t < 0.4:
		return
	var best := Vector2(-1.0, 0.0)
	for sm in _up_hist:
		if sm.x >= _lat_touch_t - 0.05 and sm.x <= _lat_touch_t + 0.4 and abs(sm.y) > best.y:
			best = Vector2(sm.x, abs(sm.y))
	if best.x >= 0.0 and best.y > 1.5:
		latency_samples.append(best.x - _lat_touch_t)
		if latency_samples.size() > 10:
			latency_samples.pop_front()
	_lat_touch_t = -1.0
var _js_cb_keep: JavaScriptObject


## 給瀏覽器主控台與自動測試用的後門：
##   window.papapaDebug("wall", x, y)  /  ("freeze", 1)  /  ("bloom", "perfect", x, y)
## 也可以把參數包成一個陣列傳進來：window.papapaDebug(["wall", x, y])
func _js_debug(args: Array) -> void:
	var a: Array = args
	if args.size() > 0 and args[0] is Array:
		a = args[0]
	elif args.size() > 0 and args[0] is JavaScriptObject:
		## JS 的陣列傳過來是一個 JavaScriptObject，要一格一格取出來
		var o: JavaScriptObject = args[0]
		a = []
		for i in int(o.length):
			a.append(o.get(str(i)))
	if a.size() == 0:
		return
	match str(a[0]):
		"wall": debug_wall_hit(float(a[1]), float(a[2]))
		"bloom":
			## 在指定的螢幕座標開一朵花（瀏覽器裡檢查花畫不畫得出來用）；順便算一下
			_garden.bloom(Vector2(float(a[2]), float(a[3])), str(a[1]), get_viewport_rect().size)
			if str(a[1]) != "miss":
				zen_hits += 1
		"freeze":
			debug_freeze = bool(int(a[1]))
			if debug_freeze:
				state = "air"
				ball_h = 0.4
				v_up = 2.0

func debug_wall_hit(x: float, y: float) -> void:
	_wall_lights.append({"s": _perimeter_pos(Vector2(x, y), get_viewport_rect().size), "t": 0.0})


## 把螢幕上一點投影到外框，回傳沿周長的距離（從左上角順時針：上、右、下、左）
func _perimeter_pos(p: Vector2, vp: Vector2) -> float:
	var dl := p.x
	var dr := vp.x - p.x
	var dt := p.y
	var db := vp.y - p.y
	var m: float = min(min(dl, dr), min(dt, db))
	if m == dt:
		return clamp(p.x, 0.0, vp.x)
	if m == dr:
		return vp.x + clamp(p.y, 0.0, vp.y)
	if m == db:
		return vp.x + vp.y + (vp.x - clamp(p.x, 0.0, vp.x))
	return 2.0 * vp.x + vp.y + (vp.y - clamp(p.y, 0.0, vp.y))


## 周長距離 → 螢幕座標（在外框上，往內縮 inset 讓光完整落在畫面內）
func _perimeter_point(s: float, vp: Vector2, inset: float = 0.0) -> Vector2:
	var P: float = 2.0 * (vp.x + vp.y)
	s = fposmod(s, P)
	if s < vp.x:
		return Vector2(clamp(s, inset, vp.x - inset), inset)
	s -= vp.x
	if s < vp.y:
		return Vector2(vp.x - inset, clamp(s, inset, vp.y - inset))
	s -= vp.y
	if s < vp.x:
		return Vector2(clamp(vp.x - s, inset, vp.x - inset), vp.y - inset)
	s -= vp.x
	return Vector2(inset, clamp(vp.y - s, inset, vp.y - inset))


## 雷射式邊光：從撞點沿外框往兩側跑，四邊連成一條路徑，轉角會自然繞過去
func _draw_wall_light(vp: Vector2, w: Dictionary) -> void:
	var t: float = w["t"]
	var fade: float = 1.0 - t / WALL_LIGHT_T
	fade = fade * fade
	var reach: float = WALL_LIGHT_SPEED * t
	var P: float = 2.0 * (vp.x + vp.y)
	reach = min(reach, P * 0.5)
	var s0: float = w["s"]
	var seg := 12.0
	var inset := 10.0
	## 兩個方向各畫一條 polyline，分段設透明度（越遠越暗）
	for dir in [1.0, -1.0]:
		var d := 0.0
		while d < reach:
			var d2: float = min(d + seg, reach)
			var a0: Vector2 = _perimeter_point(s0 + dir * d, vp, inset)
			var a1: Vector2 = _perimeter_point(s0 + dir * d2, vp, inset)
			var k: float = 1.0 - d / max(reach, 1.0)
			var alpha: float = fade * k
			## 轉角：兩點不在同一條邊時，補上角落點，讓線貼著框轉彎
			if a0.x != a1.x and a0.y != a1.y:
				var on_v0: bool = (a0.x == inset or a0.x == vp.x - inset)
				var on_h0: bool = (a0.y == inset or a0.y == vp.y - inset)
				var corner := Vector2(
					a0.x if on_v0 else a1.x,
					a0.y if on_h0 else a1.y)
				_laser_seg(a0, corner, alpha, k)
				_laser_seg(corner, a1, alpha, k)
			else:
				_laser_seg(a0, a1, alpha, k)
			d = d2
	## 前緣：光跑到的最前端有一小段更亮（像掃描頭）
	for dir in [1.0, -1.0]:
		var e0: Vector2 = _perimeter_point(s0 + dir * max(reach - 40.0, 0.0), vp, inset)
		var e1: Vector2 = _perimeter_point(s0 + dir * reach, vp, inset)
		if e0.x == e1.x or e0.y == e1.y:
			draw_line(e0, e1, Color(1.0, 1.0, 0.95, fade * 0.9), 3.0)


## 一段雷射：外層寬而淡（光暈）、內層細而亮（核心）
func _laser_seg(a: Vector2, b: Vector2, alpha: float, k: float, col: Color = WALL_LIGHT_COL) -> void:
	if a == b:
		return
	## 科技感：細而銳利的核心 + 兩圈有明確邊界的光帶（不是柔和漸層）
	draw_line(a, b, Color(col, alpha * 0.14), 48.0 + 12.0 * k)
	draw_line(a, b, Color(col, alpha * 0.4), 22.0 + 8.0 * k)
	draw_line(a, b, Color(col, alpha * 0.75), 9.0)
	draw_line(a, b, Color(1.0, 1.0, 0.96, alpha), 3.0)


## 連擊波浪：沿整個外框跑的三道亮波（正弦），白色；30 連擊後變金黃
func _draw_edge_wave(vp: Vector2) -> void:
	var P: float = 2.0 * (vp.x + vp.y)
	var seg := 16.0
	var inset := 10.0
	var gold: float = clamp(float(streak - combo_gold_at) / 5.0, 0.0, 1.0) if streak >= combo_gold_at else 0.0
	var col := Color(1.0, 1.0, 1.0).lerp(Color(1.0, 0.82, 0.25), gold)
	var s := 0.0
	while s < P:
		var s2: float = min(s + seg, P)
		var mid: float = (s + s2) * 0.5
		## 三道波繞一圈，往順時針跑
		var w: float = 0.5 + 0.5 * sin(mid / P * TAU * 3.0 - _wave_phase * TAU)
		w = w * w * w   ## 讓波峰尖一點、波谷接近全暗
		var alpha: float = _wave_level * (0.08 + 0.75 * w)
		var a0: Vector2 = _perimeter_point(s, vp, inset)
		var a1: Vector2 = _perimeter_point(s2, vp, inset)
		if a0.x != a1.x and a0.y != a1.y:
			var on_v0: bool = (a0.x == inset or a0.x == vp.x - inset)
			var on_h0: bool = (a0.y == inset or a0.y == vp.y - inset)
			var corner := Vector2(a0.x if on_v0 else a1.x, a0.y if on_h0 else a1.y)
			_laser_seg(a0, corner, alpha, w, col)
			_laser_seg(corner, a1, alpha, w, col)
		else:
			_laser_seg(a0, a1, alpha, w, col)
		s = s2


## 判定環：原本的白線加粗，底下墊一圈很淡的暗邊讓紅底也看得清。
## 冥想模式把底下那一圈換成桌面色、加寬（under、under_w），環壓在花上也清楚。
func _draw_ring(c: Vector2, r: float, col: Color, _u: float, under: Color = Color(0, 0, 0, 0.18), under_w: float = 11.0) -> void:
	draw_arc(c, r, 0.0, TAU, 96, under, under_w)
	draw_arc(c, r, 0.0, TAU, 96, col, 6.0)
