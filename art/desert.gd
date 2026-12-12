extends "coast.gd"
## Reuse the static geometry batcher and date palms. This stage has its
## own terrain, art direction, timing gates and course furniture.
const OchreField = preload("res://game/desert_field.gd")
# Leave 4 cm for interpolation at bends so even clipped faces stay
# outside the 8.30 m (8.25 m on Sky Falls) simulated water strip.
const POND_EDGE := 8.34
const SKY_BLUE := Color("#04c7ce")
const ORANGE := Color("#ff562c")
const YELLOW := Color("#ffca3f")
const BLACK := Color("#142431")
const BONE := Color("#fff3ce")
const SAND_SHADER := """
shader_type spatial;
uniform vec4 jump_lips;
uniform bool alpine;
varying vec2 world_xz;
varying float road_distance;
void vertex(){
	world_xz=VERTEX.xz;
	road_distance=abs(UV.x);
}
float grain_hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.103,.13,.0973));
	q+=dot(q,q.yzx+31.32);
	return fract((q.x+q.y)*q.z);
}
float grain_noise(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(grain_hash(i),grain_hash(i+vec2(1.,0.)),f.x),
		mix(grain_hash(i+vec2(0.,1.)),grain_hash(i+1.),f.x),f.y);
}
float tire_cut(vec2 p,float width,float freq){
	float x=abs(p.x)-width;
	float aa=clamp(fwidth(p.x)*.5,.015,.4);
	float r=abs(x);
	float rut=1.-smoothstep(.10-aa,.14+aa,r);
	float tread=cos(p.y*freq+abs(x)*28.);
	tread*=1.-smoothstep(.04,.26,fwidth(p.y));
	return rut*(.28+.12*tread)+.11*(1.-smoothstep(.04,.29,r));
}
void fragment(){
	vec2 p=world_xz;
	float close_up=1.-smoothstep(.065,.33,length(fwidth(p)));
	float wide=grain_noise(p*.21);
	float medium=grain_noise(p*1.63);
	float fine=mix(.5,grain_noise(p*15.),close_up);
	float sandy=UV2.x;
	float water=UV2.y;
	float d=road_distance;
	float s=UV.y;
	float a=UV.x;
	float along_footprint=fwidth(s);
	float edge=smoothstep(5.5,7.2,d+wide*.74+medium*.52-.72);
	float shore=smoothstep(-.42,.08,water+.14*(medium-.5));
	vec3 sand=mix(vec3(.86,.39,.109),vec3(.99,.657,.27),.32+.65*wide);
	float ripples=cos(dot(p,vec2(8.,17.8))+medium*1.18+sin(p.x*1.41)+4.*wide);
	sand*=1.+ripples*close_up*.047;
	float fresh=smoothstep(.36,.98,sandy+.18*wide+.10*medium-.14);
	vec3 dust=sand*vec3(1.,.91,.68)*(1.+close_up*.10*ripples);
	vec3 road=mix(vec3(.328,.142,.056),dust,.15+.85*fresh);
	if(alpine){
		float moss=smoothstep(.17,.78,wide+.16*medium);
		vec3 rock=mix(vec3(.085,.134,.167),vec3(.26,.365,.371),medium);
		vec3 grass=mix(vec3(.026,.134,.113),vec3(.128,.34,.146),moss);
		sand=mix(rock,grass,smoothstep(7.2,10.9,d+1.95*wide)*(.61+.39*moss));
		road=mix(vec3(.108,.166,.183),vec3(.366,.393,.335),fresh);
		road*=.72+.34*wide+.18*medium;
	}
	if(d<8.5){
		float row=a+.49*sin(s*.15)+.24*sin(s*.29);
		float grooves=tire_cut(vec2(row,s),.94,27.);
		grooves+=.9*tire_cut(vec2(row+3.57,s),.87,20.);
		grooves+=.78*tire_cut(vec2(row-3.6+.32*sin(s*.17),s),.86,31.);
		road*=1.-grooves*(.92-.71*fresh);
		road*=1.+(.16*grain_noise(vec2(a*8.,s*.34))-.08)*(1.-fresh);
		float band=1.-smoothstep(.067,.135,abs(d-6.38));
		road=mix(road,vec3(.98,.85,.52),.72*band*step(1.45,mod(s,4.)));
		if(abs(s-18.)<.925 && d<6.44){
			float square=mod(floor((s-17.08)/.46)+floor((a+6.44)/.46),2.);
			road=mix(vec3(.045,.039,.032),vec3(.94,.86,.65),square);
		}
		// Paint the survey mesh directly. The tips point uphill, and
		// the final band follows the lip even on the cambered approach.
		vec4 ahead=jump_lips-vec4(s);
		float run=ahead.x>=0.?ahead.x:(ahead.y>=0.?ahead.y:(ahead.z>=0.?ahead.z:ahead.w));
		if(run>=0. && run<(alpine?22.:11.) && along_footprint<5.){
			float side=abs(a);
			float stripe=(alpine?mod(run,11.):run)-.56*side;
			float line=min(min(abs(stripe-1.8),abs(stripe-4.35)),abs(stripe-6.9));
			float feather=clamp(.45*along_footprint,.025,.32);
			float fill=1.-smoothstep(3.35,3.55,side);
			float wear=.84-.41*fine+.12*wide;
			vec3 white=alpine?vec3(.85,1.,1.):vec3(1.,.9,.65);
			vec3 amber=alpine?vec3(.012,.96,.81):vec3(1.,.42,.035);
			if(alpine){
				wear=.96-.21*fine;
				float rail=1.-smoothstep(.3,.38,abs(side-5.25));
				road=mix(road,mod(run-.48*side,2.)<1.?amber:white,rail*wear);
			}
			float rim=1.-smoothstep(.56-feather,.56+feather,line);
			float ink=1.-smoothstep(.33-feather,.33+feather,line);
			road=mix(road,vec3(.032,.048,.065),fill*rim*wear);
			road=mix(road,stripe<3.?amber:white,fill*ink*wear);
			if(side<6.2 && run<.58) road=mix(road,mod(floor(2.*a),2.)<1.?amber:vec3(.026),wear);
		}
	}
	vec3 ground=mix(road,sand,edge);
	ground=mix(ground,ground*vec3(.38,.55,.45),shore);
	float gravel=1.-.24*smoothstep(.83,1.,fine)*close_up;
	ground*=gravel*(.77+.25*fine+.16*medium);
	ALBEDO=ground;
	ROUGHNESS=mix(.92,.61,shore);
}
"""

