extends RefCounted
## Windblown sand on the flat circuit. The thin tails cross the racing
## line, while the deeper crests sit near the shoulders between cargo.
const BANDS:=[
	Vector4(48.,1.,.47,.86),Vector4(179.,-1.,-.46,1.17),
	Vector4(304.,1.,.64,1.06),Vector4(456.,-1.,-.28,.92),
	Vector4(579.,-1.,.45,1.12),Vector4(733.,1.,-.64,.87)]
const PITCH:=.025
const WIDTH:=512
const HALF:=WIDTH*PITCH*.5
const OFFSET:=1.65
const FLOOR_Y:=2
# Keep the slabs in the paged range. Empty air costs no voxel pages.
const SHAPE:=Vector3i(WIDTH,176,WIDTH*len(BANDS))
const LAYER:=SHAPE.x*SHAPE.z
const PATCH:=WIDTH*WIDTH
static var _cached:Dictionary={}

func _band(i:int,tangent:Vector3,positions:PackedInt32Array,rng:RandomNumberGenerator) -> void:
	# Station, side, skew and width in the road frame.
	var band:Vector4=BANDS[i]
	var outward:=Vector2(-tangent.z,tangent.x)*band.y
	var across:=Vector2(tangent.x,tangent.z)-outward*band.z
	# Scan only the strip containing sand, along its steepest axis.
	var stride:=Vector2i(1,WIDTH)
	if absf(across.y)>absf(across.x):
		across=Vector2(across.y,across.x)
		outward=Vector2(outward.y,outward.x)
		stride=Vector2i(WIDTH,1)
	var span:=1.6*band.w/absf(across.x)
	for z in range(1,WIDTH-1):
		var dz:=(z+.5)*PITCH-HALF
		var mid:=HALF-dz*across.y/across.x
		var first:=maxi(1,floori((mid-span)/PITCH))
		var end:=mini(WIDTH-1,ceili((mid+span)/PITCH))
		for x in range(first,end):
			var p:=Vector2((x+.5)*PITCH-HALF,dz)
			var u:=p.dot(outward)+OFFSET
			if u< -2.5 or u>6.1: continue
			var phase:=.21*band.x+1.75*u
			var v:=p.dot(across)/band.w-.17*sin(phase)
			var tail:=smoothstep(-2.5,-.15,u)*(1.-smoothstep(4.7,6.1,u))
			var edge:=absf(v)-.2*smoothstep(-1.,4.,u)-.11*cos(3.*phase)
			var cover:=tail*(1.-smoothstep(.16,1.05,edge))
			var crest:=Vector2((u-4.6)/1.2,(v-.16)/1.02)
			# Stochastic rounding leaves a scattered single layer on the
			# asphalt. All higher grains have a real grain underneath.
			var layers:=floori(cover+3.*maxf(0.,1.-crest.length_squared())+rng.randf())
			var at:=i*PATCH+x*stride.x+z*stride.y
			for h in layers: positions.append(at+(FLOOR_Y+h)*LAYER)

func build(track) -> Dictionary:
	if not _cached.is_empty(): return _cached.duplicate()
	var rng:=RandomNumberGenerator.new()
	rng.seed=47193
	var columns:=PackedInt32Array()
	columns.resize(LAYER)
	columns.fill(FLOOR_Y)
	var regions:=PackedVector3Array()
	var ends:=PackedInt32Array()
	var positions:=PackedInt32Array()
	for i in BANDS.size():
		var band:Vector4=BANDS[i]
		var centre:Vector3=track.flat_point(band.x,band.y*OFFSET)
		regions.append(centre-Vector3(HALF,FLOOR_Y*PITCH,HALF))
		# A solid rim prevents transport between packed, nonadjacent slabs.
		var base:=i*PATCH
		for j in WIDTH:
			columns[base+j]=SHAPE.y
			columns[base+PATCH-WIDTH+j]=SHAPE.y
			columns[base+j*WIDTH]=SHAPE.y
			columns[base+j*WIDTH+WIDTH-1]=SHAPE.y
		_band(i,track.tangent(band.x),positions,rng)
		ends.append(positions.size())
	assert(positions.size()>=131072) # Minimum scheduled regional bed.
	var kinds:=PackedInt32Array()
	kinds.resize(positions.size())
	kinds.fill(1)
	_cached={"shape":SHAPE,"pitch":PITCH,"positions":positions,"kinds":kinds,
		"floor_columns":columns,"grid_origin":Vector3.ZERO,"regions":regions,"region_ends":ends}
	return _cached.duplicate()
