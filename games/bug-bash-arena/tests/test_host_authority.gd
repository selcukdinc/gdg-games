extends GutTest
## T-72: HostAuthority — server/test/frame.test.mjs vakalarının portu (iki otorite aynı anlamı taşımalı) + host'a özgü kurallar.

const IDLE := [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]


func test_validate_tick_and_frame_cmds() -> void:
	assert_true(HostAuthority.validate_tick_cmd([1, 0, 0, 0]))
	assert_true(HostAuthority.validate_tick_cmd([0, -1, 1, 1]))
	assert_false(HostAuthority.validate_tick_cmd([1, 1, 0, 0]), "çapraz yok")
	assert_false(HostAuthority.validate_tick_cmd([2, 0, 0, 0]))
	assert_false(HostAuthority.validate_tick_cmd([0, 0, 2, 0]))
	assert_false(HostAuthority.validate_tick_cmd([0, 0, 0]))
	assert_false(HostAuthority.validate_tick_cmd([0.5, 0, 0, 0]))
	assert_false(HostAuthority.validate_tick_cmd("x"))
	var ha := HostAuthority.new([0, 1], 0, 3)
	assert_eq(ha.validate_frame_cmds(IDLE), IDLE)
	assert_eq(ha.validate_frame_cmds([[0, 0, 0, 0]]), [], "tpf=3 için 3 tick gerekir")
	var ha1 := HostAuthority.new([0, 1], 0, 1)
	assert_eq(ha1.validate_frame_cmds([[1, 0, 1, 0]]), [[1, 0, 1, 0]], "tpf=1")
	assert_eq(ha1.validate_frame_cmds(IDLE), [])


func test_finalizes_in_order_null_fill_and_discards_late() -> void:
	var ha := HostAuthority.new([0, 1], 0, 3)
	var cmd0 := [[1, 0, 0, 0], [1, 0, 0, 0], [1, 0, 1, 0]]
	var cmd1 := [[0, -1, 0, 0], [0, -1, 0, 0], [0, 0, 0, 1]]
	assert_true(ha.submit_input(0, 0, cmd0)["accepted"])
	var fr0 := ha.finalize_next_frame()
	assert_eq(int(fr0["f"]), 0)
	assert_eq(fr0["c"], [cmd0, null, null, null])
	var late := ha.submit_input(1, 0, cmd1)
	assert_false(late["accepted"])
	assert_true(late["late"], "geç girdi atılır, sonraki kareye kaydırılmaz")
	var fr1 := ha.finalize_next_frame()
	assert_eq(int(fr1["f"]), 1)
	assert_eq(fr1["c"], [null, null, null, null])


func test_rejects_unknown_slot_far_future_and_bad_cmds() -> void:
	var ha := HostAuthority.new([0, 1], 0, 3)
	assert_false(ha.submit_input(2, 0, IDLE)["accepted"], "insan olmayan slot")
	assert_false(ha.submit_input(1, ha.max_future_frames + 1, IDLE)["accepted"], "çok ileri kare")
	assert_true(ha.submit_input(1, ha.max_future_frames, IDLE)["accepted"])
	assert_false(ha.submit_input(1, 1, [[1, 1, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])["accepted"], "geçersiz komut")
	assert_false(ha.submit_input(1, 1, "çöp")["accepted"])


func test_hash_reference_is_host_and_identifies_slot() -> void:
	var ha := HostAuthority.new([0, 1, 2], 0, 3)
	# Misafir önce gelir, ev sahibi sonra: ev sahibi geldiğinde sapan bulunur
	assert_eq(ha.submit_hash(2, 60, "bad"), -1)
	assert_eq(ha.submit_hash(1, 60, "abc"), -1)
	assert_eq(ha.submit_hash(0, 60, "abc"), 2, "sapan slot 2")
	# Ev sahibi önce: misafir anında denetlenir
	assert_eq(ha.submit_hash(0, 120, "x"), -1)
	assert_eq(ha.submit_hash(1, 120, "x"), -1)
	assert_eq(ha.submit_hash(2, 120, "y"), 2)


func test_slot_removal_and_catchup_window() -> void:
	var ha := HostAuthority.new([0, 1, 2], 0, 3)
	assert_eq(ha.max_history, 600, "30 sn @ 20 kare/sn")
	var cmd := [[1, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]
	for i in 100:
		if i == 55:
			assert_eq(ha.remove_human_slot(2), 55)
		ha.submit_input(0, i, cmd)
		ha.finalize_next_frame()
	assert_eq(ha.active_human_slots(), [0, 1])
	var c1 := ha.get_catchup(40)
	assert_true(c1["ok"])
	assert_eq(int(c1["from_f"]), 0)
	assert_eq((c1["frames"] as Array).size(), 100)
	assert_eq(c1["events"], [{"t": "left", "slot": 2, "from_f": 55}])
	for i in range(100, 700):
		ha.finalize_next_frame()
	assert_eq(ha.oldest_buffered_frame(), 100)
	assert_eq(ha.get_catchup(50), {"ok": false, "code": "too_late"})
	var c2 := ha.get_catchup(650)
	assert_true(c2["ok"])
	assert_eq(int(c2["from_f"]), 650)
	assert_eq((c2["frames"] as Array).size(), 50)
	assert_eq(c2["events"], [])
	var c3 := ha.get_catchup(-1, 690)
	assert_eq((c3["frames"] as Array).size(), 10, "need{from_f} isteği")


func test_tpf1_scales_history_and_future_window() -> void:
	var ha := HostAuthority.new([0, 1], 0, 1)
	assert_eq(ha.max_history, 1800, "30 sn @ 60 kare/sn")
	assert_eq(ha.max_future_frames, 90)
