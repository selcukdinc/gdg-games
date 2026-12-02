## Bir oyuncunun tek bir tick için girişi. İnsan (InputRouter) ve bot (BotBrain) aynı tipi üretir.
## Sözleşme: docs/CODE_CONTRACT.md §3
class_name PlayerCommand
extends RefCounted

var move: Vector2i = Vector2i.ZERO
var place_bomb: bool = false
var action: bool = false
