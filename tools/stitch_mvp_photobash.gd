extends SceneTree

const MEDIA = preload("res://tools/media_paths.gd")
const WIDTH := 19434
const HEIGHT := 1440
const STEP := 2048
const OVERLAP := 512

func _initialize() -> void:
	stitch.call_deferred()

func stitch() -> void:
	var folder := MEDIA.path("docs/locations/mvp_village/Проверки/photobash_capture_2026-12-17")
	var master := Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	var previous: Image
	for index in 10:
		var frame := Image.load_from_file(folder.path_join("Кадры/кадр_%02d.png" % (index + 1)))
		frame.convert(Image.FORMAT_RGBA8)
		if frame.get_width() != 2560 or frame.get_height() != HEIGHT:
			push_error("Unexpected frame dimensions")
			quit(1)
			return
		if previous != null:
			var total := 0.0
			var samples := 0
			for y in range(0, HEIGHT, 32):
				for x in range(0, OVERLAP, 32):
					var a := previous.get_pixel(STEP+x,y)
					var b := frame.get_pixel(x,y)
					total += (Vector3(a.r,a.g,a.b)-Vector3(b.r,b.g,b.b)).length()
					samples += 1
			print("SEAM ",index," mean RGB difference ",total/samples)
		var length: int = mini(2560, WIDTH - index * STEP)
		master.blit_rect(frame,Rect2i(0,0,length,HEIGHT),Vector2i(index*STEP,0))
		previous = frame
	var path := folder.path_join("MVP_Деревня_мастер.png")
	var error := master.save_png(path)
	var preview := master.duplicate()
	preview.resize(3840,285,Image.INTERPOLATE_LANCZOS)
	preview.save_png(folder.path_join("MVP_Деревня_обзор.png"))
	print("MASTER ",path," size=",WIDTH,"x",HEIGHT," error=",error)
	quit(0 if error==OK else 1)
