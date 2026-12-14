extends Control
## Timing graphics are drawn in a fixed 1440 x 810 design space.
const MILK:=Color("#fffbed")
const DARK:=Color("#0a1a2bf2")
const DARK2:=Color("#0d1b2dcc")
const LIGHT:=Color("#d3e4ea")
const FIRE:=Color("#ff542e")
const LIME:=Color("#c8fc52")
const ICE:=Color("#55e8eb")
const TIDE:=Color("#4ef0c5")
const GOLD:=Color("#ffcf55")
const FAINT:=Color(1.,1.,1.,.22)
const DRIFT_HELP:="按住 W + A / D + 空格起漂    反打控角    松空格喷射"
const DRIFT_COLORS:=[MILK,ICE,LIME,GOLD]
const DRIFT_LABELS:=["漂移蓄力","一阶漂移","二阶漂移","极限漂移"]
const BURST_LABELS:=["漂移完成","一阶喷射","二阶喷射","极限喷射"]
const AMBER:=Color("#ff812e")
const PACE:=["休闲","竞速","专家"]
const NAMES:=["日湾环线","赤沙峡谷","飞瀑天路","潮汐沙海"]
const TITLES:=["PORTO SOLE","OASIS RALLY","SKY FALLS","DUNE TIDE"]
const DETAILS:=["公路 · 薄沙","沙丘 · 涉水 · 跳坡","大跳台 · 瀑布","全沙路面 · 冲坡 · 涉水"]
const ACCENTS:=[ICE,FIRE,LIME,TIDE]
const PREVIEW:=[preload("../art/lineup0.png"),preload("../art/lineup1.png"),preload("../art/lineup2.png"),preload("../art/lineup3.png")]
const TRUCK_PREVIEW:=[preload("../art/truck0.png"),preload("../art/truck1.png"),preload("../art/truck2.png"),preload("../art/truck3.png")]
const CARS:=["疾风 GT","荒原 4×4"]
const TRAITS:=["低底盘 · 高速灵活","大轮高底盘 · 沙地快"]
const CAR_TINT:=[ICE,GOLD]
const CAR_X:=804.
const CAR_Y:=631.
const CAR_STEP:=301.
const CAR_WIDTH:=290.
const CAR_HEIGHT:=88.
const CARD_TOP:=183.
const CARD_HEIGHT:=65.
const CARD_STEP:=71.
const PACE_FIRST:=4
const START_BUTTON:=PACE_FIRST+3
const CAR_FIRST:=START_BUTTON+1
const LOAD_TEXT:=["准备比赛","生成地形","铺设赛道","车辆就位","启动模拟"]
var lengths:=PackedFloat32Array()
var heavy:=SystemFont.new()
var plain:=SystemFont.new()
var digital:=SystemFont.new()
var map_points:=PackedVector2Array()
var map_center:=Vector2.ZERO
var map_scale:=1.
var outlines:Array[PackedVector2Array]=[]
var race
var track
var car

func build(game) -> void:
	map_points.clear()
	if outlines.is_empty():
		for index in NAMES.size():
			var curve:Curve3D=game.Track.route(index>0,index==2,index==3)
			lengths.append(curve.get_baked_length())
			var line:=PackedVector2Array()
			var bounds:=Rect2()
			for v:Vector3 in curve.tessellate():
				var p:=Vector2(v.x,v.z)
				bounds=bounds.expand(p)
				line.append(p)
			var scale_map:=minf(97./bounds.size.x,45./bounds.size.y)
			var center:=Vector2(411.,CARD_TOP+index*CARD_STEP+.5*CARD_HEIGHT)
			for k in line.size(): line[k]=center+(line[k]-bounds.get_center())*scale_map
			outlines.append(line)
	race=game
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heavy.font_names=PackedStringArray(["Arial Black","Bahnschrift","Microsoft YaHei UI","Noto Sans CJK SC"])
	heavy.font_weight=900
	plain.font_names=PackedStringArray(["Bahnschrift","Microsoft YaHei UI","Noto Sans CJK SC"])
	plain.font_weight=610
	digital.font_names=PackedStringArray(["Bahnschrift","Arial","Microsoft YaHei UI"])
	digital.font_weight=800

func bind_course() -> void:
	map_points.clear()
	car=race.driver
	track=race.track
	var bounds:=Rect2()
	for p:Vector3 in track.samples:
		bounds=bounds.expand(Vector2(p.x,p.z))
	map_center=bounds.get_center()
	map_scale=minf(218./bounds.size.x,150./bounds.size.y)
	for i in range(201):
		map_points.append(map_point(track.length_m*i/200.))

