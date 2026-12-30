class_name GafSprite
extends Node2D
## Draws one GAF atlas region (supports rotated regions and element scale).

var texture: Texture2D = null
var region := Rect2()
var rotated := false
var element_scale := Vector2.ONE
var element: GafTypes.GafAtlasElement = null

var _color_filter: GafTypes.GafColorFilter = null


func setup(p_element: GafTypes.GafAtlasElement, p_texture: Texture2D) -> void:
    element = p_element
    texture = p_texture
    if p_element != null:
        region = p_element.region
        rotated = p_element.rotated
        element_scale = p_element.element_scale
    queue_redraw()


func set_color_filter(filter: GafTypes.GafColorFilter) -> void:
    if filter == _color_filter:
        return
    _color_filter = filter
    if filter == null or not filter.has_color_effect():
        material = null
        return
    material = GafFilter.make_material(filter)


func _draw() -> void:
    if texture == null:
        return
    var size := GafMath.draw_size(region, element_scale, rotated)
    draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), region, Color.WHITE, rotated)
