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
		_braking[i] = false
		_present(i)

func _present(i: int) -> void:
	var s := progress[i]
	var yaw := -atan2(_slide[i],maxf(8.,_speed[i]))
	var basis: Basis = _track.basis(s).rotated(Vector3.UP,yaw)
	_cars[i].transform = Transform3D(basis,_track.point(s,_lane[i]))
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
	var limit: float = TOP[i]
	# Brake before reaching a tight turn. Rate is lower on the outside
	# of a bend, because more metres are travelled per centreline metre.
	for d in range(0,50,7):
		var k := absf(_track.turn(s+d,6.))
		var corner := maxf(13.-.5*i,sqrt((11.9-1.45*i)/maxf(.001,k)))
		limit = minf(limit,sqrt(corner*corner+maxf(0.,d-4.)*26.))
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
	_speed[i] = move_toward(_speed[i],limit,(15. if _speed[i]>limit else ACCEL[i])*dt)
	var aim := clampf(3.6*(side*target-_lane[i]),-2.3,2.3)*smoothstep(1.,7.,_speed[i])
	_slide[i] = move_toward(_slide[i],aim,9.*dt)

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
		if n.dot(basis.x) > .65: _dent[i] = minf(.22,_dent[i]+.08*weight)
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