func map_point(s:float) -> Vector2:
	var p:Vector3=track.flat_point(s)
	return Vector2(153.,665.)+(Vector2(p.x,p.z)-map_center)*map_scale

func banner(x:float,y:float,w:float,h:float,color:Color,k:=.22) -> void:
	var r:=h*k
	draw_colored_polygon(PackedVector2Array([Vector2(x+r,y),Vector2(x+w,y),Vector2(x+w-r,y+h),Vector2(x,y+h)]),color)

func words(x:float,y:float,value:String,sz:int,col:=MILK,font:Font=null,center:=false) -> void:
	var f:=plain if font==null else font
	if center: x-=f.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*.5
	draw_string(f,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func timer(seconds:float) -> String:
	if seconds<=0.: return "--:--.---"
	var ms:=roundi(seconds*1000.)
	return "%d:%02d.%03d"%[ms/60000,ms/1000%60,ms%1000]

func logo(x:float,y:float) -> void:
	for i in 2: banner(x+i*14.,y,20.,25.,FIRE,.35)
	words(x+43,y+22,"SOME",26,MILK,heavy)
	words(x+126,y+22,"CAR",26,FIRE,heavy)

func marker(s:float,color:Color,radius:float) -> void:
	var p:=map_point(s)
	draw_circle(p,radius+2.5,DARK,true,-1,true)
	draw_circle(p,radius,color,true,-1,true)

func mini_map() -> void:
	draw_polyline(map_points,DARK2,10.,true)
	draw_polyline(map_points,MILK,4.,true)
	for i in 3:
		marker(track.LINE+i*track.length_m/3.,LIME,3.8)
	for i in 3: marker(race.rivals.progress[i],race.rivals.colors[i],5.)
	var t:Vector3=car.pose.basis.x
	var p:=map_point(car.lane.x)
	var a:=atan2(t.z,t.x)
	draw_circle(p,13.,DARK,true,-1,true)
	var verts:=PackedVector2Array()
	for v:Vector2 in [Vector2(12.,0.),Vector2(-8.,-8.),Vector2(-5.,0.),Vector2(-8.,8.)]:
		verts.append(p+v.rotated(a))
	draw_colored_polygon(verts,LIME)

func instruments() -> void:
	var kph:=roundi(car.speed*3.6)
	banner(1115,626,289,132,DARK,.15)
	banner(1115,750,270,8,ICE if car.boosting else FAINT)
	banner(1115,750,maxf(3.,270.*car.nitro),8,ICE)
	banner(1139,642,58,53,FIRE,.16)
	var g:="R" if car.gear<0 else ("%d"%car.gear if kph>0 else "N")
	words(1168,681,g,34,MILK,heavy,true)
	words(1256,698,"%03d"%kph,79,MILK,digital,true)
	words(1330,693,"km/h",16,LIGHT)
	words(1134,740,"N2O    %d%%"%roundi(car.nitro*100.),16,ICE,heavy)
	words(1283,739,"SHIFT  氮气",15,MILK)
	for i in 22:
		var lit:bool=car.rpm/8500.*22.>i
		banner(1136+i*11.1,710,10.,7.,(FIRE if i>17 else MILK) if lit else FAINT)
	banner(1202,582,202,38,DARK,.19)
	words(1219,608,"撞碎",16,LIGHT)
	words(1266,609,"%02d  /  %02d"%[race.freight.smashed,race.freight.count],20,MILK,digital)
	words(1366,607,"件",15,LIGHT)

	banner(1129,537,275,39,DARK,.18)
	words(1149,563,"车身",16,LIGHT)
	words(1193,564,"%d%%"%roundi(car.integrity*100.),20,MILK,digital)
	for i in 8:
		var wear:float=car.rig[car.Rig.DAMAGE+4*i]
		var tint:=LIME.lerp(Color("#ff9b26"),wear).lerp(FIRE,smoothstep(.48,1.,wear))
		banner(1252+i*16.,549.,15.,14.,tint if wear<1. else FAINT)
	if track.offroad:
		banner(1140,494,264,37,DARK2,.18)
		var tag:="涉水   %d cm"%roundi(car.wet*100.) if car.wet>.015 else "陷砂   %d mm"%roundi(car.sink*1000.)
		words(1163,519,tag,17,ICE if car.wet>.015 else MILK)
		for i in 4:
			var pressure:float=car.rig[car.Rig.PATCH+i*4]
			var h:=clampf(pressure/300.,1.,23.)
			banner(1312+i*17.,523.-h,13.,h,ICE if pressure>90. else FIRE,.12)

# Each bank fills independently, with an extra gap at the two thresholds.
func charge_bar(y:float,charge:float,burst:bool) -> void:
	for i in 3:
		var tint:Color=DRIFT_COLORS[i+1]
		if burst: tint=DRIFT_COLORS[car.drift_tier]
		var x:=484.+159.*i
		for j in 7:
			var fill:=clampf((charge-i)*7.-j,0.,1.)
			var left:=x+21.*j
			banner(left,y,22.,13.,FAINT,.32)
			if fill<=0.: continue
			var ink:=tint
			if i==2 and (not burst or car.drift_tier==3): ink=GOLD.lerp(AMBER,j/6.)
			banner(left,y,4.16+17.84*fill,13.,ink,.32)

func drift_meter() -> void:
	var sliding:bool=car.drifting
	var firing:bool=car.burst_time>0.
	if not sliding and not firing and (car.air_time>.20 or car.landed>0.):
		var jumping:bool=car.air_time>.20
		banner(528,717,384,58,DARK)
		banner(528,717,21,58,ICE)
		words(560,753,"腾空" if jumping else "落地",22,ICE)
		words(635,752,"%.1f m"%car.air_distance,27,MILK,digital)
		words(774,751,"高  %.1f m"%car.air_peak,19,LIME)
		return
	if not sliding and not firing and car.reward_time<=0.: return
	var tier:int=car.drift_tier
	var accent:Color=DRIFT_COLORS[tier]
	# A single impulse on tier-up or release, tied to the simulation clock.
	var pulse:=clampf(car.tier_flash/.32,0.,1.)
	if firing: pulse=maxf(pulse,1.-smoothstep(0.,.32,car.burst_duration-car.burst_time))
	var y:=689.-6.*pulse
	if not sliding and not firing: y+=18.*(1.-smoothstep(0.,.17,car.reward_time))
	var title:String=DRIFT_LABELS[tier] if sliding else BURST_LABELS[tier]
	var tint:=accent.lerp(MILK,.8*pulse)
	banner(469,y,502,85,DARK,.21)
	banner(476,y,147,55,tint,.21)
	words(550,y+36,title,24,DARK,heavy,true)
	if pulse>0. or tier==3:
		for side in [-1.,1.]:
			for i in 3:
				var alpha:=maxf(pulse,.8 if tier==3 else 0.)*(1.-.29*i)
				var x:float=710.+side*(251.+15.*i+25.*(1.-pulse))
				banner(x,y+18.,20.,49.,Color(AMBER if tier==3 else accent,alpha),.21)
	var charge:float=car.drift_charge
	if sliding:
		words(664,y+39,"%d°"%roundi(absf(rad_to_deg(car.slip_angle))),34,MILK,digital,true)
		words(774,y+38,"%.1f m"%car.drift_distance,28,MILK,digital,true)
		words(893,y+35,("松空格喷射" if car.throttle>.15 else "给油再松手") if tier>0 else "保持漂移",18,accent,heavy,true)
	else:
		var bonus:=roundi(car.drift_reward*100.)
		var gain:="氮气 +%d%%"%bonus if bonus>0 else ("氮气已满" if car.nitro>=.999 else "氮气回收")
		words(689,y+38,"%.1f m"%car.drift_distance,28,MILK,digital,true)
		words(809,y+35,gain,18,ICE,heavy,true)
		if firing:
			words(909,y+37,"%.1f s"%(ceilf(car.burst_time*10.)*.1),26,accent,digital,true)
			charge=3.*clampf(car.burst_time/maxf(.001,car.burst_duration),0.,1.)
		else:
			words(909,y+35,"喷射完成" if tier>0 else "漂移结束",17,LIGHT,plain,true)
			if tier>0: charge=0.
	charge_bar(y+60.,charge,not sliding and tier>0)

func race_bar() -> void:
	banner(34,32,166,77,DARK)
	banner(34,32,24,77,FIRE)
	words(65,89,"%d"%race.place,54,MILK,heavy)
	words(112,78,"/  4",23,LIGHT,digital)
	words(113,100,"名次",14,LIGHT)
	banner(191,32,157,77,DARK)
	words(221,85,"%d"%race.lap,46,LIME,heavy)
	words(267,78,"/  3",23,MILK,digital)
	words(268,100,"圈数",14,LIGHT)
	banner(34,117,236,38,DARK2)
	words(53,143,TITLES[race.level],16,MILK,heavy)
	words(190,143,NAMES[race.level],14,LIME)
	banner(1135,32,270,77,DARK,.18)
	words(1164,67,"本圈",16,LIGHT)
	words(1230,70,timer(race.lap_time()),32,MILK,digital)
	words(1160,96,"最快圈",14,LIME)
	words(1231,96,timer(race.best),19,LIME,digital)
	if race.muted: words(1085,61,"静音",15,DARK)
	if race.popup_time>0.:
		banner(584,115,272,44,DARK2)
		words(720,145,race.popup,21,LIME,plain,true)
	if car.turn_sign!=0 and race.mode==race.RACING:
		var tone:Color=FIRE if car.brake_zone else DARK2
		var turn_text:="‹   左弯" if car.turn_sign>0 else "右弯   ›"
		banner(591,50,258,47,tone)
		words(616,82,turn_text,22,MILK)
		words(721,81,"减速" if car.brake_zone else "建议",15,MILK)
		words(764,83,"%02d"%roundi(car.corner_speed*3.6),26,MILK if car.brake_zone else LIME,digital)
		words(798,82,"km/h",13,LIGHT)
	if race.wrong>1.:
		banner(548,176,344,48,FIRE)
		words(720,207,"逆行    ·    R 回到赛道",21,MILK,plain,true)
	elif race.notice>0.:
		banner(546,176,348,43,DARK)
		words(720,205,race.hint,19,MILK,plain,true)

func controls() -> void:
	banner(114,749,1212,41,DARK2,.25)
	words(720,776,"W  加速      S  刹车 / 倒车      A D  转向      空格  手刹 / 漂移      Shift  氮气      R  复位      C  镜头     V  车头     B  侧拍     F3  物理     Esc  暂停",17,MILK,plain,true)

func option_at(p:Vector2) -> int:
	for i in NAMES.size():
		if Rect2(46.,CARD_TOP+CARD_STEP*i,439.,CARD_HEIGHT).has_point(p): return i
	for i in PACE.size():
		if Rect2(171.+106.*i,476.,102.,42.).has_point(p): return PACE_FIRST+i
	if p.y>=CAR_Y and p.y<CAR_Y+CAR_HEIGHT:
		var edge:=(CAR_Y+CAR_HEIGHT-p.y)*.13
		for i in CARS.size():
			var x:=p.x-CAR_X-CAR_STEP*i-edge
			if x>=0. and x<CAR_WIDTH-CAR_HEIGHT*.13: return CAR_FIRST+i
	return START_BUTTON if Rect2(47.,544.,430.,66.).has_point(p) else -1

func car_icon(origin:Vector2,truck:bool,ink:Color,cutout:Color) -> void:
	draw_set_transform(origin)
	if truck:
		draw_colored_polygon(PackedVector2Array([Vector2(0,16),Vector2(26,16),Vector2(28,3),
			Vector2(52,3),Vector2(64,16),Vector2(83,18),Vector2(86,29),Vector2(0,29)]),ink)
		draw_colored_polygon(PackedVector2Array([Vector2(32,7),Vector2(50,7),Vector2(58,16),Vector2(32,16)]),cutout)
		draw_line(Vector2(5,16),Vector2(26,5),ink,3.,true)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(0,23),Vector2(29,11),Vector2(49,11),
			Vector2(65,22),Vector2(83,25),Vector2(86,34),Vector2(0,34)]),ink)
		draw_colored_polygon(PackedVector2Array([Vector2(18,22),Vector2(30,14),Vector2(48,14),Vector2(59,22)]),cutout)
		draw_line(Vector2(1,18),Vector2(14,18),ink,3.)
		draw_line(Vector2(8,18),Vector2(8,24),ink,3.)
	draw_line(Vector2(40,6 if truck else 13),Vector2(40,24),ink,3.)
	for x in [17,68]:
		var p:=Vector2(x,30 if truck else 33)
		var radius:=10. if truck else 7.
		draw_circle(p,radius+2.,cutout,true,-1.,true)
		draw_circle(p,radius,ink,true,-1.,true)
		draw_circle(p,3.,cutout,true,-1.,true)
	draw_set_transform(Vector2.ZERO)

