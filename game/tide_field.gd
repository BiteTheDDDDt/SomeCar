extends "res://game/desert_field.gd"
## Static survey for the starting grid, line finding and scenery.
## All positive dune relief is loose fill, never present in the substrate.
const CROWNS:=[
	Vector4(47.,22.,2.84,13.),Vector4(148.,19.,1.62,13.),
	Vector4(231.,23.,3.45,13.),Vector4(329.,18.,1.78,13.)]
const SEA:=-.06875
const SKIN:=.20625
const WIDTH:=9.65
var fill:=PackedFloat32Array()

func build(track) -> void:
	tide=true
	pitch=.5
	origin=Vector2(-86.,-52.)
	size=Vector2i(477,381)
	length_m=track.length_m
	jumps=CROWNS
	fords=PackedFloat32Array([95.,190.,285.])
	_survey(track)
	var count:=size.x*size.y
	cells.resize(count*4)
	substrate.resize(count)
	fill.resize(count)
	for i in count:
		var d:=road[i].x
		var edge:=absf(d)
		var s:=road[i].y
		var slot:=4*i
		if edge>=BANK:
			substrate[i]=-2.
			cells[slot]=-2.
			cells[slot+3]=.7
			continue
		# Only the tidal channels are cut into the lower surface. At
		# the crest the sand starts on the same base as at the foot.
		var ford:=minf(absf(s-95.),minf(absf(s-190.),absf(s-285.)))
		var beach:=1.-smoothstep(8.,22.,ford)
		var depth:=.40*beach
		var shoulder:=smoothstep(5.9,8.9,edge)
		var base:=-SKIN-depth+smoothstep(8.,11.,edge)*.51
		var dune:=0.
		for k in CROWNS.size():
			var c:Vector4=CROWNS[k]
			var skew:=.32 if k%2 else -.24
			var u:=s-c.x+d*skew
			var t:=absf(u)/(c.y if u<0. else c.w)
			if t<1.:
				# Long windward face and a short lee face. The peak
				# moves across the lane and softens towards one shoulder.
				var contour:=1.-smoothstep(5.5,10.,edge)*.51
				var arch:=.5+.5*cos(PI*t)
				dune=c.z*arch*contour*(1.+.083*sin(.56*d+float(k)))
		var dry:=1.-smoothstep(0.,.47,beach)
		var pattern:=.5+.5*sin(s*.61+d*.89+.4*sin(d*1.34))
		var bank:=shoulder*(.08+.34*(.5+.5*sin(s*.23+d*.31)))
		var loose:=SKIN+dry*(dune+bank+.025*pattern*smoothstep(12.,24.,minf(s,length_m-s)))
		loose*=1.-smoothstep(8.95,WIDTH,edge)
		var shore:=smoothstep(10.,16.,edge)
		base=lerpf(base,-2.,shore)
		var h:=base+loose
		var water:=maxf(0.,SEA-h) if ford<22. and edge<9. else 0.
		substrate[i]=base
		fill[i]=loose
		cells[slot]=h
		cells[slot+1]=clampf(.44+.15*pattern+.19*shoulder+.13*dune-.18*beach,.18,1.)
		cells[slot+2]=water
		cells[slot+3]=1.15-.18*shoulder-.095*beach
