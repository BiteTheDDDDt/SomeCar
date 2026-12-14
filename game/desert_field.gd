extends RefCounted
## The display mesh and the four wheel contacts share this grid. X varies
## fastest. Cells store metres, loose fraction, water depth and tyre grip.
const BANK := 23.0
const LEVEL := [0., 4.42, 3.25, 4.85, 0.]
const BASIN := [-3.48, -3.18, -3.62, -2.85]
const DEPTH := [.20, .22, .19, .21]
const FORD_HALF_LENGTH := 5.85
const BED_HALF_LENGTH := 1.05
const FLAT := 22.
# A signed height selects the side of the road. Low tongues of sand curl
# inwards from the verge. Three wider crests reach across both wheel paths.
# Components are station, height, half length and crest skew.
const BANKS := [
	Vector4(71.,-1.15,13.,.91),Vector4(145.,1.12,15.5,-.9),Vector4(183.,-1.10,14.,1.17),
	Vector4(268.,1.15,15.,1.23),Vector4(358.,-1.16,14.5,-.87),Vector4(459.,1.05,14.,.99),
	Vector4(553.,-.93,13.,.68),Vector4(586.,1.14,15.,-.95),Vector4(625.,-1.03,14.,.85),
	Vector4(773.,-1.12,14.,-1.06)]
const CRESTS := [Vector4(45.,1.08,12.,.23),Vector4(412.,1.29,13.,-.17),Vector4(672.,1.08,12.,.21)]
# Lip station, approach length, rise and end of the landing slope
# relative to the lip. The first jump clears the crate at 228.8 m.
const JUMPS := [
	Vector4(222.,14.,2.32,35.),Vector4(477.,13.,2.03,32.),Vector4(745.,12.,1.88,31.)]
const HIGH_JUMPS := [
	Vector4(62.,25.,5.2,78.),Vector4(358.,27.,5.8,76.),
	Vector4(697.,27.,6.1,78.),Vector4(1014.,26.,5.55,78.)]
var jumps:=JUMPS
var stunt:=false
var tide:=false
var substrate:=PackedFloat32Array()
var origin := Vector2(-195.,-51.)
var pitch := .75
var size := Vector2i(541,381)
var cells := PackedFloat32Array()
var road := PackedVector2Array() # signed lateral offset and station
var fords := PackedFloat32Array()
var length_m := 0.

func _survey(track) -> void:
	# Project only the cells in a narrow strip. At each end of a strip
	# adjacent segments share the same normal plane. Interpolating between
	# these planes avoids steps in the height on the inside of a bend.
	road.resize(size.x*size.y)
	road.fill(Vector2(99.,0.))
	var count:=ceili(length_m/2.)
	var step_m:=length_m/count
	var world:Vector3=track.flat_point(0.)
	var direction:Vector3=track.tangent(0.)
	var a:=Vector2(world.x,world.z)
	var f:=Vector2(direction.x,direction.z)
	for i in count:
		world=track.flat_point((i+1)*step_m)
		direction=track.tangent((i+1)*step_m)
		var b:=Vector2(world.x,world.z)
		var g:=Vector2(direction.x,direction.z)
		var left:=Vector2(-f.y,f.x)*BANK
		var right:=Vector2(-g.y,g.x)*BANK
		var lo:=(a-left.abs()).min(b-right.abs())-Vector2.ONE
		var hi:=(a+left.abs()).max(b+right.abs())+Vector2.ONE
		var first:=Vector2i(((lo-origin)/pitch).floor()).max(Vector2i.ZERO)
		var last:=Vector2i(((hi-origin)/pitch).ceil()).min(size-Vector2i.ONE)
		for z in range(first.y,last.y+1):
			var row:=size.x*z
			var wz:=origin.y+z*pitch
			var da:=(wz-a.y)*f.y
			var db:=(wz-b.y)*g.y
			for x in range(first.x,last.x+1):
				var wx:=origin.x+x*pitch
				var start:=(wx-a.x)*f.x+da
				if start<0.: continue
				var end:=(wx-b.x)*g.x+db
				if end>=0.: continue
				var t:=start/(start-end)
				var delta:=Vector2(wx,wz)-a.lerp(b,t)
				var d:=f.lerp(g,t).normalized().cross(delta)
				if absf(d)<absf(road[row+x].x):
					road[row+x]=Vector2(d,(float(i)+t)*step_m)
		a=b
		f=g

