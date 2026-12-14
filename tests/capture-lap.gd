extends SceneTree
## One continuous lap through the production scene. Run once per circuit.
## Only the spectator camera and broadcast graphics are owned by this tool.
const Race=preload("res://race.tscn")
const FPS:=60
const DT:=1./FPS
var circuit:=0
var output:=""
var proof:=false
var drift_start:=-1.
var drift_length:=0.
var longest:=0.
var high_speed:=0.
var peak_wet:=0.
var peak_air:=0.
var count:=0
var clearance:=0.
var angle_frame:=-2
var at_line:=-1

class Broadcast:
	extends "res://game/hud.gd"
	var detail:=false
	var record:=0.
	var time_after:=-1.
	func _draw() -> void:
		var level:int=race.level
		var accent:Color=[ICE,FIRE,LIME][level]
		if race.mode==race.COUNT:
			for i in 180:
				draw_rect(Rect2(4*i,0,4,810),Color(.016,.052,.10,.88*(1.-smoothstep(1.,179.,float(i)))))
			logo(62,64)
			words(61,357,"0%d    /    %s"%[level+1,TITLES[level]],29,accent,heavy)
			words(54,451,NAMES[level],78,MILK,heavy)
			banner(63,485,54,6,accent)
			words(65,540,["海岸追逐   ·   弯道漂移","沙丘跳坡   ·   浅滩竞速","峡谷飞跃   ·   瀑布穿行"][level],24,MILK)
			words(65,596,"%d m    /    ONE LAP"%roundi(track.length_m),21,LIGHT,digital)
			for i in 3:
				banner(64.+i*48.,690.,42.,16.,accent if race.countdown<=3.-i else FAINT)
			return
		if time_after>=0.:
			banner(-18,557,585,171,DARK,.18)
			banner(36,574,31,137,accent,.17)
			words(95,608,"%s    /    单圈成绩"%TITLES[level],22,accent,heavy)
			words(88,688,timer(race.times[0]),76,MILK,digital)
			var tag:String=["漂移","撞碎","飞跃"][level]
			var value:String=("%d 件"%roundi(record)) if level==1 else ("%.1f m"%record)
			words(396,643,tag,17,LIGHT)
			words(396,684,value,29,accent,heavy)
			return
		banner(34,32,268,51,DARK)
		banner(34,32,21,51,accent)
		words(62,66,"0%d"%[level+1],25,accent,digital)
		words(104,65,NAMES[level],23,MILK,heavy)
		words(230,65,"%d / 4"%race.place,19,LIGHT,digital)
		banner(1145,32,261,51,DARK)
		words(1170,64,"LAP",18,accent,heavy)
		words(1236,67,timer(race.lap_time()),28,MILK,digital)
		draw_rect(Rect2(42,88,247,4),DARK2)
		draw_rect(Rect2(42,88,247*clampf((race.travel-track.LINE)/track.length_m,0.,1.),4),accent)
		if race.elapsed<.62:
			banner(629,119,182,78,LIME)
			words(720,178,"GO!",55,DARK,heavy,true)
		if not detail:
			mini_map()
			instruments()
		else:
			banner(1192,690,211,66,DARK2)
			words(1224,739,"%03d"%roundi(car.speed*3.6),46,MILK,digital)
			words(1326,736,"km/h",17,accent)
		drift_meter()

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
		if arg.begins_with("--course="): circuit=int(arg.trim_prefix("--course="))-1
		if arg=="--proof": proof=true
	if circuit<0 or circuit>2 or not output.is_absolute_path() or not DirAccess.dir_exists_absolute(output):
		push_error("Expected --course=1..3 and an existing absolute --out directory")
		quit(1)
		return
	run.call_deferred()

