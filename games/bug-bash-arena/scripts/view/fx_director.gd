## Sim sinyalleri → efekt sahneleri (Assets.vfx(...).play(ctx)) + kamera sarsıntısı.
## Efekt sahneleri oyun durumuna erişmez; ctx ASSET_SPEC §6'ya göre. Settings.reduced_fx'e uyar.
class_name FxDirector
extends Node

const SHAKE_EXPLOSION := 0.35
const SHAKE_DECAY := 2.5
const SHAKE_MAX_OFFSET := 0.25
## Maç kurulurken shader ısındırması (T-21d): Compatibility/WebGL'de ilk çizimdeki derleme takılmasını önler.
const PREWARM_KEYS := ["vfx_explosion", "vfx_fuse", "vfx_crate_break", "vfx_powerup_spawn",
	"vfx_eliminate", "vfx_confetti", "vfx_shield", "vfx_server_drop"]

var _view: Node3D
var _state: GameState
var _camera: Camera3D
var _shake := 0.0
var _fuse_fx: Dictionary = {}   # bomb_id -> vfx node


func setup(view: Node3D, state: GameState, camera: Camera3D) -> void:
	_view = view
	_state = state
	_camera = camera
	state.bomb_placed.connect(_on_bomb_placed)
	state.explosion_started.connect(_on_explosion_started)
	state.crate_destroyed.connect(_on_crate_destroyed)
	state.player_eliminated.connect(_on_player_eliminated)
	state.powerup_spawned.connect(_on_powerup_spawned)
	state.server_dropped.connect(_on_server_dropped)
	state.round_ended.connect(_on_round_ended)
	_prewarm()


## Her vfx sahnesinin kök script'inde `static func prewarm(parent)` varsa çağırır; yoksa (greybox) atlar.
func _prewarm() -> void:
	for key: String in PREWARM_KEYS:
		var path := "res://assets/vfx/%s.tscn" % key
		if not ResourceLoader.exists(path):
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var script: Script = null
		var st := scene.get_state()
		for i in st.get_node_property_count(0):
			if st.get_node_property_name(0, i) == "script":
				script = st.get_node_property_value(0, i)
		if script and script.has_method("prewarm"):
			script.call("prewarm", _view)


func _reduced() -> bool:
	return Settings.reduced_fx


func _spawn(key: String, ctx: Dictionary, parent: Node = null) -> Node3D:
	var v := Assets.vfx(key)
	ctx["reduced"] = _reduced()
	(parent if parent else _view).add_child(v)
	v.call("play", ctx)
	return v


func _on_bomb_placed(bomb_id: int, _cell: Vector2i, _owner: int, _fuse: float) -> void:
	var bn: Node3D = _view.call("bomb_node", bomb_id)
	if bn == null:
		return
	var tip := bn.find_child("FuseTip", true, false) as Node3D
	if tip == null:
		return
	_fuse_fx[bomb_id] = _spawn("vfx_fuse", {"center": tip.global_position}, tip)


func _on_explosion_started(bomb_id: int, center: Vector2i, cells: Array) -> void:
	var fuse: Node3D = _fuse_fx.get(bomb_id)
	if fuse and is_instance_valid(fuse):
		fuse.call("stop")
	_fuse_fx.erase(bomb_id)
	var world_cells: Array[Vector3] = []
	for c: Vector2i in cells:
		world_cells.append(GameState.cell_to_world(Vector2(c)))
	_spawn("vfx_explosion", {"cells": world_cells, "center": GameState.cell_to_world(Vector2(center))})
	if not _reduced():
		_shake = minf(1.0, _shake + SHAKE_EXPLOSION)


func _on_crate_destroyed(cell: Vector2i) -> void:
	_spawn("vfx_crate_break", {"center": GameState.cell_to_world(Vector2(cell))})


func _on_player_eliminated(id: int, cell: Vector2i, _by_id: int) -> void:
	var color: Color = Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[id], Color.WHITE)
	_spawn("vfx_eliminate", {"center": GameState.cell_to_world(Vector2(cell)), "color": color})


func _on_powerup_spawned(cell: Vector2i, kind: String) -> void:
	_spawn("vfx_powerup_spawn", {"center": GameState.cell_to_world(Vector2(cell)), "kind": kind})


func _on_server_dropped(cell: Vector2i) -> void:
	_spawn("vfx_server_drop", {"center": GameState.cell_to_world(Vector2(cell))})
	if not _reduced():
		_shake = minf(1.0, _shake + 0.15)


func _on_round_ended(winner_id: int) -> void:
	if winner_id < 0:
		return
	var color: Color = Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[winner_id], Color.WHITE)
	_spawn("vfx_confetti", {"center": Vector3(0, 3, 0), "color": color})


func _process(delta: float) -> void:
	if _camera == null:
		return
	if _shake > 0.0 and not _reduced():
		_shake = maxf(0.0, _shake - SHAKE_DECAY * delta)
		var m := _shake * _shake * SHAKE_MAX_OFFSET
		_camera.h_offset = randf_range(-m, m)
		_camera.v_offset = randf_range(-m, m)
	else:
		_shake = 0.0
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
