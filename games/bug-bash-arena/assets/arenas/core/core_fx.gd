## Magma Çekirdeği ortam efekti: yükselen kor kıvılcımları (WebGL2 dostu CPUParticles3D).
extends Node3D


func _ready() -> void:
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
	mat.albedo_color = Color(1.0, 0.52, 0.12, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.material = mat
	embers.mesh = spark
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(embers)
