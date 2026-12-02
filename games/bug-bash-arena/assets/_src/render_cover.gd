## T-31a vitrin kapağı / thumbnail 3D sahne render betiği (Godot 4 Compatibility).
## Kullanım:
##   godot --path games/bug-bash-arena --rendering-method gl_compatibility --resolution 1920x1080 \
##         --script assets/_src/render_cover.gd
extends SceneTree

var _frames := 0
var _props: Node3D
var _sc_exp: PackedScene
var _sc_break: PackedScene
var _out_path := "/tmp/t31a_raw_1920.png"


func _init() -> void:
	var arena_sc := load("res://assets/arenas/arn_hackathon.tscn") as PackedScene
	var arena := arena_sc.instantiate() as Node3D
	root.add_child(arena)

	_props = Node3D.new()
	_props.name = "HeroProps"
	root.add_child(_props)

	var sc_border := load("res://assets/models/blk_border.glb") as PackedScene
	var sc_wall := load("res://assets/models/blk_wall.glb") as PackedScene
	var sc_bug := load("res://assets/models/blk_bug.glb") as PackedScene
	var sc_bomb := load("res://assets/models/bmb_commit.glb") as PackedScene
	_sc_exp = load("res://assets/vfx/vfx_explosion.tscn") as PackedScene
	_sc_break = load("res://assets/vfx/vfx_crate_break.tscn") as PackedScene

	# Back & side borders so the board reads as a real match arena
	for gx in range(13):
		var b := sc_border.instantiate() as Node3D
		b.position = Vector3(gx - 6.0, 0.0, -5.0)
		_props.add_child(b)
	for gy in range(1, 10):
		for gx in [0, 12]:
			var b := sc_border.instantiate() as Node3D
			b.position = Vector3(gx - 6.0, 0.0, gy - 5.0)
			_props.add_child(b)

	# Selected inner walls framing the mid/back arena
	var wall_cells := [
		Vector2i(-4, -3), Vector2i(-2, -3), Vector2i(2, -3), Vector2i(4, -3),
		Vector2i(-4, -1), Vector2i(4, -1), Vector2i(-4, 1), Vector2i(4, 1),
	]
	for wc in wall_cells:
		var w := sc_wall.instantiate() as Node3D
		w.position = Vector3(float(wc.x), 0.0, float(wc.y))
		_props.add_child(w)

	# Bug crates scattered for authentic gameplay richness
	var crate_cells := [
		Vector2i(-3, -3), Vector2i(0, -3), Vector2i(3, -3),
		Vector2i(-3, -1), Vector2i(3, -1),
		Vector2i(-4, 2), Vector2i(4, 2),
		Vector2i(-3, 3), Vector2i(3, 3),
	]
	for cc in crate_cells:
		var c := sc_bug.instantiate() as Node3D
		c.position = Vector3(float(cc.x), 0.0, float(cc.y))
		_props.add_child(c)

	# 4 hero characters positioned close & bold so they stay super readable at 400x225
	var heroes := [
		{"key": "chr_blue", "pos": Vector3(-2.65, 0.0, 1.45), "yaw": 26.0, "anim": "walk", "seek": 0.14},
		{"key": "chr_red", "pos": Vector3(-1.85, 0.0, -1.40), "yaw": 18.0, "anim": "win", "seek": 0.22},
		{"key": "chr_yellow", "pos": Vector3(1.90, 0.0, -1.35), "yaw": -20.0, "anim": "walk", "seek": 0.36},
		{"key": "chr_green", "pos": Vector3(2.65, 0.0, 1.40), "yaw": -26.0, "anim": "place", "seek": 0.12},
	]
	for h in heroes:
		var ch := (load("res://assets/models/" + h["key"] + ".glb") as PackedScene).instantiate() as Node3D
		ch.position = h["pos"]
		ch.rotation_degrees = Vector3(0.0, h["yaw"], 0.0)
		ch.scale = Vector3.ONE * 1.25
		_props.add_child(ch)
		var ap := ch.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap and ap.has_animation(h["anim"]):
			ap.play(h["anim"])
			ap.seek(h["seek"], true)
			ap.pause()

	# 2 active dark anthracite bombs with clean glowing fuse tip embers
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color("#FFAB00")
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.08
	spark_mesh.height = 0.16
	spark_mesh.material = spark_mat

	for bp in [Vector3(-1.35, 0.0, 2.25), Vector3(1.40, 0.0, 2.20)]:
		var bm := sc_bomb.instantiate() as Node3D
		bm.position = bp
		bm.scale = Vector3.ONE * 1.18
		_props.add_child(bm)
		var tip := bm.get_node_or_null("FuseTip") as Node3D
		if tip:
			var sp := MeshInstance3D.new()
			sp.mesh = spark_mesh
			tip.add_child(sp)

	# 2 floating powerups for color pops
	for pinfo in [
		{"key": "pwr_cache", "pos": Vector3(-3.3, 0.35, 0.10)},
		{"key": "pwr_deploy", "pos": Vector3(3.3, 0.35, 0.10)},
	]:
		var pw := (load("res://assets/models/" + pinfo["key"] + ".glb") as PackedScene).instantiate() as Node3D
		pw.position = pinfo["pos"]
		pw.scale = Vector3.ONE * 1.2
		_props.add_child(pw)

	# Hero close-up camera: shows laptop/mug/succulent edges + big robots + clean top band for logo
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.current = true
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 6.2, 8.1), Vector3(0.0, 0.85, -0.55), Vector3.UP)


func _trigger_vfx() -> void:
	# Chain explosion VFX using MIX-mode golden-orange flames so they pop richly on daylight floor
	var exp1 := _sc_exp.instantiate() as Node3D
	_props.add_child(exp1)
	exp1.call("play", {
		"center": Vector3(-0.45, 0.0, 0.25),
		"cells": [
			Vector3(-0.45, 0.0, 0.25),
			Vector3(-1.45, 0.0, 0.25),
			Vector3(0.55, 0.0, 0.25),
			Vector3(-0.45, 0.0, -0.75),
			Vector3(-0.45, 0.0, 1.25),
		],
		"reduced": true,
	})

	var exp2 := _sc_exp.instantiate() as Node3D
	_props.add_child(exp2)
	exp2.call("play", {
		"center": Vector3(0.75, 0.0, -0.25),
		"cells": [
			Vector3(0.75, 0.0, -0.25),
			Vector3(1.75, 0.0, -0.25),
			Vector3(0.75, 0.0, -1.25),
			Vector3(0.75, 0.0, 0.75),
		],
		"reduced": true,
	})

	var crate_fx := _sc_break.instantiate() as Node3D
	_props.add_child(crate_fx)
	crate_fx.call("play", {"center": Vector3(0.65, 0.0, 0.65), "reduced": false})


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		_trigger_vfx()
	elif _frames == 9:
		var img := root.get_texture().get_image()
		var err := img.save_png(_out_path)
		print("SAVED_RAW_COVER err=", err, " path=", _out_path, " size=", img.get_size())
		return true
	return false
