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

func run(r,args:PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--captures="): out=arg.trim_prefix("--captures=")
		if arg=="--film": film=true
		if arg=="--quick": short_run=true
	var desert:="--desert" in args
	var full_grid:="--all-regions" in args
	r.world.benchmark_all=full_grid
	if desert: r.handle(KEY_2)
	check(r.level==int(desert) and r.track.offroad==desert,"Select circuit")
	var tree:=get_tree()
	for i in 4: await RenderingServer.frame_post_draw
	capture("start")
	check(r.freight.count>=60 and r.mode==r.INTRO and r.place==4,"Starting grid")
	r.handle(KEY_ENTER)
	r.handle(KEY_ESCAPE)
	r.advance(.04,Vector4.ZERO,false,false)
	check(r.mode==r.PAUSE and r.countdown==3. and r.world.tick==0,"Pause during countdown")
	r.handle(KEY_ESCAPE)
	var lap_progress:=0.
	var last_log:=0.
	var first:=-1.
	var frame:=0
	var paused:=false
	var max_wet:=0.
	var max_sink:=0.
	var lost:=0
	var max_height:=-INF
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
			if frame==103: key(KEY_D,false)
			if frame==104: key(KEY_A,true)
			if frame==109: key(KEY_A,false)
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
		r.advance(DT,cmd,false,true)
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
			check(absf(total-r.driver.KG)<.005,"Release lost mass")
			lost=r.driver.detached
			print("Part release at ",s," m, remaining kg=",r.driver.rig[3]," lost=",lost)
			capture("damage")
		if r.driver.boosting: used_boost=true
		if r.elapsed>1.0 and r.world.tick-r.last_stamp>r.Structure.HZ: check(false,"GPU feedback stalled")
		if r.elapsed-last_log>=3.:
			print("t=%.2f distance=%.2f offset=%.2f v=%.1f rank=%d broken=%d resets=%d"%[r.elapsed,s,lateral,v,r.place,r.freight.smashed,r.resets])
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
		if (r.test_live and s>(119. if desert else 76.)) or (short_run and s>168.) or (film and r.elapsed>16.): break
	print("Race frames=",drawn," mean frame ms=",micros*.001/maxi(1,drawn)," live=",r.test_live)
	print("Run frames=",frame," time=",r.elapsed," max_speed=",peak," max_offset=",worst,
		" contacts=",r.freight.smashed," resets=",r.resets," first=",first," rank=",r.place," laps=",r.times," materials=",r.materials_hit)
	print("Depth=",max_wet," sink=",max_sink," deltaY=",max_height-min_height," crush=",r.driver.crush," wear=",r.driver.rig.slice(320,352))
	if desert:
		print("Active ID peak=",r.world.peak," of ",r.world.bed.positions.size())
		check(r.world.peak>0 and (r.world.peak==r.world.bed.positions.size())==full_grid,"Missing material sleep")
		print("Carrier exchanges sand=",r.world.totals[0]," water=",r.world.totals[1]," absolute impulse Ns=",r.world.totals[2]/256.)
		if not r.test_live or r.travel>118.:
			check(max_wet>.095 and max_sink>.003 and max_height-min_height>.45,"Terrain contact")
			check(r.world.totals[0]>0 and r.world.totals[1]>0 and r.world.totals[2]>0,"No two-way material exchange")
	check(first>0. and r.freight.smashed>=2 and peak>18. and r.resets==0,"Contact, speed or recovery regression")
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
		check(r.world.tick==stamp and (not desert or r.world.totals==contacts),"Recovery rebuilt the simulation")
		check(r.driver.rig.slice(r.driver.Rig.NODE,r.driver.Rig.PATCH)==retained,"Recovery lost bodywork damage")
		check(r.world.operational and r.resets==1 and r.freight.smashed>=old,"Recovery reset damage")
		for k in 12:
			r.advance(DT,Vector4.ZERO,false,true)
			await RenderingServer.frame_post_draw
		check(r.last_stamp>stamp and r.freight.smashed>=old,"Recovery changed obstacle state")
	else:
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
	check(r.mode==r.INTRO,"Return to start")
	r.handle(KEY_1 if desert else KEY_2)
	check(r.track.offroad!=desert and r.world.operational,"Switch level after race")
	if not failed: print("Verified SomeCar race")
	tree.quit(int(failed))
