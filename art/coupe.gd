extends Node3D
## SC coupe and rally truck. Shared paint and glass shader, independently mounted body panels.
## Local X points ahead. The datum is the road between the two axles.

const Rig=preload("res://addons/somevoxel/gpu/resident/compound.gd")
# Front corners, bonnet, doors, rear corners and wing. Each pair is
# ordered -Z then +Z. These centres and extents are also the physics data.
const MOUNTS:=[
	Vector3(2.035,.447,-.478),Vector3(2.035,.447,.478),Vector3(1.63,.765,0.),
	Vector3(0.,.71,-.85),Vector3(0.,.71,.85),
	Vector3(-2.03,.55,-.616),Vector3(-2.03,.55,.616),Vector3(-1.97,.978,0.)]
const EXTENTS:=[
	Vector3(.215,.333,.48),Vector3(.215,.333,.48),Vector3(.554,.066,.626),
	Vector3(.92,.522,.226),Vector3(.92,.522,.226),
	Vector3(.215,.257,.35),Vector3(.215,.257,.35),Vector3(.162,.154,.977)]
const MASSES:=[5.8,5.8,11.4,16.5,16.5,5.6,5.6,4.1]
# The truck has a spare wheel and carrier in the final attachment slot.
const TRUCK_MOUNTS:=[
	Vector3(2.09,.837,-.508),Vector3(2.09,.837,.508),Vector3(1.445,1.163,0.),
	Vector3(.0,1.11,-.902),Vector3(.0,1.11,.902),
	Vector3(-2.078,.869,-.749),Vector3(-2.078,.869,.749),Vector3(-1.355,1.248,0.)]
const TRUCK_EXTENTS:=[
	Vector3(.162,.357,.508),Vector3(.162,.357,.508),Vector3(.678,.079,.658),
	Vector3(.655,.598,.175),Vector3(.655,.598,.175),
	Vector3(.16,.289,.27),Vector3(.16,.289,.27),Vector3(.534,.324,.545)]
const TRUCK_MASSES:=[9.1,9.1,14.8,21.2,21.2,8.6,8.6,31.7]
const AXLE:=1.32
const TRACK:=.82
const RADIUS:=.355
const ARCH:=.412
const DARK:=Color("#10121c")
const INK:=Color("#080b10")
const SLATE:=Color("#303642")
const STEEL:=Color("#718298")
const ALLOY:=Color("#d2dbe6")
const BRASS:=Color("#f0bc63")
const MILK:=Color("#fff3ce")
const GLASS:=Color("#112436")
const RED:=Color("#ff1910")
const AMBER:=Color("#ff9f12")
const ICE:=Color("#eafaff")
enum {MATTE, PAINT, ENAMEL, METAL, WINDOW, STOP, LENS, FIRE, TYRE, MARKER}

const Bodywork=preload("bodywork.gd")
const TREAD:=10
# Five-row vector lettering keeps the racing numbers crisp at close range.
const FONT:={
	"0":[14,17,17,17,14], "1":[4,12,4,4,14], "2":[30,1,14,16,31],
	"3":[30,1,14,1,30], "4":[18,18,31,2,2], "5":[31,16,30,1,30],
	"6":[15,16,30,17,14], "7":[31,1,2,4,8], "8":[14,17,14,17,14],
	"9":[14,17,15,1,30], "S":[15,16,14,1,30], "C":[15,16,16,16,15],
	"-":[0,0,14,0,0]
}
static var _finish:Shader
static var _afterglow:Shader
var _material:ShaderMaterial
var _jets:MultiMeshInstance3D
var _glow:ShaderMaterial
var _paint:Color
var _number:String
var _rolling:=false
var _offroad:=false
var _truck:=false
var _piece:=-1
var _panels:Array[MeshInstance3D]=[]
var _body:MeshInstance3D
var _sections:Array[Section]=[]
var _field:=PackedVector3Array()
var _damage:=PackedVector4Array()

class Section extends RefCounted:
	var p:=PackedVector3Array()
	var n:=PackedVector3Array()
	var t:=PackedVector2Array()
	var c:=PackedColorArray()

	func merge(src:Section) -> void:
		p.append_array(src.p)
		n.append_array(src.n)
		t.append_array(src.t)
		c.append_array(src.c)

	func bake() -> ArrayMesh:
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=p
		arrays[Mesh.ARRAY_NORMAL]=n
		arrays[Mesh.ARRAY_COLOR]=c
		arrays[Mesh.ARRAY_TEX_UV]=t
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

func _surface(section:Section,label:String) -> MeshInstance3D:
	var model:=MeshInstance3D.new()
	model.name=label
	model.mesh=section.bake()
	model.material_override=_material
	model.extra_cull_margin=.55
	add_child(model)
	return model

func build(paint:Color,number:int,truck:=false) -> void:
	_truck=truck
	for i in MOUNTS.size()+1: _sections.append(Section.new())
	_paint=paint
	_number="%02d"%posmod(number,100)
	if _truck:
		preload("rally_truck.gd").new().build(self)
	else:
		_box(Vector3(0.,.201,0.),Vector3(4.32,.13,1.45),INK)
		for side:float in [-1.,1.]:
			_shell(side)
			_greenhouse(side)
			_door(side)
		_tail()
		_nose()
		_roof()
		_mechanicals()
		_rolling=true
		for side:float in [-1.,1.]:
			for axle:float in [-AXLE,AXLE]: _wheel(axle,side)
		_rolling=false
	if _finish==null:
		_finish=Shader.new()
		_finish.code=Bodywork.FINISH
	_material=ShaderMaterial.new()
	_material.shader=_finish
	_material.set_shader_parameter("truck",_truck)
	_material.set_shader_parameter("offroad",_offroad)
	_field.resize(7)
	_damage.resize(8)
	_material.set_shader_parameter("columns",_field)
	_material.set_shader_parameter("damage",_damage)
	# Rivals continue to use one single draw. A structural instance will
	# split its mesh once, when the first live pose packet arrives.
	var all:=Section.new()
	for section in _sections: all.merge(section)
	_body=_surface(all,"RallyTruck" if _truck else "Coupe")

