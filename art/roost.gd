extends Node3D
## Cosmetic tyre impressions and low haze. Dust and mist follow
## material exchanges. Asphalt smoke follows rear tyre slip and load.
const Rig = preload("res://addons/somevoxel/gpu/resident/compound.gd")
const PRINT_LENGTH := .34

const PLUME := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;
uniform float clock_s;
uniform bool asphalt;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec4 plume;
varying flat vec2 seed;
float hash(vec2 p) {
    vec3 v=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
    v+=dot(v,v.yzx+33.33);
    return fract((v.x+v.y)*v.z);
}
float plume_noise(vec2 p) {
    vec2 i=floor(p);
    vec2 f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),
               mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}
void vertex() {
    float age=max(0.,clock_s-INSTANCE_CUSTOM.w);
    float strength=COLOR.x;
    float wet=COLOR.y;
    seed=fract(vec2(.3871,.618034)*float(INSTANCE_ID)+COLOR.zz);
    float life=mix(.53+.38*strength,.24+.16*strength,wet)+.11*seed.x;
    float t=clamp(age/life,0.,1.);
    vec3 p=MODEL_MATRIX[3].xyz+INSTANCE_CUSTOM.xyz*((1.-exp(-3.*age))/3.);
    vec3 centre=(VIEW_MATRIX*vec4(p,1.)).xyz;
    vec2 size=vec2(.42,.17)+sqrt(t)*vec2(1.51,.63)*(.71+.52*strength+.23*seed.y);
    // Keep the chase camera clear when passing through a fresh plume.
    float a=smoothstep(1.1,4.35,-centre.z)*smoothstep(0.,.035,age);
    a*=pow(1.-t,1.56)*mix(.13+.18*strength,.19,wet);
    if (a<.002) size=vec2(0.);
    VERTEX=centre+vec3(VERTEX.xy*size,0.);
    plume=vec4(t,strength,wet,a);
}
void fragment() {
    vec2 p=UV-.5;
    vec2 coord=seed*72.+p*4.7+vec2(.38,-1.45)*plume.x;
    float broad=plume_noise(coord);
    float fine=plume_noise(coord*2.57+vec2(plume.x,broad));
    float n=.67*broad+.33*fine;
    float density=(1.-smoothstep(.05,.49,length(p)+(n-.5)*.22))*smoothstep(.08,.73,n);
    vec4 scene=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(scene_depth,SCREEN_UV).r,1.);
    float contact=smoothstep(.0,.19,VERTEX.z-scene.z/max(scene.w,.00001));
    float sun=clamp(.26+.46*n+.44*(.5-p.y)-.15*plume.y,0.,1.);
    vec3 sand=mix(vec3(.44,.196,.062),vec3(1.,.745,.398),sun);
    vec3 mist=mix(vec3(.30,.635,.72),vec3(.98,1.,1.),sun);
    ALBEDO=asphalt?mix(vec3(.34,.36,.4),vec3(.92,.96,1.),sun):mix(sand,mist,plume.z);
    ALPHA=plume.w*density*contact;
}
"""

const RUT := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;
uniform float clock_s;
varying vec2 tread;
varying flat vec2 imprint;
void vertex() {
    vec2 q=VERTEX.xy+.5;
    // The transform contains three surveyed corners. The fourth corner
    // supplies a twist correction on banked or uneven sand.
    vec3 world=MODEL_MATRIX[3].xyz+MODEL_MATRIX[0].xyz*q.x+MODEL_MATRIX[1].xyz*q.y;
    world+=INSTANCE_CUSTOM.xyz*(q.x*q.y);
    float fade=1.-smoothstep(4.2,6.6,clock_s-INSTANCE_CUSTOM.w);
    VERTEX=(VIEW_MATRIX*vec4(world,1.)).xyz*step(.001,fade);
    tread=vec2(q.x*2.-1.,COLOR.y+COLOR.z*q.y*4.);
    imprint=vec2(COLOR.x,fade);
}
void fragment() {
    float x=abs(tread.x);
    float groove=1.-smoothstep(.69,.85,x);
    float shoulder=smoothstep(.72,.85,x)*(1.-smoothstep(.86,.99,x));
    float arrow=abs(fract(tread.y-.30*x)-.5);
    float aa=clamp(fwidth(tread.y),.025,.3);
    float block=1.-smoothstep(.18-aa,.18+aa,arrow);
    float centre=1.-smoothstep(.065,.15,x);
    vec3 loam=mix(vec3(.35,.15,.051),vec3(.15,.052,.014),block);
    ALBEDO=mix(loam,vec3(.96,.639,.288),shoulder);
    ALPHA=imprint.x*imprint.y*(groove*(.30+.23*block-.093*centre)+.30*shoulder);
}
"""

