extends Node3D
## Three path-following competitors. Distances are unwrapped, so a lapped
## rival can still obstruct the player without corrupting the race order.

signal bumped(amount: float)

const Coupe = preload("res://art/coupe.gd")
# Different strengths let the three drivers trade places. Blue is quick
# on exits, yellow brakes late, violet launches from pole.
const TOP := [32.5,30.5,29.5]
const ACCEL := [12.6,11.9,12.2]
const CORNER := [12.,10.3,10.6]
const BRAKE := [13.,14.,12.]
const PACE := [.91,1.022,1.082]
var difficulty := 1
const GRID := [4.,9.,14.]
const SIDE := [-1.,1.,-1.]
const NUMBERS := [16,42,81]
var progress := PackedFloat32Array([4.,9.,14.])
var colors: Array[Color] = [Color("#00b5e4"),Color("#ffce16"),Color("#9056ef")]
var finish_times := PackedFloat32Array([0.,0.,0.])
var _track
var _cars: Array[Coupe] = []
var _speed := PackedFloat32Array([0.,0.,0.])
var _lane := PackedFloat32Array([0.,0.,0.])
var _side := PackedFloat32Array(SIDE)
var _centres := PackedFloat32Array()
var _commit := PackedFloat32Array([0.,0.,0.])
var _slide := PackedFloat32Array([0.,0.,0.])
var _distance := PackedFloat32Array([0.,0.,0.])
var _cooldown := PackedFloat32Array([0.,0.,0.])
var _dent := PackedFloat32Array([0.,0.,0.])
var _wear := PackedFloat32Array([0.,0.,0.])
var _braking := [false,false,false]
var _height := PackedFloat32Array([0.,0.,0.])
var _vertical_speed := PackedFloat32Array([0.,0.,0.])
var _up := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP])

const Vehicle=preload("vehicle.gd")
const NEAR:=25.
const BOXES:=5 # Four tyre patches and the lower hull of each car
const BOX_COUNT:=3*BOXES
var trucks:Array[bool]=[]
var specs:Array[Vehicle]=[]
var _last:=PackedVector3Array()
var _grounded:=[true,true,true]
var _wet:=PackedFloat32Array([0.,0.,0.])
var _resistance:=PackedFloat32Array([0.,0.,0.])
var _reaction:=PackedFloat32Array([0.,0.,0.])
var _slope:=PackedFloat32Array([0.,0.,0.])
var _rolling:=PackedFloat32Array([0.,0.,0.])
var impulse:=PackedFloat32Array([0.,0.,0.])

func build(track,mask:int) -> void:
	_track=track
	lineup(mask)

func lineup(mask:int) -> void:
	for car in _cars: car.free()
	_cars.clear()
	specs.clear()
	trucks.clear()
	for i in 3:
		var truck:=(mask&(1<<i))!=0
		trucks.append(truck)
		specs.append(Vehicle.new(truck,_track.offroad))
		var car:=Coupe.new()
		add_child(car)
		car.build(colors[i],NUMBERS[i],truck)
		_cars.append(car)

func telemetry(i:int) -> Vector3:
	return Vector3(_speed[i],_resistance[i],_wet[i])

# The pilot plans a path. Supply the actual tyre and belly motion to the
# active particle beds. Distant cars use the terrain estimate alone.
func colliders(player:Vector3,dt:float) -> PackedVector4Array:
	var shapes:=PackedVector4Array()
	shapes.resize(BOX_COUNT*4)
	for i in 3:
		var t:=_cars[i].transform
		if t.origin.distance_squared_to(player)>NEAR*NEAR: continue
		var spec:=specs[i]
		var basis:Basis=_track.basis(progress[i])
		var v:=basis.x*_speed[i]+basis.z*_slide[i]+Vector3.UP*_vertical_speed[i]
		var q:=t.basis.get_rotation_quaternion()
		for j in BOXES:
			var half:=Vector3(1.98,.13,spec.half.z*.88)
			var p:=Vector3(0.,spec.clearance+half.y,0.)
			if j<4:
				half=Vector3(spec.radius*.64,spec.radius*.69,spec.width)
				p=Vector3(spec.AXLE if j<2 else -spec.AXLE,half.y-spec.lift,spec.lateral*(-1. if j%2==0 else 1.))
			var at:=t*p-v*dt
			var k:=4*(i*BOXES+j)
			shapes[k]=Vector4(at.x,at.y,at.z,1./spec.kg)
			shapes[k+1]=Vector4(q.x,q.y,q.z,q.w)
			shapes[k+2]=Vector4(v.x,v.y,v.z,0.)
			shapes[k+3]=Vector4(half.x,half.y,half.z,0.)
	return shapes

