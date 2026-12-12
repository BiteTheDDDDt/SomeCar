extends Node3D
## Continuous ribbons use metric UVs, so the racing lines and curb bands
## stay the same size through each bend and meet at the timing stripe.
const PAVEMENT:="""
shader_type spatial;
render_mode cull_disabled;
varying vec2 ground;
void vertex(){ground=VERTEX.xz;}
float hash21(vec2 p) {
	vec3 p3=fract(vec3(p.xyx)*.1031);
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float noise(vec2 p) {
	vec2 f=fract(p); f=f*f*(3.-2.*f);
	vec2 i=floor(p);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+1.),f.x),f.y);
}
float strip(float pos,float width,float aa) {
	return 1.-smoothstep(width-aa,width+aa,abs(pos));
}
void fragment(){
	float d=UV.x;
	float s=UV.y;
	float x=abs(d);
	float aa=clamp(fwidth(d)*.5,.005,.12);
	float sand=mix(noise(ground*17.),.5,smoothstep(.03,.16,length(fwidth(ground))));
	float grain=sand*.55+.24*noise(ground*3.)+.21*noise(ground*.57);
	vec3 white=vec3(.84,.824,.73);
	vec3 orange=vec3(.89,.075,.018);
	vec3 dark=vec3(.016,.023,.034);
	vec3 aqua=vec3(.015,.39,.415);
	vec3 col=vec3(.075,.086,.105)*(.64+.76*grain);
	float groove=strip(abs(d+sin(s*.097)*1.9)-1.,.17,.16);
	col*=1.-groove*.18*noise(vec2(d*30.,s*.8));
	col*=.94+.08*noise(vec2(d*7.,s*.07));
	float dash=1.-smoothstep(1.65,1.76,abs(mod(s+1.,10.)-5.));
	col=mix(col,white,.77*dash*strip(d,.057,aa));
	col=mix(col,white,strip(x-6.25,.095,aa));
	if(x>6.53)col=mix(white,orange,step(.5,fract(s/4.)))*(.9+.19*grain);
	if(x>7.16)col=aqua*(.75+.4*grain);
	if(x>7.82)col=white*.63;
	float start=abs(s-18.);
	if(start<.92 && x<6.4) col=mix(white,dark,step(.5,fract(.5*(floor((d+6.44)/.46)+floor((s-17.08)/.46)))));
	if(s<16.5 && x<5.) {
		float v=mod(s+(d<0.?0.:6.),12.);
		float h=abs(x-2.1);
		float edge=max(strip(h-1.34,.059,aa)*step(8.,v)*step(v,10.),step(h,1.4)*strip(v-10.,.065,aa));
		col=mix(col,white,.85*edge);
	}
	ALBEDO=col;
	ROUGHNESS=.86;
}
"""
const WHITE:=Color("#fff6df")
const INK:=Color("#112536")
const RED:=Color("#ff5329")
const GOLD:=Color("#ffcd46")
const TEAL:=Color("#07898d")
var boxes:Array[Transform3D]=[]
var paint:Array[Color]=[]
var track
var bold:=SystemFont.new()

func block(b:Basis,p:Vector3,sz:Vector3,c:Color) -> void:
	boxes.append(Transform3D(b*Basis.from_scale(sz),p))
	paint.append(c)

func word(b:Basis,p:Vector3,text:String,size:float,c:Color) -> void:
	var l:=Label3D.new()
	l.font=bold
	l.font_size=104
	l.outline_size=0
	l.text=text
	l.modulate=c
	l.pixel_size=size/104.
	l.transform=Transform3D(Basis(b.z,b.y,-b.x),p)
	l.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	l.shaded=false
	l.double_sided=false
	add_child(l)

func arch(s:float,main:bool,index:int) -> void:
	var b:Basis=track.basis(s)
	var p:Vector3=track.point(s)
	for sign_z:float in [-1.,1.]:
		var root:=p+b.z*8.07*sign_z
		block(b,root+Vector3.UP*2.9,Vector3(.92,5.8,.72),INK)
		block(b,root+Vector3.UP*1.2,Vector3(1.,2.4,.78),TEAL)
		for k in 4:
			block(b,root+Vector3.UP*(3.1+.46*k),Vector3(.94,.19,.75),WHITE if k==0 else RED)
		for k in 3:
			var r:=b*Basis(Vector3.RIGHT,sign_z*.48)
			block(r,p+b.z*sign_z*(5.8+k*.61)+Vector3.UP*5.65-b.x*.515,Vector3(.08,1.8,.36),RED if k==0 else GOLD)
	block(b,p+Vector3.UP*5.65,Vector3(.96,1.68,16.9),INK)
	block(b,p+Vector3.UP*6.52,Vector3(1.,.11,16.95),WHITE)
	block(b,p+Vector3.UP*4.79,Vector3(1.,.1,16.95),RED if main else TEAL)
	word(b,p+Vector3.UP*5.67-b.x*.54,"S O M E   / /   C A R" if main else "S E C T O R     0 %d"%index,1.02,WHITE)
	if main:
		for i in 5:
			block(b,p+Vector3.UP*4.58+b.z*(i-2.)*.6,Vector3(.66,.33,.53),INK)
			block(b,p+Vector3.UP*4.58+b.z*(i-2.)*.6-b.x*.34,Vector3(.07,.19,.25),Color("#16f6a9"))

