## Maç görünümü: arena, bloklar, oyuncular, bombalar. GameState'i yalnızca OKUR ve sinyalleri dinler.
## Sim'i sabit 60 Hz (_physics_process) ile sürer, görseli Engine.get_physics_interpolation_fraction() ile akıtır.
class_name ArenaView
extends Node3D

const PLAYER_MODELS := ["chr_blue", "chr_red", "chr_yellow", "chr_green"]
## Karakterlerin görsel ölçeği (hücreye göre küçük görünüyordu). T-30'da şef ayarlar.
const CHAR_SCALE := 1.25
## Kamera 53° aşağı bakar: alt sıradaki karakterler neredeyse tepeden (~68°), üst sıradakiler ~42° görünür ve
## alttakiler "yüzüstü yatmış" durur. Karakterler kameraya doğru, bakış açısı bu referansı aşan kadar öne yatırılır.
const TILT_REF_DEG := 45.0
const TILT_MAX_DEG := 30.0
## Fitilin son bu kadar saniyesinde bomba nabzı hızlanır
const FUSE_PANIC_SECONDS := 0.6
const BLOCK_MODELS := {
	GameState.Tile.WALL: "blk_wall", GameState.Tile.BORDER: "blk_border",
	GameState.Tile.CRATE: "blk_bug", GameState.Tile.SERVER: "blk_server",
}
const ARENA_CRATE_MODELS := {
	"arn_winter": "blk_gift",
	"arn_core": "blk_magma_crate",
}
const SHADER_BLACKOUT := preload("res://assets/vfx/blackout_overlay.gdshader")

var state: GameState
var camera: Camera3D
var fx: FxDirector
## Oyuncu kimliği -> InputRouter slotu (yalnızca insanlar) ve -> BotBrain (yalnızca botlar). MatchSetup'tan kurulur.
var human_slots: Dictionary = {}
var bots: Dictionary = {}
var overlay: MatchOverlay
var command_source: CommandSource
var online_hud: OnlineHud

var _arena: Node3D
var _blocks: Dictionary = {}       # Vector2i -> Node3D
var _bomb_nodes: Dictionary = {}   # bomb_id -> Node3D
var _player_nodes: Array = []
var _powerup_nodes: Dictionary = {}   # Vector2i -> Node3D
var _match_over := false
var hud: Hud
var _time := 0.0
var _anim_players: Dictionary = {}   # oyuncu kimliği -> AnimationPlayer (GLB'de klip yoksa yok)
var _anim_lock: Dictionary = {}      # oyuncu kimliği -> bu zamana (sn) kadar `place` gibi tek seferlik klip sürer
var _elim_visible_until: Dictionary = {}   # oyuncu kimliği -> eleme klibi bitene kadar görünür kal
var _winner_id := -1
var _yaw: Dictionary = {}   # oyuncu kimliği -> mevcut yön açısı (rad)
var _vis_pos: Dictionary = {}        # çevrimiçi yumuşak görsel konum (Wi-Fi jitter'ında atlama/donma önler)
var _vis_bomb_pos: Dictionary = {}   # bomb_id -> yumuşak bomba konumu
var _leak_nodes: Dictionary = {}     # Vector2i -> MeshInstance3D (Bellek Sızıntısı uyarı/boşluk)
var _ddos_rings: Dictionary = {}     # Vector2i -> MeshInstance3D (DDoS hedef halkası)
var _blackout_mat: ShaderMaterial = null
var _blast_flashes: Array = []       # [{"pos": Vector3, "t": kalan sn}]
var _themed_crate_mats: Dictionary = {}   # "model_key:surface_idx" -> yumuşatılmış paylaşılan StandardMaterial3D
# v3.0 Macera Modu görselleri + yakın takip kamerası + radar
var _adv_cam_target := Vector3.ZERO
var _adv_terminal_nodes: Dictionary = {}   # Vector2i -> Node3D
var _adv_mech_node: Node3D = null
var _adv_mech_aura: Node3D = null
var _adv_rogue_nodes: Dictionary = {}      # int -> Node3D
var _adv_gate_nodes: Dictionary = {}       # Vector2i -> MeshInstance3D
var _adv_overlay_layer: CanvasLayer = null
var _adv_radar_markers: Dictionary = {}    # int -> Label
var _adv_banner_lbl: Label = null
var _adv_banner_timer := 0.0


