extends "desert.gd"
## Dune Tide. Inside the course the only permanent mesh is the substrate.
## All crests and fords are filled by the simulation in tide_grid.gd.
const TIDE_LEVEL:=-1.6
const SEA_EDGE:=14.25
const ATOLL:=Vector3(33.,TIDE_LEVEL,43.)
const TURQUOISE:=Color("#02d9bf")
const PETROL:=Color("#04666d")
const CORAL:=Color("#ff5235")
const SUN:=Color("#ffca29")
const SHELL:=Color("#fff6da")

const BANK_SHADER:="""
shader_type spatial;
varying vec3 p;
void vertex(){
	p=VERTEX;
}
void fragment(){
	float wind=p.x*.33-p.z*.19;
	float drift=sin(wind*1.71+sin(p.z*.7))*.5+.5;
	float ripples=cos(p.z*20.+p.x*10.+drift*4.+sin(p.x*.46));
	float detail=1.-smoothstep(.04,.24,length(fwidth(p.xz)));
	vec3 dry=mix(vec3(.61,.304,.084),vec3(.83,.506,.198),drift);
	float wet=max(UV.y,1.-smoothstep(-1.5,-.96,p.y));
	ALBEDO=dry*(1.+detail*ripples*.047)*mix(vec3(1.),vec3(.52,.56,.55),wet);
	ROUGHNESS=mix(.91,.53,wet);
}
"""

# Only the open sea and lagoon beyond the raceway use this distant surface.
const LAGOON_SHADER:="""
shader_type spatial;
varying vec2 xz;
void vertex(){
	xz=VERTEX.xz;
}
void fragment(){
	float t=TIME;
	float chop=sin(xz.x*.7+xz.y*1.5+sin(.35*xz.x+t)*1.8+.81*t);
	float ripple=cos(xz.y*8.+t*1.4+1.6*chop)*sin(xz.x*4.+chop+t*.6);
	float near_factor=1.-smoothstep(32.,125.,distance(xz,CAMERA_POSITION_WORLD.xz));
	float surge=.34*sin(t*1.8+chop)+.14*ripple;
	float shore=UV.x+surge;
	vec3 water=mix(vec3(.03,.59,.57),vec3(.006,.18,.39),smoothstep(0.,33.,shore));
	float foam=(1.-smoothstep(.03,.44,abs(shore-.68)))*.83;
	foam+=.4*(1.-smoothstep(.02,.18,abs(shore-1.95-.37*chop)));
	vec3 crest=vec3(.84,1.,.96);
	ALBEDO=mix(water,crest,foam)+near_factor*(.21*crest*smoothstep(.69,.97,ripple)+.033*chop);
	ROUGHNESS=.34;
	SPECULAR=.45;
}
"""

func _shoreline(p:Vector3) -> float:
	return 17.5+.85*sin(p.x*.24+p.z*.13)+.61*cos(p.x*.32-p.z*.51)

func _beach(p:Vector3,d:float) -> float:
	# Keep the full width of the live deposits clear, then fold the outer
	# bank down to meet the tide. Leave room for the survey interpolation.
	if d<=9.7: return p.y
	if d>=21.: return TIDE_LEVEL-1.
	var bank:=TIDE_LEVEL+(_shoreline(p)-d)*.30
	return lerpf(p.y,bank,smoothstep(9.7,13.8,d))

func _ground() -> void:
	var w:=field.size.x
	var h:=field.size.y
	var points:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var index:=PackedInt32Array()
	# Pack the narrow bank strip only. The survey also spans the water
	# inside and outside the loop, which needs no dense ground vertices.
	var heights:=PackedFloat32Array()
	var links:=PackedInt32Array()
	heights.resize(w*h)
	heights.fill(TIDE_LEVEL-1.)
	links.resize(w*h)
	links.fill(-1)
	for z in h:
		var wz:=field.origin.y+z*field.pitch
		for x in w:
			var i:=z*w+x
			var d:=absf(field.road[i].x)
			if d>20.: continue
			var p:=Vector3(field.origin.x+x*field.pitch,field.substrate[i]-.02,wz)
			p.y=_beach(p,d)
			heights[i]=p.y
			links[i]=points.size()
			points.append(p)
			uv.append(Vector2(d,smoothstep(.0,.14,field.cells[i*4+2])))
			if x==0 or z==0: continue
			if links[i-1]<0 or links[i-w]<0 or links[i-w-1]<0: continue
			index.append(links[i-w-1])
			index.append(links[i-w])
			index.append(links[i])
			index.append(links[i-w-1])
			index.append(links[i])
			index.append(links[i-1])
	normal.resize(points.size())
	normal.fill(Y)
	for z in range(1,h-1):
		for x in range(1,w-1):
			var i:=z*w+x
			if links[i]>=0:
				normal[links[i]]=Vector3(heights[i-1]-heights[i+1],field.pitch*2.,heights[i-w]-heights[i+w]).normalized()
	_layer("Dune substrate",points,normal,uv,PackedVector2Array(),index,BANK_SHADER)

