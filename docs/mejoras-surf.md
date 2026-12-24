# Surf libre con asistencia

Base verificada en `AngelCarballlo/hotel-13`, rama `main`, revisión `e0bc5e2aae88bbd2282981bebf02b250ceb7d4ef`. Esta entrega modifica la escena analítica que arranca con F5. Conserva el modo V2.

## Qué cambia en el agua

La asistencia de entrada toma la dirección de la remada y calcula un rumbo sobre la pared móvil. Para enlazar olas, reconduce la tabla hacia la zona de rompiente si mantienes el gesto hacia delante. La fuerza de avance tiene un límite y cede ante el freno. Para salir del recorrido asistido puedes iniciar otro gesto o dirigir con decisión hacia un lado.

El salto considera tanto el ascenso de la tabla como el cambio de pendiente. Bajo el techo se protege la trayectoria de tubo. La velocidad horizontal se conserva durante el giro aéreo. Una vuelta completa con aterrizaje limpio da hasta un 15 % de impulso, con un límite de 21 m/s. La asistencia, el impulso de salida y la recuperación son ayudas de estilo arcade.

Cada tramo del frente amplifica o pierde altura en función de su posición sobre el banco. La caída del labio empieza en momentos distintos a lo largo de la cresta. El mismo cálculo se usa para la física y para el dibujo. Dos filas de espuma siguen el impacto y la corriente hacia tierra. La malla de salpicaduras pasa de 192 a 416 instancias. Esto puede aumentar el coste gráfico en móviles.

## Pruebas de esta entrega

Se utilizó Godot 4.8 WASM sin pantalla con los recursos importados del proyecto y un lanzador temporal de pruebas. Los scripts de prueba pueden ejecutarse también con Godot 4.8 desde la raíz.

```sh
godot --headless --import
godot --headless --path . --script res://tests/analytic_beach_flow.gd
godot --headless --path . --script res://tests/analytic_wipeout.gd
godot --headless --path . --script res://tests/analytic_handling.gd
bash tests/run_suites.sh godot analytic_
```

- **Entrada desde la playa.** Un solo arrastre hacia delante, sin selector, en ocho fases de oleaje a 30 y 60 Hz. En las 16 pruebas la tabla empezó a surfear entre 4,3 y 5,2 segundos después de empezar a moverse. En 26 segundos hubo entre uno y tres saltos por prueba. Con salida inmediata se enlazaron dos zonas de tubo, con 8,4 segundos acumulados bajo el labio en cada frecuencia. En la fase menos favorable la cobertura duró solo 0,3 segundos.
- **Control en vuelo.** Se probaron las dos direcciones de giro, la pérdida de velocidad al girar tarde y los saltos manuales y automáticos.
- **Caídas.** Se cruzó la cortina a 15 m/s en seis ángulos por cada combinación de tamaño y dirección. Hubo 14 caídas en 24 cruces y se recuperó la tabla en las 14. Es una prueba dirigida, no una probabilidad de caída en partida.
- **Cámara.** En la ruta diagonal a 30 Hz el mayor tramo continuo visible bajo el labio fue de 2,77 s a la izquierda y 4,20 s a la derecha. Es menor que en la entrega anterior porque la trayectoria y la rotura han cambiado.
- **Agua.** Se contrastaron 4.096 puntos de las fórmulas físicas con sus equivalentes de vértices en Mesa. La diferencia máxima de posición quedó por debajo de 0,08 mm. La malla visible interpola entre esos puntos. También se compilaron seis shaders adaptados a OpenGL ES.

## Alcance

Se ejecutó una selección de pruebas en el perfil web y con ajustes de escritorio simulados. Al cerrar ciertas escenas, el motor web registró el error de `PagedAllocator` de `WorkerThreadPool` ya observado en la versión anterior. El controlador de audio sin pantalla no reproduce muestras. Los renders parciales de Mesa usan iluminación aproximada. Quedan por comprobar el acabado en el editor, la respuesta táctil en un teléfono, el audio y los FPS reales. Las mediciones de velocidad de la tabla se refieren al juego, no al rendimiento gráfico.

## Historial de la entrega anterior

Los cambios y tiempos de CPU que siguen corresponden a la primera entrega y no se han vuelto a medir para la versión actual.

Base de la copia local en `AngelCarballlo/hotel-13`, revisión `285e959a90a18268298b130148f57464ee2ecf29`. Las mejoras se concentran en la escena analítica que arranca con F5. El modo V2 se conserva como referencia.

### Qué probar