func _ready() -> void:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		# Mobil WebGL'de 2x MSAA 45-55 fps düşüşüne ve lockstep çift-tick takılmasına yol açar
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if Settings.render_scale <= 0.0 else Settings.render_scale
	if Settings.render_scale <= 0.0:
		var aq := AutoQuality.new()
		aq.name = "AutoQuality"
		add_child(aq)
	var players: Array = []
	var arena_key := MatchSetup.arena
	if OnlineSession.active and is_instance_valid(OnlineSession.client):
		var src := CommandSource.Online.new(OnlineSession.client, OnlineSession.start_msg, 0, OnlineSession.match_channel)
		command_source = src
		OnlineSession.engine = src.engine
		state = src.engine.state
		bots = src.engine.bots
		human_slots = {OnlineSession.client.my_slot: 0}
		arena_key = state.config.arena
		for entry: Dictionary in OnlineSession.start_msg.get("slots", []):
			var is_bot := str(entry.get("kind", "human")) == "bot"
			players.append(MatchSetup.slot(MatchSetup.Kind.BOT if is_bot else MatchSetup.Kind.KEYBOARD1, int(entry.get("level", 1))))
	else:
		var cfg := MatchConfig.new()
		players = MatchSetup.active()
		cfg.player_count = players.size()
		cfg.arena = MatchSetup.arena
		cfg.modifiers = MatchSetup.modifiers.duplicate()
		cfg.seed = randi()
		state = GameState.new(cfg)
		human_slots = MatchSetup.bind_inputs()
		for i in players.size():
			if players[i]["kind"] == MatchSetup.Kind.BOT:
				bots[i] = BotBrain.new(i, players[i]["level"], cfg.seed + i * 7919)
		command_source = CommandSource.Local.new(state, human_slots, bots)
	_arena = Assets.arena(arena_key)
	add_child(_arena)
	if state.is_adventure():
		var fl := _arena.get_node_or_null("Floor") as Node3D
		if fl != null:
			fl.scale = Vector3(float(state.grid_w) / float(GameState.W) * 1.08, 1.0, float(state.grid_h) / float(GameState.H) * 1.08)
		var dec := _arena.get_node_or_null("Decor") as Node3D
		if dec != null:
			dec.visible = false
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
	state.bomb_placed.connect(_on_player_bomb_anim)
	state.powerup_spawned.connect(_on_powerup_spawned)
	state.powerup_collected.connect(_on_powerup_removed)
	state.powerup_destroyed.connect(_on_powerup_removed)
	state.server_dropped.connect(_on_server_dropped)
	state.tile_leak_warn.connect(_on_tile_leak_warn)
	state.tile_leak_open.connect(_on_tile_leak_open)
	state.tile_leak_close.connect(_on_tile_leak_close)
	state.ddos_warn.connect(_on_ddos_warn)
	state.ddos_bomb_dropped.connect(_on_ddos_bomb_dropped)
	state.adv_terminal_spawned.connect(_on_adv_terminal_spawned)
	state.adv_terminal_used.connect(_on_adv_terminal_used)
	state.adv_mech_spawned.connect(_on_adv_mech_spawned)
	state.adv_mech_mounted.connect(_on_adv_mech_mounted)
	state.adv_mech_dismounted.connect(_on_adv_mech_dismounted)
	state.adv_gate_changed.connect(_on_adv_gate_changed)
	state.adv_notice.connect(_on_adv_notice)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(func(_w: int) -> void: _match_over = true)
	if state.config.has_mod("blackout"):
		_setup_blackout_overlay()
	if state.is_adventure():
		_setup_adventure_overlay()
	hud = Hud.new()
	hud.name = "Hud"
	hud.local_ids = human_slots.keys()   # perk bildirimi yalnız bu cihazdaki insan oyuncular için
	add_child(hud)
	hud.setup(state)
	fx = FxDirector.new()
	fx.name = "FxDirector"
	add_child(fx)
	fx.setup(self, state, camera)
	fx.warm_draw()   # çizerek ısındırma (T-32c): örtü altında, geri sayımla eşzamanlı
	Audio.bind_state(state, human_slots.keys())
	PerfProbe.attach(state)
	overlay = MatchOverlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	overlay.setup(self, state, players)
	var touch := TouchControls.new()
	touch.name = "Touch"
	add_child(touch)
	touch.setup(overlay, hud)
	if not command_source.is_online() and MatchSetup.has_touch2():
		# Tablet 2 oyuncu (T-43b): sol yarı P1, sağ yarı P2; çoklu dokunma her kontrole kendi yarısında
		touch.configure_split(TouchControls.Zone.LEFT, 0, true)
		var touch2 := TouchControls.new()
		touch2.name = "Touch2"
		add_child(touch2)
		touch2.configure_split(TouchControls.Zone.RIGHT, 1, false)
	if command_source.is_online():
		online_hud = OnlineHud.new()
		online_hud.name = "OnlineHud"
		add_child(online_hud)
		online_hud.setup(self, state, OnlineSession.client, OnlineSession.start_msg)
	InputRouter.clear_latches()
	if PerfProbe.exp("nobots"):
		bots.clear()
		command_source = CommandSource.Local.new(state, human_slots, bots)
	if PerfProbe.exp("nohud"):
		hud.set_process(false)
	state.start_round()
	if PerfProbe.exp("noanim"):
		for ap: AnimationPlayer in _anim_players.values():
			ap.process_mode = Node.PROCESS_MODE_DISABLED
	if command_source.is_online():
		(command_source as CommandSource.Online).send_initial_inputs()


func _exit_tree() -> void:
	get_viewport().scaling_3d_scale = 1.0
	if command_source != null:
		command_source.cleanup()
	Audio.unbind_state()


func bomb_node(bomb_id: int) -> Node3D:
	return _bomb_nodes.get(bomb_id)


