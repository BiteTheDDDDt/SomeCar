extends RefCounted
## Long-travel rally pickup, assembled in the same sections as the coupe.
## Wheels, the bed-mounted spare and the chassis all use metre coordinates.
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const INK:=Color("#090e18")
const SLATE:=Color("#2c3742")
const ALLOY:=Color("#becdd6")
const IVORY:=Color("#fff2d2")
const HONEY:=Color("#ffaa14")
const RUBBER:=Color("#1b2028")
const RED:=Color("#fc2513")
const RADIUS:=.525
const AXLE:=1.32
const TRACK:=.94
var m
var paint:Color

func build(body) -> void:
	m=body
	paint=m._paint
	# Narrow ladder frame and undertray inside the four wheel wells.
	m._box(Y*.458,Vector3(4.02,.126,1.17),INK)
	m._box(Y*.655,Vector3(1.36,.319,1.67),SLATE)
	m._box(X*1.324+Y*.83,Vector3(1.412,.52,1.28),INK)
	m._box(-X*1.36+Y*.81,Vector3(1.37,.4,1.26),SLATE)
	for s:float in [-1.,1.]:
		m._box(Vector3(0.,.419,.494*s),Vector3(4.15,.043,.094),SLATE,m.METAL)
		m._box(Vector3(0.,.477,.935*s),Vector3(1.352,.118,.235),INK)
		m._box(Vector3(0.,.485,1.054*s),Vector3(1.32,.035,.033),ALLOY,m.METAL)
		for ax:float in [-AXLE,AXLE]: _arch(ax,s)
		_door(s)
	_cab()
	_nose()
	_tail()
	m._rolling=true
	for s:float in [-1.,1.]:
		for ax:float in [-AXLE,AXLE]:
			_tyre(Vector3(ax,RADIUS,TRACK*s),X,Y,Z*s)
	m._rolling=false

# Build each fender as a separate arched shell with a turned black lip.
func _arch(ax:float,s:float) -> void:
	var side:=s*Z
	var prev:=PackedVector3Array()
	for i in 17:
		var angle:=PI*clampf((i-1.)/14.,0.,1.)
		var radial:=Vector3(-cos(angle),sin(angle),0.)
		var axle:=Vector3(ax,.526 if i==0 or i==16 else RADIUS,s*1.065)
		var edge:=axle+radial*.602
		var lip:=axle+radial*.663
		var high:=1.146+.092*sin(angle)
		var v:=PackedVector3Array([edge-side*.432,edge+side*.051,lip+side*.054,
			lip+side*.005,Vector3(lip.x,high-.036,1.019*s),
			Vector3(lip.x,high,.949*s),Vector3(lip.x,1.16,.649*s)])
		if i>0:
			var u:=prev
			for j in 6:
				var out:=side
				if j==0: out=-radial
				elif j==2: out=radial
				elif j==4: out=side+Y
				elif j==5: out=Y
				var tint:Color=[INK,SLATE,INK,paint,paint,paint][j]
				m._q(u[j],v[j],v[j+1],u[j+1],out,tint,m.PAINT if j>=3 else m.MATTE)
		if i%3==2:
			m._rect((v[1]+v[2])*.5+side*.004,X*.012,Y*.012,side,ALLOY,m.METAL)
		prev=v
	# Liner, springs, trailing arms, and a hanging rear splash guard.
	m._rect(Vector3(ax,.806,.629*s),X*.654,Y*.335,side,INK)
	m._bar(Vector3(ax-.55,.43,.58*s),Vector3(ax,.52,.88*s),.044,SLATE,m.METAL)
	m._bar(Vector3(ax+.21,1.09,.76*s),Vector3(ax,.52,.84*s),.047,HONEY,m.ENAMEL)
	if ax<0.:
		m._box(Vector3(-1.942,.426,.905*s),Vector3(.036,.469,.381),RUBBER)
		m._rect(Vector3(-1.963,.258,.905*s),Z*.139,Y*.023,-X,IVORY,m.ENAMEL)

