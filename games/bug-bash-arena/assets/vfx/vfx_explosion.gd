## Tek seferlik efekt (T-21d performans revizyonu):
## - Tüm materyal/mesh/gradient/curve kaynakları statik önbellekte paylaşılır (play() sıfır materyal ayırır)
## - Dinamik OmniLight3D kaldırıldı (Compatibility/WebGL2 shader yeniden derleme takılması yok); yerine emissive zemin flaşı
## - static func prewarm(parent: Node3D) -> void ile ilk çizim shader ısındırması
## ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_STREAK := preload("res://assets/vfx/tex/spr_flame_streak.png")
const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")
const SHADER_RIBBON := preload("res://assets/vfx/flame_ribbon.gdshader")

static var _initialized := false
static var _ribbon_mat: ShaderMaterial
static var _puff_mesh: SphereMesh
static var _arm_puff_mat: StandardMaterial3D
static var _center_puff_mat: StandardMaterial3D
static var _core_quad: QuadMesh
static var _ground_quad: QuadMesh
static var _smoke_mesh: SphereMesh
static var _smoke_grad: Gradient
static var _smoke_curve: Curve
static var _q_horiz_cache: Dictionary = {}
static var _q_vert_cache: Dictionary = {}


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = SHADER_RIBBON
	_ribbon_mat.set_shader_parameter("flame_tex", TEX_STREAK)

	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 0.35
	_puff_mesh.height = 0.62
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4

	_arm_puff_mat = StandardMaterial3D.new()
	_arm_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arm_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arm_puff_mat.albedo_color = Color(1.0, 0.45, 0.08, 0.90)

	_center_puff_mat = StandardMaterial3D.new()
	_center_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_center_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_center_puff_mat.albedo_color = Color(1.0, 0.92, 0.58, 0.96)

	_core_quad = QuadMesh.new()
	_core_quad.size = Vector2(0.82, 0.82)
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	cmat.albedo_texture = TEX_GLOW
	cmat.albedo_color = Color("#FFF7D6")
	_core_quad.material = cmat

	_ground_quad = QuadMesh.new()
	_ground_quad.size = Vector2(2.8, 2.8)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.albedo_texture = TEX_GLOW
	gmat.albedo_color = Color(1.0, 0.48, 0.10, 0.55)
	_ground_quad.material = gmat

	_smoke_mesh = SphereMesh.new()
	_smoke_mesh.radius = 0.25
	_smoke_mesh.height = 0.50
	_smoke_mesh.radial_segments = 8
	_smoke_mesh.rings = 4
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.vertex_color_use_as_albedo = true
	_smoke_mesh.material = smat

	_smoke_grad = Gradient.new()
	_smoke_grad.set_color(0, Color(1.0, 0.48, 0.10, 0.86))
	_smoke_grad.add_point(0.24, Color(0.86, 0.24, 0.12, 0.80))
	_smoke_grad.add_point(0.52, Color(0.30, 0.32, 0.36, 0.70))
	_smoke_grad.set_color(1, Color(0.18, 0.20, 0.24, 0.0))

	_smoke_curve = Curve.new()
	_smoke_curve.add_point(Vector2(0.0, 0.42))
	_smoke_curve.add_point(Vector2(0.42, 1.15))
	_smoke_curve.add_point(Vector2(1.0, 0.38))