func garage() -> void:
	banner(603,CAR_Y,191,CAR_HEIGHT,DARK,.13)
	words(702,669,"选择车辆",25,MILK,heavy,true)
	words(698,700,"Q   /   E    切换",17,LIGHT,plain,true)
	for i in CARS.size():
		var x:=CAR_X+i*CAR_STEP
		var selected:=i==int(race.truck)
		var bg:Color=CAR_TINT[i] if selected else DARK
		var ink:=DARK if selected else MILK
		banner(x,CAR_Y,CAR_WIDTH,CAR_HEIGHT,bg,.13)
		car_icon(Vector2(x+22,653),i==1,ink,bg)
		words(x+126,669,CARS[i],25,ink,heavy)
		words(x+120,699,TRAITS[i],16,ink if selected else LIGHT)
		if selected:
			draw_polyline(PackedVector2Array([Vector2(x+242,659),Vector2(x+248,665),Vector2(x+260,651)]),DARK,4.,true)

func start() -> void:
	# Each car and course pair has a still from the game. Changing either
	# selection leaves the previous world asleep until the player confirms.
	var photos:=TRUCK_PREVIEW if race.truck else PREVIEW
	draw_texture_rect(photos[race.level],Rect2(0,0,1440,810),false)
	for i in 150:
		var alpha:=.94*(1.-smoothstep(14.,149.,float(i)))
		draw_rect(Rect2(5.*i,0.,5.,810.),Color(.016,.05,.095,alpha))
	banner(-65,27,325,51,DARK)
	logo(48,40)
	var tidal:bool=race.level==3
	var highlight:=GOLD if tidal else LIME
	words(48,117,"S E L E C T    C I R C U I T",15,highlight,heavy)
	words(46,169,"选择赛道",40,MILK,heavy)
	words(303,166,"1 – 4    /    A  D    切换",17,MILK)
	for i in NAMES.size():
		var y:=CARD_TOP+CARD_STEP*i
		var chosen:bool=i==race.level
		var ink:=DARK if chosen else MILK
		var accent:Color=ACCENTS[i]
		banner(42,y,451,CARD_HEIGHT,MILK if chosen else DARK,.13)
		banner(42,y,20,CARD_HEIGHT,accent,.13)
		words(76,y+30,"0%d"%(i+1),24,FIRE if chosen else LIGHT,heavy)
		words(128,y+30,NAMES[i],24,ink,heavy)
		words(76,y+54,TITLES[i]+"     /     "+DETAILS[i],15,ink)
		var line:=outlines[i]
		draw_polyline(line,ink,3.,true)
		draw_circle(line[0],5.5,accent,true,-1.,true)
	words(54,504,"对手   TAB",18,MILK,heavy)
	for i in PACE.size():
		var x:=171.+106.*i
		var chosen:bool=i==race.difficulty
		banner(x,476,102,42,(TIDE if tidal else ICE) if chosen else DARK,.16)
		words(x+51.,504,PACE[i],19,DARK if chosen else MILK,heavy,true)
	if race.mode==race.LOADING:
		var phase:float=fmod(Time.get_ticks_msec()*.004,TAU)
		banner(44,544,441,66,DARK)
		draw_arc(Vector2(95,577),14.,phase,phase+4.8,26,LIME,4.,true)
		words(250,586,LOAD_TEXT[race.loading_step],24,MILK,heavy,true)
		for i in 5: banner(362.+18.*i,566.,14.,22.,LIME if i<=race.loading_step else FAINT)
	else:
		banner(44,544,441,66,highlight)
		words(73,586,"ENTER",23,DARK,heavy)
		words(222,587,"开始比赛",26,DARK,heavy)
		words(430,587,"›",34,DARK,heavy)
	words(56,645,"3 圈    /    全程 %.2f km    /    3 名对手随机选车"%(lengths[race.level]*3./1000.),18,MILK)
	words(56,682,DRIFT_HELP,18,TIDE if tidal else ICE)
	words(56,713,"全程松沙铺底，冲上 4 座沙丘，穿过 3 片宽浅滩" if tidal else "漂移蓄力共三阶    ·    撞碎路障补充氮气",17,LIGHT)
	if race.best>0.:
		banner(1120,39,278,49,DARK2)
		words(1146,71,"个人最快   "+timer(race.best),21,LIME)
	garage()
	controls()