func _door(s:float) -> void:
	var side:=s*Z
	m._piece=3 if s<0. else 4
	m._box(Vector3(0.,.855,.93*s),Vector3(1.298,.639,.137),paint,m.PAINT)
	m._rect(Vector3(.0,.91,.859*s),X*.54,Y*.235,-side,SLATE)
	m._box(Vector3(.15,.87,.843*s),Vector3(.48,.053,.065),INK)
	m._box(Vector3(-.467,1.081,1.007*s),Vector3(.18,.047,.027),INK)
	m._box(Vector3(-.467,1.09,1.021*s),Vector3(.144,.021,.012),ALLOY,m.METAL)
	# Slashed side livery, framed race number, top sill.
	for end:float in [-1.,1.]:
		for i in 2:
			var p:=Vector3(.461*end+.094*i-.132,.543,1.002*s)
			var d:=Vector3(.193,.486,0.)
			m._q(p,p+X*.067,p+d+X*.067,p+d,side,IVORY if i else INK,m.ENAMEL)
	m._rect(Vector3(0.,.851,1.006*s),X*.333,Y*.224,side,INK)
	m._rect(Vector3(0.,.851,1.01*s),X*.313,Y*.209,side,IVORY,m.ENAMEL)
	m._label(m._number,Vector3(0.,.851,1.017*s),X*.473*s,Y*.289,INK)
	var a:=Vector3(-.547,1.166,.957*s)
	var b:=Vector3(.649,1.166,.957*s)
	var c:=Vector3(.275,1.699,.816*s)
	var d:=Vector3(-.547,1.699,.816*s)
	m._q(a,b,c,d,side,m.GLASS,m.WINDOW)
	m._q(d,c,b,a,-side,SLATE)
	m._bar(a,b,.027,INK)
	m._bar(a,d,.036,paint,m.PAINT)
	m._bar(a+X*.187,d+X*.187,.019,INK)
	m._bar(b-side*.067-Y*.04,b+side*.148+Y*.064,.023,INK)
	m._box(b+side*.123+Y*.083-X*.091,Vector3(.132,.118,.197),INK)
	m._rect(b+side*.123+Y*.083-X*.16,Z*.078,Y*.046,-X,ALLOY,m.WINDOW)
	m._piece=-1

func _cab() -> void:
	m._box(X*.686+Y*1.032,Vector3(.2,.271,1.719),INK)
	m._box(-X*.617+Y*.967,Vector3(.146,.428,1.788),paint,m.PAINT)
	m._box(-X*.117+Y*1.713,Vector3(.972,.089,1.718),paint,m.PAINT)
	m._rect(-X*.121+Y*1.762,X*.384,Z*.54,Y,IVORY,m.ENAMEL)
	m._label(m._number,Vector3(-.123,1.766,0.),Z*.83,X*.531,INK)
	for s:float in [-1.,1.]:
		var side:=s*Z
		var a:=Vector3(.753,1.166,.912*s)
		var b:=Vector3(.32,1.71,.822*s)
		var c:=Vector3(-.57,1.71,.822*s)
		var d:=Vector3(-.635,1.166,.92*s)
		m._q(a,a-Z*a.z,b-Z*b.z,b,X+Y,m.GLASS,m.WINDOW)
		m._q(c,c-Z*c.z,d-Z*d.z,d,-X,m.GLASS,m.WINDOW)
		m._bar(a,b,.06,paint,m.PAINT)
		m._bar(c,d,.061,paint,m.PAINT)
		m._bar(b,c,.04,INK)
		m._bar(d,a,.036,INK)
		m._bar(c,d+X*.112,.025,SLATE)
		# Rigid cage and seat remain visible after door release.
		m._box(Vector3(-.267,1.09,.413*s),Vector3(.24,.571,.421),INK)
		m._box(Vector3(-.319,1.41,.413*s),Vector3(.14,.209,.26),RUBBER)
		m._bar(Vector3(-.449,1.685,.689*s),Vector3(-.45,.721,-.687*s),.033,ALLOY,m.METAL)
		m._bar(Vector3(.249,1.687,.671*s),Vector3(.77,.737,.682*s),.036,SLATE)
		m._box(Vector3(.21,1.78,.529*s),Vector3(.105,.11,.053),INK)
		m._box(Vector3(-.59,1.681,.633*s),Vector3(.073,.096,.357),INK)
		m._rect(Vector3(-.629,1.68,.636*s),Z*.157,Y*.028,-X,HONEY,m.MARKER)
	m._bar(Vector3(.256,1.637,-.78),Vector3(.256,1.637,.78),.034,INK)
	m._box(X*.213+Y*1.838,Vector3(.122,.116,1.387),INK)
	for j in range(-5,6):
		m._rect(Vector3(.279,1.838,.123*j),Z*.051,Y*.034,X,IVORY if abs(j)<4 else HONEY,m.LENS)
	m._rect(Vector3(-.619,1.703,0.),Z*.31,Y*.023,-X,RED,m.STOP)

