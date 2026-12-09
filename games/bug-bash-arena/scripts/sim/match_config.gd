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
## Sarmalın başlangıç köşesi: -1 = tur başına karışık (oyun), 0..3 = sabit (testler)
var sudden_orient: int = -1
## v2.0 Kombinlenebilir modüler oyun modları (haritadan bağımsız, lobi sahibi seçer)
var modifiers: Dictionary = {
	"blackout": false,       # Elektrik Kesintisi: kısıtlı fener görüşü + akustik yalıtım
	"memory_leak": false,    # Bellek Sızıntısı: altı kırmızı yanıp sönen ve geçici kaybolan kareler
	"ddos_storm": false,     # DDoS Fırtınası: kutular azalınca rastgele düşen bomba yağmuru
	"sudden_death": true,    # Duvar Daralması: klasik sudden death
	"overclock": false,      # Overclock: ekstra hız + 2 menzil + 2 bomba ile başla
	"loot_fiesta": false,    # Kaos Kutuları: %80 güçlendirme düşme oranı
}


func has_mod(key: String) -> bool:
	return bool(modifiers.get(key, key == "sudden_death"))
