## Dokunmatik metin girişi (v1.2). Godot'un web sanal klavyesi mobilde güvenilir değil (alan silinince yeniden
## yazılamıyordu); dokunmatik web'de LineEdit'e dokunmak web_shell.html'deki gerçek HTML <input> kutusunu açar.
## Masaüstünde ve web dışında LineEdit olduğu gibi çalışır.
class_name TextPrompt
extends RefCounted

## JS geri çağrısı çöp toplanmasın diye tutulur (aynı anda tek kutu açık olur).
static var _cb: JavaScriptObject = null


## Bu ortamda HTML giriş kutusu kullanılabilir mi (web + kabukta gdgTextInput var).
static func available() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("typeof window.gdgTextInput === 'function'", true))


## Dokunmatik düzende LineEdit'e dokunulunca HTML kutusunu açar. label: kutunun başlığı; kind: "text" | "url".
## Değer onaylanınca edit.text güncellenir, text_changed ve text_submitted yayınlanır (bağlı mantık aynen çalışır).
static func attach(edit: LineEdit, label: String, kind := "text") -> bool:
	if not available():
		return false
	edit.virtual_keyboard_enabled = false
	edit.clear_button_enabled = false   # silme HTML kutusunda (açılınca metin seçili gelir)
	edit.gui_input.connect(func(ev: InputEvent) -> void:
		var tapped := (ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and not (ev as InputEventMouseButton).pressed) \
			or (ev is InputEventScreenTouch and not (ev as InputEventScreenTouch).pressed)
		var accepted := ev.is_action_pressed("ui_accept")
		if tapped or accepted:
			edit.accept_event()
			open(edit, label, kind))
	return true


static func open(edit: LineEdit, label: String, kind := "text") -> void:
	if not available() or not is_instance_valid(edit):
		return
	var opts := {"label": label, "value": edit.text, "max": edit.max_length, "secret": edit.secret,
		"placeholder": edit.placeholder_text, "kind": kind}
	_cb = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var ok := args.size() > 1 and bool(args[1])
		if not ok or not is_instance_valid(edit):
			return
		var v := str(args[0])
		if edit.max_length > 0 and v.length() > edit.max_length:
			v = v.substr(0, edit.max_length)
		edit.text = v
		edit.caret_column = v.length()
		edit.text_changed.emit(v)
		edit.text_submitted.emit(v))
	var win := JavaScriptBridge.get_interface("window")
	if win:
		win.gdgTextInput(JSON.stringify(opts), _cb)


static var _share_cb: JavaScriptObject = null


## Davet linkini paylaşır: telefonda paylaş menüsü, değilse pano. on_result(r): "shared" | "copied" | "cancel" | "failed".
## "failed" olursa link seçili hâlde HTML kutusunda gösterilir (elle kopyalansın). Web dışında pano kullanılır.
static func share_link(url: String, on_result: Callable) -> void:
	if not OS.has_feature("web"):
		DisplayServer.clipboard_set(url)
		on_result.call("copied")
		return
	if not bool(JavaScriptBridge.eval("typeof window.gdgShareLink === 'function'", true)):
		JavaScriptBridge.eval("if (navigator.clipboard) navigator.clipboard.writeText(%s);" % JSON.stringify(url), true)
		on_result.call("copied")
		return
	_share_cb = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var r := str(args[0]) if args.size() > 0 else "failed"
		if r == "failed" and available():
			var opts := {"label": "Davet linki: kopyala ve arkadaşına gönder", "value": url, "max": 0, "secret": false, "kind": "url"}
			_cb = JavaScriptBridge.create_callback(func(_a: Array) -> void: pass)
			JavaScriptBridge.get_interface("window").gdgTextInput(JSON.stringify(opts), _cb)
		on_result.call(r))
	JavaScriptBridge.get_interface("window").gdgShareLink(url, _share_cb)