func _physics_process(delta: float) -> void:
	if command_source != null:
		command_source.step(delta)


func _process(delta: float) -> void:
	_time += delta
	var stalled := false
	if command_source is CommandSource.Online:
		var eng: LockstepEngine = (command_source as CommandSource.Online).engine
		stalled = not eng.ran_since_render and eng.last_step_ran == 0
		eng.ran_since_render = false
	var f := 1.0 if stalled else Engine.get_physics_interpolation_fraction()
	var now := Time.get_ticks_msec() / 1000.0
	for p: PlayerState in state.players():
		var n: Node3D = _player_nodes[p.id]
		n.visible = p.alive or now < float(_elim_visible_until.get(p.id, 0.0))
		var moving := p.prev_pos != p.pos
		var pos := p.prev_pos.lerp(p.pos, f)
		var bob := 0.0
		if _anim_players.has(p.id):
			_update_anim(p, moving, now)
		elif moving:
			bob = absf(sin(_time * 14.0)) * 0.08   # klip yok: prosedürel zıplama
		if p.alive:
			var target_world := state.to_world(pos)
			if command_source != null and command_source.is_online():
				var cur_vis: Vector3 = _vis_pos.get(p.id, target_world)
				if cur_vis.distance_to(target_world) > 1.6:
					cur_vis = target_world
				else:
					# Yerel oyuncu: anlık tepki için sıkı yumuşatma (~18 ms); uzak oyuncular: jitter sönümleme (~26 ms)
					var rate := 55.0 if human_slots.has(p.id) else 38.0
					cur_vis = cur_vis.lerp(target_world, 1.0 - exp(-delta * rate))
				_vis_pos[p.id] = cur_vis
				n.position = cur_vis + Vector3(0, bob, 0)
			else:
				n.position = target_world + Vector3(0, bob, 0)
			var target_yaw := atan2(float(p.facing.x), float(p.facing.y))
			_yaw[p.id] = lerp_angle(float(_yaw.get(p.id, 0.0)), target_yaw, minf(1.0, delta * 24.0))
			n.quaternion = Quaternion(Vector3.RIGHT, -_camera_tilt(n.position)) * Quaternion(Vector3.UP, float(_yaw[p.id]))
	for n: Node3D in _powerup_nodes.values():
		n.rotation.y += delta * 2.0
		n.position.y = 0.12 + 0.08 * sin(_time * 4.0)
	for b: BombState in state.bombs():
		var bn: Node3D = _bomb_nodes.get(b.id)
		if bn == null:
			continue
		var b_target := state.to_world(b.pos)
		if command_source != null and command_source.is_online():
			var b_cur: Vector3 = _vis_bomb_pos.get(b.id, b_target)
			b_cur = b_target if b_cur.distance_to(b_target) > 1.8 else b_cur.lerp(b_target, 1.0 - exp(-delta * 45.0))
			_vis_bomb_pos[b.id] = b_cur
			bn.position = b_cur
		else:
			bn.position = b_target
		# Fitil azaldıkça şişip parlar (ASSET_SPEC §5: Body ölçeklenir, emission artar)
		var urgency := 1.0 - clampf(b.fuse_left / maxf(0.01, state.config.fuse_seconds), 0.0, 1.0)
		var body := bn.get_node_or_null("Body") as MeshInstance3D
		if body:
			var panic := b.fuse_left <= FUSE_PANIC_SECONDS
			var freq := 6.0 + 14.0 * urgency + (16.0 if panic else 0.0)
			var amp := 0.08 + 0.12 * urgency + (0.08 if panic else 0.0)
			body.scale = Vector3.ONE * (1.0 + amp * sin(_time * freq))
			var mat := body.material_override as StandardMaterial3D
			if mat == null:
				mat = body.get_active_material(0) as StandardMaterial3D
			if mat and mat.emission_enabled:
				# Az efekt: yanıp sönme yok, sabit artış (ışık hassasiyeti)
				var flicker := 1.0 if Settings.reduced_fx else (0.5 + 0.5 * sin(_time * (20.0 + (20.0 if panic else 0.0))))
				mat.emission_energy_multiplier = 0.2 + (3.5 if panic else 2.5) * urgency * flicker
	_update_modifier_visuals(delta)
	if state.is_adventure():
		_update_adventure_camera_and_visuals(delta)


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
	_anim_players.clear()
	_anim_lock.clear()
	_elim_visible_until.clear()
	_winner_id = -1
	_yaw.clear()
	_vis_pos.clear()
	_vis_bomb_pos.clear()
	for n in _powerup_nodes.values():
		n.queue_free()
	_powerup_nodes.clear()
	for n in _leak_nodes.values():
		n.queue_free()
	_leak_nodes.clear()
	for n in _ddos_rings.values():
		n.queue_free()
	_ddos_rings.clear()
	for n in _adv_terminal_nodes.values():
		n.queue_free()
	_adv_terminal_nodes.clear()
	if is_instance_valid(_adv_mech_node):
		_adv_mech_node.queue_free()
	_adv_mech_node = null
	if is_instance_valid(_adv_mech_aura):
		_adv_mech_aura.queue_free()
	_adv_mech_aura = null
	for n in _adv_rogue_nodes.values():
		n.queue_free()
	_adv_rogue_nodes.clear()
	for n in _adv_gate_nodes.values():
		n.queue_free()
	_adv_gate_nodes.clear()
	_blast_flashes.clear()
	for y in state.grid_h:
		for x in state.grid_w:
			var c := Vector2i(x, y)
			var t := state.tile_at(c)
			var spawn_border := state.is_adventure() and t == GameState.Tile.BORDER
			if BLOCK_MODELS.has(t) or spawn_border:
				var model_key: String = "blk_wall" if spawn_border else BLOCK_MODELS[t]
				if t == GameState.Tile.CRATE and state != null and ARENA_CRATE_MODELS.has(state.config.arena):
					model_key = ARENA_CRATE_MODELS[state.config.arena]
				var n := Assets.model(model_key)
				if model_key == "blk_gift" or model_key == "blk_magma_crate":
					_soften_themed_crate(n, model_key)
				n.position = state.to_world(Vector2(c))
				add_child(n)
				_blocks[c] = n
	for p: PlayerState in state.players():
		var n := Assets.model(PLAYER_MODELS[p.id])
		n.position = state.to_world(p.pos)
		n.scale = Vector3.ONE * CHAR_SCALE
		add_child(n)
		_player_nodes.append(n)
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation("idle") and ap.has_animation("walk"):
			for clip in ["idle", "walk"]:
				ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			_anim_players[p.id] = ap
			ap.play("idle")
	if state.is_adventure():
		for tc: Vector2i in state.adv_terminal_cells():
			_on_adv_terminal_spawned(tc)
		var focus_id := int(human_slots.keys()[0]) if not human_slots.is_empty() else 0
		if focus_id < state.players().size():
			_adv_cam_target = state.to_world(state.players()[focus_id].pos)
			if camera != null:
				camera.global_position = _adv_cam_target + Vector3(0.0, 9.2, 6.0)
				camera.look_at(_adv_cam_target + Vector3(0.0, 0.2, 0.1), Vector3.UP)