func set_offroad(enabled:bool) -> void:
	_offroad=enabled and not _truck
	if _material: _material.set_shader_parameter("offroad",_offroad)

func animate(distance:float,steer:float,braking:bool,boost:bool,crush:float,rear_distance:=INF) -> void:
	if not _material: return
	var radius:=.525 if _truck else (.405 if _offroad else RADIUS)
	if not is_finite(rear_distance): rear_distance=distance
	_material.set_shader_parameter("roll",Vector2(fposmod(distance/radius,TAU),fposmod(rear_distance/radius,TAU)))
	_material.set_shader_parameter("steering",steer)
	_material.set_shader_parameter("braking",braking)
	_material.set_shader_parameter("boost",boost)
	_material.set_shader_parameter("dent",clampf(crush,0.,.46))

func drift_fx(active:bool,charge:float,burst:float) -> void:
	if not _material: return
	if not _jets: _build_jets()
	if not active and burst<=0.:
		if _jets.visible:
			_jets.hide()
			_material.set_shader_parameter("drift",Vector2.ZERO)
		return
	var state:=Vector2(clampf(charge,.001,3.),maxf(0.,burst))
	_material.set_shader_parameter("drift",state)
	_glow.set_shader_parameter("drift",state)
	_glow.set_shader_parameter("crush",Vector2(_damage[5].x,_damage[6].x))
	_jets.show()

func _build_jets() -> void:
	if not _afterglow:
		_afterglow=Shader.new()
		_afterglow.code=Bodywork.AFTERGLOW
	_glow=ShaderMaterial.new()
	_glow.shader=_afterglow
	_glow.render_priority=2
	_glow.set_shader_parameter("truck",_truck)
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=QuadMesh.new()
	batch.instance_count=32
	for i in batch.instance_count: batch.set_instance_transform(i,Transform3D.IDENTITY)
	_jets=MultiMeshInstance3D.new()
	_jets.name="DriftJets"
	_jets.multimesh=batch
	_jets.material_override=_glow
	_jets.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jets.extra_cull_margin=6.
	_jets.hide()
	add_child(_jets)

func _separate() -> void:
	_body.mesh=_sections[0].bake()
	for i in MOUNTS.size():
		_panels.append(_surface(_sections[i+1],"Panel_%d"%i))
	_sections.clear()
	_material.set_shader_parameter("structural",true)

func apply_damage(rig:PackedFloat32Array) -> void:
	if rig.size()<Rig.WORDS or not _material: return
	if _panels.is_empty(): _separate()
	var j:=Rig.SUPPORT
	_material.set_shader_parameter("springs",Vector4(rig[j],rig[j+1],rig[j+2],rig[j+3]))
	for i in 7:
		j=Rig.NODE+i*4
		_field[i]=Vector3(rig[j],rig[j+28],rig[j+56])
	for i in 8:
		j=Rig.DAMAGE+i*4
		_damage[i]=Vector4(clampf(rig[j],0.,1.),smoothstep(15.,2350.,rig[j+1]),
			smoothstep(24.,420.,rig[j+2]),rig[j+3])
	_material.set_shader_parameter("columns",_field)
	_material.set_shader_parameter("damage",_damage)
	var mounts:=TRUCK_MOUNTS if _truck else MOUNTS
	for i in 8:
		j=Rig.PART+i*16
		var panel:=_panels[i]
		if rig[j+3]>0.:
			if not panel.top_level:
				# Freeze the damage field at release. Future impacts must
				# not modify a panel left on the other side of the circuit.
				var detached:ShaderMaterial=_material.duplicate()
				detached.set_shader_parameter("released",true)
				detached.set_shader_parameter("socket",mounts[i])
				panel.material_override=detached
				panel.top_level=true
			var p:=Vector3(rig[j],rig[j+1],rig[j+2])
			var q:=Quaternion(rig[j+4],rig[j+5],rig[j+6],rig[j+7]).normalized()
			panel.transform=Transform3D(Basis(q),p).translated_local(-mounts[i])
		elif panel.top_level:
			panel.top_level=false
			panel.transform=Transform3D.IDENTITY
			panel.material_override=_material

func _tri(a:Vector3,b:Vector3,c:Vector3,out:Vector3,color:Color,mat:=MATTE) -> void:
	var normal:=(b-a).cross(c-a)
	if normal.length_squared()<1.e-16: return
	var reverse:=normal.dot(out)>0.
	normal=normal.normalized()*(1. if reverse else -1.)
	var group:=_sections[_piece+1]
	group.p.append(a)
	group.p.append(c if reverse else b)
	group.p.append(b if reverse else c)
	var tex:=Vector2(mat,1 if _rolling else (0 if _piece<0 else 2+_piece))
	var tint:=color.srgb_to_linear()
	for i in 3:
		group.n.append(normal)
		group.c.append(tint)
		group.t.append(tex)

func _q(a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3,color:Color,mat:=MATTE) -> void:
	_tri(a,b,c,out,color,mat)
	_tri(a,c,d,out,color,mat)

