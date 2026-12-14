extends Node3D
const Structure=preload("res://addons/somevoxel/gpu/resident/structure.gd")
const Track=preload("track.gd")
const Driver=preload("driver.gd")
const Circuit=preload("../art/circuit.gd")
const Coast=preload("../art/coast.gd")
const Coupe=preload("../art/coupe.gd")
const Freight=preload("../art/freight.gd")
const Desert=preload("../art/desert.gd")
const Roost=preload("../art/roost.gd")
const Sound=preload("motor_audio.gd")
const Rivals=preload("rivals.gd")
const Hud=preload("hud.gd")
const Test=preload("validation.gd")
const RECORD:=["user://porto_sole.cfg","user://oasis_rally.cfg","user://sky_falls.cfg","user://dune_tide.cfg"]
const LAPS:=3
enum { INTRO, LOADING, COUNT, RACING, PAUSE, FINISHED }
var mode:=INTRO
var prior_mode:=INTRO
var level:=-1
var difficulty:=1
var loading_step:=0
var truck:=false
var _records:=PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.])
var _lineup:=0
var _loaded:=-1
var _worker:=Thread.new()
var _assist:=false
var track:Track
var driver:Driver
var world:=preload("race_world.gd").new()
var inspection:=false
var close_up:=false
var assembly:Structure.Assembly
var location:Node3D
var roost:Roost
var player:Coupe
var freight:Freight
var sound:=Sound.new()
var rivals:Rivals
var hud:=Hud.new()
var rush:=ColorRect.new()
var camera:=Camera3D.new()
var view:=0
var cam_dir:=Vector3.RIGHT
var camera_seed:=true
var camera_speed:=0.
var camera_boost:=0.
var camera_slide:=0.
var camera_lift:=0.
var shake:=0.
var elapsed:=0.
var lap_start:=0.
var lap:=1
var sector:=-1
var place:=4
var travel:=0.
var countdown:=3.
var best:=0.
var times:=PackedFloat32Array()
var popup:=""
var popup_time:=0.
var hint:=""
var notice:=0.
var wrong:=0.
var jam:=0.
var last_stamp:=-1
var bank:=0.
var resets:=0
var muted:=false
var telemetry:=false
var scripted:=false
var test_live:=false
var ready_ok:=false
var last_rail:=0
var materials_hit:=PackedInt32Array([0,0,0,0])
var testing:=false
var trails:Array[Vector3]=[]
var trail_mesh:=ImmediateMesh.new()
var trail_material:=StandardMaterial3D.new()
var previous_wheels:Array[Vector3]=[]

func _ready() -> void:
	var args:=OS.get_cmdline_user_args()
	scripted="--race-test" in args
	test_live="--live" in args
	testing=scripted
	if not RenderingServer.get_rendering_device():
		push_error("SomeCar requires a GPU with compute support.")
		get_tree().quit(1)
		return
	for node in [world,sound,camera]: add_child(node)
	light_scene()
	var layer:=CanvasLayer.new()
	add_child(layer)
	layer.add_child(rush)
	rush.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rush.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rush.material=ShaderMaterial.new()
	rush.material.shader=preload("../art/rush.gdshader")
	rush.hide()
	layer.add_child(hud)
	world.state_updated.connect(receive)
	if not scripted:
		for i in _records.size():
			var file:=ConfigFile.new()
			if file.load(_record_path(i))==OK: _records[i]=file.get_value("race","best",0.)
	hud.build(self)
	get_viewport().disable_3d=true
	select_level(0)
	if scripted:
		var test:=Test.new()
		add_child(test)
		test.run.call_deferred(self,args)

func _record_path(slot:int) -> String:
	var path:String=RECORD[slot%RECORD.size()]
	return path.replace(".cfg","_4x4.cfg") if slot>=RECORD.size() else path

func _record_slot() -> int:
	return level+int(truck)*RECORD.size()

func select_car(use_truck:bool) -> void:
	if mode!=INTRO or truck==use_truck: return
	truck=use_truck
	best=_records[_record_slot()]
	hud.queue_redraw()

func select_level(index:int) -> void:
	if mode!=INTRO or level==index: return
	level=index
	best=_records[_record_slot()]
	hud.queue_redraw()

func return_to_menu() -> void:
	mode=INTRO
	ready_ok=false
	sound.set_paused(true)
	rush.hide()
	get_viewport().disable_3d=true
	hud.queue_redraw()