const FORD_SHADER := """
shader_type spatial;
varying vec2 point;
void vertex(){
	point=VERTEX.xz;
}
void fragment(){
	float t=TIME*.84;
	float x=point.x;
	float z=point.y;
	float slant=sin(x*.91+sin(z*1.9+t)+t*1.23);
	vec2 p=vec2(x+.16*slant,z+.13*cos(x*2.2+t));
	float wave=sin(p.y*16.+t*2.+slant)*cos(p.x*4.8-t*.54);
	float cross_wave=sin(p.x*12.4-p.y*9.1+t*1.6)*cos(p.y*7.+t);
	float ripple=wave*.59+cross_wave*.41;
	float light=sin(p.x*6.6+p.y*3.8-t)*sin(p.x*1.2-p.y*7.2+t*.9);
	float rim=1.-smoothstep(.0,.063,UV.x+.018*ripple);
	float deep=smoothstep(.035,.44,UV.x+.024*slant);
	vec3 tint=mix(vec3(.074,.578,.592),vec3(.008,.21,.32),deep);
	tint+=vec3(.012,.044,.057)*(ripple+light*.5);
	float crest=smoothstep(.59,.90,ripple+.21*light);
	vec3 foam=vec3(.70,.93,.87);
	tint=mix(tint,foam,rim*(.54+.26*slant));
	ALBEDO=tint+crest*foam*.55;
	ROUGHNESS=.24;
	SPECULAR=.48;
}
"""
var bold:=SystemFont.new()
var field:OchreField

