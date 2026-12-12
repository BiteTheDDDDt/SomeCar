extends Node3D
## SC coupe. One opaque surface for the shell, glazing, lights and rolling gear.
## Local X points ahead. The datum is the road between the two axles.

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

const FINISH:="""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float roll;
uniform float steering;
uniform float dent;
uniform bool braking;
uniform bool boost;
varying vec3 original;

vec2 turn(vec2 p,float a) {
    float c=cos(a), s=sin(a);
    return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}

void vertex() {
    original=VERTEX;
    if (UV.y>0.5) {
        vec3 centre=vec3(sign(VERTEX.x)*1.32,.355,sign(VERTEX.z)*.82);
        vec3 p=VERTEX-centre;
        p.xy=turn(p.xy,-roll);
        NORMAL.xy=turn(NORMAL.xy,-roll);
        if (centre.x>0.) {
            p.xz=turn(p.xz,-steering);
            NORMAL.xz=turn(NORMAL.xz,-steering);
        }
        VERTEX=centre+p;
    } else if (UV.x==7.) {
        if (!boost) {
            VERTEX=vec3(-2.16,.3,0.);
        } else {
            float u=clamp((-VERTEX.x-2.24)/.70,0.,1.);
            float t=TIME*46.+sign(VERTEX.z)*2.3;
            VERTEX.x+=u*(.11*sin(t)+.055*cos(t*2.33));
            VERTEX.y+=u*.03*sin(t*1.31);
        }
    } else if (VERTEX.x>1.) {
        float a=smoothstep(1.05,2.24,VERTEX.x);
        float mid=1.-smoothstep(.60,.87,abs(VERTEX.z));
        float crease=sin(a*3.14159)*(.60+.38*cos(13.*a+VERTEX.z));
        VERTEX.x-=dent*mix(smoothstep(1.67,2.24,VERTEX.x),a,mid);
        VERTEX.y+=dent*crease*mid*smoothstep(.47,.75,VERTEX.y);
        VERTEX.z+=dent*.24*VERTEX.z*sin(a*3.14159);
    }
}

void fragment() {
    int mat=int(UV.x+.5);
    vec3 base=COLOR.rgb;
    vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
    float edge=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
    float sky=smoothstep(-.05,.34,ray.y);
    vec3 seam=cross(dFdx(VERTEX),dFdy(VERTEX));
    ROUGHNESS=.66;
    if (mat==1 || mat==2) {
        ROUGHNESS=mat==1?.235:.33;
        METALLIC=mat==1?.36:.08;
        CLEARCOAT=.86;
        CLEARCOAT_ROUGHNESS=.21;
        base*=.80+.21*sky+.20*smoothstep(.3,1.,original.y);
        base+=vec3(.14,.17,.21)*edge*(.45+sky);
        if (mat==1) EMISSION=.075*base;
        if (dent>.002 && original.x>1.1 && dot(seam,seam)>1e-10) {
            NORMAL=normalize(seam)*sign(dot(seam,NORMAL));
            float fold=clamp((original.x-1.1)*dent*2.1,0.,.55);
            base*=1.-fold;
            ROUGHNESS+=fold*.6;
        }
    } else if (mat==3) {
        METALLIC=.78;
        ROUGHNESS=.26;
    } else if (mat==4) {
        ROUGHNESS=.13;
        METALLIC=.38;
        base+=vec3(.043,.086,.127)*(sky+edge);
        base+=vec3(.047,.064,.085)*smoothstep(.86,.90,ray.y);
    } else if (mat==5) {
        ROUGHNESS=.18;
        EMISSION=braking?vec3(4.8,.16,.032):vec3(.74,.004,.002);
    } else if (mat==6) {
        ROUGHNESS=.16;
        EMISSION=base*2.1;
    } else if (mat==7) {
        float u=clamp((-original.x-2.24)/.70,0.,1.);
        base=mix(vec3(.64,1.,1.),vec3(.034,.26,1.),smoothstep(.0,.65,u));
        EMISSION=base*(4.2-3.*u);
    } else if (mat==8) {
        ROUGHNESS=.82;
    } else if (mat==9) {
        ROUGHNESS=.21;
        EMISSION=.48*base;
    }
    ALBEDO=base;
}
"""

