extends RefCounted
## 冥想模式的花：球落下的地方開一朵，周圍再冒幾朵小的往外散，留在畫面上慢慢變淡、淡到消失。
## 全部用程式畫，沒有圖檔。
##
## 做法：花的外形（一圈花瓣的輪廓）只在第一次用到時算一次，做成網格存起來；
## 之後每一幀只是把網格用不同的位置、大小、角度、顏色畫出來（CanvasItem.draw_mesh），
## 所以畫面上有兩百朵花也不會拖慢。
##
## game.gd 的用法：bloom() 開花、step() 每幀更新、draw() 在 _draw 裡畫（畫在背景之上、球之下）。

const MAX_FLOWERS := 240        ## 畫面上最多幾朵；超過就先拿掉最舊的
const GOLD := Color(1.0, 0.84, 0.3)
const CORE_SOFT := Color(1.0, 0.93, 0.62)
const BUD := Color(0.88, 0.96, 0.80)

## 每次冥想隨機挑一組配色，所以每一局的花園長得不一樣。都是偏亮的顏色，紅拍面、黑拍面上都看得清楚。
const PALETTES := [
	[Color(1.0, 0.80, 0.87), Color(1.0, 0.94, 0.96), Color(1.0, 0.90, 0.55), Color(0.99, 0.72, 0.80)],
	[Color(0.72, 0.88, 1.0), Color(0.83, 0.80, 1.0), Color(0.95, 0.97, 1.0), Color(0.70, 0.95, 0.92)],
	[Color(1.0, 0.82, 0.62), Color(1.0, 0.92, 0.74), Color(1.0, 0.92, 0.52), Color(1.0, 0.97, 0.90)],
	[Color(1.0, 0.97, 0.90), Color(1.0, 0.90, 0.55), Color(0.84, 0.80, 1.0), Color(0.76, 0.96, 0.84), Color(1.0, 0.80, 0.87)],
]

var life: float = 60.0          ## s，一朵花從開到完全淡掉（game.gd 會把 zen_flower_life 設進來）
var fade_from: float = 0.0      ## 壽命過了這個比例才開始變淡（game.gd 會把 zen_fade_from 設進來）。
                                ## 0 = 一開好就開始慢慢淡，整段壽命等速淡到看不見；0.7 = 前七成不變、最後三成才淡
var size: float = 1.0           ## 花的大小倍率（game.gd 會把 zen_flower_size 設進來）。下面寫的半徑都是 1.0 倍時的 px
var flowers: Array = []         ## 每朵花一個 Dictionary，舊的在前
var specks: Array = []          ## 開花瞬間噴出的花瓣碎片 {p, v, life, max, r, col}
var _palette: Array = PALETTES[0]
var _meshes: Dictionary = {}    ## "花瓣數_形狀" → ArrayMesh
var _anim_t: float = 0.0        ## 一直在走的時間，給花緩慢自轉用
var _seed_k: int = 0            ## 小花的落點用黃金角一朵一朵排開，鋪得均勻不會擠在一起


## 開始新的一次冥想：清空、換一組配色
func reset() -> void:
	flowers.clear()
	specks.clear()
	_seed_k = 0
	_palette = PALETTES[randi() % PALETTES.size()]


func clear() -> void:
	flowers.clear()
	specks.clear()


## 在 center（螢幕座標）開花。grade 決定開成什麼樣；vp 是畫面大小，小花不會散到畫面外。
func bloom(center: Vector2, grade: String, vp: Vector2) -> void:
	match grade:
		"perfect":
			_add_main(center, randf_range(94.0, 108.0) * size, true)
			_scatter(center, 5, vp)
			_burst(center, 12, 1.0)
		"good":
			_add_main(center, randf_range(62.0, 74.0) * size, false)
			_scatter(center, 3, vp)
			_burst(center, 7, 0.75)
		"bad":
			_add_bud(center)
		_:
			return   ## MISS：沒揮到，不開花
	while flowers.size() > MAX_FLOWERS:
		flowers.pop_front()


