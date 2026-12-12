extends SceneTree

var failures := 0

func expect(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	if not ResourceLoader.exists("res://escape/service_hatch/hatch.gd"):
		printerr("No playable hatch decision")
		quit(1)
		return
	var model = load("res://escape/service_hatch/hatch.gd")
	var direct = model.new()
	expect(direct.step(Vector2i.RIGHT), "Step to first landing")
	expect(direct.lit(Vector2i(2,0)), "The crossing ahead is visibly lit")
	expect(not direct.step(Vector2i.RIGHT) and not direct.rubbing, "Exposed step costs rubbing, not the original ending")
	expect(direct.position==Vector2i(1,0) and not direct.finished, "The detour remains reachable")

	var patient = model.new()
	expect(patient.step(Vector2i.RIGHT), "Approach")
	patient.wait()
	expect(patient.step(Vector2i.RIGHT) and patient.step(Vector2i.RIGHT) and patient.step(Vector2i.RIGHT) and patient.step(Vector2i.RIGHT), "A correctly timed patient crossing works")
	expect(patient.finished and patient.rubbing and patient.turns==6, "The fast path can keep the rubbing")

	var shielded = model.new()
	expect(shielded.step(Vector2i.RIGHT), "Approach before shielding")
	expect(shielded.shade(Vector2i(2,0)), "Spend a rubbing to shade the lit adjacent gate")
	expect(not shielded.shade(Vector2i(4,0)), "No remote or repeated shielding")
	expect(shielded.step(Vector2i.RIGHT) and shielded.step(Vector2i.RIGHT), "Shielded gate stays safe")
	expect(shielded.step(Vector2i.RIGHT) and shielded.step(Vector2i.RIGHT) and shielded.finished and shielded.turns==5, "Shading buys the quickest escape but spends proof")

	var detour = model.new()
	expect(detour.step(Vector2i.DOWN), "Choose sheltered detour")
	for i in range(5):
		expect(detour.step(Vector2i.RIGHT), "Travel in cover")
	expect(detour.step(Vector2i.UP) and detour.finished and detour.rubbing and detour.turns==7, "Reliable sheltered path keeps proof but takes longer")
	print("Hatch prototype: ", "PASS" if failures==0 else "FAIL")
	quit(failures)