func _layer(label:String,points:PackedVector3Array,normal:PackedVector3Array,
	uv:PackedVector2Array,uv2:PackedVector2Array,index:PackedInt32Array,code:String) -> void:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normal
	arrays[Mesh.ARRAY_TEX_UV]=uv
	if not uv2.is_empty(): arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_INDEX]=index
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=code
	if not uv2.is_empty():
		var lips:=field.jumps
		mat.set_shader_parameter("jump_lips",Vector4(lips[0].x,lips[1].x,lips[2].x,lips[3].x if field.stunt else -1.))
		mat.set_shader_parameter("alpine",field.stunt)
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.name=label
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _ground() -> void:
	var points:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var detail:=PackedVector2Array()
	var index:=PackedInt32Array()
	var wet_points:=PackedVector3Array()
	var wet_norm:=PackedVector3Array()
	var wet_depth:=PackedVector2Array()
	var wet_index:=PackedInt32Array()
	var w:=field.size.x
	var h:=field.size.y
	var pond_edge:=8.29 if field.stunt else POND_EDGE
	points.resize(w*h)
	normal.resize(w*h)
	detail.resize(w*h)
	index.resize((w-1)*(h-1)*6)
	var water_levels:=PackedFloat32Array()
	for i in 4: water_levels.append(OchreField.BASIN[i]+OchreField.DEPTH[i])
	var data:=field.cells
	var uv:=field.road
	var stride:=4*w
	var k:=0
	for z in h:
		var wz:=field.origin.y+field.pitch*z
		for x in w:
			var id:=z*w+x
			var off:=4*id
			points[id]=Vector3(field.origin.x+field.pitch*x,data[off],wz)
			var sector:=clampi(int(uv[id].y*4./field.length_m),0,3)
			var level:=water_levels[sector]
			detail[id]=Vector2(data[off+1],level-data[off])
			if x>0 and x+1<w and z>0 and z+1<h:
				normal[id]=Vector3(data[off-4]-data[off+4],field.pitch*2.,data[off-stride]-data[off+stride]).normalized()
			else: normal[id]=Y
			if x==0 or z==0: continue
			index[k]=id-w-1
			index[k+1]=id-w
			index[k+2]=id
			index[k+3]=id-w-1
			index[k+4]=id
			index[k+5]=id-1
			k+=6
			if maxf(maxf(data[off+2],data[off-2]),maxf(data[off-stride+2],data[off-stride-2]))<=0.: continue
			# The wheel path belongs to the particle solver. Clip each
			# bank polygon at the fence, even where the grid runs diagonally.
			var n:=wet_points.size()
			var prev:=id-1
			var a:=absf(uv[prev].x)-pond_edge
			for j:int in [id-w-1,id-w,id,id-1]:
				var q:=points[j]
				var b:=absf(uv[j].x)-pond_edge
				if (a<0.)!=(b<0.):
					var rim:=points[prev].lerp(q,a/(a-b))
					wet_depth.append(Vector2(level-rim.y,0.))
					wet_points.append(Vector3(rim.x,level,rim.z))
					wet_norm.append(Y)
				if b>=0.:
					wet_depth.append(Vector2(level-q.y,0.))
					wet_points.append(Vector3(q.x,level,q.z))
					wet_norm.append(Y)
				prev=j
				a=b
			for j in range(n+2,wet_points.size()):
				wet_index.append(n)
				wet_index.append(j-1)
				wet_index.append(j)
	_layer("Wadi trail",points,normal,uv,detail,index,SAND_SHADER)
	_layer("Freshwater",wet_points,wet_norm,wet_depth,PackedVector2Array(),wet_index,FORD_SHADER)
	_panel(Vector3(0.,-6.,91.),X*740.,-Z*740.,Color("#346d68") if field.stunt else Color("#e6a558"))
	_model("Horizon")
	_put("Horizon",Vector3.ZERO)

# Ridged strata with erosion, a recessed waist and a projecting capstone.
func _mesa(style:int) -> void:
	var outline:=PackedVector3Array()
	var sides:=10+style
	var rock:=Color("#bc4f2b") if style%2 else Color("#a04329")
	var tone:=[rock.darkened(.24),rock,Color("#d16c3d"),rock.lightened(.08),rock.darkened(.17),
		Color("#97462d"),Color("#be633d"),Color("#c4542f"),rock.darkened(.22),Color("#d57a4b"),Color("#ef9454")]
	if field.stunt:
		rock=Color("#486370") if style%2 else Color("#40505e")
		tone=[Color("#24464c"),rock,rock.lightened(.13),rock,rock.darkened(.18),
			rock,rock.lightened(.14),rock.lightened(.25),rock,Color("#426b66"),Color("#688c74")]
	var layers:=[Vector2(1.18,-.32),Vector2(1.,.06),Vector2(.80,.21),Vector2(.78,.26),Vector2(.69,.29),
		Vector2(.65,.57),Vector2(.68,.61),Vector2(.66,.66),Vector2(.58,.88),Vector2(.63,.91),Vector2(.62,.98),Vector2(.53,1.)]
	for i in sides:
		var a:=TAU*i/sides
		outline.append(Vector3(cos(a),0.,sin(a))*rng.randf_range(.81,1.05))
	var prev:=PackedVector3Array()
	var next:=PackedVector3Array()
	for j in layers.size():
		var tier:Vector2=layers[j]
		next.resize(sides)
		for k in sides:
			var y:=tier.y+.025*outline[k].x+.02*sin(k*2.2)+rng.randf_range(-.008,.008)
			next[k]=outline[k]*(tier.x+rng.randf_range(-.032,.032))+Y*y
		if j:
			for k in sides:
				var n:=(k+1)%sides
				var stone:Color=tone[j-1]
				_face(prev[n],next[n],next[k],prev[k],stone.darkened(rng.randf()*.08))
		prev=next.duplicate()
	for i in sides: _face(next[i],next[(i+1)%sides],Y,Y,Color("#6c9e70") if field.stunt else Color("#da8342"))
	_model("Red rock%d"%style)

