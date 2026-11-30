extends Control
## 玩法教學：三步，每步一張動畫示意圖（tutorial_view.gd）＋ 一句話。
## 第一次按「開始」時自動出現，看完直接開打；之後可以從設定頁再打開。
## 文字寫英文原文，顯示時由翻譯換成中文（見 i18n.gd）。

## start_game = true：看完要直接開始一局（從「開始」進來的）；false：回到原本的頁面（從設定進來的）
signal closed(start_game: bool)

const STEPS := [
	["Hold it flat", "One hand, screen facing up.\nYour phone is the paddle."],
	["Watch the ring", "The ball bounces up, then falls back.\nA white ring closes in on it."],
	["Swing up", "Flick the phone up as the ring meets the ball.\nBetter timing scores more. Two misses in a row end the run."],
]

var step: int = 0
var _start_after: bool = false

@onready var _header: Label = $VBox/Header
@onready var _view: Control = $VBox/View
@onready var _title: Label = $VBox/Title
@onready var _body: Label = $VBox/Body
@onready var _next: Button = $VBox/Next
@onready var _skip: Button = $VBox/Skip


func _ready() -> void:
	visible = false
	_next.pressed.connect(_on_next)
	_skip.pressed.connect(func(): _close())


func open(start_after: bool) -> void:
	_start_after = start_after
	step = 0
	visible = true
	_refresh()


func _on_next() -> void:
	if step >= STEPS.size() - 1:
		_close()
		return
	step += 1
	_refresh()


func _close() -> void:
	visible = false
	closed.emit(_start_after)


func _refresh() -> void:
	var last: bool = step == STEPS.size() - 1
	_header.text = "%s   %d / %d" % [tr("HOW TO PLAY"), step + 1, STEPS.size()]
	_view.step = step
	_title.text = STEPS[step][0]
	_body.text = STEPS[step][1]
	if last:
		_next.text = "START" if _start_after else "DONE"
	else:
		_next.text = "NEXT"
	## 最後一步只留一顆主按鈕；高度留著，版面不會跳
	_skip.modulate.a = 0.0 if last else 1.0
	_skip.disabled = last
