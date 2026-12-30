class_name GafAsset
extends RefCounted
## Parsed GAF asset: timelines + texture atlas lookups + texture loading.

var id := ""
var config: GafTypes.GafConfig
var timelines: Array = []
var timelines_by_id: Dictionary = {}
var timelines_by_linkage: Dictionary = {}
var scale := 1.0
var csf := 1.0
var source_path := ""
var base_dir := ""
var warnings: Array = []

var _texture_cache: Dictionary = {}
var _font_cache: Dictionary = {}


func _init(p_config: GafTypes.GafConfig, p_source_path: String = "") -> void:
    config = p_config
    source_path = p_source_path
    id = config.asset_id
    base_dir = p_source_path.get_base_dir() if not p_source_path.is_empty() else ""
    scale = GafMath.valid_scale(config.default_scale)
    csf = GafMath.valid_scale(config.default_csf)
    for timeline_config in config.timelines:
        var timeline := GafTimeline.new(self, timeline_config)
        timelines.append(timeline)
        timelines_by_id[timeline_config.id] = timeline
        if not timeline_config.linkage.is_empty():
            timelines_by_linkage[timeline_config.linkage] = timeline


func get_timeline_by_id(timeline_id: String) -> GafTimeline:
    return timelines_by_id.get(timeline_id)


func get_timeline_by_linkage(linkage: String) -> GafTimeline:
    return timelines_by_linkage.get(linkage)


func get_timeline(index: int) -> GafTimeline:
    if index < 0 or index >= timelines.size():
        return null
    return timelines[index]


func get_timeline_config_by_id(timeline_id: String) -> GafTypes.GafTimelineConfig:
    var timeline := get_timeline_by_id(timeline_id)
    return timeline.config if timeline != null else null


func set_scale(value: float) -> bool:
    if config.scale_values.is_empty():
        scale = value
        return true
    if not GafMath.has_value(config.scale_values, value):
        push_warning("[GAF] scale %s not available (available: %s)" % [str(value), str(config.scale_values)])
        return false
    scale = value
    return true


func set_csf(value: float) -> bool:
    if config.csf_values.is_empty():
        csf = value
        return true
    if not GafMath.has_value(config.csf_values, value):
        push_warning("[GAF] csf %s not available (available: %s)" % [str(value), str(config.csf_values)])
        return false
    csf = value
    return true


func get_atlas_scale(timeline_config: GafTypes.GafTimelineConfig) -> GafTypes.GafAtlasScale:
    var atlases: Array = timeline_config.all_texture_atlases if timeline_config != null else config.all_texture_atlases
    if atlases.is_empty():
        return null
    for item in atlases:
        if absf(item.scale - scale) < 0.00001:
            return item
    return atlases[0]


func get_atlas_csf(timeline_config: GafTypes.GafTimelineConfig) -> GafTypes.GafAtlasCsf:
    var atlas_scale := get_atlas_scale(timeline_config)
    if atlas_scale == null or atlas_scale.csfs.is_empty():
        return null
    for item in atlas_scale.csfs:
        if absf(item.csf - csf) < 0.00001:
            return item
    return atlas_scale.csfs[0]


func get_element(timeline_config: GafTypes.GafTimelineConfig, region_id: String) -> GafTypes.GafAtlasElement:
    var atlas_csf := get_atlas_csf(timeline_config)
    if atlas_csf == null:
        return null
    return atlas_csf.get_element(region_id)


func get_texture(timeline_config: GafTypes.GafTimelineConfig, region_id: String) -> Texture2D:
    var element := get_element(timeline_config, region_id)
    if element == null:
        return null
    var atlas_csf := get_atlas_csf(timeline_config)
    return atlas_csf.textures.get(element.atlas_id)


func list_texture_sources(timeline_config: GafTypes.GafTimelineConfig = null) -> Array:
    var atlas_csf := get_atlas_csf(timeline_config)
    if atlas_csf == null:
        return []
    return atlas_csf.sources.duplicate()


