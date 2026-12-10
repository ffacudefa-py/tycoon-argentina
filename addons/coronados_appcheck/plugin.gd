@tool
extends EditorPlugin
## Suma bin/coronados-appcheck.aar y la librería Play Integrity al exportar para Android.

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = preload("export_plugin.gd").new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
