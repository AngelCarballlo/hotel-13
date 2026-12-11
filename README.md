# Hotel 13

*No todos tienen reserva.*

<img src="design/screens/icon.png" width="144" alt="Icono: puertas de ascensor con el indicador del piso 13">

Trabajas de noche en un hotel. Compara a quien aparece en el ascensor con el libro de reservas. Si los detalles cuadran, abres. Si no, deniegas la entrada. A veces el espejo cuenta una historia distinta.

## Cómo se juega

1. Lee el número de habitación y cuántos huéspedes figuran en la reserva.
2. Observa a la persona y toca el espejo para acercarte. Algunas pistas se oyen; las necesarias tienen alternativa visual.
3. Abre o deniega. Al acabar el turno, el parte de recepción explica lo que se te escapó.

Partidas de unos dos minutos, un dedo y reinicio rápido. **Gratis, sin cuenta y jugable sin conexión.** Los anuncios previstos solo podrán aparecer entre turnos; no interrumpirán una decisión ni impedirán jugar en modo avión.

## Interfaz

Estas imágenes y el GIF son **bocetos de diseño**, no capturas de una versión de iOS. Tras probar el juego en dispositivo se sustituirán por capturas reales para la futura ficha de la App Store.

<img src="design/screens/ascensor.gif" width="234" alt="Boceto animado: se abren las puertas del ascensor y aparece una huésped">

<table>
  <tr><th>Entrada</th><th>Reserva</th><th>Inspección</th><th>Fin del turno</th></tr>
  <tr>
    <td><img src="design/screens/01-entrada.png" width="190" alt="Fachada del hotel de noche y botón para empezar turno"></td>
    <td><img src="design/screens/02-reserva.png" width="190" alt="Huésped frente al ascensor, ficha de reserva y opciones Denegar y Abrir"></td>
    <td><img src="design/screens/03-inspeccion.png" width="190" alt="Detalle del espejo junto a la reserva de la huésped"></td>
    <td><img src="design/screens/04-resultados.png" width="190" alt="Parte de recepción con siete de ocho decisiones correctas y opción de repetir"></td>
  </tr>
</table>

## Stack previsto

| Componente | Tecnología |
|---|---|
| Juego 2D y sprites | Godot 4 + GDScript; escalado entero de píxel |
| Ajustes y marcas | JSON local, sin base de datos ni servidor propio |
| Publicidad opcional | Adaptador de iOS por integrar, separado de las reglas del juego |
| Pruebas y publicación | Godot, Xcode en macOS, TestFlight y App Store Connect |

**Estado:** identidad y flujo de partida definidos; implementación de iOS pendiente. Este repositorio es independiente de los otros juegos. La [guía visual y la fuente de las imágenes](design/README.md) están incluidas.
