extends RefCounted
## Driving policy and car specification. The rigid state and tyre response
## belong to SomeVoxel. No controller writes a vehicle pose while racing.
const Physics=preload("res://addons/somevoxel/gpu/resident/structure.gd")
const Rig=Physics.Assembly.Compound
const Shell=preload("res://art/coupe.gd")
const NAMES:=["左前包围","右前包围","引擎盖","左车门","右车门","左后包围","右后包围","尾翼"]
const Vehicle=preload("vehicle.gd")
var car:Vehicle
# Road speed at the top of each gear, in metres per second.
const SHIFT_SPEED:=[10.,17.,24.,31.5,40.,51.]
var rig:=PackedFloat32Array()
var strikes:=PackedVector4Array()
var detached:=0
var integrity:=1.
var wet:=0.
var sink:=0.
var shear:=0.
var track
var pose:=Transform3D.IDENTITY
var velocity:=Vector3.ZERO
var angular:=Vector3.ZERO
var controls:=PackedVector4Array()
var force:=Vector3.ZERO
var torque:=Vector3.ZERO
var lane:=Vector3.ZERO
var steer:=0.
var spin:=0.
var rear_spin:=0.
var speed:=0.
var longitudinal:=0.
var throttle:=0.
var braking:=false
var boosting:=false
var skid:=0.
var gear:=1
var rpm:=1000.
var crush:=0.
var nitro:=.6
var rail_timer:=0.
var turn_sign:=0
var corner_speed:=0.
var brake_zone:=false
var assists:=false
var boundary_hits:=0
var slip_angle:=0.
var drifting:=false
var drift_distance:=0.
var drift_reward:=0.
var reward_time:=0.
var grounded:=false
var supported:=false
var air_time:=0.
var air_distance:=0.
var air_peak:=0.
var air_gap:=0.
var landed:=0.
var _turn:=0.
var _pedal:=0.
var _reverse_hold:=0.
var _entry:=0.
var _direction:=0.
var _rear_pressure:=0.
var _overspeed:=0.
var drift_charge:=0.
var drift_tier:=0
var tier_flash:=0.
var burst_time:=0.
var burst_duration:=0.
var _held_slide:=false
var _dry_time:=0.
var _float_time:=0.

func _init(t,truck:=false) -> void:
	track=t
	car=Vehicle.new(truck,t.offroad)

