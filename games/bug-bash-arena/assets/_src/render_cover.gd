## T-62b Sinematik vitrin kapağı 3D sahne render betiği (Godot 4 Compatibility).
## Düşük kamera açısı, 4 robot yüz yüze (Dash + Android önde, Kırmızı + Sarı arkada),
## ön planda fitili yanmak üzere olan bomba, dramatik kontra ışık & koyu sinematik atmosfer.
## Kullanım:
##   godot --path games/bug-bash-arena --rendering-method gl_compatibility --resolution 1920x1080 \
##         --script assets/_src/render_cover.gd
extends SceneTree

var _frames := 0
var _props: Node3D
var _out_path := "/tmp/t62b_raw_1920.png"


func _tune_arena_cinematic(node: Node) -> void:
	if node is DirectionalLight3D:
		var dl := node as DirectionalLight3D
		dl.light_energy = 0.16
		dl.light_color = Color("#5C85D6")
	elif node is OmniLight3D:
		var ol := node as OmniLight3D
		ol.light_energy *= 0.35
	elif node is WorldEnvironment:
		var we := node as WorldEnvironment
		if we.environment:
			var env := we.environment.duplicate() as Environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color("#050811")
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color("#111B33")
			env.ambient_light_energy = 0.30
			env.fog_enabled = true
			env.fog_light_color = Color("#070C1A")
			env.fog_density = 0.055
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
			env.tonemap_exposure = 1.05
			we.environment = env
	for ch in node.get_children():
		_tune_arena_cinematic(ch)


