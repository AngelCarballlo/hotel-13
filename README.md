# Hotel 13

<img src="art/icon.png" width="144" alt="Icono: puertas de ascensor con el indicador del piso 13">

Trabajas de noche en un hotel. Compara a quien aparece en el ascensor con la reserva y el parte. Si cuadra, abres. Si hay una discrepancia, deniegas la entrada. Un huésped que pide una habitación distinta no siempre miente: puede haber un cambio firmado. Cambia de Reserva a Espejo o Parte con un toque y decide desde la pista que estás mirando, sin volver atrás.

## Apagón · Rescate

La luz se corta y hay gente atrapada en el ascensor. **Saca a cuatro con vida.** Puedes abrir, denegar o derivar a alguien por la escalera de emergencia, que solo abre una vez. Cuando falla el espejo no basta con mirar: tienes dos llamadas de intercom y tres personas sin imagen. Si dejas entrar a dos intrusos, el vestíbulo cae y se acaba la partida. Salvarlos a todos, salir por poco y perder llevan a desenlaces distintos. Al volver a jugar durante la misma sesión, la identidad de la voz falsa cambia, y una cuarta cabina oscura repite palabra por palabra la última frase. El registro de voz te permite detectarla sin gastar una llamada. Apagón no modifica las marcas de recepción.

<img src="docs/screens/02-blackout-voice.png" width="220" alt="Durante Apagón el espejo falla; el intercom identifica a la persona y queda una llamada."> <img src="docs/screens/04-blackout-breach.png" width="220" alt="Desenlace al dejar entrar a dos intrusos.">

## Turnos clásicos · 24 casos

| Turno | Qué tienes que comprobar |
|---|---|
| **Recepción** · inicial | Habitación, reflejo y golpes en la puerta. |
| **Relevo** · intermedio | El parte puede cambiar la habitación; comprueba la firma antes de fiarte. |
| **Medianoche** · experto | El código de golpes cambia a las 00:00. Coteja la hora del huésped, no el reloj de la partida. Los cambios firmados siguen vigentes. |

Puedes elegir cualquier turno. Cada uno tiene ocho decisiones. La primera ronda tiene casos escritos a mano. Al repetir un turno cambian los huéspedes que pueden pasar: se recombinan habitaciones, traslados, golpes y anomalías. Siguen siendo cuatro entradas válidas y cuatro denegaciones, y Medianoche mantiene las horas en secuencia. El informe te deja revisar qué decidiste y qué pista contaba en cada caso. La marca es por turno: primero aciertos, después tiempo. **Práctica** quita el reloj y no modifica las marcas. La música original cambia entre el vestíbulo, el mostrador, la presión de medianoche y el cierre. Baja al oír los golpes; el número sigue visible aunque silencies música y efectos. Puedes desactivar el movimiento del ascensor por separado.

Todo el juego funciona sin cuenta, base de datos o servidor. Ajustes y marcas se guardan en JSON local. El turno en curso no se conserva entre sesiones. No hay anuncios implementados; el plan para iPhone es que sea gratuito y siga siendo jugable en modo avión.

## En pantalla

Capturas de partidas reales en Godot para escritorio, a 390 × 844. No son capturas de iPhone ni material definitivo de App Store.

<img src="docs/screens/ascensor.gif" width="234" alt="El ascensor se abre al comenzar un turno de Relevo">

<table>
  <tr><th>Turnos</th><th>Relevo</th><th>Parte de Medianoche</th><th>Resultado</th></tr>
  <tr>
    <td><img src="docs/screens/01-blackout-title.png" width="190" alt="Fachada del hotel, Apagón y turnos clásicos"></td>
    <td><img src="docs/screens/02-reserva.png" width="190" alt="El huésped pide la 09 aunque en su reserva figura la 06"></td>
    <td><img src="docs/screens/03-parte.png" width="190" alt="Parte con traslado firmado y código de golpes que entra en vigor a medianoche"></td>
    <td><img src="docs/screens/04-resultados.png" width="190" alt="Informe de turno con aciertos, tiempo y acceso a la revisión de decisiones"></td>
  </tr>
</table>

[Ver el espejo abierto en el mostrador](docs/screens/03-inspeccion.png).

## Ejecutar y probar

Abre `project.godot` con **Godot 4.8 estable** y pulsa **F5**. El juego usa GDScript, sprites originales y escalado por vecino más cercano. No hay dependencias externas para jugar. Usa ratón, pantalla táctil o Tab e Intro.

```sh
godot --headless --path . --editor --import --quit
godot --path .
```

```sh
godot --headless --path . --script tests/test_shift.gd
godot --headless --path . --script tests/test_depth.gd
godot --headless --path . --script tests/test_ui.gd
godot --headless --path . --script tests/test_advanced_ui.gd
godot --headless --path . --script tests/test_desk.gd
godot --headless --path . --script tests/test_music.gd
godot --headless --path . --script tests/test_replay.gd
godot --headless --path . --script tests/test_blackout.gd
godot --headless --path . --script tests/test_blackout_replay.gd
```

Las pruebas comprueban el coste de las decisiones en Apagón, los 24 casos clásicos, la firma, el corte 23:59 / 00:00 / 00:01, 360 listas de repetición balanceadas y reproducibles, la migración del guardado, el bucle de partida y la separación entre marcas y práctica. Para capturar los mismos estados con un Godot gráfico, usa `godot --path . --script tools/capture.gd -- /ruta/absoluta/de/capturas`. El script envía clics al viewport, permite decidir desde el parte abierto y recorre dos turnos completos. Para jugar el rescate original, detectar la voz copiada en una repetición y comprobar la derrota con clics de prueba, usa `godot --path . --script tools/verify_blackout.gd`. Para comprobar que puedes superar una repetición leyendo solo las pistas en pantalla, usa `godot --path . --script tools/verify_replay.gd`. Para medir la música y los golpes en la mezcla con el juego abierto, ejecuta `godot --path . --script tools/verify_score.gd` con un dispositivo de audio activo. Las cuatro pistas están incluidas y reproducen en bucle sin conexión. Puedes regenerarlas con `python3 tools/compose_score.py` (NumPy y FFmpeg con libvorbis; sin muestras externas). Para regenerar los sprites originales (solo edición de arte), ejecuta `python3 tools/render_art.py` con Pillow y DejaVu Sans Mono instalados.

## iPhone y App Store

**Jugable en Godot; exportación a iOS pendiente.** Para probar en iPhone: plantillas de exportación compatibles con la versión de Godot, Xcode en macOS, cuenta y firma del propietario, y un identificador de app propio. Después hay que probar en un iPhone real (modo avión, sonido, pausa y guardado), hacer las capturas del dispositivo y pasar por TestFlight. No se incluyen credenciales, certificados ni configuración publicitaria en producción.

[Exportar Godot a iOS](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html) · [Preparar un envío a la App Store](https://developer.apple.com/app-store/submitting/)
