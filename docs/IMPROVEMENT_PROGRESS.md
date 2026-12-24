# Mejoras · `improvement/surf-next-level`

> Registro histórico de la rama anterior. Para esta versión consulta [las mejoras de surf y su verificación](mejoras-surf.md).

## Hecho (escena por defecto, `prototype/surf_sandbox.tscn`)
- Agua: rizado fino cercano, camino de sol, espuma blanca en la cresta, vetas en la pared, horizonte fundido con el cielo. Sin tocar la geometría ni la física.
- Playa: arena mojada brillante, grano y ondas de cerca, tono menos lavado. Quitada la palmera tumbada que cruzaba la pantalla.
- Cámara: más cerca en playa y ola, lente que se abre con la velocidad, más margen sobre la cresta.
- Tubo: viñeta fría que entra y sale con suavidad (`presentation/tube_mood.gdshader`).

## Pruebas
- `tests/run_suites.sh` con Godot 4.8-stable en Linux: 84 correctas, 0 avisos, 0 fallos, antes y después de los cambios.
- Capturas con renderizador Compatibility por software (llvmpipe).

## Pendiente
- Medir FPS en móvil y navegador reales: el shader del mar tiene dos lecturas de textura más por píxel.
- La viñeta del tubo no se ha visto aún dentro de un tubo en partida.
- La cámara aún tapa en parte al surfista cuando pasa al otro lado de la cresta.
- Sin cambios en física, poses del surfista, sonido ni controles.

## Siguiente paso
Jugar la build web del PR en móvil y ajustar cámara, espuma y coste del shader con lo que se vea.
