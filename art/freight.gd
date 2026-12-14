extends Node3D
## All pieces are built once at rest. The resident solver owns every transform
## and fracture. Painting in original object coordinates preserves torn decals.

signal hit(material:int,weight:float)

const Solid=preload("res://addons/somevoxel/gpu/resident/solid_assembly.gd")
const Spec=Solid.MaterialSpec
const STRIDE:=Solid.STRIDE
const SHAPES:=[Vector3i(2,2,2),Vector3i(1,3,1),Vector3i(1,3,5),Vector3i(1,3,4)]
const SIZE:=[.54,.42,.35,.38]
const KG:=[2.65,2.16,5.3,3.1]
const CHIP_TINT:=[Color("#c38646"),Color("#f34e20"),Color("#b46144"),Color("#657282")]
const START_ROW:=[1,3,1,3,0,2,1,3,0,1]
const CENTRE:=[1,0,3,2,1,0,3,2]

const SKIN:="""
shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
varying vec2 uv_face;
varying vec3 local;
varying flat vec4 info;

float square(vec2 p,vec2 size,float aa) {
    vec2 d=abs(p)-size;
    return 1.-smoothstep(-aa,aa,max(d.x,d.y));
}
float line_width(float d,float r,float aa) {
    return 1.-smoothstep(r-aa,r+aa,abs(d));
}
float hash21(vec2 p) {
    vec3 v=fract(p.xyx*vec3(.1361,.1223,.1071));
    v+=dot(v,v.zyx+vec3(23.1));
    return fract((v.x+v.y)*v.z);
}

void vertex() {
    int code=int(INSTANCE_CUSTOM.w+.5);
    int kind=code & 3;
    vec3 v=VERTEX;
    vec3 n=NORMAL;
    if ((code & 4)!=0) {v=v.zyx;n=n.zyx;}
    vec3 units=vec3(2.);
    if (kind==1) units=vec3(1.,3.,1.);
    if (kind==2) units=vec3(1.,3.,5.);
    if (kind==3) units=vec3(1.,3.,4.);
    if ((code & 16)!=0) units*=2.;
    vec3 p=INSTANCE_CUSTOM.xyz+v;
    vec3 f=p/units;
    float outer=step(.499,dot(f-.5,n));
    bool lid=abs(n.y)>.5;
    if (lid) uv_face=f.xz;
    else if (abs(n.x)>.5) uv_face=vec2(n.x>0.?1.-f.z:f.z,f.y);
    else uv_face=vec2(n.z>0.?f.x:1.-f.x,f.y);
    info=vec4(float(kind),outer,lid?1.:0.,(code & 8)!=0?1.:0.);
    local=p;
    if (kind==1) {
        // Round each band independently so an exposed end still has a lid.
        vec2 radial=VERTEX.xz*sqrt(max(vec2(0.),1.-2.*VERTEX.zx*VERTEX.zx));
        float lip=abs(VERTEX.y)>.45 ? 1.0 : .925;
        VERTEX.xz=radial*lip;
        if (!lid) NORMAL=normalize(vec3(radial.x,0.,radial.y));
    }
    if (kind==2) VERTEX*=.995;
}

void fragment() {
    vec2 p=uv_face-.5;
    vec2 d=.5-abs(p);
    float edge=min(d.x,d.y);
    float aa=clamp(.6*length(fwidth(p)),.001,.038);
    int kind=int(info.x+.5);
    vec3 dark=vec3(.013,.024,.036);
    vec3 cream=vec3(.92,.877,.735);
    vec3 amber=vec3(1.,.525,.024);
    vec3 vermilion=vec3(.92,.071,.008);
    vec3 teal=vec3(.003,.28,.306);
    vec3 steel=vec3(.345,.41,.435);
    vec3 colour=dark;
    float metal=.0;
    float rough=.69;
    if (kind==0) {
        vec2 st=uv_face;
        float grain=hash21(floor(st*vec2(182.,497.)));
        float plank=hash21(vec2(floor(st.y*6.),7.));
        float saw=sin(412.*st.y+sin(19.*st.x+plank*8.)*2.);
        colour=vec3(.64,.293,.081)*(.85+.19*plank+.18*grain+.043*saw);
        float groove=line_width(fract(6.*st.y+.5)-.5,.024,aa*3.);
        colour*=1.-.55*groove;
        if (info.y>.5) {
            float slash=line_width(abs(p.x)-abs(p.y),.067,aa);
            float rim=1.-smoothstep(.09-aa,.09+aa,edge);
            float border=line_width(edge-.095,.009,aa);
            colour=mix(colour,vec3(.91,.499,.155)*(.85+.16*grain),max(slash,rim));
            colour*=1.-.67*border;
            colour=mix(colour,dark,1.-smoothstep(.012-aa,.012+aa,edge));
            float bolt=1.-smoothstep(.014-aa,.014+aa,length(d-.05));
            colour=mix(colour,steel*.5,bolt);
            float diamond=abs(p.x)+abs(p.y);
            colour=mix(colour,dark,1.-smoothstep(.308-aa,.308+aa,diamond));
            colour=mix(colour,info.w>.5?teal:vermilion,1.-smoothstep(.279-aa,.279+aa,diamond));
            float symbol=max(line_width(p.y+abs(p.x)-.114,.031,aa),
                line_width(p.y+abs(p.x)+.005,.031,aa));
            colour=mix(colour,cream,symbol*(1.-smoothstep(.107-aa,.107+aa,abs(p.x))));
        } else {
            colour*=.63+.16*grain;
        }
    } else if (kind==1) {
        float h=local.y;
        float band=line_width(abs(h-1.65)-.45,.207,3.*aa);
        colour=mix(vermilion,cream,band);
        colour=mix(colour,dark,1.-smoothstep(.26,.3,h));
        float ridge=line_width(fract(h+.5)-.5,.048,aa);
        colour=mix(colour,vec3(.46,.035,.009),ridge);
        if (info.z>.5) {
            colour=mix(dark,vermilion,smoothstep(.31,.36,length(p)));
            colour=mix(colour,vec3(.10,.12,.13),square(p,vec2(.17,.048),aa));
        }
        rough=.37;
    } else if (kind==2) {
        // Brickwork is staggered across the entire barrier at rest.
        float h=local.y;
        float u=local.x+local.z;
        vec2 brick=vec2(u+.5*mod(floor(h*2.),2.),h*2.);
        if (info.z>.5) brick=local.xz*vec2(2.,1.);
        vec2 gap=.5-abs(fract(brick)-.5);
        float mortar=1.-smoothstep(.016-aa,.016+aa,min(gap.x,gap.y*.5));
        float clay=hash21(floor(brick));
        colour=mix(vec3(.33,.061,.023),vec3(.73,.225,.073),clay);
        colour=mix(colour,vec3(.73,.623,.477),mortar);
        colour*=.82+.25*hash21(floor(brick*vec2(67.,33.)));
        if (info.y>.5 && info.z<.5) {
            float flag=mod(floor(uv_face.x*14.)+floor(h*3.75),2.);
            colour=mix(colour,mix(dark,cream,flag),smoothstep(2.4,2.44,h));
        }
        rough=.86;
    } else {
        // Bolted sheet metal sign with reflective arrow and caution band.
        float alt=info.w>.5?-1.:1.;
        float arrow=line_width(mod(alt*p.x+.47*abs(p.y)+.103,.263)-.1315,.061,aa);
        float tabs=step(.5,fract(uv_face.x*9.-p.y*6.));
        colour=mix(dark,amber,arrow*square(p,vec2(.425,.243),aa));
        colour=mix(colour,mix(dark,cream,tabs),line_width(p.y+.361,.05,aa));
        colour=mix(colour,info.w>.5?teal:vermilion,line_width(p.y-.35,.06,aa));
        colour=mix(colour,steel,1.-smoothstep(.032-aa,.032+aa,edge));
        colour=mix(colour,dark,1.-smoothstep(.016-aa,.016+aa,edge));
        colour=mix(colour,steel,1.-smoothstep(.019-aa,.019+aa,length(d-.063)));
        if (info.y<.5 || info.z>.5) colour=mix(steel*.6,dark,.42);
        rough=.39;
        metal=.4;
    }
    ALBEDO=colour;
    METALLIC=metal;
    ROUGHNESS=rough;
}
"""

