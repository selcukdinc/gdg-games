## ArenaView için komut kaynağı soyutlaması (yerel veya çevrimiçi kilit adımlı).
## Yerel modda mevcut davranış birebir korunur; çevrimiçi modda LockstepEngine + NetClient sürer.
class_name CommandSource
extends RefCounted


func is_online() -> bool:
	return false


func step(_delta: float) -> void:
	pass


func cleanup() -> void:
	pass


class Local extends CommandSource:
	var state: GameState
	var human_slots: Dictionary
	var bots: Dictionary

	func _init(p_state: GameState, p_human_slots: Dictionary, p_bots: Dictionary) -> void:
		state = p_state
		human_slots = p_human_slots
		bots = p_bots

	func step(delta: float) -> void:
		var commands: Array = []
		for p: PlayerState in state.players():
			if human_slots.has(p.id):
				commands.append(InputRouter.poll(human_slots[p.id]))
			elif bots.has(p.id):
				commands.append((bots[p.id] as BotBrain).command(state))
			else:
				commands.append(null)
		state.step(delta, commands)


class Online extends CommandSource:
	var engine: LockstepEngine
	var client: NetClient
	## Maç trafiği: relay (DO) ya da P2P (ev sahibi / misafir). Verilmezse NetClient üzerinden relay.
	var channel: MatchChannel
	## Yerel oyuncunun maç içindeki slotu (ev sahibi 0, misafir 1..3)
	var local_player_slot: int = 0
	## Yerel klavye/gamepad/dokunmatik girdisinin okunduğu InputRouter slotu
	var local_input_slot: int = 0
	## v1.2: tur başlamadan gelen yetişme (maça dönüş). Hemen uygulanırsa sim ilerler, ardından sahnenin
	## start_round()'u durumu sıfırlar → senkron bozulur. Tur başlayınca (ilk step) uygulanır.
	var _pending_catchups: Array = []

	func _init(p_client: NetClient, start_msg: Dictionary, p_input_slot := 0, p_channel: MatchChannel = null) -> void:
		client = p_client
		local_player_slot = client.my_slot
		local_input_slot = clampi(p_input_slot, 0, 3)
		InputRouter.setup_online_local(local_input_slot)
		engine = LockstepEngine.new()
		engine.setup_from_start(start_msg, local_player_slot)
		channel = p_channel if p_channel != null else MatchChannel.Relay.new(client)
		channel.frame_received.connect(_on_frame)
		channel.catchup_received.connect(_on_catchup)
		channel.player_left.connect(_on_player_left)
		# Sahne yüklenirken kuyrukta bekleyenler (T-70) hemen motora
		channel.poll()

	func is_online() -> bool:
		return true

	func send_initial_inputs() -> void:
		if channel == null or channel.kind() == "host":
			return   # ev sahibi kareyi kendisi kesinleştirir; boş ön paketler kareleri boşuna ilerletirdi
		for pkt: Dictionary in engine.initial_input_packets():
			channel.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))

	func step(_delta: float) -> void:
		if channel == null:
			return
		_apply_pending_catchups()
		channel.poll()
		var cmd := InputRouter.poll(local_input_slot)
		var pkt := engine.record_local_tick(cmd)
		if not pkt.is_empty():
			channel.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))
		engine.step_tick()
		var hpkt := engine.take_hash_packet()
		if not hpkt.is_empty():
			channel.send_input(int(hpkt["f"]), hpkt["c"], str(hpkt["h"]))

	func _on_frame(frame: int, commands: Array) -> void:
		engine.push_frame(frame, commands)

	func _on_catchup(from_frame: int, frames: Array, events: Array) -> void:
		if engine.state == null or engine.state.round_index() <= 0 or not _pending_catchups.is_empty():
			_pending_catchups.append([from_frame, frames, events])
			return
		engine.apply_catchup(from_frame, frames, events)

	func _apply_pending_catchups() -> void:
		if _pending_catchups.is_empty() or engine.state == null or engine.state.round_index() <= 0:
			return
		var q := _pending_catchups
		_pending_catchups = []
		for cu: Array in q:
			engine.apply_catchup(int(cu[0]), cu[1], cu[2])

	func _on_player_left(slot: int, from_frame: int) -> void:
		engine.schedule_player_left(slot, from_frame)

	func cleanup() -> void:
		InputRouter.reset_default_assignments()
		if channel != null:
			if channel.frame_received.is_connected(_on_frame):
				channel.frame_received.disconnect(_on_frame)
			if channel.catchup_received.is_connected(_on_catchup):
				channel.catchup_received.disconnect(_on_catchup)
			if channel.player_left.is_connected(_on_player_left):
				channel.player_left.disconnect(_on_player_left)
			channel.close()
