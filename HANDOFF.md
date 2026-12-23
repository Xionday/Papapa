# PinLinPanLan（PLPL）— 專案交接文件

> 截至 2026-12-23 的完整現況。給接手的人或 AI（Codex 等）快速理解專案用。
> 原型代號 Papapa，GitHub repo：`Xionday/Papapa`（目前為**公開** repo）。

---

## 1. 這是什麼

手機當桌球拍的體感小遊戲。手機平舉，螢幕就是拍面（俯視）；球在拍面上方彈跳，玩家在球落地的瞬間把手機往上揮，就是「拍到」。揮擊時機分成 PERFECT / GOOD / BAD / MISS。

| 模式 | 首頁按鈕 | 一句話 |
|---|---|---|
| 一般 | 開始 | 連續拍越多下越好，連續兩球沒接好就結束，有分數與最佳紀錄 |
| 冥想 | 冥想 | 不會失敗、不計分，球速和一般模式一樣（約 1.3 秒一下），每拍一下在落點開一朵花，擊球是木魚聲（見 4.9） |

核心特色（做差異化時要守住的部分）：

| 特色 | 說明 |
|---|---|
| 螢幕即拍面 | 不是「螢幕上有一支拍子」，而是整個螢幕就是拍面，俯視角 |
| 影子提示落點 | 球越高影子越大越淡，球只在接近拍面時才畫出來 |
| 真的揮手機 | 用加速度計偵測「往上揮」，不是點螢幕 |
| 判定環 | 球從最高點開始，一個圓環從螢幕外等速收縮，落地瞬間貼住球，像音遊的 approach circle |
| 傾斜控制 | 手機傾斜決定球往哪邊飄，撞到螢幕邊緣會反彈 |
| 摸得到的球 | 原生版：擊球震動分級、撞牆隨速度震、首頁的球滾動時有細細的觸感 |

---

## 2. 技術棧與執行方式

| 項目 | 內容 |
|---|---|
| 引擎 | Godot **4.7.2**，GDScript，GL Compatibility 渲染器 |
| 畫面 | 直式 720×1280，`canvas_items` 縮放、`expand`（長螢幕會往上下延伸） |
| Web 測試版 | 單執行緒 Web 匯出 → GitHub Actions → GitHub Pages：`https://xionday.github.io/Papapa/`（push 到 main 自動部署） |
| 原生 iOS | `export_presets.cfg` 裡的 iOS preset，只匯出 Xcode 專案，再用 Xcode 簽章安裝。Bundle ID `com.allanluo.pinlinpanlan`、最低 iOS 16 |
| 本機開啟 | Godot 4.7.2 開 `project.godot`。感測器在編輯器裡永遠是 0，手感與震動一定要在實機測 |

**更新 iOS 版的流程**：`git pull` → Godot「專案 → 匯出 → iOS → 匯出專案…」覆蓋 `build/ios/` → Xcode 打開 `build/ios/PinLinPanLan.xcodeproj` → ▶。免費 Apple ID 簽章 7 天到期。只要 Bundle ID 不變、沒有刪 App，重裝不會洗掉存檔。

2026-12-23 加了廣告外掛之後，這個流程多了三件事（細節在 4.10）：

| 哪一步 | 多了什麼 |
|---|---|
| 第一次用 Godot 打開專案 | 外掛會自己下載 iOS／Android 的原生程式庫到 `addons/admob/ios/bin/`、`android/bin/`（要有網路），下載完跳一個「installed successfully」的視窗 |
| 匯出 | 一定要用**圖形介面的編輯器**匯出。匯出完 Godot 的輸出面板要有一行 `AdMob: Patched project.pbxproj with SPM dependencies` |
| Xcode | 第一次打開會自己抓 Google 的廣告 SDK（Package Dependencies，要有網路、要等一下）。Xcode 要 **26.2 以上** |

> 注意：repo 裡 `export_presets.cfg` 的 iOS preset 是 `com.xionday.pinlinpanlan` 且 Team ID 空白；實際能裝機的值（Team ID、`com.allanluo.pinlinpanlan`）是在 Allan 的 Mac 本機 Godot 裡改的，沒有 commit。**不要 commit 對這個檔的修改**，否則他 `git pull` 會衝突。
>
> `project.godot` 在 2026-12-23 改過一次（啟用 AdMob 外掛），存的是 Godot 4.7.2 自己寫出來的格式（鍵的順序和以前手寫的不一樣）。之後要改這個檔，一樣用 Godot 存出來的版本，Allan 的 Mac 才不會每次打開專案都多出本機修改。

---

## 3. 檔案結構

