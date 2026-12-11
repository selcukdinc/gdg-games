## Çevrimiçi protokol kodlama/çözme, doğrulama, kimlik ve URL yardımcıları.
## Sözleşme: docs/NETWORK.md (v1, BAĞLAYICI). Saf RefCounted — Node bağımlılığı yok.
class_name NetProtocol
extends RefCounted

const TICKS_PER_FRAME := 3
const DEFAULT_INPUT_DELAY := 3
const TICK_RATE := 60
const HASH_INTERVAL_FRAMES := 60

const MIN_NAME_LEN := 2
const MAX_NAME_LEN := 16
const MAX_LOBBY_NAME_LEN := 24

const VALID_TRANSPORTS := ["lan", "p2p", "relay"]
const DEFAULT_TRANSPORT_ORDER := ["lan", "p2p", "relay"]
const TRANSPORT_LABELS := {
	"lan": "LAN",
	"p2p": "P2P",
	"relay": "Cloudflare",
}
const TRANSPORT_DESCRIPTIONS := {
	"lan": "LAN (Yerel Ağ)",
	"p2p": "P2P (Doğrudan)",
	"relay": "Cloudflare (Sunucu)",
}

const ARENA_NET_TO_LOCAL := {
	"hackathon": "arn_hackathon",
	"campus": "arn_lab",
	"winter": "arn_winter",
	"core": "arn_core",
}
const ARENA_LOCAL_TO_NET := {
	"arn_hackathon": "hackathon",
	"arn_lab": "campus",
	"arn_winter": "winter",
	"arn_core": "core",
}

## GDG'ye özgü 12 çıkartma (docs/NETWORK.md §6).
## assets/ui/emoji/<k>.png varsa görsel, yoksa aşağıdaki kısa metin yer tutucu gösterilir.
const EMOJIS := [
	{"k": "gdg_heart", "label": "<3"},
	{"k": "gdg_brackets", "label": "< >"},
	{"k": "android_wave", "label": "DROID"},
	{"k": "dash_happy", "label": "DASH"},
	{"k": "bug", "label": "BUG!"},
	{"k": "merge_conflict", "label": "CONFLICT!"},
	{"k": "ship_it", "label": "SHIP IT"},
	{"k": "lgtm", "label": "LGTM"},
	{"k": "fire", "label": "ATEŞ"},
	{"k": "gg", "label": "GG"},
	{"k": "thinking", "label": "?"},
	{"k": "coffee", "label": "KAHVE"},
]


static func emoji_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for e: Dictionary in EMOJIS:
		out.append(str(e["k"]))
	return out


static func is_allowed_emoji(key: String) -> bool:
	for e: Dictionary in EMOJIS:
		if str(e["k"]) == key:
			return true
	return false


static func emoji_label(key: String) -> String:
	for e: Dictionary in EMOJIS:
		if str(e["k"]) == key:
			return str(e["label"])
	return key.to_upper()


static func net_arena_to_local(arena: String) -> String:
	if ARENA_NET_TO_LOCAL.has(arena):
		return ARENA_NET_TO_LOCAL[arena]
	if ARENA_LOCAL_TO_NET.has(arena):
		return arena
	return "arn_hackathon"


static func local_arena_to_net(arena: String) -> String:
	if ARENA_LOCAL_TO_NET.has(arena):
		return ARENA_LOCAL_TO_NET[arena]
	if ARENA_NET_TO_LOCAL.has(arena):
		return arena
	return "hackathon"


static func sanitize_name(raw: String, max_len := MAX_NAME_LEN) -> String:
	var cleaned := ""
	for i in raw.length():
		var ch := raw.unicode_at(i)
		if ch >= 32 and ch != 127:
			cleaned += raw[i]
	cleaned = cleaned.strip_edges()
	if cleaned.length() > max_len:
		cleaned = cleaned.substr(0, max_len)
	return cleaned


