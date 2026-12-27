@tool
extends VBoxContainer

## Pestaña Tablero: columnas del proyecto con sus tareas, mover tareas y crear nuevas.

const PRIORITIES := ["low", "medium", "high", "critical"]
const PRIORITY_LABELS := {"low": "Baja", "medium": "Media", "high": "Alta", "critical": "Crítica"}
const PRIORITY_COLORS := {
	"low": Color(0.55, 0.65, 0.75),
	"medium": Color(0.45, 0.7, 1.0),
	"high": Color(1.0, 0.65, 0.3),
	"critical": Color(1.0, 0.4, 0.4),
}
const COLUMN_WIDTH := 220

var dock: Node
var _loaded := false
var _busy := false

var _view: OptionButton
var _scroll: ScrollContainer
var _columns_box: HBoxContainer
var _create_btn: Button
var _form: VBoxContainer
var _title: LineEdit
var _desc: TextEdit
var _priority: OptionButton
var _form_column: OptionButton

var _columns: Array = []  # Array[Dictionary] de /board
var _tasks: Array = []
var _can_create := true
var _can_move := true


func _ready() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refrescar"
	refresh_btn.pressed.connect(refresh)
	bar.add_child(refresh_btn)
	_create_btn = Button.new()
	_create_btn.text = "+ Tarea"
	_create_btn.toggle_mode = true
	_create_btn.toggled.connect(func(on: bool) -> void: _form.visible = on)
	bar.add_child(_create_btn)
	_view = OptionButton.new()
	_view.tooltip_text = "Ver todas las columnas o solo una (útil con el dock estrecho)"
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.clip_text = true
	_view.item_selected.connect(func(_i: int) -> void: _apply_view())
	bar.add_child(_view)

	_build_form()

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)
	_columns_box = HBoxContainer.new()
	_columns_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_columns_box)


func _build_form() -> void:
	_form = VBoxContainer.new()
	_form.visible = false
	add_child(_form)
	_title = LineEdit.new()
	_title.placeholder_text = "Título (3 a 200 caracteres)"
	_title.max_length = 200
	_form.add_child(_title)
	_desc = TextEdit.new()
	_desc.placeholder_text = "Descripción (opcional)"
	_desc.custom_minimum_size.y = 70
	_desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_form.add_child(_desc)
	var row := HBoxContainer.new()
	_form.add_child(row)
	_priority = OptionButton.new()
	for p in PRIORITIES:
		_priority.add_item(PRIORITY_LABELS[p])
	_priority.select(1)
	row.add_child(_priority)
	_form_column = OptionButton.new()
	_form_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form_column.clip_text = true
	_form_column.tooltip_text = "Estado inicial"
	row.add_child(_form_column)
	var send := Button.new()
	send.text = "Crear"
	send.pressed.connect(_on_create)
	row.add_child(send)


func on_shown() -> void:
	if not _loaded:
		refresh()


func refresh() -> void:
	if _busy:
		return
	var pid: int = dock.project_id()
	if pid <= 0:
		_clear_columns()
		dock.set_status("Elige un proyecto en Ajustes.")
		return
	_busy = true
	dock.set_status("Cargando tablero…")
	var r: Dictionary = await dock.api.get_json("/projects/%d/board" % pid)
	_busy = false
	if not r.ok:
		dock.set_status(r.error, true)
		return
	_loaded = true
	var d: Dictionary = r.data if r.data is Dictionary else {}
	_columns = d.get("columnas", []) if d.get("columnas") is Array else []
	_tasks = d.get("tareas", []) if d.get("tareas") is Array else []
	var puede: Dictionary = d.get("puede", {}) if d.get("puede") is Dictionary else {}
	_can_create = bool(puede.get("crear", true))
	_can_move = bool(puede.get("mover", true))
	_columns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("orden", 0)) < int(b.get("orden", 0)))
	_render()
	dock.set_status("Tablero: %d tareas en %d columnas." % [_tasks.size(), _columns.size()])


