extends Node3D
## Three path-following competitors. Distances are unwrapped, so a lapped
## rival can still obstruct the player without corrupting the race order.

signal bumped(amount: float)

const Coupe = preload("res://art/coupe.gd")
const TOP := [30.,27.,24.]
const ACCEL := [9.9,9.1,8.3]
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
var _slide := PackedFloat32Array([0.,0.,0.])
var _distance := PackedFloat32Array([0.,0.,0.])
var _cooldown := PackedFloat32Array([0.,0.,0.])
var _dent := PackedFloat32Array([0.,0.,0.])
var _wear := PackedFloat32Array([0.,0.,0.])
var _braking := [false,false,false]

func build(track) -> void:
	_track = track
	for i in 3:
		var car := Coupe.new()
		add_child(car)
		car.build(colors[i],NUMBERS[i])
		_cars.append(car)
	reset()

func reset() -> void:
	for i in 3:
		progress[i] = GRID[i]
		finish_times[i] = 0.
		_speed[i] = 0.
		_lane[i] = 2.45*SIDE[i]
		_slide[i] = 0.
		_distance[i] = 0.
		_cooldown[i] = 0.
		_dent[i] = 0.
		_wear[i] = 0.
		_cars[i].set_offroad(_track.offroad)
		_braking[i] = false
		_present(i)

func _present(i: int) -> void:
	var s := progress[i]
	var yaw := -atan2(_slide[i],maxf(8.,_speed[i]))
	var basis: Basis = _track.surface_basis(s,_lane[i])
	var origin: Vector3 = _track.point(s,_lane[i])
	if _track.offroad: origin.y += .115
	_cars[i].transform = Transform3D(basis*Basis(Vector3.UP,yaw),origin)
	var steer := atan(2.64*_track.turn(s+1.5,4.))+yaw
	_cars[i].animate(_distance[i],steer,_braking[i],false,_dent[i])

func _follow(limit: float, gap: float, lateral: float, ahead_speed: float) -> float:
	if gap <= 0. or gap > 51. or absf(lateral) > 2.28: return limit
	var clear := maxf(0.,gap-5.2)
	var v := maxf(0.,ahead_speed)
	return minf(limit,minf(v+clear*1.56,sqrt(v*v+26.*clear)))

func _plan(i: int, dt: float, player, road_s: float) -> void:
	var s := progress[i]
	var side: float = SIDE[i]
	var curve: float = _track.turn(s+7.)
	var top: float = TOP[i]*(1.-.065*_wear[i])
	var limit := top
	var traction := 1.
	# Brake before reaching a tight turn. Rate is lower on the outside
	# of a bend, because more metres are travelled per centreline metre.
	for d in range(0,50,7):
		var k := absf(_track.turn(s+d,6.))
		var grip := 1.
		var local_limit := top
		if _track.offroad:
			# Read the actual rut under this lane, including upcoming fords.
			var p: Vector3 = _track.flat_point(s+d,_lane[i])
			var ground: Vector4 = _track.field.sample(p.x,p.z)
			var wet := smoothstep(.015,.23,ground.z)
			grip = clampf(ground.w*(1.-.23*wet-.12*ground.y),.5,1.)
			local_limit *= .91-.29*ground.y-.54*wet
			if d==0: traction = grip*.84
		var corner := maxf((13.-.5*i)*sqrt(grip),sqrt((11.9-1.45*i)*grip/maxf(.001,k)))
		var safe := minf(local_limit,corner)
		limit = minf(limit,sqrt(safe*safe+maxf(0.,d-4.)*26.*minf(traction,grip)))
	var target := clampf(2.81+.18*sin(.065*s+2.12*i)-side*curve*10.,2.31,3.43)
	var gap: float = _track.gap(road_s,s)
	var across: float = player.lane.y*side
	if absf(gap) < 24. and across > -.8 and finish_times[i] <= 0.:
		var room := (1.-smoothstep(5.,24.,absf(gap)))*smoothstep(-.8,.85,across)
		target = lerpf(target,3.45 if across<2.88 else 2.30,room)
	var scale := clampf(1.+_lane[i]*_track.turn(s),.70,1.30)
	var forward: Vector3 = _track.tangent(s)
	limit = _follow(limit,gap*scale,player.lane.y-_lane[i],player.velocity.dot(forward))
	for j in 3:
		if j == i: continue
		var ahead: float = _track.gap(progress[j],s)
		limit = _follow(limit,ahead*scale,_lane[i]-_lane[j],_speed[j])
	_braking[i] = _speed[i] > limit+.65
	var drive: float = ACCEL[i]*(1.-.10*_wear[i])
	_speed[i] = move_toward(_speed[i],limit,(15. if _speed[i]>limit else drive)*traction*dt)
	var aim := clampf(3.6*(side*target-_lane[i]),-2.3,2.3)*smoothstep(1.,7.,_speed[i])
	_slide[i] = move_toward(_slide[i],aim,9.*traction*dt)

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
	const HALF := Vector3(2.22,.575,1.01)
	var rival := _cars[i].transform
	var driver: Transform3D = player.pose
	var basis: Basis = _track.basis(progress[i])
	var velocity := basis.x*_speed[i]+basis.z*_slide[i]
	var contact := Contact.boxes(driver,HALF,player.KG,player.velocity,player.angular,
		rival,HALF,velocity,Vector4(175.,10.5,168.,.35),.16,minf(.052,dt+.021),
		Vector2(.31,.07),Vector2(.68,.46),Vector2(1.65,46.))
	if not contact: return
	player.force += contact.force
	player.torque += contact.torque
	player.strike(_strike_point(driver,rival,contact.normal),contact)
	var accel: Vector3 = contact.reaction()/player.KG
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
		var side: float = SIDE[i]
		if absf(_track.gap(old,player.lane.x)) < 8.: _contact(i,dt,player)
		# Allow for front/rear overhang when turning past roadside cargo.
		var edge := 3.45-minf(.29,absf(_track.turn(old,4.))*6.)
		var reach: float = (_lane[i]+dt*_slide[i])*side
		_lane[i] = side*clampf(reach,2.30,edge)
		if (reach>=edge and side*_slide[i]>0.) or (reach<=2.30 and side*_slide[i]<0.):
			_slide[i] = 0.
		var scale := clampf(1.+_lane[i]*_track.turn(old),.70,1.30)
		progress[i] += dt*_speed[i]/scale
		# Preserve car length in the same lane, including on the inside
		# of hairpins where the line travelled is shorter.
		for j in 3:
			if j == i or SIDE[j]!=SIDE[i]: continue
			var ahead: float = _track.gap(progress[j],old)
			if ahead>0. and (ahead+old-progress[i])*scale<4.75:
				progress[i] = old+ahead-4.75/scale
				_speed[i] = minf(_speed[i],_speed[j])
		_distance[i] += (progress[i]-old)*scale
		if finish_times[i]==0. and old<goal and progress[i]>=goal:
			var fraction := (progress[i]-goal)/(progress[i]-old)
			finish_times[i] = maxf(.001,elapsed-dt*fraction)
		_present(i)
