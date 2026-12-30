# GodotGafPlayer

GAF animation player for Godot 4, a GDScript port of the Pixi GAF player
(D:\projects\cg\Pixi\src\gafs).

- Runtime parsing of .gaf (v4/v5) + external PNG atlases
- Timelines, nested timelines, sequences, named parts, frame actions
- pivot / rotation / elementScale / zIndex / alpha
- colorTransform + colorMatrix filters (GPU shader)
- texture masks
- optional .gaf import plugin (enabled in the demo project)

See docs/PLAN.md for the roadmap and docs/COMPATIBILITY.md for the feature matrix.

## Requirements

- Godot 4.4+ (developed against 4.7.2)

## Quick start

    var asset := GafAssetLoader.load_asset("res://demo/assets/hero.gaf")
    var clip := GafMovieClip.new()
    add_child(clip)
    clip.setup(asset, asset.get_timeline_by_linkage("player"))
    clip.play(true)  # true = also start nested timelines (original Starling semantics:
                     # play() alone leaves nested clips on their first frame)

Useful methods:

    clip.goto_and_stop(10)
    clip.goto_and_play(1)
    clip.set_sequence("front_idle", true)
    clip.set_sequence("front_idle", false)   # go to the sequence start and stop
    clip.clear_sequence()
    clip.loop_all(false)
    clip.get_child_by_name("head")           # named part from the FLA library
    clip.gaf_event.connect(func(name, data): print(name, data))
    clip.sequence_started.connect(func(seq): print("start ", seq.id))
    clip.sequence_ended.connect(func(seq): print("end ", seq.id))
    clip.animation_completed.connect(func(): print("done"))

Asset loading / scale selection:

    var asset := GafAssetLoader.load_asset("res://demo/assets/hero.gaf")
    asset.set_scale(2.0)   # only values present in the GAF file
    asset.set_csf(1.0)
    asset.ensure_textures()

Text field fonts:

    # GAF font names resolve to <gaf dir>/fonts/<name>.ttf|otf, then <gaf dir>/<name>.ttf|otf
    # (demo: "Cubic_11" -> demo/assets/fonts/Cubic_11.ttf). Override explicitly when the
    # fonts live elsewhere:
    GafAssetLoader.register_font("Cubic_11", load("res://demo/assets/fonts/Cubic_11.ttf"))

GafAssetLoader caches by path; call GafAssetLoader.unload(path) or
GafAssetLoader.clear_cache() to release.

## Validation against a real project (pop_tots)

`tests/test_poptots.gd` checks the addon against the 9 GAF bundles of the pop_tots game
(`D:/projects/cg/pop_tots/static/gaf`: 488 timelines, 12,004 frames, 19,156 frame instances,
GAF v5.9, one 1.0-scale atlas PNG per bundle). It skips itself when the folder is absent.

- all 9 bundles / 488 timelines load in ~450 ms
- `screen_map_back`: named part `title` is a `GafTextField` ("CAMP"), `btn_left` is a nested
  `GafMovieClip`, 108 visible nodes; nested clips animate
- sequences (`zombie_scratch_blood` 5 s -> frames 1..7), non-loop completion
  (`zombie_bite` stops on 24/24 + `animation_completed`), text-field override survives frames,
  texture masks (`actor_creature`, 2 mask wrappers)
- clip build 10-29 ms, advance 0.03-0.08 ms/frame (headless)

Windowed perf, 1280x720, vsync off, 180 frames (`tests/bench_poptots.gd`):

    bundle/linkage              avg frame   fps     draw calls
    screens/screen_map_back     0.39 ms     2546    21
    screens/screen_map_front    0.47 ms     2133    25
    screens/keyboard_config_screen 0.75 ms  1330    148   (text fields -> extra Label draw calls)
    screens/map_region_set2     0.78 ms     1289    57
    anim/rootTimeline x25       1.48 ms      676    101

    tools\godot.cmd --path . --resolution 1280x720 --script res://tests/bench_poptots.gd -- screens screen_map_back 1

## Demo assets

`demo/assets/{test,hero,cover,text}.gaf` + `.png` are generated procedurally by
`tools/make_demo_assets.py` (Python stdlib only): every pixel and every timeline comes from
code, so the demo ships no third-party art and needs no GAF Converter.

    python tools/make_demo_assets.py    # rewrite demo/assets/*.gaf + *.png
    python tools/gen_golden.py          # regenerate tests/golden/*.json

- `test.gaf` (`lib_clip1`, 15 frames): pulsing square + one nested clip (moving dot)
- `hero.gaf` (`player`, 59 frames, 7 timelines): robot built from head / body / arms / legs
  sub-timelines, sequences `idle` / `walk` / `jump`, named parts
- `cover.gaf` (`cover`, 8 timelines): showcase grid — texture mask (star mask over scrolling
  stripes), colorTransform, colorMatrix, blur / drop shadow / glow filter records
- `text.gaf` (`text_demo`, 48 frames): three GAF dynamic text fields (title / multiline body
  with word wrap / sliding footer) rendered with `demo/assets/fonts/Cubic_11.ttf`
  (font name `Cubic_11`, resolved by `GafAsset.get_font`); named parts `title` / `body` /
  `footer` / `led`

## Project layout

    addons/gaf_player/   runtime addon (core parser, nodes, filters, shaders, importer)
    demo/                demo scene + generated test assets (test/hero/cover/text)
    tests/               headless tests, golden JSON, screenshot capture, pop_tots validation + bench
    tools/               godot.cmd wrapper, Python golden generator, demo asset generator
    docs/                plan + compatibility

## Development

No PATH changes are required - tools/godot.cmd calls the configured Godot binary
(GODOT_BIN, default D:\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe).

    rem headless tests
    tools\godot.cmd --headless --path . --script res://tests/run_tests.gd

    rem regenerate golden JSON (Python reference parser)
    python tools\gen_golden.py

    rem open the editor
    D:\Programs\Godot\Godot_v4.7.2-stable_win64.exe -e --path D:\projects\GodotGAFPlayer

For the demo: keys 1/2/3/4 switch assets, Space play/pause, Left/Right frame step,
L toggle loop.

### VS Code

`.vscode/` is committed (Godot path defaults match `tools/godot.cmd`; adjust if yours differs):

- Tasks (`Terminal > Run Task...`; `Ctrl+Shift+B` runs the default one):
  - **GAF: tests (headless)** - default build task, prints `TESTS: PASS` / `TESTS: FAIL`
  - **GAF: demo (windowed)** - runs `res://demo/main.tscn`
  - **GAF: capture screenshot** - writes `user://gaf_capture.png` (path printed)
  - **GAF: regenerate demo assets + goldens** - `make_demo_assets.py` + `gen_golden.py`
  - **GAF: open Godot editor**
- Debug (`F5`) needs the Godot Tools extension (`code --install-extension geequlim.godot-tools`):
  - `GAF: demo (debug, godot-tools)` - breakpoints in GDScript while the demo plays
  - `GAF: tests (headless, godot-tools)` - `--headless --script res://tests/run_tests.gd` under the debugger
  - `.vscode/settings.json` already sets `godotTools.editorPath.godot4`
