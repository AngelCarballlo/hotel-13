# Mar suave y Serie viva · prueba de fase 2

Hay dos perfiles del **mismo campo físico**. Cambian la altura, la pendiente, el labio, la velocidad de propagación y la corriente que usa la tabla; no se sustituye la geometría por un cambio de color.

| Perfil (ID) | Campo (`severidad`, `semilla`) | Cresta respecto al nivel medio | Desnivel cresta–cara | Avance de la cresta |
| --- | --- | ---: | ---: | ---: |
| Mar suave (`calm`) | `0.22, 0` | 2,70 m | 3,58 m | 2,12 m/s |
| Serie viva (`live`) | `0.55, 0` | 4,00 m | 5,32 m | 2,38 m/s |

Son mediciones de una sección de la simulación en `x=0`: altura en `t=0`, desnivel hasta 6,5 m hacia tierra, y avance entre `t=0` y `t=1`. No son alturas constantes en todo el arrecife. El suave deja practicar subir a la tabla, girar hacia el hombro abierto y volver a tierra; no exige entrar en su tubo más bajo. Serie viva es el perfil de fábrica: conserva la fase, la semilla y el recorrido original.

## Contrato de pausa

- El escenario empieza en `live`. La interfaz puede usar `sea_conditions` y `can_change_sea_conditions()` para saber qué mostrar, y `set_sea_conditions(&"calm" | &"live")` para aplicar. El prototipo no añade botones ni guarda la selección entre escenas; la acción actual «Volver a la playa» reinicia la escena con Serie viva.
- Cambia sólo con la simulación en pausa **y** caminando sobre arena seca (`z >= 2 m`, donde el oleaje ya no tiene altura). Si se pide flotando, en vuelo o sobre la tabla, devuelve `false` sin aplicar ni encolar nada. Mensaje de pausa sugerido: «Vuelve a pisar arena seca para cambiar el oleaje».
- Al aceptar no se adelanta el reloj ni se modifica el estado, posición, velocidad o cámara del surfista. El agua toma dos muestras nuevas de la misma física para la interpolación del paso actual, reconstruye la cubierta de la ola y descarta estelas e impactos del perfil anterior. El jugador reanuda el mismo punto de la misma escena. No se mezcla un labio con otro alrededor de la cabeza de un surfista.

## Repetir

```sh
godot --headless --import
godot --headless -s res://tests/sea_conditions.gd
godot --headless -s res://tests/sea_calm_route.gd
godot --headless -s res://tests/surf_beach_route.gd
godot --headless -s res://tests/camera_shell_route.gd
```

La primera prueba contrasta altura, posición de cresta, salida abierta y las texturas físicas en dos instantes. Comprueba que cambiar a suave y volver a viva recupera exactamente la misma agua al mismo tiempo, y que un cambio en el mar se rechaza sin tocar la tabla. La segunda utiliza un solo contacto y arrastres predefinidos desde el comienzo real de la escena, sin colocar al surfista en el agua. Las dos últimas mantienen el recorrido previo como control.
