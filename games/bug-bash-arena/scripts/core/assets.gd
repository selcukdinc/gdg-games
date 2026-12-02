## Asset yükleme + greybox yer tutucu (autoload). Sözleşme: docs/ASSET_SPEC.md §4, §5, §7
## Dosya sözleşmedeki yolda varsa onu, yoksa aynı düğüm adlarıyla greybox üretir.
extends Node

const MODEL_DIR := "res://assets/models/"
const ARENA_DIR := "res://assets/arenas/"
const VFX_DIR := "res://assets/vfx/"

const PLAYER_COLORS := {
	"chr_blue": Color("#4285F4"), "chr_red": Color("#EA4335"),
	"chr_yellow": Color("#F9AB00"), "chr_green": Color("#34A853"),
}
const POWERUP_COLOR := Color("#7ee0ff")
const POWERUP_COLORS := {
	"pwr_range": Color("#7ee0ff"), "pwr_batch": Color("#c9a0ff"), "pwr_cache": Color("#ffe14d"),
	"pwr_push": Color("#6dff9c"), "pwr_firewall": Color("#ff9a3c"), "pwr_deploy": Color("#ffffff"),
	"pwr_hotfix": Color("#ff3b3b"),
}


func model(key: String) -> Node3D:
	var path := MODEL_DIR + key + ".glb"
	if ResourceLoader.exists(path):
		var t0 := Time.get_ticks_usec()
		var res := load(path)
		if res is PackedScene:
			var inst := res.instantiate() as Node3D
			PerfProbe.span("model:" + key, t0)
			return inst
	return _greybox_model(key)


func vfx(key: String) -> Node3D:
	var path := VFX_DIR + key + ".tscn"
	if ResourceLoader.exists(path):
		var t0 := Time.get_ticks_usec()
		var res := load(path)
		if res is PackedScene:
			var inst := res.instantiate() as Node3D
			PerfProbe.span("vfx:" + key, t0)
			return inst
	# Sessiz yer tutucu: play()/stop() arayüzünü sağlar, hiçbir şey göstermez.
	var n := _VfxStub.new()
	n.name = key
	n.key = key
	return n


func arena(key: String) -> Node3D:
	var path := ARENA_DIR + key + ".tscn"
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is PackedScene:
			return res.instantiate() as Node3D
	return _greybox_arena(key)


func _box(node_name: String, size: Vector3, color: Color, y_offset := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	mi.position.y = y_offset + size.y * 0.5  # pivot taban ortası
	return mi


func _greybox_model(key: String) -> Node3D:
	var root := Node3D.new()
	root.name = key
	if key.begins_with("chr_"):
		var c: Color = PLAYER_COLORS.get(key, Color.GRAY)
		root.add_child(_box("Body", Vector3(0.6, 0.8, 0.6), c))
		var head := Node3D.new()
		head.name = "Head"
		head.position.y = 0.9
		root.add_child(head)
		var hand := Node3D.new()
		hand.name = "BombHand"
		hand.position = Vector3(0.0, 0.4, 0.4)
		root.add_child(hand)
	elif key == "bmb_commit":
		var body := MeshInstance3D.new()
		body.name = "Body"
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		body.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.1, 0.1, 0.12)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.3, 0.1)
		mat.emission_energy_multiplier = 0.2
		body.material_override = mat
		body.position.y = 0.35
		root.add_child(body)
		var tip := Node3D.new()
		tip.name = "FuseTip"
		tip.position = Vector3(0.0, 0.85, 0.0)
		root.add_child(tip)
	elif key.begins_with("blk_"):
		var col: Color = {"blk_wall": Color(0.35, 0.37, 0.42), "blk_border": Color(0.2, 0.22, 0.27),
			"blk_bug": Color(0.7, 0.5, 0.25), "blk_server": Color(0.5, 0.55, 0.65)}.get(key, Color.GRAY)
		root.add_child(_box("Body", Vector3(1, 1, 1), col))
	elif key.begins_with("pwr_"):
		root.add_child(_box("Body", Vector3(0.45, 0.45, 0.45), POWERUP_COLORS.get(key, POWERUP_COLOR), 0.1))
	else:
		root.add_child(_box("Body", Vector3(0.5, 0.5, 0.5), Color.GRAY))
	return root


func _greybox_arena(key: String) -> Node3D:
	var root := Node3D.new()
	root.name = key
	root.add_child(Node3D.new())
	root.get_child(0).name = "Decor"
	var floor_node := Node3D.new()
	floor_node.name = "Floor"
	var slab := _box("Slab", Vector3(13, 0.2, 11), Color(0.25, 0.28, 0.33), -0.2)
	floor_node.add_child(slab)
	root.add_child(floor_node)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-55, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.name = "Env"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.07, 0.08, 0.11)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	root.add_child(env)
	var rig := Marker3D.new()
	rig.name = "CameraRig"
	rig.position = Vector3(0, 13.4, 7.2)
	rig.rotation_degrees = Vector3(-62, 0, 0)
	root.add_child(rig)
	return root


## Greybox efekt: yalnızca patlama görünür (turuncu kutular), diğerleri sessizce kendini temizler.
class _VfxStub extends Node3D:
	var key := ""

	func play(ctx: Dictionary) -> void:
		if key == "vfx_explosion":
			for p: Vector3 in ctx.get("cells", []):
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.9, 0.5, 0.9)
				mi.mesh = bm
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(1.0, 0.45, 0.1)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.4, 0.05)
				mi.material_override = mat
				mi.position = p + Vector3(0, 0.25, 0)
				add_child(mi)
			get_tree().create_timer(0.5).timeout.connect(queue_free)
		elif key == "vfx_fuse" or key == "vfx_shield":
			pass   # sürekli efekt: stop() çağrılana kadar (görünmez)
		else:
			queue_free()

	func stop() -> void:
		queue_free()