func _nose() -> void:
	for s:float in [-1.,1.]:
		var side:=s*Z
		m._piece=0 if s<0. else 1
		for i in 3:
			var z:float=(i+.5)*.333*s
			m._box(Vector3(2.061,.833,z),Vector3(.162,.592,.333),paint,m.PAINT)
			m._box(Vector3(2.122,.609,z),Vector3(.218,.167,.333),INK)
			m._box(Vector3(2.227,.651,z),Vector3(.034,.028,.333),ALLOY,m.METAL)
		m._box(Vector3(2.146,.913,.272*s),Vector3(.056,.389,.541),INK)
		for j in 4:
			m._rect(Vector3(2.18,.775+.084*j,.269*s),Z*.261,Y*.012,X,SLATE,m.METAL)
		m._box(Vector3(2.168,.942,.763*s),Vector3(.075,.264,.438),INK)
		for k in 2:
			m._rect(Vector3(2.21,.954,(.651+.166*k)*s),Z*.065,Y*.064,X,IVORY,m.LENS)
		m._rect(Vector3(2.211,.91,.946*s),Z*.021,Y*.082,X,HONEY,m.MARKER)
		m._rect(Vector3(2.211,.843,.746*s),Z*.169,Y*.013,X,IVORY,m.LENS)
		m._bar(Vector3(2.059,.431,.587*s),Vector3(2.211,.548,.587*s),.044,RED,m.ENAMEL)
		m._piece=-1
		m._q(Vector3(2.206,.491,0.),Vector3(2.206,.491,.476*s),Vector3(1.987,.396,.476*s),
			Vector3(1.987,.396,0.),X-Y,ALLOY,m.METAL)
		m._bar(Vector3(2.2,.531,.52*s),Vector3(2.189,.849,.447*s),.032,SLATE,m.METAL)
		m._bar(Vector3(2.189,.849,.447*s),Vector3(2.189,.849,0.),.032,SLATE,m.METAL)
		# The bonnet uses narrow strips along each deformable grid column.
		m._piece=2
		for j in 6:
			var p:=Vector3(.78+j*.222,1.191-j*.008,0.)
			var q:=p+Vector3(.222,-.008,0.)
			for k in 3:
				var u:=side*k*.218
				var v:=u+side*.218
				m._q(p+u,q+u,q+v,p+v,Y,paint,m.PAINT)
				m._q(p+u-Y*.038,q+u-Y*.038,q+v-Y*.038,p+v-Y*.038,-Y,SLATE)
			m._q(p+side*.277+Y*.004,p+side*.37+Y*.004,q+side*.37+Y*.004,q+side*.277+Y*.004,Y,IVORY,m.ENAMEL)
			m._q(p+side*.654,q+side*.654,q+side*.654-Y*.05,p+side*.654-Y*.05,side,INK)
		for k in 4:
			m._box(Vector3(1.128+k*.105,1.181-k*.004,.441*s),Vector3(.055,.03,.144),INK)
		m._piece=-1