func _lagoon() -> void:
	# The course is convex and winds clockwise. Stitch two rings to the
	# banks, leaving an open slot for the entire simulated road surface.
	var points:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var normal:=PackedVector3Array()
	var index:=PackedInt32Array()
	for side:float in [-1.,1.]:
		for i in route.n+1:
			var s:float=route.step*i
			var a:Vector3=route.flat_point(s,side*SEA_EDGE)+Y*TIDE_LEVEL
			var b:Vector3=route.flat_point(s,side*22.)+Y*TIDE_LEVEL
			var c:=ATOLL if side>0. else ATOLL+(b-ATOLL)*16.
			var j:=points.size()
			for p:Vector3 in [a,b,c]:
				points.append(p)
				normal.append(Y)
			uv.append(Vector2(SEA_EDGE-_shoreline(a),0.))
			uv.append(Vector2(22.-_shoreline(b),0.))
			uv.append(Vector2(23.+b.distance_to(c),0.))
			if i==0: continue
			for k in 2:
				var first:=j+k
				if side<0.:
					index.append_array(PackedInt32Array([first-3,first+1,first,first-3,first-2,first+1]))
				else:
					index.append_array(PackedInt32Array([first-3,first,first+1,first-3,first+1,first-2]))
	_layer("Open lagoon",points,normal,uv,PackedVector2Array(),index,LAGOON_SHADER)

# Give the racing sails a tensioned leading edge, coloured battens and
# slightly swept, inflated panels. Both sides are visible from the loop.
func _regatta() -> void:
	for k in 3:
		var hue:Color=[CORAL,TURQUOISE,SUN][k]
		for side:float in [-1.,1.]:
			_box(Vector3(0.,.16,1.05*side),6.5,.58,.52,SHELL)
			_box(Vector3(0.,.35,1.05*side),6.64,.18,.54,hue)
		_box(Y*.48,3.75,.18,2.08,BLACK)
		_beam(Y*.43,Y*10.7,.094,.055,BLACK)
		for side:float in [-1.,1.]:
			var top:=10.46 if side>0. else 8.4
			for i in 7:
				var a:=float(i)/7.
				var b:=float(i+1)/7.
				var p:=Y*lerpf(1.19,top,a)
				var q:=Y*lerpf(1.19,top,b)
				var u:=p+X*(1.-a)*side*3.22+Z*sin(a*PI)*.48
				var v:=q+X*(1.-b)*side*3.22+Z*sin(b*PI)*.48
				var cloth:=hue if (i==5 or side>0. and i<4) else SHELL
				if i==0: cloth=BLACK
				_face(p,q,v,u,cloth)
				_face(p,u,v,q,cloth)
		_model("Catamaran%d"%k)
	for i in 18:
		var s:float=route.length_m*(i+.2)/18.
		var p:Vector3=route.flat_point(s,-rng.randf_range(37.,102.))+Y*TIDE_LEVEL
		if not _space(p,6.): continue
		var angle:=atan2(p.z-ATOLL.z,ATOLL.x-p.x)
		_put("Catamaran%d"%(i%3),p,angle+1.28,Vector3.ONE*rng.randf_range(.81,1.67))
	for i in 3:
		_put("Catamaran%d"%i,ATOLL+Vector3(i*15.-14.,0.,-9.+i*8.),-.33+i*.89)

