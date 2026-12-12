extends Node3D
## The houses, boats and vegetation share reusable, flat-shaded geometry.
## Distances to the spline are checked before placing any roadside objects.
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const IVORY := Color("#fff1ca")
const TRIM := Color("#dfad77")
const INK := Color("#253c4c")
const TERRACOTTA := Color("#c64f32")
const TILE := Color("#e97844")
const WALLS := [Color("#ffe1a1"),Color("#f7b197"),Color("#b5dac1"),Color("#efbb75"),Color("#fff1cf"),Color("#e69477")]
const SHUTTERS := [Color("#267874"),Color("#33618a"),Color("#486d65")]
var rng := RandomNumberGenerator.new()
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tints := PackedColorArray()
var indices := PackedInt32Array()
var models := {}
var placements := {}
var paint := StandardMaterial3D.new()
var route

func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color) -> void:
	var n:=(d-a).cross(b-a).normalized()
	var i:=vertices.size()
	vertices.append_array(PackedVector3Array([a,b,c,d]))
	for j in 4:
		normals.append(n)
		tints.append(tint)
	indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))

func _panel(p:Vector3,u:Vector3,v:Vector3,tint:Color) -> void:
	_face(p-u-v,p-u+v,p+u+v,p+u-v,tint)

func _box(p:Vector3,w:float,h:float,d:float,tint:Color) -> void:
	var x:=X*w*.5
	var y:=Y*h*.5
	var z:=Z*d*.5
	_panel(p+z,x,y,tint)
	_panel(p-z,-x,y,tint)
	_panel(p+x,-z,y,tint)
	_panel(p-x,z,y,tint)
	_panel(p+y,x,-z,tint)
	_panel(p-y,x,z,tint)

func _beam(a:Vector3,b:Vector3,r:float,top:float,color:Color,sides:=7) -> void:
	var axis:=(b-a).normalized()
	var x:=axis.cross(X if absf(axis.x)<.85 else Z).normalized()
	var z:=x.cross(axis)
	var prev:=x
	if sides==4:
		x=x.rotated(axis,PI*.25)
		z=x.cross(axis)
		prev=x
	for i in range(1,sides+1):
		var angle:=TAU*i/sides
		var v:=cos(angle)*x+sin(angle)*z
		_face(a+v*r,b+v*top,b+prev*top,a+prev*r,color)
		if top>0.: _face(b,b+prev*top,b+v*top,b+v*top,color)
		prev=v

func _model(key:String) -> void:
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_COLOR]=tints
	data[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,paint)
	models[key]=mesh
	placements[key]=[]
	vertices.clear()
	normals.clear()
	tints.clear()
	indices.clear()

func _put(key:String,p:Vector3,yaw:=0.,scale_xyz:=Vector3.ONE) -> void:
	placements[key].append(Transform3D(Basis(Y,yaw)*Basis.from_scale(scale_xyz),p))

func _plant(key:String,p:Vector3,size:=1.) -> void:
	_put(key,p,rng.randf()*TAU,Vector3.ONE*size)

func _finish() -> void:
	for key:String in models:
		var items:Array=placements[key]
		if items.is_empty(): continue
		var group:=MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.mesh=models[key]
		group.instance_count=items.size()
		for i in items.size(): group.set_instance_transform(i,items[i])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=group
		node.name=key
		if key in ["Alps","Sail","Surf","Island","Paving"]:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	placements.clear()
	models.clear()

