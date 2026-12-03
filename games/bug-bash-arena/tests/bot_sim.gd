## Headless bot simülasyonu. Kullanım:
##   godot --headless --path games/bug-bash-arena -s tests/bot_sim.gd -- --matches 50 --players 4 --level 1 --seed 1000 [--out dosya.json]
##   Zor vs Kolay: --versus 20 [--players 2|3|4] (1 Zor, kalanı Kolay; Zor'un yeri dönüşümlü)
extends SceneTree

## Sudden death son 30 sn'de başlar: ilk 90 sn'de biten tur 'erken' sayılır
const SUDDEN_START_TICKS := 60 * 90
const MAX_ROUND_TICKS := 60 * 150   # 120 sn tur + pay; sudden death bunu aşmadan bitirmeli


func _init() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	if args.has("tune"):   # --tune ADI=değer,ADI=değer : BotBrain ayar değişkenlerini ezer (parametre taraması)
		for kv: String in String(args["tune"]).split(","):
			var parts := kv.split("=")
			(BotBrain as GDScript).set(parts[0], float(parts[1]) if "." in parts[1] else int(parts[1]))
	if args.has("error"):
		BotBrain.debug_error = float(args["error"])
	var result: Dictionary
	if args.has("versus"):
		result = _versus(int(args["versus"]), int(args.get("seed", 5000)), int(args.get("players", 2)))
	else:
		result = _batch(int(args.get("matches", 50)), int(args.get("players", 4)),
			int(args.get("level", 1)), int(args.get("seed", 1000)))
	result["bot_debug"] = BotBrain.stats
	var json := JSON.stringify(result, "  ")
	print(json)
	if args.has("out"):
		var f := FileAccess.open(String(args["out"]), FileAccess.WRITE)
		if f:
			f.store_string(json)
	quit(0 if result.get("all_rounds_finished", false) else 1)


func _parse(a: PackedStringArray) -> Dictionary:
	var d := {}
	var i := 0
	while i < a.size():
		if a[i].begins_with("--"):
			var k := a[i].substr(2)
			if i + 1 < a.size() and not a[i + 1].begins_with("--"):
				d[k] = a[i + 1]
				i += 1
			else:
				d[k] = "1"
		i += 1
	return d


## Bir maç oynar; levels[slot] zorluk. Sonuç: istatistik sözlüğü
func _play_match(levels: Array, seed_: int, stats: Dictionary) -> int:
	var cfg := MatchConfig.new()
	cfg.player_count = levels.size()
	cfg.seed = seed_
	var g := GameState.new(cfg)
	var brains: Array = []
	for i in levels.size():
		brains.append(BotBrain.new(i, levels[i], seed_))
	var round_ticks := [0]
	var hard_slot := -1   # karışık maçta tek Zor varsa onun istatistikleri ayrıca tutulur (T-30b)
	if levels.count(BotBrain.Level.HARD) == 1 and levels.count(BotBrain.Level.HARD) < levels.size():
		hard_slot = levels.find(BotBrain.Level.HARD)
	var placements: Array = []   # {tick, owner, cell}: bu turdaki bomba koymalar
	g.round_started.connect(func(_r: int) -> void: placements.clear())
	g.bomb_placed.connect(func(_id: int, cell: Vector2i, owner_id: int, _f: float) -> void:
		placements.append({"tick": round_ticks[0], "owner": owner_id, "cell": cell})
		stats["bombs_placed"] += 1)
	g.player_eliminated.connect(func(id: int, c: Vector2i, by: int) -> void:
		stats["eliminations"] += 1
		if id == hard_slot:
			var kind := "self" if by == id else ("server" if by < 0 else "enemy")
			stats["hard_deaths_" + kind] = int(stats.get("hard_deaths_" + kind, 0)) + 1
		if by == id:
			stats["self_kills"] += 1
			# Rakip, kurbanın son bombasından sonra yakınına bomba koyduysa "kıstırılma", yoksa "zorlamasız"
			var own_last := -1
			for pl: Dictionary in placements:
				if pl["owner"] == id:
					own_last = pl["tick"]
			var trapped := false
			for pl: Dictionary in placements:
				if pl["owner"] != id and pl["tick"] >= own_last and absi(pl["cell"].x - c.x) + absi(pl["cell"].y - c.y) <= 4:
					trapped = true
			stats["self_kills_trapped" if trapped else "self_kills_unforced"] += 1
		elif by < 0:
			stats["server_kills"] += 1)
	g.sudden_death_started.connect(func() -> void: stats["sudden_rounds"] += 1)
	g.round_ended.connect(func(w: int) -> void:
		stats["rounds"] += 1
		if hard_slot >= 0:
			stats["hard_rounds"] = int(stats.get("hard_rounds", 0)) + 1
			if w == hard_slot:
				stats["hard_round_wins"] = int(stats.get("hard_round_wins", 0)) + 1
		stats["round_ticks"] += round_ticks[0]
		if round_ticks[0] < SUDDEN_START_TICKS:
			stats["early_rounds"] += 1
		stats["max_round_ticks"] = maxi(stats["max_round_ticks"], round_ticks[0])
		if w < 0:
			stats["draw_rounds"] += 1
		else:
			var key := "r%d" % ((g.round_index() - 1) % 4)
			if not stats["round_winners"].has(key):
				stats["round_winners"][key] = [0, 0, 0, 0]
			stats["round_winners"][key][w] += 1)
	var total_ticks := 0
	while g.phase() != GameState.Phase.MATCH_OVER:
		g.start_round()
		g.skip_countdown()
		round_ticks[0] = 0
		while g.phase() == GameState.Phase.PLAYING and round_ticks[0] < MAX_ROUND_TICKS:
			var cmds: Array = []
			for b: BotBrain in brains:
				cmds.append(b.command(g))
			g.step(GameState.TICK, cmds)
			round_ticks[0] += 1
		total_ticks += round_ticks[0]
		if g.phase() == GameState.Phase.PLAYING:
			stats["unfinished_rounds"] += 1
			break
		if g.round_index() >= 12:   # çok beraberlik: maçı kes
			stats["aborted_matches"] += 1
			break
	stats["match_ticks"] += total_ticks
	return g.match_winner()