# Only build the selected course after confirmation. The worker owns
# its curve and terrain data until it has finished the CPU survey.
static func survey(index:int) -> Array:
	var course:=Track.new(index>0,index==2,index==3)
	var grid:Dictionary
	match index:
		0: grid=preload("coastal_grid.gd").new().build(course)
		1: grid=preload("race_grid.gd").new().build(course)
		2: grid=preload("falls_grid.gd").new().build(course)
		3: grid=preload("tide_grid.gd").new().build(course)
	return [course,grid]

func _build_vehicle() -> void:
	driver=Driver.new(track,truck)
	player=Coupe.new()
	location.add_child(player)
	player.build(Color("#fc361b"),27,truck)
	player.set_offroad(track.offroad)
	hud.bind_course()

func load_race() -> void:
	mode=LOADING
	loading_step=0
	ready_ok=false
	hud.queue_redraw()
	await RenderingServer.frame_post_draw
	sound.build(scripted)
	# Draw a mixed grid once per entry. A restart keeps these opponents.
	_lineup=2 if testing else randi_range(1,6)
	if _loaded==level:
		if driver.car.truck!=truck:
			player.free()
			_build_vehicle()
		rivals.lineup(_lineup)
		begin_race()
		return
	world.shutdown()
	if location: location.free()
	loading_step=1
	var data:Array
	if _worker.start(survey.bind(level))==OK:
		while _worker.is_alive(): await get_tree().process_frame
		data=_worker.wait_to_finish()
	else:
		data=survey(level)
	loading_step=2
	await RenderingServer.frame_post_draw
	location=Node3D.new()
	add_child(location)
	track=data[0]
	assembly=Structure.Assembly.new()
	freight=Freight.new()
	rivals=Rivals.new()
	rivals.difficulty=difficulty
	for node in [freight,rivals]: location.add_child(node)
	if track.offroad:
		var terrain:=track.field
		if not assembly.set_terrain(terrain.origin,terrain.pitch,terrain.size,terrain.cells,true):
			push_error("Invalid terrain")
			get_tree().quit(1)
			return
		var desert:=preload("res://art/tide.gd").new() if track.tide else Desert.new()
		location.add_child(desert)
		desert.build(track)
	else:
		var road:=Circuit.new()
		var coast:=Coast.new()
		location.add_child(road)
		location.add_child(coast)
		road.build(track)
		coast.build(track)
	roost=Roost.new()
	location.add_child(roost)
	roost.build(track)
	loading_step=3
	await RenderingServer.frame_post_draw
	_build_vehicle()
	rivals.build(track,_lineup)
	freight.build(track,assembly)
	rivals.set_centres(freight.centres)
	freight.hit.connect(hit_cargo)
	rivals.bumped.connect(bump)
	world.load_track(camera,data[1])
	_loaded=level
	begin_race()

func begin_race() -> void:
	loading_step=4
	hud.queue_redraw()
	await RenderingServer.frame_post_draw
	get_viewport().disable_3d=false
	rivals.difficulty=difficulty
	driver.assists=_assist
	reset_session(true)
	ready_ok=world.operational
	print("Circuit ",level+1," length=",track.length_m," breakables=",freight.count," rigid cells=",assembly.bodies.size()/24)

func light_scene() -> void:
	var sky:=ProceduralSkyMaterial.new()
	sky.sky_top_color=Color("#1b75bc")
	sky.sky_horizon_color=Color("#8fcee9")
	sky.sky_curve=.17
	sky.ground_horizon_color=Color("#b8dee9")
	sky.ground_bottom_color=Color("#7a9bb0")
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#ccdefa")
	env.ambient_light_energy=.56
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.78
	env.ssao_enabled=true
	env.ssao_radius=.92
	env.ssao_intensity=2.2
	env.fog_enabled=true
	env.fog_density=.00152
	env.fog_light_color=Color("#a6d8ff")
	var we:=WorldEnvironment.new()
	we.environment=env
	add_child(we)
	var sun:=DirectionalLight3D.new()
	add_child(sun)
	sun.position=Vector3(-60,84,-61)
	sun.look_at(Vector3.ZERO)
	sun.light_color=Color("#ffedcc")
	sun.light_energy=1.49
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=105.
	sun.shadow_bias=.032
	sun.shadow_normal_bias=.72
	camera.current=true
	camera.near=.11
	camera.far=980.
	var tire_marks:=MeshInstance3D.new()
	add_child(tire_marks)
	trail_material.albedo_color=Color(.026,.023,.021,.46)
	trail_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	tire_marks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tire_marks.mesh=trail_mesh

