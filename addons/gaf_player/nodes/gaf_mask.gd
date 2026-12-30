class_name GafMask
extends Node2D
## Alpha mask wrapper.
## CLIP_CHILDREN_ONLY uses this node's own drawing as the mask and does not draw it.

var texture: Texture2D = null
var region := Rect2()
var rotated := false
var element_scale := Vector2.ONE
var mask_transform := Transform2D.IDENTITY


func setup() -> void:
    clip_children = CanvasItem.CLIP_CHILDREN_ONLY
    visible = false


func set_mask_state(p_element: GafTypes.GafAtlasElement, p_texture: Texture2D, p_transform: Transform2D) -> void:
    if p_element == null or p_texture == null:
        texture = null
        return
    texture = p_texture
    region = p_element.region
    rotated = p_element.rotated
    element_scale = p_element.element_scale
    mask_transform = p_transform
    queue_redraw()


func _draw() -> void:
    if texture == null:
        return
    draw_set_transform_matrix(mask_transform)
    var size := GafMath.draw_size(region, element_scale, rotated)
    draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), region, Color.WHITE, rotated)
