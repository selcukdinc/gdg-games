## Yılbaşı arenası ortam efekti: yumuşak yağan kar parçacıkları (WebGL2 dostu CPUParticles3D).
extends Node3D


func _ready() -> void:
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