func _rect(p:Vector3,r:Vector3,u:Vector3,out:Vector3,col:Color,mat:=MATTE) -> void:
	_q(p-r-u,p+r-u,p+r+u,p-r+u,out,col,mat)

func _box(p:Vector3,size:Vector3,col:Color,mat:=MATTE) -> void:
	for i in 3:
		var j:=(i+1)%3
		var k:=(i+2)%3
		var axis:=Basis.IDENTITY[i]
		for s:float in [-1.,1.]:
			_rect(p+axis*size[i]*.5*s,Basis.IDENTITY[j]*size[j]*.5,Basis.IDENTITY[k]*size[k]*.5,axis*s,col,mat)

func _bar(a:Vector3,b:Vector3,radius:float,col:Color,mat:=MATTE) -> void:
	var axis:=(b-a).normalized()
	var u:=axis.cross(Vector3.UP)
	if u.length_squared()<.001: u=axis.cross(Vector3.RIGHT)
	u=u.normalized()*radius
	var v:=axis.cross(u)
	for s:float in [-1.,1.]:
		_rect((a+b)*.5+s*u,(b-a)*.5,v,s*u,col,mat)
		_rect((a+b)*.5+s*v,(b-a)*.5,u,s*v,col,mat)

func _label(words:String,center:Vector3,right:Vector3,up:Vector3,col:Color,slant:=.15) -> void:
	var step_r:=right/(words.length()*6.-1.)
	var step_u:=up*.2
	var normal:=right.cross(up).normalized()
	for k in words.length():
		var glyph:Array=FONT[words[k]]
		for row in 5:
			var y:=2-row
			var x:=0
			while x<5:
				if not (int(glyph[row])&(16>>x)):
					x+=1
					continue
				var first:=x
				while x<5 and int(glyph[row])&(16>>x): x+=1
				var p:=center-right*.5+step_r*(6*k+.5*(first+x)+y*slant)+step_u*y
				_rect(p,step_r*(.5*(x-first)+.07),(step_u+step_r*slant)*.51,normal,col,ENAMEL)

func _flare(x:float) -> float:
	return 1.-smoothstep(.19,.77,absf(absf(x)-AXLE))

func _width(x:float) -> float:
	return .941+.053*_flare(x)-.067*smoothstep(1.84,2.18,absf(x))

func _deck(x:float) -> float:
	return .814+.032*smoothstep(.45,1.25,-x)-.097*smoothstep(1.19,2.18,x)-.03*smoothstep(1.69,2.18,-x)

func _station(x:float,y:float,s:float) -> PackedVector3Array:
	var w:=_width(x)
	var h:=_deck(x)
	var crown:=_flare(x)*.082
	return PackedVector3Array([
		Vector3(x,y,w*s),Vector3(x,h-.055+crown*.84,w*s),
		Vector3(x,h-.018+crown,(w-.048)*s),Vector3(x,h+.014+crown*.62,.754*s),
		Vector3(x,h,.626*s),Vector3(x,h,0.)])

func _stripes(a:Vector3,b:Vector3,out:Vector3) -> void:
	var z:=Vector3.BACK
	for span:Vector2 in [Vector2(-.243,-.158),Vector2(-.112,.246)]:
		var lift:=out*.003
		_q(a+lift+z*span.x,b+lift+z*span.x,b+lift+z*span.y,a+lift+z*span.y,out,MILK,ENAMEL)

func _shell(s:float) -> void:
	var side:=Vector3.BACK*s
	var edge:=PackedVector2Array([Vector2(-2.18,.18),Vector2(-2.03,.156),Vector2(-1.82,.15)])
	for axle:float in [-AXLE,AXLE]:
		edge.append(Vector2(axle-ARCH,.145))
		for i in 15:
			var angle:=PI*i/14.
			edge.append(Vector2(axle-ARCH*cos(angle),RADIUS+ARCH*sin(angle)))
		edge.append(Vector2(axle+ARCH,.145))
		if axle<0.:
			edge.append_array(PackedVector2Array([Vector2(-.82,.145),Vector2(-.60,.145),
				Vector2(.05,.145),Vector2(.55,.145),Vector2(.82,.145)]))
	edge.append_array(PackedVector2Array([Vector2(1.82,.15),Vector2(2.01,.155),Vector2(2.18,.165)]))
	var previous:=PackedVector3Array()
	for step:Vector2 in edge:
		var a:=_station(step.x,step.y,s)
		if not previous.is_empty():
			var mid_x:float=(previous[0].x+a[0].x)*.5
			var group:int=0 if s<0. else 1
			# Preserve the arches and sill. The door spans the opening
			# between them. The bonnet replaces the central deck skin.
			for j in 5:
				_piece=-1
				if absf(mid_x)<.907:
					if j>=3: continue
					_piece=3+group
				elif mid_x>1.04 and j==4: continue
				elif mid_x>1.82 and j<3: _piece=group
				elif mid_x< -1.82 and j<3: _piece=5+group
				var out:=side if j==0 else (Vector3.UP+side if j==1 else Vector3.UP)
				_q(previous[j],a[j],a[j+1],previous[j+1],out,_paint,PAINT)
			_piece=-1
			if s>0. and mid_x<-.908: _stripes(previous[5],a[5],Vector3.UP)
			var from:=previous[0]
			var to:=a[0]
			var inner:=Vector3(0.,0.,.66*s)
			_q(from,to,Vector3(to.x,to.y,inner.z),Vector3(from.x,from.y,inner.z),
				Vector3.DOWN,DARK)
		previous=a
	for axle:float in [-AXLE,AXLE]:
		# Wide arch lip, inner liner and rivets follow the tyre opening.
		var old_in:=Vector3.ZERO
		var old_out:=Vector3.ZERO
		for i in 17:
			var a:=clampf(float(i-1)/14.,0.,1.)*PI
			var radial:=Vector3(-cos(a),sin(a),0.)
			var center:=Vector3(axle,.145 if i==0 or i==16 else RADIUS,0.)
			var lip:=center+radial*(ARCH-.018)
			var outer:=center+radial*(ARCH+.042)
			lip.z=s*(_width(lip.x)+.022)
			outer.z=s*(_width(outer.x)+.008)
			if i>0:
				_q(old_in,lip,outer,old_out,side,_paint,PAINT)
				_q(old_in,lip,lip-side*.084,old_in-side*.084,-radial,INK)
				_q(old_out,outer,outer-side*.036,old_out-side*.036,radial,SLATE)
			if i%4==2:
				_rect((lip+outer)*.5+side*.006,Vector3.RIGHT*.009,Vector3.UP*.009,side,STEEL,METAL)
			old_in=lip
			old_out=outer
		_rect(Vector3(axle,.438,.664*s),Vector3.RIGHT*.44,Vector3.UP*.326,side,INK)
	# Sills and the lower rocker livery.
	_box(Vector3(0.,.155,.931*s),Vector3(1.75,.088,.144),DARK)
	_rect(Vector3(0.,.182,1.005*s),Vector3.RIGHT*.84,Vector3.UP*.011,side,MILK,ENAMEL)

