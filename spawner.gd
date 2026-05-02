extends Control
@export var amount:int = 1
@export var max_offset:float = 400
@export var terminal:PackedScene

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
    if amount == 0: return
    var offset_step = max_offset/amount
    for x in range(amount):
        var step = offset_step * x
        var node = terminal.instantiate()
        node.position = Vector2(step, step)
        add_child(node)
