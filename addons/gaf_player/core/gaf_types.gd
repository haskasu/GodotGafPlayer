class_name GafTypes
extends RefCounted
## Data model for GAF configs. Mirrors the Pixi implementation classes.

const MAX_VERSION := 5
const SIGNATURE_GAC := 0x00474143

enum ObjectType { TEXTURE = 0, TEXTFIELD = 1, TIMELINE = 2 }
enum FilterType { DROP_SHADOW = 0, BLUR = 1, GLOW = 2, COLOR_MATRIX = 6 }
enum ActionType { STOP = 0, PLAY = 1, GOTO_AND_STOP = 2, GOTO_AND_PLAY = 3, DISPATCH_EVENT = 4 }
enum TextAlign { LEFT = 0, RIGHT = 1, CENTER = 2, JUSTIFY = 3, START = 4, END = 5 }


class GafStage extends RefCounted:
    var fps := 60
    var color := 0.0
    var width := 0
    var height := 0


class GafSoundItem extends RefCounted:
    var sound_id := 0
    var name := ""
    var format := 0
    var raw_tail := PackedByteArray()


class GafSequence extends RefCounted:
    var id := ""
    var start_frame := 1
    var end_frame := 1

    func _init(p_id: String = "", p_start: int = 1, p_end: int = 1) -> void:
        id = p_id
        start_frame = p_start
        end_frame = p_end

    func is_sequence_frame(frame: int) -> bool:
        return frame >= start_frame and frame <= end_frame


class GafFrameAction extends RefCounted:
    var type := 0
    var scope := ""
    var params: Array = []


class GafColorFilter extends RefCounted:
    ## 7 floats: mult r/g/b/a plus add r/g/b (Pixi colorTransform order).
    var color_transform := PackedFloat32Array()
    ## 20 floats, row-major 4x5 (offsets already divided by 255).
    var color_matrix := PackedFloat32Array()
    ## Parsed but not rendered yet: blur / glow / drop shadow.
    var unsupported: Array = []

    func has_color_effect() -> bool:
        return color_transform.size() == 7 or color_matrix.size() == 20

    func clone() -> GafColorFilter:
        var result := GafColorFilter.new()
        result.color_transform = color_transform.duplicate()
        result.color_matrix = color_matrix.duplicate()
        result.unsupported = unsupported.duplicate()
        return result


