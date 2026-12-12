extends RefCounted
## Driving policy and car specification. The rigid state and tyre response
## belong to SomeVoxel. No controller writes a vehicle pose while racing.
const Physics=preload("res://addons/somevoxel/gpu/resident/structure.gd")
const Rig=Physics.Assembly.Compound
const Shell=preload("res://art/coupe.gd")
const NAMES:=["左前包围","右前包围","引擎盖","左车门","右车门","左后包围","右后包围","尾翼"]
const COM:=Vector3(0.,.49,0.)
const KG:=1240.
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
var controls:=PackedVector3Array()
var force:=Vector3.ZERO
var torque:=Vector3.ZERO
var lane:=Vector3.ZERO
var steer:=0.
var spin:=0.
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
var assists:=true
var boundary_hits:=0

func _init(t) -> void:
	track=t

func setup(s:=0.,offset:=0.) -> Rig:
	var spec:=Rig.new()
	var rot:Basis=track.surface_basis(s,offset)
	var pos:Vector3=track.point(s,offset)+rot*(COM+Vector3.UP*(.115 if track.offroad else 0.))
	if not spec.initialize(pos,Vector3.ZERO,rot.get_rotation_quaternion(),KG,COM,Vector3(.51,1.87,1.8),.29): return null
	var profile:=PackedVector2Array([Vector2(-2.19,.185),Vector2(2.08,.185),Vector2(2.225,.33),
		Vector2(2.15,.6),Vector2(1.12,.77),Vector2(.43,1.21),Vector2(-.77,1.25),
		Vector2(-1.69,.87),Vector2(-2.19,.73)])
	if not spec.hull(profile,.99,Vector3(.7,1.27,.22)): return null
	if not spec.panel(Vector2i(7,3),Vector2(-.9,.28),Vector2(.30,.25),1.50,.074,
		Vector4(382000.,640.,3100.,16500.),Vector4(24000.,142.,14.,.46)): return null
	# Yield energy and fastener reach differ by material. The front latch
	# can also fail directly from the local crush of the beam under it.
	const WORK:=[1680.,1680.,3250.,5500.,5500.,1830.,1830.,910.]
	const TRAVEL:=[.119,.119,.187,1.,1.,1.,1.,1.]
	const REACH:=[.78,.78,.89,.70,.70,.79,.79,.96]
	for i in 8:
		var p:Vector3=Shell.MOUNTS[i]
		var direction:=Vector3(.23*signf(p.x),.46,signf(p.z))
		if i==2 or i==7: direction=Vector3(-.24,1.,0.)
		var spin_axis:=Vector3(2.*signf(p.z),3.*signf(p.x),-4.2)
		var rule:=Vector4(WORK[i],REACH[i],1.7,.63)
		if not spec.part(p,Shell.EXTENTS[i],Shell.MASSES[i],TRAVEL[i],direction,.056,spin_axis,rule): return null
	for x:float in [1.32,-1.32]:
		for z:float in [-.82,.82]:
			if track.offroad:
				if not spec.roller(Vector3(x,.29,z),.405,.14,Vector4(185.,26.,1610.,.17),
					Vector4(.174,.215,29.,56.),Vector4(2.15,19.,.25,.57)): return null
			elif not spec.roller(Vector3(x,.355,z),.355,.13,Vector4(235.,25.,1800.,.119),
				Vector4(.11,.13,36.,66.),Vector4(2.25,20.,.25,.54)): return null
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
	for i in 4:
		shear=maxf(shear,data[Rig.PATCH+4*i+1])
		wet=maxf(wet,data[Rig.PATCH+4*i+2])
		sink=maxf(sink,data[Rig.PATCH+4*i+3])
	var q:=Quaternion(data[4],data[5],data[6],data[7]).normalized()
	pose=Transform3D(Basis(q),Vector3(data[0],data[1],data[2])).translated_local(-COM)
	velocity=Vector3(data[8],data[9],data[10])
	angular=Vector3(data[12],data[13],data[14])
	longitudinal=velocity.dot(pose.basis.x)
	speed=Vector2(velocity.x,velocity.z).length()
	spin=data[Rig.DISTANCE]
	crush=0.
	for i in 21: crush=maxf(crush,data[Rig.NODE+i*4+2])
	lane=track.closest(pose.origin)

func strike(local:Vector3,contact:Physics.PlanarContact.Result) -> void:
	if contact.closing<1.7: return
	var watts:=.5*maxf(0.,contact.force.dot(contact.normal))*contact.closing
	strikes.append(Vector4(local.x,local.y,local.z,watts))

func read_ahead() -> void:
	turn_sign=0
	brake_zone=false
	if longitudinal<6.: return
	var here:float=track.turn(lane.x,7.)
	for i in range(6,47,4):
		var curvature:float=track.turn(lane.x+i,7.)
		if absf(curvature)<.023: continue
		if absf(here)>.02 and here*curvature<0. and i>20: return
		turn_sign=1 if curvature>0. else -1
		corner_speed=sqrt((8.7 if track.offroad else 13.)/absf(curvature))
		brake_zone=speed*speed>corner_speed*corner_speed+maxf(i-5.,0.)*27.
		break

