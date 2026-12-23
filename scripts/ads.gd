extends Node
## 廣告（Google AdMob）。透過 Poing Studios 的 Godot AdMob 外掛 v5.1.0（addons/admob，MIT 授權）。
##
## 現在是「試裝」階段，只有一件事：開發者面板的兩顆按鈕各載入並播放一支 Google 的測試廣告，
## 用來確認外掛在 Godot 4.7.2 匯出的 iPhone 版上真的能用。
## 還沒做的：接進遊戲流程（什麼時候出插頁、獎勵換什麼）、追蹤授權（ATT）與同意畫面（UMP）、自己的 AdMob 帳號。
## 所以除非按了那兩顆按鈕，這支程式什麼都不會做（不會初始化 SDK、不會連線）。
##
## 哪裡看得到廣告（backend()）：
##   native  iOS／Android 原生版：真的 Google Mobile Ads SDK
##   mock    在電腦上用 Godot 編輯器執行：外掛內建的假廣告，流程與回報和真的一樣
##   none    Web 版，或原生版但外掛沒有包進去：沒有廣告，按鈕只會回報原因
##
## 廣告單元 ID 用的是 Google 公開的示範 ID：一定回測試廣告，和任何 AdMob 帳號都無關，不會產生收入也不會被算成無效流量。
## 上架前必須換成自己的 ID（https://developers.google.com/admob/ios/test-ads）。

## 進度文字（英文，給開發者面板看）
signal status_changed(text: String)
## 全螢幕廣告即將蓋上來：遊戲該暫停了
signal about_to_show(kind: String)
## 廣告關掉了。kind = "interstitial" | "rewarded"；rewarded = 這次有沒有拿到獎勵（插頁一律 false）
signal closed(kind: String, rewarded: bool)

const TEST_UNITS := {
	"iOS": {
		"interstitial": "ca-app-pub-3940256099942544/4411468910",
		"rewarded": "ca-app-pub-3940256099942544/1712485313",
	},
	"Android": {
		"interstitial": "ca-app-pub-3940256099942544/1033173712",
		"rewarded": "ca-app-pub-3940256099942544/5224354917",
	},
}
const LOAD_TIMEOUT := 30.0   ## s，載入超過這麼久沒有回應就放棄（SDK 正常會自己回報失敗，這是保險）

var status: String = ""      ## 最近一次的進度文字（空字串 = 還沒用過）
var busy: String = ""        ## 正在載入或播放哪一種；"" = 閒著
var sdk_ready: bool = false  ## SDK 回報初始化完成了沒
var _started: bool = false
var _wait: float = 0.0       ## 這次載入已經等了多久
var _loading: bool = false
var _got_reward: bool = false
var _interstitial: InterstitialAd
var _rewarded: RewardedAd


func backend() -> String:
	if Engine.has_singleton("PoingGodotAdMob"):
		return "native"
	var os_name := OS.get_name()
	if os_name != "Android" and os_name != "iOS" and OS.has_feature("editor"):
		return "mock"
	return "none"


## 為什麼這裡沒有廣告（backend() == "none" 時給開發者看的說明）
func why_none() -> String:
	var os_name := OS.get_name()
	if os_name == "iOS" or os_name == "Android":
		return "plugin missing in this build (re-export from Godot with AdMob installed)"
	return "no ads on %s" % os_name


func _process(delta: float) -> void:
	if not _loading:
		return
	_wait += delta
	if _wait >= LOAD_TIMEOUT:
		_loading = false
		_finish("%s: no answer after %d s" % [busy, int(LOAD_TIMEOUT)], false)


## 初始化 SDK。整個 App 只做一次；試裝階段是第一次按測試按鈕時才做。
func start() -> void:
	if _started or backend() == "none":
		return
	_started = true
	## 回呼一律交「方法」，不要交 lambda：外掛會把這個 listener 留在它的 static 變數裡不清掉，
	## lambda 會活得比這支腳本久，程式結束時記憶體會壞掉（在電腦上實測過，結束時直接當掉）。
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = _on_sdk_ready
	MobileAds.initialize(listener)


