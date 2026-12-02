## Maç görünümü: arena, bloklar, oyuncular, bombalar. GameState'i yalnızca OKUR ve sinyalleri dinler.
## Sim'i sabit 60 Hz (_physics_process) ile sürer, görseli Engine.get_physics_interpolation_fraction() ile akıtır.
class_name ArenaView
extends Node3D

const PLAYER_MODELS := ["chr_blue", "chr_red", "chr_yellow", "chr_green"]
const BLOCK_MODELS := {
	GameState.Tile.WALL: "blk_wall", GameState.Tile.BORDER: "blk_border",
	GameState.Tile.CRATE: "blk_bug", GameState.Tile.SERVER: "blk_server",
}

var state: GameState
var camera: Camera3D
var fx: FxDirector
## Oyuncu kimliği -> InputRouter slotu (yalnızca insanlar) ve -> BotBrain (yalnızca botlar). MatchSetup'tan kurulur.
var human_slots: Dictionary = {}
var bots: Dictionary = {}
var overlay: MatchOverlay

var _arena: Node3D
var _blocks: Dictionary = {}       # Vector2i -> Node3D
var _bomb_nodes: Dictionary = {}   # bomb_id -> Node3D
var _player_nodes: Array = []
var _powerup_nodes: Dictionary = {}   # Vector2i -> Node3D
var _match_over := false
var hud: Hud
var _time := 0.0


func _ready() -> void:
	var cfg := MatchConfig.new()
	var players := MatchSetup.active()
	cfg.player_count = players.size()
	cfg.arena = MatchSetup.arena
	cfg.seed = randi()
	state = GameState.new(cfg)
	human_slots = MatchSetup.bind_inputs()
	for i in players.size():
		if players[i]["kind"] == MatchSetup.Kind.BOT:
			bots[i] = BotBrain.new(i, players[i]["level"], cfg.seed + i * 7919)
	_arena = Assets.arena(cfg.arena)
	add_child(_arena)
	camera = Camera3D.new()
	camera.fov = 45.0
	camera.current = true
	add_child(camera)
	var rig := _arena.get_node_or_null("CameraRig") as Node3D
	if rig:
		camera.global_transform = rig.global_transform
	state.round_started.connect(_on_round_started)
	state.bomb_placed.connect(_on_bomb_placed)
	state.explosion_started.connect(_on_explosion_started)
	state.crate_destroyed.connect(_on_crate_destroyed)
	state.player_eliminated.connect(_on_player_eliminated)
	state.powerup_spawned.connect(_on_powerup_spawned)
	state.powerup_collected.connect(_on_powerup_removed)
	state.powerup_destroyed.connect(_on_powerup_removed)
	state.server_dropped.connect(_on_server_dropped)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(func(_w: int) -> void: _match_over = true)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(state)
	fx = FxDirector.new()
	fx.name = "FxDirector"
	add_child(fx)
	fx.setup(self, state, camera)
	Audio.bind_state(state)
	overlay = MatchOverlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	overlay.setup(self, state, players)
	InputRouter.clear_latches()
	state.start_round()


func _exit_tree() -> void:
	Audio.unbind_state()


func bomb_node(bomb_id: int) -> Node3D:
	return _bomb_nodes.get(bomb_id)


func _physics_process(delta: float) -> void:
	var commands: Array = []
	for p: PlayerState in state.players():
		if human_slots.has(p.id):
			commands.append(InputRouter.poll(human_slots[p.id]))
		elif bots.has(p.id):
			commands.append((bots[p.id] as BotBrain).command(state))
		else:
			commands.append(null)
	state.step(delta, commands)


