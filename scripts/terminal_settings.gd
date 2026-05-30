extends Resource
class_name TerminalSettings

@export_group("Visuals")
@export var font:TerminalFont


## Default background color
@export var background_color:Color = Color("black")

## Default text color
@export var foreground_color:Color = Color("#bfbfbf")

## How opague the background is (higher = more)
@export_range(0.0, 1.0, 0.05) var background_opacity:float = 1.0;

## Amount of background blur to apply.  
## (Only shows if background opacity is less than 1)
@export_range(0.0, 5.0, 0.1) var background_blur:float = 0.0;

## How big the text is
@export_range(4, 30, 1) var character_size:int = 9;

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
@export var red:Color = Color("#C37372")
@export var green:Color = Color("#72C373")
@export var yellow:Color = Color("#C2C372")
@export var blue:Color = Color("#7372C3")
@export var magenta:Color = Color("#C372C2")
@export var cyan:Color = Color("#72C2C3")
@export var white:Color = Color("#D9D9D9")


@export_subgroup("Bright")
@export var bright_black:Color = Color("#404040")
@export var bright_red:Color = Color("#DBAAAA")
@export var bright_green:Color = Color("#AADBAA")
@export var bright_yellow:Color = Color("#DADBAA")
@export var bright_blue:Color = Color("#AAAADB")
@export var bright_magenta:Color = Color("#DBAADA")
@export var bright_cyan:Color = Color("#AADADB")
@export var bright_white:Color = Color("FFFFFF")

var colors
var bright_colors

func initialize_arrays():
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