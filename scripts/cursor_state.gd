extends RefCounted
class_name CursorState



enum ATTRIBUTES {
    BOLD,
    DIM,
    ITALIC,
    UNDERLINE,
    BLINK,
    OVERLINE, # Filler / Replacement for slow blink
    INVERTED,
    HIDDEN,
    STRIKETHROUGH,
    RAINBOW, # Everything from here and under is custom
    DEFAULT # 0 = default 1 = custom
}

const custom_attributes = {
    53: ATTRIBUTES.OVERLINE,
    54: ATTRIBUTES.RAINBOW,
    55: ATTRIBUTES.OVERLINE,
    56: ATTRIBUTES.RAINBOW,
}

const custom_attributes_on = [53, 54]
const custom_attributes_off = [55, 56]

var fg_color:Color = Color(1,1,1)
var bg_color:Color = Color()

var attributes:int = 0

var default_bg:Color
var default_fg:Color

var _cache_id:int = 0
var _cache_dirty:bool = true
var _cached_packed:Array[int]


func get_state() -> Dictionary:
    return {"attributes":attributes, "fg":fg_color, "bg":bg_color}

func set_state(state: Dictionary):
    attributes = state["attributes"]
    fg_color = state["fg"]
    bg_color = state["bg"]


func color_to_bgr32(col:Color) -> int:
    var out:int = int(col.b*255)
    out = (out << 8) + int(col.g*255)
    out = (out << 8) + int(col.r*255)
    return out


func pack_colors() -> Array[int]:
    if _cache_dirty:
        _cached_packed = [color_to_bgr32(fg_color), color_to_bgr32(bg_color)]
        _cache_dirty = false

    return _cached_packed
    

func update_attributes():
    if bg_color == default_bg:
        attributes &= ~(1<<ATTRIBUTES.DEFAULT)
    else:
        attributes |= 1<<ATTRIBUTES.DEFAULT

func reset_foreground():
    fg_color = default_fg
    _cache_dirty = true
    _cache_id += 1

func reset_background():
    bg_color = default_bg
    _cache_dirty = true
    _cache_id += 1
    update_attributes()

func set_foreground(color:Color):
    fg_color = color
    _cache_dirty = true
    _cache_id += 1

func set_background(color:Color):
    bg_color = color
    _cache_dirty = true
    _cache_id += 1
    update_attributes()

func set_attribute(attr:ATTRIBUTES, to:bool):
    if to:
        attributes |= 1<<attr
    else:
        attributes &= ~(1<<attr)
    _cache_id += 1

func reset():
    attributes = 0
    fg_color = default_fg
    bg_color = default_bg
    _cache_dirty = true
    _cache_id += 1

# Channel packing
# Red channel
#   Character code : int
#
# Green channel
#   Foreground color (int24)
#
# Blue channel
#   Background color (int24)
#
# Alpha channel
#   Bit       Function
#   9         default_bg (inverted; 0 = yes 1 = no)
#   8         Rainbow
#   7         Overline
#   6         Blink
#   5         Bold
#   4         Underline
#   3         Strikethrough
#   2         Italic
#   1         Inverted
#   0         Hidden

func pack_character(code):
    var colors = pack_colors()
    return Color(code, colors[0], colors[1], attributes)