## Yılbaşı (blk_gift) ve Magma (blk_magma_crate) kutularındaki cırt kırmızı/turuncu tonları yumuşatır (paylaşılan önbellekli).
func _soften_themed_crate(root: Node, model_key: String) -> void:
	for ch in root.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			var mesh := mi.mesh
			if mesh != null:
				for s in mesh.get_surface_count():
					var cache_key := "%s:%d" % [model_key, s]
					var cached: StandardMaterial3D = _themed_crate_mats.get(cache_key)
					if cached == null:
						var mat := mi.get_active_material(s)
						if mat is StandardMaterial3D:
							var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
							var col := sm.albedo_color
							if model_key == "blk_gift":
								if col.r > 0.35 and col.r > col.g * 1.4 and col.r > col.b * 1.4:
									col.s = minf(col.s, 0.52)
									col.v = minf(col.v, 0.50)
									sm.albedo_color = col
									sm.roughness = maxf(sm.roughness, 0.65)
								elif sm.emission_enabled:
									col.s = minf(col.s, 0.58)
									sm.albedo_color = col
									sm.emission_energy_multiplier = minf(sm.emission_energy_multiplier * 0.45, 0.16)
							elif model_key == "blk_magma_crate":
								if col.r > 0.35 and col.r > col.b * 1.25:
									col.s = minf(col.s, 0.54)
									col.v = minf(col.v, 0.48)
									sm.albedo_color = col
								if sm.emission_enabled:
									var em := sm.emission
									em.s = minf(em.s, 0.58)
									em.v = minf(em.v, 0.52)
									sm.emission = em
									sm.emission_energy_multiplier = minf(sm.emission_energy_multiplier * 0.20, 0.32)
								sm.roughness = maxf(sm.roughness, 0.70)
							_themed_crate_mats[cache_key] = sm
							cached = sm
					if cached != null:
						mi.set_surface_override_material(s, cached)
		_soften_themed_crate(ch, model_key)


func _on_bomb_placed(bomb_id: int, cell: Vector2i, _owner_id: int, _fuse: float) -> void:
	var n := Assets.model("bmb_commit")
	n.position = state.to_world(Vector2(cell))
	add_child(n)
	_bomb_nodes[bomb_id] = n


func _on_explosion_started(bomb_id: int, center: Vector2i, _cells: Array) -> void:
	var n: Node3D = _bomb_nodes.get(bomb_id)
	if n:
		n.queue_free()
		_bomb_nodes.erase(bomb_id)
	if _blackout_mat != null:
		# Elektrik Kesintisi: yalnız yerel fener yakınındaki (<= 5.0 blok) patlamalar ışık açsın
		var near_local := false
		var lantern_ids: Array = human_slots.keys()
		if lantern_ids.is_empty():
			lantern_ids = [0]
		for pid in lantern_ids:
			if int(pid) < state.players().size():
				var lp: PlayerState = state.players()[int(pid)]
				if lp.pos.distance_to(Vector2(center)) <= 5.0:
					near_local = true
					break
		if near_local:
			_blast_flashes.append({"pos": state.to_world(Vector2(center)) + Vector3(0, 0.4, 0), "t": 0.45})