func _greenhouse(s:float) -> void:
	var side:=Vector3.BACK*s
	var lower_a:=Vector3(1.042,.825,.792*s)
	var lower_c:=Vector3(-1.38,.871,.808*s)
	var roof_a:=Vector3(.238,1.242,.618*s)
	var roof_c:=Vector3(-.612,1.242,.618*s)
	# Tapered windscreen and hatch, including black seals and the swept pillars.
	for end:float in [-1.,1.]:
		var foot:=lower_a if end>0 else lower_c
		var tip:=roof_a if end>0 else roof_c
		var axis:=Vector3(end,.8,0.).normalized()
		var bottom:=Vector3(foot.x,foot.y-.016,0.)
		var top:=Vector3(tip.x,tip.y+.018,0.)
		_q(bottom,foot,tip,top,axis,DARK)
		_q(bottom.lerp(top,.054)+axis*.009,foot.lerp(tip,.054)-side*.065+axis*.009,
			foot.lerp(tip,.93)-side*.056+axis*.009,bottom.lerp(top,.93)+axis*.009,axis,GLASS,WINDOW)
		_bar(foot,tip,.025,_paint,PAINT)
		if end<0.:
			for k in 5:
				var f:=.15+k*.153
				_q(bottom.lerp(top,f)+axis*.018,foot.lerp(tip,f)-side*.05+axis*.018,
					foot.lerp(tip,f+.047)-side*.05+axis*.044,bottom.lerp(top,f+.047)+axis*.044,axis,SLATE)
		else:
			_q(bottom.lerp(top,.818)+axis*.013,foot.lerp(tip,.818)-side*.058+axis*.013,
				foot.lerp(tip,.95)-side*.055+axis*.013,bottom.lerp(top,.95)+axis*.013,axis,DARK)
		_q(foot,bottom,Vector3(bottom.x,.762,0.),Vector3(foot.x,.769,foot.z),axis,_paint,PAINT)
	var aft:=Vector3(-.908,.859,.807*s)
	var fore:=Vector3(.908,.829,.796*s)
	_q(lower_c,aft,Vector3(-.530,1.24,.620*s),roof_c,side,_paint,PAINT)
	_tri(roof_a,fore,lower_a,side,_paint,PAINT)
	_bar(lower_c,aft,.033,_paint,PAINT)
	_bar(lower_a,fore,.029,_paint,PAINT)
	_piece=3 if s<0. else 4
	_q(aft,fore,roof_a,Vector3(-.530,1.24,.620*s),side,_paint,PAINT)
	_q(aft,fore,Vector3(.908,.789,.751*s),Vector3(-.908,.79,.751*s),side,_paint,PAINT)
	_bar(aft,fore,.022,DARK)
	_bar(aft,Vector3(-.530,1.24,.620*s),.024,DARK)
	_bar(roof_a,fore,.021,_paint,PAINT)
	var foot_l:=Vector3(-.895,.882,.830*s)
	var foot_r:=Vector3(.882,.873,.808*s)
	var top_l:=Vector3(-.57,1.207,.673*s)
	var top_r:=Vector3(.216,1.207,.673*s)
	_q(foot_l,foot_r,top_r,top_l,side,DARK)
	_q(foot_l.lerp(foot_r,.23)+side*.005,foot_l.lerp(foot_r,.984)+side*.005,
		top_r-Vector3.RIGHT*.013+side*.005,top_l.lerp(top_r,.156)+side*.005,side,GLASS,WINDOW)
	_q(foot_l+side*.004,foot_l.lerp(foot_r,.173)+side*.004,top_l.lerp(top_r,.074)+side*.004,
		top_l+side*.004,side,GLASS,WINDOW)
	_bar(foot_l,foot_r,.014,DARK)
	_bar(top_l,top_r,.013,DARK)
	_bar(Vector3(.65,.898,.808*s),Vector3(.56,.962,.977*s),.021,DARK)
	_box(Vector3(.568,.968,.991*s),Vector3(.134,.087,.164),_paint,PAINT)
	_rect(Vector3(.498,.968,.991*s),side*.065,Vector3.UP*.03,Vector3.LEFT,STEEL,METAL)
	_piece=-1

