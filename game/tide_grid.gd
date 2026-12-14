extends RefCounted
## Ten adjoining volumes carry the entire racing line. Three overlapping
## basins have independent water inventories above the submerged sand.
const SEED:="res://tide.grid"
const Field=preload("tide_field.gd")
const EDGE:=640
const PAD:=4
const DEPTH:=EDGE+2*PAD
const SIDE:=44.
const PITCH:=SIDE/EDGE
const BASE:=-32.*PITCH
const CORNER:=Vector2(-55.,-23.)
const TILES:=[Vector2i(0,0),Vector2i(1,0),Vector2i(2,0),Vector2i(3,0),
	Vector2i(3,1),Vector2i(3,2),Vector2i(2,2),Vector2i(1,2),Vector2i(0,2),Vector2i(0,1)]
const SHAPE:=Vector3i(EDGE,144,DEPTH*13)
const SLAB:=EDGE*DEPTH
const PLANE:=SHAPE.x*SHAPE.z
var positions:=PackedInt32Array()
var heights:=PackedInt32Array()
var origins:=PackedVector3Array()
var ends:=PackedInt32Array()
var occupied:=PackedVector4Array()

static func signature(field) -> int:
	return hash([SHAPE,PITCH,CORNER,TILES,field.cells,field.fords,field.substrate,field.fill])

func _bed(field:Field,corner:Vector2,water:bool) -> void:
	var id:=ends.size()
	var offset:=SLAB*id+PAD*EDGE
	origins.append(Vector3(corner.x,BASE,corner.y-PAD*PITCH))
	var coord:=(corner-field.origin+Vector2.ONE*(PITCH*.5))/field.pitch
	var ds:=PITCH/field.pitch
	var width:=field.size.x
	var floor_map:=field.substrate
	var depth_map:=field.fill
	var level:=roundi((Field.SEA-BASE)/PITCH)
	var left:=EDGE
	var top:=EDGE
	var right:=0
	var bottom:=0
	for z in EDGE:
		var fz:=coord.y+ds*z
		var iz:=floori(fz)
		var row:=iz*width
		var a:=fz-iz
		for x in EDGE:
			var fx:=coord.x+ds*x
			var ix:=floori(fx)
			var k:=row+ix
			var b:=fx-ix
			var loose:=lerpf(lerpf(depth_map[k],depth_map[k+1],b),lerpf(depth_map[k+width],depth_map[k+width+1],b),a)
			if loose<.5*PITCH: continue
			var base:=lerpf(lerpf(floor_map[k],floor_map[k+1],b),lerpf(floor_map[k+width],floor_map[k+width+1],b),a)
			var low:=roundi((base-BASE)/PITCH)
			var high:=roundi((base+loose-BASE)/PITCH)
			if water:
				low=high
				high=level
			if high<=low: continue
			var index:=offset+x+z*EDGE
			heights[index]=low
			for h in range(low,high): positions.append(index+h*PLANE)
			left=mini(left,x)
			right=maxi(right,x+1)
			top=mini(top,z)
			bottom=maxi(bottom,z+1)
	ends.append(positions.size())
	occupied.append(Vector4(corner.x+left*PITCH,corner.y+top*PITCH,corner.x+right*PITCH,corner.y+bottom*PITCH))

func build(track) -> Dictionary:
	var field:Field=track.field
	if FileAccess.file_exists(SEED):
		var file:=FileAccess.open_compressed(SEED,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		if file:
			var data:Variant=file.get_var()
			if data is Array and data.size()==2 and data[0]==signature(field) and data[1] is Dictionary:
				print("Loaded packed tide grid with ",data[1].positions.size()," particles")
				return data[1]
	heights.resize(PLANE)
	heights.fill(SHAPE.y)
	for tile:Vector2i in TILES:
		_bed(field,CORNER+Vector2(tile)*SIDE,false)
	var sand:=positions.size()
	for s:float in field.fords:
		var p:Vector3=track.flat_point(s)
		var corner:=Vector2(p.x,p.z)-Vector2.ONE*(SIDE*.5)
		_bed(field,CORNER+((corner-CORNER)/PITCH).round()*PITCH,true)
	var kinds:=PackedInt32Array()
	kinds.resize(sand)
	kinds.fill(1)
	var liquid:=PackedInt32Array()
	liquid.resize(positions.size()-sand)
	liquid.fill(2)
	kinds.append_array(liquid)
	return {"positions":positions,"kinds":kinds,"floor_columns":heights,
		"grid_origin":Vector3.ZERO,"regions":origins,"region_ends":ends,
		# Coarse parcels include void space between the grains and spray.
		"coupling":Vector4(1550.*.25,1000.*.19,2450.,5.),
		"pitch":PITCH,"shape":SHAPE,"sand_surface_mask":(1<<TILES.size())-1,"occupied":occupied}
