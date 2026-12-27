@tool
extends RefCounted

## Ajustes del plugin.
## - URL del servidor y proyecto elegido: ProjectSettings (stellarcode/...), se guardan en project.godot.
## - Token: NUNCA en project.godot. Se guarda en un archivo por usuario dentro de la carpeta de
##   configuración del editor (fuera del proyecto), con una entrada por proyecto.

const DEFAULT_SERVER_URL := "https://api.stellarcodestudio.com"
const KEY_SERVER_URL := "stellarcode/server_url"
const KEY_PROJECT_ID := "stellarcode/project_id"
const KEY_PROJECT_TITLE := "stellarcode/project_title"
const TOKENS_FILE := "stellarcode_tokens.cfg"


static func get_server_url() -> String:
	var url := str(ProjectSettings.get_setting(KEY_SERVER_URL, DEFAULT_SERVER_URL)).strip_edges()
	if url.is_empty():
		url = DEFAULT_SERVER_URL
	while url.ends_with("/"):
		url = url.trim_suffix("/")
	return url


static func set_server_url(url: String) -> void:
	var clean := url.strip_edges()
	while clean.ends_with("/"):
		clean = clean.trim_suffix("/")
	ProjectSettings.set_setting(KEY_SERVER_URL, clean if not clean.is_empty() else DEFAULT_SERVER_URL)
	ProjectSettings.save()


static func get_project_id() -> int:
	return int(ProjectSettings.get_setting(KEY_PROJECT_ID, 0))


static func get_project_title() -> String:
	return str(ProjectSettings.get_setting(KEY_PROJECT_TITLE, ""))


static func set_project(id: int, title: String) -> void:
	ProjectSettings.set_setting(KEY_PROJECT_ID, id)
	ProjectSettings.set_setting(KEY_PROJECT_TITLE, title)
	ProjectSettings.save()


static func _tokens_path() -> String:
	return EditorInterface.get_editor_paths().get_config_dir().path_join(TOKENS_FILE)


static func _project_key() -> String:
	# Una entrada por proyecto de Godot (ruta absoluta del proyecto en esta máquina).
	return ProjectSettings.globalize_path("res://").md5_text()


static func get_token() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(_tokens_path()) != OK:
		return ""
	return str(cfg.get_value("tokens", _project_key(), "")).strip_edges()


static func set_token(token: String) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(_tokens_path())  # Si no existe, se crea vacío.
	var clean := token.strip_edges()
	if clean.is_empty():
		if cfg.has_section_key("tokens", _project_key()):
			cfg.erase_section_key("tokens", _project_key())
	else:
		cfg.set_value("tokens", _project_key(), clean)
	return cfg.save(_tokens_path())