func _islands() -> void:
	_garden()
	_lighthouse()
	# A stack of uneven limestone ledges, with ochre cliff bands and a
	# brighter, slightly overhanging lip above the sea.
	for j in 3:
		var t:=Color("#cc703d").lerp(Color("#e39b54"),j*.36)
		var shift:=X*rng.randf_range(-.16,.13)
		var n:=7+j
		_beam(-Y*.31,Y*.19,1.21,.98,t.darkened(.18),n)
		_beam(Y*.19,Y*.34,.98,.82,t.lightened(.23),n)
		_beam(Y*.34,Y*.86+shift,.84,.70,t,n)
		_beam(Y*.86+shift,Y*.94+shift,.76,.77,t.lightened(.33),n)
		_beam(Y*.94+shift,Y+shift,.75,.64,Color("#f7cb7e"),n)
		_model("Limestone%d"%j)
	var base:=Vector3(106.,TIDE_LEVEL,-10.)
	sites.append(Vector3(base.x,14.,base.z))
	_put("Limestone0",base,.37,Vector3(8.,4.8,8.))
	_put("Faro",base+Y*4.48,.14,Vector3.ONE*1.37)
	for i in 14:
		var p:=base+X.rotated(Y,TAU*i/14.)*rng.randf_range(7.,10.)
		_plant("Breakwater",p,rng.randf_range(1.9,3.2))
	# Keep long gaps between stacks for the water horizon and sailboats.
	for j in 7:
		var s:float=route.length_m*(float(j)+.61)/7.
		var center:Vector3=route.flat_point(s,-rng.randf_range(53.,94.))+Y*TIDE_LEVEL
		sites.append(Vector3(center.x,31.,center.z))
		for i in 5:
			var p:=center+X.rotated(Y,TAU*i/5.)*rng.randf_range(6.,14.)
			var width:=rng.randf_range(7.,17.)
			_put("Limestone%d"%(i%3),p,rng.randf()*TAU,Vector3(width,rng.randf_range(9.,36.),width*.89))
	for i in 24:
		var p:=ATOLL+X.rotated(Y,TAU*i/24.)*rng.randf_range(217.,266.)
		_put("Island",p,rng.randf()*TAU,Vector3(rng.randf_range(26.,69.),rng.randf_range(17.,47.),39.))
	_regatta()

func _strand() -> void:
	for side:float in [-1.,1.]:
		for i in 8:
			var s:float=(i+rng.randf_range(.11,.81))*route.length_m/8.
			for j in 2:
				var d:=rng.randf_range(14.,15.6)
				var p:Vector3=route.point(s+5.8*j,side*d)
				p.y=_beach(p,d)-.15
				_plant("Palm",p,rng.randf_range(.74,.99) if j==0 else rng.randf_range(.55,.71))
				for k in 3:
					var a:=rng.randf_range(12.1,15.8)
					var q:Vector3=route.point(s+rng.randf_range(-4.,7.),side*a)
					q.y=_beach(q,a)-.2
					_plant("Oleander" if k==0 else "Breakwater",q,rng.randf_range(.61,1.21))

func _arch(s:float,section:int) -> void:
	var b:Basis=route.basis(s)
	var p:Vector3=route.point(s)
	var key:="Dune Tide %d"%section
	# The other timing lines use paired split markers with open sky
	# above the airborne cars on the lee slope.
	for side:float in [-1.,1.]:
		var foot:=Z*9.64*side
		_box(foot+Y*1.92,.79,9.1,1.08,PETROL)
		_box(foot+Y*2.25,.89,3.38,1.18,TURQUOISE)
		for j in 3:
			_panel(foot-X*.455+Y*(1.12+.46*j),Z*.59+side*Y*.26,Y*.14,SHELL)
		if section!=1:
			_box(foot+Y*5.22,.96,2.55,1.86,BLACK)
			_box(foot+Y*6.58,1.01,.19,1.9,SUN)
			_word(b,p+b*foot+Y*5.24-b.x*.496,"0%d"%section,1.19,SHELL)
			continue
		var top:=foot+Y*6.44
		_beam(top-Y*2.36,top-Z*side*3.2,.23,.23,BLACK,4)
		_box(top,.95,1.98,1.15,BLACK)
		for row in 4:
			for j in 5:
				var center:=Vector3(-.51,5.84+.4*row,side*(7.01+j*.4))
				_panel(center,Z*.2,Y*.2,SHELL if (row+j)%2 else BLACK)
		for j in 3:
			var center:=Vector3(-.51,6.44,side*(4.59+j*.74))
			_panel(center,Z*.26,Y*.8+Z*.38*side,SUN if j==0 else TURQUOISE)
	if section==1:
		_box(Y*6.44,.97,1.89,19.5,BLACK)
		_box(Y*7.46,1.,.16,20.4,TURQUOISE)
		_box(Y*5.41,1.,.16,20.4,TURQUOISE)
		for j in 5:
			var lamp:=Y*5.12+Z*.72*(j-2)
			_box(lamp,.72,.44,.68,BLACK)
			_box(lamp-X*.368,.038,.24,.48,Color("#2bffc4"))
		_word(b,p+Y*6.45-b.x*.52,"DUNE    /    TIDE",1.03,SHELL)
	_model(key)
	_put(key,p,atan2(-b.x.z,b.x.x))