| 路徑 | 作用 |
|---|---|
| `project.godot` | 專案設定：名稱、解析度、開啟加速度計/重力/陀螺儀 |
| `scenes/main.tscn` | 唯一場景：Main(game.gd) + SensorBridge + Sfx + HUD（首頁、結算、暫停、設定、教學、冥想結束頁、除錯面板） |
| `scripts/game.gd` | **核心**：球的物理、揮擊偵測、判定、計分、連擊特效、觸覺、暫停、冥想模式的規則、所有 `_draw` 繪製 |
| `scripts/zen_garden.gd` | 冥想模式的花：開花、變老淡出、繪製（程式畫的網格，沒有圖檔）。見 4.9 |
| `scripts/sensor_bridge.gd` | 統一的感測器與震動入口。Web 讀 `window.papapaMotion`，原生讀 `Input`；`buzz(強度, 毫秒)` 包住兩邊的震動 |
| `scripts/hud.gd` | 首頁、結算、暫停、設定、冥想結束頁、判定字樣、開發者模式（除錯數值、tune 滑桿、測試鈕） |
| `scripts/ads.gd` | 廣告（試裝階段）：開發者面板的兩顆測試按鈕用它載入並播放 Google 的測試廣告。見 4.10 |
| `addons/admob/` | Poing Studios 的 Godot AdMob 外掛 v5.1.0（MIT）。只留用得到的部分，見 4.10 |
| `scripts/save_data.gd` | 存檔（`user://plpl_save.cfg`）：最佳成績、外觀、音效/震動、看過教學 |
| `scripts/i18n.gd` | **所有中文介面文字**（英文原文 → 繁中）＋ 掛上中文字型 |
| `scripts/tutorial.gd`、`tutorial_view.gd` | 三步教學的流程與動畫示意圖（純程式繪製，沒有圖檔） |
| `scripts/toggle_switch.gd`、`glyph_icon.gd` | 自繪的開關、暫停與齒輪圖示 |
| `scripts/sfx.gd` | 程式合成音效（沒有音檔）：perfect / good / bad / miss / stop / tick / wall / zone，以及冥想模式的木魚聲 muyu_perfect / good / bad / miss |
| `scripts/paddle_icon.gd` | 選單裡的小球拍、小球示意圖（程式繪製） |
| `scripts/logo_mark.gd` | 首頁標誌：有 `assets/logo.png` 就顯示，沒有就畫佔位版 |
| `shaders/frosted.gdshader` | 毛玻璃（16 點取樣模糊，不用 mipmap，Web 才不會黑畫面） |
| `web/motion.js` | 瀏覽器端：iOS 動作感測器授權跳窗、DeviceMotion 監聽、iOS 正負號修正、分頁切到背景的偵測、`navigator.vibrate` |
| `assets/` | `logo.png`、`icon_1024.png`、`LOGO_PROMPT.md`；`fonts/` = 子集化的 Noto Sans TC Bold（26 KB）＋ 授權 `OFL.txt` |
| `tools/build_font.py` | 重新產生／檢查中文字型子集（見 5.3） |
| `tools/patch_ios_ads.gd` | 備用：匯出的 Xcode 專案漏掛廣告 SDK 時補上（平常用不到，見 4.10） |
| `tests/` | headless 模擬與離線渲染腳本（見第 8 節） |
| `.github/workflows/deploy.yml` | push main → 檢查字型沒缺字 → 下載 Godot 4.7.2 headless → 匯出 Web → 部署 Pages。加了廣告外掛後，這裡的 Godot 每次會順便下載外掛的原生程式庫（約 4 MB、幾秒鐘），Web 版用不到，只是外掛在 headless 下的固定動作 |

---

## 4. 核心機制與參數

所有可調參數都在 `scripts/game.gd` 開頭的 `@export var`，開發者模式的 tune 面板可以即時調整其中一部分。面板只列出**目前模式用得到**的滑桿（`hud.gd` 的 `PARAMS` 第六欄：`"zone"`、`"zen"` = 只在該模式顯示，`"-zen"` = 冥想模式不顯示），打開面板時滑桿會對齊遊戲當下的數值。

### 4.1 感測器與座標

- 「往上」= 物理重力的反方向：`up = -gravity.normalized()`，`up_accel = linear · up`。手機沒拿平也不會誤判。
- 傾斜 = 重力在拍面上的分量，`zero` 鈕可以把目前握持角度當成水平。
- **iOS Safari 的 DeviceMotion 正負號與 W3C 規格相反**，`web/motion.js` 偵測到 iOS 就整組取負。原生 iOS 的軸向已實機確認可用。

### 4.2 揮擊偵測（`game.gd` 的 `_swings_between`）

| 參數 | 值 | 意義 |
|---|---|---|
| `hit_threshold` | 2.0 m/s² | 向上加速度超過才算揮 |
| `swing_merge` | 0.22 s | 兩段超過門檻的訊號間隔小於這個 = 同一次揮擊（揮完手的回彈不另算） |
| `max_swings` | 2 | 一次下落揮超過 2 次 = 亂晃，直接判 BAD |

判定時刻用揮擊的**起手時刻**（第一筆超過門檻的樣本），不是峰值。視窗內有多次揮擊時取**最後一次**（揮早了可以再揮一次補救）。

### 4.3 判定（用判定環離球的距離）

判定環半徑 = 球「目前」的半徑 + gap，gap 從最高點開始等速縮到 0（落地）。揮擊那一刻的 gap 決定等級：

| gap (px) | 判定 | 約落地前 | 起跳速度 | 分數 | 震動強度 |
|---|---|---|---|---|---|
| ≤ 70（含落地後 80 ms 寬限） | PERFECT | 60 ms | 全力 | +3 | 1.0 |
| ≤ 200 | GOOD | 175 ms | ×0.9 | +1 | 0.6 |
| ≤ 380 | BAD | 330 ms | ×0.6（累乘） | 0 | 0.3 |
| 更遠或沒揮 | MISS | — | ×0.6 | 0 | 0.2 |

**連續 2 次 BAD/MISS → 球停住，回合結束**（三連震），顯示結算畫面。

### 4.4 物理

| 參數 | 值 |
|---|---|
| `full_launch` | 5.9 m/s（滯空約 1.2 秒） |
| `lateral_gain` | 150（傾斜 → 球的橫向速度） |
| `wall_bounce` | 0.6（撞螢幕邊緣的反彈係數） |
| `show_height` | 0.6 m（球低於這高度才畫出來） |
| 球半徑 | 落地 46 px，最高 120 px |
| 時鐘 | `_game_time` 累加 delta，不用壁鐘（模擬與暫停才正確）；單幀最多推進 `MAX_FRAME` = 0.1 秒 |

### 4.5 手機位移（目前**關閉**，`move_enabled = false`）

衝量法：水平加速度低通 → 死區 0.7 → 積分成速度 → 連續安靜 0.15 秒歸零（ZUPT）→ 乘 px_per_m（由螢幕實體寬度 7 cm 算出，約 10300）。已知限制：慢於 1 秒的移動不會起步，球不可能真正「釘在世界」。見第 6 節。

### 4.6 觸覺回饋（2026-11-30 新增）

統一走 `sensor_bridge.gd` 的 `buzz(strength 0~1, ms, texture)`：