## 每幀更新。ageing = false 時花不再變老（結束頁要讓花園停在那裡），但剛開到一半的會開完。
func step(delta: float, ageing: bool) -> void:
	_anim_t += delta
	var alive: Array = []
	for f in flowers:
		if ageing or f["age"] < f["open"] + 1.2:
			f["age"] += delta
		if f["age"] < f["life"]:
			alive.append(f)
	flowers = alive
	if specks.is_empty():
		return
	var flying: Array = []
	for s in specks:
		s["life"] -= delta
		if s["life"] <= 0.0:
			continue
		s["p"] += s["v"] * delta
		s["v"] *= exp(-2.6 * delta)
		flying.append(s)
	specks = flying


func draw(ci: CanvasItem) -> void:
	var disc: ArrayMesh = _mesh(0, "disc")
	var glow: ArrayMesh = _mesh(0, "glow")
	for f in flowers:
		var age: float = f["age"]
		if age <= 0.0:
			continue   ## 還在等出場（小花是一朵接一朵冒出來的）
		var fade: float = _fade(age, f["life"])
		var pos: Vector2 = f["pos"]
		if f["travel"] > 0.0:
			pos = (f["from"] as Vector2).lerp(pos, _ease_out(age / f["travel"]))
		var r: float = f["r"] * lerpf(0.86, 1.0, fade)
		var rot: float = f["rot"] + f["spin"] * _anim_t
		## PERFECT 開花那一下底下有一團金色的光暈，往外散開、一秒多就消失
		if f["glow"] and age < 1.6:
			var g: float = 1.0 - age / 1.6
			ci.draw_mesh(glow, null, Transform2D(0.0, Vector2.ONE * r * (1.5 + 0.9 * (1.0 - g)), 0.0, pos), Color(GOLD, 0.55 * g))
		for layer in f["layers"]:
			## 每一層晚一點點才打開，看起來像一層一層綻放；打開時帶一點旋轉
			var u: float = (age - layer["delay"]) / f["open"]
			if u <= 0.0:
				continue
			var s: float = _ease_back(u) * layer["k"] * r
			if s < 0.5:
				continue
			var twist: float = 0.9 * (1.0 - minf(u, 1.0)) * (1.0 - minf(u, 1.0))
			ci.draw_mesh(layer["mesh"], null, Transform2D(rot + layer["rot"] + twist, Vector2(s, s), 0.0, pos), Color(layer["col"], fade))
	for s in specks:
		var a: float = s["life"] / s["max"]
		ci.draw_mesh(disc, null, Transform2D(0.0, Vector2.ONE * s["r"] * (0.5 + 0.5 * a), 0.0, s["p"]), Color(s["col"], 0.9 * a))


## ---------------- 花的組成 ----------------

## 落點的那一朵大花。PERFECT：三層花瓣 + 金色花心；GOOD：兩層 + 淡黃花心。
func _add_main(center: Vector2, radius: float, perfect: bool) -> void:
	var col: Color = _palette[randi() % _palette.size()]
	var shape: String = ["round", "pointed", "notched"][randi() % 3]
	var n: int = [8, 10, 12][randi() % 3] if perfect else [6, 8][randi() % 2]
	var layers: Array = [
		{"mesh": _mesh(n, shape), "k": 1.0, "rot": 0.0, "col": col, "delay": 0.0},
		{"mesh": _mesh(n, shape), "k": 0.66, "rot": PI / n, "col": col.lightened(0.28), "delay": 0.07},
	]
	if perfect:
		layers.append({"mesh": _mesh(maxi(5, n / 2), shape), "k": 0.40, "rot": 0.0, "col": col.lightened(0.5), "delay": 0.14})
		layers.append({"mesh": _mesh(0, "disc"), "k": 0.21, "rot": 0.0, "col": GOLD, "delay": 0.18})
		layers.append({"mesh": _mesh(0, "disc"), "k": 0.10, "rot": 0.0, "col": Color(1.0, 0.95, 0.72), "delay": 0.22})
	else:
		layers.append({"mesh": _mesh(0, "disc"), "k": 0.22, "rot": 0.0, "col": CORE_SOFT, "delay": 0.14})
	flowers.append({
		"kind": "main", "pos": center, "from": center, "travel": 0.0,
		"age": 0.0001, "life": life, "open": 0.5,
		"r": radius, "rot": randf_range(0.0, TAU), "spin": randf_range(-0.07, 0.07),
		"layers": layers, "glow": perfect,
	})


