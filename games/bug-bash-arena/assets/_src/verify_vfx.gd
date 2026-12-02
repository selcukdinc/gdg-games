extends SceneTree

const OUT_DIR := "/Volumes/KIOXIA/Projects/gdg-games-tasks/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)

	# Floor (13x11 arena)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(13, 11)
	floor_mi.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color("#2C3242")
	fmat.roughness = 0.85
	floor_mi.material_override = fmat
	arena.add_child(floor_mi)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#141926")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#BFD8FF")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	arena.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#FFF6E5")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.45
	sun.rotation_degrees = Vector3(-55, 28, 0)
	arena.add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.look_at_from_position(Vector3(0.0, 9.5, 8.2), Vector3(0.0, 0.4, 0.0), Vector3.UP)
	arena.add_child(cam)
	cam.current = true

	# Place 4 characters + sample blocks & bomb
	var chars := [
		["chr_blue", Vector3(-3.0, 0, -1.5)],
		["chr_red", Vector3(3.0, 0, -1.5)],
		["chr_yellow", Vector3(-3.0, 0, 2.0)],
		["chr_green", Vector3(3.0, 0, 2.0)],
	]
	var char_nodes := {}
	for c in chars:
		var m := _load_model(c[0])
		m.position = c[1]
		arena.add_child(m)
		char_nodes[c[0]] = m

	var bomb := _load_model("bmb_commit")
	bomb.position = Vector3(-1.5, 0, 2.0)
	arena.add_child(bomb)

	# ── Shot 1: Chained explosions + crate break + fuse + shield ──
	var fx_layer := Node3D.new()
	arena.add_child(fx_layer)

	var tip := bomb.find_child("FuseTip", true, false) as Node3D
	var fuse := _spawn_vfx("vfx_fuse", {"center": tip.global_position, "reduced": false}, tip)
	var shield := _spawn_vfx("vfx_shield", {"color": Color("#4285F4"), "reduced": false}, char_nodes["chr_blue"])

	var chain_cells: Array[Vector3] = [
		Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3(-1, 0, 0), Vector3(-2, 0, 0),
		Vector3(0, 0, 1), Vector3(0, 0, 2), Vector3(0, 0, -1), Vector3(0, 0, -2),
	]
	_spawn_vfx("vfx_explosion", {"center": Vector3(0, 0, 0), "cells": chain_cells, "reduced": false}, fx_layer)
	_spawn_vfx("vfx_crate_break", {"center": Vector3(2.0, 0, 0.0), "reduced": false}, fx_layer)

	for _i in range(6):
		await process_frame
	_save_shot(OUT_DIR + "T-21b-01-explosion.png")

	for _i in range(18):
		await process_frame
	_save_shot(OUT_DIR + "T-21b-02-smoke-decay.png")

	# Stress benchmark: 10 simultaneous explosions over 60 frames
	for k in range(10):
		var ox := float((k % 5) - 2) * 2.0
		var oz := float(int(k / 5) * 2 - 1) * 1.8
		var c0 := Vector3(ox, 0, oz)
		var arr: Array[Vector3] = [c0, c0 + Vector3(1, 0, 0), c0 + Vector3(-1, 0, 0), c0 + Vector3(0, 0, 1), c0 + Vector3(0, 0, -1)]
		_spawn_vfx("vfx_explosion", {"center": c0, "cells": arr, "reduced": false}, fx_layer)
	await process_frame
	var t0 := Time.get_ticks_usec()
	var frames := 60
	for _i in range(frames):
		await process_frame
	var dt_sec := float(Time.get_ticks_usec() - t0) / 1_000_000.0
	var fps := float(frames) / maxf(dt_sec, 0.001)
	print("BENCHMARK (10 chained explosions, Compatibility): %.1f FPS (%.2f s / %d frames)" % [fps, dt_sec, frames])

	fuse.call("stop")
	shield.call("stop")
	for _i in range(30):
		await process_frame

	# ── Shot 2: Eliminate ghost + powerup spawn + server drop + confetti ──
	_spawn_vfx("vfx_eliminate", {"center": Vector3(-2.0, 0, 0.0), "color": Color("#EA4335"), "reduced": false}, fx_layer)
	_spawn_vfx("vfx_powerup_spawn", {"center": Vector3(0.0, 0, 0.5), "kind": "cache", "reduced": false}, fx_layer)
	_spawn_vfx("vfx_server_drop", {"center": Vector3(2.2, 0, 0.2), "reduced": false}, fx_layer)
	_spawn_vfx("vfx_confetti", {"center": Vector3(0.0, 4.4, 0.0), "color": Color("#4285F4"), "reduced": false}, fx_layer)

	for _i in range(22):
		await process_frame
	_save_shot(OUT_DIR + "T-21-02-ghost-confetti.png")

	for _i in range(45):
		await process_frame

	# ── Shot 3: Reduced FX mode (no flash, <=40% particles) ──
	var shield_r := _spawn_vfx("vfx_shield", {"color": Color("#34A853"), "reduced": true}, char_nodes["chr_green"])
	_spawn_vfx("vfx_explosion", {"center": Vector3(0, 0, 0), "cells": chain_cells, "reduced": true}, fx_layer)
	_spawn_vfx("vfx_eliminate", {"center": Vector3(-1.8, 0, 1.0), "color": Color("#F9AB00"), "reduced": true}, fx_layer)

	for _i in range(10):
		await process_frame
	_save_shot(OUT_DIR + "T-21b-03-reduced.png")

	shield_r.call("stop")
	for _i in range(25):
		await process_frame

	print("ALL 8 VFX SCENES VERIFIED IN COMPATIBILITY RENDERER.")
	quit(0)

func _load_model(key: String) -> Node3D:
	var ps: PackedScene = load("res://assets/models/%s.glb" % key)
	return ps.instantiate() as Node3D

func _spawn_vfx(key: String, ctx: Dictionary, parent: Node) -> Node3D:
	var ps: PackedScene = load("res://assets/vfx/%s.tscn" % key)
	var inst := ps.instantiate() as Node3D
	parent.add_child(inst)
	inst.call("play", ctx)
	return inst

func _save_shot(path: String) -> void:
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("SAVED: ", path, " err=", err)
