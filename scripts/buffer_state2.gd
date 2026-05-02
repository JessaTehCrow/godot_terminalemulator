extends RefCounted
class_name BufferState2

var terminal_settings:TerminalSettings
var cursor_state:CursorState

var buffer:PackedByteArray

var viewport_height:int

var last_line:int = 0
var line_depth:Array[int]
var buffer_start:int
var cursor_position:Vector2i # Does not account for buffer_start
var selection:Vector2i
var scroll:int
var buffer_size:Vector2i

var auto_wrap:bool
var wrap_pending:bool

var saved_cursor:Vector2i
var saved_buffer:PackedByteArray

func _init(size_x:int, size_y:int, settings:TerminalSettings, cursor:CursorState):
    line_depth = []
    line_depth.resize(size_y)
    line_depth.fill(0)
    cursor_state = cursor
    
    terminal_settings = settings
    cursor_state = cursor
    scroll = 0
    buffer_start = 0
    auto_wrap = true
    wrap_pending = false
    buffer_size = Vector2i(size_x, size_y)
    cursor_position = Vector2i.ZERO
    selection = Vector2i(-1, -1)

    var buffer_length = size_x * size_y
    buffer.resize(buffer_length * 16) # 16 bits per channel


# Note: Maybe insert a \n at a line change somehow?
func get_data(from:Vector2i, to:Vector2i, width:int, target:Array[int]):
    var start_index = (from.y * width) + from.x
    var end_index   = (to.y * width) + to.x
    var result = []

    for x in range(start_index, end_index+1):
        var code = target[x]
        if code == 0: continue
        result.append(char(target[x]))

    return "".join(result)

func get_raw_data(from:Vector2i, to:Vector2i, width:int, target:PackedByteArray):
    var start_index = (from.y * width) + from.x
    var end_index = (to.y * width) + to.x

    return target.slice(start_index, end_index+1)

func get_byte_data(from:Vector2i, to:Vector2i, width:int, from_buffer:PackedByteArray):
    var start_index = (from.y * width) + from.x
    var end_index   = (to.y * width) + to.x

    return from_buffer.slice(start_index * 16, (end_index+1)*16)


func write(data:String):
    for c in data:
        if (auto_wrap and wrap_pending):
            line_depth[cursor_position.y] = -1 # Set current line depth to "is wrapped"
            set_cursor(0, cursor_position.y+1)

        set_char(c)

        if (cursor_position.x == buffer_size.x-1):
            wrap_pending = true
        else:
            move_cursor(1, 0)

func write_codes(data:Array[int]):
    for c in data:
        if (auto_wrap and wrap_pending):
            line_depth[cursor_position.y] = -1 # Set current line depth to "is wrapped"
            set_cursor(0, cursor_position.y+1)

        set_code(c)

        if (cursor_position.x == buffer_size.x-1):
            wrap_pending = true
        else:
            move_cursor(1, 0)

func set_char(chr:String):
    set_code(chr.unicode_at(0))

func set_code(code:int):
    var depth = line_depth[cursor_position.y]
    var real_y = (cursor_position.y + buffer_start) % buffer_size.y
    var real_index = (real_y) * buffer_size.x + cursor_position.x
    var colors = cursor_state.pack_colors()

    if depth != -1:
        line_depth[real_y] = max(depth, cursor_position.x+1)

    set_packed_byte(real_index*16, code, colors[0], colors[1], cursor_state.attributes)

func erase():
    var depth = line_depth[cursor_position.y]
    var index = (cursor_position.y * buffer_size.x) + cursor_position.x
    if depth == cursor_position.x: 
        line_depth[cursor_position.y] = max(0,depth - 1)
    
    set_packed_byte(index*16, 0,0,0,0)

func set_packed_byte(index:int, char_code:int, fg_color:int, bg_color:int, attributes:int):
    buffer.encode_float(index, char_code)
    buffer.encode_float(index+4, fg_color)
    buffer.encode_float(index+8, bg_color)
    buffer.encode_float(index+12, attributes)

