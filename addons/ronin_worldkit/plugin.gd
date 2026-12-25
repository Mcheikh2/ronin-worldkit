@tool
extends EditorPlugin
## Registers the WorldKitParams inspector preview.

var _inspector: EditorInspectorPlugin


func _enter_tree() -> void:
	_inspector = preload("res://addons/ronin_worldkit/editor/params_inspector.gd").new()
	add_inspector_plugin(_inspector)


func _exit_tree() -> void:
	if _inspector != null:
		remove_inspector_plugin(_inspector)
		_inspector = null