func _on_crate_destroyed(cell: Vector2i) -> void:
	var n: Node3D = _blocks.get(cell)
	if n:
		n.queue_free()
		_blocks.erase(cell)


func _on_powerup_spawned(cell: Vector2i, kind: String) -> void:
	var n := Assets.model("pwr_" + kind)
	n.position = state.to_world(Vector2(cell))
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
	n.position = state.to_world(Vector2(cell))
	add_child(n)
	_blocks[cell] = n


func _on_round_ended(winner_id: int) -> void:
	_winner_id = winner_id
	if command_source != null and command_source.is_online():
		return   # çevrimiçi modda LockstepEngine deterministik tick sayacıyla yeni turu başlatır
	# Maç bitmediyse kısa bir bekleyişten sonra sonraki tur
	await get_tree().create_timer(3.5, false).timeout
	if not _match_over and is_inside_tree():
		state.start_round()


func _on_player_eliminated(id: int, _cell: Vector2i, _by_id: int) -> void:
	# Düğüm hemen gizlenmez: `eliminated` klibi bitene kadar görünür (efekt FxDirector'da)
	var ap: AnimationPlayer = _anim_players.get(id)
	var secs := 0.6
	if ap and ap.has_animation("eliminated"):
		ap.play("eliminated")
		secs = ap.get_animation("eliminated").length
	_elim_visible_until[id] = Time.get_ticks_msec() / 1000.0 + secs


func _on_player_bomb_anim(_bomb_id: int, _cell: Vector2i, owner_id: int, _fuse: float) -> void:
	var ap: AnimationPlayer = _anim_players.get(owner_id)
	if ap and ap.has_animation("place"):
		ap.play("place")
		_anim_lock[owner_id] = Time.get_ticks_msec() / 1000.0 + ap.get_animation("place").length


## Karakterin kameraya doğru yatma açısı (rad): bakış yüksekliği referanstan dikse o kadar öne eğilir
func _camera_tilt(at: Vector3) -> float:
	var to_cam := camera.global_position - (at + Vector3(0, 0.5, 0))
	var elevation := rad_to_deg(atan2(to_cam.y, absf(to_cam.z)))
	return deg_to_rad(clampf(elevation - TILT_REF_DEG, 0.0, TILT_MAX_DEG))


## Hareket/duruş/kutlama kliplerini seçer; tek seferlik klipler (place) bitene kadar bozulmaz.
func _update_anim(p: PlayerState, moving: bool, now: float) -> void:
	var ap: AnimationPlayer = _anim_players[p.id]
	if not p.alive:
		return
	var want := "idle"
	if _winner_id == p.id and ap.has_animation("win"):
		want = "win"
	elif moving:
		want = "walk"
	if now < float(_anim_lock.get(p.id, 0.0)) and want != "win":
		return
	if ap.current_animation != want:
		ap.play(want, 0.1)


# ---------------------------------------------------------------- v2.0 modüler mekanik görselleri

func _setup_blackout_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BlackoutLayer"
	layer.layer = 1   # 3D üstünde, HUD/Touch/Overlay altında
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout_mat = ShaderMaterial.new()
	_blackout_mat.shader = SHADER_BLACKOUT
	rect.material = _blackout_mat
	layer.add_child(rect)
	add_child(layer)


func _make_tile_quad(cell: Vector2i, col: Color, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.94, 0.94)
	mi.mesh = q
	mi.rotation_degrees.x = -90.0
	mi.position = state.to_world(Vector2(cell)) + Vector3(0.0, y, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mi.material_override = mat
	add_child(mi)
	return mi


func _on_tile_leak_warn(cells: Array) -> void:
	for c: Vector2i in cells:
		if _leak_nodes.has(c):
			(_leak_nodes[c] as Node3D).queue_free()
		var mi := _make_tile_quad(c, Color(1.0, 0.12, 0.22, 0.72), 0.025)
		mi.set_meta("phase", "warn")
		_leak_nodes[c] = mi


func _on_tile_leak_open(cells: Array) -> void:
	var pit_col := Color(0.03, 0.03, 0.05, 0.96)
	if state != null and state.config.arena == "arn_core":
		pit_col = Color(0.68, 0.24, 0.09, 0.94)   # Magma Çekirdeği: koyu kor lav çukuru
	elif state != null and state.config.arena == "arn_winter":
		pit_col = Color(0.06, 0.18, 0.34, 0.95)  # Yılbaşı Diyarı: kırılan buz suyu
	for c: Vector2i in cells:
		if _leak_nodes.has(c):
			(_leak_nodes[c] as Node3D).queue_free()
		var mi := _make_tile_quad(c, pit_col, 0.022)
		mi.set_meta("phase", "open")
		_leak_nodes[c] = mi


func _on_tile_leak_close(cells: Array) -> void:
	for c: Vector2i in cells:
		if _leak_nodes.has(c):
			(_leak_nodes[c] as Node3D).queue_free()
			_leak_nodes.erase(c)


func _on_ddos_warn(cells: Array) -> void:
	for c: Vector2i in cells:
		if _ddos_rings.has(c):
			(_ddos_rings[c] as Node3D).queue_free()
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.30
		torus.outer_radius = 0.42
		torus.rings = 16
		torus.ring_segments = 6
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.65, 0.10, 0.90)
		ring.material_override = mat
		ring.position = state.to_world(Vector2(c)) + Vector3(0.0, 0.05, 0.0)
		add_child(ring)
		_ddos_rings[c] = ring


