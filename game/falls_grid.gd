extends RefCounted
## Two short sand bars, four pools and a recirculating curtain of water.
## The pool and the waterfall share the same cells and collision pass.
const Field=preload("desert_field.gd")
const PITCH:=.0375
const EDGE:=560
const SHAPE:=Vector3i(EDGE,296,EDGE*6)
const PLANE:=SHAPE.x*SHAPE.z
const SLAB:=EDGE*EDGE
const HALF:=EDGE*PITCH*.5
const SEED:="res://falls.grid"
const FALLS:=2
const STREAMS:=4
const MOUTH:=Vector3i(165,4,1)
const VEL:=Vector3(0.,-.8,5.6)
const SPREAD:=Vector3(.18,.35,.7)
const DRAIN:=.42
var positions:=PackedInt32Array()
var heights:=PackedInt32Array()
var origins:=PackedVector3Array()
var ends:=PackedInt32Array()
var speeds:=PackedFloat32Array()
var loops:Array=[]

static func signature(field:Field) -> int:
	return hash([SHAPE,PITCH,field.cells,field.fords,MOUTH,STREAMS,VEL,SPREAD,DRAIN])

func _bed(track,region:int,station:float) -> void:
	var field:Field=track.field
	var pool:=region>=FALLS
	var basin:=region-FALLS
	var p:Vector3=track.point(station)
	var low:float=Field.BASIN[basin]-.45 if pool else p.y-3.
	var level:=roundi((.45+Field.DEPTH[basin])/PITCH) if pool else 0
	var origin:=Vector3(p.x-HALF,low,p.z-HALF)
	origins.append(origin)
	var across:Vector3=track.right(station)
	# Survey at terrain grid crossings. Interpolate once per row
	# between adjacent knots rather than resampling every voxel.
	for z in range(5,EDGE-5):
		var wz:=origin.z+(z+.5)*PITCH
		var x:=5
		while x<EDGE-5:
			var wx:=origin.x+(x+.5)*PITCH
			var u:=(wx-field.origin.x)/field.pitch
			var next:=mini(EDGE-5,x+maxi(1,ceili((floorf(u)+1.-u)*field.pitch/PITCH)))
			var edge:=field.origin.x+(floorf(u)+1.)*field.pitch
			var from:=(field.sample(wx,wz).x-low)/PITCH
			var step:=(field.sample(edge,wz).x-low-PITCH*from)/maxf(.00001,edge-wx)
			for j in range(x,next):
				var index:=region*SLAB+z*EDGE+j
				var y:=clampi(roundi(from),1,SHAPE.y-6)
				var dx:=(j+.5)*PITCH-HALF
				var dz:=wz-p.z
				var side:=across.x*dx+across.z*dz
				if pool:
					if absf(side)>8.25: y=maxi(level+9,y)
					for h in range(y,level): positions.append(index+PLANE*h)
				else:
					var ahead:=across.z*dx-across.x*dz
					var bank:=1.-pow((ahead+.35*side)/3.3,2.)-pow((side-.9)/5.4,2.)
					var height:=clampi(roundi(3.5*bank+.42*sin(4.*side+ahead)),0,4)
					for h in height: positions.append(index+PLANE*(y+h))
				heights[index]=y
				from+=step
			x=next

func _curtain(station:float) -> void:
	var origin:=origins[FALLS]
	var surface:float=Field.BASIN[0]+Field.DEPTH[0]
	var source:=Vector3(station,surface+8.,-7.)
	var first:=positions.size()
	speeds.resize(3*first)
	var used:={}
	var rng:=RandomNumberGenerator.new()
	rng.seed=1014
	# Seed the water in flight, including velocity. Once the level
	# starts the material solver transports and recycles the same IDs.
	for x in MOUTH.x:
		for jet in STREAMS:
			var p:=source+Vector3((x-MOUTH.x/2)*PITCH,(jet-1.5)*PITCH,0.)
			var velocity:=VEL+Vector3(rng.randf_range(-.16,.16),rng.randf_range(-.32,.32),rng.randf_range(-.7,.7))
			for tick in 165:
				if p.y<surface+.34: break
				var cell:=Vector3i(((p-origin)/PITCH).floor())
				var index:=FALLS*SLAB+cell.z*EDGE+cell.x
				var addr:=index+PLANE*cell.y
				if cell.y>=heights[index] and not used.has(addr):
					used[addr]=true
					positions.append(addr)
					speeds.append(velocity.x)
					speeds.append(velocity.y)
					speeds.append(velocity.z)
				velocity=(velocity+Vector3.DOWN*9.81/120.)*.996
				p+=velocity/120.
	loops.append({"first":first,"end":positions.size(),"source":source,"size":MOUTH,
		"drain_y":surface+DRAIN,"velocity":VEL,"spread":SPREAD})

func build(track) -> Dictionary:
	var field:Field=track.field
	if FileAccess.file_exists(SEED):
		var file:=FileAccess.open_compressed(SEED,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		if file:
			var data:Variant=file.get_var()
			if data is Array and data.size()==2 and data[0]==signature(field) and data[1] is Dictionary:
				print("Loaded packed falls grid with ",data[1].positions.size()," particles")
				return data[1]
	heights.resize(PLANE)
	heights.fill(SHAPE.y)
	for station:float in [28.,662.]:
		_bed(track,ends.size(),station)
		ends.append(positions.size())
	var sand_count:=positions.size()
	for i in 4:
		_bed(track,FALLS+i,field.fords[i])
		if i==0: _curtain(field.fords[i])
		ends.append(positions.size())
	var kinds:=PackedInt32Array()
	kinds.resize(positions.size())
	kinds.fill(2)
	for i in sand_count: kinds[i]=1
	speeds.resize(positions.size()*3)
	return {"positions":positions,"kinds":kinds,"floor_columns":heights,
		"grid_origin":Vector3.ZERO,"regions":origins,"region_ends":ends,
		"water_loops":loops,"velocities":speeds,"waterfall_region":FALLS,
		"pitch":PITCH,"shape":SHAPE}