# Use cumulative impulse differences so an asynchronous pose packet may
# skip steps without losing or applying the same reaction twice.
func reaction(current:PackedVector3Array,dt:float) -> void:
	for i in 3:
		var push:=Vector3.ZERO
		for j in BOXES:
			var k:=i*BOXES+j
			push+=current[k]-_last[k]
		impulse[i]+=push.length()
		var dv:=push/specs[i].kg
		var basis:Basis=_track.basis(progress[i])
		var along:=dv.dot(basis.x)
		_speed[i]=maxf(0.,_speed[i]+along)
		_slide[i]=clampf(_slide[i]+dv.dot(basis.z),-4.25,4.25)
		_reaction[i]=lerpf(_reaction[i],maxf(0.,-along/dt),1.-exp(-12.*dt))
		_resistance[i]=_rolling[i]+_reaction[i]
	_last=current

func set_centres(stations: PackedFloat32Array) -> void:
	_centres = stations

func reset() -> void:
	_last=PackedVector3Array()
	_last.resize(BOX_COUNT)
	for i in 3:
		_slope[i]=0.
		_wet[i]=0.
		_rolling[i]=0.
		_reaction[i]=0.
		_resistance[i]=0.
		impulse[i]=0.
		_grounded[i]=true
		progress[i] = GRID[i]
		finish_times[i] = 0.
		_speed[i] = 0.
		_side[i] = SIDE[i]
		_commit[i] = 0.
		_lane[i] = 2.45*SIDE[i]
		_slide[i] = 0.
		_distance[i] = 0.
		_cooldown[i] = 0.
		_dent[i] = 0.
		_wear[i] = 0.
		_cars[i].set_offroad(_track.offroad)
		_braking[i] = false
		_present(i)

# The lane planner owns horizontal motion. Recover the contact plane from
# the four tyre footprints so both cross-slope and steering affect lift.
func _offroad_pose(i: int, dt: float, flat: Basis, origin: Vector3) -> Transform3D:
	var spec:=specs[i]
	var ax:=flat.x*spec.AXLE
	var side:=flat.z*spec.lateral
	var y:=PackedFloat32Array()
	var deepest:=0.
	for offset:Vector3 in [ax-side,ax+side,-ax-side,-ax+side]:
		var p:=origin+offset
		var surf:Vector4=_track.field.sample(p.x,p.z)
		y.append(surf.x-surf.y*(.027 if spec.truck else .046))
		deepest=maxf(deepest,surf.z)
	var support:=(y[0]+y[1]+y[2]+y[3])*.25+spec.lift
	var grade:=((y[0]-y[2])+(y[1]-y[3]))/(4.*spec.AXLE)
	var bank:=((y[1]-y[0])+(y[3]-y[2]))/(4.*spec.lateral)
	var normal:=(Vector3.UP-flat.x*grade-flat.z*bank).normalized()
	var speed := Vector2(_speed[i],_slide[i]).length()
	# A wheel can push up but cannot pull a car down over a crest.
	var falling := _height[i]+(_vertical_speed[i]-.5*9.81*dt)*dt
	_grounded[i]=dt<=0. or falling<=support
	if _grounded[i]:
		_height[i] = support
		_vertical_speed[i] = grade*speed
	else:
		_height[i] = falling
		_vertical_speed[i] -= 9.81*dt
		var pitch := clampf(_vertical_speed[i]/maxf(speed,5.),-.36,.36)
		normal = (Vector3.UP-flat.x*pitch).normalized()
	_slope[i]=grade
	_wet[i]=maxf(0.,deepest-(_height[i]-support))
	# Avoid constructing a rotation about a near-zero axis on flat sand.
	_up[i] = normal if dt<=0. else _up[i].lerp(normal,1.-exp(-18.*dt)).normalized()
	var right := flat.x.cross(_up[i]).normalized()
	origin.y = _height[i]
	return Transform3D(Basis(_up[i].cross(right),_up[i],right),origin)

