extends "coast.gd"
## Reuse the static geometry batcher and date palms. This stage has its
## own terrain, art direction, timing gates and course furniture.
const OchreField = preload("res://game/desert_field.gd")
# Leave 4 cm for interpolation at bends so even clipped faces stay
# outside the 8.3 m strip occupied by simulated water.
const POND_EDGE := 8.34
const SKY_BLUE := Color("#04c7ce")
const ORANGE := Color("#ff562c")
const YELLOW := Color("#ffca3f")
const BLACK := Color("#142431")
const BONE := Color("#fff3ce")
const SAND_SHADER := """
shader_type spatial;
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
	float edge=smoothstep(5.5,7.2,d+wide*.74+medium*.52-.72);
	float shore=smoothstep(-.42,.08,water+.14*(medium-.5));
	vec3 sand=mix(vec3(.86,.39,.109),vec3(.99,.657,.27),.32+.65*wide);
	float ripples=cos(dot(p,vec2(8.,17.8))+medium*1.18+sin(p.x*1.41)+4.*wide);
	sand*=1.+ripples*close_up*.047;
	float fresh=smoothstep(.36,.98,sandy+.18*wide+.10*medium-.14);
	vec3 dust=sand*vec3(1.,.91,.68)*(1.+close_up*.10*ripples);
	vec3 road=mix(vec3(.328,.142,.056),dust,.15+.85*fresh);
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
			var a:=absf(uv[prev].x)-POND_EDGE
			for j:int in [id-w-1,id-w,id,id-1]:
				var q:=points[j]
				var b:=absf(uv[j].x)-POND_EDGE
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
	_panel(Vector3(0.,-6.,91.),X*740.,-Z*740.,Color("#e6a558"))
	_model("Horizon")
	_put("Horizon",Vector3.ZERO)

# Ridged strata with erosion, a recessed waist and a projecting capstone.
func _mesa(style:int) -> void:
	var outline:=PackedVector3Array()
	var sides:=10+style
	var rock:=Color("#bc4f2b") if style%2 else Color("#a04329")
	var tone:=[rock.darkened(.24),rock,Color("#d16c3d"),rock.lightened(.08),rock.darkened(.17),
		Color("#97462d"),Color("#be633d"),Color("#c4542f"),rock.darkened(.22),Color("#d57a4b"),Color("#ef9454")]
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
	for i in sides: _face(next[i],next[(i+1)%sides],Y,Y,Color("#da8342"))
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
	var b:Basis=route.basis(s)
	var p:Vector3=route.point(s)
	for side:float in [-1.,1.]:
		var z:=side*8.54
		_box(Vector3(0.,2.48,z),1.06,7.32,.79,BLACK)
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
	_word(b,p+Y*5.83-b.x*.518,"O A S I S    /    R A L L Y" if main else "S E C T O R    0 %d"%section,1.11,BONE)

func _fixtures() -> void:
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
			var q:Vector3=route.point(route.length_m*(i+1)/count,8.42*side)
			var p:Vector3=route.point(s,8.42*side)
			var dir:=(q-p).normalized()
			var curvature:float=route.turn(s)
			var strong:=curvature*side>.022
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
	_garden()
	_desert_plants()
	_place_rocks()
	_wetlands()
	_fixtures()
	_boundaries()
	_finish()
	field=null
	route=null