func _desert_plants() -> void:
	_crown(Y*.17,Vector3(1.,.81,.82),Color("#b36139"))
	_model("Shale")
	for i in 18:
		var a:=X.rotated(Y,TAU*i/18.)
		var lateral:=a.cross(Y)
		var width:=rng.randf_range(.043,.093)
		var tip:=Y*rng.randf_range(.46,1.2)+a*rng.randf_range(.12,.6)
		var stem:=a*.12-Y*.07
		var side:=stem+lateral*width
		var col:=Color("#408859").lerp(Color("#8baf42"),rng.randf())
		_face(stem,side,tip,tip,col)
		_face(side,stem,tip,tip,col)
		if i%4==0:
			_beam(tip*.32,tip+Y*.31,.014,.013,Color("#b7994f"),4)
			_beam(tip+Y*.31,tip+Y*.54,.047,.042,Color("#72462c"),4)
	_model("Reeds")
	for i in 12:
		var radial:=X.rotated(Y,TAU*i/12.)
		var u:=radial.cross(Y)
		var hue:=Color("#637046").lerp(Color("#d0a54f"),rng.randf())
		var base:=radial*.08-Y*.08
		var l:=base+Y*.24+radial*.21+u*.08
		var r:=l-u*.16
		var tip:=radial*rng.randf_range(.29,.58)+Y*rng.randf_range(.22,.76)
		_face(base,l,tip,r,hue)
		_face(base,r,tip,l,hue.darkened(.09))
	_model("Yucca")
	for i in 7:
		var n:=X.rotated(Y,TAU*i/7.)
		_crown(n*.34+Y*.29,Vector3(.5,.41,.44),Color("#6d9440"),5)
	_model("Bush")
	for j in 3:
		var axis:=Y.rotated(Z,float(j-1)*.32)
		var rise:=rng.randf_range(1.7,2.85)
		_beam(-Y*.24,axis*rise,.158,.104,Color("#47865c"),7)
		_crown(axis*rise,Vector3(.108,.166,.111),Color("#55945e"),6)
		_crown(axis*rise+Y*.19,Vector3(.076,.089,.082),Color("#de473b"),5)
	_model("Cactus")

func _place_rocks() -> void:
	for j in 4: _mesa(j)
	for i in 58:
		var direction:=X.rotated(Y,TAU*i/58.)
		var radius:=rng.randf_range(14.,51.)
		var height:=rng.randf_range(16.,64.)
		var p:=Vector3(0.,-5.,80.)+direction*rng.randf_range(246.,310.)
		_put("Red rock%d"%(i%4),p,rng.randf()*TAU,Vector3(radius,height,radius*.91))
	# Wind-carved spires at the far end of the starting straight.
	for spire:Vector4 in [Vector4(173.,-24.,19.,41.),Vector4(157.,-44.,15.,32.),
			Vector4(181.,3.,9.,28.),Vector4(108.,-39.,13.,16.),Vector4(50.,-27.,7.,9.),
			Vector4(129.,121.,12.,28.), Vector4(-140.,36.,21.,38.),Vector4(-35.,82.,18.,27.),
			Vector4(40.,78.,23.,24.),Vector4(-97.,117.,14.,17.),Vector4(160.,153.,29.,31.),
			Vector4(131.,197.,18.,18.),Vector4(-140.,-4.,26.,21.),Vector4(-186.,69.,20.,42.)]:
		var p:=Vector3(spire.x,0.,spire.y)
		var margin:float=route.closest(p).z-11.
		var r:=minf(spire.z,margin*.76)
		if r<3.: continue
		_put("Red rock%d"%rng.randi_range(0,3),p,rng.randf()*TAU,Vector3(r,spire.w,r*.9))
		for i in 4:
			var q:=p+X.rotated(Y,TAU*i/4.)*r*.86
			if route.closest(q).z>10.+r*.5:
				_put("Red rock%d"%i,q,rng.randf()*TAU,Vector3(r*.42,spire.w*rng.randf_range(.26,.77),r*.37))
	for i in 84:
		var s:float=rng.randf()*route.length_m
		var side:=1. if i%2 else -1.
		var p:Vector3=route.point(s,side*rng.randf_range(17.,37.))
		var width:=rng.randf_range(2.26,8.18)
		if route.closest(p).z<10.+width*1.4: continue
		p.y-=1.58
		_put("Red rock%d"%(i%4),p,rng.randf()*TAU,Vector3(width,width*rng.randf_range(.63,1.89),width))
	for i in 780:
		var s:float=rng.randf()*route.length_m
		var side:=1. if i%2 else -1.
		var p:Vector3=route.point(s,side*rng.randf_range(10.6,18.6))
		var r:=rng.randf_range(.24,1.3)
		_plant("Shale",p-Y*.16*r,r)
		for j in 3:
			var q:=p+Vector3(rng.randf()-.5,0.,rng.randf()-.5)*1.64
			q.y=field.sample(q.x,q.z).x-.05*r
			_plant("Shale",q,.31*r)
		if i%2==0:
			var q:=p+X*.54
			q.y=field.sample(q.x,q.z).x
			_plant("Yucca",q,rng.randf_range(.46,1.04))
		if i%7==0: _plant("Cactus",p,rng.randf_range(.51,1.22))