# Five-row vector lettering keeps the racing numbers crisp at close range.
const FONT:={
	"0":[14,17,17,17,14], "1":[4,12,4,4,14], "2":[30,1,14,16,31],
	"3":[30,1,14,1,30], "4":[18,18,31,2,2], "5":[31,16,30,1,30],
	"6":[15,16,30,17,14], "7":[31,1,2,4,8], "8":[14,17,14,17,14],
	"9":[14,17,15,1,30], "S":[15,16,14,1,30], "C":[15,16,16,16,15],
	"-":[0,0,14,0,0]
}
static var _finish:Shader
var _material:ShaderMaterial
var _paint:Color
var _number:String
var _p:=PackedVector3Array()
var _n:=PackedVector3Array()
var _t:=PackedVector2Array()
var _c:=PackedColorArray()
var _rolling:=false

func build(paint:Color,number:int) -> void:
	_paint=paint
	_number="%02d"%posmod(number,100)
	_box(Vector3(0.,.201,0.),Vector3(4.32,.13,1.45),INK)
	for side:float in [-1.,1.]:
		_shell(side)
		_greenhouse(side)
		_door(side)
	_tail()
	_nose()
	_roof()
	_rolling=true
	for side:float in [-1.,1.]:
		for axle:float in [-AXLE,AXLE]: _wheel(axle,side)
	_rolling=false
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_p
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_COLOR]=_c
	arrays[Mesh.ARRAY_TEX_UV]=_t
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if _finish==null:
		_finish=Shader.new()
		_finish.code=FINISH
	_material=ShaderMaterial.new()
	_material.shader=_finish
	mesh.surface_set_material(0,_material)
	var model:=MeshInstance3D.new()
	model.name="Coupe"
	model.mesh=mesh
	add_child(model)
	_p.clear()
	_n.clear()
	_t.clear()
	_c.clear()

func animate(distance:float,steer:float,braking:bool,boost:bool,crush:float) -> void:
	if not _material: return
	_material.set_shader_parameter("roll",fposmod(distance/RADIUS,TAU))
	_material.set_shader_parameter("steering",steer)
	_material.set_shader_parameter("braking",braking)
	_material.set_shader_parameter("boost",boost)
	_material.set_shader_parameter("dent",clampf(crush,0.,.3))

func _tri(a:Vector3,b:Vector3,c:Vector3,out:Vector3,color:Color,mat:=MATTE) -> void:
	var normal:=(b-a).cross(c-a)
	if normal.length_squared()<1.e-16: return
	var reverse:=normal.dot(out)>0.
	normal=normal.normalized()*(1. if reverse else -1.)
	_p.append(a)
	_p.append(c if reverse else b)
	_p.append(b if reverse else c)
	var tex:=Vector2(mat,float(_rolling))
	var tint:=color.srgb_to_linear()
	for i in 3:
		_n.append(normal)
		_c.append(tint)
		_t.append(tex)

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
			for j in 5:
				var out:=side if j==0 else (Vector3.UP+side if j==1 else Vector3.UP)
				_q(previous[j],a[j],a[j+1],previous[j+1],out,_paint,PAINT)
			if s>0.: _stripes(previous[5],a[5],Vector3.UP)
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
	_q(lower_c,lower_a,roof_a,roof_c,side,_paint,PAINT)
	_q(lower_c,lower_a,lower_a-Vector3.UP*.075,lower_c-Vector3.UP*.08,side,_paint,PAINT)
	var foot_l:=Vector3(-.988,.882,.830*s)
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
	var side:=Vector3.BACK*s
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
	_rect(Vector3(-1.99,.488,.958*s),Vector3.RIGHT*.066,Vector3.UP*.024,side,AMBER,MARKER)

