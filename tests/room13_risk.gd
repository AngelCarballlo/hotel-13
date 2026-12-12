extends SceneTree
const Run=preload("res://escape/escape_run.gd")
var failures:=0
func expect(ok:bool,why:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL: ",why)
func _initialize()->void:
	var r:=Run.new()
	r.end_state="escaped"
	expect(not r.follow_ledger(),"The unearned coda stays hidden")
	r.has_ledger=true
	expect(r.follow_ledger(),"Earned clue opens the wing")
	var goal:=r.marker("T")
	var safe_route_size:=r.path(r.player,Vector2i(3,13)).size()+r.path(Vector2i(3,13),Vector2i(3,9)).size()+r.path(Vector2i(3,9),goal).size()
	expect(r.path(r.player,goal).size()<safe_route_size,"The route under the lights really is a shortcut")
	r.enemy=Vector2i(8,10)
	r.player=Vector2i(6,11)
	expect(r.walk(Vector2i.UP) and r.visible_watch,"Crossing the lit hallway can immediately expose the player")
	r.enemy=Vector2i(8,10)
	r.player=Vector2i(3,11)
	expect(r.hiding() and not r.knows_player(),"The longer corridor has a safe bay")
	expect(r.walk(Vector2i.UP) and not r.visible_watch and r.cell(r.player)=="C","The carpet and separating wall keep the detour quiet")
	print("Room 13 route tradeoff: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
