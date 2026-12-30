class_name GafTextField
extends Node2D
## Minimal GAF dynamic text field (Label based).
## The GAF font name is resolved by GafAsset.get_font(); without a match the default theme font is used.

var config: GafTypes.GafTextFieldConfig = null
var label: Label = null

var _color_filter: GafTypes.GafColorFilter = null


func setup(p_config: GafTypes.GafTextFieldConfig, p_font: Font = null) -> void:
    config = p_config
    label = Label.new()
    label.name = "Label"
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    label.text = config.text
    label.horizontal_alignment = _alignment(config.align)
    label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if config.word_wrap else TextServer.AUTOWRAP_OFF
    if p_font != null:
        label.add_theme_font_override("font", p_font)
    label.add_theme_font_size_override("font_size", maxi(1, config.size))
    label.add_theme_color_override("font_color", _color_from_rgb(config.color))
    var size := Vector2(maxf(1.0, config.width), maxf(1.0, config.height))
    label.size = size
    label.custom_minimum_size = size
    add_child(label)


func set_color_filter(filter: GafTypes.GafColorFilter) -> void:
    if filter == _color_filter:
        return
    _color_filter = filter
    if label == null:
        return
    if filter == null or not filter.has_color_effect():
        label.material = null
        return
    label.material = GafFilter.make_material(filter)


func set_text(value: String) -> void:
    if label != null:
        label.text = value


func _alignment(value: int) -> HorizontalAlignment:
    match value:
        GafTypes.TextAlign.RIGHT, GafTypes.TextAlign.END:
            return HORIZONTAL_ALIGNMENT_RIGHT
        GafTypes.TextAlign.CENTER:
            return HORIZONTAL_ALIGNMENT_CENTER
        GafTypes.TextAlign.JUSTIFY:
            return HORIZONTAL_ALIGNMENT_FILL
        _:
            return HORIZONTAL_ALIGNMENT_LEFT


func _color_from_rgb(value: int) -> Color:
    return Color8((value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF, 255)