func panel(finished:bool) -> void:
	draw_rect(Rect2(0,0,1440,810),Color(.015,.043,.08,.53))
	banner(408,188,624,400,DARK,.14)
	banner(463,188,569,10,FIRE)
	logo(629,227)
	var title:="比赛暂停"
	if finished: title="冠军！" if race.place==1 else "完赛  ·  第 %d 名"%race.place
	words(720,335,title,51,MILK,heavy,true)
	if finished:
		words(720,386,"总用时    "+timer(race.elapsed)+"      撞碎    %d 件"%race.freight.smashed,22,LIGHT,plain,true)
		words(720,427,"最快圈    "+timer(race.best),24,LIME,digital,true)
	else:
		words(720,378,DRIFT_HELP,21,ICE,plain,true)
		words(720,413,"C  镜头   V  车头   B  侧拍   M  声音   F  防甩尾 "+("开" if car.assists else "关"),19,LIGHT,plain,true)
		words(720,446,"Backspace  重新比赛       Q  选关",19,LIGHT,plain,true)
	banner(560,471,320,60,LIME)
	words(720,510,"Enter   再跑一次" if finished else "Esc   继续比赛",25,DARK,heavy,true)
	if finished: words(720,565,"Q  返回选关",16,LIGHT,plain,true)
	if not finished: controls()