func _on_sdk_ready(_st: InitializationStatus) -> void:
	sdk_ready = true
	if busy == "":
		_say("sdk ready")


## 載入一支測試廣告，載入好就直接播。kind = "interstitial"（插頁）| "rewarded"（獎勵）
func test(kind: String) -> void:
	var be := backend()
	if be == "none":
		_say(why_none())
		return
	if busy != "":
		_say("%s: still busy" % busy)
		return
	start()
	busy = kind
	_loading = true
	_wait = 0.0
	_got_reward = false
	_say("%s: loading (%s)" % [kind, be])
	var units: Dictionary = TEST_UNITS.get(OS.get_name(), TEST_UNITS["iOS"])
	if kind == "rewarded":
		var cb := RewardedAdLoadCallback.new()
		cb.on_ad_failed_to_load = _on_load_failed
		cb.on_ad_loaded = _on_rewarded_loaded
		RewardedAdLoader.new().load(units[kind], AdRequest.new(), cb)
	else:
		var cb := InterstitialAdLoadCallback.new()
		cb.on_ad_failed_to_load = _on_load_failed
		cb.on_ad_loaded = _on_interstitial_loaded
		InterstitialAdLoader.new().load(units[kind], AdRequest.new(), cb)


func _on_load_failed(err: LoadAdError) -> void:
	if not _loading:
		return   ## 已經逾時放棄了
	_loading = false
	_finish("%s: load failed  %s" % [busy, _describe(err)], false)


func _on_interstitial_loaded(ad: InterstitialAd) -> void:
	if not _loading:
		ad.destroy()
		return
	_loading = false
	_interstitial = ad
	ad.full_screen_content_callback = _screen_callbacks()
	_say("interstitial: loaded, showing")
	about_to_show.emit("interstitial")
	ad.show()


func _on_rewarded_loaded(ad: RewardedAd) -> void:
	if not _loading:
		ad.destroy()
		return
	_loading = false
	_rewarded = ad
	ad.full_screen_content_callback = _screen_callbacks()
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = _on_reward
	_say("rewarded: loaded, showing")
	about_to_show.emit("rewarded")
	ad.show(listener)


func _on_reward(item: RewardedItem) -> void:
	_got_reward = true
	if item:
		_say("rewarded: reward earned (%d %s)" % [item.amount, item.type])
	else:
		_say("rewarded: reward earned")


func _screen_callbacks() -> FullScreenContentCallback:
	var cb := FullScreenContentCallback.new()
	cb.on_ad_showed_full_screen_content = _on_shown
	cb.on_ad_failed_to_show_full_screen_content = _on_show_failed
	cb.on_ad_dismissed_full_screen_content = _on_dismissed
	return cb


func _on_shown() -> void:
	_say("%s: on screen" % busy)


func _on_show_failed(err: AdError) -> void:
	_finish("%s: show failed  %s" % [busy, _describe(err)], false)


func _on_dismissed() -> void:
	if busy == "":
		return   ## 已經收尾過了（例如 show failed 之後又收到 dismissed）
	if busy == "rewarded":
		_finish("rewarded: closed, reward %s" % ("yes" if _got_reward else "no"), _got_reward)
	else:
		_finish("%s: closed" % busy, false)


## 一次測試結束（成功關掉或中途失敗）：釋放廣告、回到閒置
func _finish(text: String, rewarded: bool) -> void:
	var kind := busy
	if _interstitial:
		_interstitial.destroy()
		_interstitial = null
	if _rewarded:
		_rewarded.destroy()
		_rewarded = null
	busy = ""
	_loading = false
	_say(text)
	closed.emit(kind, rewarded)


func _describe(err: AdError) -> String:
	if err == null:
		return "(no detail)"
	return "code %d  %s" % [err.code, err.message]


func _say(text: String) -> void:
	status = text
	print("[ads] ", text)
	status_changed.emit(text)
