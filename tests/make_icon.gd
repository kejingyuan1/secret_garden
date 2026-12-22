extends SceneTree
## 把 icon.svg 光栅化为 Android 启动图标 res://icon_192.png（192x192）。

func _init() -> void:
	var svg: String = FileAccess.get_file_as_string("res://icon.svg")
	var img := Image.new()
	var err: int = img.load_svg_from_string(svg, 1.0)
	print("load_svg err=", err, " size=", img.get_width(), "x", img.get_height())
	if img.get_width() != 192 or img.get_height() != 192:
		img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://icon_192.png")
	print("icon saved: ", FileAccess.file_exists("res://icon_192.png"))
	quit()
