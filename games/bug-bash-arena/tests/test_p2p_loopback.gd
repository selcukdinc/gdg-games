extends GutTest
## T-73: P2P ev sahibi otoritesi uçtan uca — MatchChannel.Host / Guest + LoopbackLink (gecikmeli), iki LockstepEngine.
## Gerçek WebRTC yok (headless); taşıma dışındaki her şey canlıdaki yol.

const TICK_MS := 16.6667


func _start_msg(tpf: int, delay: int) -> Dictionary:
	return {
		"t": "start", "mode": "p2p", "host_slot": 0, "seed": 424242, "arena": "hackathon",
		"tick_rate": 60, "ticks_per_frame": tpf, "input_delay": delay, "start_frame": 0,
		"slots": [
			{"slot": 0, "kind": "human", "name": "Ev"},
			{"slot": 1, "kind": "human", "name": "Misafir"},
			{"slot": 2, "kind": "bot", "name": "Bot 3", "level": 1},
		],
	}


## Bir taraf: motor + kanal (CommandSource.Online.step ile aynı sıra).
class Peer:
	var eng: LockstepEngine
	var ch: MatchChannel
	var aborted := ""
	var left: Array = []

	func _init(start: Dictionary, slot: int, channel: MatchChannel) -> void:
		eng = LockstepEngine.new()
		eng.setup_from_start(start, slot)
		eng.start_round()
		ch = channel
		ch.frame_received.connect(eng.push_frame)
		ch.player_left.connect(func(s: int, f: int) -> void:
			left.append(s)
			eng.schedule_player_left(s, f))
		ch.match_aborted.connect(func(r: String) -> void: aborted = r)
		ch.catchup_received.connect(eng.apply_catchup)

	func step(cmd: PlayerCommand) -> void:
		ch.poll()
		var pkt := eng.record_local_tick(cmd)
		if not pkt.is_empty():
			ch.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))
		eng.step_tick()
		var hp := eng.take_hash_packet()
		if not hp.is_empty():
			ch.send_input(int(hp["f"]), hp["c"], str(hp["h"]))


