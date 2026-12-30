@tool
extends EditorPlugin
## GAF Player editor plugin: registers the optional .gaf importer.

var _importer: EditorImportPlugin = null


func _enter_tree() -> void:
    _importer = preload("res://addons/gaf_player/import/gaf_importer.gd").new()
    add_import_plugin(_importer)


func _exit_tree() -> void:
    if _importer != null:
        remove_import_plugin(_importer)
        _importer = null