# ---------------------------------------------------------------- render

func _clear_columns() -> void:
	for c in _columns_box.get_children():
		_columns_box.remove_child(c)
		c.queue_free()


func _render() -> void:
	_clear_columns()
	var prev_view := _view.selected
	_view.clear()
	_view.add_item("Todas las columnas")
	_form_column.clear()
	for col in _columns:
		_view.add_item(str(col.get("nombre", "?")))
		_form_column.add_item(str(col.get("nombre", "?")))
	_view.select(prev_view if prev_view >= 0 and prev_view < _view.item_count else 0)
	_create_btn.disabled = not _can_create
	if not _can_create:
		_create_btn.button_pressed = false
		_create_btn.tooltip_text = "No tienes permiso para crear tareas en este proyecto."

	var buckets: Array = []
	for i in _columns.size():
		buckets.append([])
	for t in _tasks:
		if t is Dictionary:
			var ci := _column_index_for(t)
			if ci >= 0:
				buckets[ci].append(t)

	for i in _columns.size():
		_columns_box.add_child(_build_column(i, buckets[i]))
	_apply_view()


## Una tarea va en la columna de su columna_id si coincide con su estado; si no, en la primera columna de su estado.
func _column_index_for(t: Dictionary) -> int:
	var status := str(t.get("status", ""))
	var col_id: Variant = t.get("columna_id")
	if col_id != null:
		for i in _columns.size():
			var c: Dictionary = _columns[i]
			if c.get("id") != null and int(c.get("id")) == int(col_id) and str(c.get("estado_base", "")) == status:
				return i
	for i in _columns.size():
		if str(_columns[i].get("estado_base", "")) == status:
			return i
	return 0 if not _columns.is_empty() else -1


func _build_column(index: int, tasks: Array) -> Control:
	var col: Dictionary = _columns[index]
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = COLUMN_WIDTH
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.18)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(6)
	sb.border_width_top = 3
	sb.border_color = Color.from_string(str(col.get("color", "#94a3b8")), Color(0.58, 0.64, 0.72))
	panel.add_theme_stylebox_override("panel", sb)

	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var head := Label.new()
	head.text = "%s (%d)" % [str(col.get("nombre", "?")), tasks.size()]
	head.add_theme_font_size_override("font_size", 14)
	head.clip_text = true
	outer.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if tasks.is_empty():
		var empty := Label.new()
		empty.text = "—"
		empty.modulate = Color(1, 1, 1, 0.4)
		list.add_child(empty)
	for t in tasks:
		list.add_child(_build_card(t, index))
	return panel


func _build_card(t: Dictionary, col_index: int) -> Control:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	card.add_child(v)

	var key := Label.new()
	key.text = str(t.get("task_key", "#%d" % int(t.get("id", 0))))
	key.modulate = Color(1, 1, 1, 0.6)
	v.add_child(key)

	var title := Label.new()
	title.text = str(t.get("title", ""))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = COLUMN_WIDTH - 30
	var desc := str(t.get("description", "")) if t.get("description") != null else ""
	if not desc.is_empty():
		title.tooltip_text = desc
		title.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(title)

	var meta := HBoxContainer.new()
	v.add_child(meta)
	var prio := str(t.get("priority", "medium"))
	var pl := Label.new()
	pl.text = PRIORITY_LABELS.get(prio, prio)
	pl.add_theme_color_override("font_color", PRIORITY_COLORS.get(prio, Color.WHITE))
	meta.add_child(pl)
	var who := Label.new()
	who.text = str(t.get("assigned_nombre", "")) if t.get("assigned_nombre") != null else "Sin asignar"
	who.modulate = Color(1, 1, 1, 0.7)
	who.clip_text = true
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(who)

	if _can_move and _columns.size() > 1:
		var move := HBoxContainer.new()
		v.add_child(move)
		var left := Button.new()
		left.text = "◀"
		left.tooltip_text = "Mover a la columna anterior"
		left.disabled = col_index <= 0
		left.pressed.connect(_move_task.bind(t, col_index - 1))
		move.add_child(left)
		var pick := OptionButton.new()
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.clip_text = true
		pick.tooltip_text = "Mover a…"
		for c in _columns:
			pick.add_item(str(c.get("nombre", "?")))
		pick.select(col_index)
		pick.item_selected.connect(func(i: int) -> void:
			if i != col_index:
				_move_task(t, i)
		)
		move.add_child(pick)
		var right := Button.new()
		right.text = "▶"
		right.tooltip_text = "Mover a la columna siguiente"
		right.disabled = col_index >= _columns.size() - 1
		right.pressed.connect(_move_task.bind(t, col_index + 1))
		move.add_child(right)
	return card


