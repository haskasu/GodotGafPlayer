@tool
extends EditorImportPlugin
## Optional .gaf importer: wraps the raw bytes in GafFileResource so the file is
## included in exports without an export filter.

func _get_importer_name() -> String:
    return "gaf_player.gaf"


func _get_visible_name() -> String:
    return "GAF Animation"


func _get_recognized_extensions() -> PackedStringArray:
    return PackedStringArray(["gaf"])


func _get_save_extension() -> String:
    return "res"


func _get_resource_type() -> String:
    return "Resource"


func _get_preset_count() -> int:
    return 1


func _get_preset_name(preset_index: int) -> String:
    return "Default"


func _get_import_options(path: String, preset_index: int) -> Array[Dictionary]:
    return []


func _get_option_visibility(path: String, option_name: StringName, options: Dictionary) -> bool:
    return true


func _get_priority() -> float:
    return 1.0


func _get_dependencies(path: String, options: Dictionary) -> PackedStringArray:
    var deps := PackedStringArray()
    var config := GafParser.parse_file(path)
    if not config.error_message.is_empty():
        return deps
    var base_dir := path.get_base_dir()
    for atlas_scale in config.all_texture_atlases:
        for atlas_csf in atlas_scale.csfs:
            for source in atlas_csf.sources:
                if source.source == "no_atlas" or source.source.is_empty():
                    continue
                var dep: String = source.source
                if not dep.begins_with("res://") and not dep.begins_with("user://"):
                    dep = base_dir.path_join(dep)
                if not deps.has(dep):
                    deps.append(dep)
    return deps


func _import(source_file: String, save_path: String, options: Dictionary, platform_variants: Array[String], gen_files: Array[String]) -> Error:
    var bytes := FileAccess.get_file_as_bytes(source_file)
    if bytes.is_empty():
        push_error("[GAF] import: cannot read " + source_file)
        return ERR_FILE_CANT_READ
    var resource := GafFileResource.new()
    resource.data = bytes
    resource.file_name = source_file.get_file()
    var error := ResourceSaver.save(resource, "%s.%s" % [save_path, _get_save_extension()])
    return error