func _on_ddos_bomb_dropped(bomb_id: int, cell: Vector2i) -> void:
	if _ddos_rings.has(cell):
		(_ddos_rings[cell] as Node3D).queue_free()
		_ddos_rings.erase(cell)
	var bn: Node3D = _bomb_nodes.get(bomb_id)
	if bn != null:
		bn.position.y = 5.5
		var tw := create_tween()
		tw.tween_property(bn, "position:y", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _update_modifier_visuals(delta: float) -> void:
	# Bellek Sızıntısı kırmızı yanıp sönme
	for mi: MeshInstance3D in _leak_nodes.values():
		if str(mi.get_meta("phase", "")) == "warn":
			var mat := mi.material_override as StandardMaterial3D
			if mat:
				var pulse := 0.55 if Settings.reduced_fx else (0.28 + 0.58 * absf(sin(_time * 10.0)))
				mat.albedo_color.a = pulse
	# DDoS hedef halkaları daralır
	for ring: MeshInstance3D in _ddos_rings.values():
		var s := 0.72 + 0.28 * absf(sin(_time * 9.0))
		ring.scale = Vector3(s, 1.0, s)
	# Elektrik Kesintisi fener & patlama ışıkları
	if _blackout_mat == null or camera == null:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return
	_blackout_mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)
	var pos_arr := PackedVector2Array()
	var rad_arr := PackedFloat32Array()
	var tint_arr := PackedVector3Array()
	pos_arr.resize(8)
	rad_arr.resize(8)
	tint_arr.resize(8)
	var count := 0
	var light_worlds: Array[Vector3] = []
	# Online/LAN (tek ekran, tek insan): yalnız kendi feneri; Yerel çoklu: tüm canlı insan oyuncular
	var lantern_ids: Array = human_slots.keys()
	if lantern_ids.is_empty():
		lantern_ids = [0]
	for pid in lantern_ids:
		if count >= 8 or int(pid) >= state.players().size():
			continue
		var p: PlayerState = state.players()[int(pid)]
		if not p.alive:
			continue
		var wp := state.to_world(p.pos) + Vector3(0.0, 0.5, 0.0)
		light_worlds.append(wp)
		var sp := camera.unproject_position(wp)
		pos_arr[count] = Vector2(sp.x / vp_size.x, sp.y / vp_size.y)
		rad_arr[count] = 0.34 if state.is_adventure() else 0.255
		tint_arr[count] = Vector3(1.0, 0.92, 0.76)
		count += 1
	# Patlama anlık ışık parlamaları
	for i in range(_blast_flashes.size() - 1, -1, -1):
		var fl: Dictionary = _blast_flashes[i]
		fl["t"] = float(fl["t"]) - delta
		if float(fl["t"]) <= 0.0:
			_blast_flashes.remove_at(i)
			continue
		if count < 8:
			var fwp: Vector3 = fl["pos"] as Vector3
			light_worlds.append(fwp)
			var sp := camera.unproject_position(fwp)
			pos_arr[count] = Vector2(sp.x / vp_size.x, sp.y / vp_size.y)
			rad_arr[count] = 0.24 * clampf(float(fl["t"]) / 0.45, 0.2, 1.0)
			tint_arr[count] = Vector3(1.0, 0.58, 0.20)
			count += 1
	_blackout_mat.set_shader_parameter("light_count", count)
	_blackout_mat.set_shader_parameter("light_pos", pos_arr)
	_blackout_mat.set_shader_parameter("light_rad", rad_arr)
	_blackout_mat.set_shader_parameter("light_tint", tint_arr)
	# Tam karanlıktaki rakipleri hiç çizme (parlak ekranlarda bile görünmesin);
	# 3.85 birim eşiği fenerin tam opak kenarının dışında kaldığı için ışığa girerken yumuşak belirir.
	for p: PlayerState in state.players():
		if p.id >= _player_nodes.size():
			continue
		var pn: Node3D = _player_nodes[p.id]
		if not pn.visible or lantern_ids.has(p.id):
			continue
		var ppos: Vector3 = pn.position
		var lit := false
		for lw in light_worlds:
			var dx: float = ppos.x - lw.x
			var dz: float = ppos.z - lw.z
			if dx * dx + dz * dz <= 3.85 * 3.85:
				lit = true
				break
		if not lit:
			pn.visible = false


# ---------------------------------------------------------------- v3.0 Macera Modu Kamera & Olaylar

