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
	## Yerel oyuncunun maç içindeki slotu (ev sahibi 0, misafir 1..3)
	var local_player_slot: int = 0
	## Yerel klavye/gamepad/dokunmatik girdisinin okunduğu InputRouter slotu
	var local_input_slot: int = 0

	func _init(p_client: NetClient, start_msg: Dictionary, p_input_slot := 0) -> void:
		client = p_client
		local_player_slot = client.my_slot
		local_input_slot = clampi(p_input_slot, 0, 3)
		InputRouter.setup_online_local(local_input_slot)
		engine = LockstepEngine.new()
		engine.setup_from_start(start_msg, local_player_slot)
		client.frame_received.connect(_on_frame)
		client.catchup_received.connect(_on_catchup)
		client.player_left.connect(_on_player_left)
		_drain_backlog()

	func is_online() -> bool:
		return true

	## Sahne yüklenirken (dinleyici yokken) gelen kareleri motora aktarır; aksi halde kare 0 kaybolur ve sim durur.
	func _drain_backlog() -> void:
		for msg: Dictionary in client.take_match_backlog():
			match str(msg.get("t", "")):
				"fr":
					_on_frame(int(msg.get("f", 0)), msg.get("c", []))
				"left":
					_on_player_left(int(msg.get("slot", -1)), int(msg.get("from_f", 0)))
				"catchup":
					_on_catchup(int(msg.get("from_f", 0)), msg.get("frames", []), msg.get("events", []))

	func send_initial_inputs() -> void:
		if not is_instance_valid(client):
			return
		for pkt: Dictionary in engine.initial_input_packets():
			client.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))

	func step(_delta: float) -> void:
		if not is_instance_valid(client):
			return
		var cmd := InputRouter.poll(local_input_slot)
		var pkt := engine.record_local_tick(cmd)
		if not pkt.is_empty():
			client.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))
		engine.step_tick()
		var hpkt := engine.take_hash_packet()
		if not hpkt.is_empty():
			client.send_input(int(hpkt["f"]), hpkt["c"], str(hpkt["h"]))

	func _on_frame(frame: int, commands: Array) -> void:
		engine.push_frame(frame, commands)

	func _on_catchup(from_frame: int, frames: Array, events: Array) -> void:
		engine.apply_catchup(from_frame, frames, events)

	func _on_player_left(slot: int, from_frame: int) -> void:
		engine.schedule_player_left(slot, from_frame)

	func cleanup() -> void:
		InputRouter.reset_default_assignments()
		if is_instance_valid(client):
			if client.frame_received.is_connected(_on_frame):
				client.frame_received.disconnect(_on_frame)
			if client.catchup_received.is_connected(_on_catchup):
				client.catchup_received.disconnect(_on_catchup)
			if client.player_left.is_connected(_on_player_left):
				client.player_left.disconnect(_on_player_left)