func setup(s:=0.,offset:=0.) -> Rig:
	var spec:=Rig.new()
	var rot:Basis=track.surface_basis(s,offset)
	var pos:Vector3=track.point(s,offset)+rot*(car.com+Vector3.UP*car.lift)
	var inertia:=Vector3(.78,2.13,2.02) if car.truck else Vector3(.51,1.87,1.8)
	if not spec.initialize(pos,Vector3.ZERO,rot.get_rotation_quaternion(),car.kg,car.com,inertia,.29): return null
	var profile:=PackedVector2Array([Vector2(-2.19,.185),Vector2(2.08,.185),Vector2(2.225,.33),
		Vector2(2.15,.6),Vector2(1.12,.77),Vector2(.43,1.21),Vector2(-.77,1.25),
		Vector2(-1.69,.87),Vector2(-2.19,.73)])
	var height:=Vector2(-.9,.28)
	var spacing:=Vector2(.30,.25)
	if car.truck:
		profile=PackedVector2Array([Vector2(-2.14,.395),Vector2(1.86,.395),Vector2(2.25,.69),
			Vector2(2.21,1.04),Vector2(.9,1.2),Vector2(.37,1.77),Vector2(-.67,1.77),
			Vector2(-.88,1.16),Vector2(-2.2,1.09)])
		height=Vector2(-.99,.52)
		spacing=Vector2(.33,.30)
		if not spec.hull(profile,1.09,Vector3(1.03,1.78,.25)): return null
	elif not spec.hull(profile,.99,Vector3(.7,1.27,.22)): return null
	if not spec.panel(Vector2i(7,3),height,spacing,1.50,.074,
		Vector4(382000.,640.,3100.,16500.),Vector4(24000.,142.,14.,.46)): return null
	# Yield energy and fastener reach differ by material. The front latch
	# can also fail directly from the local crush of the beam under it.
	const WORK:=[1680.,1680.,3250.,5500.,5500.,1830.,1830.,910.]
	const TRAVEL:=[.119,.119,.187,1.,1.,1.,1.,1.]
	const REACH:=[.78,.78,.89,.70,.70,.79,.79,.96]
	for i in 8:
		var p:Vector3=Shell.TRUCK_MOUNTS[i] if car.truck else Shell.MOUNTS[i]
		var half:Vector3=Shell.TRUCK_EXTENTS[i] if car.truck else Shell.EXTENTS[i]
		var mass:float=Shell.TRUCK_MASSES[i] if car.truck else Shell.MASSES[i]
		var direction:=Vector3(.23*signf(p.x),.46,signf(p.z))
		if i==2 or i==7: direction=Vector3(-.24,1.,0.)
		var spin_axis:=Vector3(2.*signf(p.z),3.*signf(p.x),-4.2)
		var rule:=Vector4(WORK[i],REACH[i],1.7,.63)
		if car.truck: rule.x*=1.24
		if not spec.part(p,half,mass,TRAVEL[i],direction,.056,spin_axis,rule): return null
	for x:float in [1.32,-1.32]:
		# The service brake can use its whole range without locking.
		# Only the handbrake pulls the two rear wheels past this point.
		var rear:=x<0.
		var lock_start:=.65 if rear else 1.
		for z:float in [-car.lateral,car.lateral]:
			var hub:=Vector3(x,car.hub,z)
			if car.truck:
				# Wide low-pressure tread and long travel spread the axle load.
				var grip:=2.52 if track.offroad else 1.86
				if not spec.roller(hub,car.radius,car.width,Vector4(165.,26.,1510.,.205),
					Vector4(.227,.258,29.,54.),Vector4(grip,20./(.64 if rear else 1.),.25,.65),
					false,lock_start,.38*.29): return null
			elif track.offroad:
				if not spec.roller(hub,car.radius,car.width,Vector4(185.,26.,1610.,.17),
					Vector4(.174,.215,29.,56.),Vector4(2.15,19./(.64 if rear else 1.),.25,.57),false,lock_start): return null
			elif not spec.roller(hub,car.radius,car.width,Vector4(235.,25.,1800.,.119),
				Vector4(.11,.13,36.,66.),Vector4(2.25,20./(.64 if rear else 1.),.25,.54),false,lock_start): return null
	read(spec.state)
	steer=0.
	turn_sign=0
	throttle=0.
	boosting=false
	braking=false
	skid=0.
	gear=1
	rpm=1000.
	rail_timer=0.
	_turn=0.
	_pedal=0.
	_reverse_hold=0.
	_entry=0.
	_direction=0.
	_rear_pressure=0.
	_overspeed=0.
	rear_spin=0.
	drift_charge=0.
	drift_tier=0
	tier_flash=0.
	burst_time=0.
	burst_duration=0.
	_held_slide=false
	_dry_time=0.
	_float_time=0.
	air_time=0.
	air_distance=0.
	air_peak=0.
	air_gap=0.
	landed=0.
	drifting=false
	drift_distance=0.
	drift_reward=0.
	reward_time=0.
	return spec

func read(data:PackedFloat32Array) -> void:
	rig=data
	integrity=1.
	detached=0
	for i in 8:
		integrity-=rig[Rig.DAMAGE+4*i]/8.
		if rig[Rig.PART+i*16+3]>0.: detached+=1
	wet=0.
	sink=0.
	shear=0.
	supported=false
	for i in 4:
		if data[Rig.PATCH+4*i]>45.: supported=true
		shear=maxf(shear,data[Rig.PATCH+4*i+1])
		wet=maxf(wet,data[Rig.PATCH+4*i+2])
		sink=maxf(sink,data[Rig.PATCH+4*i+3])
	var q:=Quaternion(data[4],data[5],data[6],data[7]).normalized()
	pose=Transform3D(Basis(q),Vector3(data[0],data[1],data[2])).translated_local(-car.com)
	velocity=Vector3(data[8],data[9],data[10])
	angular=Vector3(data[12],data[13],data[14])
	longitudinal=velocity.dot(pose.basis.x)
	speed=Vector2(velocity.x,velocity.z).length()
	slip_angle=atan2(velocity.dot(pose.basis.z),maxf(1.,longitudinal)) if longitudinal>1. else 0.
	grounded=data[Rig.PATCH]+data[Rig.PATCH+4]>150. and data[Rig.PATCH+8]+data[Rig.PATCH+12]>150.
	spin=.5*(data[Rig.ROLL+1]+data[Rig.ROLL+5])
	rear_spin=.5*(data[Rig.ROLL+9]+data[Rig.ROLL+13])
	crush=0.
	for i in 21: crush=maxf(crush,data[Rig.NODE+i*4+2])
	lane=track.closest(pose.origin)