func _house(style:int) -> void:
	var floors:=2+style%3
	var h:=floors*2.72+.45
	var color:Color=WALLS[style]
	var shutter:Color=SHUTTERS[(style+style/3)%3]
	var stripe:Color=[Color("#ce4435"),Color("#217d76"),Color("#d99b35")][style%3]
	_box(Y*(h*.5-.22),8.,h+.44,7.,color)
	_box(Y*.36,8.1,.93,7.1,color.darkened(.17))
	_box(Y*(h-.34),8.2,.19,7.2,IVORY)
	_box(Y*h,8.64,.22,7.64,TERRACOTTA.darkened(.26))
	for side:float in [-1.,1.]:
		var edge:=Z*3.82*side+Y*(h+.09)
		var ridge:=Y*(h+1.54)
		_panel((edge+ridge)*.5,X*3.15*side,(ridge-edge)*.5,TILE)
		var outside:=X*4.32*side+Y*(h+.09)
		_face(outside-Z*side*3.82,outside+Z*side*3.82,ridge+X*side*3.15,ridge+X*side*3.15,TERRACOTTA)
		for a:float in [-1.,1.]:
			var inner:=edge-X*3.15*side*a
			var outer:=edge-X*4.32*side*a
			var gable:=ridge-X*3.15*side*a
			if a>0.: _face(inner,outer,gable,gable,TILE)
			else: _face(inner,gable,outer,outer,TILE)
		for row in range(1,6):
			_panel(edge.lerp(ridge,row/6.),X*3.12*side,(ridge-edge)*.013,TERRACOTTA)
	_box(Y*(h+1.56),6.48,.16,.24,TERRACOTTA)
	_box(Vector3(-2.4,h+1.3,.85),.63,2.,.68,color)
	_box(Vector3(-2.4,h+2.29,.85),.93,.25,.98,TERRACOTTA)
	for i in 4:
		var n:=Z.rotated(Y,PI*.5*i)
		var u:=X.rotated(Y,PI*.5*i)
		var center:=n*(3.5 if i%2==0 else 4.)
		for floor_id in floors:
			for col in range(-1,2):
				var base:=center+u*col*(2.50 if i%2==0 else 2.16)+Y*(1.54+floor_id*2.72)
				if floor_id==0 and col==0:
					_panel(base+n*.07,u*.89,Y*1.4,IVORY)
					_panel(base+n*.10-Y*.12,u*.70,Y*1.28,INK)
					_panel(base+n*.12-Y*.22,u*.57,Y*1.13,shutter)
					_panel(base+n*.14-Y*.25,u*.025,Y*1.12,INK)
					continue
				_panel(base+n*.06,u*.56,Y*.91,IVORY)
				_panel(base+n*.08,u*.45,Y*.80,INK)
				_panel(base+n*.09+Y*.28,u*.43,Y*.46,INK.lightened(.19))
				_panel(base+n*.10,u*.033,Y*.79,IVORY)
				_panel(base+n*.11+Y*.18,u*.44,Y*.032,IVORY)
				for side:float in [-1.,1.]:
					var p:=base+n*.08+u*.76*side
					_panel(p,u*.19,Y*.8,shutter)
					for l in range(-1,2): _panel(p+n*.02+Y*l*.54,u*.17,Y*.028,shutter.darkened(.35))
				_panel(base+n*.14-Y*.9,u*.68,Y*.08,IVORY)
				if col==0 and floor_id==1:
					_box(base+n*.41-Y*.99,2.35 if i%2==0 else .92,.17,.92 if i%2==0 else 2.35,IVORY)
					_panel(base+n*.86-Y*.17,u*1.12,Y*.055,INK)
					for l in range(-6,7): _panel(base+n*.86+u*.18*l-Y*.55,u*.02,Y*.36,INK)
					_panel(base+n*.9-Y*.65+u*.54,u*.33,Y*.16,TERRACOTTA)
					_panel(base+n*.93-Y*.4+u*.53,u*.38,Y*.11,Color("#cf2461"))
		if i%2==0:
			for j in 16:
				var a:=center+Y*2.9+u*(j-7.5)*.40
				var b:=a+n*1.22-Y*.39
				var cloth:=stripe if j%2==0 else IVORY
				_panel((a+b)*.5,u*.20,(a-b)*.5,cloth)
				_panel(b-Y*.115,u*.20,Y*.115,cloth)
	_model("Villa%d"%style)

