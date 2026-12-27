@tool
extends VBoxContainer

## Dock principal: encabezado con el proyecto, pestañas y una línea de estado.

signal project_changed(project_id: int)

const Config := preload("res://addons/stellarcode/stellar_config.gd")
const Api := preload("res://addons/stellarcode/stellar_api.gd")
const BoardTab := preload("res://addons/stellarcode/ui/board_tab.gd")
const ProjectTab := preload("res://addons/stellarcode/ui/project_tab.gd")
const PublishTab := preload("res://addons/stellarcode/ui/publish_tab.gd")
const SettingsTab := preload("res://addons/stellarcode/ui/settings_tab.gd")

var api: Api
var _header: Label
var _tabs: TabContainer
var _status: Label
var _board: Control
var _project: Control
var _publish: Control
var _settings: Control


func _ready() -> void:
	custom_minimum_size = Vector2(260, 300)
	api = Api.new()
	api.name = "StellarApi"
	add_child(api)

	_header = Label.new()
	_header.clip_text = true
	_header.add_theme_font_size_override("font_size", 14)
	add_child(_header)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)

	_board = _add_tab(BoardTab.new(), "Tablero")
	_project = _add_tab(ProjectTab.new(), "Proyecto")
	_publish = _add_tab(PublishTab.new(), "Publicar")
	_settings = _add_tab(SettingsTab.new(), "Ajustes")

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 100
	add_child(_status)

	_update_header()
	if not api.has_token() or Config.get_project_id() <= 0:
		_tabs.current_tab = _tabs.get_tab_idx_from_control(_settings)
		set_status("Configura el servidor, el token y el proyecto en Ajustes.")
	_tabs.tab_changed.connect(_on_tab_changed)
	_on_tab_changed.call_deferred(_tabs.current_tab)


func _add_tab(tab: Control, title: String) -> Control:
	tab.name = title
	tab.set("dock", self)
	_tabs.add_child(tab)
	return tab


func project_id() -> int:
	return Config.get_project_id()


## Lo llama la pestaña Ajustes cuando se elige otro proyecto.
func select_project(id: int, title: String) -> void:
	Config.set_project(id, title)
	_update_header()
	for tab in [_board, _project, _publish]:
		tab.set("_loaded", false)
	project_changed.emit(id)


func set_status(msg: String, is_error: bool = false) -> void:
	if not is_instance_valid(_status):
		return
	_status.text = msg
	if is_error:
		_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	else:
		_status.remove_theme_color_override("font_color")


func _update_header() -> void:
	var id := Config.get_project_id()
	if id <= 0:
		_header.text = "StellarCode · sin proyecto"
	else:
		var title := Config.get_project_title()
		_header.text = "StellarCode · %s" % (title if not title.is_empty() else "#%d" % id)


func _on_tab_changed(idx: int) -> void:
	var tab := _tabs.get_tab_control(idx)
	if tab and tab.has_method("on_shown"):
		tab.call("on_shown")
