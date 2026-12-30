class_name GafParser
extends RefCounted
## GAF binary config parser (v4/v5).
## Ported from D:\projects\cg\Pixi\src\gafs\datas\GAFAssetConfigConverter.ts

const TAG_END := 0
const TAG_DEFINE_ATLAS := 1
const TAG_DEFINE_ANIMATION_MASKS := 2
const TAG_DEFINE_ANIMATION_OBJECTS := 3
const TAG_DEFINE_ANIMATION_FRAMES := 4
const TAG_DEFINE_NAMED_PARTS := 5
const TAG_DEFINE_SEQUENCES := 6
const TAG_DEFINE_TEXT_FIELDS := 7
const TAG_DEFINE_ATLAS2 := 8
const TAG_DEFINE_STAGE := 9
const TAG_DEFINE_ANIMATION_OBJECTS2 := 10
const TAG_DEFINE_ANIMATION_MASKS2 := 11
const TAG_DEFINE_ANIMATION_FRAMES2 := 12
const TAG_DEFINE_TIMELINE := 13
const TAG_DEFINE_SOUNDS := 14
const TAG_DEFINE_ATLAS3 := 15

const FILTER_DROP_SHADOW := 0
const FILTER_BLUR := 1
const FILTER_GLOW := 2
const FILTER_COLOR_MATRIX := 6

var _bytes: GafBytes
var _config: GafTypes.GafConfig
var _current_timeline: GafTypes.GafTimelineConfig = null
var _is_timeline := false
var _default_scale := NAN
var _default_csf := NAN
var _unknown_tag_warned: Dictionary = {}


static func parse_file(path: String, asset_id: String = "", default_scale: float = NAN, default_csf: float = NAN) -> GafTypes.GafConfig:
    var bytes := FileAccess.get_file_as_bytes(path)
    if bytes.is_empty():
        var failed := GafTypes.GafConfig.new()
        failed.asset_id = asset_id
        failed.error_message = "Unable to read GAF file: %s" % path
        return failed
    if asset_id.is_empty():
        asset_id = path.get_file()
    return parse_bytes(bytes, asset_id, default_scale, default_csf)


static func parse_bytes(bytes: PackedByteArray, asset_id: String = "", default_scale: float = NAN, default_csf: float = NAN) -> GafTypes.GafConfig:
    var parser := GafParser.new()
    return parser._parse(bytes, asset_id, default_scale, default_csf)


func _parse(bytes: PackedByteArray, asset_id: String, default_scale: float, default_csf: float) -> GafTypes.GafConfig:
    _config = GafTypes.GafConfig.new()
    _config.asset_id = asset_id
    _default_scale = default_scale
    _default_csf = default_csf
    _bytes = GafBytes.new(bytes)
    _parse_header()
    if _config.error_message.is_empty():
        var guard := 0
        while _read_next_tag():
            guard += 1
            if guard > 1000000:
                _config.error_message = "GAF: tag loop guard triggered"
                break
    if _bytes.has_error() and _config.error_message.is_empty():
        _config.error_message = _bytes.error_message()
    if not _config.error_message.is_empty():
        push_error("[GAF] %s" % _config.error_message)
        return _config
    _end_parsing()
    return _config


func _parse_header() -> void:
    _config.compression = _bytes.read_u32()
    _config.version_major = _bytes.read_u8()
    _config.version_minor = _bytes.read_u8()
    _config.file_length = _bytes.read_u32()
    if _config.version_major > GafTypes.MAX_VERSION:
        _config.error_message = "Unsupported GAF version %d.%d (max %d)" % [_config.version_major, _config.version_minor, GafTypes.MAX_VERSION]
        return
    if _config.compression == GafTypes.SIGNATURE_GAC:
        _config.error_message = "Compressed GAF (GAC) is not supported yet"
        return
    if _config.version_major < 4:
        var timeline := GafTypes.GafTimelineConfig.new()
        timeline.version = "%d.%d" % [_config.version_major, _config.version_minor]
        timeline.id = "0"
        timeline.asset_id = _config.asset_id
        timeline.frames_count = _bytes.read_s16()
        timeline.bounds = Rect2(_bytes.read_float(), _bytes.read_float(), _bytes.read_float(), _bytes.read_float())
        timeline.pivot = Vector2(_bytes.read_float(), _bytes.read_float())
        _config.timelines.append(timeline)
        _current_timeline = timeline
    else:
        var count := _bytes.read_u32()
        for i in range(count):
            _config.scale_values.append(_bytes.read_float())
        count = _bytes.read_u32()
        for i in range(count):
            _config.csf_values.append(_bytes.read_float())
        if _bytes.has_error():
            _config.error_message = _bytes.error_message()