func _roof() -> void:
	var top:=Vector3.UP
	_rect(Vector3(-.187,1.26,0.),Vector3.RIGHT*.425,Vector3.BACK*.55,top,_paint,PAINT)
	for s:float in [-1.,1.]:
		_q(Vector3(-.612,1.26,.55*s),Vector3(.238,1.26,.55*s),Vector3(.238,1.242,.618*s),
			Vector3(-.612,1.242,.618*s),top,_paint,PAINT)
	_stripes(Vector3(-.612,1.26,0.),Vector3(.238,1.26,0.),top)
	_rect(Vector3(-.188,1.266,0.),Vector3.RIGHT*.271,Vector3.BACK*.355,top,MILK,ENAMEL)
	_label(_number,Vector3(-.188,1.271,0.),Vector3.BACK*.566,Vector3.RIGHT*.384,DARK)
	_bar(Vector3(-.515,1.258,-.39),Vector3(-.633,1.447,-.39),.005,INK)

func _door(s:float) -> void:
	_piece=3 if s<0. else 4
	var side:=Vector3.BACK*s
	_box(Vector3(0.,.49,.831*s),Vector3(1.808,.606,.080),DARK)
	_rect(Vector3(0.,.506,.789*s),Vector3.RIGHT*.733,Vector3.UP*.206,-side,SLATE)
	_box(Vector3(.15,.543,.768*s),Vector3(.548,.047,.076),INK)
	_box(Vector3(.241,.641,.774*s),Vector3(.135,.023,.05),STEEL,METAL)
	for end:float in [-1.,1.]:
		_box(Vector3(.90*end,.487,.893*s),Vector3(.011,.56,.148),SLATE)
	_rect(Vector3(.03,.53,.948*s),Vector3.RIGHT*.299,Vector3.UP*.194,side,MILK,ENAMEL)
	_label(_number,Vector3(.03,.528,.953*s),Vector3.RIGHT*.462*s,Vector3.UP*.265,DARK)
	_rect(Vector3(-.37,.701,.951*s),Vector3.RIGHT*.073,Vector3.UP*.015,side,DARK)
	_rect(Vector3(-.37,.711,.953*s),Vector3.RIGHT*.057,Vector3.UP*.008,side,STEEL,METAL)
	# Diagonal intake behind the door, with a deep shadow and three fins.
	_q(Vector3(-.90,.284,.983*s),Vector3(-.61,.284,.967*s),Vector3(-.398,.635,.952*s),
		Vector3(-.83,.681,.98*s),side,DARK)
	_q(Vector3(-.872,.319,.989*s),Vector3(-.646,.318,.974*s),Vector3(-.493,.613,.962*s),
		Vector3(-.81,.64,.984*s),side,INK)
	for i in 3:
		var h:=.353+i*.085
		_bar(Vector3(-.845+i*.014,h,.986*s),Vector3(-.587+i*.04,h,.974*s),.012,SLATE)
		var dx:=.48+i*.106
		_q(Vector3(dx,.22,.96*s),Vector3(dx+.069,.22,.962*s),Vector3(dx+.196,.64,.988*s),
			Vector3(dx+.126,.64,.986*s),side,MILK,ENAMEL)
	_bar(Vector3(.80,.794,.969*s),Vector3(.806,.264,.974*s),.006,DARK)
	_bar(Vector3(-.46,.793,.953*s),Vector3(-.399,.668,.952*s),.006,DARK)
	_piece=-1

