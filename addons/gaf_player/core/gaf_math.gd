class_name GafMath
extends RefCounted
## Transform helpers shared by sprites / masks / movie clips.


static func transform_from_matrix(values: PackedFloat32Array, position_scale: float) -> Transform2D:
    if values.size() < 6:
        return Transform2D.IDENTITY
    return Transform2D(
        Vector2(values[0], values[1]),
        Vector2(values[2], values[3]),
        Vector2(values[4] * position_scale, values[5] * position_scale)
    )


static func pivot_transform(pivot: Vector2, element_scale: Vector2) -> Transform2D:
    var sx := element_scale.x if not is_zero_approx(element_scale.x) else 1.0
    var sy := element_scale.y if not is_zero_approx(element_scale.y) else 1.0
    return Transform2D(
        Vector2(1.0 / sx, 0.0),
        Vector2(0.0, 1.0 / sy),
        Vector2(-pivot.x / sx, -pivot.y / sy)
    )


static func local_transform(values: PackedFloat32Array, pivot: Vector2, element_scale: Vector2, position_scale: float) -> Transform2D:
    return transform_from_matrix(values, position_scale) * pivot_transform(pivot, element_scale)


static func draw_size(region: Rect2, element_scale: Vector2, rotated: bool) -> Vector2:
    var sx := element_scale.x if not is_zero_approx(element_scale.x) else 1.0
    var sy := element_scale.y if not is_zero_approx(element_scale.y) else 1.0
    if rotated:
        return Vector2(region.size.y / sx, region.size.x / sy)
    return Vector2(region.size.x / sx, region.size.y / sy)


static func find_index(values: Array, target: float) -> int:
    for i in range(values.size()):
        if absf(float(values[i]) - target) < 0.00001:
            return i
    return -1


static func has_value(values: Array, target: float) -> bool:
    return find_index(values, target) >= 0


static func valid_scale(value: float) -> float:
    if is_nan(value) or is_zero_approx(value):
        return 1.0
    return value