func _tower() -> void:
	var ochre:=Color("#efb475")
	_box(Y*8.,4.8,17.,4.8,ochre)
	for f:float in [1.,9.8,14.8,16.3,20.5]:
		_box(Y*f,5.18,.29,5.18,IVORY)
	for side:float in [-1.,1.]:
		for end:float in [-1.,1.]:
			_box(Vector3(2.08*side,10.,2.08*end),.74,20.55,.74,IVORY)
	_box(Y*18.5,3.45,4.,3.45,INK)
	_box(Y*20.85,5.6,.35,5.6,TERRACOTTA)
	_beam(Y*21.,Y*25.1,3.95,.06,Color("#438778"),4)
	_beam(Y*25.,Y*26.3,.08,.08,TRIM)
	for i in 4:
		var n:=Z.rotated(Y,PI*.5*i)
		var right:=Y.cross(n)
		var p:=Y*12.34+n*2.43
		_beam(p,p+n*.1,1.63,1.63,INK,24)
		_beam(p+n*.1,p+n*.15,1.45,1.45,IVORY,24)
		for mark in 12:
			var d:=Y.rotated(n,TAU*mark/12.)
			_panel(p+n*.2+d*1.18,d.cross(n)*.05,d*.15,INK)
		for hand:float in [-1.,1.32]:
			var v:=Y.rotated(n,hand)*(.44 if hand<0. else .32)
			_panel(p+n*.23+v,v.cross(n)*.15,v,INK)
		for level in 3:
			_panel(n*2.45+Y*(2.8+level*2.7),right*.29,Y*.87,INK)
	_model("Campanile")

func _lighthouse() -> void:
	var red:=Color("#cb4029")
	_beam(Y*-1.,Y*1.5,2.9,2.4,INK,14)
	for level in 5:
		_beam(Y*(1.5+level*2.4),Y*(3.9+level*2.4),2.4-.19*level,2.21-.19*level,IVORY if level%2==0 else red,14)
	_beam(Y*13.5,Y*13.9,2.18,2.18,INK,14)
	_beam(Y*13.9,Y*15.8,1.22,1.22,Color("#f7c766"),12)
	_beam(Y*15.8,Y*17.2,1.79,.23,red,12)
	for i in 12:
		var n:=X.rotated(Y,i*TAU/12.)
		_beam(Y*13.9+n*2.,Y*14.86+n*2.,.04,.04,INK,4)
		_beam(Y*13.9+n*1.22,Y*15.8+n*1.22,.09,.09,INK,4)
		_beam(Y*14.86+n*2.,Y*14.86+n.rotated(Y,TAU/12.)*2.,.06,.06,INK,4)
	_beam(Y*16.,Y*18.6,.055,.055,INK,5)
	_model("Faro")

# Irregular facets with a broad base and a separate lit crown. The same
# template covers the harbour boulders, distant mountains and foliage.
func _crown(p:Vector3,r:Vector3,col:Color,count:=8) -> void:
	var low:=PackedVector3Array()
	var high:=PackedVector3Array()
	for i in count:
		var a:=TAU*float(i)/count
		var axis:=Vector3(cos(a)*r.x,0.,sin(a)*r.z)
		low.append(p+axis*rng.randf_range(.8,1.15)+Y*r.y*rng.randf_range(-.38,.08))
		high.append(p+axis*rng.randf_range(.50,.78)+Y*r.y*rng.randf_range(.36,.77))
	var tip:=p+Vector3(.07*r.x,r.y,-.13*r.z)
	for i in count:
		var j:=(i+1)%count
		var c:=col.darkened(rng.randf()*.13)
		_face(low[j],high[j],high[i],low[i],c)
		_face(high[i],high[j],tip,tip,col.lightened(rng.randf()*.075))
		_face(low[i],p-r.y*Y,low[j],low[j],c.darkened(.12))

