## Otomatik 3B çözünürlük (T-61): %100 ile başlar; ortalama FPS iki ardışık pencerede hedefin altında kalırsa bir basamak iner
## (1.0 → 0.85 → 0.75 → 0.65). Geri çıkmaz (salınım/titreme olmasın). Yalnızca görünümü etkiler; simülasyona dokunmaz.
class_name AutoQuality
extends Node

const STEPS := [1.0, 0.85, 0.75, 0.65]
const WINDOW := 2.0          # sn: FPS ölçüm penceresi
const WARMUP := 4.0          # sn: ilk açılış/ısındırma karelerini sayma
const LOW_FPS := 46.0
const NEED_LOW_WINDOWS := 2

var scale_index := 0
var _t := 0.0
var _frames := 0
var _low := 0


## Saf karar fonksiyonu (test edilir): mevcut basamak, pencere FPS'i ve ardışık düşük pencere sayısı → yeni basamak.
static func next_index(index: int, fps: float, low_windows: int) -> int:
	if fps >= LOW_FPS:
		return index
	if low_windows >= NEED_LOW_WINDOWS and index < STEPS.size() - 1:
		return index + 1
	return index


func current_scale() -> float:
	return STEPS[scale_index]


func _process(delta: float) -> void:
	if delta > 0.5:   # sekme arka planda / yükleme: ölçümü bozma
		_t = 0.0
		_frames = 0
		return
	_t += delta
	if _t < WARMUP:
		return
	_frames += 1
	if _t - WARMUP < WINDOW:
		return
	var fps := float(_frames) / (_t - WARMUP)
	_low = _low + 1 if fps < LOW_FPS else 0
	var idx := next_index(scale_index, fps, _low)
	if idx != scale_index:
		scale_index = idx
		_low = 0
		get_viewport().scaling_3d_scale = STEPS[idx]
	_t = WARMUP
	_frames = 0
