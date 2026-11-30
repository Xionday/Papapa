extends Node
## 統一的感測器與震動入口。
## Web：讀 window.papapaMotion（由 web/motion.js 更新）。
## 原生 iOS/Android：讀 Input.get_accelerometer / get_gravity。
## 遊戲只跟這個節點講話，不管底層是哪個平台。

## 每幀發出。linear = 裝置真實加速度（不含重力）；gravity = 物理重力方向（平放時 z ≈ −9.8）。
## 都是裝置座標、m/s²。Web 端的值已由 motion.js 統一成 W3C 規格慣例。
signal sample(linear: Vector3, gravity: Vector3)
## Web：分頁被切到背景（瀏覽器的 visibilitychange / pagehide / blur）。原生走 Godot 自己的通知，不經過這裡。
signal backgrounded

var _js: JavaScriptObject = null
var _haptic: JavaScriptObject = null
var _last_seq: int = -1
var _last_hidden: int = 0
var haptic_mode: String = "native"

## 設定頁的震動開關。關掉之後 buzz() 什麼都不做。
var haptics_enabled: bool = true
## 排隊中的震動 {t: 還要等幾秒, strength, ms}
var _queue: Array = []
## 最近送出的震動（測試與除錯用）{strength, ms, texture}
var buzz_log: Array = []
const BUZZ_LOG_KEEP := 64

## 給 HUD 看的除錯資訊
var status: String = "native"
var hz: int = 0
var interval_ms: float = 0.0
var linear: Vector3 = Vector3.ZERO
var gravity: Vector3 = Vector3.ZERO
var rotation_rate: Vector3 = Vector3.ZERO
var user_agent: String = ""


func _ready() -> void:
	if OS.has_feature("web"):
		_js = JavaScriptBridge.get_interface("papapaMotion")
		if _js == null:
			status = "no motion.js"
		else:
			user_agent = str(_js.ua)
			_last_hidden = _hidden_count()
		_haptic = JavaScriptBridge.get_interface("papapaHaptic")
		haptic_mode = str(_haptic.mode) if _haptic != null else "none"


## motion.js 記的「分頁被切到背景幾次」。
## 瀏覽器快取可能讓新版遊戲配到舊版 motion.js（沒有這個欄位），那就當成 0，不能讓整個感測器讀取壞掉。
func _hidden_count() -> int:
	var v: Variant = _js.hidden
	return int(v) if v != null else 0


## 這個平台震得起來嗎（設定頁用來決定要不要顯示「不支援」的說明）
func haptics_supported() -> bool:
	if OS.has_feature("web"):
		return _haptic != null and str(_haptic.mode) == "vibrate"
	return true


## 把真正的 iOS switch 顯示出來讓使用者親手點（排除「程式模擬點擊不觸發觸覺」的可能）
func show_haptic_switch() -> void:
	if _haptic != null:
		_haptic.showSwitch()


## 震一下。strength 0~1 = 強度，ms = 長度。
## 原生 iOS：Godot 的 vibrate_handheld 會走 Core Haptics，強度就是 HapticIntensity。
## Web（Android Chrome）：navigator.vibrate 沒有強度，改用長短表示強弱；iOS 的瀏覽器完全不能震。
## texture = true 是「滾動」那種又細又密的震動：只在原生做。Web 的震動只有全開/全關，密集觸發會變成一直嗡嗡叫。
func buzz(strength: float, ms: int = 30, texture: bool = false) -> void:
	if not haptics_enabled or strength <= 0.01 or ms <= 0:
		return
	strength = clampf(strength, 0.0, 1.0)
	if OS.has_feature("web"):
		if _haptic == null or texture:
			return
		haptic_mode = str(_haptic.mode)
		var web_ms: int = maxi(8, int(round(ms * (0.35 + 0.65 * strength))))
		if _haptic.buzz != null:
			_haptic.buzz(web_ms)
		else:
			Input.vibrate_handheld(web_ms)   ## 舊版 motion.js 沒有 buzz()：改走 Godot 內建的
	else:
		Input.vibrate_handheld(ms, strength)
	buzz_log.append({"strength": strength, "ms": ms, "texture": texture})
	if buzz_log.size() > BUZZ_LOG_KEEP:
		buzz_log.pop_front()


## 連續幾下：每一步是 [strength, ms, 和上一下相隔幾 ms]
func buzz_pattern(steps: Array) -> void:
	var t := 0.0
	for s in steps:
		t += float(s[2]) / 1000.0
		_queue.append({"t": t, "strength": float(s[0]), "ms": int(s[1])})


func _process(delta: float) -> void:
	_step_queue(delta)
	if _js != null:
		_read_web()
	elif OS.has_feature("web"):
		return
	else:
		_read_native()
	sample.emit(linear, gravity)


func _step_queue(delta: float) -> void:
	if _queue.is_empty():
		return
	var rest: Array = []
	for q in _queue:
		q["t"] -= delta
		if q["t"] <= 0.0:
			buzz(q["strength"], q["ms"])
		else:
			rest.append(q)
	_queue = rest


func _read_web() -> void:
	status = str(_js.status)
	## 分頁剛從背景回來：瀏覽器在背景時不跑畫面，所以是回來的第一幀才看得到
	var hidden: int = _hidden_count()
	if hidden != _last_hidden:
		_last_hidden = hidden
		backgrounded.emit()
	var seq: int = int(_js.seq)
	if seq == _last_seq:
		return
	_last_seq = seq
	linear = Vector3(float(_js.ax), float(_js.ay), float(_js.az))
	## 規格：accelerationIncludingGravity = linear + 支撐力；支撐力 = −物理重力
	var reaction := Vector3(float(_js.gx), float(_js.gy), float(_js.gz)) - linear
	gravity = -reaction
	rotation_rate = Vector3(float(_js.rx), float(_js.ry), float(_js.rz))
	hz = int(_js.hz)
	interval_ms = float(_js.interval)


func _read_native() -> void:
	var accel := Input.get_accelerometer()
	gravity = Input.get_gravity()
	linear = accel - gravity
	rotation_rate = Input.get_gyroscope()
	hz = Engine.get_frames_per_second()
