## Maç yapılandırması. Sözleşme: docs/CODE_CONTRACT.md §4, §6
class_name MatchConfig
extends RefCounted

var player_count: int = 2
var wins_to_match: int = 3
var round_seconds: float = 120.0
var sudden_death_at: float = 30.0
var fuse_seconds: float = 2.5
var crate_fill: float = 0.70
var powerup_drop_chance: float = 0.30
var powerup_weights: Dictionary = {
	"range": 25, "batch": 25, "cache": 18, "push": 10,
	"firewall": 8, "deploy": 6, "hotfix": 8,
}
var seed: int = 0
var arena: String = "arn_hackathon"
## Sarmalın başlangıç köşesi: -1 = tur başına karışık (oyun), 0..3 = sabit (testler)
var sudden_orient: int = -1
