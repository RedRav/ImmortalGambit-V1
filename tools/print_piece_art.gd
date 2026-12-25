# tools/print_piece_art.gd
# Временный пробник M6B: ASCII-печать карт фигур (включая автоконтуры) для
# визуальной проверки силуэтов. Запуск: godot --headless --path . --script
# res://tools/print_piece_art.gd. Удалить после приёмки M6B (или оставить
# как отладочную утилиту).
extends SceneTree


func _initialize() -> void:
	var types := [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]
	for type in types:
		for white in [true, false]:
			var map := PieceArt.pixel_map(type)
			var image := PieceArt.build_image(type, white)
			print("=== %s (%s) image=%dx%d map_rows=%d" % [str(type), "white" if white else "black", image.get_width(), image.get_height(), map.size()])
			# Печать 40×40 изображения с шагом 2 (по пикселю карты).
			for y in PieceArt.ART_SIZE:
				var line := ""
				for x in PieceArt.ART_SIZE:
					var color := image.get_pixel(x * 2, y * 2)
					if color.a < 0.5:
						line += "."
					elif color == PieceArt.WHITE_PALETTE["D"] or color == PieceArt.BLACK_PALETTE["D"]:
						line += "#"
					elif color == PieceArt.WHITE_PALETTE["S"] or color == PieceArt.BLACK_PALETTE["S"]:
						line += "+"
					elif color == PieceArt.WHITE_PALETTE["A"] or color == PieceArt.BLACK_PALETTE["A"]:
						line += "*"
					else:
						line += "O"
				print(line)
		print("")
	quit(0)