static func _get_ribbon_quads(len_key: int, total_len: float) -> Array:
	if not _q_horiz_cache.has(len_key):
		var qh := QuadMesh.new()
		qh.size = Vector2(total_len, 1.05)
		qh.material = _ribbon_mat
		_q_horiz_cache[len_key] = qh
		var qv := QuadMesh.new()
		qv.size = Vector2(total_len, 0.85)
		qv.material = _ribbon_mat
		_q_vert_cache[len_key] = qv
	return [_q_horiz_cache[len_key], _q_vert_cache[len_key]]


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var qs := _get_ribbon_quads(16, 1.56)
	var m_rib := MeshInstance3D.new()
	m_rib.mesh = qs[0]
	m_rib.set_instance_shader_parameter("dissolve", 0.0)
	holder.add_child(m_rib)

	for mat in [_arm_puff_mat, _center_puff_mat]:
		var mp := MeshInstance3D.new()
		mp.mesh = _puff_mesh
		mp.material_override = mat
		holder.add_child(mp)

	for qm in [_core_quad, _ground_quad, _smoke_mesh]:
		var mq := MeshInstance3D.new()
		mq.mesh = qm
		holder.add_child(mq)

	var sm := CPUParticles3D.new()
	sm.one_shot = true
	sm.amount = 1
	sm.lifetime = 0.05
	sm.mesh = _smoke_mesh
	sm.color_ramp = _smoke_grad
	sm.emitting = true
	holder.add_child(sm)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var cells: Array = ctx.get("cells", [])
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	if cells.is_empty():
		cells = [center]

	# 1) 4 yön kolunun uzunluğunu (+X, -X, +Z, -Z) ctx.cells'ten hesapla
	var arm_dirs := [
		Vector3(1, 0, 0),
		Vector3(-1, 0, 0),
		Vector3(0, 0, 1),
		Vector3(0, 0, -1),
	]
	var arm_lens := [0.0, 0.0, 0.0, 0.0]
	for p_var in cells:
		var d: Vector3 = p_var - center
		if d.x > 0.25 and absf(d.z) < 0.45:
			arm_lens[0] = maxf(arm_lens[0], d.x)
		elif d.x < -0.25 and absf(d.z) < 0.45:
			arm_lens[1] = maxf(arm_lens[1], -d.x)
		elif d.z > 0.25 and absf(d.x) < 0.45:
			arm_lens[2] = maxf(arm_lens[2], d.z)
		elif d.z < -0.25 and absf(d.x) < 0.45:
			arm_lens[3] = maxf(arm_lens[3], -d.z)

	# 2) Paylaşılan shader materyali + per-instance uniform ile akan alev şeritleri (0.50 sn)
	var arm_pivots: Array[Node3D] = []
	var ribbon_meshes: Array[MeshInstance3D] = []
	var fspeed := 1.6 if reduced else 2.8   # azaltılmış varyantta da alev akar (donuk şerit "garip" görünüyordu, T-61)
	var fintens := 1.15 if reduced else 1.35

	for i in range(4):
		var dist: float = arm_lens[i]
		if dist <= 0.05:
			continue
		var total_len := dist + 0.56
		var len_key := roundi(total_len * 10.0)
		var quads := _get_ribbon_quads(len_key, total_len)

		var dir: Vector3 = arm_dirs[i]
		var pivot := Node3D.new()
		pivot.position = center + Vector3(0.0, 0.34, 0.0)
		pivot.rotation.y = atan2(-dir.z, dir.x)
		pivot.scale = Vector3(0.15, 0.9, 0.9)
		add_child(pivot)

		var mh := MeshInstance3D.new()
		mh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mh.mesh = quads[0]
		mh.position = Vector3(total_len * 0.5, 0.0, 0.0)
		mh.rotation_degrees.x = -90.0
		mh.set_instance_shader_parameter("flow_speed", fspeed)
		mh.set_instance_shader_parameter("intensity", fintens)
		mh.set_instance_shader_parameter("dissolve", 0.0)
		pivot.add_child(mh)

		var mv := MeshInstance3D.new()
		mv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mv.mesh = quads[1]
		mv.position = Vector3(total_len * 0.5, 0.12, 0.0)
		mv.set_instance_shader_parameter("flow_speed", fspeed)
		mv.set_instance_shader_parameter("intensity", fintens)
		mv.set_instance_shader_parameter("dissolve", 0.0)
		pivot.add_child(mv)

		arm_pivots.append(pivot)
		ribbon_meshes.append(mh)
		ribbon_meshes.append(mv)

	var rtw := create_tween()
	rtw.set_parallel(true)
	for piv in arm_pivots:
		rtw.tween_property(piv, "scale", Vector3.ONE, 0.07).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	rtw.tween_method(func(v: float):
		for rm in ribbon_meshes:
			if is_instance_valid(rm):
				rm.set_instance_shader_parameter("dissolve", v)
	, 0.0, 1.0, 0.16).set_delay(0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rtw.chain().tween_callback(func():
		for piv in arm_pivots:
			if is_instance_valid(piv):
				piv.visible = false
	)

	# 3) Her ateş hücresinde kısa ömürlü alev pufu (paylaşılan materyal + MeshInstance3D.transparency)
	var puffs: Array[MeshInstance3D] = []
	for p_var in cells:
		var p: Vector3 = p_var
		var is_center := p.distance_squared_to(center) < 0.04
		var puff := MeshInstance3D.new()
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.mesh = _puff_mesh
		puff.material_override = _center_puff_mat if is_center else _arm_puff_mat
		puff.position = p + Vector3(0.0, 0.36 if is_center else 0.30, 0.0)
		puff.scale = Vector3.ONE * 0.25
		add_child(puff)
		puffs.append(puff)

	var ptw := create_tween()
	ptw.set_parallel(true)
	for puff in puffs:
		var is_c := puff.material_override == _center_puff_mat
		var peak := Vector3(1.18, 1.05, 1.18) if is_c else Vector3(1.02, 0.82, 1.02)
		ptw.tween_property(puff, "scale", peak, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.tween_property(puff, "position:y", puff.position.y + 0.14, 0.48)
		ptw.tween_property(puff, "scale", Vector3.ONE * 0.06, 0.16).set_delay(0.34).set_trans(Tween.TRANS_QUAD)
		ptw.tween_property(puff, "transparency", 1.0, 0.15).set_delay(0.34)
	ptw.chain().tween_callback(func():
		for puff in puffs:
			if is_instance_valid(puff):
				puff.visible = false
	)

	# 4) Dinamik OmniLight3D YOK — yerine kompakt additive çekirdek + emissive zemin flaşı (< 0.10 sn; reduced'da kapalı)
	if not reduced:
		var core_flash := MeshInstance3D.new()
		core_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_flash.mesh = _core_quad
		core_flash.position = center + Vector3(0.0, 0.46, 0.0)
		add_child(core_flash)

		var g_flash := MeshInstance3D.new()
		g_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_flash.mesh = _ground_quad
		g_flash.position = center + Vector3(0.0, 0.06, 0.0)
		g_flash.rotation_degrees.x = -90.0
		add_child(g_flash)

		var ctw := create_tween()
		ctw.set_parallel(true)
		ctw.tween_property(core_flash, "scale", Vector3.ONE * 1.05, 0.03)
		ctw.tween_property(core_flash, "transparency", 1.0, 0.06).set_delay(0.025)
		ctw.tween_property(g_flash, "transparency", 1.0, 0.09)
		ctw.chain().tween_callback(func():
			if is_instance_valid(core_flash):
				core_flash.queue_free()
			if is_instance_valid(g_flash):
				g_flash.queue_free()
		)

	# 5) Turuncu -> kırmızı -> koyu duman bulutu (paylaşılan mesh/gradient/curve; <= 44 normal / <= 16 reduced)
	var max_total := 16 if reduced else 44
	var sample_step := maxi(1, int(ceil(float(cells.size()) / 7.0)))
	var smoke_pts: Array[Vector3] = []
	for i in range(0, cells.size(), sample_step):
		smoke_pts.append(cells[i])
	var per_pt := maxi(2, int(max_total / maxi(1, smoke_pts.size())))

	for sp in smoke_pts:
		var smoke := CPUParticles3D.new()
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.position = sp + Vector3(0.0, 0.32, 0.0)
		smoke.one_shot = true
		smoke.explosiveness = 0.82
		smoke.amount = per_pt
		smoke.lifetime = 1.0
		smoke.randomness = 0.25
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.24
		smoke.direction = Vector3(0.0, 1.0, 0.0)
		smoke.spread = 52.0
		smoke.initial_velocity_min = 0.85
		smoke.initial_velocity_max = 1.9
		smoke.gravity = Vector3(0.0, 0.45, 0.0)
		smoke.damping_min = 1.3
		smoke.damping_max = 1.9
		smoke.mesh = _smoke_mesh
		smoke.color_ramp = _smoke_grad
		smoke.scale_amount_curve = _smoke_curve
		smoke.emitting = true
		add_child(smoke)

	get_tree().create_timer(1.30).timeout.connect(queue_free)
