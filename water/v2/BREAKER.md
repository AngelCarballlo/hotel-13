# Rompiente propia V2

`breaker.gd` es un `Node3D` con una sola malla dinámica. Consume `face_at(x,z) = (η, u_z, profundidad, lecho)` de la costa física, y `break_hint(x)` sólo como búsqueda batimétrica inicial. No genera una segunda ola. Metros y segundos; +Z hacia tierra. Configura la escena una vez por batimetría y llama `advance(dt,t)` **una** vez después de completar los subpasos del agua. `set_water_material()` recibe el material de labio. `set_surface_sampler()` es una vista rápida opcional de la **misma** elevación; `set_bed_sampler()` puede reutilizar esa elevación y el lecho para la profundidad óptica; `set_bulk_samplers(velocity,normal)` evita recomputar derivadas y permite velocidad material vertical.

La elevación de aguas someras no tiene techo invertido. La lámina nace del hombro delantero medido de una cresta que se mueve; altura pico-valle/profundidad, pendiente y avance real gobiernan el desprendimiento. La trayectoria gravitatoria, con frenado efectivo, revierte respecto a su cresta y se corta al retornar a la cara del agua. Esto es un cierre reducido acoplable, no Navier–Stokes 3D ni una nueva fuente de altura. La pérdida local en julios por tick alimenta `breaking_sample`.

El contacto corta la trayectoria en la primera distancia firmada no positiva al granel. El borde se fusiona dentro del agua receptora y pierde espesor dentro de la banda viscosa de mezcla; el tejado lejos del contacto no cambia. `UV = (distancia vertical firmada en m, profundidad real en m)` mantiene el dato en toda película realmente próxima a la cara, sea cual sea el parámetro q, con distancia ≥1 lejos; `UV2 = (espesor real, velocidad +Z)`, `COLOR.b = q`. Activa `sheet_contact` sólo en el material que lea ese contrato. `set_contact_medium(ρ,ν)` fija densidad y viscosidad efectiva en SI; `ν` dilata la zona de mezcla en proporción a `√(2ν·edad)`. Esto no retoca el vuelo previo ni añade agua a la costa.

`reentry(point, incident_velocity, spread_m, impulse_ns, travel_age_s)` emite un solo flanco real por episodio y estación, tras techo aéreo y descenso. El punto está exactamente en el granel; la velocidad es global, el radio es de mezcla, la edad es el vuelo de la partícula y el impulso del primer intervalo sale de área de lámina por velocidad normal relativa. No mutar el granel desde el emisor: se puede encolar en el campo para su próximo paso. El flujo de espuma continua usa la señal separada `breaking_sample`.


`roof_at(x,z,t)` devuelve el intradós o `INF`; `tube_clearance(x,z,t)` es la distancia vertical seca (0 si no hay); `tube_amount(Vector3,t)` está en `[0,1]`. `shell_contact()` usa el volumen de la malla, no una textura. `fluid_segments()` devuelve tramos verticales en orden de altura; `is_bulk` distingue el agua del fondo de la lámina. El aire entre ambos queda fuera. Todas las consultas leen el último estado vivo completo, no reconstruyen un tiempo anterior. Malla, intervalos y contacto comparten los mismos triángulos; las normales suavizadas del talón son sólo ópticas.

```sh
godot --headless --path . -s res://tests/water_v2_breaker.gd
godot --headless --path . -s res://tests/water_v2_breaker_contact.gd
# Gate físico adicional al ensamblar CoastalState, CoastBed e HydroCore:
godot --headless --path . -s res://tests/water_v2_breaker_coast.gd
```
