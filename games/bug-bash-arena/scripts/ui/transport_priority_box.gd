## Sıralı bağlantı önceliği seçicisi: LAN, P2P ve Cloudflare (Sunucu).
## Lobi kurucusu her taşımayı bağımsız açıp kapatabilir (en az biri açık kalır) ve ↑/↓ ile öncelik sırasını değiştirebilir.
class_name TransportPriorityBox
extends VBoxContainer

signal order_changed(order: Array)

var _items: Array = []   # [{id: String, enabled: bool}]
var _touch := false
var _compact := false
var _summary_lbl: Label
var _rows_box: VBoxContainer


func setup(initial_order: Array = NetProtocol.DEFAULT_TRANSPORT_ORDER, touch := false, compact := false) -> void:
	_touch = touch
	_compact = compact
	add_theme_constant_override("separation", 6 if touch else 4)
	_summary_lbl = Label.new()
	_summary_lbl.name = "TransportSummary"
	_summary_lbl.add_theme_font_size_override("font_size", 17 if touch else (14 if compact else 16))
	_summary_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.98))
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_summary_lbl)

	_rows_box = VBoxContainer.new()
	_rows_box.name = "TransportRows"
	_rows_box.add_theme_constant_override("separation", 6 if touch else 4)
	add_child(_rows_box)

	set_order(initial_order, false)


func set_order(order: Array, emit_sig := false) -> void:
	var norm := NetProtocol.normalize_transport_order(order)
	_items.clear()
	for m in norm:
		_items.append({"id": str(m), "enabled": true})
	for m in NetProtocol.VALID_TRANSPORTS:
		if not norm.has(m):
			_items.append({"id": str(m), "enabled": false})
	_rebuild()
	if emit_sig:
		order_changed.emit(get_order())


func get_order() -> Array:
	var out: Array = []
	for it: Dictionary in _items:
		if bool(it["enabled"]):
			out.append(str(it["id"]))
	if out.is_empty():
		return NetProtocol.DEFAULT_TRANSPORT_ORDER.duplicate()
	return out


func set_layout_mode(touch: bool, compact: bool) -> void:
	if _touch == touch and _compact == compact:
		return
	_touch = touch
	_compact = compact
	if _summary_lbl != null:
		_summary_lbl.add_theme_font_size_override("font_size", 17 if _touch else (14 if _compact else 16))
	_rebuild()


func _enabled_count() -> int:
	var n := 0
	for it: Dictionary in _items:
		if bool(it["enabled"]):
			n += 1
	return n


func _toggle_item(idx: int) -> void:
	if idx < 0 or idx >= _items.size():
		return
	var cur := bool(_items[idx]["enabled"])
	if cur and _enabled_count() <= 1:
		return   # En az bir taşıma açık kalmalı
	_items[idx]["enabled"] = not cur
	_rebuild()
	order_changed.emit(get_order())


func _move_item(idx: int, delta: int) -> void:
	var dst := idx + delta
	if idx < 0 or idx >= _items.size() or dst < 0 or dst >= _items.size():
		return
	var tmp: Dictionary = _items[idx]
	_items[idx] = _items[dst]
	_items[dst] = tmp
	_rebuild()
	order_changed.emit(get_order())


func _rebuild() -> void:
	if _rows_box == null or _summary_lbl == null:
		return
	var active := get_order()
	_summary_lbl.text = "Bağlantı önceliği: " + NetProtocol.format_transport_order(active)
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()

	var row_h := 48.0 if _touch else (32.0 if _compact else 36.0)
	var btn_w := 48.0 if _touch else 36.0
	var font_sz := 16 if _touch else (14 if _compact else 15)
	var en_count := _enabled_count()
	var prio_num := 0
	var pad_x := 10 if (_touch or _compact) else 14
	var pad_y := 6 if (_touch or _compact) else 6
	var sb_norm := UiKit.box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 10, pad_x, pad_y)
	var sb_hov := UiKit.box_style(Color(0.21, 0.26, 0.37, 0.98), Color(0.45, 0.62, 0.95, 0.95), 2, 10, pad_x, pad_y)
	var sb_dis := UiKit.box_style(Color(0.10, 0.12, 0.17, 0.75), Color(0.22, 0.25, 0.32, 0.5), 1, 10, pad_x, pad_y)
	var sb_arrow := UiKit.box_style(Color(0.17, 0.21, 0.31, 0.96), Color(0.36, 0.44, 0.60, 0.8), 2, 10, 6, pad_y)

	for i in _items.size():
		var it: Dictionary = _items[i]
		var tid := str(it["id"])
		var on := bool(it["enabled"])
		if on:
			prio_num += 1

		var row := HBoxContainer.new()
		row.name = "TransportRow_%s" % tid
		row.add_theme_constant_override("separation", 6)
		_rows_box.add_child(row)

		var chk := CheckButton.new()
		chk.name = "Toggle_%s" % tid
		var desc := str(NetProtocol.TRANSPORT_LABELS.get(tid, tid)) if (_touch or _compact) else str(NetProtocol.TRANSPORT_DESCRIPTIONS.get(tid, tid))
		chk.text = ("%d. %s" % [prio_num, desc]) if on else ("— %s" % desc)
		chk.tooltip_text = str(NetProtocol.TRANSPORT_DESCRIPTIONS.get(tid, tid))
		chk.button_pressed = on
		chk.disabled = on and en_count <= 1
		chk.clip_text = true
		chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chk.custom_minimum_size = Vector2(0, row_h)
		chk.add_theme_font_size_override("font_size", font_sz)
		chk.add_theme_stylebox_override("normal", sb_norm)
		chk.add_theme_stylebox_override("hover", sb_hov)
		chk.add_theme_stylebox_override("pressed", sb_norm)
		chk.add_theme_stylebox_override("disabled", sb_dis)
		chk.focus_entered.connect(Audio.ui_move)
		chk.pressed.connect(_toggle_item.bind(i))
		row.add_child(chk)

		var up_btn := Button.new()
		up_btn.name = "Up_%s" % tid
		up_btn.text = "↑"
		up_btn.tooltip_text = "Önceliği yükselt"
		up_btn.disabled = (i == 0)
		up_btn.custom_minimum_size = Vector2(btn_w, row_h)
		up_btn.add_theme_font_size_override("font_size", font_sz)
		up_btn.add_theme_stylebox_override("normal", sb_arrow)
		up_btn.add_theme_stylebox_override("hover", sb_hov)
		up_btn.add_theme_stylebox_override("disabled", sb_dis)
		up_btn.focus_entered.connect(Audio.ui_move)
		up_btn.pressed.connect(_move_item.bind(i, -1))
		row.add_child(up_btn)

		var dn_btn := Button.new()
		dn_btn.name = "Down_%s" % tid
		dn_btn.text = "↓"
		dn_btn.tooltip_text = "Önceliği düşür"
		dn_btn.disabled = (i == _items.size() - 1)
		dn_btn.custom_minimum_size = Vector2(btn_w, row_h)
		dn_btn.add_theme_font_size_override("font_size", font_sz)
		dn_btn.add_theme_stylebox_override("normal", sb_arrow)
		dn_btn.add_theme_stylebox_override("hover", sb_hov)
		dn_btn.add_theme_stylebox_override("disabled", sb_dis)
		dn_btn.focus_entered.connect(Audio.ui_move)
		dn_btn.pressed.connect(_move_item.bind(i, 1))
		row.add_child(dn_btn)
