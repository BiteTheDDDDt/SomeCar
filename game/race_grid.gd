extends RefCounted
## Twelve world-space patches backed by one Z-packed resident grid. A
## full-height collar separates each patch from its neighbours in memory.
const Field := preload("res://game/desert_field.gd")
const SEED := "res://oasis.grid"
# Set PITCH to .0375 to use the wider, lower-density patches.
const PITCH := .025
const FINE := PITCH==.025
const SHAPE := Vector3i(832,128,832*12) if FINE else Vector3i(800,132,800*12)
const ORIGIN := Vector3.ZERO
const LAYER := SHAPE.x*SHAPE.z
const PATCH := SHAPE.x*SHAPE.x
const SIDE := SHAPE.x*PITCH
const BORDER := 10 if FINE else 27
const END := SHAPE.x-BORDER
const FORD_HALF := 8.3
const SAND_PER_PATCH := 345_000 if FINE else 70_000
const SAND_LAYERS := 8 if FINE else 5
const LEVEE := 12 if FINE else 8
# Station, side of the drift (zero for a full crest), local crest skew.
# Both grid resolutions keep the physical patches disjoint.
const RIDGES := [
	Vector3(37.,0.,.19),Vector3(183.,-1.,1.17),Vector3(268.,1.,1.23),
	Vector3(412.,0.,-.17),Vector3(459.,1.,.99),Vector3(586.,1.,-.95),
	Vector3(672.,0.,.21),Vector3(773.,-1.,-1.06)]
const RANKS := 128
const LAYER_COST := 8 if FINE else 13
static var _cached:Dictionary={}
static var _survey_hash:=0

# Prioritise the live dune when the verges extend beyond the vertical
# range. Leave clearance above its crest for airborne sand.
func _sand_base(field:Field,region:int,corner:Vector2) -> float:
	var a:=Vector2i(((corner-field.origin)/field.pitch).floor())
	var b:=Vector2i(((corner+Vector2.ONE*SIDE-field.origin)/field.pitch).ceil())
	var low:=INF
	var foot:=INF
	var crest:=-INF
	for z in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var i:=x+z*field.size.x
			var y:=field.cells[4*i]
			low=minf(low,y)
			if _cover(region,field.road[i],field.cells[4*i+1])>=12.:
				foot=minf(foot,y)
				crest=maxf(crest,y)
	return clampf(crest+.70-SHAPE.y*PITCH,low-10.*PITCH,foot-2.*PITCH)

# A continuous ridge broken by wind ripples. The opening windrow stretches
# across both tyre tracks from station 32 through the top of the first hill.
func _cover(region:int,road:Vector2,loose:float) -> float:
	if absf(road.x)>8.: return 0.
	var ridge:Vector3=RIDGES[region]
	var u:=road.y-ridge.x
	var d:=road.x
	var v:=0.
	var wave:=0.
	if region==0:
		u+=ridge.z*d-2.5
		wave=.19*cos(.838*u+.15*d)
		u=maxf(0.,absf(u)-5.5)/4.8
		v=(d+.22*sin(.74*road.y))/3.95
	elif ridge.y==0.:
		u+=ridge.z*d
		wave=.22*cos(1.4*u+.24*d+.36*sin(d))
		u/=4.9
		v=d/4.8
	else:
		d*=ridge.y
		u+=ridge.z*(d-4.)
		wave=.24*cos(1.18*u+.35*sin(d*1.25))
		u/=6.
		v=(d-1.65)/4.25
	return 64.*maxf(0.,1.-u*u-v*v+wave+.09*loose)

# A higher layer always loses priority to its support. Each ridge gets
# the same volume without random thinning or cutting off its far edge.
func _deposit(bins:Array[PackedInt32Array],positions:PackedInt32Array) -> void:
	var left:=SAND_PER_PATCH
	for rank in range(RANKS-1,-1,-1):
		for h in SAND_LAYERS:
			var key:=rank+h*LAYER_COST
			if key>=RANKS: break
			var group:=bins[key]
			if group.is_empty(): continue
			var count:=mini(left,group.size())
			if h==0 and count==group.size():
				positions.append_array(group)
			else:
				var stride:=float(group.size())/count
				for i in count: positions.append(group[floori(i*stride)]+h*LAYER)
			left-=count
			if left==0: return

# Cache each coarse sample once. Components are bed height in local cells,
# signed distance from the road centre, and priority for mobile sand.
func _row(field:Field,first:int,n:int,base:float,region:int) -> PackedVector3Array:
	var samples:=PackedVector3Array()
	samples.resize(n)
	for i in n:
		var road:=field.road[first+i]
		var slot:=(first+i)*4
		var cover:=_cover(region,road,field.cells[slot+1]) if region<RIDGES.size() else 0.
		samples[i]=Vector3((field.cells[slot]-base)/PITCH,road.x,cover)
	return samples

