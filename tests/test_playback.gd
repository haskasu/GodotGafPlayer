extends RefCounted
## Playback tests: builds movie clips and verifies frame state / masks / filters.

const EPS := 0.001


static func run(root: Node) -> int:
    var failures := 0
    failures += _test_test_asset(root)
    failures += _test_hero_asset(root)
    failures += _test_masks(root)
    failures += _test_text_asset(root)
    failures += _test_filters()
    return failures


static func _test_test_asset(root: Node) -> int:
    var failures := 0
    var asset := GafAssetLoader.load_asset("res://demo/assets/test.gaf")
    if asset == null:
        print("[FAIL] playback test.gaf: load failed")
        return 1
    var timeline := asset.get_timeline_by_linkage("lib_clip1")
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, timeline)
    if clip.get_total_frames() != 15:
        print("[FAIL] test.gaf: total_frames=%d" % clip.get_total_frames())
        failures += 1
    if clip.get_child_count() != 2:
        print("[FAIL] test.gaf: children=%d (expected 2)" % clip.get_child_count())
        failures += 1
    var sprite := clip.get_child_by_id("6")
    if not (sprite is GafSprite):
        print("[FAIL] test.gaf: object 6 is not GafSprite")
        failures += 1
    var nested := clip.get_child_by_id("7")
    if not (nested is GafMovieClip):
        print("[FAIL] test.gaf: object 7 is not GafMovieClip")
        failures += 1
    elif nested.get_current_frame() != 1:
        print("[FAIL] test.gaf: nested clip frame=%d" % nested.get_current_frame())
        failures += 1

    for frame_number in range(1, 16):
        clip.goto_and_stop(frame_number)
        var expected := _expected_visible(timeline, frame_number - 1)
        var actual := _visible_children(clip)
        if expected != actual:
            print("[FAIL] test.gaf frame %d: visible %d (expected %d)" % [frame_number, actual, expected])
            failures += 1
    failures += _check_first_transform(clip, asset, timeline, 1)
    _destroy(clip)
    if failures == 0:
        print("[PASS] playback test.gaf")
    return failures


static func _test_hero_asset(root: Node) -> int:
    var failures := 0
    var asset := GafAssetLoader.load_asset("res://demo/assets/hero.gaf")
    if asset == null:
        print("[FAIL] playback hero.gaf: load failed")
        return 1
    var timeline := asset.get_timeline_by_linkage("player")
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, timeline)
    if clip.get_total_frames() != 59:
        print("[FAIL] hero.gaf: total_frames=%d" % clip.get_total_frames())
        failures += 1
    var expected_children := _expected_node_count(timeline)
    if clip.get_child_count() != expected_children:
        print("[FAIL] hero.gaf: children=%d (expected %d)" % [clip.get_child_count(), expected_children])
        failures += 1
    for frame_number in [1, 2, 10, 30, 59]:
        clip.goto_and_stop(frame_number)
        var expected := _expected_visible(timeline, frame_number - 1)
        var actual := _visible_children(clip)
        if expected != actual:
            print("[FAIL] hero.gaf frame %d: visible %d (expected %d)" % [frame_number, actual, expected])
            failures += 1
    if not timeline.config.named_parts.is_empty():
        var named := clip.get_child_by_name("head")
        if named == null:
            print("[FAIL] hero.gaf: named part 'head' not found")
            failures += 1
        elif not (named is GafMovieClip):
            print("[FAIL] hero.gaf: named part 'head' is not a GafMovieClip")
            failures += 1
    failures += _check_draw_order(clip, timeline, 10)
    if not timeline.config.sequences.is_empty():
        var sequence: GafTypes.GafSequence = clip.set_sequence(timeline.config.sequences[0].id, false)
        if sequence == null or clip.get_current_frame() != sequence.start_frame:
            print("[FAIL] hero.gaf: set_sequence did not jump to %d (got %d)" % [sequence.start_frame if sequence else -1, clip.get_current_frame()])
            failures += 1
        clip.clear_sequence()
    _destroy(clip)
    if failures == 0:
        print("[PASS] playback hero.gaf")
    return failures


static func _test_masks(root: Node) -> int:
    var failures := 0
    var asset := GafAssetLoader.load_asset("res://demo/assets/cover.gaf")
    if asset == null:
        print("[FAIL] playback cover.gaf: load failed")
        return 1
    var target: GafTimeline = null
    var target_frame := -1
    for timeline in asset.timelines:
        if timeline.config.frames.size() < 2:
            continue
        for i in range(timeline.config.frames.size()):
            var frame: GafTypes.GafAnimationFrame = timeline.config.frames[i]
            for instance in frame.instances:
                var object_config: GafTypes.GafAnimationObject = timeline.config.get_object(instance.id)
                if object_config != null and not object_config.is_mask and not instance.mask_id.is_empty() and instance.alpha > 0.0:
                    target = timeline
                    target_frame = i
                    break
            if target != null:
                break
        if target != null:
            break
    if target == null:
        print("[WARN] cover.gaf: no masked instance found (skipped)")
        return 0
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, target)
    clip.goto_and_stop(target_frame + 1)
    var masks := 0
    for child in clip.get_children():
        if child is GafMask and child.visible:
            masks += 1
    if masks == 0:
        print("[FAIL] cover.gaf: masked instance did not create a visible GafMask")
        failures += 1
    else:
        print("[PASS] cover.gaf mask (timeline=%s frame=%d masks=%d)" % [target.get_id(), target_frame + 1, masks])
    _destroy(clip)
    return failures


