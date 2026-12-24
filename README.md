# Mar de Fondo

Sandbox de surf 3D de Gherkin Games. Caminas por la playa, remas, coges una ola y encadenas las siguientes a tu ritmo. Sin puntuación, cronómetro ni objetivos obligatorios.

Abre `project.godot` con **Godot 4.8 estándar** (GDScript, Compatibility) y pulsa **F5**. El lanzador abre el mar analítico, el modo por defecto.

## Controles

- **Caminar y remar:** arrastra un dedo o el botón izquierdo del ratón en la dirección deseada. También puedes usar teclado (WASD o flechas) o mando.
- **Surf:** mantén un rumbo diagonal para tomar la ola y cambia de dirección para recorrer su cara. La tabla aprovecha la pendiente y conserva el impulso.
- **Saltar:** sube una cara de ola con velocidad; al alcanzar una cresta adecuada, la tabla despega sola. También puedes deslizar hacia arriba y soltar para provocar un salto manual.
- **Cámara:** sigue al surfista en cualquier rumbo, incluso de vuelta hacia la orilla. Un segundo dedo o el botón derecho permiten mirar alrededor sin cambiar el rumbo del gesto que ya estás manteniendo. Un gesto nuevo desde tierra o al remar toma como referencia lo que ves.
- **Pausa:** el icono superior derecho o `Esc` permite ajustar tabla, cámara, sonido y resolución, o volver a la playa.

El perfil del oleaje reduce el valle por delante de las crestas y suaviza las transiciones entre olas. Los labios se forman progresivamente, dejando un hueco navegable entre la cara y el agua que cae. La espuma distingue el labio que rompe de los hombros navegables; la estela aumenta con la velocidad. La manga de viento de la playa sirve de referencia visual. No hay un HUD nuevo ni controles obligatorios.

## Simulación y perfiles

El mar analítico utiliza el mismo campo de olas para el soporte de la tabla y la superficie que se dibuja. La física sigue un reloj fijo; la presentación compacta interpola entre pasos para suavizar los movimientos sin alterar los contactos ni la velocidad de simulación. El perfil nativo utiliza 60 Hz de física y Web/móvil o `--compact` utilizan 30 Hz.

```sh
godot --headless --import
godot --path .
# Perfil compacto: simulación y resolución adaptativa de Web/móvil
godot --path . -- --compact
# Mar heredado V2 (referencia de regresión)
godot --path . -- --legacy-sea
```

La resolución automática del perfil compacto limita únicamente el raster 3D y ajusta la calidad según el tiempo de fotograma; la interfaz conserva su resolución. También hay modos de resolución completa y reducida. Puedes elegir shortboard, longboard, fish o gun; las preferencias locales se recuerdan, no los récords ni puntuaciones.

El mar V2 conserva su simulación histórica y sus opciones; `--free-surf` selecciona su variante de surf libre cuando ejecutas el modo heredado. Para comparar la ruta de Web usa `?sea=legacy`.

## Comprobaciones y exportación

```sh
godot --headless --import
bash tests/run_suites.sh godot
```

Consulta [pruebas y exportación](docs/qa.md) para repetir las pruebas, exportar la versión web de Compatibility sin hilos y hacer las comprobaciones en escritorio, navegador y móvil. [Contrato de integración](docs/integration-contract.md).

El proyecto no requiere conexión para jugar. La calidad visual y los FPS en un dispositivo real requieren una prueba gráfica; una validación headless comprueba lógica e integración, no certifica el acabado visual ni el rendimiento de GPU.