# Use the four contact loads and the same surveyed ground as the tyres.
# Count only unsupported motion. One dangling wheel is not a jump.
func flight(dt:float) -> void:
	if not track.offroad: return
	landed=maxf(0.,landed-dt)
	var p:=pose.origin
	air_gap=maxf(0.,p.y-track.field.sample(p.x,p.z).x-car.lift)
	if not supported and (air_time>0. or air_gap>.10) and pose.basis.y.y>.45:
		if air_time==0.:
			air_distance=0.
			air_peak=0.
			landed=0.
		air_time+=dt
		air_distance+=dt*speed
		air_peak=maxf(air_peak,air_gap)
	elif air_time>0.:
		if supported and air_time>.25 and air_peak>.48: landed=1.2
		air_time=0.

func strike(local:Vector3,contact:Physics.PlanarContact.Result) -> void:
	if contact.closing<1.7: return
	var watts:=.5*maxf(0.,contact.force.dot(contact.normal))*contact.closing
	strikes.append(Vector4(local.x,local.y,local.z,watts))

func read_ahead() -> void:
	turn_sign=0
	brake_zone=false
	if longitudinal<6.: return
	var here:float=track.turn(lane.x,7.)
	# Include reaction time and the changing braking distance at speed.
	# Find the most restrictive point of the first bend, even if the
	# approach starts with only mild curvature.
	var twice_decel:=18. if track.offroad else 27.
	var buffer:=3.+.35*speed
	var horizon:=clampi(ceili(buffer+speed*speed/twice_decel),38,120)
	var safe_squared:=INF
	for i in range(6,horizon+1,4):
		var curvature:float=track.turn(lane.x+i,7.)
		if turn_sign!=0 and curvature*turn_sign<.015: break
		if absf(curvature)<.023: continue
		if absf(here)>.02 and here*curvature<0. and i>20: return
		turn_sign=1 if curvature>0. else -1
		var apex_squared:=(8.7 if track.offroad else 13.)/absf(curvature)
		var bound:=apex_squared+maxf(i-buffer,0.)*twice_decel
		if bound<safe_squared:
			safe_squared=bound
			corner_speed=sqrt(apex_squared)
	brake_zone=speed*speed>safe_squared

