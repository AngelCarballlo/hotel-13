# Mar de Fondo

Juego de surf 3D de Gherkin Games. Abre `project.godot` con **Godot 4.8 estándar** (GDScript, Compatibility), espera a que termine la importación y pulsa **F5**. El juego funciona sin conexión.

## Tu primera ola

**Mantén W o ↑ desde la arena.** En móvil, arrastra un dedo hacia el mar y mantenlo ahí. Deja el dedo desplazado sin levantarlo. La asistencia busca el lateral de la ola y mantiene la velocidad para enlazar con la siguiente. Empieza hacia la derecha. Si inclinas un poco el gesto a la izquierda durante la remada, eliges el otro lado.

- **Trazar la pared.** Corrige suavemente con el dedo o el stick. Gira con decisión hacia un lado para salir de la asistencia y recortar. Un gesto nuevo te da control manual.
- **Saltar.** Sube una pared con velocidad. La tabla despega sola al coronar la ola si tienes espacio. También puedes salir volando al abrirse el tubo. Para quedarte en la pared, frena antes de llegar al borde.
- **Girar en el aire.** Mantén izquierda o derecha al despegar. Si completas el 360° y aterrizas recto, ganas impulso. Si entras de lado, la tabla derrapa.
- **Cruzar la rotura.** Si atraviesas el labio de frente, puedes salir despedido. La espuma empuja la tabla hacia la orilla y el surfista se recupera solo.

El selector **Coger una ola** sigue disponible para practicar un tubo normal, una serie gigante en ambos sentidos o el salto. Entra con **T** y repite con **R**. Cambia la tabla en los ajustes para comparar la misma ola con distintas quillas.

## Controles

| Acción | Teclado | Ratón o pantalla táctil | Mando |
| --- | --- | --- | --- |
| Andar, remar y dirigir | WASD o flechas | Arrastra con el botón izquierdo o un dedo | Stick izquierdo |
| Frenar y agacharse | Mayús | Mantén pulsado sin mover | Gatillo izquierdo, progresivo |
| Salto manual | Carga y suelta Espacio | Desliza hacia arriba y suelta | Carga y suelta A |
| Mirar alrededor | | Arrastra con el botón derecho o un segundo dedo | Stick derecho |
| Pausa | Esc | Icono superior derecho | Start |
| Elegir ola | T | Coger una ola | Pausa → Coger una ola |
| Repetir | R | Pausa → Repetir | Pausa → Repetir |
| Ver u ocultar los datos | H | Ajustes → Datos | Ajustes → Datos |

El rumbo del gesto se mantiene al girar la cámara. Al aterrizar intenta alinear el eje de la tabla con la dirección de vuelo. Si aterrizas de lado, perderás velocidad.

**Datos** muestra la velocidad horizontal y, durante la maniobra, los segundos de tubo o de vuelo. Empieza desactivado. La sesión es libre y no guarda puntos ni récords.

## Ajustes

- **Shortboard** para giros rápidos, **longboard** para entrar antes en planeo, **fish** para conservar velocidad y **gun** para ganar agarre en giros amplios.
- Elige luz de **Atlántico**, **Tarde dorada** u **Hora azul**. El cielo, la costa, la espuma y los reflejos cambian juntos.
- Ajusta la distancia de la cámara desde la pausa. El menú guarda las preferencias locales de tabla, cámara, sonido, datos, luz, resolución y límite de FPS.
- Web y móvil usan física a 30 Hz, interpolación y resolución 3D adaptativa por defecto. El perfil de escritorio simula a 60 Hz. La resolución 3D conserva la nitidez de la interfaz.

## Desarrollo y comprobaciones

Ejecuta estos comandos desde la carpeta que contiene `project.godot` con Godot 4.8 disponible como `godot`.

```sh
godot --headless --import
godot --path .
godot --path . -- --compact
godot --path . -- --legacy-sea
```

La ruta principal es `prototype/surf_sandbox.tscn`. El mar heredado V2 se puede abrir mediante `--legacy-sea`, con `?sea=legacy` en la Web o con F6 sobre `main.tscn`. Añade `--free-surf` al modo heredado para su variante de surf libre.

```sh
# Pruebas de la escena de surf principal
bash tests/run_suites.sh godot analytic_
# Todas las pruebas, incluidas las del mar heredado
bash tests/run_suites.sh godot
```

Consulta las [mejoras y medidas](docs/mejoras-surf.md), las [instrucciones de prueba y exportación](docs/qa.md) y el [contrato de integración](docs/integration-contract.md).
