class_name CajaTextura
extends StyleBox
## Caja de 9 partes que se dibuja escalada: las imágenes son al doble de resolución
## para que se vean nítidas aunque la pantalla sea grande.

@export var textura: Texture2D
@export var margen_origen := 24.0    # píxeles del borde en la imagen
@export var margen_destino := 6.0    # tamaño del borde en pantalla
@export var tinte := Color.WHITE


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var m := minf(margen_destino, minf(rect.size.x, rect.size.y) / 2.0)
	var o := margen_origen
	var tam := textura.get_size()
	var xs := [rect.position.x, rect.position.x + m, rect.end.x - m, rect.end.x]
	var ys := [rect.position.y, rect.position.y + m, rect.end.y - m, rect.end.y]
	var sx := [0.0, o, tam.x - o, tam.x]
	var sy := [0.0, o, tam.y - o, tam.y]
	for j in 3:
		for i in 3:
			var dest := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			var src := Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j])
			RenderingServer.canvas_item_add_texture_rect_region(
				to_canvas_item, dest, textura.get_rid(), src, tinte, false, true)