func _present(i: int, dt:=0.) -> void:
	var s := progress[i]
	var yaw := -atan2(_slide[i],maxf(8.,_speed[i]))
	var basis: Basis = _track.basis(s)*Basis(Vector3.UP,yaw)
	var origin: Vector3 = _track.flat_point(s,_lane[i])
	_cars[i].transform = _offroad_pose(i,dt,basis,origin) if _track.offroad else Transform3D(basis,origin)
	var steer := atan(2.64*_track.turn(s+1.5,4.))+yaw
	_cars[i].animate(_distance[i],steer,_braking[i],false,_dent[i])

func _follow(limit: float, gap: float, lateral: float, ahead_speed: float, reserve:=0.) -> float:
	if gap <= 0. or gap > 60. or absf(lateral) > 2.40: return limit
	var clear := maxf(0.,gap-5.65-reserve)
	var v := maxf(0.,ahead_speed)
	return minf(limit,minf(v+clear*1.45,sqrt(v*v+22.*clear)))

# Keep an opening to turn into, even if a stopped car is next to a wall.
func _turn_space(stopped: float, scale: float) -> float:
	var reserve := 6.
	for station in _centres:
		var before: float = _track.gap(stopped,station)
		if before> -10. and before<24.:
			reserve = maxf(reserve,(before+24.)*scale-5.65)
	return reserve

# Reserve a clear stretch for crossing the middle. Check the swept gap
# of both the driver and any rival approaching the destination lane.
func _can_pass(i: int, gap: float, across: float, delta_v: float) -> bool:
	if _commit[i]>0. or _lane[i]*_side[i]<2.3: return false
	if across<1.9 and absf(gap+delta_v)<10.+absf(delta_v): return false
	for j in 3:
		if j==i: continue
		var ahead: float = _track.gap(progress[j],progress[i])
		if _side[i]*_side[j]>0. and _lane[j]*_side[i]>2.:
			if ahead>0. and ahead<10. and _speed[j]<6.: return false
			continue
		var rel := _speed[j]-_speed[i]
		if absf(ahead+rel)<9.+absf(rel): return false
	for station in _centres:
		var clear: float = _track.gap(station,progress[i])
		if clear> -5. and clear<20.+2.*_speed[i]: return false
	return true