var smashed:=0
var count:=0
var centres:=PackedFloat32Array() # Road stations where the two passing lanes are divided.
var _items:Array[Vector3i]=[] # first cell, exclusive end, material
var _stamps:=PackedByteArray()
var _marks:=PackedColorArray()
var _first:=0
var _moving_bed:=false
var _pieces:MultiMesh
var _chips:MultiMesh
var _materials:Array[Spec]=[]

func _add(track,assembly:Solid,s:float,offset:float,kind:int,fine:=false) -> void:
	if offset==0.: centres.append(s)
	var base:Vector3=track.point(s,offset)
	var heading:Vector3=track.tangent(s)
	var swapped:=absf(heading.z)>absf(heading.x)
	var dims:Vector3i=SHAPES[kind]
	var pitch:float=SIZE[kind]
	var material:Spec=_materials[kind]
	if fine:
		dims*=2
		pitch*=.5
		material=Spec.new(KG[kind]/pow(SIZE[kind],3.),.86,
			Vector4(.025,.044,.17,.08),1.,0.,.59,true)
	var size:=Vector3i(dims.z,dims.y,dims.x) if swapped else dims
	if track.field:
		# Seat each rigid assembly on the uphill edge of its footprint.
		for dx:float in [-.5,.5]:
			for dz:float in [-.5,.5]:
				base.y=maxf(base.y,track.field.sample(base.x+dx*pitch*size.x,base.z+dz*pitch*size.z).x)
	var origin:=base-Vector3(size.x,0.,size.z)*(.5*pitch)
	var code:=kind+(4 if swapped else 0)+(8 if offset>0. else 0)+(16 if fine else 0)
	var sites:={}
	var marks:=PackedColorArray()
	for y in dims.y:
		for z in dims.z:
			for x in dims.x:
				var at:=Vector3i(z,y,x) if swapped else Vector3i(x,y,z)
				sites[at]=material
				marks.append(Color(x+.5,y+.5,z+.5,float(code)))
	var start:=assembly.add_lattice(origin,pitch,sites)
	if start<0:
		push_error("Could not build breakable lattice at %s"%base)
		return
	# Frangible feet carry the static column weight. All motion after
	# separation, including ejected chips, belongs to the GPU solver.
	# Give the softer banks longer footings to withstand moving sand.
	var foot:=Vector4(.011,.016,.126,.018)
	if track.tide and offset!=0.: foot*=3.
	for i in dims.x*dims.z:
		if not assembly.bond(start+i,-1,foot,false,KG[kind]*dims.y/(8. if fine else 1.)):
			push_error("Invalid foot on breakable item %d"%count)
	_items.append(Vector3i(start,start+sites.size(),kind))
	_marks.append_array(marks)
	count+=1

