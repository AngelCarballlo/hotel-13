# Mar de Fondo

Simulador de surf 3D de Gherkin Games. Sandbox de surf en Godot 4.8: sin puntuación, cronómetro ni objetivos obligatorios. Empieza caminando en la arena, entra en el agua y rema para coger las olas a tu ritmo.

Arrastra hacia el mar con un dedo o el ratón (o usa WASD, flechas o el mando) para caminar y remar. La tabla coge las olas sola en cuanto hay profundidad y velocidad.

Sobre la tabla los controles son **relativos a la tabla**, no a la cámara:

- **Gira** llevando el dedo a izquierda o derecha. Suelta para seguir en línea.
- **Acelera** hacia arriba; **frena** hacia abajo. La tabla mantiene velocidad de crucero sola.
- **Saltos sin botón:** sube la cara de una ola con velocidad y al llegar a la cresta sales volando.
- **En el aire** gira a izquierda o derecha. Al soltar, la tabla vuelve a la línea de avance para caer limpia.

Solo te tira un labio que te caiga encima o un aterrizaje brutal. Hay olas con cresta en todo el mar: picos repartidos a lo largo de la costa y series hasta unos 400 m mar adentro. El tubo con labio que cae sigue estando en el arrecife.

La simulación estricta anterior (caídas por canto y clavada, olas solo en el arrecife) sigue disponible con `godot --path . -- --free-surf`.

Pulsa pausa arriba a la derecha para ajustar el sonido o volver a la playa.

Abre `project.godot` con Godot 4.8 y ejecuta la escena principal. El perfil Web usa Compatibility sin hilos. Consulta [las pruebas](docs/qa.md) y [el contrato de integración](docs/integration-contract.md).

## Agua y control

La versión web y los móviles empiezan con una serie de olas ya formada. Arrastra hacia el mar y empieza a girar en diagonal antes de que te alcance la cresta. Si mantienes el giro al caer, recuperas el control al volver a subir a la tabla.

El modelo resuelve el flujo hacia la costa por secciones y calcula por separado la lámina que cae sobre el tubo. El casco desplaza agua en cuatro puntos. El torso recibe el empuje del labio y la tabla devuelve un impulso al agua al aterrizar. La arena modifica la tracción en función de la profundidad del agua. Es una aproximación en tiempo real, sin simulación granular ni dinámica tridimensional completa del fluido.

Para ensayar el perfil web en el editor, ejecuta `godot --path . -- --compact`. Usa 7 secciones a 90 Hz, con actualizaciones del mundo a 30 Hz y subpasos del surfista a 60 Hz. El perfil de escritorio nativo usa 17 secciones a 120 Hz. Si cambia el fondo o la entrada de oleaje, regenera el estado inicial con `godot --headless -s water/v2/authoring/bake_swell.gd` y verifica `godot --headless -s tests/surf_compact.gd`.

## Tabla y resolución

En Ajustes eliges tabla (shortboard, longboard, fish o gun) y se recuerda entre sesiones. La sesión no guarda récords ni puntuaciones. La resolución 3D tiene tres modos: completa, reducida (0,72) y automática. La automática parte de 0,85 y ajusta entre 0,6 y 1,0 según el tiempo de fotograma medido; tras un periodo estable prueba subir un escalón y, si falla, espera el doble antes de reintentarlo. **Está probada con tiempos simulados, no medida en dispositivos reales**: contrástala en iPhone y Android antes de hacerla el valor por defecto.