| 平台 | 行為 |
|---|---|
| 原生 iOS | `Input.vibrate_handheld(ms, strength)` → Godot 用 Core Haptics 的連續事件，強度 = `HapticIntensity`（依據：Godot 4.7.2 原始碼 `drivers/apple_embedded/apple_embedded.mm` 的 `vibrate_haptic_engine`） |
| Web（Android Chrome 等） | `navigator.vibrate` 沒有強度，改用長短表示強弱；滾動細震（`texture = true`）不做，因為沒有強度可調，密集觸發會變成一直嗡嗡叫 |
| iOS 的瀏覽器 | 完全不能震（見第 6 節），設定頁會顯示「這個瀏覽器不支援震動」 |

| 回饋 | 規則 | 參數 |
|---|---|---|
| 擊球 | 一下，強度依判定（見 4.3 的表） | `haptic_perfect/good/bad/miss`，長度 `HIT_MS` |
| 回合結束 | 三連震，每下 0.8 | `_end_round` |
| 撞牆（遊戲中、首頁球） | 強度 = `haptic_wall` ×（0.35 ~ 1.0），隨撞上去那一刻垂直牆面的速度 | `haptic_wall` 0.8、`haptic_wall_ref` 700、`haptic_idle_wall_ref` 1400 px/s |
| 滾動（首頁／結算頁的球） | 每滾過 `haptic_roll_step` px 震一下 → 滾越快越密；強度也隨速度增加；每秒最多 24 下 | `haptic_roll` 0.4、`haptic_roll_step` 56、`haptic_roll_ref` 1200、`haptic_roll_min_speed` 60 |

首頁的球有「靠著牆」的判斷（`_idle_rebound`）：手機立著拿時球被傾斜壓在下緣，那不是撞牆，不彈也不震。

**這些數值都是還沒摸過實機的初值**。tune 面板有三支滑桿（haptic roll strength / haptic roll step px / haptic wall strength）可以現場調，`test haptic` 鈕會依序震 PERFECT → GOOD → BAD。

### 4.7 暫停（2026-11-30 新增）

| 情況 | 行為 |
|---|---|
| 按右上角暫停鈕 | `pause_game()`：`paused = true`，整個模擬凍結，暫停中的晃動不記進揮擊歷史 |
| App 切到背景／來電／拉下通知中心 | `_notification` 收到 `APPLICATION_PAUSED`、`APPLICATION_FOCUS_OUT`、`WM_WINDOW_FOCUS_OUT` → 自動暫停並存檔 |
| Web 分頁切走 | `motion.js` 聽 `visibilitychange`、`pagehide`、`blur`，把次數記在 `papapaMotion.hidden`；回來的第一幀 GDScript 讀到就暫停 |
| 按「繼續」 | `resume_game()`：state 進 `ready`，球放回拍面、倒數 3-2-1（`resume_countdown` 1.8 秒），再用**這一球原本的力道**重新彈起；分數與連擊保留 |
| 球已落地、寬限中按暫停 | 先結算那一球再暫停 |

已知取捨：暫停等於「這一球重來」，理論上可以靠暫停躲掉一次失誤。之後如果做排行榜要處理（例如暫停後那一球不計分）。

### 4.8 存檔（2026-11-30 新增）

`scripts/save_data.gd`，`ConfigFile` 存在 `user://plpl_save.cfg`（原生 = App 文件夾，Web = IndexedDB）。內容：最佳分數、最佳連擊、拍面、球色、音效開關、震動開關、看過教學。回合結束、改外觀、改設定、暫停與切到背景時寫入；內容沒變就不寫。讀檔時每個值都檢查範圍，壞檔等同沒有存檔。

用 `godot -s tests/…` 跑測試時完全不讀不寫存檔（除非測試自己設 `SaveData.override_path`）。

### 4.9 冥想模式（2026-11-30 新增，第一版）

`start_game("zen")`。揮擊偵測與判定門檻和一般模式完全一樣（4.2、4.3），差別在「判定之後發生什麼」：`_judge()` 算完等級後，冥想模式改走 `_judge_zen()`。

| 項目 | 做法 |
|---|---|
| 失敗 | 沒有。BAD、MISS 球照樣彈起來；不動 `score`、`streak`、最佳紀錄，也不寫進存檔 |
| 節奏 | 每一球都用同樣的力道彈起（不像一般模式 GOOD ×0.9、BAD ×0.6），力道就是一般模式 PERFECT 那一球，所以固定約 **1.3 秒一下**（滯空 `zen_airtime` 1.2 秒 ＋ 落地寬限 0.08 秒），和一般模式連續 PERFECT 的節奏一樣。**2026-12-23 改的**：第一版是 1.92 秒（約 2 秒一下），Allan 在手機上玩過說太慢，要跟原本的模式一樣 |
| 物理 | 用「要在空中多久（`zen_airtime`）、彈多高（`zen_apex` 1.78 m）」反推：`g = 8h/T²`、起跳 `v = gT/2`（`_apply_zen_physics()`，每次起跳前重算）。現在的 1.2 秒算出來是 g ≈ 9.89 m/s²、v ≈ 5.93 m/s，和一般模式的 9.8、5.9 差不到 1%。判定環從最高點收到落地一樣是 0.60 秒，所以判定的寬嚴也和一般模式一樣（PERFECT 約落地前 60 ms；第一版因為飄得慢，是 95 ms）。把 `zen airtime s` 調長就回到「高度不變、飄得慢」 |
| 傾斜 | `zen_lateral_gain` 150（和一般模式一樣）。滯空調長的話要跟著調小，每一球飄的距離才會差不多（第一版 1.92 秒時是 95） |
| 計數 | `zen_hits`：PERFECT / GOOD / BAD 各算一下，MISS 不算。畫面中央只有這個數字，沒有分數、連擊、判定字樣 |
| 計時 | `zen_time`：只算球在動的時間，暫停與倒數不算。第一版**沒有**倒數計時或自動結束 |
| 聲音 | 擊球改成木魚聲（`sfx.gd` 的 `_wood()`：主音＋兩個非整數倍泛音＋開頭一點雜音與音高下滑）。PERFECT 約 640 Hz 最亮、GOOD 520 Hz、BAD 330 Hz、MISS 170 Hz 悶響；每一級有 2–3 個音高略有差異的版本隨機播。最高點的 tick 聲關掉。合成是開 App 後一幀做一個（`Sfx._process`），進冥想模式時 `prepare_zen()` 補完還沒做的 |
| 震動 | 和一般模式一樣依判定分級 |
| 特效 | PERFECT 保留金環；整個畫面的閃光比一般模式淡，BAD / MISS 不閃；連擊特效（波浪、煙、火）不會出現，因為 `streak` 一直是 0 |
| 結束 | 暫停頁的第二顆按鈕在冥想模式是「結束」（一般模式是「主選單」）→ `zen_finish()` → state `zen_end`，發 `zen_finished(hits, seconds, counts)` → HUD 顯示結束頁：拍了幾下、多久，背景是拍出來的花（`zen_end` 時花不再變老），「再來一次」／「主選單」 |

