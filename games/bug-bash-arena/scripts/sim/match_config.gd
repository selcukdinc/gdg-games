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
