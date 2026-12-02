## Performans iz sürücüsü (T-32b). YALNIZCA web'de ve URL'de `?perf=1` varken etkin; aksi halde tüm çağrılar anında döner.
## Olayları `window.__perfEvents` dizisine {t: performance.now(), e: "ad", d: süre_ms?} olarak yazar;
## tools/perf_web.py bunu okuyup uzun kare (rAF/longtask) zaman çizelgesiyle eşleştirir. Autoload DEĞİL.
class_name PerfProbe
extends RefCounted

static var enabled := false
static var _checked := false
static var _sampler: Node = null


## Uzun karelerde bir önceki karenin script/fizik/render-CPU maliyetini yazar (stall'ın GDScript mi GL mi olduğunu ayırır).
class _FrameSampler extends Node:
	const LONG_MS := 80.0

	func _ready() -> void:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

	func _process(delta: float) -> void:
		if delta * 1000.0 < LONG_MS:
			return
		var vp := get_viewport().get_viewport_rid()
		PerfProbe.mark("long_frame delta=%.0fms prev_process=%.1fms prev_physics=%.1fms prev_render_cpu=%.1fms prev_render_gpu=%.1fms" % [
			delta * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(vp),
			RenderingServer.viewport_get_measured_render_time_gpu(vp)])


static func _check() -> void:
	_checked = true
	if OS.has_feature("web"):
		enabled = String(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('perf') || ''", true)) == "1"


static func _param(name: String) -> String:
	return String(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % name, true))


## DENEY (`?perf=1&warm=audio`): tüm sfx akışlarını -80 dB'de bir kez çalar. İlk-çalma takılmasını A/B ölçmek içindir;
## kalıcı çözüm Audio.prewarm() olarak şefe önerilir (bkz. docs/PERF.md).
static func _warm_audio() -> void:
	var t0 := Time.get_ticks_usec()
	var root := (Engine.get_main_loop() as SceneTree).root
	var dir := DirAccess.open("res://assets/audio/")
	if dir == null:
		return
	var n := 0
	for f in dir.get_files():
		var key := f.trim_suffix(".import").trim_suffix(".ogg")
		if not f.ends_with(".ogg") or not key.begins_with("sfx_"):
			continue
		var s: AudioStream = Audio._stream(key)
		if s == null:
			continue
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -80.0
		root.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)
		n += 1
	span("experiment_warm_audio n=%d" % n, t0)


## DENEY (`?perf=1&warm=draw`): geri sayım sırasında her efekt/model türünü GERÇEKTEN ekranda bir kez çizer
## (FxDirector işleyicileri + bomba modeli). İlk-çizim (shader/doku) maliyetini maç öncesine taşıyıp taşımadığını ölçer.
static func _warm_draw() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(0.3).timeout
	var t0 := Time.get_ticks_usec()
	var view := tree.root.find_child("*ArenaView*", true, false)
	if view == null:
		for c in tree.root.get_children():
			if c is ArenaView:
				view = c
		if view == null and tree.current_scene:
			view = tree.current_scene.find_child("*", true, false)
	var fx := tree.root.find_child("FxDirector", true, false)
	if fx == null or view == null:
		mark("experiment_warm_draw FAILED fx=%s view=%s" % [fx, view])
		return
	var cell := Vector2i(6, 5)
	var cells: Array = [cell, Vector2i(7, 5), Vector2i(5, 5), Vector2i(6, 4), Vector2i(6, 6)]
	fx.call("_on_explosion_started", -1, cell, cells)
	fx.call("_on_crate_destroyed", Vector2i(8, 5))
	fx.call("_on_powerup_spawned", Vector2i(4, 5), "range")
	fx.call("_on_player_eliminated", 0, Vector2i(6, 3), 1)
	fx.call("_on_round_ended", 0)
	for key in ["bmb_commit", "pwr_range", "pwr_batch", "pwr_cache", "pwr_push", "pwr_firewall", "pwr_deploy", "pwr_hotfix"]:
		var m := Assets.model(key)
		if m:
			view.add_child(m)
			m.global_position = GameState.cell_to_world(Vector2(6, 5)) + Vector3(0, 1.5, 0)
			tree.create_timer(0.6).timeout.connect(m.queue_free)
	span("experiment_warm_draw", t0)


## Maç sahnesi kurulurken bir kez çağrılır: GameState sinyallerini zaman damgasıyla kaydeder.
static func attach(state: GameState) -> void:
	if not _checked:
		_check()
	if not enabled:
		return
	mark("probe_attached")
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.node_removed.is_connected(_on_node_removed):
		tree.node_removed.connect(_on_node_removed)
	if _param("warm").contains("draw"):
		_warm_draw()
	if _param("warm").contains("audio"):
		_warm_audio()
	if _sampler == null or not is_instance_valid(_sampler):
		_sampler = _FrameSampler.new()
		_sampler.name = "PerfFrameSampler"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_sampler)
	state.round_started.connect(func(r: int) -> void: mark("round_started:%d" % r))
	state.round_ended.connect(func(w: int) -> void: mark("round_ended:%d" % w))
	state.bomb_placed.connect(func(_id: int, c: Vector2i, o: int, _f: float) -> void: mark("bomb_placed:p%d@%d,%d" % [o, c.x, c.y]))
	state.explosion_started.connect(func(_id: int, c: Vector2i, cells: Array) -> void: mark("explosion_started:%d,%d n=%d" % [c.x, c.y, cells.size()]))
	state.crate_destroyed.connect(func(c: Vector2i) -> void: mark("crate_destroyed:%d,%d" % [c.x, c.y]))
	state.powerup_spawned.connect(func(c: Vector2i, k: String) -> void: mark("powerup_spawned:%s@%d,%d" % [k, c.x, c.y]))
	state.powerup_collected.connect(func(_c: Vector2i, k: String, p: int) -> void: mark("powerup_collected:%s p%d" % [k, p]))
	state.powerup_destroyed.connect(func(_c: Vector2i, k: String) -> void: mark("powerup_destroyed:%s" % k))
	state.player_eliminated.connect(func(id: int, _c: Vector2i, by: int) -> void: mark("player_eliminated:p%d by %d" % [id, by]))
	state.sudden_death_started.connect(func() -> void: mark("sudden_death_started"))
	state.server_dropped.connect(func(c: Vector2i) -> void: mark("server_dropped:%d,%d" % [c.x, c.y]))


## vfx_* düğümlerinin ağaçtan çıkışı (queue_free): "ikinci takılma"nın ömür sonu temizliğine denk gelip gelmediğini görmek için.
static func _on_node_removed(n: Node) -> void:
	var nm := String(n.name)
	if nm.begins_with("vfx_") or nm.begins_with("@vfx_"):
		mark("node_removed:" + nm)


static func mark(event: String, duration_ms := -1.0) -> void:
	if not _checked:
		_check()
	if not enabled:
		return
	var d := "" if duration_ms < 0.0 else ",d:%.1f" % duration_ms
	JavaScriptBridge.eval("(window.__perfEvents=window.__perfEvents||[]).push({t:performance.now(),e:%s%s})" % [JSON.stringify(event), d], true)


## Süre ölçümlü olay (ilk yükleme gibi): başlangıcı `Time.get_ticks_usec()` ile al, bitince bunu çağır.
static func span(event: String, start_usec: int) -> void:
	if not enabled and _checked:
		return
	mark(event, (Time.get_ticks_usec() - start_usec) / 1000.0)
