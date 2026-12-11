# Hotel 13 · Diseño visual

Píxel dibujado sobre una cuadrícula de 195 × 422. Los elementos con información ocupan un lugar físico: visitante en la cabina, reserva encima de la mesa y dos sellos de decisión. No se dan pistas con marcos flotantes ni texto que resuelva la anomalía por el jugador.

| Uso | Color |
|---|---|
| Fondo violeta tinta | #221C21 |
| Papel de reserva | #D8BF8C |
| Latón del ascensor | #BA8B64 |
| Abrir | #42635B |
| Denegar | #80434A |

- Tipografía monoespaciada rasterizada sobre la misma cuadrícula que los sprites. Los PNG se amplían con vecino más cercano. El color de los sellos nunca sustituye su texto.
- Cámara quieta. La animación consiste en abrir y cerrar las hojas del ascensor con pausas, sin cambios bruscos de luminosidad. Los documentos y controles no se mueven.
- Las referencias sirvieron para estudiar cómo organizar una pantalla, no como fuente de imágenes. Todos los sprites de este repositorio se dibujan en el generador. No se distribuyen fuentes de terceros.

## Exportar

Con Python 3, Pillow y DejaVu Sans Mono instalados (el script apunta a la ruta de fuentes habitual de Linux):

    python3 design/source/render.py

Exporta un PNG RGB de 1024 × 1024 para el icono, cuatro PNG RGB de 1170 × 2532 para la galería y un GIF de 390 × 844. Son propuestas visuales, no material aprobado por Apple.
