extends RefCounted
## 存檔：最佳成績、外觀選擇、設定、看過教學了沒。
## 用 ConfigFile 存在 user://（原生 = App 自己的文件夾；Web = 瀏覽器的 IndexedDB），兩邊同一份程式。
## 只要 Bundle ID 不變、沒有刪 App，更新版本不會洗掉存檔。

const PATH := "user://plpl_save.cfg"
const RUBBER_MODES := ["red", "black", "alternate"]
const BALL_MODES := ["yellow", "white"]

## 測試用：設了就改存到這個路徑。
## 沒設的時候，只要是用 `godot -s tests/xxx.gd` 跑的（測試腳本），就完全不讀也不寫：
## 每個測試都從預設值開始、互不影響，也碰不到真正的存檔。
static var override_path: String = ""

var best_score: int = 0
var best_streak: int = 0
var rubber_mode: String = "red"
var ball_color_mode: String = "yellow"
var sound_on: bool = true
var haptics_on: bool = true
var tutorial_seen: bool = false

var _last_saved: Dictionary = {}


## 存檔路徑；空字串 = 這次執行不存檔（測試腳本）
func path() -> String:
	if override_path != "":
		return override_path
	var args := OS.get_cmdline_args()
	if args.has("-s") or args.has("--script"):
		return ""
	return PATH


func _snapshot() -> Dictionary:
	return {
		"records/best_score": best_score,
		"records/best_streak": best_streak,
		"look/rubber_mode": rubber_mode,
		"look/ball_color_mode": ball_color_mode,
		"settings/sound_on": sound_on,
		"settings/haptics_on": haptics_on,
		"flags/tutorial_seen": tutorial_seen,
	}


## 讀檔。檔案不存在或壞掉就用預設值；讀進來的值都檢查過範圍，壞資料不會帶進遊戲。
func load_file() -> void:
	var cf := ConfigFile.new()
	var p := path()
	if p == "" or cf.load(p) != OK:
		_last_saved = {}
		return
	best_score = maxi(0, int(cf.get_value("records", "best_score", 0)))
	best_streak = maxi(0, int(cf.get_value("records", "best_streak", 0)))
	var rm := str(cf.get_value("look", "rubber_mode", rubber_mode))
	if RUBBER_MODES.has(rm):
		rubber_mode = rm
	var bm := str(cf.get_value("look", "ball_color_mode", ball_color_mode))
	if BALL_MODES.has(bm):
		ball_color_mode = bm
	sound_on = bool(cf.get_value("settings", "sound_on", true))
	haptics_on = bool(cf.get_value("settings", "haptics_on", true))
	tutorial_seen = bool(cf.get_value("flags", "tutorial_seen", false))
	_last_saved = _snapshot()


## 存檔。內容沒變就不寫（遊戲中會常呼叫）。回傳這次有沒有真的寫檔。
func save_file() -> bool:
	var snap := _snapshot()
	var p := path()
	if snap == _last_saved or p == "":
		return false
	var cf := ConfigFile.new()
	for key in snap:
		var parts: PackedStringArray = key.split("/")
		cf.set_value(parts[0], parts[1], snap[key])
	if cf.save(p) != OK:
		push_warning("save failed: %s" % p)
		return false
	_last_saved = snap
	return true