func _wetlands() -> void:
	for s in field.fords:
		for side:float in [-1.,1.]:
			for j in 17:
				var t:=s+rng.randf_range(-26.,27.)
				var p:Vector3=route.point(t,side*rng.randf_range(12.8,19.))
				if route.closest(p).z<13.4: continue
				var amount:=rng.randf_range(.69,1.38)
				_plant("Palm",p-Y*.33,amount)
				for n in 3:
					var q:Vector3=route.point(t+rng.randf_range(-1.,1.),side*rng.randf_range(11.5,16.))
					_plant("Bush",q,rng.randf_range(.76,1.55))
			for j in 115:
				var t:=s+rng.randf_range(-18.,18.)
				var p:Vector3=route.point(t,side*rng.randf_range(9.37,13.7))
				_plant("Reeds",p,rng.randf_range(.68,1.48))
	for offset in [-14.,5.,22.,34.,49.]:
		var p:Vector3=route.point(offset,14.78)
		_plant("Palm",p-Y*.24,rng.randf_range(.90,1.27))
		for j in 6:
			var point:Vector3=route.point(offset+float(j)-2.5,rng.randf_range(10.8,14.0))
			_plant("Bush",point,rng.randf_range(.8,1.12))

# The first channel runs along +X. Only the upper pool and the banks
# are static. The solver owns the sheet spilling onto the road below.
func _headwater() -> void:
	var lip:=Vector3(field.fords[0],OchreField.BASIN[0]+OchreField.DEPTH[0]+7.88,-7.3)
	_box(Vector3(0.,-5.3,-8.3),8.,10.,11.8,Color("#314555"))
	_box(Vector3(0.,-.31,-3.5),7.4,.62,7.,Color("#567983"))
	_box(Vector3(0.,-.68,-4.18),7.7,.44,6.88,Color("#3d5964"))
	for side:float in [-1.,1.]:
		_box(Vector3(side*3.71,.14,-3.85),.72,.6,7.1,Color("#638276"))
	for i in 19:
		var x:=(i-9)*.41
		var base:=Vector3(x,-10.,-2.85)
		_beam(base,base+Y*9.2,.73,rng.randf_range(.28,.53),Color("#506977").darkened(rng.randf()*.24),6)
	_model("Spillway")
	_put("Spillway",lip)
	# The water curls over the stone edge to the mouth of the live
	# particle source at Z = -7.0 and 8 metres above the lower pool.
	var pool:=PackedVector3Array([lip+Vector3(-3.4,.17,-7.),lip+Vector3(3.4,.17,-7.),
		lip+Vector3(3.1,.12,.31),lip+Vector3(-3.1,.12,.31)])
	var depth:=PackedVector2Array([Vector2(.38,0.),Vector2(.38,0.),Vector2(.04,0.),Vector2(.04,0.)])
	_layer("Upper pool",pool,PackedVector3Array([Y,Y,Y,Y]),depth,PackedVector2Array(),
		PackedInt32Array([0,1,2,0,2,3]),FORD_SHADER)
	for side:float in [-1.,1.]:
		for i in 7:
			var radius:=rng.randf_range(2.9,5.7)
			var height:=rng.randf_range(15.,22.)-i*1.37
			var bank:=Vector3(lip.x+side*(5.8+i*2.2),-4.8,-9.4-radius*1.19)
			_put("Red rock%d"%(i%4),bank,rng.randf()*TAU,Vector3(radius,height,radius))
			_plant("Spruce",bank+Y*(height-.43),rng.randf_range(.68,1.17))
	for i in 9:
		var cliff:=Vector3(lip.x+(i-4)*5.5,-4.8,-22.7)
		var height:=rng.randf_range(19.,38.)
		_put("Red rock%d"%(i%4),cliff,rng.randf()*TAU,Vector3(7.,height,8.))

