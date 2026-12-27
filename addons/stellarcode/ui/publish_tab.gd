@tool
extends ScrollContainer

## Pestaña Publicar: registrar una build (archivo multipart o enlace) y escribir devlogs.

const PLATFORMS := ["windows", "linux", "macos", "web", "android", "ios", "otra"]
const CHANNELS := ["dev", "alfa", "beta", "estable"]
const CHANGE_PREFIXES := {"+": "nuevas", "*": "mejoras", "-": "arreglos", "!": "rompe", "s": "seguridad"}
const DEFAULT_SECTION := "mejoras"
const SEMVER_PATTERN := "^(0|[1-9]\\d*)\\.(0|[1-9]\\d*)\\.(0|[1-9]\\d*)(?:-((?:0|[1-9]\\d*|\\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\\.(?:0|[1-9]\\d*|\\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\\+([0-9a-zA-Z-]+(?:\\.[0-9a-zA-Z-]+)*))?$"

var dock: Node
var _loaded := false
var _busy := false
var _semver := RegEx.new()

# Build
var _version: LineEdit
var _platform: OptionButton
var _channel: OptionButton
var _source: OptionButton
var _file_row: HBoxContainer
var _file_path: LineEdit
var _link: LineEdit
var _notes: TextEdit
var _changes: TextEdit
var _publish_version: CheckBox
var _public: CheckBox
var _send_btn: Button
var _result: RichTextLabel
var _file_dialog: EditorFileDialog
var _dir_dialog: EditorFileDialog
var _ticker: Timer
var _upload_started_ms := 0
var _upload_label := ""

# Devlog
var _dl_title: LineEdit
var _dl_summary: LineEdit
var _dl_body: TextEdit
var _dl_publish: CheckBox
var _dl_btn: Button
var _dl_result: RichTextLabel


func _ready() -> void:
	_semver.compile(SEMVER_PATTERN)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	_build_build_form(box)
	box.add_child(HSeparator.new())
	_build_devlog_form(box)

	_ticker = Timer.new()
	_ticker.wait_time = 0.5
	_ticker.timeout.connect(_on_tick)
	add_child(_ticker)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_file_dialog.title = "Elegir build"
	_file_dialog.filters = PackedStringArray(["*.zip ; ZIP", "*.apk, *.aab ; Android", "*.exe ; Windows", "*.dmg ; macOS", "*.pck ; PCK", "*.x86_64, *.AppImage ; Linux", "* ; Todos"])
	_file_dialog.file_selected.connect(func(p: String) -> void: _file_path.text = p)
	add_child(_file_dialog)

	_dir_dialog = EditorFileDialog.new()
	_dir_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	_dir_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_dir_dialog.title = "Carpeta de exportación a comprimir"
	_dir_dialog.dir_selected.connect(_on_zip_dir)
	add_child(_dir_dialog)


func on_shown() -> void:
	_loaded = true


# ---------------------------------------------------------------- UI

