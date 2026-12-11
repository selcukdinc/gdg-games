## Kilit adımlı (lockstep) maç sürücüsü. Sözleşme: docs/NETWORK.md §5.
## Saf RefCounted — Node bağımlılığı yok; kare tamponu, input_delay, tick-tick sim ve FNV-1a özet.
class_name LockstepEngine
extends RefCounted

const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619
## v1.2.1: 6 kare (tpf 3'te 300 ms) sürekli bir gecikme olarak kalıyordu; 2'nin üstü eritilir, çok birikince daha hızlı.
const MAX_BUFFER_BEFORE_CATCHUP := 2

var state: GameState
var match_seed: int = 0
var ticks_per_frame: int = NetProtocol.TICKS_PER_FRAME
var input_delay: int = NetProtocol.DEFAULT_INPUT_DELAY
var local_slot: int = 0
var current_frame: int = 0
var tick_in_frame: int = 0

var slots_info: Array = []          # start mesajındaki slots dizisi
var human_slots: Dictionary = {}    # slot -> true
var bots: Dictionary = {}           # slot -> BotBrain

var _frame_buffer: Dictionary = {}  # frame: int -> Array (slot -> [[mx,my,b,a]x3] | null)
var _active_frame: Variant = null   # şu an 3 tick'i koşulan kare (Array veya null)
var _pending_left: Dictionary = {}  # from_f: int -> Array[int] (bot'a devredilecek slotlar)

var _local_tick_buf: Array = []     # yerel oyuncunun biriken tick komutları
var _next_send_frame: int = 0
var _latest_server_frame: int = -1   # alınan en büyük kesinleşmiş kare numarası
var _pending_hash: String = ""
var _pending_hash_frame: int = -1
var _last_hash: String = ""
var _last_hash_frame: int = -1

var stall_ticks: int = 0
var dropped_late_frames: int = 0
var total_ticks_run: int = 0
var last_step_ran: int = 0
## Son render karesinden bu yana en az 1 tick çalıştı mı? (45-55 fps mobilde çift fizik tick'i sahte donma yapmasın)
var ran_since_render: bool = false
## Hedef jitter tamponu (kare): tpf=1 P2P misafirde 1 kare (16.7 ms) yastık, ani titremelerde stall'ı önler.
var jitter_buffer_frames: int = 0
var _jitter_priming: bool = false
var _jitter_wait_ticks: int = 0
var _catchup_tick_mod: int = 0
var _round_over_ticks: int = 0
const ROUND_OVER_WAIT_TICKS := 210   # 3.5 sn @ 60 Hz — tüm istemcilerde aynı tick'te yeni tur


func setup_from_start(start_msg: Dictionary, p_local_slot: int) -> void:
	match_seed = int(start_msg.get("seed", 0))
	ticks_per_frame = maxi(1, int(start_msg.get("ticks_per_frame", NetProtocol.TICKS_PER_FRAME)))
	input_delay = maxi(0, int(start_msg.get("input_delay", NetProtocol.DEFAULT_INPUT_DELAY)))
	current_frame = int(start_msg.get("start_frame", 0))
	local_slot = p_local_slot
	tick_in_frame = 0
	_active_frame = null
	_frame_buffer.clear()
	_pending_left.clear()
	_local_tick_buf.clear()
	_pending_hash = ""
	_pending_hash_frame = -1
	_latest_server_frame = -1
	_last_hash = ""
	_last_hash_frame = -1
	stall_ticks = 0
	dropped_late_frames = 0
	total_ticks_run = 0
	last_step_ran = 0
	_jitter_priming = jitter_buffer_frames > 0
	_jitter_wait_ticks = 0
	_catchup_tick_mod = 0
	_next_send_frame = current_frame + input_delay

	slots_info = start_msg.get("slots", [])
	human_slots.clear()
	bots.clear()

	var cfg := MatchConfig.new()
	cfg.player_count = clampi(slots_info.size(), 2, 4)
	cfg.seed = match_seed
	cfg.arena = NetProtocol.net_arena_to_local(str(start_msg.get("arena", "hackathon")))
	var raw_mods: Variant = start_msg.get("modifiers", {})
	if raw_mods is Dictionary:
		for k: String in (raw_mods as Dictionary).keys():
			if k == "layout":
				cfg.modifiers[k] = str((raw_mods as Dictionary)[k])
			else:
				cfg.modifiers[k] = bool((raw_mods as Dictionary)[k])
	state = GameState.new(cfg)

	for entry: Dictionary in slots_info:
		var sl := int(entry.get("slot", 0))
		var kind := str(entry.get("kind", "human"))
		if kind == "bot":
			var lvl := int(entry.get("level", BotBrain.Level.MEDIUM))
			bots[sl] = BotBrain.new(sl, lvl, match_seed + sl * 7919)
		else:
			human_slots[sl] = true