## 周圍的小花：從落點冒出來、滑到各自的位置。位置用黃金角排，整片鋪得均勻。
func _scatter(center: Vector2, count: int, vp: Vector2) -> void:
	## 可以散到多遠：寬的方向到螢幕邊，長的方向再遠一點（手機是直的）
	var reach := Vector2(vp.x * 0.5 - 36.0, minf(vp.y * 0.5 - 90.0, vp.x * 0.9))
	var inside := Rect2(Vector2(28.0, 28.0), vp - Vector2(56.0, 56.0))
	for i in count:
		## 球落在牆邊時，朝牆外的方向放不下：往下一個黃金角找，最多試幾次，真的找不到才貼著邊放
		var target := center
		for attempt in 8:
			_seed_k += 1
			var ang: float = _seed_k * 2.39996 + randf_range(-0.25, 0.25)
			var d: float = lerpf(0.34, 1.0, sqrt(float(_seed_k % 55) / 55.0))
			target = center + Vector2(cos(ang) * reach.x, sin(ang) * reach.y) * d
			if inside.has_point(target):
				break
		target.x = clampf(target.x, 28.0, vp.x - 28.0)
		target.y = clampf(target.y, 28.0, vp.y - 28.0)
		var col: Color = _palette[randi() % _palette.size()]
		var n: int = [5, 5, 6][randi() % 3]
		var shape: String = ["round", "notched", "pointed"][randi() % 3]
		var radius: float = (randf_range(15.0, 24.0) if randf() < 0.65 else randf_range(26.0, 38.0)) * size
		flowers.append({
			"kind": "small", "pos": target, "from": center, "travel": randf_range(0.55, 0.85),
			"age": -0.06 * i - randf_range(0.0, 0.05), "life": life * randf_range(0.8, 1.05), "open": 0.4,
			"r": radius, "rot": randf_range(0.0, TAU), "spin": randf_range(-0.12, 0.12),
			"layers": [
				{"mesh": _mesh(n, shape), "k": 1.0, "rot": 0.0, "col": col, "delay": 0.0},
				{"mesh": _mesh(0, "disc"), "k": 0.27, "rot": 0.0, "col": CORE_SOFT, "delay": 0.08},
			],
			"glow": false,
		})


## BAD：只冒一個小花苞，比較快消失
func _add_bud(center: Vector2) -> void:
	flowers.append({
		"kind": "bud", "pos": center + Vector2(randf_range(-26.0, 26.0), randf_range(-26.0, 26.0)) * size, "from": center, "travel": 0.0,
		"age": 0.0001, "life": life * 0.4, "open": 0.35,
		"r": randf_range(17.0, 22.0) * size, "rot": randf_range(0.0, TAU), "spin": 0.0,
		"layers": [
			{"mesh": _mesh(5, "pointed"), "k": 1.0, "rot": 0.0, "col": BUD, "delay": 0.0},
			{"mesh": _mesh(0, "disc"), "k": 0.42, "rot": 0.0, "col": BUD.lightened(0.4), "delay": 0.05},
		],
		"glow": false,
	})


## 開花瞬間往外噴的幾片碎花瓣
func _burst(center: Vector2, count: int, power: float) -> void:
	for i in count:
		var ang: float = TAU * (i + randf()) / count
		var col: Color = _palette[randi() % _palette.size()]
		var t: float = randf_range(0.6, 1.0)
		specks.append({
			"p": center, "v": Vector2(cos(ang), sin(ang)) * randf_range(260.0, 520.0) * power,
			"life": t, "max": t, "r": randf_range(4.0, 8.0) * size, "col": col.lightened(0.2),
		})