func _label(text: String, dim: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 80
	if dim:
		l.modulate = Color(1, 1, 1, 0.6)
	return l


func _option(items: Array, selected: int) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.select(selected)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return o


func _build_build_form(box: VBoxContainer) -> void:
	var title := _label("Publicar build")
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	grid.add_child(_label("Versión"))
	_version = LineEdit.new()
	_version.placeholder_text = "0.5.0 o 1.0.0-beta.2"
	_version.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_version.text = str(ProjectSettings.get_setting("application/config/version", ""))
	grid.add_child(_version)
	grid.add_child(_label("Plataforma"))
	_platform = _option(PLATFORMS, 0)
	grid.add_child(_platform)
	grid.add_child(_label("Canal"))
	_channel = _option(CHANNELS, 2)
	grid.add_child(_channel)
	grid.add_child(_label("Origen"))
	_source = _option(["Subir archivo", "Enlace externo"], 0)
	_source.item_selected.connect(func(_i: int) -> void: _update_source())
	grid.add_child(_source)

	_file_row = HBoxContainer.new()
	box.add_child(_file_row)
	_file_path = LineEdit.new()
	_file_path.placeholder_text = "Ruta del archivo (.zip de la exportación…)"
	_file_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_file_row.add_child(_file_path)
	var pick := Button.new()
	pick.text = "Elegir…"
	pick.pressed.connect(func() -> void: _file_dialog.popup_centered_ratio(0.6))
	_file_row.add_child(pick)
	var zip := Button.new()
	zip.text = "Comprimir carpeta…"
	zip.tooltip_text = "Crea un .zip con una carpeta de exportación y lo deja listo para subir"
	zip.pressed.connect(func() -> void: _dir_dialog.popup_centered_ratio(0.6))
	_file_row.add_child(zip)

	_link = LineEdit.new()
	_link.placeholder_text = "https://… (itch.io, Steam, Drive…)"
	box.add_child(_link)

	box.add_child(_label("Notas"))
	_notes = TextEdit.new()
	_notes.custom_minimum_size.y = 60
	_notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_notes)

	box.add_child(_label("Cambios (uno por línea)"))
	box.add_child(_label("Prefijos: «+ » nuevas, «* » mejoras, «- » arreglos, «! » rompe, «s » seguridad. Sin prefijo = mejoras.", true))
	_changes = TextEdit.new()
	_changes.custom_minimum_size.y = 90
	_changes.placeholder_text = "+ Nuevo nivel del bosque\n- Arreglado el salto doble\n* Menú más rápido"
	box.add_child(_changes)

	_publish_version = CheckBox.new()
	_publish_version.text = "Publicar la versión en el changelog"
	box.add_child(_publish_version)
	_public = CheckBox.new()
	_public.text = "Build pública (descargable en la página del proyecto)"
	box.add_child(_public)

	_send_btn = Button.new()
	_send_btn.text = "Publicar build"
	_send_btn.pressed.connect(_on_send_build)
	box.add_child(_send_btn)

	_result = RichTextLabel.new()
	_result.bbcode_enabled = true
	_result.fit_content = true
	_result.selection_enabled = true
	_result.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	box.add_child(_result)
	_update_source()


func _build_devlog_form(box: VBoxContainer) -> void:
	var title := _label("Devlog")
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	_dl_title = LineEdit.new()
	_dl_title.placeholder_text = "Título"
	box.add_child(_dl_title)
	_dl_summary = LineEdit.new()
	_dl_summary.placeholder_text = "Resumen (opcional)"
	box.add_child(_dl_summary)
	_dl_body = TextEdit.new()
	_dl_body.placeholder_text = "Contenido en Markdown"
	_dl_body.custom_minimum_size.y = 120
	_dl_body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_dl_body)
	_dl_publish = CheckBox.new()
	_dl_publish.text = "Publicar ya (si no, queda en borrador)"
	box.add_child(_dl_publish)
	_dl_btn = Button.new()
	_dl_btn.text = "Enviar devlog"
	_dl_btn.pressed.connect(_on_send_devlog)
	box.add_child(_dl_btn)
	_dl_result = RichTextLabel.new()
	_dl_result.bbcode_enabled = true
	_dl_result.fit_content = true
	_dl_result.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	box.add_child(_dl_result)


func _update_source() -> void:
	var is_file := _source.selected == 0
	_file_row.visible = is_file
	_link.visible = not is_file


# ---------------------------------------------------------------- cambios

## Convierte el texto del TextEdit en [{seccion, texto}].
func parse_changes(text: String) -> Array:
	var out: Array = []
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty():
			continue
		var section := DEFAULT_SECTION
		if line.length() >= 2 and line[1] == " ":
			var prefix := line[0].to_lower()
			if CHANGE_PREFIXES.has(prefix):
				section = CHANGE_PREFIXES[prefix]
				line = line.substr(2).strip_edges()
		if not line.is_empty():
			out.append({"seccion": section, "texto": line})
	return out


# ---------------------------------------------------------------- envío de build

