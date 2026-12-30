extends SceneTree
## Renders a few GAF clips and saves a screenshot (run without --headless).

var _frame := 0
var _clips: Array = []


func _initialize() -> void:
    var background := ColorRect.new()
    background.color = Color(0.08, 0.09, 0.12)
    background.size = Vector2(1280, 720)
    background.z_index = -100
    root.add_child(background)

    _add_clip("res://demo/assets/test.gaf", "lib_clip1", Vector2(170, 230), 1.0)
    _add_clip("res://demo/assets/hero.gaf", "player", Vector2(520, 330), 1.0)
    _add_clip("res://demo/assets/cover.gaf", "", Vector2(940, 340), 0.8, 0, 1)
    _add_clip("res://demo/assets/text.gaf", "text_demo", Vector2(240, 580), 1.0, 0, 1)
    process_frame.connect(_on_frame)


func _add_clip(path: String, linkage: String, position: Vector2, clip_scale: float, timeline_index: int = -1, frame_number: int = 0) -> void:
    var asset := GafAssetLoader.load_asset(path)
    if asset == null:
        print("capture: failed to load ", path)
        return
    var timeline := asset.get_timeline_by_linkage(linkage) if not linkage.is_empty() else null
    if timeline == null and timeline_index >= 0 and timeline_index < asset.timelines.size():
        timeline = asset.timelines[timeline_index]
    if timeline == null and not asset.timelines.is_empty():
        timeline = asset.timelines[0]
    var clip := GafMovieClip.new()
    clip.position = position
    clip.scale = Vector2(clip_scale, clip_scale)
    clip.setup(asset, timeline, {"fps": 24.0})
    root.add_child(clip)
    if frame_number > 0:
        clip.goto_and_stop(frame_number)
    else:
        clip.play(true)
    _clips.append(clip)


func _on_frame() -> void:
    _frame += 1
    if _frame < 12:
        return
    var image := root.get_viewport().get_texture().get_image()
    var path := ProjectSettings.globalize_path("user://gaf_capture.png")
    var error := image.save_png(path)
    print("CAPTURE ", path, " size=", str(image.get_size()), " error=", error)
    quit(0)
