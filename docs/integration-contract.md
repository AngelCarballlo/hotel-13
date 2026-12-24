# Mar de Fondo · contrato de integración

Godot 4.8 Compatibility, horizontal; sin conexión ni servicios externos durante el juego. +Y arriba, +Z hacia tierra y X paralelo a la costa. La altura del fondo viene de `water/v2/coast_bed.gd`. El tubo abierto es una superficie de la ola, no un sólido que bloquea toda la entrada.

## Ruta por defecto

`prototype/launch.gd` carga `prototype/surf_sandbox.tscn`. `prototype/surf_sandbox.gd` coordina el reloj `sim_time`, el ciclo de vida, la pausa y el reinicio.

- **Campo de olas:** `water/v3/wave_field.gd` ofrece altura, normal, velocidad, línea de surf y contacto con el labio. `water/v3/wave_math.gdshaderinc` refleja la misma geometría; la depresión delantera y el envolvente de cada paquete se calculan en ambas rutas. El contacto con el labio debe limitarse a su longitud ya formada, igual que la geometría dibujada. No se debe cambiar la representación visual independientemente de este modelo.
- **Física e input:** `prototype/analytic_surf_controller.gd`, con lógica compartida en `rider/surf_controller.gd` y `rider/gesture.gd`. Avanza una vez por paso de física usando ese reloj. El despegue natural detecta una subida seguida por el aplanamiento de la cresta; el contacto, el salto manual y la recuperación siguen siendo responsabilidad del controlador.
- **Mar visible:** `water/analytic/sea_view.gd` y shaders. `advance` recibe reloj, posición y velocidad del surfista y registra la estela únicamente en pasos físicos; `set_visual_frame` ajusta solo el reloj y foco visibles. Las cajas de visibilidad siguen la zona de juego.
- **Cámara/animación:** `prototype/reef_chase.gd` y `presentation/surfer_visual.gd`. El seguimiento se basa en rumbo y posición, no en un lado fijo de la costa. La cámara aporta el rumbo a un gesto nuevo; no altera la dirección congelada del gesto activo ni escribe en la posición o velocidad física.
- **Costa/audio:** `coast/coast.gd`, `coast/surf_audio.gd`. Se conservan el muestreo del fondo y el audio existente. El inicio de audio requiere gesto y la pausa lo detiene.
- **Interfaz:** `ui/pause_menu.gd` y `project.godot`. El perfil compacto usa física a 30 Hz e interpolación de presentación; la ruta nativa a 60 Hz. La resolución de 3D y el cap de FPS no cambian la frecuencia física. La interpolación visual no avanza el reloj, las colisiones ni el input.

La ruta heredada `res://main.tscn` permanece disponible mediante `--legacy-sea` / `?sea=legacy`; conserva su propio modelo V2 y sus tests. No confundir resultados de esa ruta con el sandbox por defecto.

## Reinicio y práctica

El selector de `ui/wave_picker.gd` aparece solo en la escena analítica. La pausa emite la petición y `prototype/lineup.gd` busca una fase con suficiente espacio en el campo real. `start_wave` de la escena actualiza reloj, pose, cámara, interpolación y marcas de agua en el mismo paso. El indicador opcional de `ui/ride_readout.gd` se alimenta del estado físico y de la cobertura real de la tabla.

## Puertas de aceptación

Importación y suites en Godot 4.8 exacto; recorrido de playa a agua, captura de ola, giro a ambos lados (incluida la playa), salto/aterrizaje y recuperación, pausa y reset, cancelación/foco y segundo dedo. Exportación web con canvas efectivo para evaluar el acabado visual, y medición en dispositivo real para certificar FPS. Véase [QA](qa.md). No publicar en el sitio vivo para comprobar cambios sin validar.
