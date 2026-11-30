@tool
extends Control
## 小圖示，純 _draw。glyph: pause（兩條直槓）| gear（齒輪）
## 底下墊一個半透明的圓，紅拍面、黑拍面上都看得清楚。

@export var glyph: String = "pause":
	set(v):
		glyph = v
		queue_redraw()

const INK := Color(1.0, 0.95, 0.85, 0.95)
const BACK := Color(0, 0, 0, 0.24)


func _draw() -> void:
	var c := size * 0.5
	var r: float = min(size.x, size.y) * 0.5
	draw_circle(c, r * 0.86, BACK)
	match glyph:
		"gear":
			_draw_gear(c, r)
		_:
			_draw_pause(c, r)


func _draw_pause(c: Vector2, r: float) -> void:
	var bw: float = r * 0.17
	var bh: float = r * 0.66
	var gap: float = r * 0.13
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK
	sb.set_corner_radius_all(int(bw * 0.35))
	draw_style_box(sb, Rect2(c.x - gap - bw, c.y - bh * 0.5, bw, bh))
	draw_style_box(sb, Rect2(c.x + gap, c.y - bh * 0.5, bw, bh))


func _draw_gear(c: Vector2, r: float) -> void:
	## 一圈粗環 + 8 顆齒；中間留空，露出底下的圓
	var ring_r: float = r * 0.30
	var ring_w: float = r * 0.17
	var tooth_w: float = r * 0.17
	var tooth_in: float = ring_r + ring_w * 0.2
	var tooth_out: float = r * 0.52
	for i in 8:
		draw_set_transform(c, TAU * i / 8.0, Vector2.ONE)
		draw_rect(Rect2(-tooth_w * 0.5, -tooth_out, tooth_w, tooth_out - tooth_in), INK)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_arc(c, ring_r, 0.0, TAU, 48, INK, ring_w, true)