func _patch(field:Field,region:int,origin:Vector3,columns:PackedInt32Array,positions:PackedInt32Array) -> void:
	var bins:Array[PackedInt32Array]=[]
	var level:=0
	if region<RIDGES.size():
		for i in RANKS: bins.append(PackedInt32Array())
	else:
		var ford:=region-RIDGES.size()
		level=roundi((Field.BASIN[ford]+Field.DEPTH[ford]-origin.y)/PITCH)

	# Patches follow the exact centreline rather than snapping to survey
	# vertices. Clip the first/last tiles; the interior tiles are 30 by 30.
	var scale:=roundi(field.pitch/PITCH)
	var tiles:=ceili(float(END-BORDER)/scale)+1
	var point:=Vector2(origin.x,origin.z)+Vector2.ONE*((BORDER+.5)*PITCH)
	var uv:=(point-field.origin)/field.pitch
	var anchor:=Vector2i(uv.floor())
	var start:=Vector2.ONE*BORDER-(uv-Vector2(anchor))*scale
	var first:=anchor.x+anchor.y*field.size.x
	var top:=_row(field,first,tiles+1,origin.y,region)
	for j in tiles:
		var bottom:=_row(field,first+field.size.x,tiles+1,origin.y,region)
		var row:=start.y+j*scale
		var z0:=maxi(BORDER,ceili(row))
		var z1:=mini(END,ceili(row+scale))
		for k in tiles:
			var col:=start.x+k*scale
			var x0:=maxi(BORDER,ceili(col))
			var x1:=mini(END,ceili(col+scale))
			if x0>=x1: continue
			var a:=top[k]
			var b:=top[k+1]
			var c:=bottom[k]
			var d:=bottom[k+1]
			var active:=minf(minf(a.x,b.x),minf(c.x,d.x))<level+LEVEE if level>0 else maxf(maxf(a.z,b.z),maxf(c.z,d.z))>=1.
			for z in range(z0,z1):
				var t:=(z-row)/scale
				var v:=a.lerp(c,t)
				var step:=(b.lerp(d,t)-v)/float(scale)
				v+=step*(x0-col)
				var y:=v.x
				var offset:=region*PATCH+SHAPE.x*z
				if not active:
					for at in range(offset+x0,offset+x1):
						columns[at]=clampi(roundi(y),1,SHAPE.y)
						y+=step.x
				elif level>0:
					# The surface is one integer plane throughout a ford.
					# Continue the bank above it even where the land drops
					# away beyond the guard rail.
					var lateral:=v.y
					for at in range(offset+x0,offset+x1):
						var floor_y:=clampi(roundi(y),1,SHAPE.y)
						if absf(lateral)>FORD_HALF:
							floor_y=maxi(floor_y,level+LEVEE)
						elif floor_y<level:
							for h in range(floor_y,level): positions.append(at+h*LAYER)
						columns[at]=floor_y
						lateral+=step.y
						y+=step.x
				else:
					var cover:=v.z
					for at in range(offset+x0,offset+x1):
						var floor_y:=clampi(roundi(y),1,SHAPE.y)
						columns[at]=floor_y
						if cover>=1. and floor_y<=SHAPE.y-SAND_LAYERS:
							bins[mini(int(cover),RANKS-1)].append(at+floor_y*LAYER)
						cover+=step.z
						y+=step.x
		first+=field.size.x
		top=bottom
	if level==0: _deposit(bins,positions)

static func signature(field:Field) -> int:
	return hash([SHAPE,PITCH,RIDGES,SAND_PER_PATCH,SAND_LAYERS,LAYER_COST,field.origin,field.pitch,field.size,field.road,field.cells,field.fords])

func build(track) -> Dictionary:
	assert(LAYER*SHAPE.y<=0x40000000)
	var field:Field=track.field
	var survey_hash:=signature(field)
	if not _cached.is_empty() and survey_hash==_survey_hash: return _cached.duplicate()
	if FileAccess.file_exists(SEED):
		var file:=FileAccess.open_compressed(SEED,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		if file:
			var seed:Variant=file.get_var()
			if seed is Array and seed.size()==2 and seed[0]==survey_hash and seed[1] is Dictionary:
				_cached=seed[1]
				_survey_hash=survey_hash
				print("Loaded packed grid with ",_cached.positions.size()," particles")
				return _cached.duplicate()
	var columns:=PackedInt32Array()
	columns.resize(LAYER)
	columns.fill(SHAPE.y)
	var regions:=PackedVector3Array()
	var region_ends:=PackedInt32Array()
	var positions:=PackedInt32Array()
	var sand_count:=0
	for i in RIDGES.size()+field.fords.size():
		var ford:=i-RIDGES.size()
		var station:float=field.fords[ford] if ford>=0 else RIDGES[i].x
		# The first drift runs farther past its survey station than the
		# others. Centre the smaller patch on the full 32–47 m windrow.
		if FINE and i==0: station+=2.5
		var p:Vector3=track.flat_point(station)
		var corner:=Vector2(p.x,p.z)-Vector2.ONE*(SIDE*.5)
		var base:float=Field.BASIN[ford]-10.*PITCH if ford>=0 else _sand_base(field,i,corner)
		var origin:=Vector3(corner.x,base,corner.y)
		regions.append(origin)
		_patch(field,i,origin,columns,positions)
		region_ends.append(positions.size())
		if ford<0:
			if positions.size()-sand_count!=SAND_PER_PATCH:
				push_error("Insufficient room for sand in patch %d"%i)
			sand_count=positions.size()
	var kinds:=PackedInt32Array()
	kinds.resize(positions.size())
	kinds.fill(2)
	for i in sand_count: kinds[i]=1
	_cached={"positions":positions,"kinds":kinds,"floor_columns":columns,
		"grid_origin":ORIGIN,"regions":regions,"region_ends":region_ends}
	_survey_hash=survey_hash
	return _cached.duplicate()