func _sandbanks(s:float,d:float) -> float:
	var edge:=absf(d)
	if edge>=12.: return 0.
	for peak:Vector4 in CRESTS:
		if absf(s-peak.x)>17.: continue
		var along:=(s-peak.x+peak.w*d)/peak.z
		if absf(along)<1.:
			return peak.y*(.5+.5*cos(PI*along))*(1.-smoothstep(2.,11.,edge))
	for shoulder:Vector4 in BANKS:
		if absf(s-shoulder.x)>23.: continue
		var side:=d*signf(shoulder.y)
		var along:=(s-shoulder.x+shoulder.w*(side-4.))/shoulder.z
		if absf(along)<1.:
			var crest:=.5+.5*cos(PI*along)
			var sweep:=smoothstep(-2.9,4.4,side)*(1.-smoothstep(6.,12.,edge))
			return absf(shoulder.y)*crest*sweep
	return 0.

func _jump(s:float,edge:float) -> float:
	if edge>=12.: return 0.
	for ramp:Vector4 in jumps:
		var x:=s-ramp.x
		if x< -ramp.y or x>ramp.w: continue
		if stunt:
			# Give all lanes the same take-off angle. Ease over ten
			# metres, carry the grade to the lip and round both ends
			# of the hollow so even a slow car can drive through it.
			var shoulder:=1.-smoothstep(7.4,12.,edge)
			if x<=0.:
				var t:=x+ramp.y
				var rise:=t*t/20. if t<10. else t-5.
				return shoulder*ramp.z*rise/(ramp.y-5.)
			var hollow:=2.62*smoothstep(0.,10.,x)
			var receiver:=2.85*smoothstep(11.,30.,x)
			var exit_slope:=(ramp.z+.23)*smoothstep(30.,ramp.w,x)
			return shoulder*(ramp.z-hollow+receiver-exit_slope)
		var width:=1.-smoothstep(6.4,12.,edge)
		if x<=0.:
			# Ease into a constant grade so both axles have settled by
			# the lip. All take-off velocity comes from the suspension.
			var run:=x+ramp.y
			var advance:=run*run/12. if run<6. else run-3.
			return width*ramp.z*advance/(ramp.y-3.)
		# Start the downhill before touchdown. A short convex shelf after
		# the lip would launch the car again as it turns into the ford.
		var dip:=.92*smoothstep(0.,5.,x)
		var landing:=(ramp.z+.12)*smoothstep(10.,ramp.w,x)
		return width*(ramp.z-dip+1.04*smoothstep(5.,10.,x)-landing)
	return 0.

# Shallow parabolic channel with a short flat bed. The dry bank eases out
# with the same tangent as the submerged slope and merges into the hill.
func _channel(x:float,depth:float,hill:float) -> float:
	var run:=FORD_HALF_LENGTH-BED_HALF_LENGTH
	var bank:=x-FORD_HALF_LENGTH
	if bank<=0.:
		var t:=maxf(0.,x-BED_HALF_LENGTH)/run
		return depth*t*t
	var lip:=depth+(2.*depth/run)*bank/(1.+bank/2.35)
	var blend:=maxf(0.,1.-absf(lip-hill)/.12)
	return maxf(lip,hill)+.03*blend*blend

