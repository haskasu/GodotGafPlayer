class_name GafTimeline
extends RefCounted
## Facade around GafTypes.GafTimelineConfig, mirrors the Pixi GAFTimeline.

var asset: GafAsset
var config: GafTypes.GafTimelineConfig


func _init(p_asset: GafAsset, p_config: GafTypes.GafTimelineConfig) -> void:
    asset = p_asset
    config = p_config


func get_id() -> String:
    return config.id


func get_linkage() -> String:
    return config.linkage


func get_fps() -> float:
    if config.stage != null and config.stage.fps > 0:
        return float(config.stage.fps)
    return 60.0


func get_scale() -> float:
    return asset.scale if asset != null else 1.0


func get_csf() -> float:
    return asset.csf if asset != null else 1.0


func get_element(region_id: String) -> GafTypes.GafAtlasElement:
    if asset == null:
        return null
    return asset.get_element(config, region_id)


func get_texture(region_id: String) -> Texture2D:
    if asset == null:
        return null
    return asset.get_texture(config, region_id)


func get_texture_by_name(part_name: String) -> Texture2D:
    var part_id := config.get_named_part_id(part_name)
    if part_id.is_empty():
        return null
    var animation_object := config.get_object(part_id)
    if animation_object == null:
        return null
    return get_texture(animation_object.region_id)