func _apply_view() -> void:
	var sel := _view.selected
	var cols := _columns_box.get_children()
	for i in cols.size():
		var c: Control = cols[i]
		c.visible = sel <= 0 or sel - 1 == i
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL if sel > 0 else Control.SIZE_FILL


# ---------------------------------------------------------------- acciones

func _move_task(t: Dictionary, target: int) -> void:
	if _busy or target < 0 or target >= _columns.size():
		return
	var col: Dictionary = _columns[target]
	var body := {"status": str(col.get("estado_base", "pending"))}
	if col.get("id") != null:
		body["columna_id"] = int(col.get("id"))
	_busy = true
	dock.set_status("Moviendo %s a «%s»…" % [str(t.get("task_key", "")), str(col.get("nombre", ""))])
	var r: Dictionary = await dock.api.patch_json("/tasks/%d" % int(t.get("id", 0)), body)
	_busy = false
	if not r.ok:
		dock.set_status(r.error, true)
		_render()  # Vuelve a dibujar para deshacer la selección del menú.
		return
	if r.data is Dictionary and r.data.get("task") is Dictionary:
		_replace_task(r.data.get("task"))
	else:
		t["status"] = body["status"]
		t["columna_id"] = body.get("columna_id")
	_render()
	dock.set_status("Tarea movida a «%s»." % str(col.get("nombre", "")))


func _replace_task(updated: Dictionary) -> void:
	var id := int(updated.get("id", -1))
	for i in _tasks.size():
		if _tasks[i] is Dictionary and int(_tasks[i].get("id", -2)) == id:
			_tasks[i] = updated
			return
	_tasks.append(updated)


func _on_create() -> void:
	if _busy:
		return
	var pid: int = dock.project_id()
	if pid <= 0:
		dock.set_status("Elige un proyecto en Ajustes.", true)
		return
	var title := _title.text.strip_edges()
	if title.length() < 3 or title.length() > 200:
		dock.set_status("El título debe tener entre 3 y 200 caracteres.", true)
		return
	var desc := _desc.text.strip_edges()
	if desc.length() > 5000:
		dock.set_status("La descripción no puede pasar de 5000 caracteres.", true)
		return
	var body := {"title": title, "priority": PRIORITIES[maxi(_priority.selected, 0)]}
	if not desc.is_empty():
		body["description"] = desc
	if _form_column.selected >= 0 and _form_column.selected < _columns.size():
		body["status"] = str(_columns[_form_column.selected].get("estado_base", "pending"))
	_busy = true
	dock.set_status("Creando tarea…")
	var r: Dictionary = await dock.api.post_json("/projects/%d/tasks" % pid, body)
	_busy = false
	if not r.ok:
		dock.set_status(r.error, true)
		return
	var task: Dictionary = r.data.get("task", {}) if r.data is Dictionary and r.data.get("task") is Dictionary else {}
	if not task.is_empty():
		_tasks.append(task)
	_title.text = ""
	_desc.text = ""
	_create_btn.button_pressed = false
	_render()
	dock.set_status("Tarea creada: %s" % str(task.get("task_key", title)))