func _garden() -> void:
	var bark:=Color("#94613c")
	var leaf:=Color("#438653")
	_beam(-Y*.25,Y*1.2,.23,.15,bark)
	_crown(Y*2.45,Vector3(1.04,2.2,.99),Color("#315d43"))
	_crown(Y*4.,Vector3(.94,2.8,.91),Color("#397345"))
	_crown(Y*5.9,Vector3(.58,2.,.60),leaf)
	_model("Cypress")
	_beam(-Y*.32,Y*4.8,.34,.19,bark)
	for i in 4:
		var p:=Y*5.36+Z.rotated(Y,TAU*i/4.)*1.69
		_beam(Y*3.45,p,.14,.09,bark,5)
		_crown(p,Vector3(2.45,1.86,2.42),Color("#669646"))
	_crown(Y*6.63,Vector3(2.85,1.52,2.84),Color("#87a245"))
	_model("Stone pine")
	for i in 6:
		var p:=X.rotated(Y,TAU*i/6.)*.59
		_crown(p+Y*.5,Vector3(.83,.81,.84),Color("#5a923d"),6)
		for j in 3:
			var q:=p*1.73+Y*rng.randf_range(.74,1.22)+Vector3(rng.randf()*.25,0.,rng.randf()*.25)
			_crown(q,Vector3(.33,.24,.26),Color("#e9526a"),5)
	_model("Oleander")
	var trunk:=Y*8.42+X*.63
	for j in 14:
		var a:=float(j)/14.
		var b:=float(j+1)/14.
		_beam(trunk*a-Y*.16+sin(PI*a)*X*.45,trunk*b+sin(PI*b)*X*.45,.26-.087*a,.205-.095*b,
			bark.lightened(a*.15),7)
	for i in 13:
		var radial:=X.rotated(Y,i*2.40)
		var across:=Y.cross(radial)
		var drop:=rng.randf_range(-2.8,.2) if i<9 else rng.randf_range(.7,1.7)
		var span:=rng.randf_range(2.75,4.45) if i<9 else 2.85
		var green:=leaf.lightened(.036*i)
		for k in 9:
			var a:=k/9.
			var b:=(k+1)/9.
			var p:=trunk+radial*a*span+Y*(sin(a*PI)*1.37+drop*a)
			var q:=trunk+radial*b*span+Y*(sin(b*PI)*1.37+drop*b)
			for sign_side:float in [-1.,1.]:
				var offset:=across*sign_side-Y*.56+radial*.55
				var pa:=p+offset*(.035+sin(PI*a)*.60)
				var pb:=q+offset*(.035+sin(PI*b)*.53)
				var c:=green if sign_side>0. else green.darkened(.21)
				_face(p,pa,pb,q,c)
				_face(q,pb,pa,p,c)
	_model("Palm")
	_crown(Y*.1,Vector3(1.34,1.12,1.05),Color("#a59376"))
	_model("Breakwater")
	_crown(Vector3.ZERO,Vector3.ONE,Color("#92a254"),12)
	_model("Hill")
	_crown(Vector3.ZERO,Vector3.ONE,Color("#5f8490"),14)
	_model("Alps")
	_crown(Vector3.ZERO,Vector3.ONE,Color("#78a4b6"),16)
	_model("Island")