func _tail() -> void:
	var rear:=Vector3.LEFT
	var up:=Vector3.UP
	var z:=Vector3.BACK
	_box(Vector3(-2.12,.489,0.),Vector3(.12,.638,.550),_paint,PAINT)
	_stripes(Vector3(-2.18,.806,0.),Vector3(-2.18,.468,0.),rear)
	# Deep wraparound tail panel. The LED blades are self-lit, so the
	# brake remains readable with the sun directly behind the car.
	_box(Vector3(-2.185,.586,0.),Vector3(.026,.211,.55),INK)
	_box(Vector3(-2.204,.462,0.),Vector3(.048,.049,.55),DARK)
	_box(Vector3(-2.202,.379,0.),Vector3(.061,.112,.55),_paint,PAINT)
	_rect(Vector3(-2.234,.367,0.),z*.281,up*.084,rear,INK)
	_rect(Vector3(-2.237,.367,0.),z*.224,up*.061,rear,MILK,ENAMEL)
	_label("SC-"+_number,Vector3(-2.241,.367,0.),z*.397,up*.09,INK,.05)
	_rect(Vector3(-2.201,.638,0.),z*.269,up*.019,rear,RED,STOP)
	# Brushed alloy emblem.
	for s:float in [-1.,1.]:
		var side:=z*s
		_q(Vector3(-2.21,.536,.018*s),Vector3(-2.21,.536,.076*s),Vector3(-2.21,.596,.166*s),
			Vector3(-2.21,.596,.116*s),rear,ALLOY,METAL)
		_piece=5 if s<0. else 6
		_box(Vector3(-2.12,.560,.576*s),Vector3(.12,.496,.600),_paint,PAINT)
		_box(Vector3(-2.185,.586,.565*s),Vector3(.026,.211,.578),INK)
		_box(Vector3(-2.204,.462,.580*s),Vector3(.048,.049,.607),DARK)
		_box(Vector3(-2.202,.379,.580*s),Vector3(.061,.112,.607),_paint,PAINT)
		_box(Vector3(-2.046,.589,.592*s),Vector3(.055,.158,.451),DARK)
		_rect(Vector3(-1.99,.488,.948*s),Vector3.RIGHT*.066,up*.024,side,AMBER,MARKER)
		_rect(Vector3(-2.202,.585,.594*s),z*.249,up*.083,rear,SLATE)
		_rect(Vector3(-2.205,.585,.594*s),z*.239,up*.075,rear,INK)
		for i in 3:
			var d:=.365+i*.145
			var a:=Vector3(-2.21,.526,d*s)
			var b:=a+up*.115+side*.056
			_q(a,a+side*.106,b+side*.106,b,rear,RED,STOP)
			var slot:=a+rear*.002
			_q(slot+up*.049+side*.024,slot+up*.049+side*.13,slot+up*.057+side*.134,
				slot+up*.057+side*.028,rear,INK)
		_rect(Vector3(-2.211,.589,.806*s),z*.013,up*.066,rear,AMBER,MARKER)
		_rect(Vector3(-2.21,.546,.305*s),z*.034,up*.018,rear,ALLOY,METAL)
		_rect(Vector3(-2.235,.387,.732*s),z*.084,up*.012,rear,RED,MARKER)
		_piece=-1
		_box(Vector3(-2.148,.218,.743*s),Vector3(.145,.18,.306),DARK)
		_exhaust(.642*s)
		_piece=7
		# Machined swan-neck wing supports with a sloping web.
		_bar(Vector3(-1.871,.832,.583*s),Vector3(-1.949,1.051,.583*s),.029,DARK)
		_bar(Vector3(-2.047,.83,.583*s),Vector3(-1.945,1.051,.583*s),.023,STEEL,METAL)
		_box(Vector3(-1.969,1.055,.956*s),Vector3(.32,.148,.029),_paint,PAINT)
		_rect(Vector3(-1.97,1.055,.973*s),Vector3.RIGHT*.085,up*.021,side,MILK,ENAMEL)
		_piece=-1
		# A pair of vents recessed into the engine cover.
		_box(Vector3(-1.61,.863,.426*s),Vector3(.438,.024,.235),INK)
		for i in 5:
			_box(Vector3(-1.782+i*.08,.882,.426*s),Vector3(.040,.021,.208),SLATE)
	_piece=7
	_box(Vector3(-1.955,1.047,0.),Vector3(.276,.048,1.914),DARK)
	_box(Vector3(-2.083,1.076,0.),Vector3(.038,.036,1.896),_paint,PAINT)
	_stripes(Vector3(-2.06,1.071,0.),Vector3(-1.818,1.071,0.),up)
	_rect(Vector3(-2.095,1.048,0.),z*.361,up*.012,rear,RED,STOP)
	_piece=-1
	# Diffuser. The blades have distinct faces and are visible on rebound.
	_box(Vector3(-2.14,.224,0.),Vector3(.15,.185,1.166),INK)
	_box(Vector3(-2.12,.129,0.),Vector3(.24,.043,1.847),DARK)
	for i in range(-3,4):
		var d:=i*.151
		_box(Vector3(-2.201,.192,d),Vector3(.067,.173,.023),SLATE)
		_rect(Vector3(-2.236,.184,d),z*.004,up*.076,rear,STEEL,METAL)

func _exhaust(z:float,height:=.261) -> void:
	var rear:=Vector3.LEFT
	var c:=Vector3(-2.248,height,z)
	for i in 12:
		var a:=TAU*i/12.
		var b:=TAU*(i+1)/12.
		var u:=Vector3(0.,sin(a),cos(a))
		var v:=Vector3(0.,sin(b),cos(b))
		var root_a:=c+u*.087
		var root_b:=c+v*.087
		_q(root_a,root_b,root_b-rear*.107,root_a-rear*.107,u,STEEL,METAL)
		_q(root_a,root_b,c+v*.068,c+u*.068,rear,ALLOY,METAL)
		_tri(c,c+u*.068,c+v*.068,rear,INK)
		var p:=c+rear*.262
		_q(c+u*.061,c+v*.061,p+v*.093,p+u*.093,u,ICE,FIRE)
		_tri(p+u*.093,p+v*.093,c+rear*.71,u,ICE,FIRE)