func _plan(i: int, dt: float, player, road_s: float) -> void:
	var s := progress[i]
	var side := _side[i]
	# Fixed driver pace for each difficulty. Scaling accelerations with
	# speed squared keeps the braking distances and corner radii coherent.
	var pace_factor: float = PACE[clampi(difficulty,0,2)]
	# Longer, firm approaches in the mountain stage allow higher entry speeds.
	if _track.stunt: pace_factor *= 1.12
	# Continuous loose sand and broad fords slow the field even between crests.
	if _track.tide: pace_factor *= .96
	var effort := pace_factor*pace_factor
	var top: float = TOP[i]*pace_factor*(1.-.065*_wear[i])
	if trucks[i]: top*=1.02 if _track.offroad else .92
	var limit := top
	var traction := 1.
	# Brake before reaching a tight turn. Rate is lower on the outside
	# of a bend, because more metres are travelled per centreline metre.
	for d in range(0,54,5):
		var bend: float = _track.turn(s+d,6.)
		var radius_factor := clampf(1.+_lane[i]*bend,.70,1.30)
		var grip := 1.
		var local_limit := top
		if _track.offroad:
			# Read the actual rut under this lane, including upcoming fords.
			var p: Vector3 = _track.flat_point(s+d,_lane[i])
			var ground: Vector4 = _track.field.sample(p.x,p.z)
			var wet := smoothstep(.015,.23,ground.z)
			grip = clampf(ground.w*(1.-.16*wet-.09*ground.y),.55,1.)
			local_limit *= .82-.19*ground.y-(.27 if trucks[i] else .31)*wet
			if d==0: traction = grip
		var corner := sqrt(CORNER[i]*effort*grip*radius_factor/maxf(.001,absf(bend)))
		if trucks[i]: corner*=.92
		var safe := minf(local_limit,corner)
		limit = minf(limit,sqrt(safe*safe+maxf(0.,d-3.)*2.*BRAKE[i]*effort*minf(traction,grip)))
	var gap: float = _track.gap(road_s,s)
	var across: float = player.lane.y*side
	var scale := clampf(1.+_lane[i]*_track.turn(s),.70,1.30)
	var forward: Vector3 = _track.tangent(road_s)
	var pace: float = player.velocity.dot(forward)
	# Leave turning space behind a stopped driver while waiting for a
	# clear passing lane. Release that space once the manoeuvre starts.
	var waiting := 1.-smoothstep(1.,10.,player.velocity.length())
	var in_lane := across>1.9 and across<5.2
	var warning := 24.+84.*waiting
	var reserve := waiting*_turn_space(road_s,scale) if in_lane and waiting>0. and gap>0. and gap<warning else 0.
	var follow := _follow(limit,gap*scale,player.lane.y-_lane[i],pace,reserve)
	var blocked := in_lane and gap>0. and gap<warning and limit>pace+1.
	for j in 3:
		if j == i: continue
		var ahead: float = _track.gap(progress[j],s)
		follow = _follow(follow,ahead*scale,_lane[i]-_lane[j],_speed[j])
		if ahead>0. and ahead<20. and _lane[j]*side>1.9 and limit>_speed[j]+.65:
			blocked = true
	_commit[i] = maxf(0.,_commit[i]-dt)
	var closing_lane := gap>0. and gap<warning and across< -1.9 and across> -5.2 and limit>pace
	if blocked and not closing_lane and _can_pass(i,gap,across,pace-_speed[i]):
		side = -side
		_side[i] = side
		_commit[i] = 3.
		across = -across
	_braking[i] = _speed[i] > follow+.65
	var drive:float=ACCEL[i]*(1.-.10*_wear[i])
	if trucks[i]: drive*=1.06 if _track.offroad else .92
	if not _track.offroad:
		_speed[i]=move_toward(_speed[i],follow,(16. if _speed[i]>follow else drive)*effort*dt)
	elif _grounded[i]:
		var speed:=_speed[i]
		# Soil compaction and grade apply even when a driver has not
		# reached the planned corner speed. Use drag in distant fords
		# where the GPU bed sleeps, never add it to measured recoil.
		var drag:=0.
		if _track.offroad:
			var tyre:Vector3=_track.flat_point(s,_lane[i])
			var loose:float=_track.field.sample(tyre.x,tyre.z).y
			var sink:=loose*(.027 if trucks[i] else .046)
			drag=sink*(19.+.58*speed)
			var immersion:=clampf(_wet[i]/specs[i].radius,0.,1.)
			var far:=float(_cars[i].position.distance_squared_to(player.pose.origin)>NEAR*NEAR)
			drag+=far*immersion*speed*speed*(.067 if trucks[i] else .08)
			traction*=1.-.48*immersion
		_rolling[i]=drag
		var throttle:=clampf((follow-speed)*3.5,-16.,drive)
		var gravity:=9.81*_slope[i]/sqrt(1.+_slope[i]*_slope[i])
		_speed[i]=maxf(0.,speed+(throttle*effort*traction-drag-gravity)*dt)
	else:
		_rolling[i]=0.
		return
	# Move towards the inside at the apex and let the line open on exit.
	var curve: float = _track.turn(s+5.)
	var entry: float = _track.turn(s+22.)
	var target := clampf(2.8-side*(curve*19.-entry*8.),2.31,3.27)
	if absf(gap)<24. and across> -1. and across<5.2:
		var avoid := (1.-smoothstep(6.,24.,absf(gap)))*smoothstep(-1.,.6,across)
		target = lerpf(target,3.33 if across<2.88 else 2.31,avoid)
	var rate := minf(4.25,.58*_speed[i])
	var aim := clampf(3.6*(side*target-_lane[i]),-rate,rate)
	_slide[i] = move_toward(_slide[i],aim,12.*traction*dt)

