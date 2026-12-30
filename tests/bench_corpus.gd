extends SceneTree
## Windowed perf bench on an external GAF corpus (vsync off, 1280x720).
##   godot --path . --resolution 1280x720 --script res://tests/bench_corpus.gd -- <bundle> <linkage> <count>
## The corpus folder is resolved like in tests/test_corpus.gd (GAF_CORPUS_DIR, then auto-discovery).
const CorpusTests = preload("res://tests/test_corpus.gd")

var _warm := 0
var _frames := 0
var _sum_us := 0
var _max_us := 0
var _prev := 0
var _done := false
var label := ""


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var bundle: String = args[0]
    var linkage: String = args[1]
    var count := int(args[2])
    label = "%s:%s x%d" % [bundle, linkage, count]
    var dir := CorpusTests.resolve_dir()
    if dir == "":
        print("bench_corpus: no GAF corpus found (set GAF_CORPUS_DIR)")
        _done = true
        quit(1)
        return
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Engine.max_fps = 0
    RenderingServer.set_default_clear_color(Color(0.1, 0.1, 0.12, 1))
    var holder := Node2D.new()
    root.add_child(holder)
    var t0 := Time.get_ticks_usec()
    var asset := GafAssetLoader.load_asset("%s/%s/%s.gaf" % [dir, bundle, bundle])
    var parse_ms := (Time.get_ticks_usec() - t0) / 1000.0
    var timeline := asset.get_timeline_by_linkage(linkage)
    var t1 := Time.get_ticks_usec()
    for i in count:
        var clip := GafMovieClip.new()
        clip.position = Vector2((i % 10) * 64.0, (i / 10) * 60.0)
        holder.add_child(clip)
        clip.setup(asset, timeline, {"fps": asset.timelines[0].get_fps()})
        clip.auto_advance = true
        clip.set_process(true)
    var build_ms := (Time.get_ticks_usec() - t1) / 1000.0 / count
    print("BUILD %-30s load=%.1f ms  clip build=%.1f ms/clip" % [label, parse_ms, build_ms])


func _process(_delta: float) -> bool:
    if _done:
        return false
    var now := Time.get_ticks_usec()
    if _warm < 30:
        _warm += 1
        _prev = now
        return false
    if _frames > 0:
        var dd := now - _prev
        _sum_us += dd
        if dd > _max_us:
            _max_us = dd
    _prev = now
    _frames += 1
    if _frames >= 180:
        _done = true
        var avg_us := float(_sum_us) / float(_frames - 1)
        var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
        print("BENCH %-30s | avg %5.2f ms (%6.1f fps)  max %5.2f ms | draw_calls=%d" % [
            label, avg_us / 1000.0, 1000000.0 / avg_us, _max_us / 1000.0, dc])
        quit()
    return false