func _skyline() -> void:
	# Broken ridgelines and glacial facets above the tree line.
	var foot:=PackedVector3Array()
	var snow:=PackedVector3Array()
	var peak:=Vector3(.14,1.,.13)
	for i in 14:
		var ridge:=X.rotated(Y,-TAU*i/14.)*rng.randf_range(.66,1.17)
		foot.append(ridge)
		snow.append(ridge.lerp(peak,rng.randf_range(.55,.81))*Vector3(.81,1.,.91))
	for i in 14:
		var j:=(i+1)%14
		_face(foot[j],snow[j],snow[i],foot[i],Color("#69859c").darkened(rng.randf()*.22))
		_face(snow[j],peak,peak,snow[i],Color("#f2fbff").darkened(rng.randf()*.14))
	_model("Alps")
	var center:=Vector3(85.,-8.,172.)
	# The outer corners are 218 m from centre. Keep even the broadest
	# mountain base (131 m x 1.17) behind the roadside cliffs.
	for i in 42:
		var p:=center+X.rotated(Y,TAU*i/42.)*rng.randf_range(397.,464.)
		var r:=rng.randf_range(86.,131.)
		_put("Alps",p,rng.randf()*TAU,Vector3(r,rng.randf_range(82.,173.),r*.83))
	for i in 8:
		var p:=center+X.rotated(Y,TAU*i/8.)*51.
		_put("Alps",p,rng.randf()*TAU,Vector3(78.,rng.randf_range(67.,118.),70.))

func _riverbank() -> void:
	# Gravel bars lie beyond the particle slabs, leaving the entire lower
	# pool clear for vehicles and the jet on the left of the first ford.
	for i in 19:
		var dir:=X.rotated(Y,TAU*i/19.)
		var start:=dir*.11-Y*.09
		var tip:=dir*rng.randf_range(.3,.88)+Y*rng.randf_range(.48,1.18)
		var edge:=dir.cross(Y)*.087
		var tint:=Color("#348167").lerp(Color("#b5d75c"),rng.randf())
		_face(start-edge,start+edge,tip,tip,tint)
		_face(start+edge,start-edge,tip,tip,tint)
	_model("Sedge")
	for station in field.fords:
		for side:float in [-1.,1.]:
			if station==field.fords[0] and side<0.: continue
			for i in 53:
				var s:=station+rng.randf_range(-17.,17.)
				var d:=side*rng.randf_range(11.83,14.17)
				var p:Vector3=route.point(s,d)
				var width:=rng.randf_range(.39,1.24)
				_put("River stone",p,rng.randf()*TAU,Vector3(width,width*.91,width*.83))
				for j in 4:
					var q:Vector3=route.point(s+rng.randf_range(-1.3,1.3),d+side*rng.randf_range(0.,1.1))
					_plant("Sedge",q,rng.randf_range(.69,1.34))

