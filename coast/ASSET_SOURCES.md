# Cielo y texturas de fotografía real

## Cielo del juego

- **[Umhlanga Sunrise](https://polyhaven.com/a/umhlanga_sunrise)**, fotografía panorámica HDRI de **Greg Zaal**, distribuida por Poly Haven bajo **[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)**. Se utilizó el archivo [Radiance HDR de 2K que publica Poly Haven](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/umhlanga_sunrise_2k.hdr), no la miniatura ni un render de muestra. SHA-256: `d0e7e238728c659ba2f1deccf55e9547e7a73b5c36a86d05bddaa9d21fc7aa75`.
- El script rota el cielo para alinear su sector cálido con el sol del juego, excluye el sol bajo brillante de la fotografía y cualquier mar, construcción o suelo, comprime altas luces en espacio lineal y conserva el horizonte, las islas y el disco solar originales. No modifica la luz direccional, las olas ni la batimetría. Se distribuye una sola textura equirectangular JPEG de 2048 × 1024 en `coast/assets/horizon.jpg`. Es un derivado de un HDRI; **el juego no descarga ni carga el archivo HDR original**. El mapa comparte la proyección y la ruta para reflejos con la costa. No se llama a ninguna API mientras se juega.
- En la referencia de 4 bytes por píxel con mipmaps (`RGBA8`), la textura 2K ocupa hasta unos **10,67 MiB**, frente a **16,67 MiB** para el cielo anterior de 2560 × 1280. Es una estimación de la textura únicamente; no una medición de memoria total ni de FPS. WebGL 2 usa la misma textura y shaders compatibles.

## Regeneración del candidato de cielo

Guardar el archivo HDR de 2K original; precisa FFmpeg, Python 3, NumPy, SciPy y Pillow. La imagen pintada base vive en el primer candidato de surf:

```sh
git show 586bdc97944efa6bc7bfedafb2d695e2eb1c1768:coast/assets/horizon.jpg > /tmp/playa-pintada.jpg
python3 coast/tools/bake_photo_environment.py \
  --hdr /tmp/umhlanga_sunrise_2k.hdr \
  --painted-sky /tmp/playa-pintada.jpg \
  --sky-output coast/assets/horizon.jpg
```

[Licencia de Poly Haven](https://polyhaven.com/license). El cielo fotografiado no representa la ubicación de la playa del juego.

## Grano fotográfico de arena (capa opcional probada)

- **[Damp Sand](https://polyhaven.com/a/damp_sand)**, de **eye-candy.xyz**, distribuido por Poly Haven bajo **[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)**. Se utilizó exclusivamente su [mapa difuso JPG de 1K](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/damp_sand/damp_sand_diff_1k.jpg). SHA-256: `3b26e6033205d4c774bb8c48bda8081b5a369e01ac701a0dcaa7ddc1f484f1de`.
- El difuso se reduce a **grano de luminancia**: ocupa el canal rojo de la textura de arena existente de 256 × 256, con los dos canales procedurales conservados. La costa mantiene el color, la diferencia seco/mojado y la altura del terreno. No se distribuye el JPG de origen. Sin texturas, lecturas de GPU ni memoria adicionales.

Para reconstruir también el grano: `git show 586bdc97944efa6bc7bfedafb2d695e2eb1c1768:coast/assets/grain.png > /tmp/arena-procedural.png`. Añadir a la misma orden `--sand-source /tmp/damp_sand_diff_1k.jpg --sand-base /tmp/arena-procedural.png --sand-output coast/assets/grain.png`.