func set_jitter_buffer(frames: int) -> void:
	jitter_buffer_frames = maxi(0, frames)
	_jitter_priming = jitter_buffer_frames > 0 and total_ticks_run == 0
	_jitter_wait_ticks = 0


func start_round() -> void:
	if state:
		state.start_round()


## Maç başında input_delay kadar boş giriş paketi üretir (ilk karelerin beklemeden kesinleşmesi için).
func initial_input_packets() -> Array:
	var out: Array = []
	var empty_cmds := NetProtocol.encode_frame_commands([], ticks_per_frame)
	for f in range(current_frame, current_frame + input_delay):
		out.append({"f": f, "c": empty_cmds, "h": ""})
	return out


## Sunucudan gelen `fr` karesini tampona koyar. Geç kalmış (zaten simüle edilmiş) kareyi atar.
func push_frame(frame: int, commands_by_slot: Array) -> bool:
	if frame < current_frame:
		dropped_late_frames += 1
		return false
	if frame == current_frame and _active_frame != null:
		dropped_late_frames += 1
		return false
	if _frame_buffer.has(frame):
		return false
	_latest_server_frame = maxi(_latest_server_frame, frame)
	_frame_buffer[frame] = commands_by_slot
	return true


## Oyuncu ayrıldı: from_f karesinden itibaren o slot bot (level 1) olarak devam eder.
func schedule_player_left(slot: int, from_frame: int) -> void:
	var target := maxi(from_frame, current_frame)
	if not _pending_left.has(target):
		_pending_left[target] = []
	var arr: Array = _pending_left[target]
	if not arr.has(slot):
		arr.append(slot)


func buffered_frame_count() -> int:
	return _frame_buffer.size()


func is_stalled() -> bool:
	return _active_frame == null and not _frame_buffer.has(current_frame)


## Yerel oyuncunun tek tick'lik komutunu kaydeder. ticks_per_frame dolunca gönderilecek `in` sözlüğü döner, yoksa {}.
func record_local_tick(cmd: PlayerCommand) -> Dictionary:
	_local_tick_buf.append(cmd if cmd != null else PlayerCommand.new())
	if _local_tick_buf.size() < ticks_per_frame:
		return {}
	var encoded := NetProtocol.encode_frame_commands(_local_tick_buf, ticks_per_frame)
	_local_tick_buf.clear()
	# Sunucu kesinleşmiş kareye gelen girdiyi geç sayıp atar. Hedef kareyi son alınan kare + input_delay'e
	# kilitle: geride kalırsa geç girdi düşüşünü, ileri kaçarsa (saat kayması) artan girdi gecikmesini önler.
	var target := _next_send_frame
	if _latest_server_frame >= 0:
		var desired := _latest_server_frame + input_delay
		var lag_tol := 0 if ticks_per_frame <= 2 else 1
		if target < desired - lag_tol:
			target = desired
		elif target > desired + 1:
			target = desired + 1
	var packet := {
		"f": target,
		"c": encoded,
		"h": "",
	}
	_next_send_frame = target + 1
	return packet


## Ev sahibi geç girdi bildirdiğinde hedef kareyi beklemeden ileri hizalar.
func bump_server_frame(server_frame: int) -> void:
	if server_frame > _latest_server_frame:
		_latest_server_frame = server_frame
	var desired := _latest_server_frame + input_delay
	if _next_send_frame < desired:
		_next_send_frame = desired


## Senkron özeti hesaplandığı sim karesiyle etiketlenmiş ayrı bir paket olarak gider (yoksa {}).
## Sunucu özetleri `f`'ye göre karşılaştırır; özet girdi hedef karesine iliştirilirse istemciler arası sim/gönderim
## farkı (takılma, yükleme) farklı karelerin özetlerini karşılaştırıp yanlış `desync` üretir. Bu paket zaten
## kesinleşmiş bir kareyi hedeflediğinden komutları geç sayılıp atılır; yalnız özet karşılaştırılır.
func take_hash_packet() -> Dictionary:
	if _pending_hash.is_empty():
		return {}
	var packet := {
		"f": _pending_hash_frame,
		"c": NetProtocol.encode_frame_commands([], ticks_per_frame),
		"h": _pending_hash,
	}
	_pending_hash = ""
	_pending_hash_frame = -1
	return packet


