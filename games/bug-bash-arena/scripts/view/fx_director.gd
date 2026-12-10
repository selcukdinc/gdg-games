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


## Çizerek ısındırma (T-32c). Compatibility/WebGL renderer shader/dokuyu İLK ÇİZİMDE derler; `prewarm()` yalnızca kaynak
## oluşturduğundan ilk bomba/patlama/güçlendirme/eleme anlarında 150–900 ms'lik takılmalar kalıyordu (docs/PERF.md §3).
## Burada her efekt, model ve oyuncu rengi arena ortasında GERÇEKTEN 3 kare çizilir; üstte opak bir örtü olduğundan
## oyuncu görmez. `Settings.reduced_fx`'ten bağımsızdır (her zaman tam varyant derlenir). Maç kurulurken bir kez çağrılır.
const WARM_FRAMES := 3
const WARM_COVER := Color(0.05, 0.06, 0.09)   # menü zemin rengi: geçiş fark edilmez
const WARM_POWERUPS := ["range", "batch", "cache", "push", "firewall", "deploy", "hotfix"]
const WARM_BLOCKS := ["blk_wall", "blk_border", "blk_bug", "blk_server"]


func warm_draw() -> void:
	if _view == null or PerfProbe.skip_warm():
		return
	var t0 := Time.get_ticks_usec()
	Audio.prewarm()
	var cover := CanvasLayer.new()
	cover.layer = 200
	var rect := ColorRect.new()
	rect.color = WARM_COVER
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(rect)
	add_child(cover)
	var holder := Node3D.new()
	holder.name = "WarmDraw"
	_view.add_child(holder)

	var row := [0]   # lambda ilkel değerleri kopyalar; dizi ile paylaş
	var place := func(node: Node3D) -> void:
		node.position = GameState.cell_to_world(Vector2(3 + row[0] % 7, 3 + row[0] / 7))
		holder.add_child(node)
		row[0] += 1
	# Modeller: bomba (+fitil efekti), 7 güçlendirme, 4 oyuncu (renk başına ayrı materyal; klipler), 4 blok türü
	var bomb := Assets.model("bmb_commit")
	place.call(bomb)
	var tip := bomb.find_child("FuseTip", true, false) as Node3D
	if tip:
		_spawn_warm("vfx_fuse", {"center": tip.global_position}, tip)
	for kind: String in WARM_POWERUPS:
		place.call(Assets.model("pwr_" + kind))
	for model_key: String in ArenaView.PLAYER_MODELS:
		var m := Assets.model(model_key)
		m.scale = Vector3.ONE * ArenaView.CHAR_SCALE
		place.call(m)
		var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			for clip in ["walk", "place", "eliminated", "win"]:
				if ap.has_animation(clip):
					ap.play(clip)
					break
	for block_key: String in WARM_BLOCKS:
		place.call(Assets.model(block_key))
	# Efektler: gerçek oyundaki çağrılarla aynı ctx; renk/tür/boyut varyantlarının hepsi
	var mid := GameState.cell_to_world(Vector2(6, 5))
	for arms in [[Vector2(0, 0)], [Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)],
			[Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(-1, 0), Vector2(-2, 0), Vector2(0, 1), Vector2(0, 2), Vector2(0, -1), Vector2(0, -2)]]:
		var world_cells: Array[Vector3] = []
		for a: Vector2 in arms:
			world_cells.append(mid + Vector3(a.x, 0.0, a.y))
		_spawn_warm("vfx_explosion", {"cells": world_cells, "center": mid})
	_spawn_warm("vfx_crate_break", {"center": mid + Vector3(1, 0, 1)})
	_spawn_warm("vfx_server_drop", {"center": mid + Vector3(-1, 0, 1)})
	for kind: String in WARM_POWERUPS:
		_spawn_warm("vfx_powerup_spawn", {"center": mid + Vector3(0, 0, -1), "kind": kind})
	for model_key: String in ArenaView.PLAYER_MODELS:
		var color: Color = Assets.PLAYER_COLORS.get(model_key, Color.WHITE)
		_spawn_warm("vfx_eliminate", {"center": mid + Vector3(-1, 0, -1), "color": color})
		_spawn_warm("vfx_confetti", {"center": Vector3(0, 3, 0), "color": color})
	_spawn_warm("vfx_shield", {"center": mid, "color": Color("#4285F4")})

	for i in WARM_FRAMES:
		await RenderingServer.frame_post_draw
	holder.queue_free()
	cover.queue_free()
	PerfProbe.span("warm_draw", t0)


func _spawn_warm(key: String, ctx: Dictionary, parent: Node = null) -> void:
	var v := Assets.vfx(key)
	ctx["reduced"] = false
	(parent if parent else _view.get_node_or_null("WarmDraw")).add_child(v)
	if v.has_method("play"):
		v.call("play", ctx)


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
	# Elektrik Kesintisi: uzaktaki patlamaların alev görseli çizilmez (yalnız yakın mesafe <= 5.0 blok)
	if _state != null and _state.config.has_mod("blackout") and is_instance_valid(_view):
		var near := false
		var hslots: Dictionary = _view.get("human_slots") if _view.get("human_slots") is Dictionary else {}
		var ids: Array = hslots.keys()
		if ids.is_empty():
			ids = [0]
		for pid in ids:
			if int(pid) < _state.players().size():
				var lp: PlayerState = _state.players()[int(pid)]
				if lp.pos.distance_to(Vector2(center)) <= 5.0:
					near = true
					break
		if not near:
			return
	var world_cells: Array[Vector3] = []
	for c: Vector2i in cells:
		world_cells.append(_state.to_world(Vector2(c)))
	_spawn("vfx_explosion", {"cells": world_cells, "center": _state.to_world(Vector2(center))})
	if not _reduced():
		_shake = minf(1.0, _shake + SHAKE_EXPLOSION)


func _on_crate_destroyed(cell: Vector2i) -> void:
	_spawn("vfx_crate_break", {"center": _state.to_world(Vector2(cell))})


func _on_player_eliminated(id: int, cell: Vector2i, _by_id: int) -> void:
	var color: Color = Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[id], Color.WHITE)
	_spawn("vfx_eliminate", {"center": _state.to_world(Vector2(cell)), "color": color})


func _on_powerup_spawned(cell: Vector2i, kind: String) -> void:
	_spawn("vfx_powerup_spawn", {"center": _state.to_world(Vector2(cell)), "kind": kind})


func _on_server_dropped(cell: Vector2i) -> void:
	_spawn("vfx_server_drop", {"center": _state.to_world(Vector2(cell))})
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