func _alpine() -> void:
	_skyline()
	for j in 4: _mesa(j)
	_beam(-Y*.71,Y*3.82,.16,.085,Color("#4b4641"))
	_beam(Y*.81,Y*3.69,1.33,.025,Color("#124545"),9)
	_beam(Y*1.91,Y*4.76,1.08,.025,Color("#17605a"),8)
	_beam(Y*3.01,Y*5.56,.75,.025,Color("#247866"),7)
	_model("Spruce")
	_crown(Y*.21,Vector3(1.,.73,.86),Color("#526b72"))
	_model("River stone")
	_headwater()
	for i in 186:
		var s:float=rng.randf()*route.length_m
		var side:=1. if i%2 else -1.
		if side<0. and absf(s-field.fords[0])<22.: continue
		var r:=rng.randf_range(4.,12.)
		var p:Vector3=route.flat_point(s,side*rng.randf_range(14.+r*1.3,39.))
		var height:=rng.randf_range(13.,39.)+6.*cos(.047*s)
		_put("Red rock%d"%(i%4),p-Y*4.,rng.randf()*TAU,Vector3(r,height,r*.96))
	for i in 1120:
		var s:float=rng.randf()*route.length_m
		if absf(s-field.fords[0])<12.: continue
		var side:=1. if i%2 else -1.
		var p:Vector3=route.point(s,side*rng.randf_range(12.4,27.))
		_plant("Spruce",p-Y*.23,rng.randf_range(.52,1.97))
		var q:Vector3=route.point(s,side*rng.randf_range(10.3,16.8))
		_plant("River stone",q-Y*.16,rng.randf_range(.22,1.69))
	_riverbank()

func _word(b:Basis,center:Vector3,caption:String,height:float,col:Color) -> void:
	var signboard:=Label3D.new()
	signboard.font=bold
	signboard.text=caption
	signboard.transform=Transform3D(Basis(b.z,b.y,-b.x),center)
	signboard.font_size=96
	signboard.outline_size=0
	signboard.pixel_size=height/96.
	signboard.modulate=col
	signboard.shaded=false
	signboard.double_sided=false
	signboard.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	add_child(signboard)

func _arch(s:float,section:int) -> void:
	var key:="Finish%d"%section
	var main:=section==1
	var tint:=ORANGE if main else SKY_BLUE
	if field.stunt: tint=Color("#00eaaf") if main else Color("#28b3ec")
	var b:Basis=route.basis(s)
	var p:Vector3=route.point(s)
	# Boost can carry a car beyond the second landing slope.
	var clearance:=6. if field.stunt and section==2 else 0.
	p.y+=clearance
	for side:float in [-1.,1.]:
		var z:=side*8.54
		_box(Vector3(0.,2.48-clearance*.5,z),1.06,7.32+clearance,.79,BLACK)
		_box(Vector3(0.,.78,z),1.48,2.5,1.06,tint)
		for j in 8:
			_box(Vector3(0.,1.94+j*.43,z),1.1,.12,.84,BONE if j%2 else tint)
		for j in 3:
			var a:=Vector3(-.50,4.93,(6.10+.75*j)*side)
			var end:=a+Y*1.6+Z*.72*side
			var u:=Vector3(0.,-.105,.29)
			var v:=(end-a)*.5
			if u.cross(v).x>0.: u=-u
			_panel((a+end)*.5,u,v,YELLOW if j==0 else tint)
		_beam(Vector3(.04,3.84,z),Vector3(.04,5.69,z*.71),.16,.16,BLACK,6)
	_box(Y*5.77,.93,1.64,17.95,BLACK)
	_box(Y*6.67,1.,.15,18.04,tint)
	_box(Y*4.90,.99,.12,18.04,tint)
	for i in 5:
		_box(Vector3(0.,4.68,(i-2)*.67),.69,.39,.61,BLACK)
		_box(Vector3(-.355,4.68,(i-2)*.67),.033,.22,.43,Color("#17f8ad"))
	for i in 24:
		var anchor:=Vector3(0.,7.06,(i-11.5)*.73)
		var tip:=anchor-Y*.56+X*.17
		_face(anchor-Z*.26,anchor+Z*.26,tip,tip,[ORANGE,YELLOW,BONE,SKY_BLUE][i%4])
		_face(anchor+Z*.26,anchor-Z*.26,tip,tip,[ORANGE,YELLOW,BONE,SKY_BLUE][i%4])
	_model(key)
	_put(key,p,atan2(-b.x.z,b.x.x))
	var title:="S K Y    /    F A L L S" if field.stunt else "O A S I S    /    R A L L Y"
	_word(b,p+Y*5.83-b.x*.518,title if main else "S E C T O R    0 %d"%section,1.11,BONE)

