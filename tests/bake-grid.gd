extends SceneTree
## Run in the clean staging project only. Save the initial material
## layout. All particle motion and vehicle contacts still run live.
const Track=preload("res://game/track.gd")
const Grid=preload("res://game/race_grid.gd")
const Falls=preload("res://game/falls_grid.gd")

func _initialize() -> void:
	var ok:=_save(Track.new(true),Grid) and _save(Track.new(true,true),Falls)
	quit(int(not ok))

func _save(track:Track,kind) -> bool:
	var grid:Dictionary=kind.new().build(track)
	var file:=FileAccess.open_compressed(kind.SEED,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if not file:
		push_error("Cannot write "+kind.SEED)
		return false
	file.store_var([kind.signature(track.field),grid])
	file.close()
	print("Packed ",kind.SEED," with ",grid.positions.size()," particles")
	return true