func _init() -> void:
	var arena_sc := load("res://assets/arenas/arn_lab.tscn") as PackedScene
	var arena := arena_sc.instantiate() as Node3D
	root.add_child(arena)
	_tune_arena_cinematic(arena)

	_props = Node3D.new()
	_props.name = "CinematicProps"
	root.add_child(_props)

	var sc_border := load("res://assets/models/blk_border.glb") as PackedScene
	var sc_wall := load("res://assets/models/blk_wall.glb") as PackedScene
	var sc_bug := load("res://assets/models/blk_bug.glb") as PackedScene
	var sc_bomb := load("res://assets/models/bmb_commit.glb") as PackedScene

	# Arena arka ve yan sınırları (derinlik ve sinematik siluet)
	for gx in range(13):
		var b := sc_border.instantiate() as Node3D
		b.position = Vector3(gx - 6.0, 0.0, -5.0)
		_props.add_child(b)
	for gy in range(1, 10):
		for gx in [0, 12]:
			var b := sc_border.instantiate() as Node3D
			b.position = Vector3(gx - 6.0, 0.0, gy - 5.0)
			_props.add_child(b)

	# Arka planda derinlik veren duvarlar ve bug kasaları
	for wc in [
		Vector2i(-5, -3), Vector2i(-3, -4), Vector2i(3, -4), Vector2i(5, -3),
		Vector2i(-5, -1), Vector2i(5, -1),
	]:
		var w := sc_wall.instantiate() as Node3D
		w.position = Vector3(float(wc.x), 0.0, float(wc.y))
		_props.add_child(w)

	for cc in [
		Vector2i(-4, -3), Vector2i(0, -4), Vector2i(4, -3),
		Vector2i(-4, 0), Vector2i(4, 0),
	]:
		var c := sc_bug.instantiate() as Node3D
		c.position = Vector3(float(cc.x), 0.0, float(cc.y))
		_props.add_child(c)

	# 4 robot yüz yüze rekabet pozu (standoff):
	# Ön sol: Dash (chr_blue) -> Android'e ve bombaya kilitlenmiş
	# Ön sağ: Android (chr_green) -> Dash'e ve bombaya kilitlenmiş
	# Arka sol: Kırmızı (<) -> rakibe dönük, gerilimli
	# Arka sağ: Sarı (>) -> rakibe dönük, gerilimli
	var heroes := [
		{"key": "chr_blue", "pos": Vector3(-1.82, 0.0, 1.30), "yaw": 62.0, "scale": 1.38, "anim": "walk", "seek": 0.14},
		{"key": "chr_green", "pos": Vector3(1.82, 0.0, 1.30), "yaw": -62.0, "scale": 1.38, "anim": "walk", "seek": 0.34},
		{"key": "chr_red", "pos": Vector3(-1.22, 0.0, -1.05), "yaw": 40.0, "scale": 1.24, "anim": "walk", "seek": 0.28},
		{"key": "chr_yellow", "pos": Vector3(1.22, 0.0, -1.05), "yaw": -40.0, "scale": 1.24, "anim": "walk", "seek": 0.08},
	]
	for h in heroes:
		var ch := (load("res://assets/models/" + h["key"] + ".glb") as PackedScene).instantiate() as Node3D
		ch.position = h["pos"]
		ch.rotation_degrees = Vector3(0.0, h["yaw"], 0.0)
		ch.scale = Vector3.ONE * float(h["scale"])
		_props.add_child(ch)
		var ap := ch.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap and ap.has_animation(h["anim"]):
			ap.play(h["anim"])
			ap.seek(h["seek"], true)
			ap.pause()

	# ÖN PLAN ODAK: Fitili yanmak üzere olan büyük bomba (patlamadan hemen önceki an!)
	var bomb := sc_bomb.instantiate() as Node3D
	bomb.position = Vector3(0.0, 0.0, 2.72)
	bomb.rotation_degrees = Vector3(0.0, 14.0, 0.0)
	bomb.scale = Vector3.ONE * 1.28
	_props.add_child(bomb)

	# Fitil ucunda küçük beyaz-sıcak kor (optik kıvılcım ve ışık patlaması compose_cover.py'de eklenecek)
	var tip := bomb.get_node_or_null("FuseTip") as Node3D
	if tip:
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.albedo_color = Color("#FFFBE6")
		var spark_mesh := SphereMesh.new()
		spark_mesh.radius = 0.045
		spark_mesh.height = 0.09
		spark_mesh.material = spark_mat
		var sp := MeshInstance3D.new()
		sp.mesh = spark_mesh
		tip.add_child(sp)

	# Dramatik sinematik ışıklandırma (chiaroscuro + renkli kontra ışıklar):
	# 1) Bomba fitilinden yükselen sıcak turuncu-amber alt-ışık (4 robotun yüzlerini aydınlatır)
	var bomb_light := OmniLight3D.new()
	bomb_light.position = Vector3(0.0, 1.05, 2.35)
	bomb_light.light_color = Color("#FF7315")
	bomb_light.light_energy = 5.2
	bomb_light.omni_range = 7.2
	bomb_light.omni_attenuation = 1.65
	bomb_light.shadow_enabled = true
	_props.add_child(bomb_light)

	# 2) Dash (sol) arkası keskin mavi-camgöbeği kontra ışık (rim light)
	var rim_blue := OmniLight3D.new()
	rim_blue.position = Vector3(-3.35, 2.05, 0.15)
	rim_blue.light_color = Color("#2498FF")
	rim_blue.light_energy = 5.8
	rim_blue.omni_range = 6.2
	rim_blue.omni_attenuation = 1.5
	_props.add_child(rim_blue)

	# 3) Android (sağ) arkası keskin zümrüt-yeşil kontra ışık (rim light)
	var rim_green := OmniLight3D.new()
	rim_green.position = Vector3(3.35, 2.05, 0.15)
	rim_green.light_color = Color("#22E574")
	rim_green.light_energy = 5.8
	rim_green.omni_range = 6.2
	rim_green.omni_attenuation = 1.5
	_props.add_child(rim_green)

	# 4) Arka Kırmızı ve Sarı için derin kırmızı & altın arka siluet ışıkları
	var rim_back_red := OmniLight3D.new()
	rim_back_red.position = Vector3(-2.15, 2.1, -2.55)
	rim_back_red.light_color = Color("#FF3B30")
	rim_back_red.light_energy = 5.0
	rim_back_red.omni_range = 5.8
	rim_back_red.omni_attenuation = 1.5
	_props.add_child(rim_back_red)

	var rim_back_yellow := OmniLight3D.new()
	rim_back_yellow.position = Vector3(2.15, 2.1, -2.55)
	rim_back_yellow.light_color = Color("#FFCC00")
	rim_back_yellow.light_energy = 5.0
	rim_back_yellow.omni_range = 5.8
	rim_back_yellow.omni_attenuation = 1.5
	_props.add_child(rim_back_yellow)

	# 5) Kontrollü soğuk ön dolgu ışığı (yüz detayları net kalsın ama karanlık atmosfer korunsun)
	var key_fill := DirectionalLight3D.new()
	key_fill.light_color = Color("#B8D4FF")
	key_fill.light_energy = 0.24
	key_fill.shadow_enabled = false
	key_fill.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_props.add_child(key_fill)

	# Alçak sinematik kamera açısı: bombanın arkasından hafif yukarı bakarak
	# 4 robotu heybetli, gerilimli ve derinlikli kadrajlar.
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.current = true
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.38, 5.65), Vector3(0.0, 1.05, -0.45), Vector3.UP)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 8:
		var img := root.get_texture().get_image()
		var err := img.save_png(_out_path)
		print("SAVED_CINEMATIC_RAW err=", err, " path=", _out_path, " size=", img.get_size())
		return true
	return false
