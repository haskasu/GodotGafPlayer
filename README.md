# GodotGafPlayer

GAF animation player for Godot 4 — a GDScript port of the Pixi GAF player. Plays `.gaf`
files (2D animation timelines exported from Adobe Animate / Flash projects through the
GAF Converter, as used by Starling and Pixi) with plain 2D nodes and no dependencies
beyond Godot itself.

![GAF Player for Godot demo](docs/preview.png)

- Runtime parsing of .gaf (v4/v5) + external PNG atlases
- Timelines, nested timelines, sequences, named parts, frame actions
- pivot / rotation / elementScale / zIndex / alpha
- colorTransform + colorMatrix filters (GPU shader)
- texture masks
- optional .gaf import plugin (enabled in the demo project)

See docs/PLAN.md for the roadmap and docs/COMPATIBILITY.md for the feature matrix.

## Requirements

- Godot 4.4+ (developed and tested against 4.7.2 stable). The demo project's
  `project.godot` declares 4.7, so opening this repo itself in 4.4-4.6 shows a version
  warning; the addon folder has no such requirement.

## Installation

Only `addons/gaf_player/` is needed in your project. `demo/`, `tests/`, `tools/`,
`docs/` and `.vscode/` belong to this repository's test project.

1. Copy `addons/gaf_player/` into your project's `addons/` folder — either download the
   repo ZIP (Code > Download ZIP, or a release asset) and copy the folder, or
   `git clone https://github.com/haskasu/GodotGafPlayer.git` and copy it from there.
   `git submodule add` also works.
2. Runtime use needs nothing else: `GafAssetLoader`, `GafAsset`, `GafMovieClip`,
   `GafSprite`, `GafTextField`, `GafMask` are global class names, already available to
   your scripts.
3. Optional: enable **GAF Player** in *Project > Project Settings > Plugins* to get the
   `.gaf` importer (`.gaf` files then import as `GafFileResource` in the FileSystem
   dock). Without the plugin, load from script with `GafAssetLoader.load_asset()`.

Each `.gaf` needs its atlas PNG next to it in the same folder, same base name
(`hero.gaf` + `hero.png`). The addon is MIT licensed (`addons/gaf_player/LICENSE`,
or `LICENSE` at the repo root).

## Quick start

    # path is wherever you put the file; the demo assets are under res://demo/assets/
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

`demo/assets/fonts/Cubic_11.ttf` is the Cubic 11 font (俐方體11號, a M+ BITMAP FONTS
derivative by Neo K. Shih-yin / Cen-cyun Liu / Luke Liu); its embedded license grants
use, copy and distribution, commercial included. It is demo data only — the addon does
not need it, and GAF text fields resolve any font you pass to
`GafAssetLoader.register_font()`.

## Project layout

    addons/gaf_player/   runtime addon (core parser, nodes, filters, shaders, importer)
    demo/                demo scene + generated test assets (test/hero/cover/text)
    tests/               headless tests, golden JSON, screenshot capture, corpus validation + bench
    tools/               godot.cmd wrapper, Python golden generator, demo asset generator, preview renderer
    docs/                plan + compatibility

## Development

Local settings live in `.env` at the repo root (gitignored). Copy the example and fill in
the paths for your machine:

    copy .env.example .env

`tools/godot.cmd` wraps the Godot binary, so Godot does not have to be on PATH: it reads
`GODOT_BIN` from `.env` and falls back to `godot_console.exe` / `godot.exe` found on PATH.
`tools/godot.cmd` and the `.vscode` tasks are Windows-only; on Linux/macOS run
`godot --headless --path . --script res://tests/run_tests.gd` directly.

    rem headless tests
    tools\godot.cmd --headless --path . --script res://tests/run_tests.gd

The other `.env` keys configure the optional tests, whose assets are not shipped in the
repo; they skip themselves when a key is empty or the path does not exist. `tests/env.gd`
reads `.env`, so `tools/godot.cmd`, plain `godot` runs and the debugger see the same values:

    GODOT_BIN            Godot console executable (used by tools\godot.cmd)
    GAF_CORPUS_DIR       corpus folder with one sub-folder per bundle
                         (tests/test_corpus.gd, tests/bench_corpus.gd)
    GAF_SAMPLES_DIR      alternative: <project>/static/gaf is scanned for a corpus
    GAF_SAMPLE_SCALE2    external sample: scale=2 atlas     (tests/test_external.gd)
    GAF_SAMPLE_TEXT      external sample: text fields
    GAF_SAMPLE_BIG       external sample: masks + colorMatrix

    rem regenerate golden JSON (Python reference parser)
    python tools\gen_golden.py

    rem open the editor
    tools\godot.cmd -e --path .

For the demo: keys 1/2/3/4 switch assets, Space play/pause, Left/Right frame step,
L toggle loop.

### VS Code

`.vscode/` holds the tasks and debug configs and carries no machine paths: the tasks get
`GODOT_BIN` from `.env`, and the debug configs read `godotTools.editorPath.godot4` from your
VS Code user settings (set it there, not in the repo).

- Tasks (`Terminal > Run Task...`; `Ctrl+Shift+B` runs the default one):
  - **GAF: tests (headless)** - default build task, prints `TESTS: PASS` / `TESTS: FAIL`
  - **GAF: demo (windowed)** - runs `res://demo/main.tscn`
  - **GAF: capture screenshot** - writes `user://gaf_capture.png` (path printed)
  - **GAF: regenerate demo assets + goldens** - `make_demo_assets.py` + `gen_golden.py`
  - **GAF: open Godot editor**
- Debug (`F5`) needs the Godot Tools extension (`code --install-extension geequlim.godot-tools`):
  - `GAF: demo (debug, godot-tools)` - breakpoints in GDScript while the demo plays
  - `GAF: tests (headless, godot-tools)` - `--headless --script res://tests/run_tests.gd` under the debugger
  - set `godotTools.editorPath.godot4` in your **user** settings (not the workspace) to your
    Godot **editor** executable, e.g. `"C:/Tools/Godot/Godot_v4.x-stable_win64.exe"`.
    The extension also accepts `${env:VAR}`, but it expands it from the VS Code process
    environment (`process.env`) - it does not read `.env`, so that form needs a real
    user/system variable and a VS Code restart

## Credits and trademarks

- `addons/gaf_player/icon.png` combines the Godot robot-head logo (© Godot Engine
  contributors, CC BY 4.0 — https://godotengine.org/press/) with the teal/white palette
  and right-pointing arrow motif of GAF Media (https://www.gafmedia.com/).
- GAF and the GAF logo are trademarks of GAF Media; Godot is a trademark of the Godot
  Engine project. This addon is an independent port, not affiliated with or endorsed by
  either.