**開花**（`scripts/zen_garden.gd`，`game.gd` 在 `_judge_zen` 呼叫 `bloom()`、`_process` 呼叫 `step()`、`_draw` 呼叫 `draw()`；花畫在背景之上、計數與球之下）：

| 判定 | 開什麼（半徑是 1.0 倍時的 px，實際要乘 `zen_flower_size`） |
|---|---|
| PERFECT | 落點一朵大花（半徑 94–108 px，三層花瓣＋金色花心，開的瞬間底下有一團金色光暈）＋周圍 5 朵小花（15–38 px）＋ 12 片碎花瓣 |
| GOOD | 落點一朵中花（62–74 px，兩層＋淡黃花心）＋周圍 3 朵小花＋ 7 片碎花瓣 |
| BAD | 落點附近一個小花苞（17–22 px），只留四成時間 |
| MISS | 不開 |

- 大小：`zen_flower_size` 預設 **1.25**。經過：2026-12-01 Allan 從 1.0／1.5／2.0 三張比較圖裡選了 1.5；2026-12-05 實際玩過後說「縮小一點」，沒有指定倍率，取 1.0 和 1.5 的中間。1.25 倍時 PERFECT 的大花直徑約 250 px，以螢幕寬 7 cm 算約 2.4 cm。調了下一朵就生效。

- 花瓣數（5–12）、形狀（圓瓣／尖瓣／瓣尖有缺口）、顏色每朵隨機；每次冥想從 4 組配色（`PALETTES`）隨機挑一組。
- 周圍的小花從落點滑到各自的位置，位置用黃金角（2.39996 rad）一朵一朵排開，鋪得均勻；球落在牆邊時往下一個角度找，不會跑出畫面。
- 壽命 `zen_flower_life` **40 秒**（約 31 下。節奏調快的同時從 60 秒縮短：節奏快了 1.5 倍，壽命不跟著縮的話，畫面上的花會多五成，全 PERFECT 還會碰到 240 朵的上限，還看得到的花會突然被拿掉），**一開好就開始慢慢變淡**，整段壽命等速淡到看不見才拿掉（`zen_fade_from` 0；淡的同時縮小到 86%）。2026-12-05 Allan 說「要漸變消失」之後改的；第一版是前七成不變、最後三成才淡（把 `zen_fade_from` 調成 0.7 就是那個樣子）。每一層花瓣各自半透明，層疊的花心會比外圈晚一點淡掉。畫面上最多 `MAX_FLOWERS` 240 朵，超過先拿掉最舊的。
- 改成慢慢淡之後，同樣的拍數畫面會比以前空：打滿一段壽命的時間後，畫面上的花平均只有一半的不透明度。
- 效能做法：每一種「花瓣數 × 形狀」的輪廓只算一次、存成 `ArrayMesh`，之後每幀只是用不同的位置、大小、角度、顏色 `draw_mesh`。全 PERFECT 的穩定狀態約 180 朵（`sim_zen` 的 O 段實測最多 177 朵）、每幀約 450 次 draw call；**還沒有在實機量過幀率**。

**留邊**（2026-12-01 新增，Allan 提的做法：不論之後放什麼圖，都要能和背景分開）。只在冥想模式，都在 `game.gd` 的 `_draw`：

| 規則 | 用在哪 | 做法 |
|---|---|---|
| 壓在花上面的東西，外面留一圈桌面色 | 球 | 球底下先墊一塊桌面色的圓，比球寬 `zen_keyline` 14 px |
| 同上 | 判定環 | 白線底下墊的是桌面色，兩側各 `ZEN_RING_KEYLINE` 9 px（一般模式是極淡的暗邊） |
| 同上 | 計數數字 | 整個從花裡挖出來：外面一圈桌面色（`ZEN_COUNT_KEYLINE` 14 px）、裡面也是桌面色，再蓋半透明的白 |
| 球自己再加一圈淺色細邊 | 球 | `zen_rim` 6 px、顏色 `ZEN_RIM_COL`。只留桌面色的話，顏色接近桌面的球會和那一圈黏成一塊 |

- 「桌面色」是 `_draw` 裡的 `table`：拍面底色再混上當下的閃光。和實際的桌面一模一樣，所以空白的地方完全看不出這一圈，壓到花才會出現；換面、閃光時跟著變。
- 開出來的花是直接貼在桌面上的，不能留桌面色；如果之後有顏色接近桌面的圖，要反過來給它加一圈淺色細邊（還沒做，現在的粉彩花用不到）。
- 之後換圖的原則：**外形由遊戲決定**（球永遠是圓的、圖貼在圓裡；開出來的圖用遊戲的花形或圓形去裁），邊才一定加得上、白環才一定對得上。
- 影子沒有留邊：留了會把剛開在落點的那朵大花的花心蓋掉。
- 這幾條在草稿上試過的比較圖是 2026-11-30 給 Allan 看的「圖與背景的區別」，他選了第 ④ 級（球留邊＋細邊、白環與數字也留邊）。

