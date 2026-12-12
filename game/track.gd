extends RefCounted
## Closed arc-length parameterisation. Positive offsets are to the right.
const HALF:=6.6
const EDGE:=8.2
const LINE:=18.
const KNOTS:=[
	Vector3(0,0,0),Vector3(62,0,0),Vector3(103,0,3),Vector3(137,0,26),
	Vector3(141,0,60),Vector3(114,0,88),Vector3(113,0,119),
	Vector3(128,0,151),Vector3(102,0,181),Vector3(53,0,182),
	Vector3(17,0,152),Vector3(-21,0,148),Vector3(-76,0,176),
	Vector3(-122,0,151),Vector3(-137,0,116),Vector3(-114,0,78),
	Vector3(-113,0,34),Vector3(-92,0,6),Vector3(-48,0,0)]
var length_m:=0.
var samples:=PackedVector3Array()
var headings:=PackedVector3Array()
var step:=0.
var cells:={}
var n:=0

func _init() -> void:
	var path:=Curve3D.new()
	path.bake_interval=.3
	for i in KNOTS.size()+1:
		var k:=i%KNOTS.size()
		var a:Vector3=KNOTS[k-1]
		var b:Vector3=KNOTS[k]
		var c:Vector3=KNOTS[(k+1)%KNOTS.size()]
		var axis:=(c-a).normalized()*.34
		path.add_point(b,-axis*b.distance_to(a),axis*b.distance_to(c))
	length_m=path.get_baked_length()
	n=ceili(length_m/1.6)
	step=length_m/n
	for i in n:
		var p:=path.sample_baked(i*step,true)
		samples.append(p)
		var cell:=Vector2i(floori(p.x/20.),floori(p.z/20.))
		for x in range(-1,2):
			for z in range(-1,2):
				var key:=cell+Vector2i(x,z)
				if not cells.has(key): cells[key]=[]
				cells[key].append(i)
	for i in n: headings.append((samples[(i+1)%n]-samples[i-1]).normalized())

func tangent(s:float) -> Vector3:
	var q:=fposmod(s,length_m)/step
	var i:=floori(q)%n
	return headings[i].lerp(headings[(i+1)%n],q-floorf(q)).normalized()

func right(s:float) -> Vector3:
	return tangent(s).cross(Vector3.UP)

func point(s:float,offset:=0.) -> Vector3:
	var q:=fposmod(s,length_m)/step
	var i:=floori(q)%n
	return samples[i].lerp(samples[(i+1)%n],q-floorf(q))+offset*right(s)

func basis(s:float) -> Basis:
	var t:=tangent(s)
	return Basis(t,Vector3.UP,t.cross(Vector3.UP))

func gap(a:float,b:float) -> float:
	return wrapf(a-b,-length_m*.5,length_m*.5)

func turn(s:float,span:=6.) -> float:
	return tangent(s-span).signed_angle_to(tangent(s+span),Vector3.UP)/(2.*span)

func closest(p:Vector3) -> Vector3:
	p.y=0.
	var key:=Vector2i(floori(p.x/20.),floori(p.z/20.))
	var ids:Array=cells.get(key,[])
	var best:=INF
	var winner:=0
	if ids.is_empty():
		for i in n:
			var d:=p.distance_squared_to(samples[i])
			if d<best:
				best=d
				winner=i
	else:
		for i:int in ids:
			var d:=p.distance_squared_to(samples[i])
			if d<best:
				best=d
				winner=i
	var s:=winner*step
	for i in [posmod(winner-1,n),winner]:
		var v:=samples[(i+1)%n]-samples[i]
		var t:=clampf((p-samples[i]).dot(v)/v.length_squared(),0.,1.)
		var d:=(samples[i]+v*t).distance_squared_to(p)
		if d<=best:
			s=(i+t)*step
			best=d
	return Vector3(fposmod(s,length_m),(p-point(s)).dot(right(s)),sqrt(best))
