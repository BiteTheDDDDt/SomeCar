extends Control
## Timing graphics are drawn in a fixed 1440 x 810 design space.
const MILK:=Color("#fffbed")
const DARK:=Color("#0a1a2bf2")
const DARK2:=Color("#0d1b2dcc")
const LIGHT:=Color("#d3e4ea")
const FIRE:=Color("#ff542e")
const LIME:=Color("#c8fc52")
const ICE:=Color("#55e8eb")
const FAINT:=Color(1.,1.,1.,.22)
var heavy:=SystemFont.new()
var plain:=SystemFont.new()
var digital:=SystemFont.new()
var map_points:=PackedVector2Array()
var race
var track
var car

func build(game) -> void:
	race=game
	car=game.driver
	track=game.track
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heavy.font_names=PackedStringArray(["Arial Black","Bahnschrift","Microsoft YaHei UI","Noto Sans CJK SC"])
	heavy.font_weight=900
	plain.font_names=PackedStringArray(["Bahnschrift","Microsoft YaHei UI","Noto Sans CJK SC"])
	plain.font_weight=610
	digital.font_names=PackedStringArray(["Bahnschrift","Arial","Microsoft YaHei UI"])
	digital.font_weight=800
	for i in range(201):
		map_points.append(map_point(track.length_m*i/200.))

func map_point(s:float) -> Vector2:
	var p:Vector3=track.point(s)
	return Vector2(153.+p.x*.717,606.+p.z*.717)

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
	words(53,143,"PORTO  SOLE",16,MILK,heavy)
	words(190,143,"日湾环线",14,LIME)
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
	banner(252,749,936,41,DARK2,.25)
	words(720,776,"W  加速      S  刹车 / 倒车      A D  转向      空格  手刹      Shift  氮气      R  复位      C  镜头      Esc  暂停",17,MILK,plain,true)

func start() -> void:
	banner(-120,45,410,52,DARK)
	logo(43,58)
	banner(-100,109,381,41,FIRE)
	words(45,136,"01    /    COASTAL  GP",18,MILK,heavy)
	banner(-130,175,592,191,DARK,.18)
	words(42,222,"P O R T O     S O L E",24,LIME,heavy)
	words(40,297,"日湾环线",65,MILK,heavy)
	words(46,339,"3 圈     /     4 辆赛车     /     %.2f km"%(track.length_m*3./1000.),20,LIGHT)
	banner(38,384,355,65,LIME)
	words(68,426,"ENTER",24,DARK,heavy)
	words(200,427,"开始比赛",26,DARK,heavy)
	words(338,427,"›",34,DARK,heavy)
	banner(37,462,347,39,DARK2)
	words(60,488,"撞碎沿途障碍，为氮气充能",18,MILK)
	if race.best>0.:
		banner(1120,39,278,49,DARK2)
		words(1146,71,"个人最快   "+timer(race.best),21,LIME)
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
		words(720,385,"C  镜头      M  声音      F  驾驶辅助 "+("开" if car.assists else "关"),21,LIGHT,plain,true)
		words(720,425,"Backspace  重新比赛       Q  回到起点",19,LIGHT,plain,true)
	banner(560,471,320,60,LIME)
	words(720,510,"Enter   再跑一次" if finished else "Esc   继续比赛",25,DARK,heavy,true)
	if finished: words(720,565,"Q  返回起点",16,LIGHT,plain,true)
	if not finished: controls()

func _draw() -> void:
	if not race: return
	if race.mode==race.INTRO:
		start()
		return
	race_bar()
	mini_map()
	instruments()
	if race.mode==race.COUNT or (race.mode==race.RACING and race.elapsed<.66):
		var msg:="GO!" if race.mode==race.RACING else str(maxi(1,ceili(race.countdown)))
		banner(611,147,218,115,LIME if msg=="GO!" else DARK,.19)
		words(720,235,msg,76,DARK if msg=="GO!" else MILK,heavy,true)
	if race.mode==race.PAUSE or race.mode==race.FINISHED: panel(race.mode==race.FINISHED)
