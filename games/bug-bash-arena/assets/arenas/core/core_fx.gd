## Magma Çekirdeği ortam efekti: yükselen kor kıvılcımları (WebGL2 dostu CPUParticles3D).
extends Node3D


func _ready() -> void:
	_soften_glare(get_parent())
	if Settings.reduced_fx:
		return
	var embers := CPUParticles3D.new()
	embers.name = "MagmaEmbers"
	embers.amount = 36
	embers.lifetime = 3.2
	embers.preprocess = 1.5
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(10.0, 0.2, 8.0)
	embers.position = Vector3(0.0, -0.4, 0.0)
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 22.0
	embers.gravity = Vector3(0.0, 0.25, 0.0)
	embers.initial_velocity_min = 0.9
	embers.initial_velocity_max = 1.8
	var spark := SphereMesh.new()
	spark.radius = 0.055
	spark.height = 0.11
	spark.radial_segments = 5
	spark.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.86, 0.42, 0.18, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.material = mat
	embers.mesh = spark
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(embers)


func _soften_glare(root: Node) -> void:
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
						if sm.emission_enabled:
							sm.emission_energy_multiplier = minf(sm.emission_energy_multiplier * 0.22, 0.38)
							var em := sm.emission
							em.s = minf(em.s, 0.60)
							em.v = minf(em.v, 0.56)
							sm.emission = em
						# Cırt turuncu/kırmızı/sarı lav ve uyarı yüzeylerini koyu volkanik kor tonlarına çek
						var col := sm.albedo_color
						if col.r > 0.35 and col.r > col.b * 1.25:
							col.s = minf(col.s, 0.52)
							col.v = minf(col.v, 0.46)
							sm.albedo_color = col
						sm.roughness = maxf(sm.roughness, 0.72)
						mi.set_surface_override_material(s, sm)
		_soften_glare(ch)
