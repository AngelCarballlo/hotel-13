# Mar de Fondo · first playable slice
Godot 4.8 Compatibility, landscape; no external assets, no network required. Coordinate system: +Y up, +Z toward land, X parallel to coast. Shore origin z=0. Ground at y=max(z,0)*0.07 in the entry region. The same WaveField and fixed simulation time drive support, visible ocean height and the breaking crest. The open tube is a surface, not a blocking solid.

## Ownership and ticking
- Ocean: ocean/wave_field.gd (RefCounted static sampler) and ocean/breaker.gd (Node3D).
- Physics/input: rider/surf_controller.gd (Node3D), rider/gesture.gd. Advance once per _physics_process, pass the current fixed clock. World origin is stable in the slice.
- Water: water/ocean_surface.gd (Node3D). No contradictory shader geometry. apply_time after fixed update; a distinct moving breaker mesh shares the shader/material if possible.
- Character/camera: presentation/surfer_visual.gd (Node3D) and presentation/chase_camera.gd (Camera3D). Update from controller state; no writeback into collision.
- Coast/audio: coast/coast.gd (Node3D) and coast/surf_audio.gd (Node); keep audio opt-in/gesture-start and pause audibly when the tree is paused.
- App: project.godot, UI/pause_menu.gd (CanvasLayer), export and QA. Main owns lifecycle, integration, clock/entry/reset.

## Gate
Headless import and functional tests in exact 4.8; browser export and actual canvas output, gestures via touch emulation including cancellation and focus loss, walk→swim→surf→jump/landing→wipeout/recovery, pause and reset. Capture the curve and route through the actual tube, not just a cylinder or a still. Native iOS/Android and physical FPS remain explicitly unverified until measured. Do not change the live site or main to validate an unfinished build. No paid resources.
