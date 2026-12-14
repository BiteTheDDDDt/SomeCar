extends SceneTree
## Run in the clean staging project only. Save the initial material
## layout. All particle motion and vehicle contacts still run live.
const Track=preload("res://game/track.gd")
const Grid=preload("res://game/race_grid.gd")
const Tide=preload("res://game/tide_grid.gd")
const Falls=preload("res://game/falls_grid.gd")

func _initialize() -> void:
	var ok:=_save(Track.new(true),Grid) and _save(Track.new(true,true),Falls) and _save(Track.new(true,false,true),Tide)
	quit(int(not ok))

func _save(track:Track,kind) -> bool:
	var grid:Dictionary=kind.new().build(track)
	if track.tide and not _check_tide(track,grid): return false
	var file:=FileAccess.open_compressed(kind.SEED,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if not file:
		push_error("Cannot write "+kind.SEED)
		return false
	file.store_var([kind.signature(track.field),grid])
	file.close()
	print("Packed ",kind.SEED," with ",grid.positions.size()," particles")
	return true

# The bake emits complete columns in storage order. Find a real stack of
# contiguous particles above its floor and return [bottom, top) in cells.
func _stack(seed:Dictionary,p:Vector3,kind:int) -> Vector2i:
	var ids:PackedInt32Array=seed.positions
	var sand:=Tide.TILES.size()
	for r in range(0 if kind==1 else sand,sand if kind==1 else seed.regions.size()):
		var local:Vector3=(p-seed.regions[r])/Tide.PITCH
		var x:=floori(local.x)
		var z:=floori(local.z)
		if x<0 or x>=Tide.EDGE or z<Tide.PAD or z>=Tide.PAD+Tide.EDGE: continue
		var col:=r*Tide.SLAB+z*Tide.EDGE+x
		var lo:int=seed.region_ends[r-1] if r else 0
		var end:int=seed.region_ends[r]
		var hi:=end
		while lo<hi:
			var mid:=(lo+hi)>>1
			if ids[mid]%Tide.PLANE<col: lo=mid+1
			else: hi=mid
		var bottom:int=seed.floor_columns[col]
		var top:=bottom
		while lo<end and ids[lo]%Tide.PLANE==col:
			if seed.kinds[lo]!=kind or ids[lo]!=col+top*Tide.PLANE: return Vector2i.ZERO
			top+=1
			lo+=1
		if top>bottom: return Vector2i(bottom,top)
	return Vector2i.ZERO

func _check_tide(track:Track,seed:Dictionary) -> bool:
	var field:=track.field
	if field.jumps.size()!=4 or field.fords.size()!=3:
		push_error("Dune Tide requires four dunes and three fords")
		return false
	for s in ceili(track.length_m):
		for d:float in [-5.5,-.82,0.,.82,5.5]:
			var p:=track.point(s,d)
			var sand:=_stack(seed,p,1)
			if sand.y-sand.x<2 or absf(Tide.BASE+sand.y*Tide.PITCH-p.y)>Tide.PITCH:
				push_error("Missing sand bed at %d m, offset %.2f m"%[s,d])
				return false
	for c:Vector4 in field.jumps:
		var p:=track.point(c.x)
		var sand:=_stack(seed,p,1)
		var cell:=Vector2i(((Vector2(p.x,p.z)-field.origin)/field.pitch).round())
		var base:=field.substrate[cell.y*field.size.x+cell.x]
		if absf(base+Tide.Field.SKIN)>.01 or absf(Tide.BASE+sand.x*Tide.PITCH-base)>Tide.PITCH*.51 or (sand.y-sand.x)*Tide.PITCH<c.z*.9:
			push_error("Dune at %.1f m must be loose sand on the flat substrate"%c.x)
			return false
	for s:float in field.fords:
		for d:float in [-5.5,0.,5.5]:
			var p:=track.point(s,d)
			var water:=_stack(seed,p,2)
			var depth:=(water.y-water.x)*Tide.PITCH
			if water.x!=_stack(seed,p,1).y or depth<.20 or absf(depth-field.sample(p.x,p.z).z)>Tide.PITCH:
				push_error("Incorrect ford depth %.2f m at %.1f m, offset %.1f m"%[depth,s,d])
				return false
	print("Verified Dune Tide sand coverage, four loose crests and three flooded crossings")
	return true
