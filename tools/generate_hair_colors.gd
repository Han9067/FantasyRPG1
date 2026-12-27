# Run from the project root with godot --headless --script tools/generate_hair_colors.gd
# Append -- f10.png to generate all nine colors for just that black sprite.
# The game loads the resulting PNGs on demand. No recoloring is done during play.
extends SceneTree

const ROOT := "res://resource/Sprites/Characters/hair/"
# Match the four value steps of the original brown and gold variants.
const SHADES := {
	"0a0a0a": 0, "0f0f0f": 0, "19161d": 0,
	"141414": 1, "181818": 1, "1e1e1e": 2, "2d2d2d": 3,
}
const PALETTES := {
	"red": ["501925", "78252e", "9e3438", "d55549"],
	"blue": ["192443", "253766", "334e8f", "527ccd"],
	"purple": ["322143", "492e66", "67418e", "995fc3"],
	"silver": ["454b61", "696f88", "929eb2", "d9e3ef"],
}
# These variants are also edited by hand. Only write them for named sprites.
const ORIGINAL_PALETTES := {
	"dark brown": ["362516", "523a22", "725432", "936f44"],
	"light brown": ["503820", "775633", "9e764a", "bf925f"],
	"dark gold": ["533a0e", "795816", "a07a22", "c49932"],
	"gold": ["674810", "956e1c", "be942f", "e3b948"],
	"light gold": ["785c1a", "aa8931", "d6b454", "f5d778"],
}


func _initialize() -> void:
	var files := DirAccess.get_files_at(ROOT + "black")
	var selected := OS.get_cmdline_user_args()
	var palettes := PALETTES.duplicate()
	if not selected.is_empty():
		for file in selected:
			if not file.ends_with(".png") or file not in files:
				push_error("Unknown black hair sprite " + file)
				quit(1)
				return
		files = selected
		palettes.merge(ORIGINAL_PALETTES)
	for folder: String in palettes:
		var output := ROOT + folder + "/"
		if DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("Cannot create " + output)
			quit(1)
			return
		for file in files:
			if not file.ends_with(".png"):
				continue
			var sprite := Image.new()
			var bytes := FileAccess.get_file_as_bytes(ROOT + "black/" + file)
			if sprite.load_png_from_buffer(bytes) != OK or sprite.get_size() != Vector2i(32, 32):
				push_error("Invalid hair sprite " + file)
				quit(1)
				return
			sprite.convert(Image.FORMAT_RGBA8)
			for y in sprite.get_height():
				for x in sprite.get_width():
					var pixel := sprite.get_pixel(x, y)
					var key := pixel.to_html(false)
					# Leave outlines, transparency and accessories unchanged.
					if pixel.a > 0 and key in SHADES:
						var ink := Color(palettes[folder][SHADES[key]])
						ink.a = pixel.a
						sprite.set_pixel(x, y, ink)
			if sprite.save_png(output + file) != OK:
				push_error("Cannot save " + output + file)
				quit(1)
				return
	quit()