const SEA_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
varying vec3 world;
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec2 p=world.xz;
	float t=TIME*1.03;
	float shore=clamp((-world.z-15.0)/126.0,0.,1.);
	float lines=sin(p.x*.41+sin(p.y*.2)+t*.38)*.28+sin(p.y*1.7+sin(.38*p.x+t)+.6*t)*.24;
	float ripple=sin(p.y*6.7+t+1.6*lines+sin(p.x*.8-t*.7));
	float ripple2=sin(p.x*1.43+sin(p.y*3.4+t));
	float chop=smoothstep(.80,.98,ripple*.58+ripple2*.42);
	float eye_distance=length(CAMERA_POSITION_WORLD-world);
	float distance_fade=1.-smoothstep(52.,166.,eye_distance);
	vec3 tint=mix(vec3(.012,.52,.54),vec3(.015,.175,.45),pow(shore,.66));
	tint+=vec3(.01,.042,.036)*lines*distance_fade;
	tint+=vec3(.25,.39,.44)*chop*distance_fade;
	ALBEDO=tint;
	ROUGHNESS=.36;
	SPECULAR=.42;
}
"""

func _water(front:float) -> void:
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(2300.,2300.)
	var sea:=ShaderMaterial.new()
	sea.shader=Shader.new()
	sea.shader.code=SEA_SHADER
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=sea
	node.position=Vector3(0.,-1.29,0.)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.name="Gulf"
	add_child(node)
	var boat:=Color("#205474")
	_box(Y*.14,1.96,.77,6.45,IVORY)
	_box(Y*.49,2.03,.24,6.58,boat)
	_box(Y*.89+Z*.65,1.52,.64,2.11,IVORY)
	_beam(Y*.54,Y*9.16,.058,.058,INK,6)
	for side:float in [-1.,1.]:
		var a:=Y*1.7
		var b:=Y*(8.92 if side>0 else 7.46)
		var c:=Y*1.49+Z*3.15*side
		var cloth:=Color("#fffae8") if side>0. else IVORY
		_face(a,b,c,c,cloth)
		_face(c,b,a,a,cloth)
		var high:=b.lerp(c,.27)
		var low:=b.lerp(c,.34)
		var top:=b.lerp(a,.27)
		var base:=b.lerp(a,.34)
		for sign_side:float in [-1.,1.]:
			var n:=X*.026*sign_side
			_face(top+n,high+n,low+n,base+n,Color("#e15735"))
			_face(top+n,base+n,low+n,high+n,Color("#e15735"))
	_model("Sail")
	for i in 18:
		var z:=front-rng.randf_range(26.,165.)
		_plant("Sail",Vector3(rng.randf_range(-265.,280.),-1.29,z),rng.randf_range(.65,1.52))
	_put("Sail",Vector3(33.,-1.29,front-17.),.27,Vector3.ONE*.98)
	_put("Sail",Vector3(123.,-1.29,front-28.),-.49,Vector3.ONE*1.63)

func _shore(front:float) -> void:
	_panel(Vector3(0.,-.12,front+310.),X*630.,-Z*310.,Color("#a4b264"))
	_panel(Vector3(0.,-.102,front+4.5),X*232.,-Z*4.5,Color("#d5c7a2"))
	_panel(Vector3(0.,-2.08,front),X*-630.,Y*1.96,Color("#a78969"))
	_model("Paving")
	_put("Paving",Vector3.ZERO)
	for i in range(-98,99):
		var x:=float(i)*2.4
		var size:=rng.randf_range(.82,1.63)
		var z:=front-rng.randf_range(.28,1.27)
		_plant("Breakwater",Vector3(x,-1.22,z),size)
		var a:=Vector3(x,-1.248,z-1.95)
		_panel(a,X*1.77,-Z*rng.randf_range(.16,.57),Color("#cbfff4"))
		_panel(a+Vector3(.7,.004,-1.21),X*.75,-Z*.091,Color("#b4efed"))
	_model("Surf")
	_put("Surf",Vector3.ZERO)
	var faro:=Vector3(78.,.45,front-10.3)
	for j in 15:
		var radial:=X.rotated(Y,TAU*float(j)/15.)
		_plant("Breakwater",faro+radial*4.0-Y*1.61,rng.randf_range(1.5,2.5))
	_put("Breakwater",faro-Y*2.1,.5,Vector3(5.4,3.05,5.4))
	_put("Faro",faro)
	for j in range(1,10):
		_plant("Breakwater",faro+Z*j-Y*1.48,rng.randf_range(1.29,2.))

var sites:=PackedVector3Array()

func _space(p:Vector3,radius:float) -> bool:
	if route.closest(p).z<radius+9.1: return false
	for site in sites:
		var dx:=p.x-site.x
		var dz:=p.z-site.z
		if dx*dx+dz*dz<(radius+site.y)*(radius+site.y): return false
	sites.append(Vector3(p.x,radius,p.z))
	return true

func _village(front:float) -> void:
	var bell:=Vector3(56.,0.,23.5)
	_put("Campanile",bell)
	sites.append(Vector3(bell.x,4.7,bell.z))
	_put("Villa4",bell+Z*9.,0.,Vector3(1.36,1.43,1.79))
	sites.append(Vector3(bell.x,6.9,bell.z+9.))
	# Follow the road where the seafront shops get their striped shades.
	# There are deliberate gaps for views of the hills and bell tower.
	var count:=floori(route.length_m/11.05)
	for sign_side:float in [1.,-1.]:
		for i in count:
			var s:float=route.length_m*i/count
			var tangent:Vector3=route.tangent(s)
			var xz:Vector3=route.point(s)
			var shop:=sign_side>0. and xz.z<6.
			var galleria:=(s>184. and s<258.) or (s>423. and s<538.)
			if not shop and not galleria and rng.randf()<.64: continue
			var jitter:=rng.randf_range(-.28,.32)
			var p:Vector3=route.point(s,sign_side*(16.35+jitter))
			if p.z<front+6. or not _space(p,5.55): continue
			var yaw:=atan2(-tangent.z,tangent.x)
			var style:=posmod(i*5+2,6)
			_put("Villa%d"%style,p,yaw,Vector3(1.,rng.randf_range(.94,1.13),1.))
			var porch:Vector3=route.point(s,sign_side*10.96)
			_plant("Oleander",porch+tangent*3.32,rng.randf_range(.69,1.))
	# Taller inland rows behind the shops are interspersed with orchards.
	for x in range(-184,191,13):
		for z in range(7,233,13):
			var p:=Vector3(x+rng.randf_range(-.85,.85),0.,z+rng.randf_range(-.85,.85))
			var square:=Vector2(p.x-52.,p.z-39.).length()<54.
			var old_town:=Vector2(p.x+121.,p.z-138.).length()<63.
			var lane:=Vector2(p.x-133.,p.z-163.).length()<57.
			if not (square or old_town or lane) or rng.randf()>.74: continue
			if not _space(p,6.14): continue
			var style:=rng.randi_range(0,5)
			_put("Villa%d"%style,p,rng.randf_range(-.12,.12),Vector3(1.08,rng.randf_range(1.,1.69),1.))

func _orchards() -> void:
	# The promenade alternates date palms, low oleanders and open water.
	for x in [-87.,-72.,-50.,-28.,-10.,13.,35.,63.,92.]:
		var p:=Vector3(x,-.1,-14.3)
		_plant("Palm",p,rng.randf_range(.84,1.04))
		_plant("Oleander",p+Z*2.3,.65)
	var length_m:float=route.length_m
	for distance in range(0,int(length_m),4):
		for sign_side:float in [-1.,1.]:
			var xz:Vector3=route.point(distance)
			if xz.z<6. and sign_side<0.: continue
			var p:Vector3=route.point(distance,sign_side*rng.randf_range(10.73,11.56))
			if rng.randf()<.36 and p.z>-.5 and _space(p,1.17):
				_plant("Oleander",p,rng.randf_range(.57,.86))
			var q:Vector3=route.point(distance,sign_side*rng.randf_range(13.52,19.25))
			if q.z<0.: continue
			var palm:=xz.z<43. and rng.randf()>.58
			if palm and _space(q,4.8):
				_plant("Palm",q,rng.randf_range(.85,1.03))
			elif _space(q,1.64):
				_plant("Cypress",q,rng.randf_range(.79,1.55))
	for i in 340:
		var p:=Vector3(rng.randf_range(-210.,210.),0.,rng.randf_range(7.,249.))
		if _space(p,5.8):
			_plant("Stone pine",p,rng.randf_range(.78,1.4))
		elif _space(p,1.58):
			_plant("Cypress",p,rng.randf_range(.8,1.41))

func _horizon() -> void:
	for i in 36:
		var angle:=TAU*i/36.
		var dir:=Vector3(cos(angle),0.,sin(angle))
		var ridge:=Z*82.+dir*rng.randf_range(391.,471.)-Y*15.
		var elevation:=rng.randf_range(50.,116.)
		if dir.z<-.44: elevation*=.43
		if i!=28 and i!=29:
			_put("Island",ridge,rng.randf()*TAU,Vector3(125.,elevation,108.))
		if dir.z>-.44:
			_put("Alps",Z*84.+dir*311.-Y*20.,rng.randf()*TAU,Vector3(104.,elevation*.59,75.))
		if dir.z>-.18:
			_put("Hill",Z*82.+dir*250.-Y*7.,rng.randf()*TAU,Vector3(51.,rng.randf_range(28.,56.),65.))
	_put("Hill",Vector3(-23.,-3.,82.),.52,Vector3(54.,31.,39.))
	_put("Hill",Vector3(31.,-4.,91.),.18,Vector3(44.,21.,37.))
	_put("Hill",Vector3(-70.,-3.,49.),.27,Vector3(29.,13.,23.))
	_put("Hill",Vector3(43.,-7.,228.),.32,Vector3(65.,26.,31.))
	_put("Hill",Vector3(-135.,-2.,228.),.14,Vector3(46.,31.,32.))

func build(track) -> void:
	route=track
	rng.seed=770412
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.roughness=.87
	for i in 6: _house(i)
	_garden()
	_tower()
	_lighthouse()
	var front:=-16.
	for i in range(0,int(track.length_m),3):
		var p:Vector3=track.point(i)
		front=minf(front,p.z-10.1)
	_water(front)
	_shore(front)
	_horizon()
	_village(front)
	_orchards()
	_finish()
	route=null
