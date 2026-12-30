class_name GafFilter
extends RefCounted
## Builds colorTransform / colorMatrix shader materials for GAF frame filters.
## Blur / glow / drop shadow are parsed and logged but not rendered yet.

const SHADER_PATH := "res://addons/gaf_player/shaders/gaf_color_filter.gdshader"

static var _shader: Shader = null
static var _material_cache: Dictionary = {}
static var _warned: Dictionary = {}


static func make_material(filter: GafTypes.GafColorFilter) -> ShaderMaterial:
    if filter == null:
        return null
    for unsupported in filter.unsupported:
        _warn_unsupported(int(unsupported))
    if not filter.has_color_effect():
        return null
    var rows := _build_rows(filter)
    var key := _make_key(rows)
    if _material_cache.has(key):
        return _material_cache[key]
    var material := ShaderMaterial.new()
    material.shader = _get_shader()
    for i in range(4):
        var row: PackedFloat32Array = rows[i]
        material.set_shader_parameter("cm_row%d" % i, Vector4(row[0], row[1], row[2], row[3]))
    var row0: PackedFloat32Array = rows[0]
    var row1: PackedFloat32Array = rows[1]
    var row2: PackedFloat32Array = rows[2]
    var row3: PackedFloat32Array = rows[3]
    material.set_shader_parameter("cm_offset", Vector4(row0[4], row1[4], row2[4], row3[4]))
    material.set_shader_parameter("gaf_clamp", true)
    _material_cache[key] = material
    return material


static func reset_cache() -> void:
    _material_cache.clear()
    _warned.clear()


static func _get_shader() -> Shader:
    if _shader == null:
        _shader = load(SHADER_PATH)
    return _shader


static func _warn_unsupported(filter_type: int) -> void:
    if _warned.has(filter_type):
        return
    _warned[filter_type] = true
    var name := "filter %d" % filter_type
    match filter_type:
        GafTypes.FilterType.BLUR:
            name = "blur filter"
        GafTypes.FilterType.GLOW:
            name = "glow filter"
        GafTypes.FilterType.DROP_SHADOW:
            name = "drop shadow filter"
    push_warning("[GAF] %s is parsed but not rendered yet (shader hook pending)" % name)


static func _build_rows(filter: GafTypes.GafColorFilter) -> Array:
    var matrix := _identity_matrix()
    if filter.color_transform.size() == 7:
        var ct := filter.color_transform
        matrix = PackedFloat32Array([
            ct[0], 0.0, 0.0, 0.0, ct[1],
            0.0, ct[2], 0.0, 0.0, ct[3],
            0.0, 0.0, ct[4], 0.0, ct[5],
            0.0, 0.0, 0.0, ct[6], 0.0
        ])
    if filter.color_matrix.size() == 20:
        matrix = _multiply(filter.color_matrix, matrix)
    var rows: Array = []
    for i in range(4):
        rows.append(PackedFloat32Array([
            matrix[i * 5 + 0], matrix[i * 5 + 1], matrix[i * 5 + 2], matrix[i * 5 + 3], matrix[i * 5 + 4]
        ]))
    return rows


static func _identity_matrix() -> PackedFloat32Array:
    return PackedFloat32Array([
        1.0, 0.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0
    ])


static func _multiply(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
    var out := PackedFloat32Array()
    out.resize(20)
    for row in range(4):
        for col in range(4):
            var sum := 0.0
            for k in range(4):
                sum += a[row * 5 + k] * b[k * 5 + col]
            out[row * 5 + col] = sum
        var offset := a[row * 5 + 4]
        for k in range(4):
            offset += a[row * 5 + k] * b[k * 5 + 4]
        out[row * 5 + 4] = offset
    return out


static func _make_key(rows: Array) -> String:
    var parts: PackedStringArray = []
    for row in rows:
        for value in row:
            parts.append("%.6f" % value)
    return ",".join(parts)
