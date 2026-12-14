extends RefCounted
## Shared dimensions for chassis, tyre contact, rivals and camera.
const AXLE:=1.32
var truck:bool
var kg:float
var com:Vector3
var half:Vector3
var lateral:float
var radius:float
var width:float
var lift:float
var clearance:float
var hub:float

func _init(is_truck:bool,loose:bool) -> void:
	truck=is_truck
	kg=1680. if truck else 1240.
	com=Vector3(0.,.74 if truck else .49,0.)
	half=Vector3(2.25,.735,1.12) if truck else Vector3(2.22,.575,1.01)
	lateral=.94 if truck else .82
	radius=.525 if truck else (.405 if loose else .355)
	width=.19 if truck else (.14 if loose else .13)
	lift=.115 if loose and not truck else 0.
	clearance=.395 if truck else .185
	hub=radius-lift
