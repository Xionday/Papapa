extends RefCounted
## 介面文字：英文原文 → 繁體中文。
##
## 場景和程式裡一律寫英文原文（同時是翻譯的 key），顯示時由 Godot 內建的翻譯系統換成中文：
## Label / Button 的 text 會自動換；程式裡組字串的地方用 tr("…")。
## 所有中文介面字都集中在這個檔。改完文案要重跑一次
##     python3 tools/build_font.py
## 因為中文字型只打包「有用到的字」，新字沒進字型會顯示成方框（tests 裡的檢查會擋下來）。
##
## 判定字樣 PERFECT / GOOD / BAD / MISS 和標題 PinLinPanLan 刻意維持英文。

const LOCALE := "zh_TW"
const FONT_PATH := "res://assets/fonts/NotoSansTC-Bold-subset.otf"

const ZH_TW := {
	## 首頁
	"hold flat  ·  swing up  ·  keep it going": "平舉手機  ·  往上揮  ·  別讓球停下",
	"BEST %d": "最佳 %d",
	"PADDLE": "球拍",
	"BALL": "球",
	"PLAY": "開始",
	"MEDITATE": "冥想",
	"developer mode": "開發者模式",
	## 遊戲中
	"x%d   BEST %d": "x%d   最佳 %d",
	## 結算
	"TWO BAD HITS": "連續兩球沒接好",
	"OUT OF THE ZONE": "球落在圈外",
	"NEW BEST   x%d": "新紀錄！   連擊 %d",
	"BEST %d   x%d": "最佳 %d   連擊 %d",
	"PLAY AGAIN": "再來一局",
	"menu": "主選單",
	## 暫停
	"PAUSED": "暫停",
	"RESUME": "繼續",
	## 冥想
	"END": "結束",
	"%d hits": "拍了 %d 下",
	"%d min %d s": "%d 分 %d 秒",
	"%d s": "%d 秒",
	"AGAIN": "再來一次",
	## 設定
	"SETTINGS": "設定",
	"SOUND": "音效",
	"VIBRATION": "震動",
	"Vibration isn't supported in this browser": "這個瀏覽器不支援震動",
	"HOW TO PLAY": "玩法教學",
	"DONE": "完成",
	## 教學
	"Hold it flat": "平舉手機",
	"One hand, screen facing up.\nYour phone is the paddle.": "單手握穩，螢幕朝上端平。\n手機就是你的球拍。",
	"Watch the ring": "看白環收合",
	"The ball bounces up, then falls back.\nA white ring closes in on it.": "球彈起來之後會落回來，\n白環同時從外面往球收合。",
	"Swing up": "往上揮",
	"Flick the phone up as the ring meets the ball.\nBetter timing scores more. Two misses in a row end the run.": "白環貼到球的瞬間，把手機輕輕往上揮。\n越準分數越高；連續兩球沒接好就結束。",
	"NEXT": "下一步",
	"START": "開始",
	"SKIP": "略過",
}


static var _installed: bool = false


## 掛上中文翻譯與中文字型。要在場景裡的 Label 建立之前呼叫（game.gd 的 _init）。重複呼叫沒關係。
static func install() -> void:
	if _installed:
		return
	_installed = true
	var t := Translation.new()
	t.locale = LOCALE
	for key in ZH_TW:
		t.add_message(key, ZH_TW[key])
	TranslationServer.add_translation(t)
	TranslationServer.set_locale(LOCALE)
	_install_font()


## 中文字型掛成預設字型的「後備字型」：英文和數字維持原本的樣子，只有預設字型沒有的字（中文）才用它。
static func _install_font() -> void:
	if not ResourceLoader.exists(FONT_PATH):
		push_warning("CJK font missing: %s" % FONT_PATH)
		return
	var cjk: Font = load(FONT_PATH)
	var base: Font = ThemeDB.fallback_font
	if cjk == null or base == null:
		return
	var fallbacks: Array[Font] = base.fallbacks
	if not fallbacks.has(cjk):
		fallbacks.append(cjk)
		base.fallbacks = fallbacks