func reset_session(new_grid:=false) -> void:
	inspection=false
	close_up=false
	mode=COUNT
	driver.nitro=.6
	driver.boundary_hits=0
	if not assembly.set_compound(driver.setup()):
		push_error("Car specification rejected")
		get_tree().quit(1)
		return
	if (new_grid or not world.operational or world.tick!=0) and not world.initialize(assembly):
		push_error(world.last_error)
		get_tree().quit(1)
		return
	bank=0.
	elapsed=0.
	travel=0.
	lap_start=0.
	lap=1
	sector=-1
	place=4
	last_stamp=0
	last_rail=0
	materials_hit.fill(0)
	resets=0
	countdown=3.
	wrong=0.
	jam=0.
	shake=0.
	popup_time=0.
	notice=0.
	times.clear()
	trail_mesh.clear_surfaces()
	trails.clear()
	previous_wheels.clear()
	if roost: roost.reset()
	sound.terrain(0.,0.,0.)
	rivals.reset()
	freight.reset()
	freight.present(assembly.bodies,PackedFloat32Array())
	sound.set_paused(false)
	sound.beep(false)
	camera_seed=true
	show_player()
	follow(0.)
	hud.queue_redraw()

func recover() -> void:
	# Retain body IDs, broken joints and permanent set when recovering a car.
	if mode!=RACING: return
	# Consume pending damage and progress before repositioning. A real
	# input event can arrive several render frames ahead of the last pose.
	if last_stamp<world.tick: receive(world.debug_snapshot())
	if mode!=RACING: return
	var parked:=clampf(driver.lane.y,-2.6,2.6)
	if absf(parked)<1.9: parked=-2.35
	driver.setup(driver.lane.x,parked)
	var restored:=world.place(driver.pose*driver.car.com,driver.pose.basis.get_rotation_quaternion())
	if restored.is_empty():
		push_error("Failed to place compound")
		get_tree().quit(1)
		return
	driver.read(restored.rig)
	last_stamp=restored.tick
	bank=0.
	wrong=0.
	jam=0.
	shake=0.
	camera_seed=true
	previous_wheels.clear()
	notice=1.3
	hint="已复位   /   车损和赛道破坏保留"
	resets+=1
	show_player()

func hit_cargo(kind:int,weight:float) -> void:
	if mode!=RACING: return
	materials_hit[kind]+=1
	sound.impact(weight,kind)
	shake=maxf(shake,weight*.068)

func bump(amount:float) -> void:
	sound.impact(amount,4)
	shake=maxf(shake,.065*amount)

func receive(data:Dictionary) -> void:
	if data.tick<=last_stamp or mode!=RACING: return
	var dt:float=float(data.tick-last_stamp)/Structure.HZ
	last_stamp=data.tick
	world.contacts(data)
	rivals.reaction(data.kinematic_impulses,dt)
	var current:=driver.lane.x
	var previous:=driver.rig
	driver.read(data.rig)
	driver.flight(dt)
	for i in 8:
		var k:=Driver.Rig.PART+i*16+3
		if previous[k]<=0. and data.rig[k]>0.:
			sound.tear(.85)
			shake=maxf(shake,.052)
			notice=1.45
			hint=("备胎" if truck and i==7 else Driver.NAMES[i])+"脱落"
	var broken:=freight.smashed
	freight.present(data.bodies,data.spalls)
	if freight.smashed>broken:
		driver.nitro=minf(1.,driver.nitro+.18*(freight.smashed-broken))
		popup="撞碎！   氮气 +%d%%"%(18*(freight.smashed-broken))
		popup_time=.95
	travel+=track.gap(driver.lane.x,current)
	show_player()
	score()

func show_player() -> void:
	player.transform=driver.pose
	player.visible=view!=2 or mode==INTRO or inspection or close_up
	player.animate(driver.spin,driver.steer,driver.braking,driver.boosting,driver.crush,driver.rear_spin)
	player.drift_fx(driver.drifting,driver.drift_charge,driver.burst_time)
	player.apply_damage(driver.rig)

func lap_time() -> float:
	return elapsed-lap_start