func _tail() -> void:
	var rear:=Vector3.LEFT
	var up:=Vector3.UP
	var z:=Vector3.BACK
	_box(Vector3(-2.12,.489,0.),Vector3(.12,.638,1.752),_paint,PAINT)
	_stripes(Vector3(-2.18,.806,0.),Vector3(-2.18,.468,0.),rear)
	# Deep wraparound tail panel. The LED blades are self-lit, so the
	# brake remains readable with the sun directly behind the car.
	_box(Vector3(-2.185,.586,0.),Vector3(.026,.211,1.712),INK)
	_box(Vector3(-2.204,.462,0.),Vector3(.048,.049,1.771),DARK)
	_box(Vector3(-2.202,.379,0.),Vector3(.061,.112,1.768),_paint,PAINT)
	_rect(Vector3(-2.234,.367,0.),z*.281,up*.084,rear,INK)
	_rect(Vector3(-2.237,.367,0.),z*.224,up*.061,rear,MILK,ENAMEL)
	_label("SC-"+_number,Vector3(-2.241,.367,0.),z*.397,up*.09,INK,.05)
	_rect(Vector3(-2.201,.638,0.),z*.307,up*.019,rear,RED,STOP)
	# Brushed alloy emblem.
	for s:float in [-1.,1.]:
		var side:=z*s
		_q(Vector3(-2.21,.536,.018*s),Vector3(-2.21,.536,.076*s),Vector3(-2.21,.596,.166*s),
			Vector3(-2.21,.596,.116*s),rear,ALLOY,METAL)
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
		_box(Vector3(-2.148,.218,.743*s),Vector3(.145,.18,.306),DARK)
		_exhaust(.642*s)
		# Machined swan-neck wing supports with a sloping web.
		_bar(Vector3(-1.871,.832,.583*s),Vector3(-1.949,1.051,.583*s),.029,DARK)
		_bar(Vector3(-2.047,.83,.583*s),Vector3(-1.945,1.051,.583*s),.023,STEEL,METAL)
		_box(Vector3(-1.969,1.055,.956*s),Vector3(.32,.148,.029),_paint,PAINT)
		_rect(Vector3(-1.97,1.055,.973*s),Vector3.RIGHT*.085,up*.021,side,MILK,ENAMEL)
		# A pair of vents recessed into the engine cover.
		_box(Vector3(-1.61,.863,.426*s),Vector3(.438,.024,.235),INK)
		for i in 5:
			_box(Vector3(-1.782+i*.08,.882,.426*s),Vector3(.040,.021,.208),SLATE)
	_box(Vector3(-1.955,1.047,0.),Vector3(.276,.048,1.914),DARK)
	_box(Vector3(-2.083,1.076,0.),Vector3(.038,.036,1.896),_paint,PAINT)
	_stripes(Vector3(-2.06,1.071,0.),Vector3(-1.818,1.071,0.),up)
	_rect(Vector3(-2.095,1.048,0.),z*.361,up*.012,rear,RED,STOP)
	# Diffuser. The blades have distinct faces and are visible on rebound.
	_box(Vector3(-2.14,.224,0.),Vector3(.15,.185,1.166),INK)
	_box(Vector3(-2.12,.129,0.),Vector3(.24,.043,1.847),DARK)
	for i in range(-3,4):
		var d:=i*.151
		_box(Vector3(-2.201,.192,d),Vector3(.067,.173,.023),SLATE)
		_rect(Vector3(-2.236,.184,d),z*.004,up*.076,rear,STEEL,METAL)

func _exhaust(z:float) -> void:
	var rear:=Vector3.LEFT
	var c:=Vector3(-2.248,.261,z)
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
	_box(Vector3(2.12,.427,0.),Vector3(.12,.565,1.748),_paint,PAINT)
	_box(Vector3(2.128,.148,0.),Vector3(.222,.064,1.87),DARK)
	_box(Vector3(2.205,.172,0.),Vector3(.064,.023,1.843),MILK,ENAMEL)
	_box(Vector3(2.18,.307,0.),Vector3(.047,.214,.961),INK)
	for i in range(-3,4):
		_rect(Vector3(2.207,.307,i*.119),z*.007,up*.081,front,SLATE)
	_stripes(Vector3(2.18,.707,0.),Vector3(2.18,.431,0.),front)
	for s:float in [-1.,1.]:
		_box(Vector3(2.18,.556,.596*s),Vector3(.046,.172,.502),DARK)
		for h:float in [.495,.685]:
			_rect(Vector3(2.207,.56,h*s),z*.083,up*.05,front,ICE,LENS)
		_rect(Vector3(2.211,.57,.815*s),z*.018,up*.059,front,AMBER,MARKER)
		_rect(Vector3(2.188,.303,.681*s),z*.131,up*.082,front,INK)
		_rect(Vector3(2.191,.307,.681*s),z*.086,up*.037,front,MILK,LENS)
		for j in 4:
			var x:=1.256+j*.085
			var h:=_deck(x)+.004
			_q(Vector3(x,h,.33*s),Vector3(x,h,.556*s),Vector3(x+.055,h-.008,.556*s),
				Vector3(x+.055,h-.008,.33*s),up,INK)
		# Flush catches on the bonnet.
		_rect(Vector3(1.908,_deck(1.908)+.014,.548*s),Vector3.RIGHT*.035,z*.027,up,STEEL,METAL)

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