func _read_next_tag() -> bool:
    if _bytes.remaining() < 6:
        return false
    var tag_id := _bytes.read_u16()
    var tag_length := _bytes.read_u32()
    var tag_end := _bytes.position() + tag_length
    if tag_end > _bytes.size():
        _config.error_message = "GAF: tag %d length %d goes past end of file" % [tag_id, tag_length]
        return false
    if tag_id == TAG_END:
        _bytes.seek(tag_end)
        if _is_timeline:
            _is_timeline = false
            _current_timeline = null
            return true
        return false
    match tag_id:
        TAG_DEFINE_STAGE:
            _read_stage()
        TAG_DEFINE_ATLAS, TAG_DEFINE_ATLAS2, TAG_DEFINE_ATLAS3:
            _read_atlas(tag_id)
        TAG_DEFINE_ANIMATION_MASKS, TAG_DEFINE_ANIMATION_MASKS2:
            _read_masks(tag_id)
        TAG_DEFINE_ANIMATION_OBJECTS, TAG_DEFINE_ANIMATION_OBJECTS2:
            _read_objects(tag_id)
        TAG_DEFINE_ANIMATION_FRAMES, TAG_DEFINE_ANIMATION_FRAMES2:
            _read_frames(tag_id, tag_end)
        TAG_DEFINE_NAMED_PARTS:
            _read_named_parts()
        TAG_DEFINE_SEQUENCES:
            _read_sequences()
        TAG_DEFINE_TEXT_FIELDS:
            _read_text_fields()
        TAG_DEFINE_TIMELINE:
            # The timeline tag contains nested tags, so do not skip to tag_end.
            _read_timeline_tag()
            return true
        TAG_DEFINE_SOUNDS:
            _read_sounds(tag_end)
        _:
            if not _unknown_tag_warned.has(tag_id):
                _unknown_tag_warned[tag_id] = true
                _config.add_warning("Unsupported GAF tag %d (skipped)" % tag_id)
    if _bytes.position() != tag_end:
        if _bytes.position() > tag_end:
            _config.add_warning("Tag %d over-read by %d bytes" % [tag_id, _bytes.position() - tag_end])
        _bytes.seek(tag_end)
    return true


func _read_stage() -> void:
    var stage := GafTypes.GafStage.new()
    stage.fps = _bytes.read_u8()
    stage.color = _bytes.read_float()
    stage.width = _bytes.read_u16()
    stage.height = _bytes.read_u16()
    _config.stage = stage


func _read_timeline_tag() -> void:
    var timeline := GafTypes.GafTimelineConfig.new()
    timeline.version = "%d.%d" % [_config.version_major, _config.version_minor]
    timeline.id = str(_bytes.read_u32())
    timeline.asset_id = _config.asset_id
    timeline.frames_count = _bytes.read_u32()
    timeline.bounds = Rect2(_bytes.read_float(), _bytes.read_float(), _bytes.read_float(), _bytes.read_float())
    timeline.pivot = Vector2(_bytes.read_float(), _bytes.read_float())
    if _bytes.read_bool():
        timeline.linkage = _bytes.read_utf()
    _config.timelines.append(timeline)
    _current_timeline = timeline
    _is_timeline = true


