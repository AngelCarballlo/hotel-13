extends SceneTree
## Launch across the falling sheet at six angles, then check the remount.
const Rider := preload("res://prototype/analytic_surf_controller.gd")
const Field := preload("res://water/v3/wave_field.gd")
const Bed := preload("res://water/v2/coast_bed.gd")
const Entry := preload("res://prototype/lineup.gd")

func _initialize() -> void:
	var field := Field.new()
	var hits := 0
	var recoveries := 0
	for kind: StringName in [&"tube",&"giant"]:
		for side: int in [-1,1]:
			var start := Entry.entry(field,kind,side)
			var before := hits
			for angle: float in [0.,.3,.6,.9,1.2,1.5]:
				var rider := Rider.new()
				rider.set_ground_height(Bed.height)
				rider.set_wave_field(field)
				rider.easy_handling = true
				var heading := Vector3(side*sin(angle),0.,cos(angle))
				rider.place_on_board(start.point,heading,15.,start.time)
				for i in 90:
					var t: float = start.time+(i+1)/60.
					rider.advance(1./60.,t)
					if rider.state != &"wipeout": continue
					hits+=1
					var crash := rider.position
					for j in 60:
						rider.advance(1./60.,t+(j+1)/60.)
					if rider.state == &"surf" and rider.position.z > crash.z + 1.:
						recoveries+=1
					break
				rider.free()
			if before==hits:
				push_error("No impact on %s side %d" % [kind,side])
				quit(1)
				return
	print("Wipeout: %d/24 impacts, %d recoveries" % [hits,recoveries])
	quit(0 if hits==recoveries and hits<24 else 1)