tune 面板在冥想模式多七支滑桿：`zen airtime s`（節奏，1.0–3.0 秒）、`zen lateral gain`、`zen flower life s`、`zen fade from`（壽命過了多少比例才開始淡）、`zen flower size x`、`zen keyline px`、`zen rim px`。冥想模式不顯示的有：`bad launch x`、`full launch`、`lateral gain`（每一球都會被冥想的值蓋掉），以及四支 `move …`（和冥想無關的位移參數，讓出位置，16:9 的螢幕才放得下）。

### 4.10 廣告（2026-12-23 新增，**試裝階段**）

上架計畫（2026-12-20、12-23 Allan 決定）：先只上 iOS；廣告用插頁＋獎勵兩種；內購第一版只有一個「完整版」（關掉插頁、解鎖全部外觀）。現在做到的只有第一步：**確認廣告外掛在 Godot 4.7.2 匯出的 iPhone 版上能用**。

| 項目 | 現況 |
|---|---|
| 外掛 | Poing Studios「Godot AdMob Plugin」**v5.1.0**（2026-09-12 發行，MIT），放在 `addons/admob/`，在 `project.godot` 啟用。它的發行檔有 Godot 4.7.2 專用的 iOS 程式庫（`ios-template-v4.7.2.zip`）。底下用的是 Google Mobile Ads SDK 13.9.0、UMP 3.1.0（Xcode 用 Swift Package 抓） |
| 我們的程式 | `scripts/ads.gd`（HUD 在 `_setup_ad_tests()` 建一個 `Ads` 節點）。只有 `test("interstitial")`／`test("rewarded")`：載入一支測試廣告，載入好就播 |
| 入口 | 只有開發者面板最下面的兩顆按鈕 `ad: interstitial`、`ad: rewarded`。沒有按就什麼都不做（不初始化 SDK、不連線） |
| 看結果 | 進度寫在面板最上面那一行（`ads: interstitial: loading (native)` → `loaded, showing` → `on screen` → `closed`；獎勵廣告多一行 `reward earned (…)`，最後是 `closed, reward yes／no`）。同樣的字會印到 Xcode 的 Console（`[ads] …`） |
| 遊戲 | 廣告蓋上來之前先 `pause_game()`；關掉廣告後停在暫停頁，按「繼續」倒數後重新彈起 |
| 廣告單元 | Google 公開的示範 ID（iOS 插頁 `…/4411468910`、獎勵 `…/1712485313`），一定回測試廣告、和任何 AdMob 帳號無關。App ID 沒有設，外掛會填 Google 的示範 App ID。**上架前都要換成自己的** |
| 各平台 | iPhone／Android 原生版 = 真的 SDK；在電腦上用 Godot 編輯器執行 = 外掛內建的假廣告（流程一樣）；Web 版 = 沒有廣告，按了只會顯示 `no ads on Web` |

**還沒做**：接進遊戲流程（插頁什麼時候出、獎勵換什麼）、追蹤授權（ATT）與同意畫面（UMP）、自己的 AdMob 帳號與 ID、內購。

**驗證到哪裡**（2026-12-23）：

| 驗過 | 怎麼驗 |
|---|---|
| 我們這一段的流程（載入 → 暫停 → 播放 → 關閉 → 獎勵有無） | `tests/sim_ads.gd`，對的是外掛的假廣告 |
| Web 版照常能跑、按鈕不會出錯 | 本機匯出 Web，用 Chromium 實際點過 |
| iOS 匯出這一步在 4.7.2 跑得完 | 在 Linux 上匯出 Xcode 專案：Info.plist 有 `GADApplicationIdentifier` 與 50 筆 `SKAdNetworkItems`、專案裡有外掛的 xcframework 與 `admob_spm/Package.swift`；外掛補 Xcode 專案的那段程式對 4.7.2 產生的 `project.pbxproj` 套得上（五個插入點各找到一次） |
| **沒驗過** | Xcode 能不能編過、iPhone 上廣告出不出得來。這邊沒有 Mac 也沒有 iPhone，只能等 Allan 在手機上試 |

**踩過的坑**：

- **回呼不要交 lambda 給外掛**。`MobileAds.initialize(listener)` 會把 listener 留在外掛的 static 變數裡不清掉，lambda 活得比我們的腳本久，程式結束時記憶體會壞掉（在電腦上是結束時直接當掉，`sim_ads` 的結束碼變 134）。`ads.gd` 的回呼全部交方法。
- **指令列匯出 iOS 會漏掛廣告 SDK**。Godot 4.7 沒有外掛需要的新介面（4.8 才有），外掛改成匯出結束後「下一幀」才去補 `project.pbxproj`；`--headless --export-debug` 匯出完就結束，來不及補。圖形介面的編輯器會補。漏掉時 `grep -c PoingGodotAdMobDeps build/ios/PinLinPanLan.xcodeproj/project.pbxproj` 是 0，用 `godot --headless --path . -s tools/patch_ios_ads.gd` 補。
- **Xcode 要 26.2 以上**：Google Mobile Ads SDK 從 13.4.0（2026-05-18）起最低支援的 Xcode 是 26.2（Google 的 release notes），外掛 v5.1.0 用的是 13.9.0。
- `addons/admob/` 不是完整的外掛：拿掉了 `csharp/`、`gdscript/sample/`、`skills/`、`internal/translations/` 和範例才用的圖檔、字型、音樂（會被一起包進 App，沒拿掉的話 Web 版多 3 MB 以上；現在只多 0.3 MB）。升級外掛時從發行檔 `poing-godot-admob-vX.Y.Z.zip` 重新拿一份，照同樣的方式刪。
- `addons/admob/ios/bin/`、`android/bin/`、`downloads/` 是外掛下載的東西，外掛自己的 `.gitignore` 已經排除，不要 commit。
- 外掛在編輯器裡啟動時會呼叫 `ProjectSettings.save()`，所以 `project.godot` 會被存成 Godot 的格式（見第 2 節的注意）。

---

## 5. 畫面與回饋

