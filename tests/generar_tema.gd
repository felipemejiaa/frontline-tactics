extends SceneTree
## Regenera ui/tema.tres a partir de scripts/estilo.gd.
## Ejecutar: godot --headless --path . --script res://tests/generar_tema.gd

func _init() -> void:
	var t := Estilo.tema()
	var err := ResourceSaver.save(t, "res://ui/tema.tres")
	print("Tema guardado: ", error_string(err))
	quit()
