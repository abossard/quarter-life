class_name RoomTheme
extends Node3D
## Dresses one Room. A theme is res://rooms/themes/<id>.gd and extends this. It is added as a child of the room.
##
## The room gives it these zones, in room space (x right, z to the back is negative):
##   focal zone     the last 5 m at the back, full width: the focal piece goes here
##   station zone   the middle; the room puts the workstations here. Only rugs, ceiling pieces and lights above 2.4 m
##   wall strips    1.0 m along both side walls, from z = -1.5 to the focal zone: shelves, machines, cabinets
##   entry zone     z from 0 to -3, |x| < 1.6 stays free to walk
##   front wall     both sides of the door: the task board, the guild's banner and the house rules hang there

var room: Room
var _dyed: Array[Callable] = []

## {wall, floor, ceiling, trim: Material, ceiling_kind: "barrel"|"rib"|"beams"|"glass"|"dome"|"flat", height: float (3.6 to 5.6), windows: 0..3 tall windows for each side}
## Optional: layout: "nave" (desks along the walls, up to 10) | "rows"; sill: height of the windows, window_tint: Color,
## window_energy, shaft: strength of the moonbeams; rib: Material of the vault's ribs; sign: "neon" | "banner" | "none"
## (the theme shows the name itself, see set_name_sign); caption: small line on the neon; rule: house rule no. 3 on the notice by the door.
func shell() -> Dictionary:
	return {"wall": Mats.get_mat("castle_brick_01", 2.4), "floor": Mats.get_mat("monastery_stone_floor", 2.5), "ceiling": Mats.get_mat("medieval_blocks_05", 2.5), "trim": Mats.get_mat("dark_wooden_planks", 1.2), "ceiling_kind": "barrel", "height": 5.0, "windows": 0}

## Keys of Moods.KEEP that differ here.
func mood() -> Dictionary: return {}
## Builds everything. focal and strips are the zones above, floor to ceiling.
func dress(_focal: AABB, _strips: Array[AABB]) -> void: pass
## 0 asleep … 1 frantic.
func set_activity(_level: float) -> void: pass
## Extra places for people to stand, as Room.idle_spots().
func idle_spots() -> Array: return []
## For themes with sign: "none": what the room is called, and the small line under it.
func set_name_sign(_text: String, _small: String) -> void: pass

## Paints in the room's colour now, and again whenever that colour changes, also many times a second on its way.
func dye(paint: Callable) -> void:
	_dyed.append(paint)
	paint.call(room.accent)

func set_accent(color: Color) -> void:
	for paint in _dyed:
		paint.call(color)

## As Mats.glow, in the room's colour.
func accent_glow(energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.emission_energy_multiplier = Mats.energy(energy)
	dye(func(c: Color) -> void:
		m.albedo_color = c * 0.2
		m.emission = c)
	return m