| 元素 | 說明 |
|---|---|
| 背景 | 拍面色：紅 / 黑 / flip（每次拍到球後 0.5 秒換面） |
| 球 | 乒乓黃（預設）或白 |
| 置中計數 | 大數字 = 分數（半透明、壓在球之下），小字 `x連擊  最佳 分數`；冥想模式只有「第幾下」，有留邊（4.9） |
| 判定環 | 白線 6 px ＋極淡暗邊；冥想模式改成白線＋兩側桌面色（4.9 的留邊） |
| PERFECT | 金環從球擴大到 130 px，線淡掉的同時碎成 72 個光點往外飄散 |
| 撞牆 | 沿整個螢幕外框跑的雷射光，從撞點往兩側擴散、轉角自然繞過、漸暗 |
| 連擊 10+ | 邊緣白色波浪（三道正弦亮波沿外框跑） |
| 連擊 20+ | 球冒煙 |
| 連擊 30+ | 波浪轉金黃 |
| 連擊 40+ | 小火 |
| 連擊 50+ | 大火＋球帶光暈 |
| 首頁／結算頁 | 一顆球隨傾斜在桌面滾動，上面蓋毛玻璃；滾動與撞牆有觸覺 |
| 右上角按鈕 | 首頁 = 設定（齒輪）、遊戲中 = 暫停；依系統回報的安全區往下讓出瀏海／動態島（`hud.gd` 的 `_safe_top`，還沒有實機確認位置） |

### 5.1 畫面流程

1. （僅 iOS Web）感測器授權跳窗 →「啟用動作感測」
2. 首頁：PLPL 標誌、標題 PinLinPanLan、最佳成績、選拍面／球、「開始」、「冥想」、開發者模式開關、右上角設定
3. **第一次**按「開始」或「冥想」→ 三步教學（平舉手機 → 看白環收合 → 往上揮），看完或略過就直接進剛才選的模式；之後不再出現。教學第三步的文字是照一般模式寫的（「連續兩球沒接好就結束」），第一次就按「冥想」的人也會看到這一句
4. 遊戲中（右上角暫停）→ 暫停頁（音效／震動開關、繼續、主選單）→ 倒數 → 繼續
5. 結算：結束原因、本局分數、最佳（破紀錄顯示「新紀錄！」，平紀錄不算）、PERFECT/GOOD/BAD/MISS 四欄、再來一局／主選單
6. 設定頁：音效、震動、玩法教學（可重看）
7. 冥想：遊戲中（右上角暫停）→ 暫停頁（音效／震動開關、繼續、**結束**）→ 結束頁（拍了幾下、多久、背景是花）→ 再來一次／主選單

首頁的內容在 16:9 的螢幕（舊款 iPhone、平板、電腦瀏覽器，換算後高度 1280）放不下，`hud.gd` 的 `_fit_menu()` 會把整塊等比例縮小到剛好放得下（1280 高時約 0.91 倍）；夠長的手機不受影響。之後首頁再加東西不用另外處理。

### 5.2 文字與語言

- 場景與程式裡一律寫**英文原文**，同時是翻譯的 key；`scripts/i18n.gd` 的 `ZH_TW` 字典把它換成繁中（用 Godot 內建的 `Translation`：Label/Button 自動翻，程式組字串的地方用 `tr()`）。
- 目前固定顯示繁中。之後要英文或跟著系統語言，改 `i18n.gd` 裡的 `TranslationServer.set_locale(...)` 即可。
- 判定字樣 PERFECT / GOOD / BAD / MISS、標題 PinLinPanLan、開發者面板維持英文。
- 多行文字自己放 `\n` 斷行，不依賴自動換行，各平台的斷行結果才會一致。

### 5.3 中文字型

- `assets/fonts/NotoSansTC-Bold-subset.otf`：Noto Sans CJK TC Bold 的子集，只有介面用到的 142 個字，26 KB。授權 SIL OFL 1.1（可商用、可內嵌、可子集化；授權全文在 `assets/fonts/OFL.txt`）。
- 掛成 Godot 預設字型的**後備字型**（`i18n.gd` 的 `_install_font`）：英文與數字維持原本的樣子，只有中文用它。
- **加了新的中文字之後一定要重跑 `python3 tools/build_font.py`**（需要 `pip install fonttools`；會自動下載來源字型），再把 `assets/fonts/` 一起 commit。沒重跑的話新字會顯示成方框；`python3 tools/build_font.py --check` 會抓出來，CI 部署前也會跑這個檢查，缺字就不部署。

---

## 6. 試過並放棄的方案（不要重走）

| 方案 | 結論 | 原因 |
|---|---|---|
| 加速度計二次積分追蹤手機位置 | 放棄 | 誤差平方成長，幾秒內飄掉 |
| AR（ARKit／PocketAR）追蹤位置 | 暫不做 | 要一直開相機、相機朝地板時特徵點不足的風險、無法 Web 測試 |
| UWB（Nearby Interaction） | 放棄 | 需要第二台裝置；Apple Watch 只給距離不給方向 |
| iOS Web 震動 | 不可能 | Safari 無 `navigator.vibrate`；`<input switch>` hack 只在使用者親手點時觸發，程式模擬點擊無效（iOS 18.7 實測） |
| 高度判定 | 改掉 | 接近落地時高度變化太快，差 30 ms 等級就跳，玩家體感不一致 |
| 峰值時刻判定 | 改掉 | 揮擊後手的回彈會被當成第二次揮擊，BAD 時機會被判成 PERFECT |
| 球自動回螢幕中心 | 拿掉 | 玩家要自己控制球留在畫面內 |
| 光圈模式（zone mode） | 暫停，選單已隱藏 | 依賴位移，位移精度不夠；程式碼還在 |
| 瞄準框式的判定環 | 改掉 | Allan 覺得醜，用回單純的白線加粗 |

---

## 7. 實測數據（Allan 的 iPhone）

