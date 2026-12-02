## Oyuncunun sim durumu (veri sınıfı). Sözleşme: docs/CODE_CONTRACT.md §4
class_name PlayerState
extends RefCounted

var id: int = 0
var pos: Vector2 = Vector2.ZERO        ## hücre biriminde sürekli konum (hücre merkezi tam sayı)
var prev_pos: Vector2 = Vector2.ZERO   ## bir önceki tick'in konumu (görsel interpolasyon için)
var facing: Vector2i = Vector2i(0, 1)
var alive: bool = true
var wins: int = 0
var bombs_active: int = 0
## stats: speed (hücre/sn), range (bomba menzili), max_bombs
var stats: Dictionary = {"speed": 4.0, "range": 1, "max_bombs": 1}
## effects: etki adı -> kalan süre (sn) ya da true (süresiz). T-13: firewall, deploy, hotfix, push
var effects: Dictionary = {}
## Firewall bir patlamayı emdikten sonra aynı ateşe karşı kısa koruma (sn)
var grace: float = 0.0


func cell() -> Vector2i:
	return Vector2i(roundi(pos.x), roundi(pos.y))
