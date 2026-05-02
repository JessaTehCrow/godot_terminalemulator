extends Resource
class_name TerminalSettings

@export_group("Visuals")
@export var font:TerminalFont


## Default background color
@export var background_color:Color = Color()

## Default text color
@export var foreground_color:Color = Color("#bfbfbf")

## How opague the background is (higher = more)
@export var background_opacity:float = 1.0;

## Times per second (bigger = faster)
@export var cursor_blink_speed:float = 1.0

## Enable character blinking in terminal
@export var blink_enabled:bool = true

## For characters with the blinking attribute set.
## Times per second (bigger = faster)
@export var blink_speed:float = 0.5

## Enable rainbow to show up in terminal
@export var rainbow_enabled:bool = true;

## Change speed (Bigger = faster)
@export var rainbow_speed:float = 0.1;



@export_group("Colors")

@export_subgroup("Normal")
@export var black:Color = Color("Black")
@export var red:Color = Color("#ca2800")
@export var green:Color = Color("#3fa815")
@export var yellow:Color = Color("#c9bc00")
@export var blue:Color = Color("#0e47b9")
@export var magenta:Color = Color("#b300b3")
@export var cyan:Color = Color("#00a7bd")
@export var white:Color = Color("#e2e2e2")

@export_subgroup("Bright")
@export var bright_black:Color = Color("#1f1f1fff")
@export var bright_red:Color = Color("Red")
@export var bright_green:Color = Color("Green")
@export var bright_yellow:Color = Color("Yellow")
@export var bright_blue:Color = Color("Blue")
@export var bright_magenta:Color = Color("Magenta")
@export var bright_cyan:Color = Color("Cyan")
@export var bright_white:Color = Color("White")

var colors
var bright_colors

func _init():
    colors = [black, red, green, yellow, blue, magenta, cyan, white]
    bright_colors = [bright_black, bright_red, bright_green, bright_yellow, bright_blue, bright_magenta, bright_cyan, bright_white]

func rgb_to_bgr32(r:int, g:int, b:int):
    var out:int = int(b)
    out = (out<<8) + int(g)
    out = (out<<8) + int(r)
    return out

func color_to_bgr32(col:Color) -> int:
    return rgb_to_bgr32(col.r*255, col.g*255, col.b*255)

func pack_default():
    return Color(0, color_to_bgr32(foreground_color), color_to_bgr32(background_color), 0)