func _nose() -> void:
	var front:=Vector3.RIGHT
	var up:=Vector3.UP
	var z:=Vector3.BACK
	for s:float in [-1.,1.]:
		_piece=0 if s<0. else 1
		# Segment the bumper across all seven crush columns and three
		# heights instead of moving only the outer corners of a wide box.
		for row in 4:
			var low:float=[.145,.28,.405,.53][row]
			var high:float=[.28,.405,.53,.711][row]
			for col in 6:
				var u:=(col+.5)*.146
				var paint:=INK if u<.43 and row==1 else _paint
				var mat:=MATTE if paint==INK else PAINT
				_box(Vector3(2.12,.5*(low+high),u*s),Vector3(.12,high-low,.146),paint,mat)
		_box(Vector3(2.128,.148,.467*s),Vector3(.222,.064,.932),DARK)
		_box(Vector3(2.205,.172,.462*s),Vector3(.064,.023,.92),MILK,ENAMEL)
		for i in 4:
			var u:=(i+.5)*.106
			_rect(Vector3(2.184,.308,u*s),z*.052,up*.094,front,INK)
			_rect(Vector3(2.188,.308,u*s),z*.007,up*.083,front,SLATE)
		var bands:=[Vector2(-.243,-.158),Vector2(-.112,-.001)] if s<0. else [Vector2(.001,.246)]
		for band:Vector2 in bands:
			_rect(Vector3(2.183,.564,.5*(band.x+band.y)),z*.5*(band.y-band.x),up*.135,front,MILK,ENAMEL)
		_box(Vector3(2.18,.556,.596*s),Vector3(.046,.172,.502),DARK)
		for h:float in [.495,.685]:
			_rect(Vector3(2.207,.56,h*s),z*.083,up*.05,front,ICE,LENS)
		_rect(Vector3(2.211,.57,.815*s),z*.018,up*.059,front,AMBER,MARKER)
		_rect(Vector3(2.188,.303,.681*s),z*.131,up*.082,front,INK)
		_rect(Vector3(2.191,.307,.681*s),z*.086,up*.037,front,MILK,LENS)
		_box(Vector3(2.046,.557,.589*s),Vector3(.080,.147,.422),SLATE)
		_box(Vector3(2.01,.55,.594*s),Vector3(.048,.088,.087),DARK)
	_piece=2
	# Closed bonnet section. Paint and racing stripes share the same
	# tessellation, with seams at the nodes and along two buckling ridges.
	var zs:=[-.626,-.46,-.30,-.243,-.158,-.112,0.,.105,.246,.30,.46,.626]
	var xs:=[1.041,1.15,1.27,1.38,1.442,1.54,1.62,1.71,1.81,1.9,2.02,2.106,2.18]
	for i in range(1,xs.size()):
		var x0:float=xs[i-1]
		var x1:float=xs[i]
		var p:=Vector3(x0,_deck(x0)+.004,0.)
		var q:=Vector3(x1,_deck(x1)+.004,0.)
		for k in range(1,zs.size()):
			var left:float=zs[k-1]
			var right:float=zs[k]
			var mid:=(left+right)*.5
			var stripe:bool=(mid>-.243 and mid<-.158) or (mid>-.112 and mid<.246)
			var a:=p+z*left
			var b:=p+z*right
			var c:=q+z*right
			var d:=q+z*left
			var t:=up*.029
			_q(a,b,c,d,up,MILK if stripe else _paint,ENAMEL if stripe else PAINT)
			_q(a-t,b-t,c-t,d-t,-up,SLATE)
			if i==1: _q(a,b,b-t,a-t,-front,DARK)
			if i==xs.size()-1: _q(d,c,c-t,d-t,front,_paint,PAINT)
			if k==1: _q(a,d,d-t,a-t,-z,DARK)
			if k==zs.size()-1: _q(b,c,c-t,b-t,z,DARK)
	for s:float in [-1.,1.]:
		for j in 4:
			var x:=1.256+j*.085
			var h:=_deck(x)+.011
			_q(Vector3(x,h,.33*s),Vector3(x,h,.556*s),Vector3(x+.055,h-.008,.556*s),
				Vector3(x+.055,h-.008,.33*s),up,INK)
		_rect(Vector3(1.908,_deck(1.908)+.015,.548*s),Vector3.RIGHT*.035,z*.027,up,STEEL,METAL)
		for x:float in [1.22,1.68,2.04]:
			_box(Vector3(x,_deck(x)-.030,.312*s),Vector3(.040,.016,.59),DARK)
	_piece=-1

func _mechanicals() -> void:
	# Chassis-mounted assemblies remain visible through missing panels.
	# The radiator and cooling ducts sit behind the detachable front skin.
	_box(Vector3(1.524,.412,0.),Vector3(1.01,.24,1.21),INK)
	_box(Vector3(1.927,.517,0.),Vector3(.122,.31,1.17),DARK)
	_box(Vector3(1.417,.547,0.),Vector3(.44,.163,.501),STEEL,METAL)
	for i in range(-4,5):
		_box(Vector3(1.412,.646,.052*i),Vector3(.381,.044,.026),SLATE)
	for i in 8:
		_box(Vector3(1.997,.39+i*.038,0.),Vector3(.019,.012,1.09),STEEL,METAL)
	_box(Vector3(1.973,.298,0.),Vector3(.105,.11,1.644),STEEL,METAL)
	_box(Vector3(-1.927,.399,0.),Vector3(.156,.136,1.627),STEEL,METAL)
	_box(Vector3(-1.861,.544,0.),Vector3(.214,.48,1.592),INK)
	for s:float in [-1.,1.]:
		var side:=Vector3.BACK*s
		_bar(Vector3(1.067,.588,.554*s),Vector3(1.89,.486,.545*s),.043,SLATE)
		_bar(Vector3(1.459,.549,.239*s),Vector3(1.259,.668,.463*s),.042,DARK)
		_box(Vector3(1.23,.628,.428*s),Vector3(.114,.16,.119),BRASS,METAL)
		_box(Vector3(1.886,.529,.759*s),Vector3(.11,.29,.178),INK)
		_box(Vector3(1.97,.561,.659*s),Vector3(.057,.102,.175),SLATE)
		# Tail lamp plug, rear bulkhead and abandoned wing sockets.
		_box(Vector3(-1.95,.572,.595*s),Vector3(.103,.211,.4),SLATE)
		_box(Vector3(-2.008,.58,.608*s),Vector3(.045,.076,.153),DARK)
		_bar(Vector3(-2.028,.598,.605*s),Vector3(-2.039,.464,.494*s),.012,BRASS)
		_box(Vector3(-1.953,.844,.583*s),Vector3(.258,.031,.089),SLATE)
		# Roll cage, sill, bucket seats and harnesses.
		_box(Vector3(-.248,.48,.392*s),Vector3(.506,.143,.512),DARK)
		_box(Vector3(-.518,.68,.392*s),Vector3(.117,.539,.481),SLATE)
		_box(Vector3(-.536,1.007,.392*s),Vector3(.155,.227,.272),DARK)
		_box(Vector3(-.417,.71,.625*s),Vector3(.301,.449,.081),DARK)
		_bar(Vector3(-.64,.315,.679*s),Vector3(-.48,1.21,.573*s),.032,MILK)
		_bar(Vector3(-.84,.304,.719*s),Vector3(.87,.618,.693*s),.03,STEEL,METAL)
		for dz:float in [-.093,.093]:
			_bar(Vector3(-.434,.959,.392*s+dz),Vector3(-.369,.519,.392*s+dz),.027,RED)
		_box(Vector3(0.,.304,.746*s),Vector3(1.97,.189,.159),INK)
		_box(Vector3(.86,.66,.656*s),Vector3(.146,.324,.18),SLATE)
		_box(Vector3(-.855,.609,.677*s),Vector3(.154,.598,.21),SLATE)
		for bolt:float in [-.774,.735]:
			_rect(Vector3(bolt,.328,.832*s),Vector3.RIGHT*.014,Vector3.UP*.019,side,ALLOY,METAL)
	_box(Vector3(-.83,.595,0.),Vector3(.117,.61,1.361),DARK)
	_box(Vector3(.707,.688,0.),Vector3(.38,.237,1.37),DARK)
	_bar(Vector3(-.457,1.149,-.596),Vector3(-.457,1.149,.596),.036,MILK)
	_bar(Vector3(.697,.652,-.392),Vector3(.354,.705,-.392),.046,SLATE)
	for i in 12:
		var a:=TAU*i/12.
		var b:=TAU*(i+1)/12.
		var pos:=Vector3(.364,.706,-.392)
		_bar(pos+Vector3(0.,sin(a),cos(a))*.149,pos+Vector3(0.,sin(b),cos(b))*.149,.017,INK)