- Safari DeviceMotion 60 Hz、FPS 60
- 平放靜止時 Safari 回報重力 z = −9.69（取負前）
- 隨手往上揮峰值約 18 m/s²；正常遊玩揮擊峰值平均 7 m/s²
- 舊時間判定下，揮擊中位數穩定落在落地前 33–58 ms（已改為距離判定，此數據供參考）
- 觸覺（4.6）的數值**還沒有實機回饋**

---

## 8. 測試腳本

| 腳本 | 指令 | 用途 |
|---|---|---|
| `tests/sim_judge.gd` | `godot --headless --path . -s tests/sim_judge.gd` | 在指定 gap 揮擊，驗證判定、最後一次為準、亂晃、真實揮擊波形（含回彈） |
| `tests/sim_pause.gd` | 同上 | 暫停凍結、倒數後重新彈起、寬限中暫停先結算、切到背景自動暫停、單幀時間上限 |
| `tests/sim_save.gd` | 同上 | 存檔：重開後成績／外觀／設定都在、平紀錄不算新紀錄、打到一半切背景也存、壞檔不帶壞資料 |
| `tests/sim_haptic.gd` | 同上 | 觸覺邏輯：擊球分級、三連震、撞牆隨速度、滾動越快越密、靠牆不亂震、開關 |
| `tests/sim_zen.gd` | 同上 | 冥想模式：節奏和一般模式一樣（約 1.3 秒一下）、全 PERFECT 也碰不到花的上限、連續 MISS 不會結束、各判定開什麼花、花的大小與滑桿、花從開好就慢慢淡到消失（沒有突然不見的那一下）與數量上限、暫停／結束／再來一次、不動到一般模式的分數與物理、第一次按冥想先看教學、木魚聲、角落開花不出畫面、連打 3 分鐘 |
| `tests/sim_ads.gd` | 同上 | 廣告試裝：開發者面板的兩顆按鈕、沒按之前什麼都沒啟動、插頁（載入 → 暫停遊戲 → 播放 → 關閉）、獎勵（看完有獎勵、中途關掉沒有）、面板沒被撐出畫面。對的是外掛的假廣告，不是 Google 的 SDK |
| `tests/sim_game.gd` | 同上 | 整場景位移模擬（位移功能目前關閉，數字都是 0） |
| `tests/sim_move.gd` | 同上 | 位移模型參數比較 |
| `tools/build_font.py` | `python3 tools/build_font.py --check` | 中文字型子集有沒有缺字 |
| `tests/render_screens.gd` | `xvfb-run -a godot --path . --rendering-driver opengl3 -s tests/render_screens.gd -- 720x1560` | 離線渲染首頁、設定、教學三步、遊戲、暫停、倒數、結算到 `build/screen_*.png` |
| `tests/render_zen.gd` | 同上 | 冥想模式：首頁、各種花（紅／黑拍面）、開花過程、打到一半的花園、閃光、暫停頁、結束頁到 `build/zen_*.png`。同時**檢查留邊的像素**：球外圈、判定環兩側底下有花時也要是桌面色，球的細邊是淺色，閃光時空白處看不出圓；不對的話結束碼是 1 |
| `tests/render_ui.gd` | 同上（不用最後的尺寸參數） | 選單、遊戲、結算到 `build/ui_*.png` |
| `tests/render_judge.gd` | 同上 | 四個判定門檻當下的畫面 |
| `tests/render_perfect.gd` | 同上 | PERFECT 特效三個時間點 |
| `tests/render_combo.gd` | 同上 | 五個連擊階段 |
| `tests/render_wall.gd` | 同上 | 撞牆雷射光 |

- `sim_pause`、`sim_save`、`sim_haptic`、`sim_zen`、`sim_ads` 有任何一項不過，結束碼是 1。`sim_ads` 和其他幾支不同，是跨很多幀跑的（假廣告用計時器），大約要 5 秒。
- render 類腳本不能 `--headless`，需要虛擬顯示（xvfb）。
- headless 沒有真正的視窗，畫面大小是 1280×1280 而不是 720×1280；測試裡要用 `get_viewport_rect()` 算位置，不要寫死。
- Web 版另外用 Playwright + Chromium（`--use-gl=angle --use-angle=swiftshader`）實際跑過：授權跳窗、中文字型、教學、暫停、分頁切走自動暫停、重新整理後存檔還在；冥想模式的整個流程（開花在 WebGL 畫得出來、暫停 → 結束 → 結束頁 → 再來一次／主選單 → 回一般模式）。這些腳本沒有放進 repo。
- 本機匯出 Web 來測之前，先把 `build/` 裡的檢查圖移走：Web preset 沒有排除規則，留著會被一起包進去。
- 瀏覽器主控台的後門（`game.gd` 的 `_js_debug`）：`window.papapaDebug("bloom", "perfect", x, y)` 在指定的螢幕座標開一朵花、`("wall", x, y)` 製造一次撞牆光、`("freeze", 1)` 把球凍在半空。

---

## 9. 已知待辦

| 類別 | 項目 |
|---|---|
| 冥想 | 實機試：木魚聲像不像、音量；改成和一般模式一樣之後的節奏（`zen airtime s`）；花的大小（`zen flower size x`）、密度、留多久（`zen flower life s`）、多早開始淡（`zen fade from`）；留邊的寬度（`zen keyline px`、`zen rim px`）和數字會不會太搶眼；滿畫面的花時幀率順不順 |
| 冥想 | 第一版沒做、討論過的：計時（例如 3／5／10 分鐘自動結束）、念珠式計數、背景音樂 |
| 冥想 | 換花、換掉落物（見第 10 節第 2 點）：還沒定要哪幾種、分開選還是成套、選擇介面放哪 |
| 觸覺 | 實機試 4.6 的初值並調整（滾動的強度與密度最需要試） |
| 延遲 | dev 面板的 latency test 還沒收到實測數據 |
| 廣告 | **實機試 4.10 的兩顆測試按鈕**（Xcode 編不編得過、測試廣告出不出得來）。這一步過了才往下做 |
| 廣告 | 之後依序：換花／換掉落物與解鎖機制 → 插頁與獎勵接進遊戲 → 內購「完整版」與回復購買 → 追蹤授權（ATT）、同意畫面（UMP）、換成自己的 AdMob ID |
| 上架 | Apple Developer Program（每年 99 美元）、Paid Apps Agreement 與銀行／稅務資料（有內購才需要）、截圖、描述、隱私權政策網址、隱私標籤、TestFlight |
| 上架 | 匯出設定裡相機、相簿、麥克風的用途說明還是空的（Xcode 有三個警告） |
| 上架 | App 內的授權頁：Godot（MIT）與 Noto Sans TC（OFL）都要求隨附授權聲明 |
| 暫停 | 暫停可以重來一球（4.7 的已知取捨），做排行榜前要處理 |
| repo | 目前公開；上架前考慮改私人（Web 測試版會停掉，除非升級 GitHub Pro） |
| Android | 從未測過；原生震動需要在匯出設定開 VIBRATE 權限 |