func _on_send_build() -> void:
	if _busy:
		return
	var pid: int = dock.project_id()
	if pid <= 0:
		_show_error("Elige un proyecto en la pestaña Ajustes.")
		return
	var version := _version.text.strip_edges()
	if _semver.search(version) == null:
		_show_error("La versión «%s» no es semver válido (ej. 0.5.0 o 1.0.0-beta.2)." % version)
		return
	var notes := _notes.text.strip_edges()
	if notes.length() > 5000:
		_show_error("Las notas no pueden pasar de 5000 caracteres.")
		return

	var fields := {
		"version": version,
		"plataforma": PLATFORMS[_platform.selected],
		"canal": CHANNELS[_channel.selected],
		"publicar_version": _publish_version.button_pressed,
		"publica": _public.button_pressed,
	}
	if not notes.is_empty():
		fields["notas"] = notes
	var changes := parse_changes(_changes.text)
	if not changes.is_empty():
		fields["cambios"] = changes

	# Asegura conocer el límite de subida y si las escrituras están encendidas.
	if dock.api.whoami.is_empty():
		await dock.api.fetch_whoami()
	if not dock.api.whoami.is_empty() and not bool(dock.api.whoami.get("writes_enabled", true)):
		_show_error("Las escrituras MCP están apagadas. Enciéndelas en Admin → MCP → Acceso y escrituras.")
		return

	var r: Dictionary
	if _source.selected == 1:
		var link := _link.text.strip_edges()
		if not (link.begins_with("http://") or link.begins_with("https://")):
			_show_error("El enlace debe empezar por http:// o https://")
			return
		fields["enlace_url"] = link
		_start_busy("Registrando build con enlace…")
		r = await dock.api.post_json("/projects/%d/builds" % pid, fields)
	else:
		var path := _file_path.text.strip_edges()
		if path.begins_with("res://") or path.begins_with("user://"):
			path = ProjectSettings.globalize_path(path)
		if path.is_empty() or not FileAccess.file_exists(path):
			_show_error("Elige un archivo existente o cambia el origen a «Enlace externo».")
			return
		var limit_mb: float = dock.api.max_upload_mb()
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			_show_error("No se pudo abrir el archivo (%s)." % error_string(FileAccess.get_open_error()))
			return
		var size_mb := f.get_length() / 1048576.0
		if size_mb > limit_mb:
			f.close()
			_show_error("El archivo pesa %.1f MB y el límite es %d MB. Súbelo a itch/Drive/Steam y usa «Enlace externo»." % [size_mb, int(limit_mb)])
			return
		var bytes := f.get_buffer(f.get_length())
		f.close()
		_start_busy("Subiendo %s (%.1f MB)" % [path.get_file(), size_mb])
		r = await dock.api.post_multipart("/projects/%d/builds" % pid, fields, "archivo", path.get_file(), bytes)
	_stop_busy()

	if not r.ok:
		_show_error(r.error)
		return
	var d: Dictionary = r.data if r.data is Dictionary else {}
	var b: Dictionary = d.get("build") if d.get("build") is Dictionary else {}
	var v: Dictionary = d.get("version") if d.get("version") is Dictionary else {}
	var lines := PackedStringArray()
	lines.append("[color=#77dd77][b]Build registrada[/b][/color] #%d · %s %s (%s)" % [int(b.get("id", 0)), _esc(str(b.get("version", version))), _esc(str(b.get("plataforma", ""))), _esc(str(b.get("canal", "")))])
	if b.get("tamano_bytes") != null:
		lines.append("Tamaño: %.1f MB" % (float(b.get("tamano_bytes")) / 1048576.0))
	if b.get("sha256") != null:
		lines.append("SHA-256: %s" % _esc(str(b.get("sha256"))))
	var url := str(b.get("archivo_url")) if b.get("archivo_url") != null else (str(b.get("enlace_url")) if b.get("enlace_url") != null else "")
	if not url.is_empty():
		lines.append("[url=%s]Abrir archivo/enlace[/url]" % url)
	if not v.is_empty():
		lines.append("Versión %s: %s" % [_esc(str(v.get("version", ""))), _esc(str(v.get("estado", "")))])
	_result.text = "\n".join(lines)
	dock.set_status("Build publicada.")


func _start_busy(label: String) -> void:
	_busy = true
	_send_btn.disabled = true
	_upload_label = label
	_upload_started_ms = Time.get_ticks_msec()
	_result.text = label + "…"
	dock.set_status(label + "…")
	_ticker.start()


func _stop_busy() -> void:
	_busy = false
	_send_btn.disabled = false
	_ticker.stop()


