extends RefCounted
## Serializes a GafTypes.GafConfig into the same shape as tools/gen_golden.py.

static func dump(config: GafTypes.GafConfig) -> Dictionary:
    var out := {
        "asset_id": config.asset_id,
        "compression": config.compression,
        "version": [config.version_major, config.version_minor],
        "file_length": config.file_length,
        "scales": _numbers(config.scale_values),
        "csfs": _numbers(config.csf_values),
        "default_scale": _num(config.default_scale),
        "default_csf": _num(config.default_csf),
        "stage": null,
        "atlas": [],
        "timelines": []
    }
    if config.stage != null:
        out["stage"] = {
            "fps": config.stage.fps,
            "color": _num(config.stage.color),
            "width": config.stage.width,
            "height": config.stage.height
        }
    for scale in config.all_texture_atlases:
        var scale_out := {"scale": _num(scale.scale), "csfs": []}
        for csf in scale.csfs:
            var sources: Array = []
            for source in csf.sources:
                sources.append([source.id, source.source])
            var elements: Array = []
            for element in csf.elements:
                elements.append({
                    "id": element.id,
                    "atlas_id": element.atlas_id,
                    "region": _rect(element.region),
                    "pivot": _vec(element.pivot),
                    "element_scale": _vec(element.element_scale),
                    "rotated": element.rotated,
                    "scale9": _rect(element.scale9_grid) if element.has_scale9 else null,
                    "linkage": element.linkage
                })
            scale_out["csfs"].append({"csf": _num(csf.csf), "sources": sources, "elements": elements})
        out["atlas"].append(scale_out)
    for timeline in config.timelines:
        out["timelines"].append(_dump_timeline(timeline))
    return out


static func _dump_timeline(timeline: GafTypes.GafTimelineConfig) -> Dictionary:
    var objects: Array = []
    var mask_count := 0
    for animation_object in timeline.animation_objects:
        objects.append([animation_object.instance_id, animation_object.region_id, int(animation_object.type), animation_object.is_mask])
        if animation_object.is_mask:
            mask_count += 1

    var sequences: Array = []
    for sequence in timeline.sequences:
        sequences.append([sequence.id, sequence.start_frame, sequence.end_frame])

    var named_parts := {}
    for key in timeline.named_parts.keys():
        named_parts[str(key)] = timeline.named_parts[key]

    var text_field_ids: Array = []
    for text_field in timeline.text_fields:
        text_field_ids.append(text_field.id)

    var instance_counts: Array = []
    var sample_indices: Array = []
    var frame_count: int = timeline.frames.size()
    for i in range(frame_count):
        instance_counts.append(timeline.frames[i].instances.size())
    if frame_count > 0:
        var candidates := [0, 1, 2, frame_count - 1]
        for index in candidates:
            if index >= 0 and index < frame_count and not sample_indices.has(index):
                sample_indices.append(index)
        sample_indices.sort()

    var sample_frames: Array = []
    for index in sample_indices:
        var frame: GafTypes.GafAnimationFrame = timeline.frames[index]
        var instances: Array = []
        for instance in frame.instances:
            instances.append(_dump_instance(instance))
        sample_frames.append({"index": index, "n": frame.frame_number, "instances": instances})

    var stats := {"ct": 0, "cm": 0, "other": {}}
    for frame in timeline.frames:
        for instance in frame.instances:
            var filter: GafTypes.GafColorFilter = instance.filter
            if filter == null:
                continue
            if filter.color_transform.size() == 7:
                stats["ct"] += 1
            if filter.color_matrix.size() == 20:
                stats["cm"] += 1
            for unsupported in filter.unsupported:
                var key := str(int(unsupported))
                stats["other"][key] = int(stats["other"].get(key, 0)) + 1

    return {
        "id": timeline.id,
        "frames_count": timeline.frames_count,
        "bounds": _rect(timeline.bounds),
        "pivot": _vec(timeline.pivot),
        "linkage": timeline.linkage,
        "objects": objects,
        "sequences": sequences,
        "named_parts": named_parts,
        "text_fields": text_field_ids,
        "frame_count": frame_count,
        "instance_counts": instance_counts,
        "sample_frames": sample_frames,
        "mask_count": mask_count,
        "filter_stats": stats
    }


static func _dump_instance(instance: GafTypes.GafFrameInstance) -> Array:
    return [instance.id, instance.z_index, _num(instance.alpha), instance.mask_id, _numbers(instance.matrix), _dump_filter(instance.filter)]


static func _dump_filter(filter: GafTypes.GafColorFilter) -> Variant:
    if filter == null:
        return null
    return {
        "ct": _numbers(filter.color_transform),
        "cm": _numbers(filter.color_matrix),
        "u": filter.unsupported.duplicate()
    }


static func _numbers(values) -> Array:
    var out: Array = []
    for value in values:
        out.append(_num(float(value)))
    return out


static func _num(value: float) -> Variant:
    if not is_finite(value):
        return null
    return value


static func _rect(value: Rect2) -> Array:
    return [_num(value.position.x), _num(value.position.y), _num(value.size.x), _num(value.size.y)]


static func _vec(value: Vector2) -> Array:
    return [_num(value.x), _num(value.y)]
