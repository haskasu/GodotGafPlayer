extends SceneTree
## Headless test runner:
##   tools/godot.cmd --headless --path . --script res://tests/run_tests.gd

const ParseTests = preload("res://tests/test_parse.gd")
const PlaybackTests = preload("res://tests/test_playback.gd")
const ExternalTests = preload("res://tests/test_external.gd")
const PoptotsTests = preload("res://tests/test_poptots.gd")


func _initialize() -> void:
    var failures := 0
    print("== GAF parse tests ==")
    failures += ParseTests.run()
    print("== GAF playback tests ==")
    failures += PlaybackTests.run(root)
    print("== GAF external sample tests ==")
    failures += ExternalTests.run(root)
    failures += PoptotsTests.run(root)
    GafAssetLoader.clear_cache()
    GafFilter.reset_cache()
    if failures == 0:
        print("TESTS: PASS")
    else:
        print("TESTS: FAIL (%d)" % failures)
    quit(0 if failures == 0 else 1)
