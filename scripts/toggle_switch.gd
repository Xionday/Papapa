extends Button
## 自己畫的開關：膠囊軌道 + 圓鈕，開的時候是球的黃色。
## 狀態就是 Button 的 button_pressed，使用者切換時發 toggled(on)。
## 程式要設定狀態（不想觸發 toggled）用 set_on()。

const TRACK_ON := Color(1.0, 0.87, 0.2)
const TRACK_OFF := Color(1, 1, 1, 0.18)
const KNOB := Color(1.0, 0.98, 0.93)
const KNOB_SHADOW := Color(0, 0, 0, 0.22)

var _t: float = 0.0      ## 0 = 關，1 = 開；切換時滑過去
var _track := StyleBoxFlat.new()


func _ready() -> void:
	toggle_mode = true
	flat = true
	text = ""
	focus_mode = Control.FOCUS_NONE
	## Button 自己的底圖全部關掉，只留下面 _draw 畫的
	var none := StyleBoxEmpty.new()
	for st in ["normal", "pressed", "hover", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, none)
	_t = 1.0 if button_pressed else 0.0


## 直接設成開或關：不發 toggled、不播滑動動畫
func set_on(on: bool) -> void:
	set_pressed_no_signal(on)
	_t = 1.0 if on else 0.0
	queue_redraw()


func _process(delta: float) -> void:
	var target: float = 1.0 if button_pressed else 0.0
	if _t == target:
		return
	_t = move_toward(_t, target, delta * 9.0)
	queue_redraw()


func _draw() -> void:
	var r: float = size.y * 0.5
	_track.bg_color = TRACK_OFF.lerp(TRACK_ON, _t)
	_track.set_corner_radius_all(int(r))
	_track.anti_aliasing = true
	draw_style_box(_track, Rect2(Vector2.ZERO, size))
	var kx: float = lerp(r, size.x - r, _t)
	var kr: float = r - 6.0
	draw_circle(Vector2(kx, r + 2.0), kr, KNOB_SHADOW)
	draw_circle(Vector2(kx, r), kr, KNOB)
