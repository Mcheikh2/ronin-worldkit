@tool
extends EditorInspectorPlugin
## Adds a preview panel at the top of the inspector of every WorldKitParams resource.


func _can_handle(object: Object) -> bool:
	return object is WorldKitParams


func _parse_begin(object: Object) -> void:
	var panel: Control = preload("res://addons/ronin_worldkit/editor/preview_panel.gd").new()
	panel.set("params", object)
	add_custom_control(panel)