## ---------------- 動畫曲線 ----------------

## 變淡：1 → 0。從壽命的 fade_from 開始等速淡下去，壽命結束時剛好看不見，所以不會有「突然不見」的那一下。
## 每一層花瓣各自用這個不透明度畫，層疊的花心會比外圈晚一點淡掉，看起來像由外往內慢慢消失。
func _fade(age: float, total: float) -> float:
	var u: float = age / maxf(0.01, total)
	var from: float = clampf(fade_from, 0.0, 0.95)
	if u <= from:
		return 1.0
	return clampf(1.0 - (u - from) / (1.0 - from), 0.0, 1.0)


## 0 → 1，尾端會稍微衝過頭再回來（花「彈」開的感覺）
func _ease_back(u: float) -> float:
	if u >= 1.0:
		return 1.0
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)


func _ease_out(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)


## ---------------- 網格 ----------------

## 取得（必要時建立）一種形狀的網格。n = 花瓣數；
## shape = round 圓瓣 | pointed 尖瓣 | notched 瓣尖有缺口（像櫻花）| disc 圓片 | glow 中心實、邊緣透明的光暈
func _mesh(n: int, shape: String) -> ArrayMesh:
	var key := "%d_%s" % [n, shape]
	if not _meshes.has(key):
		if shape == "disc":
			_meshes[key] = _build_disc(1.0)
		elif shape == "glow":
			_meshes[key] = _build_disc(0.0)
		else:
			_meshes[key] = _build_flower(n, shape)
	return _meshes[key]


## 一圈花瓣的輪廓：半徑隨角度起伏，花瓣中線最長（1.0）、兩片花瓣之間凹進去。
## 從中心拉成扇形三角網格；整圈是一個不重疊的形狀，所以整朵變淡時不會有疊色的痕跡。
## 頂點顏色：中心暗一點、花瓣尖亮一點、凹處稍暗 → 畫出來自然有深淺。
func _build_flower(n: int, shape: String) -> ArrayMesh:
	var seg := 14
	var total := n * seg
	var verts := PackedVector2Array([Vector2.ZERO])
	var cols := PackedColorArray([Color(0.8, 0.8, 0.8)])
	for i in total:
		var th: float = TAU * i / total
		var x: float = fposmod(float(i) / seg + 0.5, 1.0) * 2.0 - 1.0   ## −1..1 橫跨一片花瓣，0 = 花瓣中線
		var r: float = _petal_profile(x, shape)
		verts.append(Vector2(cos(th), sin(th)) * r)
		var g: float = lerpf(0.87, 1.0, clampf((r - 0.35) / 0.65, 0.0, 1.0))
		cols.append(Color(g, g, g))
	var idx := PackedInt32Array()
	for i in total:
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + (i + 1) % total)
	return _to_mesh(verts, cols, idx)


func _petal_profile(x: float, shape: String) -> float:
	var ax: float = absf(x)
	match shape:
		"pointed":
			return 0.34 + 0.66 * pow(1.0 - ax, 0.72)
		"notched":
			return 0.40 + 0.60 * (pow(cos(PI * 0.5 * ax), 0.5) - 0.13 * exp(-pow(x / 0.2, 2.0))) / 0.87
	return 0.42 + 0.58 * pow(cos(PI * 0.5 * ax), 0.5)


## 圓片。rim_alpha = 邊緣的不透明度：1 = 實心圓；0 = 從中心往外漸漸透明（光暈）
func _build_disc(rim_alpha: float) -> ArrayMesh:
	var total := 28
	var verts := PackedVector2Array([Vector2.ZERO])
	var cols := PackedColorArray([Color.WHITE])
	for i in total:
		var th: float = TAU * i / total
		verts.append(Vector2(cos(th), sin(th)))
		cols.append(Color(1.0, 1.0, 1.0, rim_alpha))
	var idx := PackedInt32Array()
	for i in total:
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + (i + 1) % total)
	return _to_mesh(verts, cols, idx)


func _to_mesh(verts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