func _surface(wx:float,wz:float,uv:Vector2) -> Vector4:
	var dunes:=1.65*sin(wx*.103+wz*.041)+1.48*cos(wz*.151-wx*.038)+.64*sin(wz*.236+wx*.209)
	var sand:=2.45+dunes
	var edge:=absf(uv.x)
	if edge>=BANK: return Vector4(sand,1.,0.,.69)
	var s:=uv.y
	var j:=clampi(int(s*4./length_m),0,3)
	var delta:=s-fords[j]
	var peak:=j+int(delta>0.)
	var span:=length_m*.125
	if peak==0 or peak==4: span-=FLAT
	var grade:=clampf(absf(delta)/span,0.,1.)
	var bed:float=BASIN[j]
	var rise:float=LEVEL[peak]-bed
	var hill:=rise*(.5-.5*cos(grade*PI))
	var h:=bed+_channel(absf(delta),DEPTH[j],hill)
	var waterline:float=bed+DEPTH[j]
	var dry:=smoothstep(.12,1.22,h-waterline)
	var finish:=smoothstep(FLAT,FLAT+15.,minf(s,length_m-s))
	# Wind pushes alternating tongues of loose sand into the shoulder.
	# A shallower wheel groove follows the hard-packed centre.
	var crosswind:=sin(s*.113)+.35*sin(s*.206)
	var drift:=smoothstep(-1.1,1.1,crosswind*signf(uv.x))
	var bank:=smoothstep(2.2,8.4,edge)
	var loose:=smoothstep(1.65,6.98,edge+1.52*drift)
	var crest:=.5+.5*sin(s*.178+uv.x*.28)
	var rut:=1.-smoothstep(.08,.84,absf(edge-.95))
	var dune:=0. if stunt else _sandbanks(s,uv.x)
	var shoulder:=bank*(.10+.38*drift+.16*crest)
	h+=finish*dry*(dune+shoulder*(1.-.56*dune)+.052*crest-.022*rut)
	h+=_jump(s,edge)
	h+=smoothstep(8.3,13.,edge)*(dry*(1.36+.32*dunes)-.54*(1.-dry))
	var rim:=smoothstep(12.,BANK,edge)
	h=lerpf(h,sand,rim)
	var water:=maxf(0.,waterline-h)
	var damp:=1.-smoothstep(-.09,.36,h-waterline)
	loose=clampf(.09+.10*crest+.85*loose+.16*drift*crest,0.,1.)
	loose=lerpf(loose,1.,maxf(smoothstep(.035,.49,dune),rim))*(1.-.84*damp)
	var grip:=clampf(1.065-.35*loose-.245*damp,.65,1.08)
	return Vector4(h,loose,water,grip)

func build(track) -> void:
	stunt=track.stunt
	if stunt:
		jumps=HIGH_JUMPS
		origin=Vector2(-129.,-45.)
		size=Vector2i(577,577)
	length_m=track.length_m
	fords.resize(4)
	for i in 4: fords[i]=length_m*(i+.5)/4.
	_survey(track)
	cells.resize(4*size.x*size.y)
	for z in size.y:
		var wz:=origin.y+z*pitch
		for x in size.x:
			var id:=x+size.x*z
			var v:=_surface(origin.x+x*pitch,wz,road[id])
			var slot:=id*4
			cells[slot]=v.x
			cells[slot+1]=v.y
			cells[slot+2]=v.z
			cells[slot+3]=v.w

func _at(slot:int) -> Vector4:
	return Vector4(cells[slot],cells[slot+1],cells[slot+2],cells[slot+3])

func sample(x:float,z:float) -> Vector4:
	var p:=(Vector2(x,z)-origin)/pitch
	p=p.clamp(Vector2.ZERO,Vector2(size-Vector2i.ONE))
	var i:=mini(floori(p.x),size.x-2)
	var j:=mini(floori(p.y),size.y-2)
	var lower:=(i+size.x*j)*4
	var upper:=lower+4*size.x
	return _at(lower).lerp(_at(lower+4),p.x-i).lerp(_at(upper).lerp(_at(upper+4),p.x-i),p.y-j)