# A test pilot uses exactly the same tyre inputs and course as a player.
# Pure pursuit controls steering. Braking looks ahead over the centreline.
func pilot() -> Vector4:
	var f:=pose.basis.x.slide(Vector3.UP).normalized()
	var look:=clampf(5.+.33*speed,5.5,16.)
	var toward:Vector3=(track.point(lane.x+look)-pose.origin).slide(Vector3.UP)
	var alpha:=f.signed_angle_to(toward.normalized(),Vector3.UP)
	var target:=atan2(5.28*sin(alpha),maxf(toward.length(),3.))
	var limit:=40.
	for i in 20:
		var dist:=float(i)*4.
		var curvature:=absf(track.turn(lane.x+dist+3.,5.))
		var v:=sqrt((10.8 if track.tide else (8.8 if track.offroad else 13.4))/maxf(.005,curvature))
		limit=minf(limit,sqrt(v*v+maxf(0.,dist-6.)*(16. if track.offroad else 23.)))
	# A flying lap can reach a sand crest much faster than a standing
	# start. Leave room to steer on landing and brake before a slide
	# reaches the verge. Keep boost available on a clear straight.
	var straight:=limit>(25. if track.tide else 32.)
	if track.stunt or track.tide:
		limit=minf(limit,lerpf(31.,18.,smoothstep(1.5,3.,absf(lane.y))))
	elif track.offroad:
		# The test driver must finish braking before take-off. Allow for
		# the distance spent without steering or braking on a curved exit.
		for ramp:Vector4 in track.field.jumps:
			var before:=ramp.x-lane.x
			if before< -ramp.w or before>55.: continue
			var exit_bend:=absf(track.turn(ramp.x+17.,10.))
			var safe_sq:=minf(22.*22.,6.2/maxf(.001,exit_bend))
			limit=minf(limit,sqrt(safe_sq+maxf(0.,before-5.)*14.))
		var across:=velocity.dot(track.right(lane.x))
		var drift:=smoothstep(1.1,3.,absf(lane.y+.35*across))
		limit=minf(limit,lerpf(25.,16.,drift))
		target-=.11*angular.y*drift
	if absf(lane.y)>3.: limit=minf(limit,16.)
	var gas:=clampf((limit-speed)*.85,0.,1.)
	return Vector4(clampf(target/max_steer(),-1.,1.),gas,clampf((speed-limit)*.53,0.,1.),float(straight and limit>20. and speed>12. and nitro>.12))

func max_steer() -> float:
	return clampf(1.65*atan(2.64*20./maxf(speed*speed,1.)),.061,.56)

# Count only real, loaded slip. Keep the reward independent of tank capacity.
func _charge_slide(dt:float,angle:float,gas:float) -> void:
	drift_distance+=speed*dt
	var rate:=lerpf(.74,1.96,smoothstep(.11,.62,angle))*lerpf(.65,1.,smoothstep(5.,23.,speed))
	# A short flick earns the first shot. The next two need a sustained arc.
	if drift_tier==0: rate*=6.5
	var limit:=minf(3.,drift_distance/3.)
	drift_charge=minf(limit,drift_charge+dt*rate*lerpf(.28,1.,gas))
	if floori(drift_charge)>drift_tier:
		drift_tier=floori(drift_charge)
		tier_flash=.32

func _end_slide(clean:bool,gas:float) -> void:
	_direction=0.
	if not drifting: return
	drifting=false
	if clean and grounded and drift_distance>=3.:
		drift_reward=minf(1.-nitro,minf(.48,.009*drift_distance+.036*drift_tier))
		nitro+=drift_reward
		reward_time=1.45
		if drift_tier>0 and gas>.15:
			burst_duration=.46+.31*drift_tier
			burst_time=burst_duration
			return
	drift_charge=0.
	drift_tier=0
	tier_flash=0.

func _slide(dt:float,axis:float,pull:bool,gas:float,brake:float,impact:bool) -> void:
	tier_flash=maxf(0.,tier_flash-dt)
	reward_time=maxf(0.,reward_time-dt)
	burst_time=maxf(0.,burst_time-dt)
	var blocked:=brake>.05 or longitudinal<4. or impact
	if blocked or pull or gas<=.15: burst_time=0.
	_float_time=0. if supported else _float_time+dt
	if not pull: _held_slide=false
	if pull and not blocked and not _held_slide and grounded and longitudinal>8. and absf(axis)>.2:
		_direction=signf(axis)
		_entry=0.
		_held_slide=true
		_dry_time=0.
	var pressure:=0.
	if _direction!=0.:
		_entry+=dt
		var angle:=absf(slip_angle)
		var lost:=blocked or _float_time>.48 or angle>1.2
		if not pull or lost:
			_end_slide(not lost,gas)
		else:
			pressure=1.-smoothstep(.145,.19,_entry)
			if axis*_direction<-.1 and (not drifting or slip_angle*_direction<-.11):
				_direction=-_direction
			if not drifting and grounded and _entry>.05 and slip_angle*_direction>.103:
				drifting=true
				drift_distance=0.
				drift_charge=0.
				drift_tier=0
				burst_duration=0.
				drift_reward=0.
				reward_time=0.
			if drifting and grounded and angle>.09 and longitudinal>5.:
				_dry_time=0.
				_charge_slide(dt,angle,gas)
			elif grounded:
				_dry_time+=dt
				if _dry_time>(.45 if drifting else .95): _end_slide(false,gas)
	elif pull and not _held_slide:
		pressure=1.
	_rear_pressure=move_toward(_rear_pressure,pressure,dt*20.)