func _setup_adventure_overlay() -> void:
	_adv_overlay_layer = CanvasLayer.new()
	_adv_overlay_layer.name = "AdventureOverlay"
	_adv_overlay_layer.layer = 12   # Blackout (5) üstünde, HUD/Pause altında (radar karanlığı deler!)
	add_child(_adv_overlay_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_adv_overlay_layer.add_child(root)

	_adv_banner_lbl = Label.new()
	_adv_banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_adv_banner_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_adv_banner_lbl.offset_top = 86
	_adv_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_adv_banner_lbl.add_theme_font_size_override("font_size", 20)
	_adv_banner_lbl.add_theme_color_override("font_color", Color("#FFD54F"))
	_adv_banner_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	_adv_banner_lbl.add_theme_constant_override("outline_size", 5)
	_adv_banner_lbl.visible = false
	root.add_child(_adv_banner_lbl)

	for i in 4:
		var m := Label.new()
		m.text = "[!]"
		m.add_theme_font_size_override("font_size", 18)
		m.add_theme_color_override("font_color", Color("#FF5252"))
		m.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		m.add_theme_constant_override("outline_size", 4)
		m.visible = false
		root.add_child(m)
		_adv_radar_markers[i] = m


func _on_adv_notice(text: String, _player_id: int) -> void:
	if is_instance_valid(_adv_banner_lbl):
		_adv_banner_lbl.text = text
		_adv_banner_lbl.visible = true
		_adv_banner_timer = 3.6


func _on_adv_terminal_spawned(cell: Vector2i) -> void:
	if _adv_terminal_nodes.has(cell):
		return
	var root := Node3D.new()
	root.position = state.to_world(Vector2(cell))
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.46, 0.72, 0.36)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#00E5FF")
	mat.emission_enabled = true
	mat.emission = Color("#00E5FF")
	mat.emission_energy_multiplier = 1.6
	bm.material = mat
	box.mesh = bm
	box.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(box)
	add_child(root)
	_adv_terminal_nodes[cell] = root


func _on_adv_terminal_used(cell: Vector2i, _player_id: int, _reward: String) -> void:
	var n: Node3D = _adv_terminal_nodes.get(cell)
	if is_instance_valid(n):
		n.queue_free()
	_adv_terminal_nodes.erase(cell)


func _on_adv_mech_spawned(cell: Vector2i) -> void:
	if is_instance_valid(_adv_mech_node):
		_adv_mech_node.queue_free()
	var root := Node3D.new()
	root.position = state.to_world(Vector2(cell))
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.52
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#FFB300")
	mat.emission_enabled = true
	mat.emission = Color("#FF8F00")
	mat.emission_energy_multiplier = 2.0
	tm.material = mat
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.48, 0.0)
	root.add_child(ring)
	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.44, 0.54, 0.44)
	cm.material = mat
	core.mesh = cm
	core.position = Vector3(0.0, 0.48, 0.0)
	root.add_child(core)
	add_child(root)
	_adv_mech_node = root


func _on_adv_mech_mounted(player_id: int) -> void:
	if is_instance_valid(_adv_mech_node):
		_adv_mech_node.queue_free()
	_adv_mech_node = null
	if is_instance_valid(_adv_mech_aura):
		_adv_mech_aura.queue_free()
	if player_id < _player_nodes.size():
		var pn: Node3D = _player_nodes[player_id]
		pn.scale = Vector3.ONE * (CHAR_SCALE * 1.24)
		var aura := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.56
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#FFD54F")
		mat.emission_enabled = true
		mat.emission = Color("#FFA000")
		mat.emission_energy_multiplier = 2.2
		tm.material = mat
		aura.mesh = tm
		aura.position = Vector3(0.0, 0.35, 0.0)
		pn.add_child(aura)
		_adv_mech_aura = aura


func _on_adv_mech_dismounted(player_id: int) -> void:
	if is_instance_valid(_adv_mech_aura):
		_adv_mech_aura.queue_free()
	_adv_mech_aura = null
	if player_id >= 0 and player_id < _player_nodes.size():
		(_player_nodes[player_id] as Node3D).scale = Vector3.ONE * CHAR_SCALE


func _on_adv_gate_changed(cells: Array, state_kind: String) -> void:
	for c: Vector2i in cells:
		var old: Node3D = _adv_gate_nodes.get(c)
		if is_instance_valid(old):
			old.queue_free()
		_adv_gate_nodes.erase(c)
		if state_kind == "open":
			continue
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		if state_kind == "warn":
			bm.size = Vector3(0.88, 0.10, 0.88)
			mat.albedo_color = Color(1.0, 0.72, 0.10, 0.65)
			mat.emission = Color(1.0, 0.65, 0.05)
			mat.emission_energy_multiplier = 1.6
			mi.position = state.to_world(Vector2(c)) + Vector3(0.0, 0.06, 0.0)
		else:
			bm.size = Vector3(0.92, 0.96, 0.92)
			mat.albedo_color = Color(0.15, 0.85, 1.0, 0.72)
			mat.emission = Color(0.10, 0.80, 1.0)
			mat.emission_energy_multiplier = 2.0
			mi.position = state.to_world(Vector2(c)) + Vector3(0.0, 0.48, 0.0)
		bm.material = mat
		mi.mesh = bm
		add_child(mi)
		_adv_gate_nodes[c] = mi