# Use the centre of the overlapping edge on the struck side. The normal
# points towards the driver, so its opposite selects the loaded panel.
func _strike_point(driver: Transform3D, rival: Transform3D, normal: Vector3) -> Vector3:
	var other := driver.affine_inverse()*rival
	var towards := driver.basis.transposed()*(-normal)
	var span := other.basis.x.abs()*2.22+other.basis.z.abs()*1.01
	var low := (other.origin-span).max(Vector3(-2.22,0.,-1.01))
	var high := (other.origin+span).min(Vector3(2.22,0.,1.01))
	var mid := (low+high)*.5
	if absf(towards.x)>=absf(towards.z):
		return Vector3(2.12*signf(towards.x),.5,clampf(mid.z,-.9,.9))
	return Vector3(clampf(mid.x,-2.12,2.12),.5,.9*signf(towards.z))

func _contact(i: int, dt: float, player) -> void:
	const Contact = preload("res://addons/somevoxel/gpu/resident/planar_contact.gd")
	var spec:=specs[i]
	var rival := _cars[i].transform
	var driver: Transform3D = player.pose
	var basis: Basis = _track.basis(progress[i])
	var velocity := basis.x*_speed[i]+basis.z*_slide[i]
	if _track.offroad: velocity.y = _vertical_speed[i]
	var contact := Contact.boxes(driver,player.car.half,player.car.kg,player.velocity,player.angular,
		rival,spec.half,velocity,Vector4(175.,10.5,168.,.35),.16,minf(.052,dt+.021),
		Vector2(.31,.07),Vector2(.68,.46),Vector2(1.65,46.))
	if not contact: return
	player.force += contact.force
	player.torque += contact.torque
	player.strike(_strike_point(driver,rival,contact.normal),contact)
	var accel: Vector3 = contact.reaction()/spec.kg
	_speed[i] = clampf(_speed[i]+accel.dot(basis.x)*dt,0.,TOP[i]+6.)
	_slide[i] = clampf(_slide[i]+accel.dot(basis.z)*dt,-3.7,3.7)
	progress[i] -= contact.correction.dot(basis.x)
	_lane[i] -= contact.correction.dot(basis.z)
	var closing := contact.closing
	var n := contact.normal
	if closing > 1.1 and _cooldown[i] <= 0.:
		var weight := clampf(.075+closing*.054,0.,1.)
		_cooldown[i] = .32
		var frontal := smoothstep(.16,.88,n.dot(rival.basis.x))
		_dent[i] = minf(.34,_dent[i]+.139*weight*frontal)
		_wear[i] = minf(1.,_wear[i]+.24*weight)
		bumped.emit(weight)

func advance(dt: float, elapsed: float, player, travel: float) -> void:
	if dt<=0.: return
	var goal: float = _track.LINE+3.*_track.length_m
	for i in 3:
		_cooldown[i] = maxf(0.,_cooldown[i]-dt)
		_plan(i,dt,player,travel)
	for i in 3:
		var old := progress[i]
		if absf(_track.gap(old,player.lane.x)) < 8.: _contact(i,dt,player)
		# Allow for front/rear overhang when turning past roadside cargo.
		var edge := 3.45-minf(.29,absf(_track.turn(old,4.))*6.)
		var reach := _lane[i]+dt*_slide[i]
		_lane[i] = clampf(reach,-edge,edge)
		if absf(reach)>=edge and reach*_slide[i]>0.: _slide[i] = 0.
		var scale := clampf(1.+_lane[i]*_track.turn(old),.70,1.30)
		progress[i] += dt*_speed[i]/scale
		# Preserve car length in the same lane, including on the inside
		# of hairpins where the line travelled is shorter.
		for j in 3:
			if j == i or absf(_lane[i]-_lane[j])>2.36: continue
			var ahead: float = _track.gap(progress[j],old)
			if ahead>0. and (ahead+old-progress[i])*scale<4.75:
				progress[i] = maxf(old,old+ahead-4.75/scale)
				_speed[i] = minf(_speed[i],_speed[j])
		_distance[i] += (progress[i]-old)*scale
		if finish_times[i]==0. and old<goal and progress[i]>=goal:
			var fraction := (progress[i]-goal)/(progress[i]-old)
			finish_times[i] = maxf(.001,elapsed-dt*fraction)
		_present(i,dt)
