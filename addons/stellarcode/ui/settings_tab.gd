@tool
extends ScrollContainer

## Pestaña Ajustes: URL del servidor, token (fuera de project.godot), probar conexión y elegir proyecto.

const Config := preload("res://addons/stellarcode/stellar_config.gd")

var dock: Node
var _loaded := false

var _url: LineEdit
var _token: LineEdit
var _show_token: CheckBox
var _info: RichTextLabel
var _projects: OptionButton
var _project_ids: Array[int] = []
var _project_titles: Array[String] = []


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)

	box.add_child(_label("URL del servidor"))
	_url = LineEdit.new()
	_url.placeholder_text = Config.DEFAULT_SERVER_URL
	_url.text = Config.get_server_url()
	box.add_child(_url)
	var hint := _label("La API vive en <URL>/api/plugin/v1. Se guarda en project.godot.")
	hint.modulate = Color(1, 1, 1, 0.6)
	box.add_child(hint)

	box.add_child(_label("Token MCP"))
	_token = LineEdit.new()
	_token.secret = true
	_token.placeholder_text = "Pega aquí el token (Admin → Integraciones → MCP)"
	_token.text = Config.get_token()
	box.add_child(_token)
	_show_token = CheckBox.new()
	_show_token.text = "Mostrar token"
	_show_token.toggled.connect(func(on: bool) -> void: _token.secret = not on)
	box.add_child(_show_token)
	var hint2 := _label("El token se guarda solo en tu configuración de usuario del editor, nunca en el proyecto.")
	hint2.modulate = Color(1, 1, 1, 0.6)
	box.add_child(hint2)

	var row := HBoxContainer.new()
	box.add_child(row)
	var save_btn := Button.new()
	save_btn.text = "Guardar"
	save_btn.pressed.connect(_on_save)
	row.add_child(save_btn)
	var test_btn := Button.new()
	test_btn.text = "Probar conexión"
	test_btn.pressed.connect(_on_test)
	row.add_child(test_btn)

	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.selection_enabled = true
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_info)

	box.add_child(HSeparator.new())
	box.add_child(_label("Proyecto"))
	var prow := HBoxContainer.new()
	box.add_child(prow)
	_projects = OptionButton.new()
	_projects.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_projects.clip_text = true
	_projects.item_selected.connect(_on_project_selected)
	prow.add_child(_projects)
	var load_btn := Button.new()
	load_btn.text = "Cargar"
	load_btn.tooltip_text = "Cargar la lista de proyectos del token"
	load_btn.pressed.connect(_load_projects)
	prow.add_child(load_btn)
	_show_current_project()


func on_shown() -> void:
	pass


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 80
	return l


func _save_fields() -> bool:
	Config.set_server_url(_url.text)
	_url.text = Config.get_server_url()
	var err := Config.set_token(_token.text)
	if err != OK:
		dock.set_status("No se pudo guardar el token (%s)." % error_string(err), true)
		return false
	return true


func _on_save() -> void:
	if _save_fields():
		dock.set_status("Ajustes guardados.")


func _on_test() -> void:
	if not _save_fields():
		return
	dock.set_status("Probando conexión…")
	_info.text = ""
	var r: Dictionary = await dock.api.fetch_whoami()
	if not r.ok:
		dock.set_status(r.error, true)
		_info.text = "[color=#ff7777]%s[/color]" % _esc(r.error)
		return
	var d: Dictionary = r.data
	var user: Dictionary = d.get("user", {}) if d.get("user") is Dictionary else {}
	var scope: Variant = d.get("project_scope")
	var writes := bool(d.get("writes_enabled", false))
	var lines := PackedStringArray()
	lines.append("[b]Conectado[/b] como %s (%s)" % [_esc(str(user.get("nombre", "?"))), _esc(str(user.get("role", "")))])
	lines.append("Alcance: %s" % ("proyecto #%d" % int(scope) if scope != null else "todos tus proyectos"))
	lines.append("Agente: %s" % _esc(str(d.get("agente", "—"))))
	if writes:
		lines.append("Escrituras MCP: [color=#77dd77]encendidas[/color]")
	else:
		lines.append("Escrituras MCP: [color=#ffaa55]apagadas[/color] (enciéndelas en Admin → MCP → Acceso y escrituras)")
	lines.append("Subida máxima: %d MB" % int(d.get("max_upload_mb", 95)))
	_info.text = "\n".join(lines)
	dock.set_status("Conexión correcta.")
	await _load_projects()


func _load_projects() -> void:
	var r: Dictionary = await dock.api.get_json("/projects")
	if not r.ok:
		dock.set_status(r.error, true)
		return
	_projects.clear()
	_project_ids.clear()
	_project_titles.clear()
	var list: Array = r.data.get("projects", []) if r.data is Dictionary else []
	var current := Config.get_project_id()
	var selected := -1
	for p in list:
		if not p is Dictionary:
			continue
		var id := int(p.get("id", 0))
		var title := str(p.get("title", "Proyecto %d" % id))
		var key := str(p.get("project_key", ""))
		var label := title
		if not key.is_empty():
			label = "%s · %s" % [key, title]
		if bool(p.get("es_juego", false)):
			label += " (juego)"
		_projects.add_item(label)
		_project_ids.append(id)
		_project_titles.append(title)
		if id == current:
			selected = _project_ids.size() - 1
	if _project_ids.is_empty():
		_projects.add_item("(sin proyectos)")
		_projects.disabled = true
		return
	_projects.disabled = false
	if selected == -1:
		# Si el token tiene un solo proyecto (o el elegido ya no está), elige el primero.
		selected = 0
		dock.select_project(_project_ids[0], _project_titles[0])
	_projects.select(selected)
	if Config.get_project_title() != _project_titles[selected]:
		dock.select_project(_project_ids[selected], _project_titles[selected])
	dock.set_status("%d proyecto(s) disponibles." % _project_ids.size())


func _on_project_selected(idx: int) -> void:
	if idx < 0 or idx >= _project_ids.size():
		return
	dock.select_project(_project_ids[idx], _project_titles[idx])
	dock.set_status("Proyecto elegido: %s" % _project_titles[idx])


func _show_current_project() -> void:
	_projects.clear()
	var id := Config.get_project_id()
	if id > 0:
		var title := Config.get_project_title()
		_projects.add_item(title if not title.is_empty() else "Proyecto #%d" % id)
		_project_ids = [id]
		_project_titles = [title]
	else:
		_projects.add_item("(pulsa Cargar)")


static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
