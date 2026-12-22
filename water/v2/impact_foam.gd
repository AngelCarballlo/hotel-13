extends RefCounted
## Small world-space R8 atlas for the breaking bank. One parcel per measured
## touchdown. The capillary shader resolves detail inside the advected parcels.
const WIDTH := 128
const HEIGHT := 80
const ORIGIN := Vector2(-32,-38)
const SCALE := 2.0
var parcels:Array[Vector4]=[]
# Birth footprint and horizontal incoming speed; transported alongside the
# state, not an additional particle emitter.
var impacts:Array[Vector3]=[]
var pixels := PackedByteArray()
var atlas := Image.new()
var texture:ImageTexture
var _pending_dt := 0.0
var _compact := OS.has_feature("web") or OS.has_feature("mobile") or "--compact" in OS.get_cmdline_user_args()

func _init() -> void:
	pixels.resize(WIDTH*HEIGHT)
	atlas.set_data(WIDTH,HEIGHT,false,Image.FORMAT_R8,pixels)
	texture=ImageTexture.create_from_image(atlas)

func deposit(p:Vector3,incident:Vector3,spread:float,impulse:float,_flight:float) -> void:
	if impulse>0.0 and parcels.size()<64:
		parcels.append(Vector4(p.x,p.z,0.0,smoothstep(.0,12.0,impulse)))
		var horizontal := Vector2(incident.x,incident.z).limit_length(7.5)
		# The broad plunging jet entrains a wider cloud at the same station.
		# Scale the footprint, not its whiteness, spawn count or atlas size.
		var plunge := smoothstep(7.,11.,-incident.y)*smoothstep(8.,40.,impulse)
		var radius := clampf(spread,.32,1.30)*(1.0+.68*plunge)
		impacts.append(Vector3(horizontal.x,horizontal.y,radius))

func step(dt:float,sea) -> void:
	if parcels.is_empty():
		_pending_dt = 0.0
		return
	_pending_dt += dt
	# Foam is cosmetic: keep physics at its original rate, but rasterize
	# the atlas at 15 Hz on compact devices rather than every physics tick.
	if _compact and _pending_dt < 1.0 / 15.0 - 0.00001:
		return
	dt = _pending_dt
	_pending_dt = 0.0
	pixels.fill(0)
	for i in range(parcels.size()-1,-1,-1):
		var p := parcels[i]
		p.z+=dt
		if p.z>=2.6:
			parcels.remove_at(i)
			impacts.remove_at(i)
			continue
		var hit:= impacts[i]
		var current:float=sea.face_at(p.x,p.y).y
		var carry:=.42*exp(-2.2*p.z)
		p.x+=hit.x*carry*dt
		p.y+=lerpf(current,hit.y,carry)*dt
		parcels[i]=p
		var strength := p.w*(1.0-smoothstep(.45,2.6,p.z))
		var at := (Vector2(p.x,p.y)-ORIGIN)*SCALE
		# A plunging jet leaves an elongated mixing footprint, not stationary
		# round stamps. Its length is set by actual impact and decays into drift.
		var dir:=Vector2(hit.x,hit.y)
		var speed:=dir.length()
		dir=dir/speed if speed>.001 else Vector2.DOWN
		var radius:float=(hit.z*.92+.28+.43*sqrt(p.z))*SCALE
		var major:float=radius+minf(1.65,speed*.26)*(1.0-exp(-4.2*p.z))*SCALE
		var i_long:=1.0/(major*major)
		var i_short:=1.0/(radius*radius)
		var ex:=sqrt(major*major*dir.x*dir.x+radius*radius*dir.y*dir.y)
		var ey:=sqrt(major*major*dir.y*dir.y+radius*radius*dir.x*dir.x)
		var xx:=dir.x*dir.x*i_long+dir.y*dir.y*i_short
		var xy:=2.0*dir.x*dir.y*(i_long-i_short)
		var yy:=dir.y*dir.y*i_long+dir.x*dir.x*i_short
		var left:=maxi(0,floori(at.x-ex))
		var right:=mini(WIDTH,ceili(at.x+ex))
		var dx:float=left+.5-at.x
		for y in range(maxi(0,floori(at.y-ey)),mini(HEIGHT,ceili(at.y+ey))):
			var dy:float=y+.5-at.y
			var r:=xx*dx*dx+xy*dx*dy+yy*dy*dy
			var dr:=xx*(2.0*dx+1.0)+xy*dy
			for x in range(left,right):
				if r<1.0:
					var j:=y*WIDTH+x
					var air:=strength*(1.0-smoothstep(.04,1.0,r))
					pixels[j]+=roundi((255-pixels[j])*air)
				r+=dr
				dr+=2.0*xx
	atlas.set_data(WIDTH,HEIGHT,false,Image.FORMAT_R8,pixels)
	texture.update(atlas)
