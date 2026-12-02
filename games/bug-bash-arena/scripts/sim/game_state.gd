## Oyun durumu — görselden bağımsız saf mantık katmanı.
## İMZALAR SABİTTİR (docs/CODE_CONTRACT.md). Gövdeleri Sonnet T-12/T-13'te yazar.
## Değişiklik gerekiyorsa şefe (Opus) sor.
class_name GameState
extends RefCounted

const W := 13
const H := 11
const TICK_RATE := 60

enum Tile { EMPTY, WALL, BORDER, CRATE, SERVER }

const POWERUPS := ["range", "batch", "cache", "push", "firewall", "deploy", "hotfix"]
const SPAWN_CELLS := [Vector2i(1, 1), Vector2i(11, 9), Vector2i(11, 1), Vector2i(1, 9)]

signal round_started(round_index: int)
signal countdown_tick(seconds_left: int)
signal round_ended(winner_id: int)
signal match_ended(winner_id: int)
signal player_moved(id: int, pos: Vector2, facing: Vector2i)
signal player_eliminated(id: int, cell: Vector2i, by_id: int)
signal player_powered(id: int, kind: String)
signal player_effect_ended(id: int, kind: String)
signal shield_consumed(id: int)
signal bomb_placed(bomb_id: int, cell: Vector2i, owner_id: int, fuse: float)
signal bomb_kicked(bomb_id: int, dir: Vector2i)
signal bomb_moved(bomb_id: int, pos: Vector2)
signal bomb_stopped(bomb_id: int, cell: Vector2i)
signal explosion_started(bomb_id: int, center: Vector2i, cells: Array)
signal crate_destroyed(cell: Vector2i)
signal powerup_spawned(cell: Vector2i, kind: String)
signal powerup_collected(cell: Vector2i, kind: String, player_id: int)
signal powerup_destroyed(cell: Vector2i, kind: String)
signal sudden_death_started()
signal server_dropped(cell: Vector2i)
signal time_changed(seconds_left: int)

var config: MatchConfig
var rng := RandomNumberGenerator.new()


func _init(p_config: MatchConfig) -> void:
	config = p_config
	rng.seed = p_config.seed


func start_round() -> void:
	pass


func step(_dt: float, _commands: Array) -> void:
	pass


func tile_at(_cell: Vector2i) -> int:
	return Tile.EMPTY


func powerup_at(_cell: Vector2i) -> String:
	return ""


func bombs() -> Array:
	return []


func players() -> Array:
	return []


func time_left() -> float:
	return 0.0


func is_sudden_death() -> bool:
	return false


func round_index() -> int:
	return 0


func danger_map() -> PackedFloat32Array:
	return PackedFloat32Array()


static func cell_to_world(p: Vector2) -> Vector3:
	return Vector3(p.x - 6.0, 0.0, p.y - 5.0)