class Layer:
	var batch := MultiMesh.new()
	var material := ShaderMaterial.new()
	var cursor := 0

	func _init(parent: Node3D, label: String, code: String, count: int, order: int) -> void:
		var shader := Shader.new()
		shader.code = code
		material.shader = shader
		material.render_priority = order
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.use_colors = true
		batch.mesh = QuadMesh.new()
		batch.instance_count = count
		var node := MultiMeshInstance3D.new()
		node.name = label
		node.multimesh = batch
		node.material_override = material
		node.extra_cull_margin = 15.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)

	func write(frame: Transform3D, params: Color, tint: Color) -> void:
		batch.set_instance_transform(cursor,frame)
		batch.set_instance_custom_data(cursor,params)
		batch.set_instance_color(cursor,tint)
		cursor = (cursor+1)%batch.instance_count

	func show_at(t: float) -> void:
		material.set_shader_parameter("clock_s",t)
		if batch.visible_instance_count < batch.instance_count:
			batch.visible_instance_count = batch.instance_count if cursor<batch.visible_instance_count else cursor

class Patch:
	var contact := Vector3.INF
	var last := Vector3.INF
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var phase := 0.
	var plumes := 0.
	var wet := false

var _field
var _dust: Layer
var _marks: Layer
var _layers: Array[Layer] = []
var _tyres: Array[Patch] = []
var _random := RandomNumberGenerator.new()
var _clock := 0.

func build(track) -> void:
	_field = track.field
	if _layers.is_empty():
		# Dune Tide has persistent wheel ruts in the simulated sand.
		if _field and not track.tide:
			_marks = Layer.new(self,"Tread",RUT,3072,0)
			_layers.append(_marks)
		_dust = Layer.new(self,"Dust and mist" if _field else "Tyre smoke",PLUME,192,1)
		_dust.material.set_shader_parameter("asphalt",_field==null)
		_layers.append(_dust)
	reset()

func reset() -> void:
	_clock = 0.
	_random.seed = 46831
	_tyres.clear()
	for i in 4:
		var tyre := Patch.new()
		tyre.plumes = _random.randf()
		_tyres.append(tyre)
	for layer in _layers:
		layer.cursor = 0
		layer.batch.visible_instance_count = 0
		layer.show_at(0.)

func _ground(p: Vector3) -> Vector3:
	p.y = _field.sample(p.x,p.z).x+.018
	return p

func _stamp(tyre: Patch, point: Vector3, lateral: Vector3, weight: float) -> void:
	var initial := not tyre.last.is_finite()
	var span := 0. if initial else tyre.last.distance_to(point)
	if not initial and span<PRINT_LENGTH: return
	var count := 1 if initial else ceili(span/.47)
	var start := point if initial else tyre.last
	for j in count:
		var p := start.lerp(point,float(j+1)/count)
		var width := lateral*(.155+.059*weight)
		var a := _ground(p-width)
		var b := _ground(p+width)
		if not initial:
			var old_width := tyre.right-tyre.left
			var change := (b-a)-old_width
			var length_m := tyre.last.distance_to(p)
			var frame := Transform3D(Basis(old_width,a-tyre.left,Vector3.UP),tyre.left)
			_marks.write(frame,Color(change.x,change.y,change.z,_clock),Color(weight,tyre.phase,length_m/.64,1.))
			tyre.phase = fposmod(tyre.phase+length_m/.16,1.)
		tyre.left = a
		tyre.right = b
		tyre.last = p