func _wheel(axle:float,s:float) -> void:
	var centre:=Vector3(axle,RADIUS,TRACK*s)
	var side:=Vector3.BACK*s
	# Cross section from inboard to outboard. The sidewall rolls over
	# the bead, surrounding a recessed disc and stepped alloy rim.
	var ring:=PackedVector2Array([Vector2(.234,-.136),Vector2(.301,-.136),
		Vector2(.342,-.106),Vector2(RADIUS,-.077),Vector2(RADIUS,.091),
		Vector2(.338,.127),Vector2(.304,.146),Vector2(.265,.148),
		Vector2(.257,.133),Vector2(.249,.146),Vector2(.229,.146),Vector2(.218,.093)])
	for i in 32:
		var a:=TAU*i/32.
		var b:=TAU*(i+1)/32.
		var u:=Vector3(cos(a),sin(a),0.)
		var v:=Vector3(cos(b),sin(b),0.)
		for j in ring.size()-1:
			var q:=ring[j]
			var r:=ring[j+1]
			var out:=(u+v)*.5*(r.y-q.y)+side*(q.x-r.x)
			var color:=DARK if j!=3 or i%2 else Color("#1a1d23")
			if j==6: color=Color("#22252f")
			if j>=8: color=ALLOY if j==9 else STEEL
			_q(centre+u*q.x+side*q.y,centre+v*q.x+side*q.y,centre+v*r.x+side*r.y,
				centre+u*r.x+side*r.y,out,color,METAL if j>=8 else TYRE)
		var disc:=centre+side*.09
		_tri(disc,disc+u*.229,disc+v*.229,side,SLATE,METAL)
		_q(disc+u*.136+side*.002,disc+v*.136+side*.002,disc+v*.199+side*.002,
			disc+u*.199+side*.002,side,STEEL,METAL)
		var hub:=centre+side*.151
		_tri(hub,hub+u*.066,hub+v*.066,side,DARK)
		_tri(hub+side*.003,hub+u*.031+side*.003,hub+v*.031+side*.003,side,BRASS,METAL)
		if i%16 in [0,1,2,3,4]:
			_q(centre+u*.277+side*.150,centre+v*.277+side*.150,centre+v*.287+side*.150,
				centre+u*.287+side*.150,side,MILK,ENAMEL)
		# Shoulder cleats are collapsed into the hub by the shader on
		# road tyres. Rally tyres use the same axle and a larger casing.
		for flank:float in [-1.,1.]:
			var tooth_offset:=side*flank*.12
			var inner:=centre+(u+v)*.177+side*flank*.007
			var edge:=centre+tooth_offset+(u*.12+v*.235)
			var tangent:=(v-u).normalized()*.016
			var lift:=(u+v).normalized()*.009
			_q(inner-tangent+lift,edge-tangent+lift,edge+tangent+lift,inner+tangent+lift,
				u,Color("#24252c"),TREAD)
			_q(edge-tangent+lift,edge-tangent-lift,edge+tangent-lift,edge+tangent+lift,
				side*flank,INK,TREAD)
			_q(inner+tangent-lift,edge+tangent-lift,edge+tangent+lift,inner+tangent+lift,
				tangent,DARK,TREAD)
	for j in 6:
		var angle:=TAU*j/6.
		var radial:=Vector3(cos(angle),sin(angle),0.)
		var tangent:=Vector3(-sin(angle),cos(angle),0.)
		var inner:=centre+radial*.047+side*.14
		var outer:=centre+radial*.229+side*.125
		for fork:float in [-1.,1.]:
			var near:=inner+fork*tangent*.016
			var far:=outer+fork*tangent*.047
			_q(near-tangent*.016,near,far,far-tangent*.014,side,BRASS,METAL)
			_q(near,near+tangent*.016,far+tangent*.014,far,side,ALLOY,METAL)
		_rect(centre+radial*.047+side*.157,radial*.007,tangent*.007,side,ALLOY,METAL)
