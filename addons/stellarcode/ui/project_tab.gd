@tool
extends VBoxContainer

## Pestaña Proyecto: datos del proyecto, juego, roadmap, versiones y builds recientes.

const STATUS_LABELS := {
	"pending": "Pendiente", "in_progress": "En curso", "review": "En revisión", "blocked": "Bloqueado",
	"completed": "Completado", "planning": "Planificación", "on_hold": "En pausa", "cancelled": "Cancelado",
}

var dock: Node
var _loaded := false
var _busy := false
var _text: RichTextLabel


func _ready() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refrescar"
	refresh_btn.pressed.connect(refresh)
	bar.add_child(refresh_btn)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.selection_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	add_child(_text)


func on_shown() -> void:
	if not _loaded:
		refresh()


func refresh() -> void:
	if _busy:
		return
	var pid: int = dock.project_id()
	if pid <= 0:
		_text.text = "Elige un proyecto en la pestaña Ajustes."
		return
	_busy = true
	dock.set_status("Cargando proyecto…")
	var r: Dictionary = await dock.api.get_json("/projects/%d" % pid)
	_busy = false
	if not r.ok:
		dock.set_status(r.error, true)
		_text.text = "[color=#ff7777]%s[/color]" % _esc(r.error)
		return
	_loaded = true
	_text.text = _render(r.data if r.data is Dictionary else {})
	dock.set_status("Proyecto actualizado.")


