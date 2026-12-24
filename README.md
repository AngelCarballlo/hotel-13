# Mar de Fondo

Juego de surf 3D de Gherkin Games. Abre `project.godot` con **Godot 4.8 estándar** (GDScript, Compatibility), espera a que termine la importación y pulsa **F5**. El juego funciona sin conexión.

## Tu primera ola

En la playa pulsa **Coger una ola → Tubo → Derecha** o abre el selector con **T**. Deja que la tabla se coloque durante el primer segundo. La ayuda termina en cuanto tomas el control. Prueba a frenar un instante para dejar que el labio avance sobre ti. Suelta el freno para salir por el extremo abierto.

El selector también ofrece la izquierda, una **Serie gigante** en ambos sentidos y **Practicar el salto**. Para comparar dos tablas en la misma ola, cambia la tabla en los ajustes y pulsa **Repetir**. Se recupera el instante exacto del oleaje.

Si prefieres empezar desde la arena, ve hacia el agua y rema en diagonal en cuanto empieces a nadar. Mantén la diagonal para recorrer la pared. Cambia de lado para hacer un recorte y vuelve a enderezar la tabla para aprovechar la salida del giro. Una cresta con suficiente velocidad de subida permite despegar sin pulsar salto.

## Controles

| Acción | Teclado | Ratón o pantalla táctil | Mando |
| --- | --- | --- | --- |
| Andar, remar y dirigir | WASD o flechas | Arrastra con el botón izquierdo o un dedo | Stick izquierdo |
| Frenar y agacharse | Mayús | Mantén pulsado sin mover | Gatillo izquierdo, progresivo |
| Saltar | Carga y suelta Espacio | Desliza hacia arriba y suelta | Carga y suelta A |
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