## 10. 討論中的方向（未決定）

1. **音樂**：分層音樂隨連擊疊加、擊球發五聲音階的音；之後可做節奏模式（滯空時間鎖定 BPM：T = 60/BPM × 拍數，起跳速度 = g×T/2）
2. **冥想模式**：第一版已做（4.9）：不失敗、落點開花、節奏 2026-12-23 起和一般模式一樣（原本約 2 秒一下）（三個視覺方向裡 Allan 選了「落點開花」，另外兩個是中心曼陀羅、念珠邊框）、木魚音色。還沒做：計時制、念珠式計數。音樂分層 Allan 說要先試聽才知道，還沒開始
   - **換花、換掉落物**（2026-11-30 Allan 的想法）：開出來的花可以讓玩家換；冥想模式的球可以換成別的東西。2026-12-01 決定：**先不讓玩家放自己的圖，都是遊戲內建或解鎖的**。
   - 提過的候選（都還沒選）：開出來的東西＝花（現在的）／蓮花／圖騰或曼陀羅／煙火；掉下來的東西＝種子／水滴／木珠（念珠）／光球。掉落物落地時要和現在的球差不多大、接近圓形，白環才對得上。
   - 還沒決定：球是固定換一種還是也能選、花和掉落物分開選還是成套換、選擇介面放哪。畫圖的規則已經先定好了（4.9 的留邊）
3. **盈利**：原本傾向「免費＋一次買斷完整版＋外觀／音色內購」，避免廣告破壞沉浸感。**2026-12-20 Allan 決定要放廣告並上架**：先只上 iOS；廣告用插頁＋獎勵；買斷與內購保留。2026-12-23 同意的第一版規格：
   - 內購只有一個商品「完整版」：關掉插頁廣告＋解鎖全部外觀。外觀、音色分開賣留到之後。
   - 獎勵廣告：看一支，永久解鎖一樣外觀。
   - 插頁：一般模式每 3 局結束出一次；冥想模式不出；剛安裝的前幾局不出。
   - 還沒決定：第一批可解鎖的外觀是哪幾樣（候選見上面第 2 點）。
4. **差異化**：名字（乒乒乓乓狀聲詞）、手感調校、台灣乒乓與木魚的文化元素、自錄聲音
5. **增加爽快感的玩法**（2026-12-23 Allan 提的，**只討論、還沒要做**，他要先確認不會太複雜；畫風要維持現在這樣簡單）：
   - 有通關條件的關卡：例如連續回擊都落在指定範圍內、連續 PERFECT 幾次。
   - 道具：球碰到就獲得。例如「3 球內必定 combo」、「球變成三顆但縮小一點」。
   - 做成地城（dungeon）那種一路闖下去的形式。
   - 可以沿用的現成零件：隱藏中的光圈模式（落點要在圈內）、判定與連擊計數。
   - **同一天稍晚的決定：地城先不要；先設計關卡**，參考心流與遊戲的關卡設計，讓玩家從最簡單開始。
   - 設計稿放在 claude.ai 的專案文件 `claude/PinLinPanLan_關卡設計_草案.md`，不在這個 repo。**目前是 v0.2，還沒動工。**
   - 12/23 傍晚 Allan 的決定：闖關做成首頁第三顆按鈕（可以）；**不用三顆星，只有過關或沒過**，想像的是像《Bacon – The Game》那樣的遊戲；他自己玩是 PERFECT 比較多，新手可能 GOOD 和 PERFECT 各半、甚至都是 BAD。
   - v0.2 摘要（Claude 的提案，等 Allan 確認）：只有一條規則「給你 N 球，要中 K 球」，一關 2–5 球、約 3–7 秒；中到第 K 球就過關，確定不夠就馬上重來；過關自動接下一關、沒過自動重來，沒有結果頁；每一球都用同樣的力道彈起（不沿用一般模式的「BAD 之後變弱」和「連續兩球沒接好就結束」）；球速和一般模式一樣，不加速。4 章 × 5 關：拍得到（BAD 也算）→ 拍得好（GOOD 以上）→ 拍得準（PERFECT）→ 放得準（進圈），每章照起、承、承、轉、合排。同一關連續沒過 5 次可以跳過（之後可接獎勵廣告）。
   - 還沒有答案：N 球中 K 球是不是他要的感覺、過關與重來要不要全自動、第四章只靠傾斜控球的手感（光圈模式當初調的是手機位移，傾斜係數是 0）、過關送什麼與廣告放哪裡。

---

## 11. 開發協作規則

- Allan 以繁體中文溝通，偏好表格式整理、事實要附來源。
- 沒有明確指示要做的東西，不要自己動手做；想做先提議。
- 所有手感參數都用 `@export`，改值前先在 tune 面板試。
- 改判定、暫停、存檔、觸覺、冥想模式的邏輯後，先跑第 8 節對應的 `sim_*` 測試再推。
- 介面文字只改 `scripts/i18n.gd`；有新的中文字就重跑 `tools/build_font.py`。
- 不要 commit `export_presets.cfg` 的修改（見第 2 節）。
