extends Node2D
## Simple demo. Keys: 1/2/3/4 assets, Space play/pause, Left/Right step, L loop.

const ASSETS := [
    { "path": "res://demo/assets/test.gaf", "linkage": "lib_clip1" },
    { "path": "res://demo/assets/hero.gaf", "linkage": "player" },
    { "path": "res://demo/assets/cover.gaf", "linkage": "" },
    { "path": "res://demo/assets/text.gaf", "linkage": "text_demo" }
]

var _clip: GafMovieClip = null
var _asset: GafAsset = null
var _index := 0
var _label: Label


func _ready() -> void:
    var background := ColorRect.new()
    background.color = Color(0.08, 0.09, 0.12)
    background.size = Vector2(1280, 720)
    background.z_index = -100
    add_child(background)
    _label = Label.new()
    _label.position = Vector2(12, 12)
    _label.add_theme_color_override("font_color", Color.WHITE)
    add_child(_label)
    _load_index(0)


func _load_index(index: int) -> void:
    if _clip != null:
        _clip.queue_free()
        _clip = null
    _index = index
    var entry: Dictionary = ASSETS[_index]
    _asset = GafAssetLoader.load_asset(entry["path"])
    if _asset == null:
        _label.text = "Failed to load " + str(entry["path"])
        return
    var timeline: GafTimeline = null
    if not str(entry["linkage"]).is_empty():
        timeline = _asset.get_timeline_by_linkage(entry["linkage"])
    if timeline == null and not _asset.timelines.is_empty():
        timeline = _asset.timelines[0]
    _clip = GafMovieClip.new()
    _clip.position = Vector2(640, 360)
    add_child(_clip)
    _clip.setup(_asset, timeline)
    _clip.play(true)
    _clip.frame_changed.connect(func(_frame): _update_label())
    _update_label()


func _update_label() -> void:
    if _clip == null:
        return
    _label.text = "%s | timeline=%s frames=%d | frame=%d | fps=%d | loop=%s" % [
        _asset.source_path.get_file(),
        _clip.timeline.get_id(),
        _clip.get_total_frames(),
        _clip.get_current_frame(),
        int(_clip.fps),
        str(_clip.loop)
    ]


func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventKey) or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_1:
            _load_index(0)
        KEY_2:
            _load_index(1)
        KEY_3:
            _load_index(2)
        KEY_4:
            _load_index(3)
        KEY_SPACE:
            if _clip != null:
                if _clip.playing:
                    _clip.stop()
                else:
                    _clip.play()
                _update_label()
        KEY_LEFT:
            if _clip != null:
                _clip.goto_and_stop(_clip.get_current_frame() - 1)
                _update_label()
        KEY_RIGHT:
            if _clip != null:
                _clip.goto_and_stop(_clip.get_current_frame() + 1)
                _update_label()
        KEY_L:
            if _clip != null:
                _clip.loop_all(not _clip.loop)
                _update_label()