func score() -> void:
	place=1
	for i in 3:
		if rivals.progress[i]>travel or rivals.finish_times[i]>0.: place+=1
	var stage:=floori((travel-track.LINE)/(track.length_m/3.))
	if stage<=sector: return
	sector=stage
	if stage==0:
		lap_start=elapsed
		return
	if stage%3!=0: return
	var time:=lap_time()
	times.append(time)
	if best<=0. or time<best:
		best=time
		_records[_record_slot()]=time
		if not testing:
			var file:=ConfigFile.new()
			file.set_value("race","best",best)
			file.save(_record_path(_record_slot()))
	if scripted: print("Lap ",lap," time=",time," rank=",place," destroyed=",freight.smashed," resets=",resets)
	if lap==LAPS:
		mode=FINISHED
		sound.finish()
		popup_time=0.
		notice=0.
	else:
		lap+=1
		lap_start=elapsed
		popup="第 %d 圈    %s"%[lap-1,hud.timer(time)]
		popup_time=2.2

func choose_pace(index:int) -> void:
	difficulty=index
	hud.queue_redraw()

func handle(key:int) -> void:
	if mode==LOADING: return
	if mode==INTRO and key in [KEY_1,KEY_2,KEY_3,KEY_4]:
		select_level(key-KEY_1)
	elif mode==INTRO and key in [KEY_D,KEY_A,KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_UP]:
		var step:=-1 if key in [KEY_A,KEY_LEFT,KEY_UP] else 1
		select_level(posmod(level+step,RECORD.size()))
	elif mode==INTRO and key in [KEY_Q,KEY_E]:
		select_car(not truck)
	elif mode==INTRO and key==KEY_TAB:
		choose_pace((difficulty+1)%3)
	elif key==KEY_F3:
		telemetry=not telemetry
	elif key==KEY_M:
		muted=not muted
		sound.set_muted(muted)
	elif key==KEY_B and mode==RACING:
		close_up=not close_up
		inspection=false
		camera_seed=true
		show_player()
	elif key==KEY_V and mode==RACING:
		close_up=false
		inspection=not inspection
		camera_seed=true
		show_player()
	elif key==KEY_C and mode!=INTRO:
		close_up=false
		inspection=false
		view=(view+1)%3
		camera_seed=true
		show_player()
	elif key==KEY_F:
		_assist=not _assist
		if driver: driver.assists=_assist
		notice=1.25
		hint="驾驶辅助   "+("开启" if _assist else "关闭")
	elif key==KEY_Q and mode in [PAUSE,FINISHED]:
		return_to_menu()
	elif mode==INTRO and key in [KEY_ENTER,KEY_KP_ENTER,KEY_W,KEY_SPACE]:
		load_race()
	elif mode!=INTRO and (key==KEY_BACKSPACE or (mode==FINISHED and key in [KEY_ENTER,KEY_KP_ENTER,KEY_W,KEY_UP,KEY_SPACE])):
		reset_session()
	elif key in [KEY_ESCAPE,KEY_P]:
		if mode==PAUSE:
			mode=prior_mode
			sound.set_paused(false)
		elif mode in [COUNT,RACING]:
			prior_mode=mode
			mode=PAUSE
			sound.set_paused(true)
	elif key==KEY_R: recover()
	hud.queue_redraw()

func _input(event:InputEvent) -> void:
	if scripted and not test_live: return
	if event is InputEventKey and event.pressed and not event.echo:
		var code:int=event.physical_keycode if event.physical_keycode!=KEY_NONE else event.keycode
		if mode==INTRO and code==KEY_TAB: get_viewport().set_input_as_handled()
		handle(code)
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if mode==INTRO:
			var button:=hud.option_at(event.position)
			if button==Hud.START_BUTTON: handle(KEY_ENTER)
			elif button>=Hud.CAR_FIRST: select_car(button==Hud.CAR_FIRST+1)
			elif button>=Hud.PACE_FIRST: choose_pace(button-Hud.PACE_FIRST)
			elif button>=0: select_level(button)
		elif mode==FINISHED: handle(KEY_ENTER)
		elif mode==PAUSE: handle(KEY_ESCAPE)

func key_down(a:Key,b:Key) -> float:
	return float(Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b))