func _on_tick() -> void:
	var secs := (Time.get_ticks_msec() - _upload_started_ms) / 1000
	var msg := "%s… %d s" % [_upload_label, secs]
	_result.text = msg
	dock.set_status(msg)


func _show_error(msg: String) -> void:
	_result.text = "[color=#ff7777]%s[/color]" % _esc(msg)
	dock.set_status(msg, true)


# ---------------------------------------------------------------- comprimir carpeta

func _on_zip_dir(dir_path: String) -> void:
	var out_dir := ProjectSettings.globalize_path("user://stellarcode_builds")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var version := _version.text.strip_edges()
	var base := dir_path.trim_suffix("/").get_file()
	if base.is_empty():
		base = "build"
	var zip_path := out_dir.path_join("%s%s.zip" % [base, ("-" + version) if not version.is_empty() else ""])
	dock.set_status("Comprimiendo %s…" % dir_path)
	var err := zip_folder(dir_path, zip_path)
	if err != OK:
		_show_error("No se pudo crear el zip (%s)." % error_string(err))
		return
	_file_path.text = zip_path
	_source.select(0)
	_update_source()
	var size_mb := 0.0
	var f := FileAccess.open(zip_path, FileAccess.READ)
	if f:
		size_mb = f.get_length() / 1048576.0
		f.close()
	_result.text = "Zip listo: %s (%.1f MB)" % [_esc(zip_path), size_mb]
	dock.set_status("Carpeta comprimida.")


## Comprime `src_dir` (recursivo) en `zip_path`.
static func zip_folder(src_dir: String, zip_path: String) -> Error:
	var packer := ZIPPacker.new()
	var err := packer.open(zip_path)
	if err != OK:
		return err
	err = _zip_add_dir(packer, src_dir, "")
	packer.close()
	return err


static func _zip_add_dir(packer: ZIPPacker, abs_dir: String, rel_dir: String) -> Error:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return DirAccess.get_open_error()
	dir.include_hidden = true
	for file in dir.get_files():
		var bytes := FileAccess.get_file_as_bytes(abs_dir.path_join(file))
		var err := packer.start_file(rel_dir.path_join(file) if not rel_dir.is_empty() else file)
		if err != OK:
			return err
		err = packer.write_file(bytes)
		if err != OK:
			return err
		packer.close_file()
	for sub in dir.get_directories():
		var err := _zip_add_dir(packer, abs_dir.path_join(sub), rel_dir.path_join(sub) if not rel_dir.is_empty() else sub)
		if err != OK:
			return err
	return OK


# ---------------------------------------------------------------- devlog

func _on_send_devlog() -> void:
	if _busy:
		return
	var pid: int = dock.project_id()
	if pid <= 0:
		dock.set_status("Elige un proyecto en la pestaña Ajustes.", true)
		return
	var title := _dl_title.text.strip_edges()
	var body := _dl_body.text.strip_edges()
	if title.is_empty() or body.is_empty():
		_dl_result.text = "[color=#ff7777]El devlog necesita título y contenido.[/color]"
		return
	var payload := {"titulo": title, "contenido_md": body, "publicar": _dl_publish.button_pressed}
	var summary := _dl_summary.text.strip_edges()
	if not summary.is_empty():
		payload["resumen"] = summary
	_busy = true
	_dl_btn.disabled = true
	dock.set_status("Enviando devlog…")
	var r: Dictionary = await dock.api.post_json("/projects/%d/devlogs" % pid, payload)
	_busy = false
	_dl_btn.disabled = false
	if not r.ok:
		_dl_result.text = "[color=#ff7777]%s[/color]" % _esc(r.error)
		dock.set_status(r.error, true)
		return
	var pub: Dictionary = r.data.get("publicacion") if r.data is Dictionary and r.data.get("publicacion") is Dictionary else {}
	var txt := "[color=#77dd77][b]Devlog guardado[/b][/color] (%s)" % _esc(str(pub.get("estado", "")))
	if pub.get("url_publica") != null and not str(pub.get("url_publica")).is_empty():
		txt += "\n[url=%s]Ver publicación[/url]" % str(pub.get("url_publica"))
	_dl_result.text = txt
	_dl_title.text = ""
	_dl_summary.text = ""
	_dl_body.text = ""
	dock.set_status("Devlog enviado.")


static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
