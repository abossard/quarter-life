class_name Pacer
extends RefCounted
## How many new things the next picture may take. New things are slow only the first time, so what counts is how much longer a picture
## took than those just before it. How long a picture takes anyway says nothing: on a weak machine every one of them is slow.

const TOO_LONG := 100.0      ## milliseconds more than usual
const SHORT := 40.0

var many := 4
var most := 400
var _usual := INF            ## milliseconds of a picture with nothing new. It may rise slowly, since every new thing stays

func _init(first := 4, largest := 400) -> void:
	many = first
	most = largest

## took: milliseconds of the last picture.
func next(took: float) -> int:
	_usual = minf(took, _usual * 1.04 + 2.0)
	var more := took - _usual
	many = maxi(1, many >> 1) if more > TOO_LONG else mini(many * 2, most) if more < SHORT else many
	return many