- **Una ola, cuatro tablas.** Entra en un tubo, cambia de tabla y repite. Cada perfil modifica el radio de giro, la resistencia, el agarre de las quillas, el planeo y las proporciones visibles. Prueba una entrada suave con el stick izquierdo y un cambio rápido de canto. El morro gira antes de que la tabla pierda el impulso lateral.
- **Bajo el labio.** El techo y los contactos se calculan sobre los mismos 15 tramos del labio que usa la malla. La cámara comprueba si el agua cruza la línea de visión, busca espacio bajo el techo y mantiene el lado elegido mientras siga despejado. El tono frío aparece progresivamente dentro del tubo.
- **Aéreos.** Las crestas redondeadas pueden lanzar la tabla. El salto manual permite regular la fuerza. Al aterrizar influyen la velocidad relativa respecto al agua y la alineación. Las salpicaduras reutilizan las partículas de la estela.
- **Costa.** La arena húmeda sigue el reloj del oleaje. La densidad de la malla marina se concentra en la rompiente al observarla desde la playa. El mar añade oleaje cruzado, sombra bajo el labio, espuma de la cresta y reflejos que cambian con la luz.
- **Práctica.** El selector reinicia la fase del oleaje y calcula la posición sobre el agua. Se limpian huellas, estela, espuma del impacto anterior y datos de maniobra. La ayuda de entrada dura como máximo un segundo. El primer gesto devuelve el control.

### Resultados anteriores

Se ejecutó el motor web Godot 4.8 estable, en modo sin pantalla. Se usaron los recursos importados de la exportación de la revisión base y los scripts, escenas y shaders de la copia local. Un lanzador temporal permitió ejecutar los casos de prueba con el motor WASM. El ZIP contiene el proyecto fuente y su lanzador normal.

La comprobación final incluyó **24 ejecuciones en perfil web y 8 con los ajustes de escritorio simulados** en el mismo motor. Todas devolvieron código 0. Se probaron ambos lados, cámara libre, mandos, gestos, giros enlazados, recuperación, pausa, cambios de tabla y cuatro tamaños de interfaz entre 320 × 568 y 390 × 844, incluidos 568 × 320 y 667 × 375. En todas las entradas de tubo normal y gigante se mantuvo el hueco los dos segundos observados a 30 y 60 Hz.

#### Visibilidad durante un recorrido desde la playa

El caso `analytic_sandbox_route` mide el tramo continuo más largo con la tabla y la cabeza en pantalla y sin agua entre la cámara y el torso. Usa toques simulados y comprueba la geometría. La medición parte de la arena, sin utilizar los accesos de práctica.

| Trayecto a 30 Hz | Original | Esta copia |
| --- | ---: | ---: |
| Tubo a la izquierda | 2,53 s | 3,77 s |
| Tubo a la derecha | 4,17 s | 5,30 s |

#### Coste de simulación

El script `tests/benchmarks/travesia.gd` mide el tiempo acumulado en `step_simulation` para 24 segundos simulados, con 720 pasos a 30 Hz. Se descartó la primera vuelta y se tomó la mediana de las cinco siguientes. Se invirtió el orden de las versiones en la segunda tanda para comprobar la variación del entorno.

| Tanda | Original | Esta copia | Reducción |
| --- | ---: | ---: | ---: |
| Original primero | 374,14 ms | 269,90 ms | 27,9 % |
| Copia primero | 264,61 ms | 224,78 ms | 15,1 % |

En otra prueba aislada, 18.000 llamadas a `sample_surface` bajaron de 515,62 a 191,04 ms de mediana. Se alternaron ambas versiones sobre los mismos puntos. El campo calcula altura, normal y velocidad en una pasada y evita derivadas innecesarias al consultar solo la altura. Estas medidas de CPU excluyen el dibujo. Los FPS dependen también del dispositivo, la resolución y la GPU.

#### Límites de la comprobación

- Se compilaron y enlazaron seis shaders adaptados a OpenGL ES 3 en Mesa. En 4.096 muestras de las fórmulas del agua, la diferencia máxima de posición entre GDScript y el cálculo de vértices fue inferior a 0,07 mm. El muestreo compara las fórmulas en puntos concretos. La triangulación interpola entre vértices.
- Algunos recorridos que cambian de escena registran al cerrar el motor web un error de `PagedAllocator` en `WorkerThreadPool`. También apareció en la revisión original bajo las mismas condiciones. El controlador de audio sin pantalla avisó de que no reproduce muestras.
- `qa_pause` y `pause_board_resolution` esperan los ajustes iniciales de escritorio. Fallan en la base y en la copia si se fuerzan con los valores iniciales de Web. Se comprobaron con los ajustes de escritorio simulados.
- Queda pendiente comprobar la importación en el editor nativo, la exportación jugable completa, el audio y el rendimiento gráfico en navegador y móvil reales. La comprobación anterior cubre una selección de las pruebas, sin ejecutar la batería completa del modo heredado.

### Repetir las mediciones

Desde la raíz, con Godot 4.8 estándar instalado, ejecuta los siguientes comandos. Para comparar con la revisión de origen basta con copiar allí el mismo script de medición conservando la ruta.

```sh
godot --headless --import
godot --headless --path . --script res://tests/benchmarks/travesia.gd -- --compact
godot --headless --path . --script res://tests/analytic_sandbox_route.gd -- --compact pocket left
godot --headless --path . --script res://tests/analytic_sandbox_route.gd -- --compact pocket right
bash tests/run_suites.sh godot analytic_
```

Las pruebas nuevas son `analytic_chase`, `analytic_handling`, `analytic_lineup` y `analytic_wave_dynamics`. El script de rendimiento va aparte para que la carga de la máquina no decida el resultado de las pruebas de juego.