func _new_stats() -> Dictionary:
	return {"rounds": 0, "round_ticks": 0, "max_round_ticks": 0, "draw_rounds": 0, "early_rounds": 0, "eliminations": 0,
		"self_kills": 0, "self_kills_trapped": 0, "self_kills_unforced": 0, "bombs_placed": 0, "server_kills": 0, "unfinished_rounds": 0, "sudden_rounds": 0, "aborted_matches": 0, "match_ticks": 0, "round_winners": {}}


func _summarize(stats: Dictionary, matches: int, players: int, started_ms: int) -> Dictionary:
	var rounds: int = max(1, stats["rounds"])
	return {
		"matches": matches,
		"round_winners_by_round_mod4": stats["round_winners"],
		"rounds": stats["rounds"],
		"player_rounds": stats["rounds"] * players,
		"avg_match_seconds": snappedf(stats["match_ticks"] / 60.0 / max(1, matches), 0.1),
		"avg_round_seconds": snappedf(stats["round_ticks"] / 60.0 / rounds, 0.1),
		"max_round_seconds": snappedf(stats["max_round_ticks"] / 60.0, 0.1),
		"draw_round_rate": snappedf(float(stats["draw_rounds"]) / rounds, 0.001),
		"early_round_rate": snappedf(float(stats["early_rounds"]) / rounds, 0.001),
		"eliminations": stats["eliminations"],
		"self_kills": stats["self_kills"],
		"self_kills_trapped_by_enemy_bomb": stats["self_kills_trapped"],
		"self_kills_unforced": stats["self_kills_unforced"],
		"self_kill_unforced_per_player_round": snappedf(float(stats["self_kills_unforced"]) / (rounds * players), 0.001),
		"bombs_placed": stats["bombs_placed"],
		"self_kill_per_bomb": snappedf(float(stats["self_kills"]) / max(1, stats["bombs_placed"]), 0.001),
		"server_kills": stats["server_kills"],
		"self_kill_per_player_round": snappedf(float(stats["self_kills"]) / (rounds * players), 0.001),
		"self_kill_share_of_eliminations": snappedf(float(stats["self_kills"]) / max(1, stats["eliminations"]), 0.001),
		"sudden_death_round_rate": snappedf(float(stats["sudden_rounds"]) / rounds, 0.001),
		"unfinished_rounds": stats["unfinished_rounds"],
		"aborted_matches": stats["aborted_matches"],
		"all_rounds_finished": stats["unfinished_rounds"] == 0,
		"hard_rounds": stats.get("hard_rounds", 0),
		"hard_round_wins": stats.get("hard_round_wins", 0),
		"hard_deaths": {"self": stats.get("hard_deaths_self", 0), "server": stats.get("hard_deaths_server", 0), "enemy": stats.get("hard_deaths_enemy", 0)},
		"wall_seconds": snappedf((Time.get_ticks_msec() - started_ms) / 1000.0, 0.1),
	}


func _batch(matches: int, players: int, level: int, seed_: int) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var stats := _new_stats()
	var levels: Array = []
	for i in players:
		levels.append(level)
	var wins := {}
	for m in matches:
		var w := _play_match(levels, seed_ + m, stats)
		wins[w] = int(wins.get(w, 0)) + 1
	var out := _summarize(stats, matches, players, t0)
	out["level"] = ["EASY", "MEDIUM", "HARD"][level]
	out["players"] = players
	out["match_winners"] = wins
	return out


## Kolay vs Zor, 1v1; Zor'un yeri dönüşümlü (spawn avantajı olmasın)
func _versus(matches: int, seed_: int, players := 2) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var stats := _new_stats()
	var hard_wins := 0
	var easy_wins := 0
	var undecided := 0
	for m in matches:
		var hard_slot := m % players
		var levels: Array = []
		for i in players:
			levels.append(BotBrain.Level.EASY)
		levels[hard_slot] = BotBrain.Level.HARD
		var w := _play_match(levels, seed_ + m, stats)
		if w == hard_slot:
			hard_wins += 1
		elif w >= 0:
			easy_wins += 1
		else:
			undecided += 1
	var out := _summarize(stats, matches, players, t0)
	out["hard_wins"] = hard_wins
	out["easy_wins"] = easy_wins
	out["undecided"] = undecided
	out["hard_win_rate"] = snappedf(float(hard_wins) / matches, 0.01)
	return out
