extends SceneTree

const MODELS := [
	# Back row: 5 core blocks/crate/bomb
	["blk_wall", Vector3(-2.6, 0.0, -1.1)],
	["blk_border", Vector3(-1.3, 0.0, -1.1)],
	["blk_bug", Vector3(0.0, 0.0, -1.1)],
	["blk_server", Vector3(1.3, 0.0, -1.1)],
	["bmb_commit", Vector3(2.6, 0.0, -1.1)],
	# Front row: 7 power-ups
	["pwr_range", Vector3(-3.0, 0.0, 0.9)],
	["pwr_batch", Vector3(-2.0, 0.0, 0.9)],
	["pwr_cache", Vector3(-1.0, 0.0, 0.9)],
	["pwr_push", Vector3(0.0, 0.0, 0.9)],
	["pwr_firewall", Vector3(1.0, 0.0, 0.9)],
	["pwr_deploy", Vector3(2.0, 0.0, 0.9)],
	["pwr_hotfix", Vector3(3.0, 0.0, 0.9)],
]

func _initialize() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)

	# Studio floor (STYLE_GUIDE.md Hackathon light neutral)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18, 12)
	floor_mi.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#5A6270")
	floor_mat.roughness = 0.88
	floor_mi.material_override = floor_mat
	root_node.add_child(floor_mi)

	# Environment (Compatibility safe: no SDFGI, no SSR, no volumetric fog)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#242834")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#CFE2FF")
	env.ambient_light_energy = 0.40
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	root_node.add_child(env_node)

	# Single DirectionalLight3D with shadows (STYLE_GUIDE.md §2.2)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#FFF6E5")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.45
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	root_node.add_child(sun)

	# Camera
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.look_at_from_position(Vector3(0.0, 4.3, 6.4), Vector3(0.0, 0.35, -0.1), Vector3.UP)
	root_node.add_child(cam)
	cam.current = true

	# Load & verify all 12 GLBs
	var ok := true
	for item in MODELS:
		var key: String = item[0]
		var pos: Vector3 = item[1]
		var path := "res://assets/models/%s.glb" % key
		var scene: PackedScene = load(path)
		if scene == null:
			printerr("FAIL: Could not load ", path)
			ok = false
			continue
		var inst := scene.instantiate()
		inst.position = pos
		root_node.add_child(inst)

		if key == "blk_bug":
			var body := inst.find_child("Body", true, false)
			if body == null or not (body is MeshInstance3D):
				printerr("FAIL: blk_bug missing MeshInstance3D 'Body'")
				ok = false
			else:
				print("VERIFIED: blk_bug has MeshInstance3D 'Body'")
		elif key == "bmb_commit":
			var body := inst.find_child("Body", true, false)
			var tip := inst.find_child("FuseTip", true, false)
			if body == null or not (body is MeshInstance3D):
				printerr("FAIL: bmb_commit missing MeshInstance3D 'Body'")
				ok = false
			else:
				var mat = body.get_active_material(0)
				if mat is StandardMaterial3D and mat.emission_enabled:
					print("VERIFIED: bmb_commit 'Body' has StandardMaterial3D with emission_enabled=true")
				else:
					printerr("FAIL: bmb_commit 'Body' material emission_enabled is NOT true: ", mat)
					ok = false
			if tip == null or not (tip is Node3D):
				printerr("FAIL: bmb_commit missing Node3D 'FuseTip'")
				ok = false
			else:
				print("VERIFIED: bmb_commit has Node3D 'FuseTip' at ", tip.position)

	if not ok:
		quit(1)
		return

	# Wait a few frames for Compatibility renderer to draw, then capture screenshot
	call_deferred("_capture_and_quit")

func _capture_and_quit() -> void:
	for _i in range(6):
		await process_frame
	var img := root.get_texture().get_image()
	var out_path := ProjectSettings.globalize_path("res://assets/_src/t11_props_lineup.png")
	var err := img.save_png(out_path)
	if err == OK:
		print("SAVED LINEUP SCREENSHOT: ", out_path, " (", img.get_width(), "x", img.get_height(), ")")
	else:
		printerr("FAIL: Could not save screenshot, err=", err)
	quit(0 if err == OK else 1)
