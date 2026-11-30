extends Control
## 教學的動畫示意圖，純 _draw，不用任何圖檔。
## step 0 平舉手機：手機從直立放平，球落在上面彈（斜上方看下去的立體示意）
## step 1 看白環收合：就是玩家實際看到的螢幕（俯視），球落下、白環往球收、貼上的瞬間變金色
## step 2 往上揮：立體示意，白環貼到球的瞬間手機往上頂一下，球彈回去

@export var step: int = 0:
	set(v):
		step = v
		_time = 0.0
		_sync_children()
		queue_redraw()

const RED := Color(0.91, 0.42, 0.40)
const BODY := Color(0.13, 0.12, 0.13)
const BODY_EDGE := Color(0.05, 0.05, 0.06)
const BALL := Color(1.0, 0.87, 0.2)
const CREAM := Color(1.0, 0.95, 0.85)
const GOLD := Color(1.0, 0.84, 0.3)
const PERFECT_COL := Color(0.36, 0.79, 0.65)

var _time: float = 0.0

## ---- step 1 用的子節點：螢幕內容要裁切在螢幕範圍內，所以畫在一個 clip_contents 的子 Control 上 ----
class ScreenCanvas:
	extends Control
	func _draw() -> void:
		get_parent()._draw_screen(self)

const BEZEL := 14.0
var _screen: Control
var _bezel: Panel


func _ready() -> void:
	_screen = ScreenCanvas.new()
	_screen.clip_contents = true
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_bezel = Panel.new()
	_bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = BODY
	sb.set_border_width_all(int(BEZEL))
	sb.set_corner_radius_all(44)
	sb.anti_aliasing = true
	_bezel.add_theme_stylebox_override("panel", sb)
	add_child(_bezel)
	resized.connect(_sync_children)
	_sync_children()


func restart() -> void:
	_time = 0.0
	queue_redraw()


func _phone_rect() -> Rect2:
	var h: float = minf(size.y - 16.0, 540.0)
	var w: float = h * 0.52
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _sync_children() -> void:
	if _screen == null:
		return
	var top_view: bool = step == 1
	_screen.visible = top_view
	_bezel.visible = top_view
	var pr := _phone_rect()
	_bezel.position = pr.position
	_bezel.size = pr.size
	_screen.position = pr.position + Vector2(BEZEL, BEZEL)
	_screen.size = pr.size - Vector2(BEZEL, BEZEL) * 2.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()
	if _screen != null and _screen.visible:
		_screen.queue_redraw()


func _draw() -> void:
	match step:
		0: _draw_hold_flat()
		1: pass   ## 螢幕內容由 _draw_screen 畫在子節點上，外框是 _bezel
		_: _draw_swing()


## ================= 小型透視投影 =================
## 世界座標：x 向右、y 向上、z 往畫面深處。相機在前上方，俯角 CAM_PITCH 往下看。
const CAM_PITCH := 0.56      ## 弧度，約 32°
const CAM_DIST := 9.0
var _origin: Vector2 = Vector2.ZERO
var _unit: float = 200.0


func _setup_camera() -> void:
	_unit = minf(size.x * 0.36, size.y * 0.37)
	_origin = Vector2(size.x * 0.5, size.y * 0.66)


func _depth(p: Vector3) -> float:
	return p.z * cos(CAM_PITCH) - p.y * sin(CAM_PITCH)


func _proj(p: Vector3) -> Vector2:
	var up: float = p.y * cos(CAM_PITCH) + p.z * sin(CAM_PITCH)
	var s: float = CAM_DIST / (CAM_DIST + _depth(p))
	return _origin + Vector2(p.x, -up) * s * _unit


## 這個深度上，世界 1 單位等於幾 px
func _px_at(p: Vector3) -> float:
	return CAM_DIST / (CAM_DIST + _depth(p)) * _unit


## ================= 手機 =================
const PH_HW := 0.5           ## 半寬
const PH_HL := 1.03          ## 半長
const PH_RAD := 0.17         ## 圓角
const PH_THICK := 0.10


