@tool
extends Node

## Cliente HTTP de la API del plugin (<base>/api/plugin/v1).
## Todas las llamadas son asíncronas: `var r := await api.get_json("/whoami")`.
## Devuelven siempre un Dictionary:
##   { "ok": bool, "status": int, "data": Variant, "error": String, "code": String }

const Config := preload("res://addons/stellarcode/stellar_config.gd")

const API_PREFIX := "/api/plugin/v1"
const CLIENT_HEADER := "X-MCP-Client: godot-plugin/1.0"
const JSON_TIMEOUT_S := 30.0

## Último whoami correcto (sirve para saber max_upload_mb y writes_enabled).
var whoami: Dictionary = {}


func base_url() -> String:
	return Config.get_server_url() + API_PREFIX


func has_token() -> bool:
	return not Config.get_token().is_empty()


func _headers(content_type: String) -> PackedStringArray:
	var h := PackedStringArray([
		"Authorization: Bearer " + Config.get_token(),
		CLIENT_HEADER,
		"Accept: application/json",
	])
	if not content_type.is_empty():
		h.append("Content-Type: " + content_type)
	return h


# ---------------------------------------------------------------- llamadas públicas

func get_json(path: String) -> Dictionary:
	return await _send(path, HTTPClient.METHOD_GET, PackedByteArray(), "", JSON_TIMEOUT_S)


func post_json(path: String, body: Dictionary) -> Dictionary:
	return await _send(path, HTTPClient.METHOD_POST, JSON.stringify(body).to_utf8_buffer(), "application/json", JSON_TIMEOUT_S)


func patch_json(path: String, body: Dictionary) -> Dictionary:
	return await _send(path, HTTPClient.METHOD_PATCH, JSON.stringify(body).to_utf8_buffer(), "application/json", JSON_TIMEOUT_S)


## Envía multipart/form-data. `fields`: nombre -> valor (se convierte a texto).
## `file_field`/`file_name`/`file_bytes`: el archivo (opcional si file_bytes está vacío).
func post_multipart(path: String, fields: Dictionary, file_field: String, file_name: String, file_bytes: PackedByteArray) -> Dictionary:
	var boundary := "----StellarCodeGodot%d%d" % [Time.get_ticks_usec(), randi()]
	var body := PackedByteArray()
	for key in fields.keys():
		var part := "--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, _escape_quotes(str(key)), _field_to_text(fields[key])]
		body.append_array(part.to_utf8_buffer())
	if not file_bytes.is_empty():
		var head := "--%s\r\nContent-Disposition: form-data; name=\"%s\"; filename=\"%s\"\r\nContent-Type: %s\r\n\r\n" % [
			boundary, _escape_quotes(file_field), _escape_quotes(file_name), _mime_for(file_name)]
		body.append_array(head.to_utf8_buffer())
		body.append_array(file_bytes)
		body.append_array("\r\n".to_utf8_buffer())
	body.append_array(("--%s--\r\n" % boundary).to_utf8_buffer())
	# Sin timeout: una subida grande puede tardar varios minutos.
	return await _send(path, HTTPClient.METHOD_POST, body, "multipart/form-data; boundary=" + boundary, 0.0)


## Prueba la conexión y guarda el resultado en `whoami`.
func fetch_whoami() -> Dictionary:
	var r: Dictionary = await get_json("/whoami")
	if r.ok and r.data is Dictionary:
		whoami = r.data
	return r


func max_upload_mb() -> float:
	return float(whoami.get("max_upload_mb", 95))


# ---------------------------------------------------------------- internos

func _send(path: String, method: int, body: PackedByteArray, content_type: String, timeout_s: float) -> Dictionary:
	if not has_token():
		return _fail(0, "NO_TOKEN", "Falta el token. Pégalo en la pestaña Ajustes (se emite en Admin → Integraciones → MCP).")
	var http := HTTPRequest.new()
	http.timeout = timeout_s
	http.use_threads = true
	add_child(http)
	var url := base_url() + path
	var err := http.request_raw(url, _headers(content_type), method, body)
	if err != OK:
		http.queue_free()
		return _fail(0, "REQUEST_ERROR", "No se pudo iniciar la petición (%s). Revisa la URL del servidor: %s" % [error_string(err), url])
	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	var raw: PackedByteArray = res[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		return _fail(0, "NETWORK", _network_message(result))

	var text := raw.get_string_from_utf8()
	var data: Variant = null
	if not text.strip_edges().is_empty():
		data = JSON.parse_string(text)
	if status >= 200 and status < 300:
		return {"ok": true, "status": status, "data": data, "error": "", "code": ""}

	var code := ""
	var msg := ""
	if data is Dictionary:
		code = str(data.get("code", ""))
		msg = str(data.get("error", ""))
	if msg.is_empty():
		msg = "HTTP %d" % status
	return _fail(status, code, friendly_error(status, code, msg))


func _fail(status: int, code: String, msg: String) -> Dictionary:
	return {"ok": false, "status": status, "data": null, "error": msg, "code": code}


## Traduce los errores de la API a mensajes accionables.
func friendly_error(status: int, code: String, msg: String) -> String:
	match status:
		401:
			if code == "TOKEN_REVOKED":
				return "El token fue revocado. Emite uno nuevo en Admin → Integraciones → MCP y pégalo en Ajustes."
			if code == "TOKEN_NOT_MCP":
				return "Ese token no es un token MCP. Emítelo en Admin → Integraciones → MCP (proyecto + agente «godot»)."
			return "Token vencido o inválido (%s). Renueva el token en Admin → Integraciones → MCP y pégalo en Ajustes." % (code if not code.is_empty() else msg)
		403:
			if code == "WRITES_DISABLED":
				return "Las escrituras MCP están apagadas. Enciéndelas en Admin → MCP → Acceso y escrituras y vuelve a intentarlo."
			return "Sin permiso: %s" % msg
		404:
			return "No encontrado: %s (¿el proyecto elegido existe y está dentro del alcance del token?)" % msg
		413:
			return "El archivo es muy grande para subirlo (límite %d MB). Súbelo a itch/Drive/Steam y usa la opción «Enlace»." % int(max_upload_mb())
		400:
			return "Datos inválidos: %s" % msg
	if status >= 500:
		return "Error del servidor (%d): %s" % [status, msg]
	return msg


func _network_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE:
			return "No se pudo conectar con %s. Revisa la URL del servidor y tu conexión." % Config.get_server_url()
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Error TLS/HTTPS al conectar con %s." % Config.get_server_url()
		HTTPRequest.RESULT_TIMEOUT:
			return "El servidor tardó demasiado en responder."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Se cortó la conexión (¿archivo demasiado grande para el túnel? Usa un enlace)."
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "La respuesta del servidor es demasiado grande."
	return "Error de red (código %d)." % result


static func _escape_quotes(s: String) -> String:
	return s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\r", "").replace("\n", " ")


static func _field_to_text(v: Variant) -> String:
	if v is bool:
		return "true" if v else "false"
	if v is Array or v is Dictionary:
		return JSON.stringify(v)
	return str(v)


static func _mime_for(file_name: String) -> String:
	match file_name.get_extension().to_lower():
		"zip":
			return "application/zip"
		"apk", "aab":
			return "application/vnd.android.package-archive"
		"exe":
			return "application/vnd.microsoft.portable-executable"
	return "application/octet-stream"