static func is_valid_name(name_str: String) -> bool:
	var s := sanitize_name(name_str)
	return s.length() >= MIN_NAME_LEN and s.length() <= MAX_NAME_LEN


static func is_valid_emoji_format(key: String) -> bool:
	if key.length() < 1 or key.length() > 24:
		return false
	for i in key.length():
		var c := key.unicode_at(i)
		var ok := (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95
		if not ok:
			return false
	return true


# ---------------------------------------------------------------- komut kodlama / çözme

## PlayerCommand -> [mx, my, b, a] (tek eksen, b/a ∈ {0, 1})
static func encode_command(cmd: PlayerCommand) -> Array:
	if cmd == null:
		return [0, 0, 0, 0]
	var mx := clampi(cmd.move.x, -1, 1)
	var my := clampi(cmd.move.y, -1, 1)
	if mx != 0 and my != 0:
		my = 0
	return [mx, my, 1 if cmd.place_bomb else 0, 1 if cmd.action else 0]


## [mx, my, b, a] (veya null) -> PlayerCommand
static func decode_command(raw: Variant) -> PlayerCommand:
	var cmd := PlayerCommand.new()
	if not (raw is Array):
		return cmd
	var arr: Array = raw
	if arr.size() < 4:
		return cmd
	var mx := clampi(int(arr[0]), -1, 1)
	var my := clampi(int(arr[1]), -1, 1)
	if mx != 0 and my != 0:
		my = 0
	cmd.move = Vector2i(mx, my)
	cmd.place_bomb = int(arr[2]) != 0
	cmd.action = int(arr[3]) != 0
	return cmd


static func encode_frame_commands(cmds: Array, ticks_per_frame := TICKS_PER_FRAME) -> Array:
	var out: Array = []
	for i in ticks_per_frame:
		var cmd: PlayerCommand = cmds[i] if i < cmds.size() and cmds[i] is PlayerCommand else null
		out.append(encode_command(cmd))
	return out


static func decode_slot_frame(slot_raw: Variant, ticks_per_frame := TICKS_PER_FRAME) -> Array:
	var out: Array = []
	if slot_raw is Array:
		var arr: Array = slot_raw
		for i in ticks_per_frame:
			out.append(decode_command(arr[i] if i < arr.size() else null))
	else:
		for _i in ticks_per_frame:
			out.append(PlayerCommand.new())
	return out


# ---------------------------------------------------------------- istemci -> sunucu mesajları

static func encode_msg(data: Dictionary) -> String:
	return JSON.stringify(data)


## Bağlanınca ilk mesaj: sunucu `v` ile gelen ve sorguda kimlik taşımayan soketten 3 sn içinde bunu bekler.
static func msg_auth(password: String, invite: String, p_host_key: String) -> String:
	var d := {"t": "auth"}
	if not password.is_empty():
		d["password"] = password
	if not invite.is_empty():
		d["invite"] = invite
	if not p_host_key.is_empty():
		d["host_key"] = p_host_key
	return encode_msg(d)


static func msg_pong(n: int) -> String:
	return encode_msg({"t": "pong", "n": n})


static func msg_ready(on: bool) -> String:
	return encode_msg({"t": "ready", "on": on})


static func normalize_transport_order(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item: Variant in raw:
			var s := str(item)
			if VALID_TRANSPORTS.has(s) and not out.has(s):
				out.append(s)
	if out.is_empty():
		return DEFAULT_TRANSPORT_ORDER.duplicate()
	return out


static func format_transport_order(order: Array) -> String:
	var norm := normalize_transport_order(order)
	var parts: PackedStringArray = []
	for m in norm:
		parts.append(str(TRANSPORT_LABELS.get(str(m), str(m))))
	return " > ".join(parts)


static func msg_settings(patch: Dictionary) -> String:
	var d := {"t": "settings"}
	for k in ["arena", "max_players", "fill_bots", "visibility", "listed", "password", "lan_only", "transport_order", "modifiers"]:
		if patch.has(k):
			d[k] = patch[k]
	return encode_msg(d)


static func msg_rematch(want: bool) -> String:
	return encode_msg({"t": "rematch", "want": want})


static func msg_kick(slot: int) -> String:
	return encode_msg({"t": "kick", "slot": slot})


static func msg_start() -> String:
	return encode_msg({"t": "start"})


## LAN veya P2P ev sahibi modu (T-74): kareyi ev sahibi kesinleştirir. tpf ∈ {1, 3}; d = input_delay (tpf=1'de tick).
static func msg_start_p2p(tpf: int, d: int, mode := "p2p") -> String:
	var m := "lan" if mode == "lan" else "p2p"
	return encode_msg({"t": "start", "mode": m, "tpf": tpf, "d": d})


static func msg_in(frame: int, cmds_encoded: Array, state_hash := "") -> String:
	var d := {"t": "in", "f": frame, "c": cmds_encoded}
	if state_hash != "":
		d["h"] = state_hash
	return encode_msg(d)


## WebRTC el sıkışması (T-71): sunucu ev sahibi <-> misafir arasında opak olarak aktarır. k: offer|answer|ice|bye
const SIG_KINDS := ["offer", "answer", "ice", "bye"]
const MAX_ICE_SERVERS := 4
const MAX_ICE_URLS := 8


## T-81: sunucunun `ice{servers}` listesini doğrular (yalnız stun:/turn:/turns: ve metin kimlik).
## RTCPeerConnection'a doğrudan gideceği için bilinmeyen alanlar atılır.
static func sanitize_ice_servers(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for entry: Variant in v:
		if out.size() >= MAX_ICE_SERVERS or not (entry is Dictionary):
			continue
		var e: Dictionary = entry
		var urls: Array = []
		var raw: Variant = e.get("urls", [])
		if raw is String:
			raw = [raw]
		if raw is Array:
			for u: Variant in raw:
				var us := str(u) if u is String else ""
				if (us.begins_with("stun:") or us.begins_with("turn:") or us.begins_with("turns:")) and urls.size() < MAX_ICE_URLS:
					urls.append(us)
		if urls.is_empty():
			continue
		var s := {"urls": urls}
		if e.get("username") is String and e.get("credential") is String:
			s["username"] = e["username"]
			s["credential"] = e["credential"]
		elif urls.any(func(x: String) -> bool: return x.begins_with("turn")):
			continue
		out.append(s)
	return out
const MAX_SIG_DATA_LEN := 7 * 1024


static func msg_sig(to_slot: int, kind: String, data: String) -> String:
	return encode_msg({"t": "sig", "to": to_slot, "k": kind, "d": data})


static func msg_emoji(key: String) -> String:
	return encode_msg({"t": "emoji", "k": key})


static func msg_avatar(b64: String) -> String:
	return encode_msg({"t": "avatar", "data": b64})


static func msg_bye() -> String:
	return encode_msg({"t": "bye"})


# ---------------------------------------------------------------- sunucu -> istemci çözme

static func decode_msg(raw: String) -> Dictionary:
	if raw.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(raw) != OK:
		return {}
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed
	if not d.has("t") or not (d["t"] is String):
		return {}
	return d


static func extract_lobby_state(msg: Dictionary) -> Dictionary:
	if msg.has("lobby") and msg["lobby"] is Dictionary:
		return msg["lobby"]
	return msg


# ---------------------------------------------------------------- kimlik ve URL

static func generate_uuid() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var bytes := PackedByteArray()
	bytes.resize(16)
	for i in 16:
		bytes[i] = rng.randi_range(0, 255)
	bytes[6] = (bytes[6] & 0x0F) | 0x40
	bytes[8] = (bytes[8] & 0x3F) | 0x80
	var h := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


static func load_or_create_client_id(path := "user://client_id.txt") -> String:
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var existing := f.get_as_text().strip_edges()
			f.close()
			if existing.length() >= 8:
				return existing
	var cid := generate_uuid()
	var wf := FileAccess.open(path, FileAccess.WRITE)
	if wf:
		wf.store_string(cid)
		wf.close()
	return cid


static func load_player_name(path := "user://online_name.txt") -> String:
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var s := sanitize_name(f.get_as_text())
			f.close()
			if is_valid_name(s):
				return s
	return ""


static func save_player_name(name_str: String, path := "user://online_name.txt") -> void:
	var wf := FileAccess.open(path, FileAccess.WRITE)
	if wf:
		wf.store_string(sanitize_name(name_str))
		wf.close()


static func default_base_url() -> String:
	if OS.has_feature("web"):
		var origin: Variant = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and not (origin as String).is_empty():
			return (origin as String).trim_suffix("/")
	return "http://127.0.0.1:8787"


static func http_to_ws_url(base_url: String) -> String:
	var u := base_url.trim_suffix("/")
	if u.begins_with("https://"):
		return "wss://" + u.substr(8)
	if u.begins_with("http://"):
		return "ws://" + u.substr(7)
	return u


static func parse_query_string(qs: String) -> Dictionary:
	var out: Dictionary = {}
	var s := qs.strip_edges()
	if s.begins_with("?"):
		s = s.substr(1)
	if s.is_empty():
		return out
	for part in s.split("&", false):
		var eq := part.find("=")
		if eq < 0:
			out[part.uri_decode()] = ""
		else:
			var k := part.substr(0, eq).uri_decode()
			var v := part.substr(eq + 1).uri_decode()
			out[k] = v
	return out


static func get_web_join_params() -> Dictionary:
	if not OS.has_feature("web"):
		return {}
	var qs: Variant = JavaScriptBridge.eval("window.location.search", true)
	if not (qs is String):
		return {}
	var parsed := parse_query_string(qs as String)
	var join_id := str(parsed.get("join", "")).strip_edges()
	if join_id.is_empty():
		return {}
	return {
		"join": join_id,
		"invite": str(parsed.get("invite", "")).strip_edges(),
	}


## "Kodla Katıl" alanı için: tam davet linkini (?join=&invite=), sorgu dizesini veya düz lobi ID'sini ayrıştırır.
static func parse_invite_input(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	if s.is_empty():
		return {"join": "", "invite": ""}
	var q_idx := s.find("?")
	if q_idx >= 0:
		var qs := s.substr(q_idx + 1)
		var hash_idx := qs.find("#")
		if hash_idx >= 0:
			qs = qs.substr(0, hash_idx)
		var parsed := parse_query_string(qs)
		var j := str(parsed.get("join", "")).strip_edges()
		if not j.is_empty():
			return {"join": j, "invite": str(parsed.get("invite", "")).strip_edges()}
	return {"join": s, "invite": ""}


static func build_ws_query(params: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in params.keys():
		var v := str(params[k])
		if v != "":
			parts.append("%s=%s" % [str(k).uri_encode(), v.uri_encode()])
	return "?" + "&".join(parts) if not parts.is_empty() else ""


static func ping_color(ping_ms: int) -> Color:
	if ping_ms <= 80:
		return Color("#34A853")
	if ping_ms <= 160:
		return Color("#FBBC04")
	return Color("#EA4335")


# ---------------------------------------------------------------- sürüm el sıkışması (T-54d)

const _FNV_OFFSET := 2166136261
const _FNV_PRIME := 16777619


static func _fnv_u32(h: int, v: int) -> int:
	var x := v & 0xFFFFFFFF
	for shift in [0, 8, 16, 24]:
		h = ((h ^ ((x >> shift) & 0xFF)) * _FNV_PRIME) & 0xFFFFFFFF
	return h


static func _fnv_str(h: int, s: String) -> int:
	for b in s.to_utf8_buffer():
		h = ((h ^ int(b)) * _FNV_PRIME) & 0xFFFFFFFF
	return h


## Proje sürümü + BotBrain/MatchConfig/GameState kurallarının deterministik FNV-1a özeti.
## Farklı sim/bot sürümündeki istemcilerin aynı maçta desync olmasını önler.
static func build_id() -> String:
	var app_ver := str(ProjectSettings.get_setting("application/config/version", "0.0.0")).strip_edges()
	if app_ver.is_empty():
		app_ver = "0.0.0"
	var h := _FNV_OFFSET
	h = _fnv_str(h, app_ver)

	# GameState kural sabitleri
	for iv in [GameState.W, GameState.H, GameState.TICK_RATE, GameState.MAX_RANGE, GameState.MAX_BOMBS, GameState.COUNTDOWN_SECONDS]:
		h = _fnv_u32(h, int(iv))
	for fv in [GameState.PLAYER_HALF, GameState.BASE_SPEED, GameState.SPEED_PER_CACHE, GameState.MAX_SPEED,
		GameState.SLIDE_TOLERANCE, GameState.FIRE_TIME, GameState.FIRE_FADE_SAFE, GameState.CHAIN_DELAY, GameState.DEPLOY_TIME,
		GameState.HOTFIX_TIME, GameState.KICK_SPEED, GameState.SUDDEN_INTERVAL, GameState.SHIELD_GRACE]:
		h = _fnv_u32(h, roundi(float(fv) * 1000.0))

	# MatchConfig varsayılanları
	var cfg := MatchConfig.new()
	h = _fnv_u32(h, cfg.wins_to_match)
	for fv in [cfg.round_seconds, cfg.sudden_death_at, cfg.fuse_seconds, cfg.crate_fill, cfg.powerup_drop_chance]:
		h = _fnv_u32(h, roundi(float(fv) * 1000.0))
	var weight_keys := cfg.powerup_weights.keys()
	weight_keys.sort()
	for k in weight_keys:
		h = _fnv_str(h, str(k))
		h = _fnv_u32(h, int(cfg.powerup_weights[k]))

	# BotBrain parametreleri ve ayar sabitleri
	for lvl in [BotBrain.Level.EASY, BotBrain.Level.MEDIUM, BotBrain.Level.HARD]:
		h = _fnv_u32(h, int(lvl))
		var p: Dictionary = BotBrain.PARAMS.get(lvl, {})
		for k in ["reaction", "error", "aggression", "careless"]:
			h = _fnv_u32(h, roundi(float(p.get(k, 0.0)) * 1000.0))
	for fv in [BotBrain.SAFETY_MARGIN, BotBrain.SPEED_FACTOR, BotBrain.TRAP_REACTION, BotBrain.RAMP_START,
		BotBrain.RAMP_LEN, BotBrain.RAMP_ENEMY, BotBrain.HARD_DIG, BotBrain.CARELESS_SCALE, BotBrain.REFLEX, BotBrain.BOMB_GAP]:
		h = _fnv_u32(h, roundi(float(fv) * 1000.0))
	for iv in [BotBrain.MIN_OPEN_AREA, BotBrain.OPENING_BOMBS, BotBrain.SAFE_ENEMY_DIST, BotBrain.ENCLOSED_CELLS,
		BotBrain.TRAP_STEPS, BotBrain.CRATE_OPEN_AREA, BotBrain.HARD_SURVIVE, BotBrain.BOMB_CROWD_DIST, BotBrain.MAX_ESCAPE_STEPS, BotBrain.SITE_RADIUS]:
		h = _fnv_u32(h, int(iv))

	return "%s-%08x" % [app_ver, h]


static func reload_game(tree: SceneTree) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.location.reload()", true)
	elif tree != null:
		tree.reload_current_scene()
