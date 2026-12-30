class_name GafMovieClip
extends Node2D
## GAF timeline player. Ported from the Starling GAFMovieClip (original AS3) via the Pixi port.
## Child clips only start when play(true) cascades `_started` (original `play(applyToAllChildren = false)`).

signal sequence_started(sequence)
signal sequence_ended(sequence)
signal animation_completed()
signal frame_changed(frame_number)
signal gaf_event(event_name, data)

var asset: GafAsset = null
var timeline: GafTimeline = null

var fps := 60.0
var loop := true
var skip_frames := true
var reverse := false
var auto_advance := true
var auto_play_sounds := true
var playing := false

var _frame_index := 0
var _total_frames := 0
var _time := 0.0
var _last_frame_time := 0.0
var _start_frame := 0
var _final_frame := 0
var _next_frame := 0
var _playing_sequence: GafTypes.GafSequence = null
var _is_setup := false
var _action_depth := 0
var _completed_frame := -1
var _started := false     # original _started: set by play(); only play(true) cascades it to child clips
var _reset := false       # original _reset: set by reset(), cleared by _play
var _hidden := false      # original _hidden: not present in the parent's current frame

var _objects: Dictionary = {}
var _object_configs: Dictionary = {}
var _elements: Dictionary = {}
var _nested_clips: Array = []
var _mask_elements: Dictionary = {}
var _mask_textures: Dictionary = {}
var _current_mask_states: Dictionary = {}
var _mask_wrappers: Dictionary = {}
var _warned: Dictionary = {}
var _group_filter: GafTypes.GafColorFilter = null


func _ready() -> void:
    set_process(auto_advance)


func setup(p_asset: GafAsset, p_timeline: GafTimeline, options: Dictionary = {}) -> void:
    asset = p_asset
    timeline = p_timeline
    if timeline == null:
        push_error("[GAF] GafMovieClip.setup called without a timeline")
        return
    fps = float(options.get("fps", timeline.get_fps()))
    loop = bool(options.get("loop", true))
    skip_frames = bool(options.get("skip_frames", true))
    reverse = bool(options.get("reverse", false))
    auto_advance = bool(options.get("auto_advance", true))
    _total_frames = timeline.config.frames_count
    _build_display_objects()
    _is_setup = true
    set_process(auto_advance)
    _apply_frame(_frame_index)


func _build_display_objects() -> void:
    var config := timeline.config
    for animation_object in config.animation_objects:
        var object_id: String = animation_object.instance_id
        _object_configs[object_id] = animation_object
        var node: Node2D = null
        match int(animation_object.type):
            GafTypes.ObjectType.TEXTURE:
                var element := timeline.get_element(animation_object.region_id)
                var texture := timeline.get_texture(animation_object.region_id)
                if element == null or texture == null:
                    _warn_once("missing_region_" + animation_object.region_id, "Missing atlas region %s" % animation_object.region_id)
                    continue
                if animation_object.is_mask:
                    _mask_elements[object_id] = element
                    _mask_textures[object_id] = texture
                    continue
                var sprite := GafSprite.new()
                sprite.name = "obj_" + object_id
                sprite.setup(element, texture)
                _elements[object_id] = element
                node = sprite
            GafTypes.ObjectType.TEXTFIELD:
                if animation_object.is_mask:
                    _warn_once("mask_textfield", "Text field masks are not supported")
                    continue
                var text_field := config.get_text_field(animation_object.region_id)
                if text_field == null:
                    _warn_once("missing_textfield_" + animation_object.region_id, "Missing text field %s" % animation_object.region_id)
                    continue
                var field_node := GafTextField.new()
                field_node.name = "obj_" + object_id
                field_node.setup(text_field, asset.get_font(text_field.font) if asset != null else null)
                node = field_node
            GafTypes.ObjectType.TIMELINE:
                if animation_object.is_mask:
                    _warn_once("mask_timeline", "Timeline masks are not supported yet (use texture masks)")
                    continue
                var child_timeline := asset.get_timeline_by_id(animation_object.region_id)
                if child_timeline == null:
                    _warn_once("missing_timeline_" + animation_object.region_id, "Missing child timeline %s" % animation_object.region_id)
                    continue
                var child_clip := GafMovieClip.new()
                child_clip.name = "obj_" + object_id
                child_clip.setup(asset, child_timeline, {
                    "fps": fps,
                    "loop": loop,
                    "skip_frames": skip_frames,
                    "auto_advance": false
                })
                _nested_clips.append(child_clip)
                node = child_clip
        if node != null:
            node.visible = false
            _objects[object_id] = node
            add_child(node)