## 圓角矩形外框上的點（手機自己的平面座標 u 寬、v 長），逆時針
func _rrect(hw: float, hl: float, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [
		Vector2(hw - rad, hl - rad), Vector2(-hw + rad, hl - rad),
		Vector2(-hw + rad, -hl + rad), Vector2(hw - rad, -hl + rad)]
	for i in 4:
		for j in 7:
			var a: float = PI * 0.5 * (i + j / 6.0)
			pts.append(corners[i] + Vector2(cos(a), sin(a)) * rad)
	return pts


## 手機平面上的點 → 世界座標。pitch = 手機豎起的角度（0 = 平放螢幕朝上，90° = 直立面向玩家）
func _phone_pt(uv: Vector2, pitch: float, center: Vector3, off: float = 0.0) -> Vector3:
	var normal := Vector3(0.0, cos(pitch), -sin(pitch))
	return center + Vector3(uv.x, uv.y * sin(pitch), uv.y * cos(pitch)) + normal * off


func _draw_phone(pitch: float, center: Vector3) -> void:
	var face := PackedVector2Array()
	var both := PackedVector2Array()
	for uv in _rrect(PH_HW, PH_HL, PH_RAD):
		var f := _proj(_phone_pt(uv, pitch, center))
		face.append(f)
		both.append(f)
		both.append(_proj(_phone_pt(uv, pitch, center, -PH_THICK)))
	## 機身厚度：正面與背面外框合起來的凸包
	var hull := Geometry2D.convex_hull(both)
	if hull.size() > 3:
		hull.remove_at(hull.size() - 1)   ## convex_hull 會把第一點再放一次在最後
		draw_colored_polygon(hull, BODY_EDGE)
	draw_colored_polygon(face, BODY)
	var scr := PackedVector2Array()
	for uv in _rrect(PH_HW - 0.06, PH_HL - 0.06, PH_RAD - 0.05):
		scr.append(_proj(_phone_pt(uv, pitch, center, 0.002)))
	draw_colored_polygon(scr, RED)


## 手機在「地上」的影子：手機往上頂的時候影子留在原地，看得出手機離開了原本的高度
func _draw_floor_shadow(pitch: float, lift: float) -> void:
	var c := _proj(Vector3(0.0, -0.62, 0.0))
	var rx: float = _unit * lerpf(0.66, 0.56, clampf(lift / 0.4, 0.0, 1.0))
	var ry: float = _unit * (0.05 + 0.2 * cos(pitch))
	var pts := PackedVector2Array()
	for i in 40:
		var a: float = TAU * i / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, Color(0, 0, 0, lerpf(0.2, 0.11, clampf(lift / 0.4, 0.0, 1.0))))


## 球（在手機中心正上方 h）和它落在螢幕上的影子。和遊戲同一個慣例：球越高影子越大越淡。
func _draw_ball_3d(center: Vector3, h: float, alpha: float = 1.0) -> void:
	if alpha <= 0.0:
		return
	var rad := 0.21
	var k: float = clampf(h / 1.5, 0.0, 1.0)
	var sr: float = lerpf(rad * 0.8, rad * 1.75, k)
	var sh := PackedVector2Array()
	for i in 28:
		var a: float = TAU * i / 28.0
		sh.append(_proj(center + Vector3(cos(a) * sr, 0.004, sin(a) * sr)))
	draw_colored_polygon(sh, Color(0, 0, 0, lerpf(0.5, 0.14, k) * alpha))
	var bc := center + Vector3(0.0, h + rad, 0.0)
	var p := _proj(bc)
	var r: float = rad * _px_at(bc)
	draw_circle(p + Vector2(0, r * 0.08), r, Color(BALL.darkened(0.25), alpha))
	draw_circle(p, r * 0.96, Color(BALL, alpha))
	draw_circle(p + Vector2(-r * 0.3, -r * 0.32), r * 0.28, Color(1, 1, 1, 0.55 * alpha))


