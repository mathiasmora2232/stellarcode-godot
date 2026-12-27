@tool
extends EditorPlugin

## Punto de entrada del addon: agrega el dock de StellarCode a la derecha del editor.

const Dock := preload("res://addons/stellarcode/ui/dock.gd")

var _dock: Control


func _enter_tree() -> void:
	_dock = Dock.new()
	_dock.name = "StellarCode"
	add_control_to_dock(EditorPlugin.DOCK_SLOT_RIGHT_UL, _dock)


func _exit_tree() -> void:
	if is_instance_valid(_dock):
		remove_control_from_docks(_dock)
		_dock.queue_free()
	_dock = null
