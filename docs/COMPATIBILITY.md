# GAF Player — Compatibility

Tested with Godot 4.7.2 (GDScript). Reference implementation: Pixi GAF player
(TypeScript / Pixi).

## Format

| Item | Status |
|---|---|
| GAF v5 (5.9 files) | supported |
| GAF v4 tags (ATLAS/OBJECTS/FRAMES) | parser implemented, not covered by tests |
| GAF v3 and older | only the legacy header (no tagged data) |
| GAC compressed files | explicit error (same as Pixi) |
| Multiple scales / CSFs | default selection + set_scale / set_csf |
| Rotated atlas regions (ATLAS3) | parser + draw_texture_rect_region(transpose) |
| Scale9 grids | parsed only (no rendering) |
| External PNG atlases | res://, user://, absolute paths, multiple sources |
| Editor import plugin (.gaf -> GafFileResource) | optional, enabled in the demo project |

## Playback

| Feature | Status |
|---|---|
| Timeline / nested timeline | supported |
| play / stop / goto_and_stop / goto_and_play | supported |
| fps / loop / skip_frames / reverse | supported |
| Sequences (set_sequence, clear_sequence) | supported |
| Named parts (get_child_by_name) | supported |
| Frame actions (stop/play/goto) | supported |
| dispatchEvent | gaf_event signal |
| zIndex ordering | move_child per frame (stable ties) |
| alpha / negative alpha reset | supported |
| Color transform (7 floats) | shader |
| Color matrix (20 floats) | shader (P0) |
| Blur / glow / drop shadow | parsed + warning, shader hook pending |
| Texture masks | CLIP_CHILDREN_ONLY |
| Timeline / text field masks | warning (falls back to unmasked) |
| Nested masks | not supported (Godot clip_children limitation) |
| Text fields | Label (font by name via GafAsset.get_font / register_font, size, color, align, word wrap) |
| Sounds | SOUNDS tag stored raw; playback TODO |
| Debug regions / bounds overlay | not implemented |

## Playback state semantics (reference: StarlingGAFPlayer)

Reference implementation for playback state is the original AS3 player
(https://github.com/CatalystApps/StarlingGAFPlayer, `GAFMovieClip.as`); the Pixi port is the
intermediate reference for the binary format and display list. Behaviour kept/restored from the AS3:

- **Child timelines only start on `play(true)`.** Original `play(applyToAllChildren: Boolean = false)`
  sets `_started` on itself and cascades it to `_mcVector` children only when `applyToAllChildren`;
  `draw()` calls `mc._play(true)` only for `mc._started` children. `play()`, `stop()`,
  `gotoAndStop()`, `gotoAndPlay()`, `setSequence()` do **not** cascade (the demo calls `play(true)`).
- **`_reset` / negative-alpha resume.** Instance `alpha < 0` calls `child.reset()`; when the child
  shows again and `_reset && _started`, the parent calls `_play(true)` so a cascaded child keeps
  running from its first frame (`actor_tears`, `actor_creature`, `logo_anim` in the corpus exercise this).
- **`_hidden` and loop wrap.** Every frame marks nested clips hidden, then clears it for clips
  present in the frame; when the timeline wraps (`loop`), nested clips still hidden are `reset()`.
  (The Pixi port has this block commented out; the addon implements the original.)
- **Cascade guard.** `_play(applyToAllChildren = true)` on a clip whose current frame has a
  `STOP` or self-targeting `GOTO_AND_STOP` action stops instead of starting children.

## Known differences vs the Pixi player

- GAF.use99alpha / mipmap globals are not applicable; Godot handles batching.
- Container (movie clip) filters are applied per child sprite/text field instead of
  one offscreen pass (no CanvasGroup yet). Visual result is close for color matrices
  but not pixel-identical for group filters.
- Text fields ignore GAF pivot/anchor details and use Label alignment instead; the font name is
  resolved to `<gaf dir>/fonts/<name>.ttf|otf` (or an override registered with
  `GafAssetLoader.register_font`), and bold / italic / letterSpacing / leading are ignored.
- Masks use Godot clip_children; it cannot nest and cannot live inside a CanvasGroup,
  so masked content with group filters is a limitation.
- scale = 2 atlases follow the Pixi maths (tx * asset.scale, element pivot /
  element scale). Use clip.scale = 0.5 if you want logical 1x display.

## Exporting .gaf files

The addon ships an optional EditorImportPlugin
(addons/gaf_player/import/gaf_importer.gd). Enable the plugin in
Project Settings > Plugins and Godot imports each .gaf into a GafFileResource
that holds the raw bytes; GafAssetLoader reads that resource automatically.
The demo project has the plugin enabled and the .gaf.import files are checked in.

If you prefer not to use the importer, add *.gaf to the export
"Filters to export non-resource files" list instead.

The PNG atlas is a normal imported texture and is exported automatically.

## Validated asset sets

- demo assets (test.gaf, hero.gaf, cover.gaf, text.gaf): golden parser JSON, playback, masks,
  filters, dynamic text fields (Cubic_11.ttf font resolution)
- external samples (paths from `.env`, not in the repo): a scale=2 atlas, a text-field
  asset and a big asset with masks + colorMatrix
- sample corpus (9 bundles, 488 timelines, GAF v5.9, local only - not in the repo): all load;
  sequences, goto, completion, named parts, text fields and texture masks verified
  (tests/test_corpus.gd); windowed 0.39-0.78 ms/frame for full-screen clips, 1.48 ms for
  25 anim clips at once.
  Features present in the corpus that are parsed but not rendered yet: 6 blur/colorMatrix
  filters (screens, ui), 0 sounds, 0 frame actions.

## Test coverage

- tests/test_parse.gd — compares parser output against a Python reference parser
  (tools/gen_golden.py) for test.gaf, hero.gaf, cover.gaf, text.gaf.
- tests/test_playback.gd — frame visibility, transforms, nested clips, masks, text fields
  (font / wrap / set_text override / animated field), colorTransform/colorMatrix shader parameters.
- tests/test_external.gd — optional tests against larger assets outside the repo, each
  configured by a key in `.env` (skipped when unset or missing): `GAF_SAMPLE_SCALE2`
  (scale=2 atlas), `GAF_SAMPLE_TEXT` (text fields), `GAF_SAMPLE_BIG` (masks + colorMatrix).
- tests/test_corpus.gd — optional validation against an external GAF corpus
  (`.env`: `GAF_CORPUS_DIR`, or `<GAF_SAMPLES_DIR>/*/static/gaf`; skipped when none is
  found): 9 bundles / 488 timelines, named parts, text fields, sequences, non-loop
  completion, texture masks, build/advance cost.
- tests/env.gd — reads the gitignored `.env` (falls back to the process environment) so
  `tools/godot.cmd`, plain `godot` runs and the debugger see the same settings.
- tests/bench_corpus.gd — windowed perf bench (windowed, vsync off):
  `tools\godot.cmd --path . --resolution 1280x720 --script res://tests/bench_corpus.gd -- <bundle> <linkage> <count>`

Run everything with:

    tools\godot.cmd --headless --path . --script res://tests/run_tests.gd

Visual smoke test (opens a window and saves a screenshot):

    tools\godot.cmd --path . --script res://tests/capture.gd
    rem -> %APPDATA%\Godot\app_userdata\GodotGAFPlayer\gaf_capture.png