func _run(host: Peer, guest: Peer, clock: Dictionary, ticks: int, guest_start_tick := 0, tamper_guest_hash := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var dirs := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
	var checkpoints := 0
	var last_cmp := -1
	var t_ms := float(clock["ms"])   # sanal saat geri gitmesin (önceki _run'dan devam)
	for t in ticks:
		t_ms += TICK_MS
		clock["ms"] = int(t_ms)
		var hc := PlayerCommand.new()
		hc.move = dirs[rng.randi_range(0, 4)]
		hc.place_bomb = rng.randf() < 0.03
		host.step(hc)
		if t >= guest_start_tick:
			var gc := PlayerCommand.new()
			gc.move = dirs[rng.randi_range(0, 4)]
			gc.place_bomb = rng.randf() < 0.03
			if tamper_guest_hash and t == 100:
				# Gerçek sapma: misafirin sim durumu bozulur (ör. determinizm hatası)
				var pl: PlayerState = guest.eng.state.players()[1]
				pl.pos += Vector2(0.37, 0.0)
			guest.step(gc)
		else:
			guest.ch.poll()   # sahne yükleniyor: yalnız kuyruk dolar
		var a := host.eng
		var b := guest.eng
		if a.last_hash_frame() > last_cmp and a.last_hash_frame() == b.last_hash_frame():
			last_cmp = a.last_hash_frame()
			checkpoints += 1
			if not tamper_guest_hash:
				assert_eq(a.last_hash(), b.last_hash(), "özet eşit (kare %d)" % last_cmp)
	return {"checkpoints": checkpoints}


func _pair(tpf: int, delay: int, one_way_ms: int) -> Array:
	var clock := {"ms": 0}
	var links := LoopbackLink.pair(clock, one_way_ms)
	var start := _start_msg(tpf, delay)
	var host := Peer.new(start, 0, MatchChannel.Host.new(start, {1: links[0]}))
	var guest := Peer.new(start, 1, MatchChannel.Guest.new(links[1]))
	return [host, guest, clock, links]


func test_tpf1_lan_in_sync_and_guest_inputs_accepted() -> void:
	# LAN: tek yön 5 ms (RTT 10), tpf=1, d=3 tick (50 ms)
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var r := _run(host, guest, p[2], 1500)
	assert_gte(int(r["checkpoints"]), 6, "en az 6 özet karşılaştırıldı (3 sn aralık)")
	var hch := host.ch as MatchChannel.Host
	assert_gt(int(hch.stats["accepted"]), 1300, "misafir girdileri kabul edildi")
	assert_lt(hch.late_ratio(), 0.02, "LAN'da geç girdi ~%0")
	assert_eq(host.aborted, "")
	assert_eq(guest.aborted, "")
	assert_eq(host.eng.stall_ticks, 0, "ev sahibi hiç beklemez (kendi kesinleştirir)")


func test_tpf3_wan_rtt_80_in_sync() -> void:
	# İnternet: tek yön 40 ms (RTT 80), tpf=3, d=3 kare (150 ms)
	var p := _pair(3, 3, 40)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var r := _run(host, guest, p[2], 2000)
	assert_gte(int(r["checkpoints"]), 6)
	assert_lt((host.ch as MatchChannel.Host).late_ratio(), 0.05)


func test_guest_loads_late_catches_up_without_losing_frames() -> void:
	# Misafir sahnesi 1,5 sn geç yüklenir: kareler kuyrukta bekler, sonra yetişir; özetler yine eşit
	var p := _pair(1, 4, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var r := _run(host, guest, p[2], 1500, 90)
	assert_gte(int(r["checkpoints"]), 6)
	assert_eq(guest.aborted, "")


func test_guest_link_lost_grace_then_bot_takeover_and_guest_gives_up() -> void:
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var links: Array = p[3]
	_run(host, guest, p[2], 120)
	var hch := host.ch as MatchChannel.Host
	var gch := guest.ch as MatchChannel.Guest
	hch.guest_grace_ms = 100
	gch.relink_timeout_ms = 100
	(links[1] as LoopbackLink).close()   # bağlantı koptu
	host.ch.poll()
	guest.ch.poll()
	assert_eq(host.left, [], "ev sahibi hemen bota devretmez (dönüş süresi)")
	assert_eq(hch.lost_slots(), [1])
	assert_eq(guest.aborted, "", "misafir hemen bitirmez, yeni bağlantı bekler")
	assert_true(gch.is_reconnecting())
	await wait_seconds(0.2)
	host.ch.poll()
	guest.ch.poll()
	assert_eq(host.left, [1], "süre doldu → bot")
	assert_eq(guest.aborted, "host_left", "misafir de vazgeçti")


func test_guest_relinks_mid_match_and_stays_in_sync() -> void:
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var clock: Dictionary = p[2]
	var links: Array = p[3]
	_run(host, guest, clock, 200)
	(links[1] as LoopbackLink).close()
	host.ch.poll()
	guest.ch.poll()
	# Kopukken ev sahibi 1 sn oynar (misafirin girdileri boş)
	for _i in 60:
		clock["ms"] = int(clock["ms"]) + 17
		host.step(PlayerCommand.new())
	var nl := LoopbackLink.pair(clock, 5)
	(host.ch as MatchChannel.Host).attach_guest(1, nl[0])
	(guest.ch as MatchChannel.Guest).attach(nl[1])
	var r := _run(host, guest, clock, 600)
	assert_gt(int(r["checkpoints"]), 3, "yeniden bağlandıktan sonra özetler eşit")
	assert_eq(host.left, [], "bota devredilmedi")
	assert_eq(guest.aborted, "")
	assert_eq(int((host.ch as MatchChannel.Host).stats["rejoins"]), 1)
	assert_false((guest.ch as MatchChannel.Guest).is_reconnecting())


func test_guest_reloads_page_rejoins_from_frame_0() -> void:
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var clock: Dictionary = p[2]
	var links: Array = p[3]
	_run(host, guest, clock, 300)
	(links[1] as LoopbackLink).close()   # sayfa yenilendi: misafirin her şeyi gitti
	host.ch.poll()
	for _i in 30:
		clock["ms"] = int(clock["ms"]) + 17
		host.step(PlayerCommand.new())
	# Yeni sayfa: aynı start, sıfır motor, bağlantısız Guest kanalı (P2PMesh.make_channel gibi)
	var start := _start_msg(1, 3)
	var fresh := Peer.new(start, 1, MatchChannel.Guest.new(null, 0))
	var nl := LoopbackLink.pair(clock, 5)
	(host.ch as MatchChannel.Host).attach_guest(1, nl[0])
	(fresh.ch as MatchChannel.Guest).attach(nl[1])
	var r := _run(host, fresh, clock, 600)
	assert_gt(int(r["checkpoints"]), 3, "baştan yetişen misafir ev sahibiyle aynı durumda")
	assert_eq(fresh.aborted, "")
	assert_eq(host.left, [])


func test_desync_detected_with_guest_slot() -> void:
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	_run(host, guest, p[2], 400, 0, true)
	assert_eq(host.aborted, "desync")
	assert_eq(guest.aborted, "desync", "misafire de bildirildi")


func test_initial_link_missing_guest_dropped_at_frame_0() -> void:
	var start := _start_msg(1, 3)
	var ch := MatchChannel.Host.new(start, {})
	var left: Array = []
	ch.player_left.connect(func(s: int, f: int) -> void: left.append([s, f]))
	ch.poll()
	assert_eq(left, [[1, 0]], "bağlantısız misafir kare 0'dan bot")


func test_guest_times_out_when_host_goes_silent() -> void:
	var p := _pair(1, 3, 0)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	_run(host, guest, p[2], 30)
	var gch := guest.ch as MatchChannel.Guest
	gch.host_timeout_ms = 150
	assert_lt(gch.host_silent_ms(), 150)
	await wait_seconds(0.5)   # ev sahibi sekmesi arka planda: kare yok (yük altında pay)
	assert_gt(gch.host_silent_ms(), 150)
	guest.ch.poll()
	assert_eq(guest.aborted, "host_left")


## v1.2: uzun maçta (tpf=1) sayfa yenileyen misafire yetişme parçalarından biri yolda kaybolursa (canlıda WebRTC
## alma tamponu taşıyordu) misafir boşluğu fark edip kesintisiz son kareden yeniden ister ve yetişir.
func test_rejoin_recovers_from_dropped_catchup_chunk() -> void:
	var p := _pair(1, 3, 5)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var clock: Dictionary = p[2]
	var links: Array = p[3]
	_run(host, guest, clock, 1300)   # ~1300 kare: 6 parça
	(links[1] as LoopbackLink).close()
	host.ch.poll()
	for _i in 20:
		clock["ms"] = int(clock["ms"]) + 17
		host.step(PlayerCommand.new())
	var start := _start_msg(1, 3)
	var gch := MatchChannel.Guest.new(null, 0)
	gch.clock = clock
	var fresh := Peer.new(start, 1, gch)
	var nl := LoopbackLink.pair(clock, 5)
	var dropped := [false]
	(nl[0] as LoopbackLink).drop_if = func(m: Dictionary) -> bool:
		if str(m.get("t", "")) == "catchup" and int(m.get("from_f", 0)) == MatchChannel.Host.CATCHUP_CHUNK and not dropped[0]:
			dropped[0] = true
			return true
		return false
	(host.ch as MatchChannel.Host).attach_guest(1, nl[0])
	gch.attach(nl[1])
	var r := _run(host, fresh, clock, 900)
	assert_true(dropped[0], "ikinci parça düşürüldü")
	assert_false(gch.is_reconnecting(), "yetişme bitti")
	assert_gt(int(r["checkpoints"]), 3, "boşluğa rağmen ev sahibiyle aynı durumda")
	assert_true(absi(host.eng.current_frame - fresh.eng.current_frame) < 30,
		"kareler yakın: ev %d misafir %d" % [host.eng.current_frame, fresh.eng.current_frame])


func test_40ms_rtt_tpf1_d4_clean_low_latency_and_in_sync() -> void:
	# 40 ms RTT (tek yön 20 ms), tpf=1, d=4 (67 ms), 1 kare jitter buffer: temiz hatta ~%0 geç girdi
	var p := _pair(1, 4, 20)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var clock: Dictionary = p[2]
	(guest.ch as MatchChannel.Guest).clock = clock
	guest.eng.set_jitter_buffer(1)
	var r := _run(host, guest, clock, 1200)
	assert_gte(int(r["checkpoints"]), 5, "40 ms RTT'de özetler birebir eşit")
	assert_eq(host.aborted, "")
	assert_eq(guest.aborted, "")
	assert_lt((host.ch as MatchChannel.Host).late_ratio(), 0.02, "40 ms RTT'de d=4 ile geç girdi <%2")


func test_40ms_rtt_tpf1_jitter_buffer_and_packet_loss_recovery() -> void:
	# 40 ms RTT (tek yön 20 ms), tpf=1, d=5, 1 kare jitter buffer + %20 çift yönlü paket kaybı (fb & ib)
	var p := _pair(1, 5, 20)
	var host: Peer = p[0]
	var guest: Peer = p[1]
	var clock: Dictionary = p[2]
	var links: Array = p[3]
	(guest.ch as MatchChannel.Guest).clock = clock
	guest.eng.set_jitter_buffer(1)
	var drop_rng := RandomNumberGenerator.new()
	drop_rng.seed = 2026
	var dropped := {"fb": 0, "ib": 0}
	(links[0] as LoopbackLink).drop_if = func(m: Dictionary) -> bool:
		if str(m.get("t", "")) == "fb" and drop_rng.randf() < 0.20:
			dropped["fb"] = int(dropped["fb"]) + 1
			return true
		return false
	(links[1] as LoopbackLink).drop_if = func(m: Dictionary) -> bool:
		if str(m.get("t", "")) == "ib" and drop_rng.randf() < 0.20:
			dropped["ib"] = int(dropped["ib"]) + 1
			return true
		return false
	var r := _run(host, guest, clock, 1200)
	assert_gt(int(dropped["fb"]), 100, "kare paketleri gerçekten düşürüldü")
	assert_gt(int(dropped["ib"]), 100, "girdi paketleri gerçekten düşürüldü")
	assert_gte(int(r["checkpoints"]), 5, "paket kaybına rağmen özetler birebir eşit")
	assert_eq(host.aborted, "")
	assert_eq(guest.aborted, "")
	assert_lt((host.ch as MatchChannel.Host).late_ratio(), 0.05, "yedekli ib ile geç/kayıp girdi <%5")


func test_stall_sets_last_step_ran_zero_and_jitter_buffer_primes() -> void:
	var eng := LockstepEngine.new()
	eng.setup_from_start(_start_msg(1, 4), 1)
	eng.set_jitter_buffer(1)
	eng.start_round()
	# Kare 0 tek başına geldiğinde 1 tick yastık için bekler, last_step_ran == 0 olur (geri sıçrama yok)
	eng.push_frame(0, [null, null, null])
	assert_eq(eng.step_tick(), 0, "1 karelik jitter buffer dolarken 1 tick bekler")
	assert_eq(eng.last_step_ran, 0)
	# Kare 1 gelince 2 kare hazırdır: kare 0 çalışır, kare 1 yastık olarak kalır
	eng.push_frame(1, [null, null, null])
	assert_eq(eng.step_tick(), 1)
	assert_eq(eng.last_step_ran, 1)
	assert_eq(eng.buffered_frame_count(), 1, "1 kare yastık tamponda korunur")