func readings() -> void:
	draw_rect(Rect2(1056,126,348,149),DARK)
	draw_rect(Rect2(1056,126,348,3),CAR_TINT[int(race.truck)])
	words(1075,157,"对手车型",16,MILK,heavy)
	words(1194,157,"km/h",15,LIGHT,plain,true)
	words(1276,157,"沙水减速 m/s²",13,LIGHT,plain,true)
	words(1362,157,"水深 cm",15,LIGHT,plain,true)
	for i in 3:
		var y:=190.+33.*i
		var state:Vector3=race.rivals.telemetry(i)
		draw_circle(Vector2(1073,y-6.),5.,race.rivals.colors[i],true,-1.,true)
		words(1087,y,CARS[int(race.rivals.trucks[i])],16,MILK)
		words(1194,y,"%d"%roundi(state.x*3.6),18,MILK,digital,true)
		words(1276,y,"%.1f"%state.y,18,GOLD if state.y>.1 else LIGHT,digital,true)
		words(1362,y,"%d"%roundi(state.z*100.),18,ICE if state.z>.005 else LIGHT,digital,true)
	var n=race.world
	var h:=344. if not n.bed.is_empty() else 174.
	draw_rect(Rect2(37,165,298,h),DARK)
	draw_rect(Rect2(37,165,298,3),ICE)
	words(54,196,"SOMEVOXEL   /   GPU",18,ICE,heavy)
	words(276,196,"侧滑 %d°"%roundi(absf(rad_to_deg(car.slip_angle))),15,LIGHT,plain,true)
	words(54,226,"%s     720 Hz     %.1f kg"%[CARS[int(race.truck)],car.rig[3]],17,MILK)
	words(54,254,"压溃     %d mm     脱落   %d / 8"%[roundi(car.crush*1000.),car.detached],17,LIGHT)
	words(54,281,"四轮载荷     左前  右前  左后  右后",15,LIME)
	var loads:=""
	for i in 4: loads+="   %.1f"%(car.rig[car.Rig.PATCH+4*i]/1000.)
	words(54,310,"kN    "+loads,17,MILK,digital)
	if n.bed.is_empty(): return
	draw_line(Vector2(52,325),Vector2(316,325),FAINT)
	words(54,351,"颗粒     120 Hz     %.1f mm"%(n.pitch*1000.),17,ICE)
	words(54,378,"总数     %d"%n.bed.positions.size(),17,MILK)
	words(54,489,"活动区     %d 颗"%n.awake,17,ICE)
	words(54,405,"沙粒接触     %d 次"%n.totals[0],17,LIGHT)
	words(54,432,"水粒接触     %d 次"%n.totals[1],17,LIGHT)
	words(54,462,"累计冲量     %.1f N·s"%(n.totals[2]/256.),17,LIME)

func _draw() -> void:
	if not race: return
	if race.mode in [race.INTRO,race.LOADING]:
		start()
		return
	race_bar()
	mini_map()
	instruments()
	if race.mode==race.RACING: drift_meter()
	if race.telemetry: readings()
	if race.mode==race.COUNT or (race.mode==race.RACING and race.elapsed<.66):
		var msg:="GO!" if race.mode==race.RACING else str(maxi(1,ceili(race.countdown)))
		banner(611,147,218,115,LIME if msg=="GO!" else DARK,.19)
		words(720,235,msg,76,DARK if msg=="GO!" else MILK,heavy,true)
	if race.mode==race.PAUSE or race.mode==race.FINISHED: panel(race.mode==race.FINISHED)