class GafFrameInstance extends RefCounted:
    var id := ""
    var z_index := 0
    var matrix := PackedFloat32Array([1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
    var alpha := 1.0
    var mask_id := ""
    var filter: GafColorFilter = null

    func _init(p_id: String = "") -> void:
        id = p_id

    func update(p_z: int, p_matrix: PackedFloat32Array, p_alpha: float, p_mask_id: String, p_filter: GafColorFilter) -> void:
        z_index = p_z
        matrix = p_matrix
        alpha = p_alpha
        mask_id = p_mask_id
        filter = p_filter

    func clone() -> GafFrameInstance:
        var result := GafFrameInstance.new(id)
        result.update(z_index, matrix.duplicate(), alpha, mask_id, filter.clone() if filter != null else null)
        return result


class GafAnimationFrame extends RefCounted:
    var frame_number := 0
    var instances: Array = []
    var instances_by_id: Dictionary = {}
    var actions: Array = []

    func _init(p_frame_number: int = 0) -> void:
        frame_number = p_frame_number

    func clone(p_frame_number: int) -> GafAnimationFrame:
        var result := GafAnimationFrame.new(p_frame_number)
        for instance in instances:
            result.add_instance(instance)
        return result

    func add_instance(instance: GafFrameInstance) -> void:
        var existing: Variant = instances_by_id.get(instance.id)
        if existing != null:
            if instance.alpha != 0.0:
                var index := instances.find(existing)
                if index >= 0:
                    instances[index] = instance
                instances_by_id[instance.id] = instance
            else:
                var index := instances.find(existing)
                if index >= 0:
                    if index == instances.size() - 1:
                        instances.pop_back()
                    else:
                        instances[index] = instances.pop_back()
                instances_by_id.erase(instance.id)
        else:
            instances.append(instance)
            instances_by_id[instance.id] = instance

    func add_action(action: GafFrameAction) -> void:
        actions.append(action)

    func sort_instances() -> void:
        var decorated: Array = []
        for i in range(instances.size()):
            decorated.append([instances[i].z_index, i, instances[i]])
        decorated.sort_custom(func(a, b):
            if a[0] == b[0]:
                return a[1] < b[1]
            return a[0] < b[0]
        )
        instances.clear()
        for entry in decorated:
            instances.append(entry[2])

    func get_instance_by_id(p_id: String) -> GafFrameInstance:
        return instances_by_id.get(p_id)


class GafAnimationObject extends RefCounted:
    var instance_id := ""
    var region_id := ""
    var type := ObjectType.TEXTURE
    var is_mask := false
    var max_size := Vector2.ZERO

    func _init(p_instance_id: String = "", p_region_id: String = "", p_type: int = ObjectType.TEXTURE, p_is_mask: bool = false) -> void:
        instance_id = p_instance_id
        region_id = p_region_id
        type = p_type
        is_mask = p_is_mask


class GafTextFieldConfig extends RefCounted:
    var id := ""
    var text := ""
    var pivot := Vector2.ZERO
    var width := 0.0
    var height := 0.0
    var embed_fonts := false
    var multiline := false
    var word_wrap := false
    var restrict := ""
    var editable := false
    var selectable := false
    var display_as_password := false
    var max_chars := 0
    var align := TextAlign.LEFT
    var block_indent := 0
    var bold := false
    var bullet := false
    var color := 0x000000
    var font := ""
    var indent := 0
    var italic := false
    var kerning := false
    var leading := 0
    var left_margin := 0
    var letter_spacing := 0.0
    var right_margin := 0
    var size := 0
    var tab_stops: Array = []
    var target := ""
    var underline := false
    var url := ""


class GafAtlasElement extends RefCounted:
    var id := ""
    var atlas_id := ""
    var region := Rect2()
    var pivot := Vector2.ZERO
    var element_scale := Vector2.ONE
    var rotated := false
    var has_scale9 := false
    var scale9_grid := Rect2()
    var linkage := ""

    func _init(p_id: String = "", p_atlas_id: String = "") -> void:
        id = p_id
        atlas_id = p_atlas_id


class GafAtlasSource extends RefCounted:
    var id := ""
    var source := ""

    func _init(p_id: String = "", p_source: String = "") -> void:
        id = p_id
        source = p_source


class GafAtlasCsf extends RefCounted:
    var csf := 1.0
    var scale := 1.0
    var sources: Array = []
    var source_by_id: Dictionary = {}
    var elements: Array = []
    var elements_by_id: Dictionary = {}
    ## Source id -> Texture2D. Filled by GafAsset / GafAssetLoader.
    var textures: Dictionary = {}

    func _init(p_csf: float = 1.0, p_scale: float = 1.0) -> void:
        csf = p_csf
        scale = p_scale

    func add_source(p_id: String, p_source: String) -> void:
        if source_by_id.has(p_id):
            return
        var item := GafAtlasSource.new(p_id, p_source)
        sources.append(item)
        source_by_id[p_id] = item

    func get_source(p_id: String) -> GafAtlasSource:
        return source_by_id.get(p_id)

    func add_element(element: GafAtlasElement) -> void:
        if elements_by_id.has(element.id):
            return
        elements.append(element)
        elements_by_id[element.id] = element

    func get_element(p_id: String) -> GafAtlasElement:
        return elements_by_id.get(p_id)


class GafAtlasScale extends RefCounted:
    var scale := 1.0
    var csfs: Array = []

    func _init(p_scale: float = 1.0) -> void:
        scale = p_scale

    func get_csf(p_csf: float) -> GafAtlasCsf:
        for item in csfs:
            if absf(item.csf - p_csf) < 0.00001:
                return item
        return null

    func ensure_csf(p_csf: float) -> GafAtlasCsf:
        var item := get_csf(p_csf)
        if item == null:
            item = GafAtlasCsf.new(p_csf, scale)
            csfs.append(item)
        return item


class GafTimelineConfig extends RefCounted:
    var id := ""
    var asset_id := ""
    var version := ""
    var frames_count := 0
    var bounds := Rect2()
    var pivot := Vector2.ZERO
    var linkage := ""
    var animation_objects: Array = []
    var animation_objects_by_id: Dictionary = {}
    var frames: Array = []
    var sequences: Array = []
    var named_parts: Dictionary = {}
    var text_fields: Array = []
    var text_fields_by_id: Dictionary = {}
    var all_texture_atlases: Array = []
    var texture_atlas: GafAtlasScale = null
    var stage: GafStage = null
    var warnings: Array = []

    func add_object(animation_object: GafAnimationObject) -> void:
        if animation_objects_by_id.has(animation_object.instance_id):
            return
        animation_objects.append(animation_object)
        animation_objects_by_id[animation_object.instance_id] = animation_object

    func get_object(p_instance_id: String) -> GafAnimationObject:
        return animation_objects_by_id.get(p_instance_id)

    func add_text_field(text_field: GafTextFieldConfig) -> void:
        text_fields.append(text_field)
        text_fields_by_id[text_field.id] = text_field

    func get_text_field(p_id: String) -> GafTextFieldConfig:
        return text_fields_by_id.get(p_id)

    func add_sequence(sequence: GafSequence) -> void:
        sequences.append(sequence)

    func get_sequence_by_id(p_id: String) -> GafSequence:
        for sequence in sequences:
            if sequence.id == p_id:
                return sequence
        return null

    func get_sequence_by_frame(frame: int) -> GafSequence:
        for sequence in sequences:
            if sequence.is_sequence_frame(frame):
                return sequence
        return null

    func get_sequence_start_frame(label: String) -> int:
        var sequence := get_sequence_by_id(label)
        return sequence.start_frame if sequence != null else 0

    func get_named_part_id(name: String) -> String:
        for key in named_parts.keys():
            if named_parts[key] == name:
                return key
        return ""

    func add_warning(text: String) -> void:
        if text.is_empty() or warnings.has(text):
            return
        warnings.append(text)
        push_warning("[GAF] %s" % text)


class GafConfig extends RefCounted:
    var asset_id := ""
    var compression := 0
    var version_major := 0
    var version_minor := 0
    var file_length := 0
    var scale_values: Array = []
    var csf_values: Array = []
    var default_scale := NAN
    var default_csf := NAN
    var stage: GafStage = null
    var timelines: Array = []
    var all_texture_atlases: Array = []
    var sounds: Array = []
    var sound_tag_raw := PackedByteArray()
    var has_sound_tag := false
    var warnings: Array = []
    var error_message := ""

    func add_warning(text: String) -> void:
        if text.is_empty() or warnings.has(text):
            return
        warnings.append(text)
        push_warning("[GAF] %s" % text)

    func get_timeline_by_id(p_id: String) -> GafTimelineConfig:
        for timeline in timelines:
            if timeline.id == p_id:
                return timeline
        return null

    func find_atlas_scale(p_scale: float) -> GafAtlasScale:
        for item in all_texture_atlases:
            if absf(item.scale - p_scale) < 0.00001:
                return item
        return null

    func ensure_atlas_scale(p_scale: float) -> GafAtlasScale:
        var item := find_atlas_scale(p_scale)
        if item == null:
            item = GafAtlasScale.new(p_scale)
            all_texture_atlases.append(item)
        return item