func _batch(label:String,mesh:Mesh,capacity:int,is_chip:bool) -> MultiMesh:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=is_chip
	batch.use_custom_data=not is_chip
	batch.mesh=mesh
	batch.instance_count=capacity
	batch.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=batch
	if is_chip: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch

func build(track,assembly:Solid) -> void:
	_moving_bed=track.tide
	_first=assembly.bodies.size()/STRIDE
	# Effective density includes the empty volume inside hollow props.
	# Limits are axial, shear, bending and compression failure strains.
	_materials=[
		Spec.new(KG[0]/pow(SIZE[0],3.),.78,Vector4(.024,.036,.16,.07),1.,0.,.56,true),
		Spec.new(KG[1]/pow(SIZE[1],3.),.61,Vector4(.047,.065,.26,.11),.45,.042,.42),
		Spec.new(KG[2]/pow(SIZE[2],3.),.92,Vector4(.019,.039,.14,.073),1.,0.,.65,true),
		Spec.new(KG[3]/pow(SIZE[3],3.),.84,Vector4(.034,.058,.19,.075),.47,.032,.51,true)]
	for side:float in [-1.,1.]:
		for i in START_ROW.size():
			_add(track,assembly,7.5+7.6*i,side*5.36,START_ROW[i])
	_add(track,assembly,36.,0.,0,true)
	_add(track,assembly,66.,0.,2,true)
	var spacing:float=(track.length_m-126.)/23.
	for i in 24:
		var s:=98.+i*spacing
		_add(track,assembly,s,-5.37,i%4)
		_add(track,assembly,s+3.4,5.37,(i+2)%4)
		if i%3==1:
			var middle:=s+8.6
			if track.offroad and not track.stunt and not track.tide:
				# Clear the runout. A centre obstacle belongs in the hollow
				# where a clean jump can clear it, not under landing tyres.
				for ramp:Vector4 in track.field.jumps:
					if middle>ramp.x+10. and middle<ramp.x+ramp.w:
						middle=ramp.x+6.8
			_add(track,assembly,middle,0.,CENTRE[i/3])

	var shader:=Shader.new()
	shader.code=SKIN
	var finish:=ShaderMaterial.new()
	finish.shader=shader
	var mesh:=BoxMesh.new()
	mesh.size=Vector3.ONE
	mesh.subdivide_width=3
	mesh.subdivide_depth=3
	mesh.subdivide_height=1
	mesh.material=finish
	_pieces=_batch("Breakable cargo",mesh,_marks.size(),false)
	for i in _marks.size(): _pieces.set_instance_custom_data(i,_marks[i])
	var chip_mat:=StandardMaterial3D.new()
	chip_mat.vertex_color_use_as_albedo=true
	chip_mat.roughness=.66
	var fleck:=BoxMesh.new()
	fleck.size=Vector3(1.61,.56,1.21)
	fleck.material=chip_mat
	_chips=_batch("Fracture debris",fleck,_marks.size()*3,true)
	_stamps.resize(count)
	reset()
	present(assembly.bodies,PackedFloat32Array())