func _read_atlas(tag_id: int) -> void:
    var scale := _bytes.read_float()
    if not GafMath.has_value(_config.scale_values, scale):
        _config.scale_values.append(scale)
    var atlas_scale := _config.ensure_atlas_scale(scale)

    var elements: Array = []
    var elements_by_id: Dictionary = {}
    if not atlas_scale.csfs.is_empty():
        var first: GafTypes.GafAtlasCsf = atlas_scale.csfs[0]
        if not first.elements.is_empty():
            elements = first.elements
            elements_by_id = first.elements_by_id

    var atlas_count := _bytes.read_u8()
    for i in range(atlas_count):
        var atlas_id := str(_bytes.read_u32())
        var source_count := _bytes.read_u8()
        for j in range(source_count):
            var source := _bytes.read_utf()
            var csf_value := _bytes.read_float()
            if not GafMath.has_value(_config.csf_values, csf_value):
                _config.csf_values.append(csf_value)
            var csf := atlas_scale.ensure_csf(csf_value)
            csf.add_source(atlas_id, source)
            if csf.elements.is_empty():
                csf.elements = elements
                csf.elements_by_id = elements_by_id

    var element_count := _bytes.read_u32()
    for i in range(element_count):
        var pivot := Vector2(_bytes.read_float(), _bytes.read_float())
        var top_left := Vector2(_bytes.read_float(), _bytes.read_float())
        var element_scale := Vector2.ONE
        if tag_id == TAG_DEFINE_ATLAS or tag_id == TAG_DEFINE_ATLAS2:
            var uniform_scale := _bytes.read_float()
            element_scale = Vector2(uniform_scale, uniform_scale)
        var width := _bytes.read_float()
        var height := _bytes.read_float()
        var atlas_id := str(_bytes.read_u32())
        var element_atlas_id := str(_bytes.read_u32())

        var has_scale9 := false
        var scale9 := Rect2()
        if tag_id == TAG_DEFINE_ATLAS2 or tag_id == TAG_DEFINE_ATLAS3:
            has_scale9 = _bytes.read_bool()
            if has_scale9:
                scale9 = Rect2(_bytes.read_float(), _bytes.read_float(), _bytes.read_float(), _bytes.read_float())

        var rotated := false
        var linkage := ""
        if tag_id == TAG_DEFINE_ATLAS3:
            element_scale = Vector2(_bytes.read_float(), _bytes.read_float())
            rotated = _bytes.read_bool()
            linkage = _bytes.read_utf()

        if elements_by_id.has(element_atlas_id):
            continue
        var element := GafTypes.GafAtlasElement.new(element_atlas_id, atlas_id)
        element.region = Rect2(int(top_left.x), int(top_left.y), width, height)
        element.pivot = pivot
        element.element_scale = element_scale
        element.rotated = rotated
        element.has_scale9 = has_scale9
        element.scale9_grid = scale9
        element.linkage = linkage
        elements.append(element)
        elements_by_id[element_atlas_id] = element


func _require_timeline(tag_id: int) -> bool:
    if _current_timeline != null:
        return true
    _config.add_warning("Tag %d found outside a timeline (skipped)" % tag_id)
    return false


func _read_masks(tag_id: int) -> void:
    if not _require_timeline(tag_id):
        return
    var length := _bytes.read_u32()
    for i in range(length):
        var object_id := str(_bytes.read_u32())
        var region_id := str(_bytes.read_u32())
        var type := GafTypes.ObjectType.TEXTURE
        if tag_id == TAG_DEFINE_ANIMATION_MASKS2:
            type = _read_object_type(_bytes.read_u16())
        _current_timeline.add_object(GafTypes.GafAnimationObject.new(object_id, region_id, type, true))


func _read_objects(tag_id: int) -> void:
    if not _require_timeline(tag_id):
        return
    var length := _bytes.read_u32()
    for i in range(length):
        var object_id := str(_bytes.read_u32())
        var region_id := str(_bytes.read_u32())
        var type := GafTypes.ObjectType.TEXTURE
        if tag_id == TAG_DEFINE_ANIMATION_OBJECTS2:
            type = _read_object_type(_bytes.read_u16())
        _current_timeline.add_object(GafTypes.GafAnimationObject.new(object_id, region_id, type, false))


func _read_object_type(value: int) -> int:
    match value:
        1:
            return GafTypes.ObjectType.TEXTFIELD
        2:
            return GafTypes.ObjectType.TIMELINE
        _:
            return GafTypes.ObjectType.TEXTURE


func _read_sequences() -> void:
    if _current_timeline == null:
        return
    var length := _bytes.read_u32()
    for i in range(length):
        var id := _bytes.read_utf()
        var start_frame := _bytes.read_s16()
        var end_frame := _bytes.read_s16()
        _current_timeline.add_sequence(GafTypes.GafSequence.new(id, start_frame, end_frame))


func _read_named_parts() -> void:
    if _current_timeline == null:
        return
    _current_timeline.named_parts = {}
    var length := _bytes.read_u32()
    for i in range(length):
        var part_id := str(_bytes.read_u32())
        _current_timeline.named_parts[part_id] = _bytes.read_utf()


func _read_sounds(tag_end: int) -> void:
    _config.has_sound_tag = true
    var length := maxi(0, tag_end - _bytes.position())
    if length > 0:
        _config.sound_tag_raw = _bytes.read_bytes(length)


