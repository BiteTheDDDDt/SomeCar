extends Node3D
## One clock per race. When a course has material deposits the solver
## advances the structure itself, six rigid steps for every material step.
signal state_updated(data:Dictionary)
const Structure=preload("res://addons/somevoxel/gpu/resident/structure.gd")
const Solver=preload("res://addons/somevoxel/gpu/resident/solver.gd")
const Grid=preload("race_grid.gd")
var rigid:=Structure.new()
var matter:=Solver.new()
var bed:Dictionary
var shape:=Grid.SHAPE
var pitch:=Grid.PITCH
var centres:=PackedVector2Array()
var wake_radius:=0.
var waterfall_region:=-1
var camera:Camera3D
var hz:=Structure.HZ
var operational:=false
var last_error:=""
var tick:=0
var sync:=false
var benchmark_all:=false
var active:=0
var awake:=0
var peak:=0
var linger:=PackedFloat32Array()
var totals:=PackedInt32Array([0,0,0])
var delta:=PackedInt32Array([0,0])

func _ready() -> void:
	add_child(rigid)
	add_child(matter)
	rigid.state_updated.connect(_receive)
	matter.state_updated.connect(_materials)

func load_track(_track,eye:Camera3D,materials:Dictionary) -> void:
	camera=eye
	bed=materials
	shape=bed.get("shape",Grid.SHAPE)
	pitch=bed.get("pitch",Grid.PITCH)
	waterfall_region=bed.get("waterfall_region",-1)
	centres.clear()
	hz=Structure.HZ if bed.is_empty() else roundi(1./Solver.DT)
	if bed.is_empty(): return
	# Slabs share a footprint but can have different world-space origins.
	# Include the corners plus a car length before the nose reaches them.
	var half:=Vector2(shape.x,float(shape.z)/bed.regions.size())*(pitch*.5)
	wake_radius=ceilf(half.length())+5.
	for origin:Vector3 in bed.regions:
		centres.append(Vector2(origin.x,origin.z)+half)
	print("Resident bed ",bed.positions.size()," IDs, sand=",bed.kinds.count(1)," water=",bed.kinds.count(2))

func _receive(data:Dictionary) -> void:
	if not sync: state_updated.emit(data)

func _materials(data:Dictionary) -> void:
	if not sync and data.has("structure"): _receive(data.structure)

func contacts(snapshot:Dictionary) -> void:
	if bed.is_empty(): return
	for i in 2: delta[i]=snapshot.exchange[13+i]-totals[i]
	for i in 3: totals[i]=snapshot.exchange[13+i]

func place(center:Vector3,q:Quaternion) -> Dictionary:
	return rigid.place_compound(center,q) if bed.is_empty() else matter.place_compound(center,q)

func initialize(assembly:Structure.Assembly) -> bool:
	tick=0
	totals.fill(0)
	delta.fill(0)
	linger.resize(centres.size())
	linger.fill(0.)
	active=0
	awake=0
	peak=0
	if bed.is_empty():
		operational=rigid.initialize(assembly)
		last_error=rigid.last_error
		return operational
	var seed:=bed.duplicate()
	seed.structure=assembly
	# The occupied voxel is a coarse parcel with free space around it.
	# Fill fractions scale its mass on both sides of each impulse.
	seed.coupling=Vector4(1550.*.47,1000.*.55,2450.,5.)
	matter.position=bed.get("grid_origin",Grid.ORIGIN)
	operational=matter.initialize(shape,pitch,seed.positions.size(),seed)
	last_error=matter.last_error
	if operational:
		matter.set_draw_camera(camera)
		matter.set_fine_surface(true)
		matter.set_water_tint(Color("#0788ad"),Color("#40d3e1"))
	return operational

# Retain all material IDs on the device. Wake intersecting deposits
# before the nose arrives, and let the plume settle behind the car.
func nearby(p:Vector3,v:Vector3,dt:float) -> void:
	if bed.is_empty(): return
	if benchmark_all:
		active=-1
		awake=bed.positions.size()
		peak=awake
		return
	var here:=Vector2(p.x,p.z)
	var ahead:=here+Vector2(v.x,v.z).limit_length(45.)*.36
	active=0
	awake=0
	for i in centres.size():
		var centre:=centres[i]
		var nearest:=Geometry2D.get_closest_point_to_segment(centre,here,ahead) if here!=ahead else here
		# The falling water is visible far beyond the edge of its basin.
		var radius:=76. if i==waterfall_region else wake_radius
		if centre.distance_squared_to(nearest)<radius*radius:
			linger[i]=.68
		else: linger[i]=maxf(0.,linger[i]-dt)
		if linger[i]<=0.: continue
		active|=1<<i
		awake+=bed.region_ends[i]-(bed.region_ends[i-1] if i>0 else 0)
	peak=maxi(peak,awake)

func step(steps:int,publish:bool,controls:PackedVector4Array,force:Vector3,torque:Vector3,strikes:PackedVector4Array) -> void:
	sync=not publish
	if bed.is_empty():
		rigid.step(steps,publish,controls,force,torque,strikes)
		tick=rigid.tick
	else:
		matter.step(steps,{"active_regions":active,"controls":controls,"force":force,"torque":torque,"strikes":strikes},Vector3.ZERO,false)
		tick=matter.tick*Solver.GridExchange.GRID_RATIO

func debug_snapshot(full:=false) -> Dictionary:
	if bed.is_empty(): return rigid.debug_snapshot(full)
	return matter.debug_structure(full)

func shutdown() -> void:
	rigid.shutdown()
	matter.shutdown()
	bed.clear()
	operational=false
