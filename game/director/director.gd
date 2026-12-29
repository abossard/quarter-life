class_name Director
extends Node
## Turns Bus events into what people in the castle do. Owner: director module.

var level: Level
var player: Player
var characters := {}   ## window id -> Character