static func _test_text_asset(root: Node) -> int:
    var failures := 0
    var asset := GafAssetLoader.load_asset("res://demo/assets/text.gaf")
    if asset == null:
        print("[FAIL] playback text.gaf: load failed")
        return 1
    var timeline := asset.get_timeline_by_linkage("text_demo")
    if timeline == null:
        print("[FAIL] playback text.gaf: timeline 'text_demo' not found")
        return 1
    if timeline.config.text_fields.size() != 3:
        print("[FAIL] text.gaf: text_fields=%d (expected 3)" % timeline.config.text_fields.size())
        failures += 1
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, timeline)
    if clip.get_total_frames() != 48:
        print("[FAIL] text.gaf: total_frames=%d" % clip.get_total_frames())
        failures += 1
    var expected_children := _expected_node_count(timeline)
    if clip.get_child_count() != expected_children:
        print("[FAIL] text.gaf: children=%d (expected %d)" % [clip.get_child_count(), expected_children])
        failures += 1
    clip.goto_and_stop(1)
    var expected := _expected_visible(timeline, 0)
    var actual := _visible_children(clip)
    if expected != actual:
        print("[FAIL] text.gaf frame 1: visible %d (expected %d)" % [actual, expected])
        failures += 1
    var title := clip.get_child_by_name("title")
    if not (title is GafTextField):
        print("[FAIL] text.gaf: named part 'title' is not a GafTextField")
        failures += 1
    else:
        if title.label.text != "Cubic 11 x GAF":
            print("[FAIL] text.gaf: title text='%s'" % title.label.text)
            failures += 1
        if not title.label.has_theme_font_override("font"):
            print("[FAIL] text.gaf: title has no font override (Cubic_11 not resolved)")
            failures += 1
        if title.label.get_theme_font_size("font_size") != 32:
            print("[FAIL] text.gaf: title font_size=%d" % title.label.get_theme_font_size("font_size"))
            failures += 1
        if title.label.get_theme_font("font") != asset.get_font("Cubic_11"):
            print("[FAIL] text.gaf: title font is not the asset font")
            failures += 1
    var body := clip.get_child_by_name("body")
    if not (body is GafTextField):
        print("[FAIL] text.gaf: named part 'body' is not a GafTextField")
        failures += 1
    else:
        if body.label.autowrap_mode == TextServer.AUTOWRAP_OFF:
            print("[FAIL] text.gaf: body word_wrap is off")
            failures += 1
        if body.label.horizontal_alignment != HORIZONTAL_ALIGNMENT_LEFT:
            print("[FAIL] text.gaf: body alignment=%d" % body.label.horizontal_alignment)
            failures += 1
    var font: Font = asset.get_font("Cubic_11")
    if font == null:
        print("[FAIL] text.gaf: font 'Cubic_11' not resolved (expected demo/assets/fonts/Cubic_11.ttf)")
        failures += 1
    elif not font.resource_path.ends_with("Cubic_11.ttf"):
        print("[WARN] text.gaf: font loaded without an imported resource (%s)" % font.resource_path)
    # a set_text() override must survive frame changes, and the footer text field must animate
    var footer := clip.get_child_by_name("footer")
    if not (footer is GafTextField):
        print("[FAIL] text.gaf: named part 'footer' is not a GafTextField")
        failures += 1
    else:
        var start_x: float = footer.position.x
        footer.set_text("override")
        clip.goto_and_stop(13)
        if footer.label.text != "override":
            print("[FAIL] text.gaf: footer text override lost ('%s')" % footer.label.text)
            failures += 1
        if is_equal_approx(footer.position.x, start_x):
            print("[FAIL] text.gaf: footer did not move between frame 1 and 13")
            failures += 1
    _destroy(clip)
    if failures == 0:
        print("[PASS] playback text.gaf (Cubic_11 font, 3 text fields)")
    return failures


