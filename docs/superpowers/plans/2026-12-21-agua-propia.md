# Agua propia de Mar de Fondo Implementation Plan

> **For agentic workers:** Read using-git-worktrees and test-driven-development; keep isolated trees. The root integrates and the independent reviewer runs acceptance before a PR.

## Diseño

Un proyecto Godot 4.8 Compatibility, el mismo paso fijo y los mismos datos para nativo y web. Sin motor acuático, activos acuáticos de terceros ni compras. El agua V2 reemplaza sólo el sistema acuático anterior, no la entrada de un dedo, personaje, cámara y UX innecesariamente. No escribir en main, no alterar Hotel 13, no publicar. Base de contenido PR #2: 673acb1f3653ae1243ba450acc9c6d2e87879dc1.

Física de juego, no simulación 3D oceanográfica completa. Región profunda: fase dispersiva basada en gravedad, profundidad y periodo. Costa: estado de altura, corriente, mojado/seco y disipación en resolución finita. Compartir batimetría y continuidad de altura, fase y dirección; no sumar dos soluciones de mar con energía duplicada. El tubo es una lámina libre 3D (cara y labio distintos donde una vertical cruza varias superficies), activada por el estado hidrodinámico con trayectoria gravitatoria, ventilación, cierre y energía disipada. Grupo de muestras para flotación, control de tabla y arrastre viscoso/efectivo; no atar la tabla a la cubierta superior ni usar un cronómetro de guion. Usar magnitudes SI y distinguir viscosidad molecular de disipación turbulenta o numérica.

Óptica propia: Fresnel, absorción por profundidad, iluminación que atraviesa la lámina y oscurecimiento local según geometría/espesor; espuma y spray variando con energía/estado, estela relativa al movimiento. Godot Compatibility no ofrece niebla volumétrica nativa; aproximar la luz en el agua en shader y medirla, no llamarla volumen completo. Sin hacer obligatorios C#, compute, WebGPU, ni extensión flotante opcional en WebGL2.

## Lotes independientes, test → rojo → implementación → verde → commit aislado

- [ ] Costa: `water/v2/hydro_core.gd`; probar agua quieta sobre pendiente, ola/gravedad, viscosidad, costa húmeda/seca, balance de masa, repetir reloj, batimetría y umbral variable.
- [ ] Rompiente: `water/v2/breaker.gd`; fases de frente, labio navegable y caída física, cierre/disipación y coste acotado. Pactar una sola fase con Costa y consultas para tabla y cámara.
- [ ] Tabla: `water/v2/buoyancy.gd`; calado y torque, resistencia relativa, despegue, recuperación. No autogenerar impulso en agua quieta. Conectar entrada/cámara actuales sólo en integración.
- [ ] Shader: `water/v2/surface.gdshader`; óptica/oclusiones/contraluz en la misma geometría; revisar desde arena, remada, cara/tubo y salida con reloj y encuadre idénticos.
- [ ] FX: `water/v2/spray.gd`; energía de ruptura y estela real, sin ráfagas espurias, pool con límite.
- [ ] QA: `tests/water_v2_acceptance*`; comprobar color/frames y entrada real desde la arena hasta tubo/salida, estabilidad con distintas frecuencias y presupuesto razonable, GL Compatibility nativo más Chromium y WebKit sin extensiones float. Prueba en dispositivos reales antes de asegurar experiencia móvil; validez del APK no equivale a haber jugado en él.
- [ ] Integración raíz: reloj/hidrodinámica → lámina → tabla/cámara → VFX; física y GPU con datos/malla coherentes, antes/después real. Revisión fresca, devolver fallos, PR sin mezclar al pasar. Documentar huecos y no abrir PR de reemplazo si sólo funciona un componente.

## Referencias científicas/portabilidad (no código externo)

- Audusse et al., reconstrucción hidrostática y equilibrio (SIAM): https://epubs.siam.org/doi/abs/10.1137/S1064827503431090
- Godot 4.8, capacidades de renderizado: https://docs.godotengine.org/en/4.8/tutorials/rendering/renderers.html