func _read_frames(tag_id: int, tag_end: int) -> void:
    if _current_timeline == null:
        return
    var timeline := _current_timeline
    var frames_count := _bytes.read_u32()
    var prev: GafTypes.GafAnimationFrame = null
    for i in range(frames_count):
        var frame_number := _bytes.read_u32()
        var has_changes := true
        var has_actions := false
        if tag_id == TAG_DEFINE_ANIMATION_FRAMES2:
            has_changes = _bytes.read_bool()
            has_actions = _bytes.read_bool()

        var frame: GafTypes.GafAnimationFrame
        if prev != null:
            frame = prev.clone(frame_number)
            var missed := prev.frame_number + 1
            while missed < frame_number:
                timeline.frames.append(prev.clone(missed))
                missed += 1
        else:
            frame = GafTypes.GafAnimationFrame.new(frame_number)
            if frame_number > 1:
                var missed := 1
                while missed < frame_number:
                    timeline.frames.append(GafTypes.GafAnimationFrame.new(missed))
                    missed += 1

        if has_changes:
            var states_count := _bytes.read_u32()
            for j in range(states_count):
                var has_color_transform := _bytes.read_bool()
                var has_mask := _bytes.read_bool()
                var has_effect := _bytes.read_bool()
                var state_id := str(_bytes.read_u32())
                var z_index := _bytes.read_u32()
                var alpha := _bytes.read_float()
                var matrix := PackedFloat32Array([
                    _bytes.read_float(), _bytes.read_float(), _bytes.read_float(),
                    _bytes.read_float(), _bytes.read_float(), _bytes.read_float()
                ])

                var filter: GafTypes.GafColorFilter = null
                if has_color_transform:
                    if filter == null:
                        filter = GafTypes.GafColorFilter.new()
                    var params := PackedFloat32Array()
                    for k in range(7):
                        params.append(_bytes.read_float())
                    filter.color_transform = params

                if has_effect:
                    if filter == null:
                        filter = GafTypes.GafColorFilter.new()
                    var filter_length := _bytes.read_u8()
                    for k in range(filter_length):
                        var filter_type := _bytes.read_u32()
                        match filter_type:
                            FILTER_DROP_SHADOW:
                                filter.unsupported.append(filter_type)
                                _read_drop_shadow()
                            FILTER_BLUR:
                                filter.unsupported.append(filter_type)
                                _read_blur()
                            FILTER_GLOW:
                                filter.unsupported.append(filter_type)
                                _read_glow()
                            FILTER_COLOR_MATRIX:
                                _read_color_matrix(filter)
                            _:
                                filter.unsupported.append(filter_type)
                                timeline.add_warning("Unsupported GAF filter %d" % filter_type)

                var mask_id := ""
                if has_mask:
                    mask_id = str(_bytes.read_u32())

                var instance := GafTypes.GafFrameInstance.new(state_id)
                instance.update(z_index, matrix, alpha, mask_id, filter)
                if not mask_id.is_empty() and filter != null:
                    timeline.add_warning("Filters under mask are not supported")
                frame.add_instance(instance)
            frame.sort_instances()

        if has_actions:
            var actions_count := _bytes.read_u32()
            for a in range(actions_count):
                var action := GafTypes.GafFrameAction.new()
                action.type = _bytes.read_u32()
                action.scope = _bytes.read_utf()
                var params_length := _bytes.read_u32()
                if params_length > 0:
                    var raw := _bytes.read_bytes(params_length)
                    var sub := GafBytes.new(raw)
                    while sub.remaining() > 0:
                        var param: Variant = sub.read_utf()
                        if param is String and param.is_valid_int():
                            param = int(param)
                        action.params.append(param)
                frame.add_action(action)

        timeline.frames.append(frame)
        prev = frame

    if prev != null:
        var missed := prev.frame_number + 1
        while missed <= timeline.frames_count:
            timeline.frames.append(prev.clone(missed))
            missed += 1

    if _bytes.position() != tag_end:
        if _bytes.position() > tag_end:
            timeline.add_warning("Animation frames over-read by %d bytes" % (_bytes.position() - tag_end))
        _bytes.seek(tag_end)


func _read_color_value() -> Vector2:
    var argb := _bytes.read_u32()
    var alpha := floorf(float((argb >> 24) & 0xFF) * 100.0 / 255.0) / 100.0
    var color := argb & 0xFFFFFF
    return Vector2(alpha, float(color))


func _read_drop_shadow() -> void:
    _read_color_value()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_bool()
    _bytes.read_bool()


func _read_blur() -> void:
    _bytes.read_float()
    _bytes.read_float()


func _read_glow() -> void:
    _read_color_value()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_float()
    _bytes.read_bool()
    _bytes.read_bool()


func _read_color_matrix(filter: GafTypes.GafColorFilter) -> void:
    var matrix := PackedFloat32Array()
    for i in range(20):
        var value := _bytes.read_float()
        if i % 5 == 4:
            value = value / 255.0
        matrix.append(value)
    filter.color_matrix = matrix