func reset() -> void:
	_stamps.fill(0)
	smashed=0

func _pose(b:PackedFloat32Array,k:int,scale_factor:float) -> Transform3D:
	var pos:=Vector3(b[k],b[k+1],b[k+2])
	var rot:=Quaternion(b[k+4],b[k+5],b[k+6],b[k+7]).normalized()
	return Transform3D(Basis(rot).scaled(Vector3.ONE*scale_factor),pos)

func present(bodies:PackedFloat32Array,spalls:PackedFloat32Array) -> void:
	if bodies.size()<(_first+_marks.size())*STRIDE: return
	var debris:=0
	for id in count:
		var item:=_items[id]
		var broken:=false
		var touched:=false
		var speed:=0.
		for body in range(item.x,item.y):
			var k:=body*STRIDE
			_pieces.set_instance_transform(body-_first,_pose(bodies,k,bodies[k+16]*2.))
			broken=broken or bodies[k+11]>0.
			touched=touched or bodies[k+23]>0.
			speed=maxf(speed,bodies[k+19])
			for j in range(k,mini(k+24,spalls.size()),8):
				var radius:=spalls[j+3]
				if radius<=0.: continue
				_chips.set_instance_transform(debris,_pose(spalls,j,radius))
				_chips.set_instance_color(debris,CHIP_TINT[item.z])
				debris+=1
		# Sand can topple a light prop without a vehicle or debris strike.
		# Leave it in the solver but only reward a collision.
		if _moving_bed and not touched and speed<3.: continue
		if broken and not (_stamps[id]&2):
			_stamps[id]|=2
			smashed+=1
		if (touched or broken) and not (_stamps[id]&1):
			_stamps[id]|=1
			hit.emit(item.z,clampf(speed/22.,.12,1.))
	_pieces.visible_instance_count=_marks.size()
	_chips.visible_instance_count=debris