## 60 Hz'de bir çağrılır: bir sonraki kesinleşmiş kare hazırsa 1 sim tick'i (GameState.step(TICK, cmds)) koşar.
## Tampon çok birikirse (MAX_BUFFER_BEFORE_CATCHUP üstü) 1 ekstra yakalama tick'i koşabilir.
## Gerçekleşen tick sayısını (0..3) döndürür.
func step_tick() -> int:
	if _jitter_priming and jitter_buffer_frames > 0 and _active_frame == null:
		if _frame_buffer.size() >= jitter_buffer_frames + 1:
			_jitter_priming = false
			_jitter_wait_ticks = 0
		elif _frame_buffer.has(current_frame):
			_jitter_wait_ticks += 1
			if _jitter_wait_ticks <= jitter_buffer_frames + 1:
				last_step_ran = 0
				return 0
			_jitter_priming = false
			_jitter_wait_ticks = 0
		else:
			stall_ticks += 1
			last_step_ran = 0
			return 0
	var ran := _run_one_tick()
	# Mid-match tekil gecikmelerde yeniden sert priming (yapay 3-tick donma) yapılmaz;
	# yalnızca başlangıçta veya catchup sonrası prime edilir.
	var extra_slack := 3 if ticks_per_frame <= 1 else (1 if jitter_buffer_frames == 0 else ceili(2.0 / maxf(1.0, float(ticks_per_frame))))
	var min_limit := 1 if (jitter_buffer_frames == 0 and ticks_per_frame >= 2) else MAX_BUFFER_BEFORE_CATCHUP
	var limit := maxi(min_limit, jitter_buffer_frames + extra_slack)
	if ran > 0 and _frame_buffer.size() > limit:
		if _frame_buffer.size() > limit * 3:
			ran += _run_one_tick()
			ran += _run_one_tick()
		elif _frame_buffer.size() > limit * 2:
			ran += _run_one_tick()
		else:
			_catchup_tick_mod += 1
			var pace := 4 if ticks_per_frame <= 1 else (1 if jitter_buffer_frames == 0 else 2)
			if _catchup_tick_mod >= pace:
				_catchup_tick_mod = 0
				ran += _run_one_tick()
	else:
		_catchup_tick_mod = 0
	last_step_ran = ran
	if ran > 0:
		ran_since_render = true
	return ran


## Tek bir kesinleşmiş kareyi (tüm 3 tick'ini) senkron olarak uygular (testler ve determinizm kontrolü için).
func apply_frame_sync(frame: int, commands_by_slot: Array) -> bool:
	if not push_frame(frame, commands_by_slot):
		return false
	for _i in ticks_per_frame:
		if _run_one_tick() == 0:
			return false
	return true


## Maç içi yeniden bağlanmada sunucudan gelen catchup{from_f, frames, events?} karelerini besler ve hızla yakalar.
## Her eleman `{"f": int, "c": Array}` veya doğrudan `c: Array` (from_f + i) olabilir.
## `events`: `[{"t": "left", "slot": int, "from_f": int}]` — ilgili from_f karesinde bot devri olarak uygulanır.
func apply_catchup(from_frame: int, frames: Array, events: Array = []) -> int:
	for ev_raw: Variant in events:
		if ev_raw is Dictionary:
			var ev: Dictionary = ev_raw
			if str(ev.get("t", "")) == "left":
				schedule_player_left(int(ev.get("slot", -1)), int(ev.get("from_f", from_frame)))
	for i in frames.size():
		var item: Variant = frames[i]
		if item is Dictionary:
			var d: Dictionary = item
			push_frame(int(d.get("f", from_frame + i)), d.get("c", []))
		elif item is Array:
			push_frame(from_frame + i, item as Array)
	var applied := 0
	while _frame_buffer.has(current_frame) or _active_frame != null:
		var before := current_frame
		if _run_one_tick() == 0:
			break
		if current_frame > before:
			applied += 1
	_local_tick_buf.clear()
	_next_send_frame = maxi(_next_send_frame, current_frame + input_delay)
	return applied