func pad() -> Vector4:
	return Vector4(key_down(KEY_A,KEY_LEFT)-key_down(KEY_D,KEY_RIGHT),key_down(KEY_W,KEY_UP),
		key_down(KEY_S,KEY_DOWN),float(Input.is_key_pressed(KEY_SHIFT)))

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ready_ok and not scripted and mode in [COUNT,RACING]:
		handle(KEY_ESCAPE)

func follow(dt:float) -> void:
	var p:=driver.pose.origin
	var f:=driver.pose.basis.x.slide(Vector3.UP).normalized()
	var side:=f.cross(Vector3.UP)
	var aim:=p
	var eye:=p
	if mode==INTRO:
		eye=p-f*6.5+side*3.03+Vector3.UP*1.84
		aim=p+f*1.31-side*2.37+Vector3.UP*.84
		camera.fov=40.
	else:
		# Keep the exit in view while the body rotates across the road.
		var motion:=driver.velocity.slide(Vector3.UP).normalized()
		var gap:=smoothstep(.04,.31,absf(driver.slip_angle))
		var weight:=smoothstep(3.,10.,driver.longitudinal)*(.23+.70*gap)
		var along:=f.lerp(motion,weight).normalized()
		cam_dir=along if camera_seed else cam_dir.lerp(along,1.-exp(-dt*10.)).normalized()
		# Open the view gradually with actual speed. A brief nitrous
		# release should not snap the lens back on a single frame.
		var desired:=smoothstep(4.,41.,driver.speed)
		camera_speed=desired if camera_seed else lerpf(camera_speed,desired,1.-exp(-dt*6.))
		var drift:=clampf(driver.slip_angle/.56,-1.,1.) if driver.drifting else 0.
		camera_slide=drift if camera_seed else lerpf(camera_slide,drift,1.-exp(-dt*6.))
		var boost:=float(driver.boosting)
		if driver.burst_time>0.:
			var punch:=1.-smoothstep(.08,.48,driver.burst_duration-driver.burst_time)
			boost+=punch*(.55+.25*driver.drift_tier)
		camera_boost=boost if camera_seed else lerpf(camera_boost,boost,1.-exp(-dt*(9. if driver.boosting else 4.)))
		var u:=camera_speed
		match view:
			0:
				eye=p-cam_dir*(7.15+.61*u)+Vector3.UP*(2.54-.34*u)
				eye-=cam_dir.cross(Vector3.UP)*(.67*camera_slide)
				aim=p+cam_dir*(8.4+2.8*u)+Vector3.UP*(.66+.17*u)
				camera.fov=55.+11.5*u+4.5*camera_boost
			1:
				eye=p-cam_dir*(9.4+.55*u)+Vector3.UP*5.4
				aim=p+cam_dir*6.3+Vector3.UP*.25
				camera.fov=52.+u*8.+camera_boost*3.
			2:
				eye=p+f*.27+Vector3.UP*1.23
				aim=p+f*14.+Vector3.UP*.86
				camera.fov=67.+u*9.+camera_boost*4.
		if inspection:
			eye=p+cam_dir*6.5+side*2.8+Vector3.UP*1.7
			aim=p+Vector3.UP*.63
			camera.fov=36.
		if track.field:
			var slope:=clampf(driver.pose.basis.x.y,-.17,.17)
			var ground_eye:=track.field.sample(eye.x,eye.z).x
			var lift:=smoothstep(.08,.34,driver.air_time)
			camera_lift=lift if camera_seed else lerpf(camera_lift,lift,1.-exp(-dt*7.))
			aim.y+=slope*(0. if inspection else (14. if view==2 else 5.))*(1.-camera_lift)
			if view!=2:
				eye.y=maxf(ground_eye+1.32,eye.y+(4. if inspection else -3.5)*slope)
				if not inspection:
					eye+=camera_lift*(Vector3.UP*1.45-cam_dir*1.1)
					aim.y-=camera_lift*minf(2.8,driver.air_gap*.63)
		if close_up:
			var outside:float=-1. if driver.lane.y>2.5 else 1.
			eye=p-cam_dir*4.64+side*outside*4.42+Vector3.UP*1.28
			aim=p+cam_dir*.43+Vector3.UP*.54
			if track.field:
				eye.y=maxf(eye.y,track.field.sample(eye.x,eye.z).x+.68)
			camera.fov=36.
		if view!=2 and driver.lane.z>4.:
			var edge:=track.closest(eye)
			if edge.z>7.4: eye.y+=minf(2.8,(edge.z-7.4)*.96)
		eye+=shake*Vector3(sin(elapsed*102.),sin(elapsed*151.),sin(elapsed*85.))
	if truck:
		var raised:=.56 if view==0 else .38
		eye.y+=raised
		aim.y+=.39
		if view==0: eye-=f*.58
	camera_seed=false
	camera.position=eye
	camera.look_at(aim)
	if mode==RACING and view==0 and not close_up and not inspection:
		camera.rotate_object_local(Vector3.BACK,.032*camera_slide)
	var intensity:=.43*smoothstep(.7,1.,camera_speed)+.67*camera_boost
	rush.visible=mode==RACING and not close_up and not inspection and intensity>.02
	if rush.visible: rush.material.set_shader_parameter("strength",intensity)

