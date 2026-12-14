extends Node
## Exercise the exported scene on the active rendering device. The pilot
## only emits analogue inputs, never motion or breakage data.
var out:=""
var film:=false
var short_run:=false
var failed:=false
var saved:={}
var peak:=0.
var worst:=0.

func check(ok:bool,why:String) -> void:
	if not ok:
		push_error(why)
		failed=true

func capture(path:String) -> void:
	if out.is_empty() or saved.has(path): return
	saved[path]=true
	var picture:=get_viewport().get_texture().get_image()
	check(picture.save_png(out.path_join(path+".png"))==OK,"Capture failed "+path)

func key(code:Key,down:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func handling(r,args:PackedStringArray) -> void:
	var reverse_turn:="--left" in args
	var turn:=KEY_A if reverse_turn else KEY_D
	var opposite:=KEY_D if reverse_turn else KEY_A
	var direction:=1. if reverse_turn else -1.
	var dt:=1./60.
	var start:=-1.
	var peak_slip:=0.
	var settled:=-1.
	var entered:=false
	var released:=false
	var counter:="--counter" in args
	var entry_v:=0.
	var slowest:=INF
	var entry_speed:=23. if "--fast" in args else 16.
	var hold:="--hold" in args
	var corner:="--bend" in args or hold
	var duration:=2.65 if hold else (1.15 if corner else .58)
	var neutral:="--neutral" in args
	var changed_lock:=false
	var launch_speed:=-1.
	var launch_angle:=0.
	var launch_tier:=0
	var launch_gain:=0.
	check(not r.driver.assists,"Unexpected steering assist")
	var corrected:=false
	var resumed:=false
	var sustained:=0.
	key(KEY_W,true)
	for frame in 900:
		# Leave the grid intact but let the pack clear the bend before measuring.
		if "--wait" in args and r.elapsed<2.4:
			r.advance(dt,Vector4.ZERO,false,false)
			await RenderingServer.frame_post_draw
			continue
		if corner and r.travel<104. and start<0.:
			r.advance(dt,r.driver.pilot(),false,true)
			await RenderingServer.frame_post_draw
			continue
		if (corner or r.driver.speed>entry_speed) and start<0.:
			start=r.elapsed
			entry_v=r.driver.speed
			if hold: r.driver.nitro=1.
			key(turn,true)
			key(KEY_SPACE,true)
		var age:float=r.elapsed-start
		if (hold or neutral) and start>=0.:
			if age>=.75 and not corrected:
				key(turn,false)
				if not neutral: key(opposite,true)
				corrected=true
			if not neutral and age>=.83 and not resumed:
				key(opposite,false)
				key(turn,true)
				resumed=true
		if start>=0. and age>=duration and not released:
			released=true
			key(turn,false)
			if counter: key(opposite,true)
			else: key(KEY_SPACE,false)
		if counter and released and age>duration+.115: key(KEY_SPACE,false)
		if counter and released and age>duration+.38: key(opposite,false)
		var pull:=Input.is_physical_key_pressed(KEY_SPACE)
		if not pull and start>=0. and launch_speed<0.:
			launch_speed=r.driver.speed
			launch_angle=absf(r.driver.slip_angle)
			launch_tier=r.driver.drift_tier
		r.advance(dt,r.pad(),pull,false)
		await RenderingServer.frame_post_draw
		if r.mode!=r.RACING or start<0.: continue
		var car=r.driver
		slowest=minf(slowest,car.speed)
		var beta:float=car.slip_angle*direction
		if car.drifting and not released:
			if not corrected or (resumed and age>1.1):
				check(direction*car.steer>0.,"Front wheels steered against held input")
			if corrected and direction*car.steer<-.01: changed_lock=true
			if neutral and age>1.02:
				check(absf(car.steer)<.012 and beta>.31,"Neutral steering killed the slide")
		if not pull and launch_speed>=0.:
			if age<=duration+.13:
				check(car.burst_time>0. and car.boosting and not car.drifting,"Delayed burst")
			if car.burst_time>0.:
				launch_gain=maxf(launch_gain,car.speed-launch_speed)
		if hold and corrected and not released:
			if car.drifting and car.grounded and beta>deg_to_rad(9.): sustained+=dt
			if not car.drifting:
				check(false,"Brief correction cancelled a held drift")
				break
		if beta>peak_slip and settled<0.: peak_slip=beta
		if car.drifting: entered=true
		if car.drifting and beta>.15 and (not corner or age>.86): capture("drift")
		if car.drifting and car.drift_tier==3 and car.tier_flash<.21: capture("max")
		if released and car.burst_time>0. and age>=duration+.16: capture("burst")
		if released and entered and not car.drifting and absf(beta)<.068 and settled<0.:
			settled=age-duration
			capture("caught")
		if "--trace" in args and frame%3==0:
			print("Probe t=%.2f v=%.1f s=%.1f lane=%.2f steer=%.1f beta=%.1f yaw=%.2f lock=%.2f drift=%.2f c=%.2f b=%.2f"%[age,car.speed,r.travel,car.lane.y,rad_to_deg(car.steer),rad_to_deg(car.slip_angle),car.angular.y,car.controls[2].z,car.drift_distance,car.drift_charge,car.burst_time])
		# Allow a fully charged burst to finish, including in traffic.
		if settled>=0. or age>duration+maxf(1.25,car.burst_duration): break
	for code in [KEY_W,KEY_A,KEY_D,KEY_SPACE]: key(code,false)
	var car=r.driver
	print("Drift entry=%.2f m/s min=%.2f retained=%.1f%%"%[entry_v,slowest,100.*slowest/maxf(entry_v,.01)])
	print("Drift peak=%.1f deg distance=%.2f m catch=%.3f s speed=%.1f reward=%.2f rails=%d"%[rad_to_deg(peak_slip),car.drift_distance,settled,car.speed,car.drift_reward,car.boundary_hits])
	check(start>0. and entered and released and peak_slip>.15 and peak_slip<.82,"Drift entry or control")
	if hold:
		print("Held slide after correction=%.3f s"%sustained)
		check(resumed and changed_lock and sustained>1.5 and car.drift_distance>50.,"Sustained slide after correction")
	elif corner: check(car.drift_distance>14. and absf(car.lane.y)<4.,"Sustain slide through first bend")
	print("Boost tier=%d release=%.1f deg start=%.2f m/s gain=%.2f m/s"%[launch_tier,rad_to_deg(launch_angle),launch_speed,launch_gain])
	check(launch_tier>=(3 if hold else (2 if corner else 1)) and launch_angle>.075,"Charge at release")
	check(launch_gain>(2. if corner else .65),"Burst did not accelerate the car")
	if hold: check(car.nitro==1. and car.drift_reward==0.,"Full tank burst consumed nitro")
	if corner and not hold and "--expert" in args:
		check(peak_slip>deg_to_rad(25.) and slowest>.84*entry_v,"Power slide lost angle or momentum")
	check(settled>=0. and car.drift_distance>=3. and car.reward_time>0. and (car.drift_reward>0. or car.nitro==1.) and r.resets==0 and car.boundary_hits==0,"Drift recovery")
	if not out.is_empty(): check(r.sound.save_wav(out.path_join("drift.wav"))==OK,"Drift audio")
	r.handle(KEY_BACKSPACE)
	check(not car.drifting and car.drift_distance==0. and car.reward_time==0. and car.burst_time==0. and car.drift_charge==0.,"Drift reset")
	if not failed: print("Verified SomeCar handling")
	get_tree().quit(int(failed))

func sprint(r) -> void:
	var hundred:=-1.
	var shift:=0
	key(KEY_W,true)
	for frame in 650:
		r.advance(1./60.,r.pad(),false,false)
		await RenderingServer.frame_post_draw
		if r.mode!=r.RACING: continue
		if r.driver.gear!=shift:
			shift=r.driver.gear
			print("Probe gear=",shift," km/h=",r.driver.speed*3.6," rpm=",r.driver.rpm)
		if hundred<0. and r.driver.speed*3.6>=100.: hundred=r.elapsed
		if r.travel>=80.: capture("pace")
		if r.travel>=100.: break
	key(KEY_W,false)
	print("Probe sprint 0-100=%.3f s 100m=%.3f s speed=%.1f km/h FOV=%.1f contacts=%d"%[hundred,r.elapsed,r.driver.speed*3.6,r.camera.fov,r.freight.smashed])
	check(r.travel>=100. and hundred>0. and r.resets==0 and r.driver.boundary_hits==0,"Straight-line run")
	check(hundred<3.15 and shift>=5 and r.camera.fov>60.,"Acceleration, gearing or chase camera regression")
	if not failed: print("Verified SomeCar sprint")
	get_tree().quit(int(failed))

func menu_events(r) -> void:
	var worst_us:=0
	var frames:=PackedInt64Array()
	var expected:int=r.level
	var pace:int=r.difficulty
	var truck:bool=r.truck
	var initial=r.track
	var stamp:int=r.world.tick
	for i in 60:
		var code:Key=[KEY_2,KEY_TAB,KEY_3,KEY_E,KEY_D,KEY_4,KEY_D,KEY_A,KEY_Q,KEY_1][i%10]
		if code==KEY_TAB: pace=(pace+1)%3
		elif code==KEY_1: expected=0
		elif code==KEY_2: expected=1
		elif code==KEY_3: expected=2
		elif code==KEY_4: expected=3
		elif code==KEY_Q or code==KEY_E: truck=not truck
		else: expected=posmod(expected+(1 if code==KEY_D else -1),r.RECORD.size())
		var before:=Time.get_ticks_usec()
		key(code,true)
		key(code,false)
		worst_us=maxi(worst_us,Time.get_ticks_usec()-before)
		await RenderingServer.frame_post_draw
		frames.append(Time.get_ticks_usec()-before)
		check(r.mode==r.INTRO and r.level==expected and r.difficulty==pace and truck==r.truck,"Menu key lost")
		check(r.track==initial and r.world.tick==stamp,"Selection touched simulation")
		if failed: break
	frames.sort()
	print("Probe menu n=",frames.size()," worst input ms=",worst_us*.001," median frame ms=",frames[frames.size()/2]*.001," p95 frame ms=",frames[floori(.95*frames.size())]*.001)
	check(worst_us<100000,"Blocking menu handler")

func start_race(r) -> void:
	var before:=Time.get_ticks_usec()
	if r.test_live:
		key(KEY_ENTER,true)
		key(KEY_ENTER,false)
	else: r.handle(KEY_ENTER)
	check(r.mode==r.LOADING,"Load on confirmation")
	while r.mode==r.LOADING: await get_tree().process_frame
	check(r.ready_ok and r.mode==r.COUNT and r.world.operational,"Loaded grid")
	print("Load to grid ms=",(Time.get_ticks_usec()-before)*.001)

# Measure displaced support under the racing line on the windward face.
# Only test runs request this full GPU readback.
func check_sand(r) -> void:
	var field=r.track.field
	var live:PackedFloat32Array=r.world.debug_snapshot(true).terrain
	var cut:=0.
	for i in range(54,95):
		for j in range(-4,5):
			var p:Vector3=r.track.point(i*.5,j*.5)
			var cell:=Vector2i(((Vector2(p.x,p.z)-field.origin)/field.pitch).round())
			var k:int=4*(cell.x+cell.y*field.size.x)
			cut=maxf(cut,field.cells[k]-live[8+k])
	print("Dune support drop under racing line (m)=",cut)
	check(cut>r.world.pitch,"Tyres did not displace the sand surface")

func run(r,args:PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--captures="): out=arg.trim_prefix("--captures=")
		if arg=="--film": film=true
		if arg=="--quick": short_run=true
	var sky:="--sky" in args
	var tide:="--tide" in args
	var desert:="--desert" in args or sky or tide
	var index:=3 if tide else (2 if sky else int(desert))
	var truck:="--truck" in args
	if truck: r.handle(KEY_E)
	if "--bake-menu" in args:
		r.hud.hide()
		for option in range(index if tide or sky else 0,index+1 if tide or sky else r.RECORD.size()):
			r.select_level(option)
			await start_race(r)
			if r.track.tide:
				# Photograph the first crossing with the actual displaced water.
				for i in 600:
					r.advance(1./30.,r.driver.pilot(),false,true)
					await RenderingServer.frame_post_draw
					if r.travel>=94.: break
				check(r.driver.wet>.05,"Preview missed the flooded crossing")
			r.mode=r.INTRO
			r.follow(0.)
			for i in 5: await RenderingServer.frame_post_draw
			capture(("truck%d" if truck else "lineup%d")%r.level)
		get_tree().quit(int(failed))
		return
	for i in 2:
		check(r.hud.option_at(Vector2(949.+301.*i,675.))==r.Hud.CAR_FIRST+i,"Vehicle buttons")
	var full_grid:="--all-regions" in args
	r.world.benchmark_all=full_grid
	for pace in [2,0,1]:
		r.handle(KEY_TAB)
		check(r.difficulty==pace,"Rival difficulty")
		check(r.hud.option_at(Vector2(222.+106.*pace,497.))==pace+r.Hud.PACE_FIRST,"Difficulty buttons")
	if r.test_live:
		for i in 4: await RenderingServer.frame_post_draw
		await menu_events(r)
		check(r.track==null and not r.world.operational,"Loading before confirmation")
		if "--menu" in args:
			if not failed: print("Verified SomeCar menu")
			get_tree().quit(int(failed))
			return
	if "--expert" in args: r.handle(KEY_TAB)
	r.handle(KEY_1+index)
	var tree:=get_tree()
	for i in 4: await RenderingServer.frame_post_draw
	capture("start")
	if "--garage-swap" in args:
		# Change model on a cached track, including a world at tick zero.
		r.handle(KEY_Q)
		await start_race(r)
		var initial_track=r.track
		var old_mass:float=r.driver.rig[3]
		r.handle(KEY_ESCAPE)
		r.handle(KEY_Q)
		r.handle(KEY_E)
		await start_race(r)
		check(r.track==initial_track and r.driver.car.truck==truck and r.driver.rig[3]!=old_mass,"Cached course failed to switch vehicle")
		r.handle(KEY_ESCAPE)
		r.handle(KEY_Q)
		print("Verified garage swap")
	check(r.level==index and r.mode==r.INTRO and r.truck==truck,"Select circuit")
	await start_race(r)
	check(r.driver.car.truck==truck and r.rivals.trucks.count(true) in [1,2],"Vehicle selection or rival lineup")
	check(r.rivals.difficulty==r.difficulty,"Keep pace on track switch")
	check(r.freight.count>=60 and r.track.offroad==desert and r.track.tide==tide and r.track.stunt==sky and r.place==4,"Starting grid")
	r.handle(KEY_ESCAPE)
	r.advance(.04,Vector4.ZERO,false,false)
	check(r.mode==r.PAUSE and r.countdown==3. and r.world.tick==0,"Pause during countdown")
	r.handle(KEY_ESCAPE)
	if "--sprint" in args:
		await sprint(r)
		return
	if "--handling" in args:
		await handling(r,args)
		return
	var sand_tested:=false
	var ai_peak:=Vector3.ZERO
	var ai_dry:=Vector3.ZERO
	var ai_wet:=Vector3.ZERO
	var ai_water:=Vector3.ZERO
	var ai_count:=Vector3.ZERO
	var ai_ford:=Vector3.ZERO
	var timed:=false
	var dry_samples:=0
	var dry_sink:=0.
	var dry_speed:=0.
	var wet_samples:=0
	var wet_speed:=0.
	var lap_progress:=0.
	var last_log:=0.
	var first:=-1.
	var frame:=0
	var paused:=false
	var max_wet:=0.
	var max_sink:=0.
	var lost:=0
	var max_height:=-INF
	var flights:=PackedInt32Array()
	if desert: flights.resize(r.track.field.jumps.size())
	var previous_air:=0.
	var min_height:=INF
	var used_boost:=false
	var steered:=false
	var next_gate:=1
	var sample_at:=0
	var drawn:=0
	var micros:=0
	const DT:=1./30.
	while frame<7200 and not failed:
		var cmd:Vector4=r.driver.pilot()
		if r.test_live:
			if frame==0: key(KEY_W,true)
			if frame==98: key(KEY_D,true)
			if frame==(100 if truck else 103): key(KEY_D,false)
			if frame==(101 if truck else 104): key(KEY_A,true)
			if frame==(103 if truck else 109): key(KEY_A,false)
			if frame==132: key(KEY_SHIFT,true)
			if frame==151: key(KEY_SHIFT,false)
			if r.travel<65.: cmd=r.pad()
			if cmd.x!=0.: steered=true
		if r.mode==r.RACING:
			if film:
				var side:bool=desert and ((r.travel>97. and r.travel<118.) or (r.travel>173. and r.travel<192.))
				var front:bool=r.travel>126. and r.travel<164.
				if r.close_up!=side: r.handle(KEY_B)
				if r.inspection!=front: r.handle(KEY_V)
			sample_at=Time.get_ticks_usec()
		r.advance(DT,cmd,false,not r.test_live or r.travel>=65.)
		await RenderingServer.frame_post_draw
		if sample_at>0:
			micros+=Time.get_ticks_usec()-sample_at
			drawn+=1
		if film: capture("%04d"%frame)
		frame+=1
		if r.mode==r.COUNT: continue
		if r.mode==r.FINISHED:
			capture("finish")
			break
		var s:float=r.travel
		var v:float=r.driver.speed
		if tide:
			if r.driver.grounded and s>25.:
				if r.driver.wet>.18:
					wet_samples+=1
					wet_speed+=v
				elif r.driver.wet<.01:
					dry_samples+=1
					dry_sink+=r.driver.sink
					dry_speed+=v
			if not timed and s>=45.:
				timed=true
				print("First climb truck=",r.truck," time=",r.elapsed," v=",v," sink=",max_sink)
			for i in 3:
				var reading:Vector3=r.rivals.telemetry(i)
				ai_peak[i]=maxf(ai_peak[i],reading.y)
				if reading.z>.18:
					ai_ford[i]+=1
					ai_water[i]=maxf(ai_water[i],reading.y)
					ai_wet[i]+=reading.x
				elif reading.z<.01 and r.rivals.progress[i]>25.:
					ai_count[i]+=1
					ai_dry[i]+=reading.x
		if desert:
			var station:float=r.driver.lane.x
			if previous_air>.18 and r.driver.air_time==0.:
				print("Probe jump s=%.2f airtime=%.2f peak=%.2f span=%.2f v=%.2f offset=%.2f"%[station,previous_air,r.driver.air_peak,r.driver.air_distance,v,r.driver.lane.y])
				for i in r.track.field.jumps.size():
					var ramp:Vector4=r.track.field.jumps[i]
					if station>ramp.x and station<ramp.x+ramp.w+10. and r.driver.landed>0.: flights[i]+=1
			previous_air=r.driver.air_time
			if sky:
				if s>34.: capture("ramp")
				if previous_air>.49 and r.driver.air_gap>2. and station>62. and station<135.: capture("flight")
				if s>139.: capture("falls")
				if s>154.: capture("lip")
				if s>159.: capture("curtain")
			elif tide:
				if s>24.: capture("ramp")
				if s>49.: capture("crest")
				if s>69. and not sand_tested:
					sand_tested=true
					check_sand(r)
				if s>74.: capture("lagoon")
				if s>98.: capture("spray")
				if s>136.: capture("summit")
				if s>189.: capture("crossing")
			else:
				if previous_air>.26 and r.driver.air_gap>.62 and station>216. and station<252.: capture("flight")
				if s>201.: capture("ramp")
		var lateral:float=r.driver.lane.y
		max_wet=maxf(max_wet,r.driver.wet)
		max_sink=maxf(max_sink,r.driver.sink)
		max_height=maxf(max_height,r.driver.pose.origin.y)
		min_height=minf(min_height,r.driver.pose.origin.y)
		if r.driver.wet>.16: capture("splash")
		if r.driver.detached>lost:
			var total:float=r.driver.rig[3]
			for part in 8:
				var k:int=r.driver.Rig.PART+16*part
				if r.driver.rig[k+3]>0.: total+=r.driver.rig[k+11]
			check(absf(total-r.driver.car.kg)<.005,"Release lost mass")
			lost=r.driver.detached
			print("Part release at ",s," m, remaining kg=",r.driver.rig[3]," lost=",lost)
			capture("damage")
		if r.driver.boosting: used_boost=true
		if r.elapsed>1.0 and r.world.tick-r.last_stamp>r.Structure.HZ: check(false,"GPU feedback stalled")
		if r.elapsed-last_log>=3.:
			print("t=%.2f distance=%.2f offset=%.2f v=%.1f rank=%d broken=%d resets=%d"%[r.elapsed,s,lateral,v,r.place,r.freight.smashed,r.resets])
			print("Grid at ",s," rivals=",r.rivals.progress)
			last_log=r.elapsed
			if s-lap_progress<4. and r.elapsed>6.: check(false,"Pilot stopped advancing")
			lap_progress=s
		peak=maxf(v,peak)
		worst=maxf(worst,absf(lateral))
		if not is_finite(v) or not r.driver.pose.is_finite(): check(false,"Nonfinite vehicle")
		if r.elapsed>.35: capture("grid")
		if s>25.: capture("approach")
		if r.freight.smashed>0 and first<0.:
			first=r.elapsed
			check(s>29.,"Unloaded obstacle broke spontaneously")
		if first>0. and r.elapsed>=first+.145: capture("race")
		if s>101.: capture("ford")
		if desert and s>103. and not saved.has("spray") and not out.is_empty() and not r.test_live:
			if not film:
				r.handle(KEY_B)
				r.follow(0.)
				await RenderingServer.frame_post_draw
			capture("spray")
			if not film: r.handle(KEY_B)
		if s>107.: capture("stream")
		if desert and s>111. and not saved.has("telemetry") and not out.is_empty() and not film and not r.test_live:
			r.handle(KEY_F3)
			await RenderingServer.frame_post_draw
			capture("telemetry")
			r.handle(KEY_F3)
		if s>45.: capture("crest")
		if s>68.: capture("second")
		if s>70.: capture("wall")
		if s>121.: capture("bend")
		if s>143. and not saved.has("nose") and not film and not r.test_live and not out.is_empty():
			r.handle(KEY_V)
			r.follow(0.)
			await RenderingServer.frame_post_draw
			capture("nose")
			r.handle(KEY_V)
		if s>300.: capture("town")
		if s>510.: capture("shore")
		if s>715.: capture("back")
		if s>40. and not paused:
			paused=true
			r.handle(KEY_ESCAPE)
			var pos:Vector3=r.player.position
			var tick:int=r.world.tick
			for k in 4:
				r.advance(DT,cmd,false,true)
				await RenderingServer.frame_post_draw
			check(r.player.position==pos and r.world.tick==tick,"Pause drift")
			r.handle(KEY_ESCAPE)
		if s>next_gate*100.:
			next_gate+=1
			check(absf(r.track.gap(s,r.driver.lane.x))<.05,"Progress inconsistent")
		if (r.test_live and s>(174. if sky else (119. if desert else 76.))) or (short_run and s>168.) or (film and r.elapsed>16.): break
	print("Race frames=",drawn," mean frame ms=",micros*.001/maxi(1,drawn)," live=",r.test_live)
	print("Rivals at ",r.travel," m: ",r.rivals.progress," finishes=",r.rivals.finish_times)
	print("Run frames=",frame," time=",r.elapsed," max_speed=",peak," max_offset=",worst,
		" contacts=",r.freight.smashed," resets=",r.resets," first=",first," rank=",r.place," laps=",r.times," materials=",r.materials_hit)
	print("Depth=",max_wet," sink=",max_sink," deltaY=",max_height-min_height," crush=",r.driver.crush," wear=",r.driver.rig.slice(320,352))
	if tide:
		print("Player truck=",truck," dry m/s=",dry_speed/maxi(1,dry_samples)," wet m/s=",wet_speed/maxi(1,wet_samples)," dry sink mm=",1000.*dry_sink/maxi(1,dry_samples))
		print("Rival impulses Ns=",r.rivals.impulse," peak m/s²=",ai_peak," wet peak=",ai_water)
		print("Rival dry m/s=",ai_dry/ai_count.max(Vector3.ONE)," wet m/s=",ai_wet/ai_ford.max(Vector3.ONE))
		for value in r.rivals.impulse: check(value>1.,"Missing rival particle response")
		if not (film or short_run or r.test_live):
			check(ai_ford[ai_ford.min_axis_index()]>0. and ai_water[ai_water.min_axis_index()]>1.,"Rivals did not feel water drag")
	if desert:
		print("Probe jump landings=",flights)
		print("Active ID peak=",r.world.peak," of ",r.world.bed.positions.size())
		check(r.world.peak>0 and (r.world.peak==r.world.bed.positions.size())==full_grid,"Missing material sleep")
		print("Carrier exchanges sand=",r.world.totals[0]," water=",r.world.totals[1]," absolute impulse Ns=",r.world.totals[2]/256.)
		if not r.test_live or r.travel>118.:
			check(max_wet>.095 and max_sink>.003 and max_height-min_height>.45,"Terrain contact")
			check(r.world.totals[0]>0 and r.world.totals[1]>0 and r.world.totals[2]>0,"No two-way material exchange")
	else:
		print("Probe coastal sand total=",r.world.bed.positions.size()," exchanges=",r.world.totals[0])
		check(r.world.totals[0]>0,"Coast never touched sand")
	check(first>0. and r.freight.smashed>=(1 if sky else 2) and peak>18. and r.resets==0,"Contact, speed or recovery regression")
	if film: check(r.sound.save_wav(out.path_join("audio.wav"))==OK,"Audio output")
	elif short_run or r.test_live:
		if r.test_live:
			key(KEY_W,false)
			check(steered and used_boost,"Live driving key bindings")
		# Read the most recent device history, including pending poses.
		var latest:Dictionary=r.world.debug_snapshot()
		var retained:PackedFloat32Array=latest.rig.slice(r.driver.Rig.NODE,r.driver.Rig.PATCH)
		var old:int=r.freight.smashed
		var stamp:int=r.world.tick
		var contacts:PackedInt32Array=latest.exchange.slice(13,16)
		r.handle(KEY_R)
		check(r.world.tick==stamp and r.world.totals==contacts,"Recovery rebuilt the simulation")
		check(r.driver.rig.slice(r.driver.Rig.NODE,r.driver.Rig.PATCH)==retained,"Recovery lost bodywork damage")
		check(r.world.operational and r.resets==1 and r.freight.smashed>=old,"Recovery reset damage")
		for k in 12:
			r.advance(DT,Vector4.ZERO,false,true)
			await RenderingServer.frame_post_draw
		check(r.last_stamp>stamp and r.freight.smashed>=old,"Recovery changed obstacle state")
	else:
		if tide:
			check(max_height-min_height>1.9 and max_wet>.2,"Dune height or basin depth")
		elif desert:
			for i in flights.size(): check(flights[i]>0,"No landing after ramp %d"%(i+1))
		check(lost>0 and r.driver.crush>.001,"Vehicle failed to deform or release panels")
		check(r.mode==r.FINISHED and r.times.size()==3 and r.sector==9 and used_boost,"Three-lap finish")
		check(r.place>=1 and r.place<=4 and r.best>0. and r.freight.smashed>=6,"Race scoring")
	r.handle(KEY_BACKSPACE)
	check(r.mode==r.COUNT and r.lap==1 and r.freight.smashed==0 and r.world.tick==0 and r.travel==0.,"Restart")
	for i in 3: r.handle(KEY_C)
	r.handle(KEY_M)
	check(r.view==0 and r.muted,"Camera or volume controls")
	r.handle(KEY_ESCAPE)
	r.handle(KEY_Q)
	check(r.mode==r.INTRO and not r.ready_ok,"Return to start")
	r.handle(KEY_1 if desert else KEY_2)
	check(r.level!=index and r.track.offroad==desert,"Preview should leave the current world alone")
	if r.test_live:
		await start_race(r)
		check(r.track.offroad!=desert and r.driver.car.truck==truck,"Switch level after race")
	if not failed: print("Verified SomeCar race")
	tree.quit(int(failed))