func _read_text_fields() -> void:
    if _current_timeline == null:
        return
    var length := _bytes.read_u32()
    for i in range(length):
        var text_field := GafTypes.GafTextFieldConfig.new()
        text_field.id = str(_bytes.read_u32())
        var pivot_x := _bytes.read_float()
        var pivot_y := _bytes.read_float()
        text_field.pivot = Vector2(-pivot_x, -pivot_y)
        text_field.width = _bytes.read_float()
        text_field.height = _bytes.read_float()
        text_field.text = _bytes.read_utf()
        text_field.embed_fonts = _bytes.read_bool()
        text_field.multiline = _bytes.read_bool()
        text_field.word_wrap = _bytes.read_bool()
        if _bytes.read_bool():
            text_field.restrict = _bytes.read_utf()
        text_field.editable = _bytes.read_bool()
        text_field.selectable = _bytes.read_bool()
        text_field.display_as_password = _bytes.read_bool()
        text_field.max_chars = _bytes.read_u32()
        text_field.align = clampi(_bytes.read_u32(), 0, GafTypes.TextAlign.END)
        text_field.block_indent = _bytes.read_u32()
        text_field.bold = _bytes.read_bool()
        text_field.bullet = _bytes.read_bool()
        text_field.color = _bytes.read_u32()
        text_field.font = _bytes.read_utf()
        text_field.indent = _bytes.read_u32()
        text_field.italic = _bytes.read_bool()
        text_field.kerning = _bytes.read_bool()
        text_field.leading = _bytes.read_u32()
        text_field.left_margin = _bytes.read_u32()
        text_field.letter_spacing = _bytes.read_float()
        text_field.right_margin = _bytes.read_u32()
        text_field.size = _bytes.read_u32()
        var tab_stops := _bytes.read_u32()
        for j in range(tab_stops):
            text_field.tab_stops.append(_bytes.read_u32())
        text_field.target = _bytes.read_utf()
        text_field.underline = _bytes.read_bool()
        text_field.url = _bytes.read_utf()
        _current_timeline.add_text_field(text_field)


func _end_parsing() -> void:
    if is_nan(_config.default_scale):
        var scale_index := 0
        if not is_nan(_default_scale):
            scale_index = GafMath.find_index(_config.scale_values, _default_scale)
            if scale_index < 0:
                _config.error_message = "Requested scale %s not found in GAF" % str(_default_scale)
                return
        if scale_index < _config.scale_values.size():
            _config.default_scale = float(_config.scale_values[scale_index])

    if is_nan(_config.default_csf):
        var csf_index := 0
        if not is_nan(_default_csf):
            csf_index = GafMath.find_index(_config.csf_values, _default_csf)
            if csf_index < 0:
                _config.error_message = "Requested CSF %s not found in GAF" % str(_default_csf)
                return
        if csf_index < _config.csf_values.size():
            _config.default_csf = float(_config.csf_values[csf_index])

    for timeline in _config.timelines:
        timeline.all_texture_atlases = _config.all_texture_atlases
        timeline.stage = _config.stage
        timeline.texture_atlas = _select_atlas_scale(timeline, _config.default_scale)
        _check_missing_regions(timeline)


func _select_atlas_scale(timeline: GafTypes.GafTimelineConfig, scale: float) -> GafTypes.GafAtlasScale:
    if timeline.all_texture_atlases.is_empty():
        return null
    if is_nan(scale):
        return timeline.all_texture_atlases[0]
    for atlas_scale in timeline.all_texture_atlases:
        if absf(atlas_scale.scale - scale) < 0.00001:
            return atlas_scale
    return timeline.all_texture_atlases[0]


func _select_csf(atlas_scale: GafTypes.GafAtlasScale, csf: float) -> GafTypes.GafAtlasCsf:
    if atlas_scale == null or atlas_scale.csfs.is_empty():
        return null
    if not is_nan(csf):
        for item in atlas_scale.csfs:
            if absf(item.csf - csf) < 0.00001:
                return item
    return atlas_scale.csfs[0]


func _check_missing_regions(timeline: GafTypes.GafTimelineConfig) -> void:
    var csf := _select_csf(timeline.texture_atlas, _config.default_csf)
    if csf == null:
        return
    for animation_object in timeline.animation_objects:
        if animation_object.type == GafTypes.ObjectType.TEXTURE:
            if csf.get_element(animation_object.region_id) == null:
                timeline.add_warning("Region %s not found in texture atlas" % animation_object.region_id)
                break