func _render(d: Dictionary) -> String:
	var out := PackedStringArray()
	var p: Dictionary = _dict(d.get("project"))
	out.append("[font_size=18][b]%s[/b][/font_size]" % _esc(_s(p.get("title"), "Proyecto")))
	var status := _s(p.get("status"))
	out.append("%s · %s · progreso %d%%" % [_esc(_s(p.get("project_key"))), STATUS_LABELS.get(status, status), int(_n(p.get("progress")))])
	out.append(_bar(_n(p.get("progress"))))
	var desc := _s(p.get("description"))
	if not desc.is_empty():
		out.append("[color=#bbbbbb]%s[/color]" % _esc(desc))
	if bool(p.get("publico", false)) and not _s(p.get("slug")).is_empty():
		out.append("Página pública: /proyectos/%s" % _esc(_s(p.get("slug"))))

	var va: Dictionary = _dict(d.get("version_actual"))
	if not va.is_empty():
		out.append("\n[b]Versión actual:[/b] %s %s  [color=#999999]%s[/color]" % [
			_esc(_s(va.get("version"))), _esc(_s(va.get("titulo"))), _date(va.get("publicada_en"))])
	else:
		out.append("\n[b]Versión actual:[/b] ninguna publicada")

	var tareas: Dictionary = _dict(d.get("tareas"))
	if not tareas.is_empty():
		out.append("[b]Tareas:[/b] %d en total · %d pendientes · %d en curso · %d en revisión · %d bloqueadas · %d hechas" % [
			int(_n(tareas.get("total"))), int(_n(tareas.get("pending"))), int(_n(tareas.get("in_progress"))),
			int(_n(tareas.get("review"))), int(_n(tareas.get("blocked"))), int(_n(tareas.get("completed")))])

	var juego: Dictionary = _dict(d.get("juego"))
	if not juego.is_empty():
		out.append("\n[b]Juego[/b]")
		out.append("Motor: %s %s · Estado: %s" % [_esc(_s(juego.get("motor"))), _esc(_s(juego.get("motor_version"))), _esc(_s(juego.get("estado")))])
		var plats := _join(juego.get("plataformas"))
		if not plats.is_empty():
			out.append("Plataformas: " + _esc(plats))
		var gens := _join(juego.get("generos"))
		if not gens.is_empty():
			out.append("Géneros: " + _esc(gens))
		if juego.get("fecha_lanzamiento") != null:
			out.append("Lanzamiento: " + _date(juego.get("fecha_lanzamiento")))
		var links := PackedStringArray()
		if juego.get("enlaces") is Array:
			for e in juego.get("enlaces"):
				var ed: Dictionary = _dict(e)
				var url := _s(ed.get("url"))
				if not url.is_empty():
					links.append("[url=%s]%s[/url]" % [url, _esc(_s(ed.get("etiqueta"), _s(ed.get("tipo"), url)))])
		if not _s(juego.get("trailer_url")).is_empty():
			links.append("[url=%s]Tráiler[/url]" % _s(juego.get("trailer_url")))
		if not links.is_empty():
			out.append("Enlaces: " + " · ".join(links))

	var roadmap: Array = d.get("roadmap") if d.get("roadmap") is Array else []
	out.append("\n[b]Roadmap[/b]")
	if roadmap.is_empty():
		out.append("[color=#999999]Sin entradas.[/color]")
	for item in roadmap:
		var it: Dictionary = _dict(item)
		var tipo := "Versión" if _s(it.get("tipo")) == "version" else "Hito"
		var ver := _s(it.get("version"))
		var head := "%s: %s%s" % [tipo, _esc(_s(it.get("titulo"))), (" (%s)" % _esc(ver)) if not ver.is_empty() else ""]
		var target := _date(it.get("fecha_objetivo"))
		out.append("• %s  [color=#999999]%s%s[/color]" % [head, _esc(_s(it.get("estado"))), (" · objetivo " + target) if not target.is_empty() else ""])
		out.append("   %s %d/%d tareas" % [_bar(_n(it.get("avance"))), int(_n(it.get("tareas_hechas"))), int(_n(it.get("total_tareas")))])

	var versiones: Array = d.get("versiones") if d.get("versiones") is Array else []
	out.append("\n[b]Versiones[/b]")
	if versiones.is_empty():
		out.append("[color=#999999]Sin versiones.[/color]")
	for v in versiones:
		var vd: Dictionary = _dict(v)
		out.append("• %s %s  [color=#999999]%s %s[/color]" % [_esc(_s(vd.get("version"))), _esc(_s(vd.get("titulo"))), _esc(_s(vd.get("estado"))), _date(vd.get("publicada_en"))])

	var builds: Array = d.get("builds") if d.get("builds") is Array else []
	out.append("\n[b]Últimas builds[/b]")
	if builds.is_empty():
		out.append("[color=#999999]Sin builds.[/color]")
	for b in builds:
		var bd: Dictionary = _dict(b)
		var url := _s(bd.get("archivo_url"), _s(bd.get("enlace_url")))
		var fname := _s(bd.get("nombre_archivo"), "enlace")
		var size := _n(bd.get("tamano_bytes"))
		var size_txt := (" · %.1f MB" % (size / 1048576.0)) if size > 0 else ""
		var line := "• %s %s (%s)%s%s · %d descargas  [color=#999999]%s[/color]" % [
			_esc(_s(bd.get("version"))), _esc(_s(bd.get("plataforma"))), _esc(_s(bd.get("canal"))),
			size_txt, " · pública" if bool(bd.get("publica", false)) else "", int(_n(bd.get("descargas"))), _date(bd.get("creado_en"))]
		if not url.is_empty():
			line += "\n   [url=%s]%s[/url]" % [url, _esc(fname)]
		out.append(line)
	return "\n".join(out)


# ---------------------------------------------------------------- utilidades

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _s(v: Variant, fallback: String = "") -> String:
	if v == null:
		return fallback
	var s := str(v)
	return s if not s.is_empty() else fallback


static func _n(v: Variant) -> float:
	if v is int or v is float:
		return float(v)
	if v is String and v.is_valid_float():
		return v.to_float()
	return 0.0


static func _join(v: Variant) -> String:
	if not v is Array:
		return ""
	var parts := PackedStringArray()
	for x in v:
		parts.append(str(x))
	return ", ".join(parts)


static func _date(v: Variant) -> String:
	if v == null:
		return ""
	return str(v).substr(0, 10)


static func _bar(pct: float) -> String:
	var p := clampf(pct, 0.0, 100.0)
	var filled := int(round(p / 10.0))
	return "[color=#5fb3ff]%s[/color][color=#555555]%s[/color] %d%%" % ["█".repeat(filled), "█".repeat(10 - filled), int(p)]


static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