func rub_trail() -> void:
	if driver.skid<.27 or driver.pose.origin.y>.16 or driver.speed<4.:
		previous_wheels.clear()
		return
	var p:=driver.pose.origin-driver.pose.basis.x*1.32
	p.y=.019
	var side:=driver.pose.basis.z.slide(Vector3.UP).normalized()
	var ends:Array[Vector3]=[p+side*driver.car.lateral,p-side*driver.car.lateral]
	if previous_wheels.is_empty():
		previous_wheels=ends
		return
	if previous_wheels[0].distance_to(ends[0])<.32: return
	for i in 2:
		var a:=previous_wheels[i]
		var b:=ends[i]
		var d:=side*.108
		trails.append_array([a-d,a+d,b-d,b-d,a+d,b+d])
	previous_wheels=ends
	if trails.size()>1440: trails=trails.slice(12)
	trail_mesh.clear_surfaces()
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,trail_material)
	trail_mesh.surface_set_normal(Vector3.UP)
	for v in trails: trail_mesh.surface_add_vertex(v)
	trail_mesh.surface_end()

func advance(dt:float,command:Vector4,drifting:bool,auto:bool) -> void:
	if mode==PAUSE: return
	if mode==COUNT:
		var prior:=ceili(countdown)
		countdown-=dt
		if countdown<=.0001:
			mode=RACING
			sound.beep(true)
		elif ceili(countdown)!=prior: sound.beep(false)
	elif mode==RACING:
		bank+=dt*world.hz
		var steps:=floori(bank)
		if steps>0:
			bank-=steps
			var h:=float(steps)/world.hz
			elapsed+=h
			popup_time-=h
			notice-=h
			shake*=exp(-10.*h)
			driver.drive(h,command,drifting,auto)
			rivals.advance(h,elapsed,driver,travel)
			if driver.boundary_hits>last_rail:
				last_rail=driver.boundary_hits
				bump(.82)
			var sync:=scripted and not test_live
			var boxes:=rivals.colliders(driver.pose.origin,h)
			world.nearby(driver.pose.origin,driver.velocity,h,boxes)
			world.step(steps,not sync,driver.controls,driver.force,driver.torque,driver.strikes,boxes)
			if sync: receive(world.debug_snapshot())
			var road_dir:=track.tangent(driver.lane.x)
			wrong=wrong+h if road_dir.dot(driver.velocity)<-1. else 0.
			jam=jam+h if driver.pose.basis.y.y<.32 or driver.lane.z>10. else 0.
			if jam>.72: recover()
			if track.offroad:
				roost.update(h,driver,driver.rig,world.delta)
				sound.terrain(minf(driver.sink*25.,1.),driver.wet,driver.shear)
			else:
				roost.asphalt(h,driver)
				rub_trail()
	follow(dt)
	if mode==RACING: sound.drift(driver.drifting,driver.drift_charge,driver.burst_time)
	else: sound.drift(false,0.,0.)
	sound.update(dt,driver.rpm,driver.throttle if mode==RACING else 0.,driver.skid if mode==RACING else 0.,
		driver.boosting and mode==RACING,driver.speed if mode==RACING else 0.)
	hud.queue_redraw()

func _process(dt:float) -> void:
	if mode==LOADING:
		hud.queue_redraw()
		return
	if not scripted and ready_ok:
		advance(minf(.05,dt),pad(),Input.is_physical_key_pressed(KEY_SPACE),false)

func _exit_tree() -> void:
	if _worker.is_started(): _worker.wait_to_finish()
	if is_instance_valid(world): world.shutdown()