func resize(new_width:int):
    var new_widthf:float = float(new_width)
    var height = buffer_size.y

    var old_buffer:PackedByteArray = buffer
    var old_depth:Array[int] = line_depth
    var old_start:int = buffer_start
    var old_width:int = buffer_size.x
    var old_cursor:int = (cursor_position.y * old_width) + cursor_position.x

    var new_buffer_length:int = height * new_width

    buffer = PackedByteArray()
    line_depth = []
    buffer_start = 0
    buffer_size = Vector2i(new_width, height)
    
    var empty:int = 0
    var temp_buffer:PackedByteArray
    var temp_length:int = 0
    for row in range(height):
        var real_row = (old_start + row) % height
        var depth = old_depth[real_row]

        if depth == 0:
            empty += 1
            continue
        elif empty > 0:
            line_depth.resize(len(line_depth) + empty)
            buffer.resize(buffer.size() + (empty * new_width * 16))
            empty = 0

        var is_wrapped = (depth == -1 && row != height -1)
        var real_depth = old_width if is_wrapped else depth
        var byte_index = (real_row * old_width) * 16
        temp_buffer.append_array(old_buffer.slice(byte_index, byte_index + ((real_depth)*16)))
        temp_length += real_depth

        if is_wrapped: continue

        var pad_amount = posmod(-temp_length, new_width)
        temp_buffer.resize(temp_length*16 + (pad_amount*16))
        buffer.append_array(temp_buffer)
        var temp_thing:Array[int]
        temp_thing.resize(ceili(temp_length / new_widthf))
        temp_thing.fill(-1)
        temp_thing[-1] = new_width - posmod(-temp_length, new_width)
        line_depth.append_array(temp_thing)
        # print(temp_length, " ", temp_thing, " ", line_depth)
        temp_buffer = PackedByteArray()
        temp_length = 0
    
    line_depth = line_depth.slice(-height)
    line_depth.resize(height)

    buffer = buffer.slice(-(new_buffer_length*16))
    buffer.resize(new_buffer_length*16)
    cursor_position = Vector2i(old_cursor % new_width, old_cursor / new_width)


func shift_buffer(amount:int):
    for y in range(amount):
        var row = (buffer_start + y) % buffer_size.y
        line_depth[row] = 0
        for x in range(buffer_size.x * 16):
            buffer[row * buffer_size.x + x] = 0
    buffer_start = (buffer_start + amount) % buffer_size.y
    do_scroll(-1)


func set_cursor(x:int=-1, y:int=-1):
    cursor_position.x = cursor_position.x if x == -1 else clamp(x, 0, buffer_size.x-1)
    cursor_position.y = cursor_position.y if y == -1 else y
    if cursor_position.y >= buffer_size.y:
        shift_buffer(cursor_position.y - (buffer_size.y - 1))
        cursor_position.y = buffer_size.y-1
    wrap_pending = false


func move_cursor(x:int=0, y:int=0):
    var new_pos = cursor_position + Vector2i(x, y)
    new_pos.x = clamp(new_pos.x, 0, buffer_size.x)
    new_pos.y += floor(float(new_pos.x) / buffer_size.x)

    if new_pos.y + buffer_start >= buffer_size.y:
        shift_buffer(new_pos.y - buffer_size.y + 1)

    new_pos.y = clamp(new_pos.y, 0, buffer_size.y-1)
    cursor_position = new_pos
    wrap_pending = false


func move_cursor_relative(x:int, y:int, view_height:int):
    pass



func set_cursor_relative(pos_x:int, pos_y:int, view_height:int):
    cursor_position.x = min(pos_x, buffer_size.x)
    cursor_position.y = min(pos_y, view_height)


func save_cursor():
    saved_cursor = cursor_position

func restore_cursor():
    cursor_position = saved_cursor

func clear_line():
    var start_index = cursor_position.y * buffer_size.x
    for x in range(0, buffer_size.x):
        set_packed_byte((start_index+x)*16, 0,0,0,0)


func clear_rest_of_line():
    var start_index = (cursor_position.y * buffer_size.x) + cursor_position.x
    for x in range(0, buffer_size.x - cursor_position.x + 1):
        set_packed_byte((start_index + x) * 16, 0,0,0,0)

func clear_begin_of_line():
    var start_index = cursor_position.y * buffer_size.x
    for x in range(0, cursor_position.x+1):
        set_packed_byte((start_index + x) * 16, 0,0,0,0)

func clear_rest_of_screen():
    var end_index = (cursor_position.y * buffer_size.x) + cursor_position.x
    var temp = buffer.size()
    buffer = buffer.slice(end_index)
    buffer.resize(temp)

func clear_begin_of_screen():
    var end_index = (cursor_position.y * buffer_size.x) + cursor_position.x
    var temp = buffer.size()
    var new_buffer = PackedByteArray()
    new_buffer.resize(temp-(end_index*16))
    new_buffer.append_array(buffer.slice(0, (end_index+1)*16))
    buffer = new_buffer

func clear_screen():
    var temp = buffer.size()
    buffer = PackedByteArray()
    buffer.resize(temp)
    line_depth.fill(0)
    last_line = 0



func blit(view_height) -> Image:
    var result:PackedByteArray
    var remaining_buffer:int = buffer_size.y - buffer_start
    var first_grab = min(remaining_buffer, view_height)

    result = get_byte_data(Vector2i(0, buffer_start), Vector2i(buffer_size.x-1, buffer_start+first_grab), buffer_size.x, buffer)
    if first_grab < view_height:
        result.append_array(get_byte_data(Vector2i(0,0), Vector2i(buffer_size.x-1, view_height-first_grab), buffer_size.x, buffer))
    
    result.resize(buffer_size.x * view_height * 16)

    return Image.create_from_data(buffer_size.x, view_height, false, Image.FORMAT_RGBAF, result)
        

func do_scroll(amount:int):
    scroll = clamp(scroll+amount, 0, buffer_size.y-1)
