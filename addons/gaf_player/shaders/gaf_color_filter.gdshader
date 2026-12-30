shader_type canvas_item;

// GAF colorTransform + colorMatrix filter.
// Rows are 4x4 coefficient vectors, offset is the 5th column.
uniform vec4 cm_row0 = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 cm_row1 = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec4 cm_row2 = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 cm_row3 = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 cm_offset = vec4(0.0);
uniform bool gaf_clamp = true;

void fragment() {
    vec4 src = texture(TEXTURE, UV) * COLOR;
    vec4 result = vec4(
        dot(cm_row0, src),
        dot(cm_row1, src),
        dot(cm_row2, src),
        dot(cm_row3, src)
    ) + cm_offset;
    COLOR = gaf_clamp ? clamp(result, vec4(0.0), vec4(1.0)) : result;
}
