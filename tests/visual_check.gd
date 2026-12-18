extends Node
## Verifies sprite assets are non-empty, correctly sized, and match the
## dark/serious palette target. Prints a compact report.

var fails := 0


func _check(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL: ", what)


func _ready() -> void:
	await get_tree().process_frame
	var checked := 0
	var dark_total := 0.0
	var lum_count := 0
	for cls in DB.CLASSES:
		var path: String = "res://assets/sprites/entities/%s.png" % cls
		var img: Image = load(path).get_image()
		_check(img.get_width() == 1280 and img.get_height() == 256,
			"%s sheet 1280x256 (got %dx%d)" % [cls, img.get_width(), img.get_height()])
		img.convert(Image.FORMAT_RGBA8)
		var nonzero := 0
		var lum_sum := 0.0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.04:  # alpha normalized 0..1 after RGBA8 convert
					nonzero += 1
					lum_sum += (c.r + c.g + c.b) / 3.0
		_check(nonzero > 5000, "%s sheet has art (%d px)" % [cls, nonzero])
		if nonzero > 0:
			dark_total += lum_sum / float(nonzero)
			lum_count += 1
		checked += 1
	var avg_lum := dark_total / maxf(1.0, float(lum_count))
	print("  avg sprite luminance: %.3f (0=black, 1=white)" % avg_lum)
	_check(avg_lum > 0.05 and avg_lum < 0.62,
		"palette is dark-but-readable (epic/serious)")

	# Every referenced tile/effect texture must exist.
	var refs := 0
	for k in ["tiles/wall", "tiles/floor_0", "effects/slash_0", "effects/explosion_0",
			"ui/vignette", "ui/portrait_warrior", "ui/joy_base"]:
		var p := "res://assets/sprites/%s.png" % k
		_check(ResourceLoader.exists(p), "texture %s" % k)
		refs += 1
	# Audio files.
	for sfx_id in ["slash", "hit", "crit", "fire", "ice", "zap", "boom", "death",
			"hurt", "levelup", "flask", "portal"]:
		_check(ResourceLoader.exists("res://assets/audio/%s.wav" % sfx_id),
			"audio %s.wav" % sfx_id)
	print("visual check: %d sheets, %d refs, %d failures" % [checked, refs, fails])
	if fails == 0:
		print("=== VISUAL CHECKS PASSED ===")
	get_tree().quit(1 if fails > 0 else 0)
