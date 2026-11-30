extends Node
## 程式合成的音效，不需要音檔。原生與 Web 都能用。
## Web 版：瀏覽器要在使用者點過畫面後才允許出聲，Godot 會在第一次觸控時自動解鎖。

const RATE := 22050

## 冥想模式的木魚聲：名稱 → 幾個變化版，每個是 [主音頻率, 音量, 餘韻秒數, 亮度 0~1]（意思見 _wood）。
## 打得越準音越高、越亮、餘韻越長；沒揮到（miss）只有球落在拍面上的一聲悶響。
const MUYU := {
	"muyu_perfect": [[640.0, 0.62, 0.085, 1.0], [628.0, 0.62, 0.085, 1.0], [652.0, 0.62, 0.085, 1.0]],
	"muyu_good": [[520.0, 0.5, 0.07, 0.7], [510.0, 0.5, 0.07, 0.7], [530.0, 0.5, 0.07, 0.7]],
	"muyu_bad": [[330.0, 0.4, 0.045, 0.3], [322.0, 0.4, 0.045, 0.3]],
	"muyu_miss": [[170.0, 0.22, 0.035, 0.0]],
}

## 名稱 → AudioStreamWAV，或是一組變化版（Array）；有變化版的每次播放隨機挑一個，連續敲才不會像機器
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _zen_todo: Array = []   ## 還沒合成的木魚聲 [名稱, 參數]


func _ready() -> void:
	## 名稱: [頻率列表, 長度秒, 音量 0~1, 波形 sine|square|noise]
	_streams["perfect"] = _tone([880.0, 1320.0], 0.18, 0.5, "sine")
	_streams["good"] = _tone([660.0], 0.12, 0.45, "sine")
	_streams["bad"] = _tone([220.0], 0.14, 0.45, "square")
	_streams["miss"] = _tone([160.0], 0.2, 0.4, "square")
	_streams["stop"] = _tone([140.0, 100.0], 0.4, 0.5, "square")
	_streams["tick"] = _tone([1200.0], 0.03, 0.25, "sine")
	_streams["wall"] = _tone([300.0], 0.06, 0.3, "square")
	_streams["zone"] = _tone([523.0, 784.0, 1047.0], 0.22, 0.4, "sine")
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for nm in MUYU:
		_streams[nm] = []
		for prm in MUYU[nm]:
			_zen_todo.append([nm, prm])


## 木魚聲合成比較花時間（一個幾毫秒，網頁版更久），全部擠在進冥想模式的那一幀會頓一下。
## 所以開 App 之後一幀做一個，玩家還在首頁時就做完了。
func _process(_delta: float) -> void:
	if _zen_todo.is_empty():
		set_process(false)
		return
	_build_next_zen()


func _build_next_zen() -> void:
	var job: Array = _zen_todo.pop_front()
	var prm: Array = job[1]
	(_streams[job[0]] as Array).append(_wood(prm[0], prm[1], prm[2], prm[3]))


## 進冥想模式時呼叫：把還沒做完的木魚聲一次補完（通常早就做完了，這裡什麼都不用做）
func prepare_zen() -> void:
	while not _zen_todo.is_empty():
		_build_next_zen()


func play(name: String) -> void:
	if name.begins_with("muyu_"):
		prepare_zen()
	if not _streams.has(name):
		return
	var s: Variant = _streams[name]
	if s is Array:
		if s.is_empty():
			return
		s = s[randi() % s.size()]
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.play()


## 產生一段 16-bit 單聲道 WAV：多個頻率依序接起來（琶音），指數衰減包絡
func _tone(freqs: Array, length: float, vol: float, wave: String) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var seg: float = float(n) / freqs.size()
	for i in n:
		var f: float = freqs[int(i / seg)]
		var t: float = float(i) / RATE
		var env: float = exp(-5.0 * t / length) * (1.0 - exp(-t * 400.0))
		var v: float
		match wave:
			"square":
				v = 1.0 if fmod(t * f, 1.0) < 0.5 else -1.0
				v *= 0.6
			"noise":
				v = randf_range(-1.0, 1.0)
			_:
				v = sin(TAU * f * t)
		var s := int(clamp(v * env * vol, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	return _wav(data)


## 木魚（空心木頭被敲一下）：一個主音加兩個不成整數倍的泛音，各自很快地衰減；
## 最前面幾毫秒音高略高再掉下來、外加一點雜音，聽起來才有「叩」的敲擊感。
## freq 主音頻率；vol 音量；ring 主音的衰減時間（秒，越大餘韻越長）；bright 0~1 泛音多寡（越大越清亮）
func _wood(freq: float, vol: float, ring: float, bright: float) -> AudioStreamWAV:
	var length := 0.3
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph1 := 0.0
	var ph2 := 0.0
	var ph3 := 0.0
	for i in n:
		var t: float = float(i) / RATE
		var f: float = freq * (1.0 + 0.10 * exp(-t / 0.006))
		ph1 += TAU * f / RATE
		ph2 += TAU * f * 2.76 / RATE
		ph3 += TAU * f * 5.40 / RATE
		var v: float = sin(ph1) * exp(-t / ring)
		v += (0.18 + 0.30 * bright) * sin(ph2) * exp(-t / (ring * 0.45))
		v += (0.05 + 0.18 * bright) * sin(ph3) * exp(-t / (ring * 0.2))
		v += 0.35 * randf_range(-1.0, 1.0) * exp(-t / 0.0025)
		v *= 1.0 - exp(-t * 2500.0)          ## 極短的起音，避免開頭「啪」一聲爆音
		v *= minf(1.0, (length - t) / 0.02)  ## 結尾收乾淨
		var s := int(clamp(v * vol * 0.75, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
