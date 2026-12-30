class_name GafAssetLoader
extends RefCounted
## Loads .gaf files and their external PNG atlases, with a simple path cache.

static var _cache: Dictionary = {}
## Optional font overrides: GAF font name -> Font resource, checked before the
## files next to the .gaf (see GafAsset.get_font).
static var fonts: Dictionary = {}


static func register_font(font_name: String, font: Font) -> void:
    fonts[font_name] = font


static func load_asset(path: String, options: Dictionary = {}) -> GafAsset:
    if _cache.has(path):
        return _cache[path]
    var scale := float(options.get("scale", NAN))
    var csf := float(options.get("csf", NAN))
    var bytes := PackedByteArray()
    if ResourceLoader.exists(path):
        var resource := load(path)
        if resource is GafFileResource:
            bytes = resource.data
    if bytes.is_empty():
        bytes = FileAccess.get_file_as_bytes(path)
    if bytes.is_empty():
        push_error("[GAF] Failed to read %s" % path)
        return null
    var config := GafParser.parse_bytes(bytes, path.get_file(), scale, csf)
    if not config.error_message.is_empty():
        push_error("[GAF] Failed to load %s: %s" % [path, config.error_message])
        return null
    var asset := GafAsset.new(config, path)
    asset.ensure_textures()
    _cache[path] = asset
    return asset


static func load_from_bytes(bytes: PackedByteArray, base_dir: String, asset_id: String = "", options: Dictionary = {}) -> GafAsset:
    var scale := float(options.get("scale", NAN))
    var csf := float(options.get("csf", NAN))
    var config := GafParser.parse_bytes(bytes, asset_id, scale, csf)
    if not config.error_message.is_empty():
        push_error("[GAF] Failed to parse %s: %s" % [asset_id, config.error_message])
        return null
    var asset := GafAsset.new(config, base_dir.path_join(asset_id))
    asset.base_dir = base_dir
    asset.ensure_textures()
    return asset


static func get_cached(path: String) -> GafAsset:
    return _cache.get(path)


static func unload(path: String) -> void:
    var asset: GafAsset = _cache.get(path)
    if asset != null:
        asset.dispose()
        _cache.erase(path)


static func clear_cache() -> void:
    for asset in _cache.values():
        asset.dispose()
    _cache.clear()
