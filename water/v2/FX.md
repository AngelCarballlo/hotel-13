# Whitewater, spray and board wake

One deterministic effect pool, with 72 airborne crests, 32 rail droplets, 38 exposed foam flecks, and 56 wake patches (198 in total). The two instanced batches and procedural fragment masks run through Compatibility on every target. No GPU simulation, texture asset, emitter node per particle or independent clock. A full category drops *new* births rather than cutting a visible particle short.

## Stage wiring

```gdscript
spray.configure_water(
	func(x: float, z: float) -> float: return water_height_on_this_tick(x,z),
	func(x: float, z: float) -> Vector3: return water_velocity_on_this_tick(x,z)
)
breaker.breaking_sample.connect(spray.emit_break)
breaker.reentry.connect(spray.emit_reentry)
# Once per fixed physics tick, after the field has emitted and the rider has moved:
spray.step(delta, board_position, board_velocity, planing, continuity_id)
```

- Height in metres, three-axis material velocity in m/s; return NAN on dry terrain. Use the actual navigable bulk surface (not the roof of a hollow) for foam. The default `flow_at` is zero if omitted.
- A break event contains the solver’s estimate of **joules dissipated during this tick** at the actual lip. Don't pass watts or duplicate a packet per visual frame. The FX uses a bounded response to energy per second: particles are a depiction of the energy, not an additional force on the ocean. Continuous surface/lip foam still belongs to the material; this pool draws detached spray and small deposits at actual droplet or curtain re-entry. Disconnect prior V1 spray and shader wake when using V2.
- Re-entry is separate: `reentry(point, incident_global_mps, spread_m, impulse_ns, travel_age_s)` is an actual first-contact episode measured at bulk water, not airborne breaking. The visual receiver checks wet height and relative approach and distributes a few irregular foam patches around this point. Their short side impulse damps into the sampled current; no geometry or masking is authored by FX. Sixteen of the existing 38 whitewater slots are reserved for these contacts, at most three new patches per tick. Twelve of those slots are for new impacts within six metres of the rider and four for wider water. That distance only selects a slot at birth; moving the rider never cuts existing foam short.
- `planing` is a continuous 0–1 usable wet contact. Send zero when walking, swimming, airborne, or falling. Wake and rail spacing depend on distance through water, relative velocity and contact, never a fixed clock. Change `continuity_id` on a rider reset/recovery; only the old rail and wake are cleared. Base wave droplets keep advecting. A position jump too large for reported speed also resets the trail.
- `step(0,...)` freezes ages and existing batches. Effect time does not change just because the renderer changes refresh rate. Recreate on full session reset.
- Surface sampling alternates across active marks; between exact height probes trajectories follow the measured tangent and material vertical speed. Airborne droplets need frequent surface samples only near re-entry.

`godot --headless --path . --script res://tests/spray_v2_contract.gd` exercises inactive input, energy response, spatial spacing, 30/60 consistency, fade birth/re-entry, hard capacity, nearby priority, probe budget, and recovery. `tests/spray_v2_reentry_contract.gd` covers real contact versus a part of the curl still in the air, localized fade, persistence, decay, bounded overlap, and nearby impact priority without erasing distant foam. `inspect(true)` returns read-only diagnostics in order [crest air, board rail air, deposited whitewater, wake].
