extends RefCounted
## Validation against an external real-world GAF corpus (skipped when none is available).
##
## A corpus is a folder holding one sub-folder per bundle (<bundle>/<bundle>.gaf).
## Assets are not shipped with the repo, so the folder comes from .env (tests/env.gd):
##   1. GAF_CORPUS_DIR  - the folder that holds the bundles
##   2. GAF_SAMPLES_DIR - folder whose <project>/static/gaf sub-folders are scanned
## With neither key set the tests skip themselves.

const Env = preload("res://tests/env.gd")
const PROBE_BUNDLE := "screens"
const EXPECTED := {
    "anim": 46, "assets": 211, "logo": 12, "messages": 10, "optin": 9,
    "screens": 177, "textures": 6, "ui": 14, "webdemo": 3,
}

static var corpus_dir := ""


static func resolve_dir() -> String:
    ## Folder that holds the corpus bundles, or "" when no corpus is available.
    var env := Env.get_value("GAF_CORPUS_DIR")
    if env != "":
        return env.trim_suffix("/")
    var root := Env.get_value("GAF_SAMPLES_DIR")
    if root == "":
        return ""
    var candidates: Array = []
    for project in DirAccess.get_directories_at(root):
        var candidate := "%s/%s/static/gaf" % [root, project]
        if _has_bundles(candidate):
            candidates.append(candidate)
    candidates.sort()
    # several folders can carry the bundle names: prefer one whose bundle sizes match
    for candidate in candidates:
        var probe := "%s/%s/%s.gaf" % [candidate, PROBE_BUNDLE, PROBE_BUNDLE]
        var asset := GafAssetLoader.load_asset(probe)
        var timelines := asset.timelines.size() if asset != null else -1
        GafAssetLoader.unload(probe)
        if timelines == EXPECTED[PROBE_BUNDLE]:
            return candidate
    return candidates[0] if not candidates.is_empty() else ""


static func _has_bundles(dir_path: String) -> bool:
    for bundle in EXPECTED:
        if not DirAccess.dir_exists_absolute("%s/%s" % [dir_path, bundle]):
            return false
    return true


static func run(root: Node) -> int:
    corpus_dir = resolve_dir()
    if corpus_dir == "":
        print("[SKIP] corpus: no GAF corpus found (set GAF_CORPUS_DIR in .env)")
        return 0
    var failures := 0
    print("== GAF corpus asset tests (%s) ==" % corpus_dir)
    failures += _test_all_load(root)
    failures += _test_screen_map_back(root)
    failures += _test_sequences(root)
    failures += _test_complete(root)
    failures += _test_textfield(root)
    failures += _test_masks(root)
    failures += _test_child_clip_start(root)
    failures += _test_negative_alpha_reset(root)
    failures += _test_wrap_resets_hidden(root)
    failures += _test_costs(root)
    return failures


static func _test_child_clip_start(root: Node) -> int:
    # original Starling GAFMovieClip: play(applyToAllChildren = false) -> child timelines keep their frame
    var failures := 0
    var asset := _load("screens")
    var clip := _make_clip(root, asset, "screen_map_back")
    var btn: GafMovieClip = clip.get_child_by_name("btn_left")
    clip.play()
    for i in 60:
        clip.advance(1.0 / 60.0)
    if btn.get_current_frame() != 1 or btn.playing:
        print("[FAIL] corpus child start: play() started a nested clip (frame=%d playing=%s)" % [btn.get_current_frame(), str(btn.playing)])
        failures += 1
    clip.play(true)
    for i in 60:
        clip.advance(1.0 / 60.0)
    if btn.get_current_frame() <= 1:
        print("[FAIL] corpus child start: play(true) did not start the nested clip (frame=%d)" % btn.get_current_frame())
        failures += 1
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus nested clips only start on play(true) (original semantics)")
    return failures


static func _test_negative_alpha_reset(root: Node) -> int:
    # original draw(): instance alpha < 0 -> child mc.reset(); the child keeps _started
    var failures := 0
    var asset := _load("anim")
    var clip := _make_clip(root, asset, "actor_tears")
    clip.play(true)
    var c0: GafMovieClip = clip._nested_clips[0]
    var max_frame := 0
    var reset_seen := false
    for i in 240:
        clip.advance(1.0 / 60.0)
        var f := c0.get_current_frame()
        max_frame = maxi(max_frame, f)
        if max_frame > 1 and f == 1:
            reset_seen = true
            break
    if not reset_seen:
        print("[FAIL] corpus negative alpha: nested clip never reset (max frame %d)" % max_frame)
        failures += 1
    if not c0._started:
        print("[FAIL] corpus negative alpha: _started lost after reset")
        failures += 1
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus negative alpha resets a nested clip (actor_tears)")
    return failures