func _fixtures() -> void:
	# Tall signs stay outside the rails and leave the flight path open.
	var foot:=1.12 if field.stunt else 0.
	_box(Y*(1.6-foot*.5),.17,4.55+foot,.18,BLACK)
	_box(Y*2.68,.18,3.17,1.52,BLACK)
	_box(Y*4.28,.22,.18,1.56,SKY_BLUE if field.stunt else ORANGE)
	_box(Y*1.12,.22,.14,1.56,SKY_BLUE)
	for row in 3:
		for side:float in [-1.,1.]:
			var center:=Vector3(-.105,2.14+row*.73,side*.31)
			var highlight:=Color("#00ffcc") if field.stunt else YELLOW
			_panel(center,Z*.31-Y*side*.21,Y*.145,highlight if row==2 else BONE)
	_model("Jump boards")
	var size_factor:=1.42 if field.stunt else 1.
	for ramp:Vector4 in field.jumps:
		var b:Basis=route.basis(ramp.x)
		for side:float in [-1.,1.]:
			var p:Vector3=route.point(ramp.x,side*(9.42 if field.stunt else 9.14))
			if field.stunt:
				# The verge tapers away from the crown. Set the board
				# relative to the rail so the text stays above the posts.
				p.y=route.point(ramp.x,side*8.42).y
			_put("Jump boards",p,atan2(-b.x.z,b.x.x),Vector3.ONE*size_factor)
			_word(b,p+(Y*1.50-b.x*.112)*size_factor,"JUMP",.37*size_factor,BONE)
	for variant in 3:
		var color:Color=[ORANGE,SKY_BLUE,BLACK][variant]
		_box(Y*1.93,.078,4.44,.078,BLACK)
		_box(Vector3(0.,3.,.47),.067,2.6,.98,color)
		for i in 3:
			var center:=Vector3(0.,2.61+i*.37,.47)
			var delta:=Y*.19
			var d:=Z*.47
			_panel(center-X*.043,d+delta,Y*.093,BONE)
			_panel(center+X*.043,-d-delta,Y*.093,BONE)
		_box(Y*4.4,.08,.18,.08,YELLOW)
		_model("Wind banner%d"%variant)
	for side:float in [-1.,1.]:
		_box(Y*1.51,.12,1.32,2.21,BLACK)
		for j in range(-1,2):
			var m:=Y*1.51+Z*j*.62-X*.067
			for rise:float in [-1.,1.]:
				_panel(m+Y*.245*rise,Z*.133,Y*.245+Z*.148*rise*side,YELLOW)
		_box(Y*.61,.135,1.33,.16,BLACK)
		_model("Arrow%d"%int(side))
	_box(Y*.45,.14,1.34,.13,BLACK)
	_box(Y*1.05,.16,.35,.16,ORANGE)
	_box(Y*1.33,.17,.21,.17,BONE)
	_model("Course peg")

func _boundaries() -> void:
	var count:=ceili(route.length_m/3.63)
	for side:float in [-1.,1.]:
		for i in count:
			var s:float=route.length_m*i/count
			if field.stunt and absf(s+1.82-field.fords[0])<12.5: continue
			var q:Vector3=route.point(route.length_m*(i+1)/count,8.42*side)
			var p:Vector3=route.point(s,8.42*side)
			var dir:=(q-p).normalized()
			var curvature:float=route.turn(s)
			var strong:=curvature*side>(.012 if field.stunt else .022)
			var wet:=field.sample(p.x,p.z).z>.015
			var yaw:=atan2(-dir.z,dir.x)
			if not wet and (strong or s<54. or i%19<4):
				for h:float in [.41,.72]:
					_beam(p+Y*h,q+Y*h,.104,.104,BONE if h>.6 else BLACK,4)
				if i%2==0:
					_beam(p+Y*.31,q+Y*.31,.086,.086,ORANGE,4)
			else:
				_beam(p+Y*.62,q+Y*.62,.034,.034,ORANGE if i%2 else BONE,4)
			_put("Course peg",p,yaw)
			if strong and i%2==0:
				_put("Arrow%d"%int(side),p+route.right(s)*side*1.13+Y*.08,yaw-side*.53)
			elif s<67. and i%3==0 or i%13==0:
				_put("Wind banner%d"%(i/3%3),p+route.right(s)*side*.52,yaw-side*.84)
	_model("Safety rails")
	_put("Safety rails",Vector3.ZERO)
	_arch(18.,1)
	_arch(18.+route.length_m/3.,2)
	_arch(18.+route.length_m*2./3.,3)

func build(track) -> void:
	route=track
	field=track.field
	rng.seed=689736
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.roughness=.86
	bold.font_names=PackedStringArray(["Bahnschrift","Arial Black","Arial"])
	bold.font_weight=900
	_ground()
	if field.stunt:
		_alpine()
	else:
		_garden()
		_desert_plants()
		_place_rocks()
		_wetlands()
	_fixtures()
	_boundaries()
	_finish()
	field=null
	route=null