func get_child_by_id(object_id: String) -> Node2D:
    return _objects.get(object_id)


func get_child_by_name(part_name: String) -> Node2D:
    var part_id := timeline.config.get_named_part_id(part_name)
    if part_id.is_empty():
        return null
    return _objects.get(part_id)


func get_current_frame() -> int:
    return _frame_index + 1


func get_total_frames() -> int:
    return _total_frames


func get_current_sequence() -> String:
    var sequence := timeline.config.get_sequence_by_frame(get_current_frame())
    return sequence.id if sequence != null else ""


func play(apply_to_all_children: bool = false) -> void:
    _started = true
    if apply_to_all_children:
        for clip in _nested_clips:
            clip._started = true
    _play(apply_to_all_children, true)


func _play(apply_to_all_children: bool = false, called_by_user: bool = false) -> void:
    if playing and not apply_to_all_children:
        return
    if _total_frames > 1:
        playing = true
    if apply_to_all_children and not timeline.config.frames.is_empty():
        # original: a STOP / GOTO_AND_STOP action on the current frame cancels the cascade
        for action in timeline.config.frames[_frame_index].actions:
            var action_type := int(action.type)
            if action_type == GafTypes.ActionType.STOP:
                playing = false
                return
            if action_type == GafTypes.ActionType.GOTO_AND_STOP and not action.params.is_empty() \
                    and int(action.params[0]) == get_current_frame():
                playing = false
                return
        for clip in _nested_clips:
            if called_by_user:
                clip.play(true)
            else:
                clip._play(true, false)
    _run_actions()
    _reset = false


func stop(apply_to_all_children: bool = false) -> void:
    _started = false
    if apply_to_all_children:
        for clip in _nested_clips:
            clip._started = false
    _stop(apply_to_all_children, true)


func _stop(apply_to_all_children: bool = false, called_by_user: bool = false) -> void:
    playing = false
    if apply_to_all_children:
        for clip in _nested_clips:
            if called_by_user:
                clip.stop(true)
            else:
                clip._stop(true, false)


func goto_and_stop(frame: Variant, apply_to_all_children: bool = false) -> void:
    _check_and_set_current_frame(frame)
    stop(apply_to_all_children)


func goto_and_play(frame: Variant, apply_to_all_children: bool = false) -> void:
    _check_and_set_current_frame(frame)
    play(apply_to_all_children)


func set_sequence(sequence_id: String, play_now: bool = true, apply_to_all_children: bool = false) -> GafTypes.GafSequence:
    _playing_sequence = timeline.config.get_sequence_by_id(sequence_id)
    if _playing_sequence == null:
        push_warning("[GAF] Sequence '%s' not found" % sequence_id)
        return null
    var start_frame: int = _playing_sequence.end_frame - 1 if reverse else _playing_sequence.start_frame
    if play_now:
        goto_and_play(start_frame, apply_to_all_children)
    else:
        goto_and_stop(start_frame, apply_to_all_children)
    return _playing_sequence


func clear_sequence() -> void:
    _playing_sequence = null


func loop_all(value: bool) -> void:
    loop = value
    for clip in _nested_clips:
        clip.loop_all(value)


func reset_timing() -> void:
    reset()


func reset() -> void:
    _check_and_set_current_frame((_final_frame if reverse else _start_frame) + 1)
    _stop(false, false)
    _reset = true
    _time = 0.0
    _last_frame_time = 0.0
    for clip in _nested_clips:
        clip.reset()


func _process(delta: float) -> void:
    if auto_advance:
        advance(delta)


func advance(delta: float) -> void:
    if not _is_setup:
        return
    var duration := _frame_duration()
    if playing and not is_inf(duration):
        _time += delta
        var frames_to_play := int((_time - _last_frame_time) / duration)
        if skip_frames:
            for i in range(frames_to_play):
                if playing:
                    _change_current_frame((i + 1) != frames_to_play)
                else:
                    _apply_frame(_frame_index)
                    break
        elif frames_to_play > 0:
            _change_current_frame(false)
    for clip in _nested_clips:
        clip.advance(delta)


