# Hotel 13: La última noche

El ascensor dejó de subir. Tú sigues dentro.

**La última noche** reconstruye el juego como una huida de terror en vista cenital. Explora la lavandería y el vestíbulo, recoge la llave de servicio y devuelve la corriente a la persiana. El botones patrulla y acude donde oye pasos. La alfombra amortigua el ruido; los armarios cortan la persecución; las puertas frenan al botones si logras cerrarlas. Un timbre desviado puede comprar el tiempo que necesitas para cruzar un pasillo.

<img src="docs/screens/escape-hero.webp" width="236" alt="Pasillo de Hotel 13: el botones alcanza al jugador con la mirada mientras la llave brilla al otro lado."> <img src="docs/screens/escape-lobby.webp" width="236" alt="Vestíbulo de Hotel 13 con persiana de calle, puertas y cuadro eléctrico.">

<img src="docs/screens/escape-footsteps.gif" width="236" alt="Durante la partida, el jugador cruza el pasillo con el botones cerca.">

Estas capturas corresponden al juego real en Godot 4.8 a 390 × 844. La primera aventura tiene dos plantas conectadas, una salida, derrota y reinicio; todavía no es una campaña larga.

## Controles

- **Táctil:** pulsa una flecha de la cruceta para avanzar una casilla. Mantenerla pulsada no repite. También puedes tocar una loseta contigua para dar ese paso. **Actuar** usa el objeto próximo. En el registro, puedes tocar rápido o mantener pulsada la loseta o el botón para abrir el cajón sin ruido.
- **Escritorio:** un clic o una pulsación de flecha por casilla; espacio o Intro para actuar. Mantén Mayús + espacio para abrir una puerta o el cajón despacio, o para dar cuerda al timbre del vestíbulo. Soltar antes cancela. Si encuentras el registro y llegas a la calle, usa arriba o abajo para elegir e Intro o espacio para confirmar. Dentro de la habitación 13, espacio cambia la luz, ↑ examina el cristal e Intro reinicia. Si aparece el postigo: E para entrar, flechas para avanzar, Espacio para esperar, E para cubrir la luz y Esc para volver. El icono de nota musical o **M** silencia música y timbre.
- El sonido no es necesario para jugar: el timbre, el ruido y la mirada tienen señales visibles. La música original cambia entre plantas.

## Probar

Abre en **Godot 4.8 estable** y pulsa F5. No hay servidor ni dependencias para jugar.

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . --script tests/test_escape.gd
godot --path . --script tools/verify_escape.gd -- /ruta/de/capturas
```

La ruta comprobable usa toques en el viewport para tocar un timbre, recoger la llave, conectar el cuadro, abrir el atajo, escapar y reiniciar tras una derrota. Los sprites originales se regeneran con `python3 tools/render_escape_pixels.py` (Pillow). Las pistas del proyecto incluyen su [fuente original](tools/compose_score.py).

El antiguo mostrador queda en el historial y en su código fuente, pero no es el juego de inicio. Sus archivos locales no se borran, leen ni convierten. No hay exportación firmada ni pruebas de iPhone para esta versión.
