## Yılbaşı arenası ortam efekti: yumuşak yağan kar parçacıkları (WebGL2 dostu CPUParticles3D).
extends Node3D


func _ready() -> void:
	_soften_reds(get_parent())
	if Settings.reduced_fx:
		return
	var snow := CPUParticles3D.new()
	snow.name = "Snowfall"
	snow.amount = 48
	snow.lifetime = 4.5
	snow.preprocess = 2.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(10.5, 0.5, 8.5)
	snow.position = Vector3(0.0, 9.5, 0.0)
	snow.direction = Vector3(0.15, -1.0, 0.08)
	snow.spread = 14.0
	snow.gravity = Vector3(0.0, -0.35, 0.0)
	snow.initial_velocity_min = 1.4
	snow.initial_velocity_max = 2.4
	var flake := SphereMesh.new()
	flake.radius = 0.065
	flake.height = 0.13
	flake.radial_segments = 6
	flake.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.98, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = mat
	snow.mesh = flake
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(snow)


## Yılbaşı dekorundaki cırt kırmızı ve aşırı parlak süs emisyonlarını sıcak, mat yılbaşı tonlarına yumuşatır.
func _soften_reds(root: Node) -> void:
	if root == null:
		return
	for ch in root.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			var mesh := mi.mesh
			if mesh != null:
				for s in mesh.get_surface_count():
					var mat := mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						var col := sm.albedo_color
						var is_red := col.r > 0.42 and col.r > col.g * 1.4 and col.r > col.b * 1.4
						if is_red:
							col.s = minf(col.s, 0.54)
							col.v = minf(col.v, 0.54)
							sm.albedo_color = col
							if sm.emission_enabled:
								var em := sm.emission
								em.s = minf(em.s, 0.48)
								em.v = minf(em.v, 0.45)
								sm.emission = em
								sm.emission_energy_multiplier = minf(sm.emission_energy_multiplier * 0.18, 0.12)
							sm.roughness = maxf(sm.roughness, 0.64)
							mi.set_surface_override_material(s, sm)
						elif sm.emission_enabled and sm.emission_energy_multiplier > 0.45:
							sm.emission_energy_multiplier = minf(sm.emission_energy_multiplier * 0.48, 0.72)
							mi.set_surface_override_material(s, sm)
		_soften_reds(ch)
