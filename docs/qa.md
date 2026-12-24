# Pruebas y exportación · Mar de Fondo

## Jugar localmente

Necesitas [Godot 4.8 estándar](https://godotengine.org/download/archive/4.8-stable/) (GDScript, no .NET). Abre `project.godot` y pulsa **F5**. El lanzador abre el sandbox analítico. Para comparar con el mar heredado: `godot --path . -- --legacy-sea`, `?sea=legacy` en la Web, o **F6 en `main.tscn`**. Desde la raíz:

```sh
godot --headless --import
godot --path .
```

En la playa, empieza a arrastrar sin esperar y mantén el dedo en esa dirección; camina hacia el agua. En el mar el mismo gesto rema o dirige la tabla. Para un salto manual sobre la tabla, desliza hacia arriba y suelta. En PC se hace igual con el botón izquierdo. Si quieres mirar sin cambiar el rumbo, arrastra con el botón derecho o con un segundo dedo. `Esc` o el icono superior derecho abren la pausa. El botón tiene una diana de 48 unidades de interfaz, distinta de su icono más discreto. Al ajustar el límite de fotogramas o la resolución interna no se altera el paso de física, que arranca a 60 Hz en escritorio y a 30 Hz en Web, móvil o `--compact`. **Un límite de 60 no significa 60 medidos.**

### Comprobar la práctica

1. Desde la arena pulsa **Coger una ola** y elige una de las dos direcciones. Con **H** activa los datos. Comprueba que ves el tiempo bajo el labio y la velocidad horizontal.
2. Cambia de tabla y luz en los ajustes. Repite con **R** o con **Repetir** en pausa. La cámara y el surfista deben volver al inicio de la misma ola, sin una estela que cruce el escenario.
3. En **Practicar el salto** deja que la tabla salga sola. Repite y cruza la cresta a distintas velocidades, sin pulsar ningún botón de salto. Comprueba el impacto, la espuma y la recuperación del equilibrio. En táctil, prueba primero a mantener el dedo quieto para frenar y luego a deslizarlo para dirigir sin despegar en llano.
4. Abre la ayuda y los ajustes en vertical y apaisado. Comprueba que los toques de la interfaz no dirigen la tabla. Vuelve a la playa para iniciar otra sesión libre.

Para ver el alcance de las pruebas incluidas consulta [mejoras de surf](mejoras-surf.md).

## Exportación Web real

Instala las **plantillas de exportación 4.8-stable**, no las de otra versión. En la raíz del proyecto:

```sh
mkdir -p .build/web
godot --headless --import
godot --headless --export-release Web .build/web/index.html
python3 -m http.server 8000 --bind 127.0.0.1 --directory .build/web
```

Abre **http://127.0.0.1:8000/**. No abras `index.html` con `file://`; conserva los nombres de JS, PCK, WASM y worklets. En un dominio público usa HTTPS. La compilación usa WebGL 2 Compatibility sin hilos, sin service worker ni extensión; no depende de cabeceras de aislamiento. El primer toque permite iniciar el audio. Una previsualización que intercepte la URL HTML pero no sirva los archivos `*.worklet.js` no valida sonido. [Documentación oficial de exportación Web](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html).

El workflow **Mar de Fondo · comprobaciones y web** importa el proyecto, ejecuta las suites y comprueba el export en Chromium (audio, panel y capturas); conserva `mar-de-fondo-web-<SHA>` durante siete días. En PR comprueba el SHA **del head** sin publicar. Una ejecución correcta sobre `main` también publica la etiqueta de build `arcade-<SHA>` para Gherkin Games. No confundir las dos rutas. `build-info.json` en el artefacto reproduce el SHA, la versión y el renderizador. Para revisar una entrega comprueba que coinciden. Los presets de Linux x86-64, Windows x86-64, Android arm64 e iOS no son pruebas de esos dispositivos. Android necesita su SDK y configuración de firma; iOS requiere macOS/Xcode, equipo de desarrollo, firma y dispositivo. No se incluyen credenciales.

## Repetir pruebas

```sh
godot --headless --import
bash tests/run_suites.sh godot                      # Suite completa con sus argumentos
bash tests/run_suites.sh godot analytic_free_heading # Solo la regresión de cámara en 30/60 Hz
bash tests/run_suites.sh godot analytic_wave_shape   # Continuidad, valle y labio en formación
```

Para una prueba de navegador con el **export sin modificar** instala las dependencias de desarrollo `playwright` y `pillow` en un entorno Python aislado; ejecuta `playwright install chromium` o pasa `--chromium /ruta/al/ejecutable`. No son dependencias del juego.

```sh
python3 tests/qa_web.py .build/web .build/evidence
```

El script sirve por HTTP real en loopback, abre Chromium, comprueba los píxeles de la pausa táctil y de su cierre, envía un arrastre, captura el canvas y mide una muestra de la señal en el grafo Web Audio. Conserva imágenes y `report.json` con dimensiones de búfer, GPU, errores y cadencia de `requestAnimationFrame`. `--mobile --width 844 --height 390` emula un viewport táctil horizontal con densidad 2×, sin sustituir el pase nativo. `--software-gl` es para máquinas sin GPU; `--no-device-gamepads` evita que un entorno sin `udev` intente enumerar mandos físicos. Ninguna de las dos sustituye los gestos del juego. No confundir la cadencia del navegador en software con el tiempo de GPU de un móvil.

### Grabar el recorrido heredado desde arena, sin reubicar al surfista

```sh
mkdir -p .build/film
godot --path . --write-movie .build/film/ruta.avi --fixed-fps 30 --resolution 960x540 res://tests/qa_session_film.tscn
```

Este fixture carga `main.tscn`, es decir, el **mar heredado**, no el sandbox analítico de F5; el vídeo no valida los cambios de cámara del modo por defecto. Desde la arena espera la serie y envía un solo contacto con cuatro direcciones de arrastre predefinidas. No coloca la tabla dentro de la ola ni modifica posiciones, estados o velocidad. Registra entrada, permanencia y salida en consola. El recorrido de la playa y la prueba que empieza en el hombro con velocidad inicial son pruebas **distintas**. El vídeo a paso fijo permite estudiar los gestos y la geometría, **no** medir FPS físicos.

## Puertas de aceptación

- Un dedo/ratón desde arena: caminar → remar → subirse, sin carga de escena. Iniciar un gesto sobre el HUD no mueve la tabla; un segundo dedo no roba el primero. Pausa detiene la simulación; Escape/Continuar la reanudan y Volver a la playa restablece el punto inicial. Cancelar un gesto o perder el foco no debe disparar un salto.
- Volver hacia la orilla: desde arena, arrastrar hacia abajo sin levantar el dedo. Al girar la cámara, la trayectoria debe seguir recta y la pantalla debe mostrar tierra. Soltar y arrastrar hacia arriba: debe continuar hacia donde mira la cámara, sin inversiones. Repetir al remar, montar la ola y aterrizar; comprobar los dos hombros del tubo por separado.
- Dentro de una serie: comprobar espacio bajo el labio, desplazamiento continuo, salida por el hombro, mayor altura de salto con velocidad/pendiente y recuperación tras caída. Guardar capturas de la cámara jugable, no solo diagramas o distancias de tests.
- Audio: probar en el navegador de entrega, desde el primer toque; contrastar playa, tabla, tubo y caída con auriculares y altavoz físico. Un RMS distinto de cero verifica que hay señal, no que la mezcla resulte agradable.
- iPhone y Android físicos: comparar resolución completa/reducida y límites de 30/60, frío/caliente, carga, p50/p95 y tirón máximo en recorridos repetidos. Verificar zonas seguras, rotación, entradas, interrupción y audio en el altavoz. Anotar dispositivo, SO, navegador o build, resolución y SHA. Sin esos datos no hay objetivo de rendimiento certificado.

## Ejecutar todas las suites como el CI

`tests/run_suites.sh /ruta/a/godot [filtro]` lanza cada suite con los mismos argumentos que `.github/workflows/surf-web.yml` (`--compact`, `--free-surf`, la huella de `hydro_trace_v2`…). Las suites heredadas del arranque en playa solo avisan (`WARN`), igual que en el CI; el resto debe pasar. Tarda unos 4 minutos. Lanzar las suites sin esos argumentos da fallos falsos.

