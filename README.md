# PinLinPanLan（PLPL）

手機當桌球拍的體感小遊戲：手機平舉、螢幕就是拍面，球落地的瞬間把手機往上揮。原型代號 Papapa。

兩個模式：**一般**（連續拍越多下越好，連續兩球沒接好就結束）與**冥想**（不會失敗、節奏和一般模式一樣、每拍一下在落點開一朵花、擊球是木魚聲）。

Godot 4.7.2（GDScript）。同一份專案出兩種版本：

| 版本 | 怎麼拿到 |
|---|---|
| Web 測試版 | push 到 `main` → GitHub Actions 匯出 → GitHub Pages：<https://xionday.github.io/Papapa/> |
| 原生 iOS | Godot 匯出 Xcode 專案 → Xcode 簽章安裝（震動的強弱與滾動觸感只有這個版本有） |

**完整的現況、機制、參數、放棄過的方案、測試方法都在 [`HANDOFF.md`](HANDOFF.md)。** 接手前先讀那份。

## 最常用的幾件事

| 要做什麼 | 怎麼做 |
|---|---|
| 本機開啟 | Godot 4.7.2 開 `project.godot`（感測器在編輯器裡永遠是 0，手感要在實機測） |
| 改介面文字 | 只改 `scripts/i18n.gd`；有新的中文字要重跑 `python3 tools/build_font.py` |
| 調手感 | 首頁打開「開發者模式」→ 遊戲中右下角 `tune`；數值定案後改 `scripts/game.gd` 開頭的 `@export var` |
| 跑測試 | `godot --headless --path . -s tests/sim_judge.gd`（另有 `sim_pause`、`sim_save`、`sim_haptic`、`sim_zen`、`sim_ads`）；`python3 tools/build_font.py --check` |
| 看畫面 | `xvfb-run -a godot --path . --rendering-driver opengl3 -s tests/render_screens.gd -- 720x1560` → `build/screen_*.png`（冥想模式用 `tests/render_zen.gd` → `build/zen_*.png`） |

## 授權

- 中文字型：Noto Sans CJK TC（SIL Open Font License 1.1），授權全文在 `assets/fonts/OFL.txt`。
- 引擎：Godot Engine（MIT）。
- 廣告外掛：Poing Studios Godot AdMob Plugin v5.1.0（MIT），授權全文在 `addons/admob/LICENSE`。目前只有開發者面板的測試按鈕會用到，見 `HANDOFF.md` 4.10。