func _tail() -> void:
	# Tailgate, bed floor and back of the cab.
	m._box(Vector3(-2.085,.866,0.),Vector3(.139,.574,.997),paint,m.PAINT)
	m._box(Vector3(-1.358,1.016,0.),Vector3(1.319,.063,1.305),INK)
	m._box(Vector3(-2.161,.858,0.),Vector3(.04,.365,1.009),SLATE)
	m._rect(Vector3(-2.185,.847,0.),Z*.451,Y*.128,-X,IVORY,m.ENAMEL)
	m._label("SC-"+m._number,Vector3(-2.189,.848,0.),Z*.799,Y*.158,INK)
	m._rect(Vector3(-2.18,1.079,0.),Z*.448,Y*.016,-X,RED,m.STOP)
	m._box(Vector3(-2.142,.564,0.),Vector3(.192,.181,1.954),INK)
	m._box(Vector3(-2.236,.574,0.),Vector3(.023,.029,1.901),ALLOY,m.METAL)
	m._box(Vector3(-2.06,.424,0.),Vector3(.31,.058,.762),SLATE,m.METAL)
	for i in range(-2,3):
		m._box(Vector3(-2.223,.441,.153*i),Vector3(.024,.055,.053),ALLOY,m.METAL)
	for s:float in [-1.,1.]:
		m._piece=5 if s<0. else 6
		m._box(Vector3(-2.077,.895,.747*s),Vector3(.158,.522,.495),paint,m.PAINT)
		m._box(Vector3(-2.17,.911,.742*s),Vector3(.049,.405,.473),INK)
		for j in 3:
			var p:=Vector3(-2.201,.787+.109*j,.737*s)
			m._rect(p,Z*.169,Y*.039,-X,RED,m.STOP)
			m._rect(p-X*.004+Z*.021*s,Z*.126,Y*.011,-X,INK)
		m._rect(Vector3(-2.202,.897,.942*s),Z*.019,Y*.15,-X,HONEY,m.MARKER)
		m._rect(Vector3(-2.077,.938,1.001*s),X*.056,Y*.069,Z*s,RED,m.STOP)
		m._piece=-1
		m._exhaust(.666*s,.457)
		m._bar(Vector3(-2.196,.523,.871*s),Vector3(-2.224,.385,.871*s),.033,RED,m.ENAMEL)
		# Paired diagonal braces double as livery on either side of the spare.
		m._bar(Vector3(-.701,1.686,.76*s),Vector3(-1.946,1.202,.826*s),.047,INK)
		m._bar(Vector3(-.696,1.626,.761*s),Vector3(-1.337,1.206,.809*s),.03,IVORY,m.ENAMEL)
		m._bar(Vector3(-.701,1.686,.76*s),Vector3(-.711,1.138,.789*s),.046,INK)
		m._rect(Vector3(-1.152,1.538,.827*s),X*.165,Y*.105,Z*s,IVORY,m.ENAMEL)
		m._label(m._number,Vector3(-1.152,1.537,.831*s),X*.255*s,Y*.142,INK)
		m._bar(Vector3(-.981,1.434,.817*s),Vector3(-1.32,1.434,.828*s),.016,INK)
	m._bar(Vector3(-.701,1.686,-.76),Vector3(-.701,1.686,.76),.052,INK)
	m._bar(Vector3(-.701,1.684,-.64),Vector3(-.701,1.684,.64),.057,paint,m.PAINT)
	m._rect(Vector3(-.763,1.686,0.),Z*.218,Y*.016,-X,RED,m.STOP)
	m._piece=7
	var centre:=Vector3(-1.355,1.248,0.)
	var along:=Vector3(.969,.247,0.).normalized()
	var out:=Z.cross(along)
	_tyre(centre,along,Z,out)
	# The cargo straps and central cinch stay on the wheel if it tears free.
	for s:float in [-1.,1.]:
		var d:=(along+Z*s).normalized()
		m._bar(centre+out*.193-d*.496,centre+out*.193+d*.496,.029,HONEY,m.ENAMEL)
		for end:float in [-1.,1.]:
			m._bar(centre+out*.193+d*.496*end,centre-out*.182+d*.543*end,.029,HONEY,m.ENAMEL)
	m._rect(centre+out*.227,along*.071,Z*.089,out,ALLOY,m.METAL)
	m._piece=-1

