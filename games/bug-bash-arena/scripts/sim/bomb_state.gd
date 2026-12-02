## Bombanın sim durumu (veri sınıfı). Sözleşme: docs/CODE_CONTRACT.md §4
class_name BombState
extends RefCounted

var id: int = 0
var cell: Vector2i = Vector2i.ZERO
var pos: Vector2 = Vector2.ZERO
var owner: int = 0
var fuse_left: float = 2.5
var range: int = 1
var moving_dir: Vector2i = Vector2i.ZERO
## Koyulduğu anda üstünde duran oyuncular; bombadan tam çıkana kadar içinden geçebilir.
var pass_ids: Array = []
## Deploy etkisiyle koyulduysa fitille patlamaz (T-13)
var remote: bool = false
