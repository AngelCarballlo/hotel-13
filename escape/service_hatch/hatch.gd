extends RefCounted

const GATES := [Vector2i(2,0), Vector2i(4,0)]
var position := Vector2i.ZERO
var turns := 0
var rubbing := true
var shield := Vector2i(-1,-1)
var exposed := false
var finished := false

func lit(at: Vector2i) -> bool:
	return at in GATES and at != shield and (turns % 2 == 1 if at.x==2 else turns % 3 == 2)

func shade(at: Vector2i) -> bool:
	if finished or not rubbing or at not in GATES or not lit(at) or (at-position).length_squared()!=1:
		return false
	shield = at
	rubbing = false
	return true

func wait() -> void:
	if not finished:
		turns += 1

func closed_ahead(at: Vector2i) -> bool:
	# Once seen, leave through cover: advancing on the short lane is blocked,
	# but the way back to its first landing still obeys the actual sweep.
	return exposed and at.y==0 and at.x>position.x and at.x in [2,3,4]

func step(direction: Vector2i) -> bool:
	if finished or direction.length_squared()!=1:
		return false
	var next := position+direction
	if next.x<0 or next.x>5 or next.y<0 or next.y>1 or (direction.y!=0 and next.x not in [0,5]):
		return false
	if closed_ahead(next) or lit(next):
		exposed = true
		rubbing = false
		turns += 1
		return false
	position = next
	turns += 1
	finished = position==Vector2i(5,0)
	return true
