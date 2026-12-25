@tool
extends EditorPlugin
## Registers the WorldKitParams inspector preview.
##
## Starting the editor with `-- --worldkit-inspect=res://path/to/params.tres` opens that resource in the
## inspector once the editor is up (used to capture the documentation screenshot of the preview panel).

var _inspector: EditorInspectorPlugin


func _enter_tree() -> void:
	_inspector = preload("res://addons/ronin_worldkit/editor/params_inspector.gd").new()
	add_inspector_plugin(_inspector)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--worldkit-inspect="):
			_inspect_when_ready.call_deferred(arg.substr(19))


func _exit_tree() -> void:
	if _inspector != null:
		remove_inspector_plugin(_inspector)
		_inspector = null


func _inspect_when_ready(path: String) -> void:
	var res: Resource = load(path)
	if res == null:
		push_warning("WorldKit: --worldkit-inspect could not load " + path)
		return
	EditorInterface.edit_resource(res)
