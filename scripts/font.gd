extends Resource
class_name TerminalFont

@export var name:String
@export var atlas:Texture2D
@export var lookup_table:Texture2D
@export var lut_size:int
@export var invalid_character_code:int
@export var weight_offset:float = 0

func _to_string() -> String:
    return name