func _process(delta: float) -> void:
	_time += delta
	var f := Engine.get_physics_interpolation_fraction()
	for p: PlayerState in state.players():
		var n: Node3D = _player_nodes[p.id]
		n.visible = p.alive
		if not p.alive:
			continue
		var pos := p.prev_pos.lerp(p.pos, f)
		var moving := p.prev_pos != p.pos
		n.position = GameState.cell_to_world(pos) + Vector3(0, absf(sin(_time * 14.0)) * 0.08 if moving else 0.0, 0)
		var target_yaw := atan2(float(p.facing.x), float(p.facing.y))
		n.rotation.y = lerp_angle(n.rotation.y, target_yaw, minf(1.0, delta * 18.0))
	for n: Node3D in _powerup_nodes.values():
		n.rotation.y += delta * 2.0
		n.position.y = 0.12 + 0.08 * sin(_time * 4.0)
	for b: BombState in state.bombs():
		var bn: Node3D = _bomb_nodes.get(b.id)
		if bn == null:
			continue
		bn.position = GameState.cell_to_world(b.pos)
		# Fitil azaldıkça şişip parlar (ASSET_SPEC §5: Body ölçeklenir, emission artar)
		var urgency := 1.0 - clampf(b.fuse_left / maxf(0.01, state.config.fuse_seconds), 0.0, 1.0)
		var body := bn.get_node_or_null("Body") as MeshInstance3D
		if body:
			var pulse := 1.0 + (0.08 + 0.12 * urgency) * sin(_time * (6.0 + 14.0 * urgency))
			body.scale = Vector3.ONE * pulse
			var mat := body.material_override as StandardMaterial3D
			if mat and mat.emission_enabled:
				mat.emission_energy_multiplier = 0.2 + 2.5 * urgency * (0.5 + 0.5 * sin(_time * 20.0))


# ---------------------------------------------------------------- kurulum

func _on_round_started(_round: int) -> void:
	for n in _blocks.values():
		n.queue_free()
	_blocks.clear()
	for n in _bomb_nodes.values():
		n.queue_free()
	_bomb_nodes.clear()
	for n in _player_nodes:
		n.queue_free()
	_player_nodes.clear()
	for n in _powerup_nodes.values():
		n.queue_free()
	_powerup_nodes.clear()
	for y in GameState.H:
		for x in GameState.W:
			var c := Vector2i(x, y)
			var t := state.tile_at(c)
			if BLOCK_MODELS.has(t):
				var n := Assets.model(BLOCK_MODELS[t])
				n.position = GameState.cell_to_world(Vector2(c))
				add_child(n)
				_blocks[c] = n
	for p: PlayerState in state.players():
		var n := Assets.model(PLAYER_MODELS[p.id])
		n.position = GameState.cell_to_world(p.pos)
		add_child(n)
		_player_nodes.append(n)


func _on_bomb_placed(bomb_id: int, cell: Vector2i, _owner_id: int, _fuse: float) -> void:
	var n := Assets.model("bmb_commit")
	n.position = GameState.cell_to_world(Vector2(cell))
	add_child(n)
	_bomb_nodes[bomb_id] = n


func _on_explosion_started(bomb_id: int, _center: Vector2i, _cells: Array) -> void:
	var n: Node3D = _bomb_nodes.get(bomb_id)
	if n:
		n.queue_free()
		_bomb_nodes.erase(bomb_id)


func _on_crate_destroyed(cell: Vector2i) -> void:
	var n: Node3D = _blocks.get(cell)
	if n:
		n.queue_free()
		_blocks.erase(cell)


func _on_powerup_spawned(cell: Vector2i, kind: String) -> void:
	var n := Assets.model("pwr_" + kind)
	n.position = GameState.cell_to_world(Vector2(cell))
	add_child(n)
	_powerup_nodes[cell] = n


func _on_powerup_removed(cell: Vector2i, _kind: String, _player_id := -1) -> void:
	var n: Node3D = _powerup_nodes.get(cell)
	if n:
		n.queue_free()
		_powerup_nodes.erase(cell)


func _on_server_dropped(cell: Vector2i) -> void:
	var old: Node3D = _blocks.get(cell)
	if old:
		old.queue_free()
	var n := Assets.model("blk_server")
	n.position = GameState.cell_to_world(Vector2(cell))
	add_child(n)
	_blocks[cell] = n


func _on_round_ended(_winner_id: int) -> void:
	# Maç bitmediyse kısa bir bekleyişten sonra sonraki tur
	await get_tree().create_timer(3.5, false).timeout
	if not _match_over and is_inside_tree():
		state.start_round()


func _on_player_eliminated(_id: int, _cell: Vector2i, _by_id: int) -> void:
	pass   # görünürlük _process'te alive'a bağlı; efekt FxDirector'da
