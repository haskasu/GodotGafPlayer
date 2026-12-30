extends SceneTree
## Renders the marketing preview image (docs/preview.png). Run without --headless:
##   godot --path . --resolution 1280x720 --script res://tools/preview.gd
## The image is written to user://preview.png (copy it to docs/preview.png).

const BG := Color(0.075, 0.09, 0.12)
const INK := Color(0.96, 0.97, 1.0)
const MUTED := Color(0.76, 0.80, 0.88)
const FONT_PATH := "res://demo/assets/fonts/Cubic_11.ttf"

var _frame := 0


func _initialize() -> void:
	var background := ColorRect.new()
	background.color = BG
	background.size = Vector2(1280, 720)
	background.z_index = -100
	root.add_child(background)

	# soft panel behind the right-hand showcase so the tiles read as a card
	var panel := ColorRect.new()
	panel.color = Color(0.11, 0.13, 0.18)
	panel.position = Vector2(760, 190)
	panel.size = Vector2(512, 460)
	panel.z_index = -50
	root.add_child(panel)

	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	var title := Label.new()
	title.text = "GAF Player for Godot"
	title.position = Vector2(56, 40)
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", INK)
	if font != null:
		title.add_theme_font_override("font", font)
	root.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "GafMovieClip  ·  timelines  ·  nested clips  ·  masks  ·  color filters  ·  text fields"
	subtitle.position = Vector2(60, 112)
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", MUTED)
	if font != null:
		subtitle.add_theme_font_override("font", font)
	root.add_child(subtitle)

	_add_clip("res://demo/assets/hero.gaf", "player", Vector2(206, 432), 3.0, 0, 20)
	_add_clip("res://demo/assets/cover.gaf", "", Vector2(1017, 424), 1.0, 0, 1)
	_add_clip("res://demo/assets/text.gaf", "text_demo", Vector2(530, 500), 0.875, 0, 1)

	process_frame.connect(_on_frame)


func _add_clip(path: String, linkage: String, position: Vector2, clip_scale: float, timeline_index: int = -1, frame_number: int = 0) -> void:
	var asset := GafAssetLoader.load_asset(path)
	if asset == null:
		print("preview: failed to load ", path)
		return
	var timeline := asset.get_timeline_by_linkage(linkage) if not linkage.is_empty() else null
	if timeline == null and timeline_index >= 0 and timeline_index < asset.timelines.size():
		timeline = asset.timelines[timeline_index]
	if timeline == null and not asset.timelines.is_empty():
		timeline = asset.timelines[0]
	var clip := GafMovieClip.new()
	clip.position = position
	clip.scale = Vector2(clip_scale, clip_scale)
	clip.setup(asset, timeline, { "fps": 24.0 })
	root.add_child(clip)
	if frame_number > 0:
		clip.goto_and_stop(frame_number)
	else:
		clip.play(true)


func _on_frame() -> void:
	_frame += 1
	if _frame < 12:
		return
	var image := root.get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://preview.png")
	var error := image.save_png(path)
	print("PREVIEW ", path, " size=", str(image.get_size()), " error=", error)
	quit(0)