func angle(r,along:float,across:float,rise:float,lead:float,fov:float,aim_height:=.68) -> void:
	var p:Vector3=r.driver.pose.origin
	var f:Vector3=r.cam_dir
	var side:=f.cross(Vector3.UP)
	var eye:=p+along*f+side*across+Vector3.UP*rise
	# Keep the lead car in view when another racer cuts across a dolly shot.
	var offset:=Vector2(eye.x-p.x,eye.z-p.z)
	var lift:=0.
	if r.mode==r.RACING:
		for rival in r.rivals.get_children():
			var d:Vector3=rival.position-p
			var v:=Vector2(d.x,d.z)
			var t:=clampf(v.dot(offset)/offset.length_squared(),0.,1.)
			var proximity:=1.-smoothstep(1.7,3.55,v.distance_to(t*offset))
			lift=maxf(lift,smoothstep(.04,.34,t)*proximity*maxf(0.,4.55+d.y-rise))
	if r.track.field:
		for t:float in [.3,.55,.8,1.]:
			var pt:=p.lerp(eye,t)
			var ground:float=r.track.field.sample(pt.x,pt.z).x
			lift=maxf(lift,(ground+.65-pt.y-(1.-t)*aim_height)/t)
	clearance=lift if angle_frame!=count-1 else lerpf(clearance,lift,.26 if lift>clearance else .065)
	angle_frame=count
	eye.y+=clearance
	r.camera.position=eye
	r.camera.fov=fov
	r.camera.look_at(p+f*lead+Vector3.UP*aim_height)
	r.rush.hide()

func frame_camera(r,overlay:Broadcast) -> void:
	var s:float=r.travel
	overlay.detail=false
	if r.mode==r.COUNT:
		var t:=smoothstep(0.,1.,1.-r.countdown/3.)
		angle(r,-4.6-2.6*t,4.85-2.85*t,1.36+1.32*t,1.48,42.+4.*t,.93)
		r.camera.rotate_y(.147)
		return
	if overlay.time_after>=0.:
		var t:=overlay.time_after
		angle(r,6.45+t,2.6-t,1.26+.55*t,0.,39.)
		return
	match circuit:
		0:
			if s>49. and s<91.:
				angle(r,-5.2,-3.9,1.5,1.,45.)
			elif s>217. and s<281.:
				angle(r,7.3,-2.2,1.42,0.,39.)
			elif s>355. and s<420.:
				angle(r,-6.,3.,7.1,1.8,52.)
			elif s>528. and s<595.:
				angle(r,-5.6,3.95,1.18,.7,41.)
			elif s>684. and s<752.:
				angle(r,6.9,2.3,1.36,0.,39.)
			else: return
		1:
			if s>77. and s<124.:
				angle(r,-5.4,3.45,3.25,.55,43.)
			elif s>=124. and s<168.:
				angle(r,7.,2.3,1.55,0.,38.)
			elif s>295. and s<344.:
				angle(r,6.8,-2.65,1.39,0.,43.)
			elif s>397. and s<442.:
				angle(r,-5.95,-3.8,3.12,.64,43.)
			elif s>493. and s<542.:
				angle(r,-5.5,4.3,1.45,.67,44.)
			elif s>613. and s<672.:
				angle(r,-7.6,3.,7.,1.5,50.)
			elif s>728. and s<773.:
				angle(r,-4.5,-4.5,3.1,.56,45.)
			else: return
		2:
			if s>142. and s<181.:
				angle(r,-5.7,4.2,1.55,.56,45.)
			elif s>251. and s<312.:
				angle(r,7.1,-1.9,1.28,0.,40.)
			elif s>342. and s<418.:
				angle(r,-5.65,-6.6,1.69,.9,46.)
			elif s>452. and s<502.:
				angle(r,-5.4,4.56,1.25,.35,42.)
			elif s>577. and s<641.:
				angle(r,-6.9,-2.2,7.7,1.7,55.)
			elif s>686. and s<755.:
				angle(r,8.4,3.55,2.,0.,44.)
			elif s>845. and s<924.:
				angle(r,-5.4,3.55,1.09,.4,40.)
			elif s>1100. and s<1151.:
				angle(r,-5.1,-4.3,1.55,.47,41.)
			else: return
	overlay.detail=true

