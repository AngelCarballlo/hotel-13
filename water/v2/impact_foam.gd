extends RefCounted
## Small world-space R8 atlas for the breaking bank. One parcel per measured
## touchdown. The capillary shader resolves detail inside the advected parcels.
const WIDTH := 128
const HEIGHT := 80
const ORIGIN := Vector2(-32,-38)
const SCALE := 2.0
var parcels:Array[Vector4]=[]
var pixels := PackedByteArray()
var atlas := Image.new()
var texture:ImageTexture

func _init() -> void:
	pixels.resize(WIDTH*HEIGHT)
	atlas.set_data(WIDTH,HEIGHT,false,Image.FORMAT_R8,pixels)
	texture=ImageTexture.create_from_image(atlas)

func deposit(p:Vector3,_incident:Vector3,_spread:float,impulse:float,_flight:float) -> void:
	if impulse>0.0 and parcels.size()<64:
		parcels.append(Vector4(p.x,p.z,0.0,smoothstep(.0,12.0,impulse)))

func step(dt:float,sea) -> void:
	if parcels.is_empty(): return
	pixels.fill(0)
	for i in range(parcels.size()-1,-1,-1):
		var p := parcels[i]
		p.z+=dt
		if p.z>=2.6:
			parcels.remove_at(i)
			continue
		p.y+=sea.face_at(p.x,p.y).y*dt
		parcels[i]=p
		var strength := p.w*(1.0-smoothstep(.45,2.6,p.z))
		var at := (Vector2(p.x,p.y)-ORIGIN)*SCALE
		var radius := 2.0+1.6*sqrt(p.z)
		for y in range(maxi(0,floori(at.y-radius)),mini(HEIGHT,ceili(at.y+radius))):
			for x in range(maxi(0,floori(at.x-radius)),mini(WIDTH,ceili(at.x+radius))):
				var r := Vector2(x+.5,y+.5).distance_squared_to(at)/(radius*radius)
				var j := y*WIDTH+x
				pixels[j]=mini(255,pixels[j]+roundi(255*strength*(1.0-smoothstep(.05,1.0,r))))
	atlas.set_data(WIDTH,HEIGHT,false,Image.FORMAT_R8,pixels)
	texture.update(atlas)
