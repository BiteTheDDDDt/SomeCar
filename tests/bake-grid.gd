extends SceneTree
## Run in the clean staging project only. Save the initial material
## layout. All particle motion and vehicle contacts still run live.
const Track=preload("res://game/track.gd")
const Grid=preload("res://game/race_grid.gd")

func _initialize() -> void:
	var track:=Track.new(true)
	var grid:=Grid.new().build(track)
	var file:=FileAccess.open_compressed(Grid.SEED,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if not file:
		push_error("Cannot write initial material grid")
		quit(1)
		return
	file.store_var([Grid.signature(track.field),grid])
	file.close()
	print("Packed initial grid with ",grid.positions.size()," particles")
	quit()