static func _test_wrap_resets_hidden(root: Node) -> int:
    # original changeCurrentFrame(): on loop wrap every nested clip still hidden gets reset()
    var failures := 0
    var asset := _load("logo")
    var clip := _make_clip(root, asset, "logo_anim")
    clip.play(true)
    var kids: Array = clip._nested_clips
    var prev_frame := clip.get_current_frame()
    var wrapped := false
    var max_seen: Array = []
    for k in kids:
        max_seen.append(0)
    for i in 700:
        clip.advance(1.0 / 60.0)
        var pf := clip.get_current_frame()
        for j in kids.size():
            max_seen[j] = maxi(max_seen[j], kids[j].get_current_frame())
        if pf < prev_frame:
            wrapped = true
            break
        prev_frame = pf
    if not wrapped:
        print("[FAIL] corpus wrap: logo_anim did not wrap in 700 ticks")
        failures += 1
    else:
        for j in kids.size():
            if kids[j]._hidden and (kids[j].get_current_frame() != 1 or not kids[j]._reset):
                print("[FAIL] corpus wrap: hidden nested clip %d not reset (frame=%d reset=%s)" % [j, kids[j].get_current_frame(), str(kids[j]._reset)])
                failures += 1
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus loop wrap resets hidden nested clips (logo_anim)")
    return failures


static func _load(bundle: String) -> GafAsset:
    return GafAssetLoader.load_asset("%s/%s/%s.gaf" % [corpus_dir, bundle, bundle])


static func _shown(n: Node) -> bool:
    # is_visible_in_tree() is unreliable headless (root Window reports hidden), walk the chain instead
    var cur: Node = n
    while cur != null:
        if cur is CanvasItem and not cur.visible:
            return false
        cur = cur.get_parent()
    return true


static func _count_visible(n: Node) -> int:
    var c := 1 if _shown(n) else 0
    for ch in n.get_children():
        c += _count_visible(ch)
    return c


static func _make_clip(root: Node, asset: GafAsset, linkage: String) -> GafMovieClip:
    var timeline := asset.get_timeline_by_linkage(linkage)
    var clip := GafMovieClip.new()
    root.add_child(clip)
    clip.setup(asset, timeline, {"auto_advance": false})
    return clip


static func _test_all_load(root: Node) -> int:
    var failures := 0
    var total := 0
    var t0 := Time.get_ticks_usec()
    for bundle in EXPECTED:
        var asset := _load(bundle)
        if asset == null:
            print("[FAIL] corpus: %s.gaf failed to load" % bundle)
            failures += 1
            continue
        var n: int = asset.timelines.size()
        total += n
        if n != EXPECTED[bundle]:
            print("[FAIL] corpus: %s timelines=%d (expected %d)" % [bundle, n, EXPECTED[bundle]])
            failures += 1
    print("[INFO] corpus: %d bundles / %d timelines loaded in %.0f ms" % [EXPECTED.size(), total, (Time.get_ticks_usec() - t0) / 1000.0])
    if failures == 0:
        print("[PASS] corpus: all 9 bundles load (488 timelines)")
    return failures


static func _test_screen_map_back(root: Node) -> int:
    var failures := 0
    var asset := _load("screens")
    var clip := _make_clip(root, asset, "screen_map_back")
    if clip.get_total_frames() != 1:
        print("[FAIL] corpus screen_map_back: frames=%d" % clip.get_total_frames())
        failures += 1
    var title := clip.get_child_by_name("title")
    if title == null or not (title is GafTextField):
        print("[FAIL] corpus screen_map_back: part 'title' is not a GafTextField")
        failures += 1
    elif title.label.text != "CAMP":
        print("[FAIL] corpus screen_map_back: title text '%s' (expected CAMP)" % title.label.text)
        failures += 1
    var btn := clip.get_child_by_name("btn_left")
    if btn == null or not (btn is GafMovieClip):
        print("[FAIL] corpus screen_map_back: part 'btn_left' is not a GafMovieClip")
        failures += 1
    var vis := _count_visible(clip)
    if vis < 20:
        print("[FAIL] corpus screen_map_back: only %d visible nodes" % vis)
        failures += 1
    print("[INFO] corpus screen_map_back: visible=%d children=%d" % [vis, clip.get_child_count()])
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus screen_map_back (parts + textfield + nested clips)")
    return failures