# The spare and all four rolling tyres share the stepped beadlock wheel.
func _tyre(c:Vector3,axis:Vector3,up:Vector3,side:Vector3) -> void:
	var ring:=PackedVector2Array([Vector2(.23,-.168),Vector2(.43,-.168),
		Vector2(.492,-.14),Vector2(.492,.137),Vector2(.426,.178),
		Vector2(.325,.182),Vector2(.29,.171),Vector2(.271,.183),
		Vector2(.235,.184),Vector2(.212,.116)])
	for j in 24:
		var a:=TAU*j/24.
		var b:=TAU*(j+1)/24.
		var u:=axis*cos(a)+up*sin(a)
		var v:=axis*cos(b)+up*sin(b)
		var normal:=(u+v).normalized()
		var tangent:=(v-u).normalized()
		for k in ring.size()-1:
			var p:=ring[k]
			var q:=ring[k+1]
			var out:=normal*(q.y-p.y)+side*(p.x-q.x)
			var tint:=RUBBER if k==4 else INK
			if k==7: tint=HONEY
			elif k>=6: tint=SLATE
			m._q(c+u*p.x+side*p.y,c+v*p.x+side*p.y,c+v*q.x+side*q.y,c+u*q.x+side*q.y,
				out,tint,m.METAL if k>=6 else m.TYRE)
		var disc:=c+side*.11
		m._tri(disc,disc+u*.216,disc+v*.216,side,INK)
		m._tri(c-side*.166,c-side*.166+u*.24,c-side*.166+v*.24,-side,SLATE)
		var hub:=c+side*.179
		m._tri(hub,hub+u*.077,hub+v*.077,side,ALLOY,m.METAL)
		m._tri(hub+side*.004,hub+u*.049+side*.004,hub+v*.049+side*.004,side,INK)
		if j%3==0:
			m._q(hub+u*.061,hub+v*.061,c+side*.139+v*.226,c+side*.139+u*.226,side,ALLOY,m.METAL)
		m._rect(c+normal*.252+side*.185,normal*.009,tangent*.009,side,INK)
		if j%12<4:
			m._q(c+u*.348+side*.184,c+v*.348+side*.184,c+v*.374+side*.184,c+u*.374+side*.184,side,
				IVORY if j%12 else HONEY,m.ENAMEL)
		# Offset cleats reach the contact radius and wrap over the shoulder.
		for s:float in [-1.,1.]:
			var edge:=c+normal*.495+side*s*.19+tangent*.027
			var mid:=c+normal*.52+side*s*.006-tangent*.019
			var t:=tangent*.041
			var drop:=normal*.048
			var lower:=edge-normal*.085
			m._q(edge-t,mid-t,mid+t,edge+t,normal,RUBBER,m.TYRE)
			m._q(edge+t,mid+t,mid+t-drop,lower+t,tangent,INK,m.TYRE)
			m._q(edge-t,mid-t,mid-t-drop,lower-t,-tangent,INK,m.TYRE)
			m._q(edge-t,edge+t,lower+t,lower-t,side*s,SLATE,m.TYRE)