func _fixtures() -> void:
	for side:float in [-1.,1.]:
		_box(Y*.35,.13,2.6,.13,BLACK)
		_box(Y*1.69,.16,1.36,2.14,BLACK)
		for j in range(-1,2):
			var center:=Y*1.69+Z*j*.62-X*.09
			for rise:float in [-1.,1.]:
				_panel(center+Y*.252*rise,Z*.14,Y*.252+Z*.176*rise*side,SUN)
		_model("Turn%d"%int(side))
	# Tall race pennants mark the dune crests in coral and the channel
	# entrances in turquoise. The attached symbols also differ by terrain.
	for k in 2:
		var tint:=CORAL if k==0 else TURQUOISE
		_box(Y*1.99,.088,7.1,.088,BLACK)
		_box(Y*3.48,.098,4.03,1.44,tint)
		_box(Y*1.54,.12,.29,1.46,BLACK)
		for row in 3:
			var center:=Vector3(-.058,2.75+.83*row,0.)
			if k==0:
				for side:float in [-1.,1.]:
					_panel(center+Z*.35*side,Z*.35-Y*.25*side,Y*.16,SHELL)
			else:
				for j in 6:
					var a:=2.*PI*j/6.
					var v:=center+Z*(j*.23-.69)+Y*.19*sin(a)
					var w:=center+Z*((j+1)*.23-.69)+Y*.19*sin(a+PI/3.)
					_panel((v+w)*.5,(w-v)*.5,Y*.14,SHELL)
		_model("Marker%d"%k)
		var stations:=PackedFloat32Array()
		if k==0:
			for ramp:Vector4 in field.jumps: stations.append(ramp.x)
		else:
			for crossing:float in field.fords: stations.append(crossing-10.)
		for s in stations:
			var b:Basis=route.basis(s)
			for side:float in [-1.,1.]:
				var p:Vector3=route.point(s,side*10.33)
				_put("Marker%d"%k,p,atan2(-b.x.z,b.x.x)-side*.35)
	_box(-Y*.78,.12,4.42,.12,PETROL)
	_box(Y*1.11,.16,.42,.16,TURQUOISE)
	_box(Y*1.42,.17,.21,.17,SHELL)
	_model("Mooring")

func _boundaries() -> void:
	var count:=ceili(route.length_m/3.72)
	for side:float in [-1.,1.]:
		for i in count:
			var s:float=route.length_m*i/count
			var p:Vector3=route.point(s,8.48*side)
			var q:Vector3=route.point(route.length_m*(i+1)/count,8.48*side)
			var yaw:=atan2(p.z-q.z,q.x-p.x)
			_put("Mooring",p,yaw)
			_beam(p+Y*.78,q+Y*.78,.047,.047,SHELL if i%2 else CORAL,4)
			if route.turn(s)*side>.018 and i%2==0:
				var clear:=true
				for crossing:float in field.fords:
					if absf(s-crossing+10.)<3.: clear=false
				for ramp:Vector4 in field.jumps:
					if absf(s-ramp.x)<3.: clear=false
				if clear: _put("Turn%d"%int(side),route.point(s,10.04*side),yaw-side*.52)
	_model("Buoy cord")
	_put("Buoy cord",Vector3.ZERO)
	for i in 3: _arch(route.LINE+route.length_m*i/3.,i+1)

func build(track) -> void:
	route=track
	field=track.field
	rng.seed=127062
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.roughness=.86
	bold.font_names=PackedStringArray(["Bahnschrift","Arial Black","Arial"])
	bold.font_weight=900
	_ground()
	_lagoon()
	_islands()
	_strand()
	_fixtures()
	_boundaries()
	_finish()
	sites.clear()
	field=null
	route=null