static func _test_sequences(root: Node) -> int:
    var failures := 0
    var asset := _load("anim")
    var clip := _make_clip(root, asset, "zombie_scratch_blood")
    var seq = clip.set_sequence("front_1_wound", true)
    if seq == null:
        print("[FAIL] corpus sequences: 'front_1_wound' missing")
        clip.queue_free()
        return 1
    if clip.get_current_frame() != 1:
        print("[FAIL] corpus sequences: start frame=%d" % clip.get_current_frame())
        failures += 1
    var mn := 999
    var mx := 0
    for i in 300:
        clip.advance(1.0 / 60.0)
        var f := clip.get_current_frame()
        mn = mini(mn, f)
        mx = maxi(mx, f)
    if mn != 1 or mx != 7:
        print("[FAIL] corpus sequences: played frames %d..%d (expected 1..7)" % [mn, mx])
        failures += 1
    if clip.get_current_sequence() != "front_1_wound":
        print("[FAIL] corpus sequences: current_sequence=%s" % clip.get_current_sequence())
        failures += 1
    print("[INFO] corpus sequences: 5 s -> frames %d..%d" % [mn, mx])
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus sequences (set_sequence + range loop)")
    return failures


static func _test_complete(root: Node) -> int:
    var failures := 0
    var asset := _load("anim")
    var clip := _make_clip(root, asset, "zombie_bite")
    clip.loop = false
    var done := [false]
    clip.animation_completed.connect(func(): done[0] = true)
    clip.play()
    for i in 180:
        clip.advance(1.0 / 60.0)
    if clip.get_current_frame() != clip.get_total_frames():
        print("[FAIL] corpus complete: frame=%d total=%d" % [clip.get_current_frame(), clip.get_total_frames()])
        failures += 1
    if clip.playing:
        print("[FAIL] corpus complete: still playing")
        failures += 1
    if not done[0]:
        print("[FAIL] corpus complete: animation_completed not emitted")
        failures += 1
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus non-loop completion (zombie_bite 24 frames)")
    return failures


static func _test_textfield(root: Node) -> int:
    var failures := 0
    var asset := _load("messages")
    var clip := _make_clip(root, asset, "hold_to_skip")
    var tf: GafTextField = null
    for ch in clip.get_children():
        if ch is GafTextField:
            tf = ch
            break
    if tf == null:
        print("[FAIL] corpus textfield: no textfield node in hold_to_skip")
        clip.queue_free()
        return 1
    var original: String = tf.label.text
    tf.set_text("HELLO 123")
    for i in 30:
        clip.advance(1.0 / 60.0)
    if tf.label.text != "HELLO 123":
        print("[FAIL] corpus textfield: override lost ('%s')" % tf.label.text)
        failures += 1
    print("[INFO] corpus textfield: original='%s' size=%d" % [original, tf.config.size])
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus textfield (GafTextField + set_text)")
    return failures


static func _test_masks(root: Node) -> int:
    var failures := 0
    var asset := _load("assets")
    var clip := _make_clip(root, asset, "actor_creature")
    var masks := 0
    for ch in clip.get_children():
        if ch is GafMask:
            masks += 1
    if masks < 2:
        print("[FAIL] corpus masks: actor_creature mask wrappers=%d (expected 2)" % masks)
        failures += 1
    clip.queue_free()
    if failures == 0:
        print("[PASS] corpus texture masks (actor_creature, 2 mask wrappers)")
    return failures


static func _test_costs(root: Node) -> int:
    # informational: build + 60 frames of advance for the heaviest real clips
    var failures := 0
    var screens := _load("screens")
    for linkage in ["keyboard_config_screen", "screen_map_front", "map_region_set2", "screen_map_back"]:
        var timeline := screens.get_timeline_by_linkage(linkage)
        if timeline == null:
            print("[FAIL] corpus cost: %s missing" % linkage)
            failures += 1
            continue
        var t0 := Time.get_ticks_usec()
        var clip := GafMovieClip.new()
        root.add_child(clip)
        clip.setup(screens, timeline, {"auto_advance": false})
        var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
        var t1 := Time.get_ticks_usec()
        for i in 60:
            clip.advance(1.0 / 60.0)
        var adv_ms := (Time.get_ticks_usec() - t1) / 1000.0 / 60.0
        print("[INFO] corpus cost %-24s build=%5.1f ms  advance=%6.3f ms/frame  children=%d  visible=%d" % [
            linkage, build_ms, adv_ms, clip.get_child_count(), _count_visible(clip)])
        clip.queue_free()
    return failures
