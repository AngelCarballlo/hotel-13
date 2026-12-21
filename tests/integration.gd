extends SceneTree

var issues: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	if not value:
		issues.append(label)
		push_error(label)

func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	if scene == null:
		quit(1)
		return
	var world = scene.instantiate()
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var rider = world.rider
	check(rider.state == &"walk", "Arranque en la playa")
	check(world.chase.current, "Cámara del juego activa")
	check(rider.global_position.z > 0.0, "Nivel jugable en tierra")
	var start_position: Vector3 = rider.global_position
	var down := Vector2(640.0, 360.0)
	check(rider.begin_pointer(1, down, Vector2(1280.0, 720.0)), "Primer dedo propietario")
	check(not rider.begin_pointer(2, down, Vector2(1280.0, 720.0)), "Segundo dedo no cambia el control")
	rider.drag_pointer(1, down - Vector2(0.0, 140.0))
	for step in range(90):
		world._physics_process(1.0 / 60.0)
	check(rider.global_position.distance_to(start_position) > 2.0, "El arrastre desplaza al surfista en la escena integrada")
	world.pause_menu.set_paused(true)
	check(paused, "Pausa congela la escena")
	rider.end_pointer(1, down - Vector2(0.0, 140.0))
	world.pause_menu.set_paused(false)
	check(not paused, "Continuar reactiva la escena")
	check(rider.charge < 0.01, "El gesto cancelado no se transforma en carga")
	if not issues.is_empty():
		quit(1)
		return
	print("Integración: escena, cámara, un dedo, avance y pausa aprobados")
	quit(0)