func _run_one_tick() -> int:
	if state == null:
		return 0
	if _active_frame == null:
		if not _frame_buffer.has(current_frame):
			stall_ticks += 1
			return 0
		_active_frame = _frame_buffer[current_frame]
		_frame_buffer.erase(current_frame)
		tick_in_frame = 0
		_apply_pending_left(current_frame)

	var frame_slots: Array = _active_frame
	var cmds: Array = []
	var count := state.players().size()
	for slot in count:
		if bots.has(slot):
			cmds.append((bots[slot] as BotBrain).command(state))
		else:
			var slot_raw: Variant = frame_slots[slot] if slot < frame_slots.size() else null
			var tick_cmd := PlayerCommand.new()
			if slot_raw is Array and tick_in_frame < (slot_raw as Array).size():
				tick_cmd = NetProtocol.decode_command((slot_raw as Array)[tick_in_frame])
			cmds.append(tick_cmd)

	state.step(GameState.TICK, cmds)
	if state.phase() == GameState.Phase.ROUND_OVER:
		_round_over_ticks += 1
		if _round_over_ticks >= ROUND_OVER_WAIT_TICKS:
			_round_over_ticks = 0
			state.start_round()
	else:
		_round_over_ticks = 0
	total_ticks_run += 1
	tick_in_frame += 1

	if tick_in_frame >= ticks_per_frame:
		current_frame += 1
		_active_frame = null
		tick_in_frame = 0
		# tpf=1'de 180 kare (3 sn), tpf=3'te 60 kare (3 sn): mobilde gereksiz 1 Hz tam grid hash'ini önler
		var hash_interval := maxi(1, int(NetProtocol.HASH_INTERVAL_FRAMES * 3 / maxi(1, ticks_per_frame)))
		if current_frame > 0 and current_frame % hash_interval == 0:
			_last_hash = compute_state_hash(state)
			_last_hash_frame = current_frame
			_pending_hash = _last_hash
			_pending_hash_frame = current_frame
	return 1


func _apply_pending_left(frame: int) -> void:
	if not _pending_left.has(frame):
		return
	var leavers: Array = _pending_left[frame]
	_pending_left.erase(frame)
	for slot in leavers:
		var sl := int(slot)
		human_slots.erase(sl)
		if not bots.has(sl):
			bots[sl] = BotBrain.new(sl, BotBrain.Level.MEDIUM, match_seed + sl * 7919)


func last_hash() -> String:
	return _last_hash


func last_hash_frame() -> int:
	return _last_hash_frame


# ---------------------------------------------------------------- FNV-1a 32-bit özet

static func _fnv_int(h: int, v: int) -> int:
	var x := v & 0xFFFFFFFF
	for shift in [0, 8, 16, 24]:
		h = ((h ^ ((x >> shift) & 0xFF)) * FNV_PRIME) & 0xFFFFFFFF
	return h


static func _fnv_str(h: int, s: String) -> int:
	var bytes := s.to_utf8_buffer()
	for b in bytes:
		h = ((h ^ int(b)) * FNV_PRIME) & 0xFFFFFFFF
	return h


static func compute_state_hash(gs: GameState) -> String:
	var h := FNV_OFFSET
	h = _fnv_int(h, gs.round_index())
	h = _fnv_int(h, gs.phase())
	h = _fnv_int(h, roundi(gs.time_left() * 1000.0))
	h = _fnv_int(h, 1 if gs.is_sudden_death() else 0)

	for y in gs.grid_h:
		for x in gs.grid_w:
			var cell := Vector2i(x, y)
			h = _fnv_int(h, gs.tile_at(cell))
			var pwr := gs.powerup_at(cell)
			if pwr != "":
				h = _fnv_int(h, x * 31 + y)
				h = _fnv_str(h, pwr)

	for p: PlayerState in gs.players():
		h = _fnv_int(h, p.id)
		h = _fnv_int(h, 1 if p.alive else 0)
		h = _fnv_int(h, p.wins)
		h = _fnv_int(h, roundi(p.pos.x * 1000.0))
		h = _fnv_int(h, roundi(p.pos.y * 1000.0))
		h = _fnv_int(h, p.facing.x)
		h = _fnv_int(h, p.facing.y)
		h = _fnv_int(h, p.bombs_active)
		h = _fnv_int(h, int(p.stats.get("range", 1)))
		h = _fnv_int(h, int(p.stats.get("max_bombs", 1)))
		h = _fnv_int(h, roundi(float(p.stats.get("speed", 4.0)) * 100.0))

	var bomb_list := gs.bombs().duplicate()
	bomb_list.sort_custom(func(a: BombState, b: BombState) -> bool: return a.id < b.id)
	for b: BombState in bomb_list:
		h = _fnv_int(h, b.id)
		h = _fnv_int(h, b.owner)
		h = _fnv_int(h, b.cell.x)
		h = _fnv_int(h, b.cell.y)
		h = _fnv_int(h, roundi(b.pos.x * 1000.0))
		h = _fnv_int(h, roundi(b.pos.y * 1000.0))
		h = _fnv_int(h, roundi(b.fuse_left * 1000.0))
		h = _fnv_int(h, b.range)
		h = _fnv_int(h, b.moving_dir.x)
		h = _fnv_int(h, b.moving_dir.y)
		h = _fnv_int(h, 1 if b.remote else 0)

	return "%08x" % h