func _rack(dt:float,axis:float) -> float:
	var fast:=smoothstep(26.,44.,speed)
	var rate:=9.5 if absf(axis)<.05 or axis*_turn<0. else lerpf(5.,4.,fast)
	if _direction!=0. and (axis*_turn<0. or axis*_direction<0.): rate=21.
	_turn=move_toward(_turn,axis,rate*dt)
	var limit:=clampf(atan2(2.64*(16. if track.offroad else 18.5),maxf(1.,speed*speed)),.018,.54)
	if _direction!=0.:
		limit=clampf(2.64/maxf(12.,speed),.065,.25)
		if _turn*_direction<0.: limit=maxf(limit,.34)
		else: limit=lerpf(.31,limit,smoothstep(.05,.115,_entry))
	var target:=limit*_turn
	if assists and _direction==0. and burst_time<=0. and longitudinal>5. and absf(slip_angle)>.07:
		target-=clampf(slip_angle*.42,-.18,.18)*smoothstep(.07,.22,absf(slip_angle))
	return target

func _transmission(dt:float) -> void:
	# Separate upshift and downshift points prevent hunting under load.
	var rolling:=absf(longitudinal)
	if longitudinal<-.8:
		gear=-1
	else:
		gear=maxi(1,gear)
		while gear<SHIFT_SPEED.size() and rolling>SHIFT_SPEED[gear-1]: gear+=1
		while gear>1 and rolling<SHIFT_SPEED[gear-2]-1.45: gear-=1
	var redline:float=SHIFT_SPEED[maxi(0,gear-1)]
	var revs:=960.+6680.*rolling/redline+510.*throttle+1950.*smoothstep(0.,6.,_overspeed)
	rpm=lerpf(rpm,clampf(revs,950.,8250.),1.-exp(-dt*11.))

