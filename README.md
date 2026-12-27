# Plugin de StellarCode para Godot 4

<p align="center"><img src="icon.png" width="96" alt="StellarCode"></p>

> **English:** Godot 4 editor plugin for [StellarCode Studio](https://stellarcodestudio.com). See and move your project's
> kanban tasks, check roadmap and versions, publish builds and write devlogs without leaving the editor.
> Install from the Asset Library or copy `addons/stellarcode` into your project, enable it in
> *Project → Project Settings → Plugins*, and paste a project-scoped MCP token from *Admin → Integrations → MCP*.
> MIT licensed.


Addon de editor (Godot 4.2 o superior, GDScript) que conecta tu juego con StellarCode Studio: ves y mueves las tareas
del tablero, consultas el roadmap y las versiones, publicas builds y escribes devlogs sin salir del editor.

Usa la API `/api/plugin/v1` de StellarCode Studio (https://stellarcodestudio.com).

## Instalación

1. Instálalo desde la AssetLib de Godot (busca «StellarCode») o copia la carpeta `addons/stellarcode` de este repo dentro de tu juego, en `res://addons/stellarcode`.
2. En Godot: **Proyecto → Configuración del proyecto → Plugins** y activa **StellarCode**.
3. Aparece el dock **StellarCode** a la derecha del editor (puedes moverlo a otro panel como cualquier dock).

## Token

1. En el panel de StellarCode entra a **Admin → Integraciones → MCP → Emitir token**.
2. Elige **Proyecto** (alcance a un solo proyecto, el de tu juego) y **Agente** `godot`.
3. Copia el token y pégalo en la pestaña **Ajustes** del dock. Pulsa **Probar conexión**.

El token vale hasta 2 semanas. Cuando vence, el plugin te avisa («Token vencido o inválido…»): emite otro en el mismo
sitio y pégalo de nuevo. También se puede revocar desde el panel.

**Las escrituras MCP deben estar encendidas** (Admin → MCP → Acceso y escrituras) para crear o mover tareas, publicar
builds y enviar devlogs. Si están apagadas, la API responde `WRITES_DISABLED` y el plugin te lo indica. La lectura
(tablero, proyecto) funciona igual.

### Dónde se guarda cada cosa

| Dato | Dónde |
| --- | --- |
| URL del servidor | `project.godot` → `stellarcode/server_url` (por defecto `https://api.stellarcodestudio.com`) |
| Proyecto elegido | `project.godot` → `stellarcode/project_id` y `stellarcode/project_title` |
| Token | Solo en tu usuario: `stellarcode_tokens.cfg` en la carpeta de configuración del editor de Godot (en Linux `~/.config/godot/`), con una entrada por proyecto. **Nunca** va en `project.godot`, así que no se sube al repositorio. |

## Pestañas

- **Tablero**: las columnas del proyecto con sus tareas (clave, título, prioridad y responsable; la descripción sale al
  pasar el ratón por el título). Mueve una tarea con ◀ ▶ o con el menú de columna. **+ Tarea** abre un formulario
  (título, descripción, prioridad y columna inicial). En docks estrechos usa el selector para ver una sola columna.
- **Proyecto**: título, estado, progreso, versión actual, resumen de tareas, datos del juego (motor, plataformas,
  géneros, enlaces), roadmap (versiones planeadas e hitos con su avance), versiones y las últimas builds.
- **Publicar**:
  - **Build**: versión semver (se valida antes de enviar; se rellena con `application/config/version` si existe),
    plataforma, canal, notas y cambios. Cambios: uno por línea con prefijo opcional `+ ` nuevas, `* ` mejoras,
    `- ` arreglos, `! ` rompe, `s ` seguridad (sin prefijo cuenta como mejora). Casillas para publicar la versión en el
    changelog y para hacer la build pública. El origen puede ser un **archivo** (elige el `.zip` de tu exportación o usa
    **Comprimir carpeta…** para crear el zip de una carpeta de exportación; se guarda en `user://stellarcode_builds/`)
    o un **enlace externo** (itch.io, Steam, Drive…).
  - **Devlog**: título, resumen opcional, contenido en Markdown y si se publica ya o queda en borrador.
- **Ajustes**: URL del servidor, token, **Probar conexión** (muestra usuario, alcance, si las escrituras están
  encendidas y el tamaño máximo de subida) y la elección del proyecto.

## Límites de tamaño

La subida directa admite hasta `max_upload_mb` (95 MB por defecto, por el límite del túnel de Cloudflare). El plugin
revisa el tamaño antes de enviar. Para builds más grandes súbelas a itch.io, Steam, Drive… y registra la build con
**Enlace externo**. Godot no informa del progreso de subida, así que durante el envío se muestra el tiempo transcurrido.

## Errores habituales

| Mensaje | Qué hacer |
| --- | --- |
| Token vencido o inválido / revocado | Emite un token nuevo en Admin → Integraciones → MCP y pégalo en Ajustes. |
| Las escrituras MCP están apagadas | Enciéndelas en Admin → MCP → Acceso y escrituras. |
| Sin permiso | Tu usuario no puede hacer eso en el proyecto (hace falta owner/admin/manager para publicar). |
| Archivo muy grande | Usa la opción «Enlace externo». |
| No se pudo conectar | Revisa la URL del servidor en Ajustes. |

## Archivos

- `addons/stellarcode/plugin.cfg`, `plugin.gd`: registro del plugin y del dock.
- `addons/stellarcode/stellar_api.gd`: cliente HTTP (JSON, multipart hecho a mano, errores `{error, code}`).
- `addons/stellarcode/stellar_config.gd`: ajustes (URL, proyecto, token fuera del proyecto).
- `addons/stellarcode/ui/*.gd`: dock y pestañas, construidos por código (sin `.tscn`).