func _frame_duration() -> float:
    if fps <= 0.0:
        return INF
    return 1.0 / fps


func _change_current_frame(is_skipping: bool) -> void:
    _next_frame = _frame_index + (-1 if reverse else 1)
    _start_frame = (_playing_sequence.start_frame if _playing_sequence != null else 1) - 1
    _final_frame = (_playing_sequence.end_frame if _playing_sequence != null else _total_frames) - 1
    var reset_invisible_children := false
    if _next_frame >= _start_frame and _next_frame <= _final_frame:
        _frame_index = _next_frame
        _last_frame_time += _frame_duration()
    else:
        if not loop:
            stop()
        else:
            _frame_index = _final_frame if reverse else _start_frame
            _last_frame_time += _frame_duration()
            reset_invisible_children = true
    _run_actions()
    if not is_skipping:
        _apply_frame(_frame_index)
    else:
        _check_playback_events()
    if reset_invisible_children:
        # original: nested timelines that are not on screen at the wrap restart from their first frame
        for clip in _nested_clips:
            if clip._hidden:
                clip.reset()
    frame_changed.emit(get_current_frame())


func _check_and_set_current_frame(frame: Variant) -> void:
    var target := 1
    match typeof(frame):
        TYPE_INT, TYPE_FLOAT:
            target = int(frame)
            if target > _total_frames:
                target = _total_frames
            if target < 1:
                target = 1
        TYPE_STRING, TYPE_STRING_NAME:
            var label := str(frame)
            var start_frame := timeline.config.get_sequence_start_frame(label)
            if start_frame == 0:
                push_error("[GAF] Frame label '%s' not found" % label)
                return
            target = start_frame
        _:
            target = 1

    if _playing_sequence != null and not _playing_sequence.is_sequence_frame(target):
        _playing_sequence = null

    if _frame_index != target - 1:
        _frame_index = target - 1
        _run_actions()
        _apply_frame(_frame_index)
        frame_changed.emit(get_current_frame())


func _run_actions() -> void:
    if _action_depth > 8:
        return
    var frame := _get_frame(_frame_index)
    if frame == null:
        return
    _action_depth += 1
    for action in frame.actions:
        match int(action.type):
            GafTypes.ActionType.STOP:
                stop()
            GafTypes.ActionType.PLAY:
                play()
            GafTypes.ActionType.GOTO_AND_STOP:
                if not action.params.is_empty():
                    goto_and_stop(action.params[0])
            GafTypes.ActionType.GOTO_AND_PLAY:
                if not action.params.is_empty():
                    goto_and_play(action.params[0])
            GafTypes.ActionType.DISPATCH_EVENT:
                var event_name := ""
                if not action.params.is_empty():
                    event_name = str(action.params[0])
                var data: Variant = null
                if action.params.size() >= 4:
                    data = action.params[3]
                gaf_event.emit(event_name, data)
                if event_name == "gafPlaySound" and auto_play_sounds:
                    _handle_sound_event(data)
    _action_depth -= 1


func _handle_sound_event(_data: Variant) -> void:
    # Sound playback is parsed as a raw tag for now (see docs/PLAN.md M3).
    pass


func _check_playback_events() -> void:
    var frame_number := get_current_frame()
    var sequence := timeline.config.get_sequence_by_frame(frame_number)
    if sequence != null:
        if frame_number == sequence.start_frame:
            sequence_started.emit(sequence)
        if frame_number == sequence.end_frame:
            sequence_ended.emit(sequence)
    var final_frame: int = _playing_sequence.end_frame if _playing_sequence != null else _total_frames
    if frame_number == final_frame:
        if _completed_frame != frame_number:
            _completed_frame = frame_number
            animation_completed.emit()
    else:
        _completed_frame = -1


func set_color_filter(filter: GafTypes.GafColorFilter) -> void:
    if filter == _group_filter:
        return
    _group_filter = filter
    if not _is_setup:
        return
    for node in _objects.values():
        if node != null and node.has_method("set_color_filter"):
            node.set_color_filter(filter)