func drive(dt:float,input:Vector4,handbrake:bool,autonomous:bool) -> void:
	strikes.clear()
	read_ahead()
	rail_timer=maxf(0.,rail_timer-dt)
	var f:=pose.basis.x.slide(Vector3.UP).normalized()
	var side:=f.cross(Vector3.UP)
	var impact:=_chassis(f)
	_slide(dt,input.x,handbrake,input.y,input.z,impact)
	var target:=input.x*max_steer() if autonomous else _rack(dt,input.x)
	steer=lerpf(steer,target,1.-exp(-dt*(22. if autonomous else 26.)))
	var gas:=input.y
	var stop:=input.z
	if not autonomous:
		_pedal=move_toward(_pedal,gas if stop<.05 else 0.,dt*(8. if gas>_pedal and stop<.05 else 15.))
		gas=_pedal
	_reverse_hold=_reverse_hold+dt if not autonomous and input.y<.05 and stop>0. and longitudinal<.55 and not handbrake else 0.
	var reverse:=_reverse_hold>.16
	if reverse:
		gas=-stop
		stop=0.
	if longitudinal< -1. and input.y>.1: stop=1.
	if handbrake and _direction==0. and not _held_slide: gas=0.
	var kick:=burst_time>0.
	var manual:=not kick and input.w>.1 and nitro>.005 and input.y>.15 and stop<.05 and gas>.15 and not handbrake
	boosting=manual or kick
	nitro=clampf(nitro+dt*(-.37 if manual else .024),0.,1.)
	throttle=absf(gas)
	braking=stop>.05 or reverse or _rear_pressure>.1
	# Carry power farther into the upper gears. Keep a softer map on
	# loose surfaces and progressively unload drive under the handbrake.
	var drive_accel:=15.-5.8*smoothstep(9.,44.,speed)
	if track.tide: drive_accel=20.5-6.*smoothstep(12.,38.,speed)
	elif track.offroad: drive_accel=1.23*(14.55-6.65*smoothstep(6.,37.,speed))
	if car.truck:
		drive_accel=24.-6.*smoothstep(14.,39.,speed) if track.offroad else 13.8-6.2*smoothstep(8.,36.,speed)
	var acc:=gas*drive_accel
	if _direction!=0.: acc+=gas*lerpf(-5.,6.,smoothstep(.28,.58,absf(slip_angle)))
	if manual: acc+=11.
	if kick:
		acc+=11.
		# The exhaust jet pushes along the chassis through the centre of
		# mass, even when the tyres are already at their grip limit.
		var thrust:=(6.+4.*drift_tier)*(1.-smoothstep(.10,.38,burst_duration-burst_time))
		force+=pose.basis.x*(rig[3]*thrust)
	if reverse: acc=gas*8.2*(1.-smoothstep(5.,10.,speed))
	var bend:=rig[Rig.DAMAGE]-rig[Rig.DAMAGE+4]
	acc*=1.-.085*rig[Rig.DAMAGE+8]-.05*clampf(crush/.46,0.,1.)
	# Powered slip is resolved by the four contact patches. Keep drive at
	# both axles so countersteering remains a choice for the player.
	var power:=0.
	if _direction!=0. and _rear_pressure==0. and stop==0. and gas>0.:
		power=speed*gas*(.63 if car.truck else .65)
	if kick:
		power=gas*speed*.49*smoothstep(.035,.16,absf(slip_angle))
	_overspeed=move_toward(_overspeed,power,dt*(130. if power>0. else 68.))
	var split:=.852 if car.truck else .864
	var u:=Vector4(steer+.003*bend,acc,stop,_overspeed*(3.25 if kick else split))
	var counter:=smoothstep(.25,.92,-_turn*signf(slip_angle)) if drifting or kick else 0.
	var v:=Vector4(0.,acc*(1.-smoothstep(0.,.65,_rear_pressure)),maxf(_rear_pressure,.64*stop),_overspeed*(1.-counter))
	controls=PackedVector4Array([u,u,v,v])
	var slip:float=absf(side.dot(velocity))
	skid=clampf((slip-.45)*.48+_rear_pressure*.62+absf(angular.y)*speed*.012,0.,1.)*smoothstep(2.,10.,speed) if grounded else 0.
	_transmission(dt)

func _chassis(f:Vector3) -> bool:
	# Drag through the centre and roll stabilization from the anti-roll bar.
	var mass:=rig[3]
	var drag:=(.0043 if track.offroad else .0041)+.0014*rig[Rig.DAMAGE+28]+.001*(rig[Rig.DAMAGE+12]+rig[Rig.DAMAGE+16])
	if car.truck: drag+=.0016
	force=-velocity*mass*(.012+drag*speed)
	var tilt:=pose.basis.y.cross(Vector3.UP)
	torque=mass*(tilt*(18. if track.offroad else 21.)-angular.slide(Vector3.UP)*(2.3 if track.offroad else 1.55))
	if car.truck: torque+=mass*(tilt*7.-angular.slide(Vector3.UP)*.9)
	# The ribbon is a continuous guard rail. The two overhangs press
	# against it independently, leaving space to rotate out of a corner.
	if lane.z<5.0: return false
	var impact:=0.
	for axle:float in [-1.72,1.72]:
		var arm:=f*axle
		var near:Vector3=track.closest(pose.origin+arm)
		var normal:Vector3=-signf(near.y)*track.right(near.x)
		var rail:=Plane(normal,track.point(near.x)-normal*8.12)
		var contact:=Physics.PlanarContact.plane(pose,Vector3.ZERO,mass,velocity,angular,
			rail,Vector3.ZERO,Vector4(156.,12.,195.,.5),Vector2(1.65,.032),Vector2(.04,.042),arm,car.half.z+.01)
		if not contact: continue
		var local:=pose.basis.inverse()*(arm-normal*.92)
		local.y=car.com.y
		local.x=clampf(local.x,-2.12,2.12)
		strike(local,contact)
		force+=contact.force
		torque+=contact.torque
		impact=maxf(impact,contact.closing)
	if impact>2. and rail_timer<=0.:
		boundary_hits+=1
		rail_timer=.32
	return impact>2.