func _haze(tyre: Patch, p: Vector3, dt: float, distance: float, outward: Vector3, power: float) -> void:
	var old := tyre.plumes
	var count := distance*(.26+.73*power)
	tyre.plumes += count
	for j in floori(tyre.plumes):
		var u := clampf((1.+j-old)/count,0.,1.)
		var at := tyre.contact.lerp(p,u)+outward*.12+Vector3.UP*.085
		var birth := _clock-dt*(1.-u)
		var v := outward*_random.randf_range(.43,1.04)+Vector3.UP*(.14+.35*power)
		_dust.write(Transform3D(Basis.IDENTITY,at),Color(v.x,v.y,v.z,birth),Color(power,float(tyre.wet),_random.randf(),1.))
	tyre.plumes -= floorf(tyre.plumes)

func asphalt(dt: float, driver) -> void:
	_clock += dt
	var pose: Transform3D = driver.pose
	var burn := smoothstep(0.,2.5,driver.drift_charge) if driver.drifting else 0.
	for i in [2,3]:
		var slot: int = Rig.PATCH+4*i
		var tyre := _tyres[i]
		var side := -1. if i==2 else 1.
		var p := pose*Vector3(-1.32,0.,driver.car.lateral*side)
		p.y = .02
		var slip: float = driver.rig[slot+1]
		var load: float = driver.rig[slot]
		var power := smoothstep(1.45,5.5,slip)*smoothstep(60.,1650.,load)*smoothstep(5.,12.,driver.speed)
		var span := p.distance_to(tyre.contact)
		if power>.03 and span<3.:
			_haze(tyre,p,dt,span*(2.2+.94*burn),pose.basis.z*side*(1.+.54*burn),power)
		tyre.contact = p
	_dust.show_at(_clock)

func update(dt: float, driver, rig: PackedFloat32Array, exchange: PackedInt32Array) -> void:
	if dt<=0. or _layers.is_empty(): return
	_clock += dt
	var sand_contact := exchange.size()>0 and exchange[0]>0
	var water_contact := exchange.size()>1 and exchange[1]>0
	var pose: Transform3D = driver.pose
	for i in 4:
		var tyre := _tyres[i]
		var slot := Rig.PATCH+i*4
		if rig.size()<slot+4 or rig[slot]<45. or pose.basis.y.y<.36:
			tyre.contact = Vector3.INF
			tyre.last = Vector3.INF
			continue
		var side := -1. if i%2==0 else 1.
		var centre := pose*Vector3(1.32 if i<2 else -1.32,driver.car.hub,driver.car.lateral*side)
		var ground: Vector4 = _field.sample(centre.x,centre.z)
		var slip := absf(rig[slot+1])
		var depth := clampf(rig[slot+2],0.,.5)
		var sink := smoothstep(0.,.11,rig[slot+3])
		var wet := depth>.008 and ground.z>.004
		var p := Vector3(centre.x,ground.x+(ground.z if wet else 0.),centre.z)
		var f := pose.basis.x.slide(Vector3.UP).normalized()
		if i<2: f = f.rotated(Vector3.UP,driver.steer)
		var lateral := f.cross(Vector3.UP)
		var pressure := sqrt(clampf(rig[slot]/3110.,0.,1.65))
		var churn := smoothstep(.25,7.5,slip)
		var pace := smoothstep(.2,27.,driver.speed)
		var loose := clampf(ground.y,0.,1.)
		var weight := clampf(pressure*(.42+.26*loose+.32*sink+.12*churn),.1,1.)
		if not tyre.contact.is_finite() or tyre.wet!=wet or tyre.contact.distance_squared_to(p)>25.:
			tyre.last = Vector3.INF
			tyre.contact = p
			tyre.wet = wet
		var span := tyre.contact.distance_to(p)
		var work := span+minf(dt,.08)*minf(12.,slip)*.63
		if _marks and not wet: _stamp(tyre,p,lateral,weight*(.71 if i<2 else 1.))
		var active := water_contact if wet else sand_contact
		if active and work>.00001:
			var power := (.15+.59*loose+.26*sink)*(.45+.55*pace)+churn*.27
			if wet: power = (.16+.84*smoothstep(.005,.265,depth))*(.31+.69*pace)+.16*churn
			power = clampf(power*pressure,.035,1.)
			_haze(tyre,p,dt,work,lateral*side,power)
		tyre.contact = p
	for layer in _layers: layer.show_at(_clock)