func _apply_frame(frame_index: int) -> void:
    if not _is_setup:
        return
    var frame := _get_frame(frame_index)
    _hide_all()
    _current_mask_states.clear()
    if frame == null:
        return
    _collect_mask_states(frame)
    var order: Array = []
    for instance in frame.instances:
        var node := _apply_instance(instance)
        if node != null:
            order.append(node)
    _reorder(order)
    _check_playback_events()


func _get_frame(frame_index: int) -> GafTypes.GafAnimationFrame:
    if timeline == null:
        return null
    var frames: Array = timeline.config.frames
    if frame_index < 0 or frame_index >= frames.size():
        return null
    return frames[frame_index]


func _hide_all() -> void:
    for node in _objects.values():
        if node != null:
            node.visible = false
    for wrapper in _mask_wrappers.values():
        wrapper.visible = false
    for clip in _nested_clips:
        clip._hidden = true


func _collect_mask_states(frame: GafTypes.GafAnimationFrame) -> void:
    for instance in frame.instances:
        var object_config: GafTypes.GafAnimationObject = _object_configs.get(instance.id)
        if object_config == null or not object_config.is_mask:
            continue
        var element: GafTypes.GafAtlasElement = _mask_elements.get(instance.id)
        var texture: Texture2D = _mask_textures.get(instance.id)
        if element == null or texture == null:
            continue
        var local := GafMath.local_transform(instance.matrix, element.pivot, element.element_scale, _position_scale())
        _current_mask_states[instance.id] = {
            "element": element,
            "texture": texture,
            "transform": local
        }


func _apply_instance(instance: GafTypes.GafFrameInstance) -> Node2D:
    var object_config: GafTypes.GafAnimationObject = _object_configs.get(instance.id)
    var node: Node2D = _objects.get(instance.id)
    if object_config == null or object_config.is_mask:
        return null

    if node is GafMovieClip:
        node._hidden = false
        if instance.alpha < 0.0:
            node.reset()
        elif node._reset and node._started:
            node._play(true)
    if instance.alpha < 0.0:
        return null
    if instance.alpha <= 0.0 or node == null:
        return null

    var element: GafTypes.GafAtlasElement = _elements.get(instance.id)
    var pivot := element.pivot if element != null else Vector2.ZERO
    var element_scale := element.element_scale if element != null else Vector2.ONE
    if object_config.type == GafTypes.ObjectType.TIMELINE:
        pivot = Vector2.ZERO
        element_scale = Vector2.ONE

    node.transform = GafMath.local_transform(instance.matrix, pivot, element_scale, _position_scale())
    node.visible = true
    node.modulate.a = clampf(instance.alpha, 0.0, 1.0)
    var effective_filter: GafTypes.GafColorFilter = instance.filter if instance.filter != null else _group_filter
    if node.has_method("set_color_filter"):
        node.set_color_filter(effective_filter)

    if instance.mask_id.is_empty():
        if node.get_parent() != self:
            node.reparent(self, false)
        return node

    var mask_state: Variant = _current_mask_states.get(instance.mask_id)
    if mask_state == null:
        _warn_once("mask_missing_" + instance.mask_id, "Mask %s is not a supported texture mask; drawing unmasked" % instance.mask_id)
        if node.get_parent() != self:
            node.reparent(self, false)
        return node

    var wrapper := _get_mask_wrapper(instance.id, instance.mask_id)
    wrapper.set_mask_state(mask_state["element"], mask_state["texture"], mask_state["transform"])
    wrapper.visible = true
    if node.get_parent() != wrapper:
        node.reparent(wrapper, false)
    return wrapper


func _get_mask_wrapper(object_id: String, mask_id: String) -> GafMask:
    var key := object_id + "|" + mask_id
    var wrapper: GafMask = _mask_wrappers.get(key)
    if wrapper != null:
        return wrapper
    wrapper = GafMask.new()
    wrapper.name = "mask_%s_%s" % [object_id, mask_id]
    wrapper.setup()
    add_child(wrapper)
    _mask_wrappers[key] = wrapper
    return wrapper


func _reorder(order: Array) -> void:
    for i in range(order.size()):
        var node: Node = order[i]
        if node.get_parent() == self:
            move_child(node, i)


func _position_scale() -> float:
    return asset.scale if asset != null else 1.0


func _warn_once(key: String, message: String) -> void:
    if _warned.has(key):
        return
    _warned[key] = true
    push_warning("[GAF] " + message)
