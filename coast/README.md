# Playa de la Aguja

Frente a oeste-noroeste, a última hora de la tarde. El horizonte y el sol miran en la misma dirección que el reflejo del océano. La franja central no tiene objetos que corten la entrada al agua.

- `coast.gd`: arena y fondo marino calculados por la misma función que pisa el personaje. La vegetación y las rocas se importan en dos mallas agrupadas. Las hojas reciben viento en el shader. Una manga de viento ocre y marfil, a un lado de la entrada, permite reconocer la orilla desde el mar al girar. Se mueve con el mismo viento que las hojas y no marca un objetivo. Las aves no intervienen en el juego. Las huellas tienen un único lote de 28 marcas, surgen de la distancia recorrida y se desvanecen.
- El lejano archipiélago está pintado en el cielo, no es una isla accesible. Las dunas y palmeras de la propia playa sí son tridimensionales. El sol y el cielo son una sola condición diurna, no un ciclo solar.
- `surf_audio.gd`: cuatro bucles estereofónicos con longitudes distintas (mar, resaca, quilla y bóveda) más entrada al agua y pisadas de arena húmeda/seca. El resoplido cercano sube con la velocidad; al cerrar el tubo cae el brillo y entra el rumor grave. Sin música forzada, servicios ni sonidos descargados. El audio no arranca antes de un gesto.
- Las mallas y grabaciones se han generado para este juego. El cielo incorpora fotografía CC0; ver [fuentes y regeneración](ASSET_SOURCES.md). No se requiere Python al jugar. Para regenerarlos se precisan Python, NumPy, SciPy, Pillow y FFmpeg con Vorbis. Los OGG se decodifican normalmente, sin síntesis por muestra ni filtros de bus obligatorios en la Web.

```sh
godot --headless --import
godot --headless -s res://tests/coast.gd
godot --headless -s res://tests/coast_mix.gd -- --record-coast /tmp/strand.wav
```

La última orden crea unos 10 segundos del **bus Master del juego** con entradas programadas (caminar → surfear → tubo → caída → recuperarse → silencio). No sustituye una escucha en un móvil real.
