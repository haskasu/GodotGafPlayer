extends RefCounted
## Optional tests against larger sample assets that live outside the repo.
## Each sample is configured by a key in .env (tests/env.gd) and skipped when unset or missing:
##   GAF_SAMPLE_SCALE2  a .gaf whose atlas scale is 2
##   GAF_SAMPLE_TEXT    a .gaf that contains text fields
##   GAF_SAMPLE_BIG     a large .gaf (texture masks + colorMatrix filters)

const Env = preload("res://tests/env.gd")


static func run(root: Node) -> int:
    var failures := 0
    failures += _test_scale2(root, _sample("GAF_SAMPLE_SCALE2"))
    failures += _test_text(root, _sample("GAF_SAMPLE_TEXT"))
    failures += _test_big(root, _sample("GAF_SAMPLE_BIG"))
    return failures


static func _sample(var_name: String) -> String:
    return Env.get_value(var_name).trim_suffix("/")


static func _test_scale2(root: Node, path: String) -> int:
    if not FileAccess.file_exists(path):
        print("[SKIP] external: scale=2 asset not found (set GAF_SAMPLE_SCALE2 in .env)")
        return 0
    var asset := GafAssetLoader.load_asset(path)
    if asset == null:
        print("[FAIL] external scale=2: load failed")
        return 1
    var failures := 0
    if absf(asset.scale - 2.0) > 0.001:
        print("[FAIL] external scale=2: asset.scale=%s" % str(asset.scale))
        failures += 1
    var timeline: GafTimeline = null
    for candidate in asset.timelines:
        if not candidate.config.animation_objects.is_empty() and not candidate.config.frames.is_empty():
            timeline = candidate
            break
    if timeline == null:
        print("[SKIP] external scale=2: no playable timeline")
        return failures
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, timeline)
    clip.goto_and_stop(1)
    var visible := 0
    for child in clip.get_children():
        if child.visible:
            visible += 1
    if visible == 0:
        print("[FAIL] external scale=2: no visible objects on frame 1")
        failures += 1
    _destroy(clip)
    if failures == 0:
        print("[PASS] external scale=2 (%s)" % path.get_file())
    return failures


static func _test_text(root: Node, path: String) -> int:
    if not FileAccess.file_exists(path):
        print("[SKIP] external: text asset not found (set GAF_SAMPLE_TEXT in .env)")
        return 0
    var asset := GafAssetLoader.load_asset(path)
    if asset == null:
        print("[FAIL] external text: load failed")
        return 1
    var target: GafTimeline = null
    for timeline in asset.timelines:
        if not timeline.config.text_fields.is_empty() and not timeline.config.frames.is_empty():
            target = timeline
            break
    if target == null:
        print("[SKIP] external text: no text fields in timelines")
        return 0
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, target)
    clip.goto_and_stop(1)
    var found := false
    for child in clip.get_children():
        if child is GafTextField and child.label != null:
            found = true
            if child.label.text.is_empty():
                print("[WARN] external text: empty label text")
    if not found:
        print("[FAIL] external text: no GafTextField created")
        _destroy(clip)
        return 1
    print("[PASS] external text (%s)" % path.get_file())
    _destroy(clip)
    return 0


static func _test_big(root: Node, path: String) -> int:
    if not FileAccess.file_exists(path):
        print("[SKIP] external: big asset not found (set GAF_SAMPLE_BIG in .env)")
        return 0
    var started := Time.get_ticks_msec()
    var asset := GafAssetLoader.load_asset(path)
    var parse_ms := Time.get_ticks_msec() - started
    if asset == null:
        print("[FAIL] external big: load failed")
        return 1
    print("[INFO] external big: %s parsed in %d ms (timelines=%d)" % [path.get_file(), parse_ms, asset.timelines.size()])

    var failures := 0
    var mask_timeline: GafTimeline = null
    var mask_frame := -1
    var filter_timeline: GafTimeline = null
    var filter_frame := -1
    for timeline in asset.timelines:
        for i in range(timeline.config.frames.size()):
            for instance in timeline.config.frames[i].instances:
                var object_config = timeline.config.get_object(instance.id)
                if object_config == null:
                    continue
                if filter_frame < 0 and instance.filter != null and instance.filter.color_matrix.size() == 20:
                    filter_timeline = timeline
                    filter_frame = i
                if mask_frame < 0 and not object_config.is_mask and not instance.mask_id.is_empty() and instance.alpha > 0.0:
                    mask_timeline = timeline
                    mask_frame = i
            if filter_frame >= 0 and mask_frame >= 0:
                break
        if filter_frame >= 0 and mask_frame >= 0:
            break

    if mask_timeline != null:
        var clip := GafMovieClip.new()
        root.add_child(clip)
        clip.setup(asset, mask_timeline)
        clip.goto_and_stop(mask_frame + 1)
        var masks := _count_visible_masks(clip)
        if masks == 0:
            print("[FAIL] external big: masks present in config but none rendered")
            failures += 1
        else:
            print("[INFO] external big: %d mask(s) at %s frame %d" % [masks, mask_timeline.get_id(), mask_frame + 1])
        _destroy(clip)

    if filter_timeline != null:
        var clip := GafMovieClip.new()
        root.add_child(clip)
        clip.setup(asset, filter_timeline)
        clip.goto_and_stop(filter_frame + 1)
        if not _has_shader_material(clip):
            print("[FAIL] external big: colorMatrix filter did not produce a ShaderMaterial")
            failures += 1
        else:
            print("[INFO] external big: colorMatrix material at %s frame %d" % [filter_timeline.get_id(), filter_frame + 1])
        _destroy(clip)

    if failures == 0:
        print("[PASS] external big (masks + colorMatrix)")
    return failures


static func _count_visible_masks(node: Node) -> int:
    var count := 0
    if node is GafMask and node.visible:
        count += 1
    for child in node.get_children():
        count += _count_visible_masks(child)
    return count


static func _has_shader_material(node: Node) -> bool:
    if node is GafSprite and node.material is ShaderMaterial:
        return true
    for child in node.get_children():
        if _has_shader_material(child):
            return true
    return false


static func _destroy(clip: GafMovieClip) -> void:
    var parent := clip.get_parent()
    if parent != null:
        parent.remove_child(clip)
    clip.free()
