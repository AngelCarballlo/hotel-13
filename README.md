# Hotel 13

<img src="art/icon.png" width="144" alt="Icono del juego: puertas de ascensor con el indicador 13">

Trabajas de noche en un hotel. Compara a quien aparece en el ascensor con el libro de reservas. Si los detalles cuadran, abres. Si no, deniegas la entrada. A veces el espejo cuenta una historia distinta.

## Jugar

Un turno dura hasta dos minutos y pasan ocho huéspedes. Comprueba habitación, acompañantes y golpes. Puedes examinar el espejo, oír la llamada y tomar la decisión con **Abrir** o **Denegar**. La clave sonora también se muestra en texto. Usa **Continuar** para pasar al huésped siguiente. El informe de recepción muestra tus aciertos y una pista relevante; puedes repetir el turno en un toque.

Funciona sin cuenta, base de datos o servidor. Ajuste de sonido y mejor marca se guardan en JSON local. El turno en curso no se conserva entre sesiones. El juego **no incluye anuncios todavía**. El plan para iPhone es que sea gratuito y siga siendo jugable en modo avión; cualquier anuncio quedará fuera del turno.

## En pantalla

Capturas de la partida real en Godot para escritorio, a 390 × 844. No son capturas de iPhone ni material de App Store.

<img src="docs/screens/ascensor.gif" width="234" alt="El ascensor se abre y deja ver a la huésped durante una partida">

<table>
  <tr><th>Recepción</th><th>Reserva</th><th>Inspección</th><th>Informe</th></tr>
  <tr>
    <td><img src="docs/screens/01-entrada.png" width="190" alt="Fachada del hotel y botón Empezar turno"></td>
    <td><img src="docs/screens/02-reserva.png" width="190" alt="Huésped en la cabina, reserva y opciones Denegar y Abrir"></td>
    <td><img src="docs/screens/03-inspeccion.png" width="190" alt="Reflejo ampliado junto a una descripción accesible"></td>
    <td><img src="docs/screens/04-resultados.png" width="190" alt="Informe con siete aciertos de ocho y opción de repetir turno"></td>
  </tr>
</table>

## Ejecutar

Abre `project.godot` con **Godot 4.7.2** y ejecuta el proyecto con **F5**. El juego usa GDScript, sprites originales y escalado por vecino más cercano. No hay que instalar dependencias para jugar.

```sh
godot --headless --path . --editor --import --quit
godot --path .
```

En escritorio puedes usar ratón o recorrer los controles con Tab y activarlos con Intro. Para regenerar los sprites originales (solo edición de arte), ejecuta `python3 tools/render_art.py` con Pillow y DejaVu Sans Mono instalados.

## Pruebas

```sh
godot --headless --path . --script tests/test_shift.gd
godot --headless --path . --script tests/test_ui.gd
```

El primer test comprueba los ocho casos, pulsaciones duplicadas, fin por tiempo, reinicio y guardado. El segundo recorre la escena real con sus botones, examen del espejo, pausa, puntuación final y repetición. Para capturar la escena con un Godot gráfico, usa `godot --path . --script tools/capture.gd -- /ruta/absoluta/de/capturas`. Las pruebas sin interfaz no generan capturas válidas.

## iPhone y App Store

Estado: **jugable en Godot; exportación a iOS pendiente**. Para probar en iPhone: plantillas de exportación compatibles con la versión de Godot, Xcode en macOS, cuenta y firma del propietario, y un identificador de app propio. Después hay que probar en un iPhone real (modo avión, sonido, pausa y guardado), hacer las capturas del dispositivo y pasar por TestFlight. No se incluyen credenciales, certificados ni configuración publicitaria en producción.

[Exportar Godot a iOS](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html) · [Preparar un envío a la App Store](https://developer.apple.com/app-store/submitting/)