# A test pilot uses exactly the same tyre inputs and course as a player.
# Pure pursuit controls steering. Braking looks ahead over the centreline.
func pilot() -> Vector4:
	var f:=pose.basis.x.slide(Vector3.UP).normalized()
	var look:=clampf(5.+.33*speed,5.5,16.)
	var toward:Vector3=(track.point(lane.x+look)-pose.origin).slide(Vector3.UP)
	var alpha:=f.signed_angle_to(toward.normalized(),Vector3.UP)
	var target:=atan2(5.28*sin(alpha),maxf(toward.length(),3.))
	var limit:=35.
	for i in 14:
		var dist:=float(i)*4.
		var curvature:=absf(track.turn(lane.x+dist+3.,5.))
		var v:=sqrt((8.8 if track.offroad else 13.4)/maxf(.005,curvature))
		limit=minf(limit,sqrt(v*v+maxf(0.,dist-6.)*(16. if track.offroad else 23.)))
	# A flying lap can reach a sand crest much faster than a standing
	# start. Leave room to steer on landing and brake before a slide
	# reaches the verge. Keep boost available on a clear straight.
	var straight:=limit>32.
	if track.offroad:
		var across:=velocity.dot(track.right(lane.x))
		var drift:=smoothstep(1.1,3.,absf(lane.y+.35*across))
		limit=minf(limit,lerpf(24.,16.,drift))
		target-=.11*angular.y*drift
	if absf(lane.y)>3.: limit=minf(limit,16.)
	var gas:=clampf((limit-speed)*.85,0.,1.)
	return Vector4(clampf(target/max_steer(),-1.,1.),gas,clampf((speed-limit)*.53,0.,1.),float(straight and limit>20. and speed>12. and nitro>.12))

func max_steer() -> float:
	return clampf(1.65*atan(2.64*20./maxf(speed*speed,1.)),.061,.56)

func drive(dt:float,input:Vector4,handbrake:bool,autonomous:bool) -> void:
	strikes.clear()
	read_ahead()
	rail_timer=maxf(0.,rail_timer-dt)
	var f:=pose.basis.x.slide(Vector3.UP).normalized()
	var side:=f.cross(Vector3.UP)
	var front:=max_steer()
	var target:=input.x*front
	if assists and not autonomous and speed>4. and longitudinal>0. and not handbrake:
		var road:Vector3=track.tangent(lane.x+minf(8.,speed*.3))
		var angle:=f.signed_angle_to(road,Vector3.UP)
		if absf(angle)<1.2:
			target+=clampf((angle-.13*angular.y+.02*lane.y)*.35,-.6*front,.6*front)*(1.-absf(input.x)*.75)
	steer=lerpf(steer,target,1.-exp(-dt*(22. if autonomous else 10.5)))
	var gas:=input.y
	var stop:=input.z
	if assists and not autonomous and brake_zone and gas>0. and input.w<=0.:
		gas=0.
		stop=maxf(stop,.6)
	var reverse:=not autonomous and gas<.05 and stop>0. and longitudinal<.8
	if reverse:
		gas=-stop
		stop=0.
	if longitudinal< -1. and input.y>.1: stop=1.
	if handbrake: stop=maxf(stop,.43)
	boosting=input.w>.1 and nitro>.005 and gas>.15 and not handbrake
	nitro=clampf(nitro+dt*(-.37 if boosting else .024),0.,1.)
	throttle=absf(gas)
	braking=stop>.05 or reverse
	var acc:=gas*(13.5-6.2*smoothstep(6.,36.,speed))
	if track.offroad: acc*=1.23
	if boosting: acc+=10.
	if reverse: acc*=.61*(1.-smoothstep(5.,10.,speed))
	var rear:float=-steer*.23 if handbrake else 0.
	var bend:=rig[Rig.DAMAGE]-rig[Rig.DAMAGE+4]
	acc*=1.-.085*rig[Rig.DAMAGE+8]-.05*clampf(crush/.46,0.,1.)
	var u:=Vector3(steer+.003*bend,acc,stop)
	var v:=Vector3(rear,acc,.93 if handbrake else stop)
	controls=PackedVector3Array([u,u,v,v])
	var slip:float=absf(side.dot(velocity))
	skid=clampf((slip-.25)*.7+float(handbrake)*.8+absf(angular.y)*speed*.023-.12,0.,1.)*smoothstep(2.,10.,speed)
	gear=-1 if longitudinal<-.8 else clampi(1+int(speed/8.4),1,6)
	rpm=lerpf(rpm,clampf(960.+(speed*760./(1.+.62*(absi(gear)-1)))+750.*throttle,950.,8250.),1.-exp(-dt*7.))
	# Drag through the centre and roll stabilization from the anti-roll bar.
	var mass:=rig[3]
	var drag:=.0047+.0014*rig[Rig.DAMAGE+28]+.001*(rig[Rig.DAMAGE+12]+rig[Rig.DAMAGE+16])
	force=-velocity*mass*(.012+drag*speed)
	var tilt:=pose.basis.y.cross(Vector3.UP)
	torque=mass*(tilt*(18. if track.offroad else 21.)-angular.slide(Vector3.UP)*(2.3 if track.offroad else 1.55))
	if handbrake: torque.y+=steer*KG*9.
	# The ribbon is a continuous guard rail. The two overhangs press
	# against it independently, leaving space to rotate out of a corner.
	if lane.z<5.0: return
	var impact:=0.
	for axle:float in [-1.72,1.72]:
		var arm:=f*axle
		var near:Vector3=track.closest(pose.origin+arm)
		var normal:Vector3=-signf(near.y)*track.right(near.x)
		var rail:=Plane(normal,track.point(near.x)-normal*8.12)
		var contact:=Physics.PlanarContact.plane(pose,Vector3.ZERO,mass,velocity,angular,
			rail,Vector3.ZERO,Vector4(156.,12.,195.,.5),Vector2(1.65,.032),Vector2(.04,.042),arm,1.02)
		if not contact: continue
		var local:=pose.basis.inverse()*(arm-normal*.92)
		local.y=.5
		local.x=clampf(local.x,-2.12,2.12)
		strike(local,contact)
		force+=contact.force
		torque+=contact.torque
		impact=maxf(impact,contact.closing)
	if impact>2. and rail_timer<=0.:
		boundary_hits+=1
		rail_timer=.32
