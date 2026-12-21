# Recursos de terceros: óptica marina

**GodotLearning, `water_normal_a.png`** (256 × 256) y **`water_normal_b.png`** (512 × 512), del paquete [Stylized Water para Godot 4.8](https://godotlearning.com/shaders/stylized-water), actualización pública del **11 de diciembre de 2026** (sin número de versión indicado). Dedicación [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/); véase el [LICENSE.txt original](source/godotlearning-cc0/LICENSE.txt) que acompaña al mapa. Gracias a GodotLearning por publicar el material.

- Paquete gratuito original: [stylized-water.zip](https://godotlearning.com/library/stylized-water/stylized-water.zip), SHA-256 `8323a9df8d276c4e8fe821e69957d50027ec47db6399e2289b48d676911fc35b`.
- Mapa A sin cambios, archivado en [source/godotlearning-cc0/water_normal_a.png](source/godotlearning-cc0/water_normal_a.png): SHA-256 `c2d59447f1c8b17442d0a860e07e00fba7f20d196ceb8deca4b59659e185aa08`.
- Mapa B sin cambios, archivado en [source/godotlearning-cc0/water_normal_b.png](source/godotlearning-cc0/water_normal_b.png): SHA-256 `295852aa68519bb94b0e2f4c58ff9344a836d2f92c5b1a89c08a3285fd48bef2`.
- El juego utiliza sólo R/G: A remuestreado con borde periódico (76 %) más B para el rizo fino (24 %), empacados en `capillary_lace.png` junto a los canales originales del proyecto B/A (red y densidad de espuma). Se mantiene una sola textura para agua y espuma. Los originales y su licencia quedan como referencia y no se importan en Godot.
- No se importaron el shader, el material ni la escena del paquete. No se usa ningún elemento del paquete de Binbun. El agua visual mantiene el campo de olas, tubo y materiales propios; el reflejo reutiliza el cielo ya incluido en este escenario.