func build(t) -> void:
	track=t
	bold.font_names=PackedStringArray(["Bahnschrift","Arial Black","Arial"])
	bold.font_weight=900
	var road:=SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bank:=[-8.64,-7.16,-7.05,-6.64,-6.53,6.53,6.64,7.05,7.16,8.64]
	var rise:=[0.,0.,.045,.045,0.,0.,.045,.045,0.,0.]
	for i in track.n:
		for j in bank.size()-1:
			for k:int in [0,2,1,2,3,1]:
				var s:float=(i+k/2)*track.step
				var l:int=j+k%2
				road.set_uv(Vector2(bank[l],s))
				road.set_normal(Vector3.UP)
				road.add_vertex(track.point(s,bank[l])+Vector3.UP*rise[l])
	var shader:=Shader.new()
	shader.code=PAVEMENT
	var finish:=ShaderMaterial.new()
	finish.shader=shader
	var mesh:=MeshInstance3D.new()
	mesh.mesh=road.commit()
	mesh.material_override=finish
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	for side:float in [-1.,1.]:
		var count:=ceili(track.length_m/3.4)
		for i in count:
			var a:float=track.length_m*i/count
			var c:float=track.length_m*(i+1)/count
			var start:Vector3=track.point(a,8.35*side)
			var end:Vector3=track.point(c,8.35*side)
			var mid:=(start+end)*.5
			var f:=(end-start).normalized()
			var b:=Basis(f,Vector3.UP,f.cross(Vector3.UP))
			var w:=start.distance_to(end)+.04
			var tint:=Color("#cad5d4")
			var zone:=absf(track.turn(a))
			if a<55. or zone>.019:
				tint=WHITE if (i/2)%2==0 else (RED if zone>.019 else TEAL)
			block(b,mid+Vector3.UP*.315,Vector3(w,.64,.42),tint)
			block(b,mid+Vector3.UP*.695,Vector3(w,.12,.32),INK)
			block(b,start+Vector3.UP*.51,Vector3(.16,1.03,.26),Color("#556777"))
			block(b,mid+Vector3.UP*.95,Vector3(w,.11,.13),Color("#e5e7dc"))
			if zone>.018 and track.turn(a)*side>0. and i%2==0:
				var board:Basis=track.basis(a).rotated(Vector3.UP,-side*.38)
				var base:=start+Vector3.UP*1.7
				block(board,base,Vector3(.16,1.35,2.63),INK)
				for j in [-1,0,1]:
					for sign_y:float in [-1.,1.]:
						block(board*Basis(Vector3.RIGHT,sign_y*side*.59),base-board.x*.1+board.z*(j*.70)+Vector3.UP*sign_y*.245,Vector3(.06,.64,.19),GOLD)
			elif i%4==0 and (a<85. or i%16==0):
				var origin:=start+b.z*.26*side
				block(b,origin+Vector3.UP*2.15,Vector3(.056,4.3,.056),INK)
				block(b,origin+Vector3.UP*3.03-b.x*.39,Vector3(.84,2.55,.054),RED if (i/4)%2 else TEAL)
				for j in 3: block(b*Basis(Vector3.BACK,.37),origin+Vector3.UP*(2.7+j*.34)-b.x*.39,Vector3(.82,.145,.062),WHITE)
	arch(18.,true,0)
	arch(18.+track.length_m/3.,false,2)
	arch(18.+track.length_m*2./3.,false,3)
	var box:=BoxMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.77
	box.material=mat
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=box
	batch.instance_count=boxes.size()
	for i in boxes.size():
		batch.set_instance_transform(i,boxes[i])
		batch.set_instance_color(i,paint[i])
	var rails:=MultiMeshInstance3D.new()
	rails.multimesh=batch
	add_child(rails)
