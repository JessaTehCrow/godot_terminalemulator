extends RefCounted
class_name BufferState

var terminal_settings:TerminalSettings
var cursor_state:CursorState

var is_wrapped:Array[bool]
var buffer:Image
var buffer_start:int
var cursor_position:Vector2i
var selection:Vector2i
var scroll:int
var buffer_size:Vector2i

var auto_wrap:bool
var wrap_pending:bool

var saved_cursor:Vector2i
var saved_buffer:Image


## Init
func _init(size_x:int, size_y:int, settings:TerminalSettings, cur_state:CursorState):
    is_wrapped.resize(size_y)
    is_wrapped.fill(false)

    terminal_settings = settings
    cursor_state = cur_state
    scroll = 0
    buffer_start = 0
    auto_wrap = true
    wrap_pending = false
    buffer_size = Vector2i(size_x, size_y)
    buffer = Image.create(size_x, size_y, false, Image.FORMAT_RGBAF)
    cursor_position = Vector2i.ZERO
    selection = Vector2i(-1, -1)


func shift_buffer(amount:int):
    for i in range(amount):
        var row = (buffer_start + i) % buffer_size.y
        var rect = Rect2i(0, row, buffer_size.x, 1)
        buffer.fill_rect(rect, terminal_settings.pack_default())
        is_wrapped[row] = false

    buffer_start = (buffer_start + amount) % buffer_size.y
    do_scroll(-amount)


func get_from_byte_array(x:int, y:int, width:int, packed_array:PackedByteArray):
    # 16 bytes per pixel for FORMAT_RGBAF (4 bytes per channel * 4 channels)
    var pixel_size = 16 
    var offset = (y * width + x) * pixel_size

    # Use decode_float to read the 4-byte chunks as floats
    var r = packed_array.decode_float(offset)
    return r


func get_data(start:Vector2i, amount:int, width:int, height:int, from_buffer:PackedByteArray):
    var result = []
    if from_buffer == null: from_buffer = buffer.get_data()
    var pixel_size = 16

    for x in range(amount):
        var xpos = (start.x + x) % width
        var ypos = int(start.y + floor((start.x + x) / float(width))) % height
        var offset = (ypos * width + xpos) * pixel_size
        # var code = round(from_buffer.get_pixelv(Vector2i(xpos, ypos)).r)
        # var code = from_buffer.decode_float(offset)
        var code = 65
        
        if code == 0: continue
        result.append(char(code))

    return "".join(result)


func resize(new_width:int):
    var old_buffer = buffer
    var old_start = buffer_start
    var old_wrap = is_wrapped.duplicate()
    var old_width = buffer_size.x

    var temp_wrap = auto_wrap
    var old_cursor = cursor_position
    auto_wrap = true

    # var wraps = 0
    
    # Reset actual values
    is_wrapped.fill(false)
    buffer = Image.create(new_width, buffer_size.y, false, Image.FORMAT_RGBAF)
    buffer_start = 0
    buffer_size.x = new_width
    cursor_position = Vector2i(0, 0)

    var temp_width = old_buffer.get_width()
    var temp_height = old_buffer.get_height()
    var temp_array = old_buffer.get_data()

    var empty = 0
    var fetch_from = 0
    for x in range(0, buffer_size.y-1):
        var line = (x + old_start) % buffer_size.y
        if old_wrap[line] && x < buffer_size.y-1:
            continue
        var data_line =  (fetch_from + old_start) % buffer_size.y
        var data = get_data(Vector2i(0, data_line), old_width*(1+x - fetch_from), temp_width, temp_height, temp_array)
        if len(data) == 0: 
            empty += 1
            continue
        elif len(data) > 0 and empty > 0:
            move_cursor(0,empty)
            empty = 0

        # var pre = cursor_position.y
        write(data)
        # wraps += cursor_position.y - pre
        
        set_cursor(0, cursor_position.y+1)
        fetch_from = x +1

    auto_wrap = temp_wrap
    set_cursor(old_cursor.x, old_cursor.y)


func write(data:String):
    for c in data:
        if (auto_wrap and wrap_pending): 
            is_wrapped[cursor_position.y] = true
            set_cursor(0, cursor_position.y+1)

        # print(cursor_position, ' ', c)
        set_char(c)

        if (cursor_position.x == buffer_size.x-1): 
            wrap_pending = true
        else:
            move_cursor(1,0)


func write_codes(code_arr:Array):
    for x in code_arr:
        if (auto_wrap and wrap_pending):
            is_wrapped[cursor_position.y] = true
            set_cursor(0, cursor_position.y+1)
        
        set_code(x)

        if (cursor_position.x == buffer_size.x-1):
            wrap_pending = true
        else:
            move_cursor(1,0)


func set_char(character:String):
    set_code(character.unicode_at(0))


func set_code(code:int):
    var packed_colors = cursor_state.pack_colors()
    var color = Color(code, packed_colors[0], packed_colors[1], cursor_state.pack_attributes())
    buffer.set_pixel(cursor_position.x, (cursor_position.y + buffer_start) % buffer_size.y, color)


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

    if new_pos.y >= buffer_size.y:
        shift_buffer(new_pos.y - buffer_size.y + 1)

    new_pos.y = clamp(new_pos.y, 0, buffer_size.y-1)
    cursor_position = new_pos
    wrap_pending = false


func blit(target:Image):    
    # Start line in circular buffer
    var start = scroll + buffer_start

    # target height
    var height = target.get_height()

    # How much buffer is remaining until circlular wrap
    var remaining_buffer = buffer_size.y - start

    # How much of the target overflows remaining buffer
    var buffer_overflow = max(0, height - remaining_buffer)

    # How many rows to get from buffer
    var first_pass = height - buffer_overflow
    var clear_from = buffer_size.y - scroll

    # First rect to blit from buffer
    var first_rect = Rect2i(0, start, buffer_size.x, first_pass)
    target.blit_rect(buffer, first_rect, Vector2i(0,0))

    # If all of it got rendered, no second pass is needed
    if clear_from <= height: target.fill_rect(Rect2i(0, clear_from, buffer_size.x, height), terminal_settings.background_color)
    if first_pass == height or first_pass == buffer_size.y or clear_from <= first_pass: return

    # How much to get from second pass
    var true_second_pass = min(buffer_start, buffer_overflow)

    # Grab remaining data from wrapped buffer
    var second_rect = Rect2i(0, 0, buffer_size.x, true_second_pass)
    target.blit_rect(buffer, second_rect, Vector2i(0, first_pass))


func do_scroll(amount:int):
    scroll = clamp(scroll+amount, 0, buffer_size.y-1)
