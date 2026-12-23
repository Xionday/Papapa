extends SceneTree
## 備用：把 Google 廣告 SDK（Swift Package）掛進已經匯出的 Xcode 專案。
##
## 平常用不到。Godot 4.7 匯出 iOS 時，AdMob 外掛會在匯出「結束之後」才補這一步
## （Godot 輸出面板會印一行 "AdMob: Patched project.pbxproj with SPM dependencies"）。
## 用圖形介面的編輯器匯出會自動做；用指令列（--headless --export-debug）匯出時 Godot 還沒補就結束了，
## 2026-12-23 在 Linux 上實測過會漏。漏掉的話 Xcode 會編譯失敗，說找不到 GoogleMobileAds。
##
## 檢查有沒有漏：  grep -c PoingGodotAdMobDeps build/ios/PinLinPanLan.xcodeproj/project.pbxproj   （0 = 漏了）
## 補上：          godot --headless --path . -s tools/patch_ios_ads.gd
## 做的事和外掛自己做的完全一樣（呼叫的是外掛的 pbxproj_service.gd），已經補過的專案不會重複補。

const PBXPROJ := "res://build/ios/PinLinPanLan.xcodeproj/project.pbxproj"


func _initialize() -> void:
	if not FileAccess.file_exists(PBXPROJ):
		printerr("找不到 ", PBXPROJ, "：先從 Godot 匯出 iOS 專案")
		quit(1)
		return
	if not DirAccess.dir_exists_absolute("res://build/ios/admob_spm"):
		printerr("build/ios/admob_spm 不存在：這個 Xcode 專案匯出時沒有帶 AdMob 外掛，請重新匯出")
		quit(1)
		return
	var before := FileAccess.get_file_as_string(PBXPROJ)
	if before.contains("PoingGodotAdMobDeps"):
		print("已經掛好了，不用再補")
		quit(0)
		return
	load("res://addons/admob/internal/services/pbxproj_service.gd").patch(PBXPROJ)
	var ok := FileAccess.get_file_as_string(PBXPROJ).contains("PoingGodotAdMobDeps")
	print("補好了" if ok else "沒有補成功")
	quit(0 if ok else 1)