## 躺在手機平面上的圓環（立體示意裡的判定環）
func _draw_ring_3d(center: Vector3, rad: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 57:
		var a: float = TAU * i / 56.0
		pts.append(_proj(center + Vector3(cos(a) * rad, 0.01, sin(a) * rad)))
	draw_polyline(pts, col, width, true)


func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## ================= step 0：平舉手機 =================
func _draw_hold_flat() -> void:
	_setup_camera()
	const PERIOD := 5.0
	const UPRIGHT := 1.36    ## 約 78°
	var t: float = fmod(_time, PERIOD)
	## 0.0–0.5 直立 → 0.5–1.4 放平 → 1.4–4.0 平舉、球在上面彈 → 4.0–4.8 豎回去
	var pitch: float = UPRIGHT
	if t >= 0.5 and t < 1.4:
		pitch = UPRIGHT * (1.0 - _ease((t - 0.5) / 0.9))
	elif t >= 1.4 and t < 4.0:
		pitch = 0.0
	elif t >= 4.0 and t < 4.8:
		pitch = UPRIGHT * _ease((t - 4.0) / 0.8)
	var center := Vector3(0.0, 0.42 * sin(pitch), 0.0)
	_draw_floor_shadow(pitch, 0.0)
	_draw_phone(pitch, center)
	## 球：1.4 從上面掉進來，之後每 0.75 秒彈一下，最後一下往上飛走並淡出
	if t >= 1.4 and t < 4.0:
		var bt: float = t - 1.4
		var h: float
		var alpha := 1.0
		if bt < 0.4:
			var u: float = bt / 0.4
			h = 1.5 * (1.0 - u * u)
			alpha = clampf(bt / 0.15, 0.0, 1.0)
		else:
			var w: float = fmod(bt - 0.4, 0.75) / 0.75
			h = 1.05 * 4.0 * w * (1.0 - w)
			if bt > 0.4 + 0.75 * 2.0:
				## 第三下：只走上升的那一半，邊升邊淡出
				var rise: float = (bt - 0.4 - 0.75 * 2.0) / 0.7
				h = 1.5 * (1.0 - (1.0 - rise) * (1.0 - rise))
				alpha = clampf(1.0 - rise, 0.0, 1.0)
		_draw_ball_3d(center, h, alpha)


## ================= step 2：往上揮 =================
func _draw_swing() -> void:
	_setup_camera()
	const PERIOD := 2.2      ## 一次彈跳；t = 0 是球碰到拍面的瞬間
	const APEX := 1.45
	var t: float = fmod(_time, PERIOD)
	## 揮擊：比接觸早一點點起手，快速頂上去再慢慢放回來
	var ts: float = fmod(t + 0.06, PERIOD)
	var lift: float = 0.34 * _ease(ts / 0.13) * (1.0 - _ease((ts - 0.18) / 0.5))
	var center := Vector3(0.0, lift, 0.0)
	var u: float = t / PERIOD
	var h: float = APEX * 4.0 * u * (1.0 - u)

	_draw_floor_shadow(0.0, lift)
	## 往上的速度線（在手機下方）
	if ts < 0.34:
		var la: float = 1.0 - ts / 0.34
		for i in 3:
			var x: float = (-0.3 + 0.3 * i)
			var top := _proj(Vector3(x, lift - 0.2, -0.75))
			var bottom := _proj(Vector3(x, lift - 0.2 - 0.3 * la - 0.12, -0.75))
			draw_line(top, bottom, Color(CREAM, 0.6 * la), 5.0, true)
	_draw_phone(0.0, center)

	## 白環：從最高點開始，由外往球收，落地瞬間剛好貼住
	if t >= PERIOD * 0.5:
		var ru: float = (t - PERIOD * 0.5) / (PERIOD * 0.5)
		var ring_r: float = lerpf(1.85, 0.21, ru)
		_draw_ring_3d(center, ring_r, Color(0, 0, 0, 0.16 * clampf(ru / 0.12, 0.0, 1.0)), 9.0)
		_draw_ring_3d(center, ring_r, Color(1, 1, 1, 0.9 * clampf(ru / 0.12, 0.0, 1.0)), 5.0)
	## 貼上的瞬間：環變金色往外散
	if t < 0.5:
		var gu: float = t / 0.5
		var ge: float = 1.0 - (1.0 - gu) * (1.0 - gu)
		_draw_ring_3d(center, lerpf(0.24, 0.62, ge), Color(GOLD, 1.0 - gu), 6.0)
	_draw_ball_3d(center, h)

	## 往上的箭頭（手機右邊）：揮的那一下最亮，之後淡掉
	var aa: float = 0.25 + 0.75 * clampf(1.0 - ts / 0.6, 0.0, 1.0)
	var base := _proj(Vector3(1.05, lift * 0.6, 0.0))
	_draw_up_arrow(base, _unit * 0.5, Color(CREAM, aa))


## 往上的粗箭頭：一根直桿 + 箭頭，p 是底端
func _draw_up_arrow(p: Vector2, length: float, col: Color) -> void:
	var w: float = length * 0.16
	var head: float = length * 0.42
	var tip := p + Vector2(0, -length)
	var pts := PackedVector2Array([
		p + Vector2(-w * 0.5, 0), p + Vector2(w * 0.5, 0),
		tip + Vector2(w * 0.5, head * 0.9), tip + Vector2(head * 0.62, head * 0.9),
		tip, tip + Vector2(-head * 0.62, head * 0.9), tip + Vector2(-w * 0.5, head * 0.9)])
	draw_colored_polygon(pts, col)


## ================= step 1：看白環收合（俯視 = 遊戲畫面）=================
func _draw_screen(ci: Control) -> void:
	var sz := ci.size
	ci.draw_rect(Rect2(Vector2.ZERO, sz), RED)
	## 球放在螢幕中央偏下，上面留給分數（實際遊戲裡分數在正中央、球會到處飄）
	var c := Vector2(sz.x * 0.5, sz.y * 0.62)
	var font := ThemeDB.fallback_font
	var num := "12"
	var nfs := int(sz.x * 0.36)
	var nw: float = font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
	ci.draw_string(font, Vector2(sz.x * 0.5 - nw * 0.5, sz.y * 0.36), num, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, Color(1, 1, 1, 0.3))

	const PERIOD := 2.4      ## 一次彈跳；t = 0 是落地瞬間，PERIOD/2 是最高點
	const SHOW := 0.55       ## 高度比例低於這個才看得到球（太高就飛出視線）
	var t: float = fmod(_time, PERIOD)
	var u: float = t / PERIOD
	var h: float = 4.0 * u * (1.0 - u)
	var r_land: float = sz.x * 0.125
	var r_high: float = sz.x * 0.29
	var k: float = clampf(h / SHOW, 0.0, 1.0)
	var ball_r: float = lerpf(r_land, r_high, k)
	var ball_a: float = clampf((1.0 - k) / 0.12, 0.0, 1.0)

	## 影子：球越高越大越淡
	ci.draw_circle(c, lerpf(sz.x * 0.08, sz.x * 0.24, h), Color(0, 0, 0, lerpf(0.5, 0.12, h)))

	## 白環：最高點出現在螢幕外，等速往球收，落地瞬間貼住球
	if t >= PERIOD * 0.5:
		var ru: float = (t - PERIOD * 0.5) / (PERIOD * 0.5)
		var start: float = maxf(c.length(), (sz - c).length()) + 12.0
		var ring_r: float = ball_r + (1.0 - ru) * (start - r_land)
		ci.draw_arc(c, ring_r, 0.0, TAU, 72, Color(0, 0, 0, 0.18), 8.0, true)
		ci.draw_arc(c, ring_r, 0.0, TAU, 72, Color(1, 1, 1, 0.9), 4.5, true)

	## 貼上的瞬間：金環往外散 + PERFECT
	if t < 0.5:
		var gu: float = t / 0.5
		var ge: float = 1.0 - (1.0 - gu) * (1.0 - gu)
		ci.draw_arc(c, lerpf(r_land + 4.0, r_land * 2.5, ge), 0.0, TAU, 64, Color(GOLD, 1.0 - gu), 5.0, true)
	if t < 0.8:
		var pa: float = clampf((0.8 - t) / 0.3, 0.0, 1.0)
		var word := "PERFECT"
		var pfs := int(sz.x * 0.13)
		var pw: float = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x
		ci.draw_string(font, Vector2(c.x - pw * 0.5, sz.y * 0.14 - t * 10.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, Color(PERFECT_COL, pa))

	## 球
	if ball_a > 0.0:
		ci.draw_circle(c + Vector2(0, ball_r * 0.08), ball_r, Color(BALL.darkened(0.25), ball_a))
		ci.draw_circle(c, ball_r * 0.96, Color(BALL, ball_a))
		ci.draw_circle(c + Vector2(-ball_r * 0.3, -ball_r * 0.32), ball_r * 0.28, Color(1, 1, 1, 0.55 * ball_a))