func _update_adventure_camera_and_visuals(delta: float) -> void:
	# 1) Yakın Takip Kamerası (oyuncunun etrafında ~5-6 blokluk gerilimli görüş)
	var focus_ids: Array = human_slots.keys()
	if focus_ids.is_empty():
		focus_ids = [0]
	var sum := Vector3.ZERO
	var n_alive := 0
	for pid in focus_ids:
		var idx := int(pid)
		if idx < state.players().size() and state.players()[idx].alive:
			var wp := (_player_nodes[idx] as Node3D).position if idx < _player_nodes.size() else state.to_world(state.players()[idx].pos)
			sum += wp
			n_alive += 1
	if n_alive > 0 and camera != null:
		var desired := sum / float(n_alive)
		_adv_cam_target = _adv_cam_target.lerp(desired, 1.0 - exp(-delta * 8.5))
		var cam_pos := _adv_cam_target + Vector3(0.0, 9.2, 6.0)
		camera.global_position = cam_pos
		camera.look_at(_adv_cam_target + Vector3(0.0, 0.2, 0.1), Vector3.UP)

	# 2) Banner süresi
	if _adv_banner_timer > 0.0:
		_adv_banner_timer -= delta
		if _adv_banner_timer <= 0.0 and is_instance_valid(_adv_banner_lbl):
			_adv_banner_lbl.visible = false

	# 3) Terminal & Mech dönme/nabız animasyonu
	for tn: Node3D in _adv_terminal_nodes.values():
		if is_instance_valid(tn):
			tn.rotation.y += delta * 1.8
	if is_instance_valid(_adv_mech_node):
		_adv_mech_node.rotation.y += delta * 2.4
		_adv_mech_node.position.y = 0.08 * sin(_time * 4.0)
	if is_instance_valid(_adv_mech_aura):
		_adv_mech_aura.rotation.y -= delta * 3.0

	# 4) Gezgin Rogue Bug görsellerini senkronla
	var alive_rogues := {}
	for rb: Dictionary in state.adv_rogues():
		var rid := int(rb["id"])
		alive_rogues[rid] = true
		var rn: Node3D = _adv_rogue_nodes.get(rid)
		if not is_instance_valid(rn):
			rn = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.34
			sm.height = 0.68
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = Color("#E040FB")
			rmat.emission_enabled = true
			rmat.emission = Color("#FF1744")
			rmat.emission_energy_multiplier = 1.8
			sm.material = rmat
			(rn as MeshInstance3D).mesh = sm
			add_child(rn)
			_adv_rogue_nodes[rid] = rn
		var rwp := state.to_world(rb["pos"] as Vector2) + Vector3(0.0, 0.36 + 0.06 * sin(_time * 10.0), 0.0)
		rn.position = rwp
		if _blackout_mat != null:
			var rlit := false
			for pid in focus_ids:
				var idx := int(pid)
				if idx < state.players().size() and state.players()[idx].alive:
					if (rb["pos"] as Vector2).distance_to(state.players()[idx].pos) <= 3.85:
						rlit = true
						break
			rn.visible = rlit
	for rid in _adv_rogue_nodes.keys():
		if not alive_rogues.has(rid):
			if is_instance_valid(_adv_rogue_nodes[rid]):
				_adv_rogue_nodes[rid].queue_free()
			_adv_rogue_nodes.erase(rid)

	# 5) Radar İşaretçileri (karanlıktaki oyuncuların isim etiketleri gizli kalır)
	var has_radar := false
	for pid in focus_ids:
		if state.player_has_radar(int(pid)):
			has_radar = true
			break
	var vp := get_viewport().get_visible_rect().size
	for pid_i in _adv_radar_markers.keys():
		var ml: Label = _adv_radar_markers[pid_i]
		if not is_instance_valid(ml):
			continue
		if not has_radar or focus_ids.has(pid_i) or pid_i >= state.players().size() or not state.players()[pid_i].alive or camera == null:
			ml.visible = false
			continue
		if not is_player_visible_in_view(pid_i):
			ml.visible = false
			continue
		var ep: PlayerState = state.players()[pid_i]
		var ewp := state.to_world(ep.pos) + Vector3(0.0, 0.7, 0.0)
		var sp := camera.unproject_position(ewp)
		var clamped := Vector2(clampf(sp.x, 36.0, vp.x - 64.0), clampf(sp.y, 64.0, vp.y - 48.0))
		ml.position = clamped - Vector2(18.0, 14.0)
		ml.text = "P%d [!]" % (pid_i + 1)
		ml.visible = true


func is_player_visible_in_view(pid: int) -> bool:
	if _blackout_mat == null:
		return true
	if pid < 0 or pid >= _player_nodes.size():
		return false
	return (_player_nodes[pid] as Node3D).visible