func drive(r) -> void:
	# On the first right-hander, hold throttle and handbrake through a
	# brief countersteer, then release for a burst before resuming pursuit.
	if circuit==0 and r.travel>=101.:
		if drift_start<0.: drift_start=r.elapsed
		var age:float=r.elapsed-drift_start
		if age<1.94:
			var steer:float=1. if age>=.74 and age<.82 else (-1. if age<1.60 else 0.)
			r.advance(DT,Vector4(steer,1.,0.,0.),age<1.60,false)
			return
	r.advance(DT,r.driver.pilot(),false,true)

func run() -> void:
	var r=Race.instantiate()
	root.add_child(r)
	r.scripted=true
	r.testing=true
	r.set_process(false)
	r.hud.hide()
	r.choose_pace(2 if circuit==0 else 1)
	r.select_level(circuit)
	r.handle(KEY_ENTER)
	while r.mode==r.LOADING: await process_frame
	if not r.ready_ok:
		push_error("Course load failed")
		quit(1)
		return
	var overlay:=Broadcast.new()
	r.hud.get_parent().add_child(overlay)
	overlay.build(r)
	overlay.bind_course()
	var file:FileAccess
	if not proof:
		file=FileAccess.open(output.path_join("race.mjpg"),FileAccess.WRITE)
		if not file:
			quit(1)
			return
	var crossed:=-1
	var next_log:=0
	for n in 5400:
		drive(r)
		if r.times.size()>0 and crossed<0:
			crossed=n
			at_line=r.freight.smashed
			print("Crossed finish frame ",n)
		if crossed>=0: overlay.time_after=(n-crossed)*DT
		drift_length=maxf(drift_length,r.driver.drift_distance)
		longest=maxf(longest,r.driver.air_distance)
		peak_air=maxf(peak_air,r.driver.air_gap)
		peak_wet=maxf(peak_wet,r.driver.wet)
		high_speed=maxf(high_speed,r.driver.speed*3.6)
		overlay.record=[drift_length,float(at_line),longest][circuit]
		frame_camera(r,overlay)
		overlay.queue_redraw()
		await RenderingServer.frame_post_draw
		if r.travel>=next_log:
			print("Frame %d s=%.1f lane=%.2f drift=%.1f air=%.1f hit=%d resets=%d"%[n,r.travel,r.driver.lane.y,drift_length,longest,r.freight.smashed,r.resets])
			next_log+=50
		if not proof or n%60==30:
			var picture:=root.get_texture().get_image()
			if not proof: file.store_buffer(picture.save_jpg_to_buffer(.985))
			if n%60==30: picture.save_jpg(output.path_join("%04d.jpg"%n),.95)
		count+=1
		if r.resets>0 or (crossed>=0 and n-crossed>=107): break
	if file: file.close()
	var ok:bool=crossed>0 and r.resets==0 and r.freight.smashed>0 and r.times.size()==1
	if circuit==0: ok=ok and drift_length>=18.
	if circuit>0: ok=ok and peak_wet>.10 and peak_air>1.
	if circuit==2: ok=ok and longest>30.
	if not proof and r.sound.save_wav(output.path_join("race.wav"))!=OK: ok=false
	var info:={"level":circuit+1,"fps":FPS,"frames":count,"crossed":crossed,"times":Array(r.times),
		"kmh":high_speed,"drift":drift_length,"air":longest,"height":peak_air,"depth":peak_wet,
		"broken":at_line,"detached":r.driver.detached,"resets":r.resets,"contacts":Array(r.world.totals),"verified":ok}
	var report:=FileAccess.open(output.path_join("lap.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify(info,"  "))
	report.close()
	print(JSON.stringify(info))
	quit(0 if ok else 1)
