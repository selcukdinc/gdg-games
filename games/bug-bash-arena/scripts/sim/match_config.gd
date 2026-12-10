## Maç yapılandırması. Sözleşme: docs/CODE_CONTRACT.md §4, §6
class_name MatchConfig
extends RefCounted

var player_count: int = 2
var wins_to_match: int = 3
var round_seconds: float = 120.0
var sudden_death_at: float = 30.0
var fuse_seconds: float = 2.5
var crate_fill: float = 0.70
## T-56 (kullanıcı: aksiyon perkleri az çıkıyor): %30 → %45; aksiyon perkleri (range, batch, push, deploy) ağırlıklı,
## ceza perki hotfix (ters kontrol) seyrek.
var powerup_drop_chance: float = 0.45
var powerup_weights: Dictionary = {
	"range": 24, "batch": 22, "cache": 12, "push": 14,
	"firewall": 9, "deploy": 13, "hotfix": 6,
}
var seed: int = 0
var arena: String = "arn_hackathon"
## v3.0 Harita şekli (temadan bağımsız):
## Normal: classic | plaza | labyrinth | islands | random
## Macera: dungeon_corridors | dungeon_rooms | dungeon_caverns | random
var layout: String = "classic"
## v3.0 Macera Modu: geniş prosedürel zindan (21×17) + yakın takip kamerası + rastgele olaylar
var adventure: bool = false
## Sarmalın başlangıç köşesi: -1 = tur başına karışık (oyun), 0..3 = sabit (testler)
var sudden_orient: int = -1
## v2.0 + v3.0 Kombinlenebilir modüler oyun modları (haritadan bağımsız, lobi sahibi seçer)
var modifiers: Dictionary = {
	"blackout": false,       # Elektrik Kesintisi: kısıtlı fener görüşü + akustik yalıtım
	"memory_leak": false,    # Bellek Sızıntısı: altı kırmızı yanıp sönen ve geçici kaybolan kareler
	"ddos_storm": false,     # DDoS Fırtınası: kutular azalınca rastgele düşen bomba yağmuru
	"sudden_death": true,    # Duvar Daralması: klasik sudden death
	"overclock": false,      # Overclock: ekstra hız + 2 menzil + 2 bomba ile başla
	"loot_fiesta": false,    # Kaos Kutuları: %80 güçlendirme düşme oranı
	"adventure": false,      # Macera Modu (geniş prosedürel zindan + yakın kamera)
	"layout": "classic",     # Harita şekli
	"adv_events": true,      # Macera olayları genel aç/kapa
	"adv_terminals": true,   # Duvar terminali etkileşimi
	"adv_king_mech": true,   # Arena Kralı aracı (radar + uzak bomba)
	"adv_rogue_bug": true,   # Koridorlarda devriye gezen Rogue Bug
	"adv_short_circuit": true, # Kısa Devre geçici koridor kapısı
}


func has_mod(key: String) -> bool:
	if key == "adventure":
		return adventure or bool(modifiers.get("adventure", false))
	if key in ["adv_events", "adv_terminals", "adv_king_mech", "adv_rogue_bug", "adv_short_circuit"]:
		if not has_mod("adventure"):
			return false
		if key != "adv_events" and not bool(modifiers.get("adv_events", true)):
			return false
		return bool(modifiers.get(key, true))
	return bool(modifiers.get(key, key == "sudden_death"))


func effective_layout() -> String:
	var lay := str(modifiers.get("layout", layout))
	if lay.is_empty():
		return "dungeon_corridors" if has_mod("adventure") else "classic"
	return lay
