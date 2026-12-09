## Sürekli efekt (T-21d): Firewall kalkanı — fasetli yarı saydam Fresnel kabuk.
## Paylaşılan statik önbellek + instance uniform + prewarm(). ASSET_SPEC §6: play(ctx), stop().
extends Node3D

const SHADER := preload("res://assets/vfx/shield_fresnel.gdshader")

static var _initialized := false
static var _shell_mesh: SphereMesh
static var _mat_cache: Dictionary = {}

var _shell: MeshInstance3D
var _stopping := false
var _reduced := false


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 0.64
	_shell_mesh.height = 1.28
	_shell_mesh.radial_segments = 8
	_shell_mesh.rings = 4


static func _get_mat(col: Color) -> ShaderMaterial:
	var c := col.lerp(Color("#8AB4F8"), 0.35)
	var key := c.to_html(false)
	if not _mat_cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("shield_color", c)
		m.set_shader_parameter("rim_power", 2.2)
		_mat_cache[key] = m
	return _mat_cache[key]


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var mi := MeshInstance3D.new()
	mi.mesh = _shell_mesh
	mi.material_override = _get_mat(Color("#4285F4"))
	mi.set_instance_shader_parameter("alpha_mult", 0.85)
	mi.set_instance_shader_parameter("pulse_speed", 3.0)
	holder.add_child(mi)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var col: Color = ctx.get("color", Color("#4285F4"))
	_reduced = bool(ctx.get("reduced", false))

	_shell = MeshInstance3D.new()
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.mesh = _shell_mesh
	_shell.material_override = _get_mat(col)
	_shell.position.y = 0.56
	_shell.set_instance_shader_parameter("alpha_mult", 0.65 if _reduced else 0.90)
	_shell.set_instance_shader_parameter("pulse_speed", 0.0 if _reduced else 3.2)
	add_child(_shell)

	_shell.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(_shell, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _shell and not _stopping and not _reduced:
		_shell.rotate_y(delta * 0.85)


func stop() -> void:
	if _stopping:
		return
	_stopping = true
	if _shell == null:
		queue_free()
		return
	# Kalkan kırılma anında belirgin enerji halkası + parlak genişleme
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.56
	torus.rings = 14
	torus.ring_segments = 6
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.55, 0.85, 1.0, 0.95)
	ring.material_override = rmat
	ring.position.y = 0.52
	ring.scale = Vector3.ONE * 0.5
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_shell, "scale", Vector3.ONE * 1.65, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		if is_instance_valid(_shell):
			_shell.set_instance_shader_parameter("alpha_mult", v)
	, 1.2, 0.0, 0.24)
	tw.tween_property(ring, "scale", Vector3(2.2, 0.4, 2.2), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(queue_free)