static func _test_filters() -> int:
    var failures := 0
    var filter := GafTypes.GafColorFilter.new()
    filter.color_transform = PackedFloat32Array([1.0, 0.2, 1.0, 0.4, 1.0, 0.6, 1.0])
    var material := GafFilter.make_material(filter)
    if material == null:
        print("[FAIL] filters: material is null")
        return 1
    var offset: Vector4 = material.get_shader_parameter("cm_offset")
    if not _vec4_near(offset, Vector4(0.2, 0.4, 0.6, 0.0)):
        print("[FAIL] filters: colorTransform offset=%s" % str(offset))
        failures += 1
    var row0: Vector4 = material.get_shader_parameter("cm_row0")
    if not _vec4_near(row0, Vector4(1.0, 0.0, 0.0, 0.0)):
        print("[FAIL] filters: colorTransform row0=%s" % str(row0))
        failures += 1

    var matrix_filter := GafTypes.GafColorFilter.new()
    var cm := PackedFloat32Array()
    for i in range(20):
        cm.append(1.0 if i % 5 == i / 5 else 0.0)
    cm[4] = 0.5
    matrix_filter.color_matrix = cm
    var matrix_material := GafFilter.make_material(matrix_filter)
    if matrix_material == null:
        print("[FAIL] filters: colorMatrix material is null")
        failures += 1
    else:
        var matrix_offset: Vector4 = matrix_material.get_shader_parameter("cm_offset")
        if not _vec4_near(matrix_offset, Vector4(0.5, 0.0, 0.0, 0.0)):
            print("[FAIL] filters: colorMatrix offset=%s" % str(matrix_offset))
            failures += 1

    var unsupported := GafTypes.GafColorFilter.new()
    unsupported.unsupported = [GafTypes.FilterType.BLUR]
    if GafFilter.make_material(unsupported) != null:
        print("[FAIL] filters: unsupported-only filter should return null material")
        failures += 1
    if failures == 0:
        print("[PASS] filters")
    return failures


static func _check_first_transform(clip: GafMovieClip, asset: GafAsset, timeline: GafTimeline, frame_number: int) -> int:
    clip.goto_and_stop(frame_number)
    var frame: GafTypes.GafAnimationFrame = timeline.config.frames[frame_number - 1]
    for instance in frame.instances:
        var object_config: GafTypes.GafAnimationObject = timeline.config.get_object(instance.id)
        if object_config == null or object_config.is_mask or instance.alpha <= 0.0:
            continue
        var element := asset.get_element(timeline.config, object_config.region_id)
        if element == null:
            continue
        var expected := GafMath.local_transform(instance.matrix, element.pivot, element.element_scale, asset.scale)
        var node := clip.get_child_by_id(instance.id)
        if node == null:
            print("[FAIL] transform: missing node %s" % instance.id)
            return 1
        if not node.transform.is_equal_approx(expected):
            print("[FAIL] transform %s: %s != %s" % [instance.id, str(node.transform), str(expected)])
            return 1
        return 0
    return 0


static func _expected_visible(timeline: GafTimeline, frame_index: int) -> int:
    var frames: Array = timeline.config.frames
    if frame_index < 0 or frame_index >= frames.size():
        return 0
    var count := 0
    for instance in frames[frame_index].instances:
        var object_config: GafTypes.GafAnimationObject = timeline.config.get_object(instance.id)
        if object_config == null or object_config.is_mask:
            continue
        if instance.alpha <= 0.0:
            continue
        count += 1
    return count


static func _expected_node_count(timeline: GafTimeline) -> int:
    var count := 0
    for object_config in timeline.config.animation_objects:
        if object_config.is_mask:
            continue
        if object_config.type == GafTypes.ObjectType.TEXTURE:
            if timeline.get_element(object_config.region_id) == null or timeline.get_texture(object_config.region_id) == null:
                continue
        elif object_config.type == GafTypes.ObjectType.TEXTFIELD:
            if timeline.config.get_text_field(object_config.region_id) == null:
                continue
        elif object_config.type == GafTypes.ObjectType.TIMELINE:
            if timeline.asset.get_timeline_by_id(object_config.region_id) == null:
                continue
        count += 1
    return count


static func _check_draw_order(clip: GafMovieClip, timeline: GafTimeline, frame_number: int) -> int:
    var frame: GafTypes.GafAnimationFrame = timeline.config.frames[frame_number - 1]
    var expected: Array = []
    for instance in frame.instances:
        var object_config: GafTypes.GafAnimationObject = timeline.config.get_object(instance.id)
        if object_config == null or object_config.is_mask or instance.alpha <= 0.0:
            continue
        expected.append(instance.id)
    clip.goto_and_stop(frame_number)
    var actual: Array = []
    for child in clip.get_children():
        if not child.visible:
            continue
        var name := String(child.name)
        if name.begins_with("obj_"):
            actual.append(name.substr(4))
    if expected != actual:
        print("[FAIL] draw order frame %d: %s != %s" % [frame_number, str(actual), str(expected)])
        return 1
    return 0


static func _visible_children(clip: GafMovieClip) -> int:
    var count := 0
    for child in clip.get_children():
        if child.visible:
            count += 1
    return count


static func _vec4_near(a: Vector4, b: Vector4) -> bool:
    return absf(a.x - b.x) < EPS and absf(a.y - b.y) < EPS and absf(a.z - b.z) < EPS and absf(a.w - b.w) < EPS


static func _destroy(clip: GafMovieClip) -> void:
    var parent := clip.get_parent()
    if parent != null:
        parent.remove_child(clip)
    clip.free()
