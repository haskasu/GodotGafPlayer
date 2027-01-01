# GAF Player for Godot

GAF animation player for Godot 4 — a GDScript port of the Pixi GAF player. Plays `.gaf`
files (2D animation timelines exported from Adobe Animate / Flash projects through the
GAF Converter, as used by Starling and Pixi) with plain 2D nodes and no dependencies
beyond Godot itself.

This folder is the whole addon. Source, demo project, tests and the full documentation
live at https://github.com/haskasu/GodotGafPlayer.

## Install

Copy `gaf_player/` into your project's `addons/` folder (so you get
`res://addons/gaf_player/plugin.cfg`), or install it from the Godot Asset Library.

- **Runtime**: nothing else to do — `GafAssetLoader`, `GafAsset`, `GafMovieClip`,
  `GafSprite`, `GafTextField`, `GafMask` are global class names.
- **Optional importer**: enable **GAF Player** in *Project > Project Settings >
  Plugins* to import `.gaf` files as `GafFileResource` in the FileSystem dock.

Requires Godot 4.4+ (developed and tested on 4.7.2).

## Quick start

    var asset := GafAssetLoader.load_asset("res://path/to/hero.gaf")
    var clip := GafMovieClip.new()
    add_child(clip)
    clip.setup(asset, asset.get_timeline_by_linkage("player"))
    clip.play(true)  # true = also start nested timelines

    clip.goto_and_stop(10)
    clip.set_sequence("front_idle", true)
    clip.loop_all(false)
    var head := clip.get_child_by_name("head")
    clip.gaf_event.connect(func(name, data): print(name, data))
    clip.animation_completed.connect(func(): print("done"))

Asset options:

    asset.set_scale(2.0)      # only scales present in the GAF file
    asset.set_csf(1.0)
    asset.ensure_textures()

Text field fonts resolve to `<gaf dir>/fonts/<name>.ttf|otf`, then
`<gaf dir>/<name>.ttf|otf`; override with
`GafAssetLoader.register_font("Cubic_11", load("res://fonts/Cubic_11.ttf"))`.

Each `.gaf` needs its atlas PNG next to it, same folder and base name
(`hero.gaf` + `hero.png`).

`GafAssetLoader` caches by path; call `GafAssetLoader.unload(path)` or
`GafAssetLoader.clear_cache()` to release.

## Feature notes

Supported: timelines, nested timelines, sequences, named parts, frame actions,
pivot / rotation / scale / zIndex / alpha, color transform and color matrix filters
(shader), texture masks, dynamic text fields, optional `.gaf` importer.

Not there yet: blur / glow / drop shadow are parsed but not rendered, scale9 grids are
parsed but not rendered, timeline / text field masks fall back to unmasked, sounds are
parsed but not played, GAF v4 tags are implemented but untested, GAC-compressed files
are rejected. See `docs/COMPATIBILITY.md` in the repository for the full matrix.

## License

MIT — see `LICENSE` in this folder. The icon combines the Godot logo (© Godot Engine
contributors, CC BY 4.0) with the GAF Media colours and arrow motif; see the repository
README for the trademark note.