func ensure_textures(timeline_config: GafTypes.GafTimelineConfig = null) -> Array:
    var errors: Array = []
    var atlas_csf := get_atlas_csf(timeline_config)
    if atlas_csf == null:
        return errors
    if atlas_csf.sources.is_empty():
        return errors
    for source in atlas_csf.sources:
        if atlas_csf.textures.has(source.id):
            continue
        var path := resolve_texture_path(source.source)
        var texture := load_texture_path(path)
        if texture == null:
            var message := "Atlas texture not found: %s" % path
            errors.append(message)
            if not warnings.has(message):
                warnings.append(message)
                push_warning("[GAF] " + message)
            continue
        atlas_csf.textures[source.id] = texture
    return errors


func resolve_texture_path(source: String) -> String:
    if source.is_absolute_path() or source.begins_with("res://") or source.begins_with("user://"):
        return source
    if not base_dir.is_empty():
        return base_dir.path_join(source)
    return source


func load_texture_path(path: String) -> Texture2D:
    if _texture_cache.has(path):
        return _texture_cache[path]
    var texture: Texture2D = null
    if path.begins_with("res://") or path.begins_with("user://"):
        if ResourceLoader.exists(path):
            var resource := load(path)
            if resource is Texture2D:
                texture = resource
        if texture == null:
            var absolute := ProjectSettings.globalize_path(path)
            texture = _load_image_texture(absolute)
    else:
        texture = _load_image_texture(path)
        if texture == null and not path.begins_with("res://"):
            texture = _load_image_texture("res://" + path)
    if texture != null:
        _texture_cache[path] = texture
    return texture


func _load_image_texture(path: String) -> Texture2D:
    if path.is_empty() or not FileAccess.file_exists(path):
        return null
    var image := Image.load_from_file(path)
    if image == null or image.is_empty():
        return null
    return ImageTexture.create_from_image(image)


func get_font(font_name: String) -> Font:
    ## Resolves a GAF text field font name: GafAssetLoader.register_font() overrides first,
    ## then `<gaf dir>/fonts/<name>.ttf|otf` and `<gaf dir>/<name>.ttf|otf`.
    if font_name.is_empty():
        return null
    if _font_cache.has(font_name):
        return _font_cache[font_name]
    var registered: Variant = GafAssetLoader.fonts.get(font_name)
    if registered is Font:
        _font_cache[font_name] = registered
        return registered
    var font: Font = null
    var candidates := font_candidates(font_name)
    for path in candidates:
        font = load_font_path(path)
        if font != null:
            break
    _font_cache[font_name] = font
    if font == null:
        push_warning("[GAF] Font '%s' not found (checked: %s)" % [font_name, str(candidates)])
    return font


func font_candidates(font_name: String) -> Array:
    var paths: Array = []
    if font_name.contains("/") or font_name.get_extension().to_lower() in ["ttf", "otf", "woff", "woff2"]:
        paths.append(resolve_texture_path(font_name))
        return paths
    var dirs: Array = []
    if not base_dir.is_empty():
        dirs.append(base_dir.path_join("fonts"))
        dirs.append(base_dir)
    for dir in dirs:
        for ext in ["ttf", "otf"]:
            var path: String = str(dir).path_join("%s.%s" % [font_name, ext])
            if not paths.has(path):
                paths.append(path)
    return paths


func load_font_path(path: String) -> Font:
    if path.is_empty():
        return null
    if path.begins_with("res://") or path.begins_with("user://"):
        if ResourceLoader.exists(path):
            var resource := load(path)
            if resource is Font:
                return resource
        return _load_dynamic_font(ProjectSettings.globalize_path(path))
    var font := _load_dynamic_font(path)
    if font == null and not path.begins_with("res://"):
        font = _load_dynamic_font("res://" + path)
    return font


func _load_dynamic_font(path: String) -> Font:
    if path.is_empty() or not FileAccess.file_exists(path):
        return null
    var font := FontFile.new()
    if font.load_dynamic_font(path) != OK:
        return null
    return font


func dispose() -> void:
    timelines.clear()
    timelines_by_id.clear()
    timelines_by_linkage.clear()
    if config != null:
        for atlas_scale in config.all_texture_atlases:
            for atlas_csf in atlas_scale.csfs:
                atlas_csf.textures.clear()
                atlas_csf.elements.clear()
                atlas_csf.elements_by_id.clear()
    _texture_cache.clear()
    _font_cache.clear()
    config = null
