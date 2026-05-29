extends RefCounted
class_name BufferState4

const BYTE_SIZE:int = 16

var cursor_state:CursorState
var saved_state: Dictionary
var terminal_settings:TerminalSettings

var buffer_shift:int # < circular shift count
var buffer_head:int # < current buffer index
var buffer_size:Vector2i
var buffer_stream:StreamPeerBuffer
var buffer:PackedByteArray
var max_buffer_byte_size:int
var buffer_line_depth:Array[int]

var viewport_size:Vector2i
var viewport_stream:StreamPeerBuffer
var viewport:PackedByteArray
var viewport_indices:Array[int]
var viewport_line_depth:Array[int]

var scroll_offset:int
var scroll_region:Vector2i

var scroll:int
var selection:Vector2i
var cursor_position:Vector2i

var auto_wrap:bool
var wrap_pending:bool

var saved_cursor:Vector2i
var saved_buffer:PackedByteArray

var stream:StreamPeerBuffer

var color_cache:int
var empty_char:PackedByteArray
var empty_line:PackedByteArray

var _time_check:Callable
var _parent_flush:Callable
var _check_interval:int

func _init(size_x:int, size_y:int, buffer_lines:int, settings:TerminalSettings, cursor:CursorState):
    terminal_settings = settings
    scroll_region = Vector2i(0, size_y-1)
    stream = StreamPeerBuffer.new()
    color_cache = 0

    auto_wrap = true
    wrap_pending = false

    scroll = 0
    cursor_state = cursor
    saved_state = cursor_state.get_state()
    cursor_position = Vector2i.ZERO
    selection = Vector2i(-1, -1)

    buffer_size = Vector2i(size_x, buffer_lines)
    viewport_size = Vector2i(size_x, size_y)

    reset_empties()
    setup_buffers()

func setup_buffers():
    # Viewport
    viewport_stream = StreamPeerBuffer.new()
    buffer_stream = StreamPeerBuffer.new()

    viewport = PackedByteArray()
    viewport.resize(viewport_size.x * viewport_size.y * BYTE_SIZE)
    viewport_stream.data_array = viewport

    viewport_line_depth = []
    viewport_line_depth.resize(viewport_size.y)
    viewport_line_depth.fill(0)

    viewport_indices = []
    viewport_indices.resize(viewport_size.y)
    for x in viewport_size.y: viewport_indices[x] = x

    # Scrollback
    buffer = PackedByteArray()
    buffer.resize(buffer_size.x * buffer_size.y * BYTE_SIZE)
    buffer_stream.data_array = buffer

    buffer_line_depth = []
    buffer_line_depth.resize(buffer_size.y)
    buffer_line_depth.fill(0)

    buffer_shift = 0
    buffer_head = 0
    clear_all()


### Utility functions ###

func flush_buffers():
    buffer = buffer_stream.data_array
    viewport = viewport_stream.data_array

# Note: Maybe insert a \n at a line change somehow?
func blit() -> Image:
    var result = PackedByteArray()
    for i in viewport_indices.size():
        var idx:int = 0
        if i < scroll_region.x or i > scroll_region.y: # Check if line is scroll region
            idx = viewport_indices[i] * viewport_size.x * BYTE_SIZE
            result.append_array(viewport.slice(idx, idx + (viewport_size.x * BYTE_SIZE)))

        elif i + scroll < scroll_region.x or i + scroll > scroll_region.y: # Check if current line is outside of visual buffer
            if scroll < 0: # From scroll buffer
                var head_index:int = posmod(buffer_head + (i + scroll) - scroll_region.x, buffer_size.y) * buffer_size.x * BYTE_SIZE
                result.append_array(buffer.slice(head_index, head_index + (buffer_size.x * BYTE_SIZE)))
            else: # Scroll past visible
                result.append_array(create_empty_lines(1))
                # result.resize(result.size() + (viewport_size.x * BYTE_SIZE))

        else: # Default line
            idx = viewport_indices[i + scroll] * viewport_size.x * BYTE_SIZE
            result.append_array(viewport.slice(idx, idx + (viewport_size.x * BYTE_SIZE)))

    # for x in viewport_indices:
    #     x = x * viewport_size.x * BYTE_SIZE
    #     result.append_array(viewport.slice(x, x + (viewport_size.x * BYTE_SIZE)))
    return Image.create_from_data(viewport_size.x, viewport_size.y, false, Image.FORMAT_RGBAF, result)

func create_empty_chars(count:int) -> PackedByteArray:
    if color_cache != cursor_state._cache_id:
        reset_empties()
    var temp := empty_char.duplicate()
    for x in count-1:
        temp.append_array(empty_char)
    return temp

func create_empty_lines(count:int) -> PackedByteArray:
    if color_cache != cursor_state._cache_id:
        reset_empties()
    var temp = empty_line.duplicate()
    for x in count - 1:
        temp.append_array(empty_line)
    return temp

## first becomes last
func shift(a:Array[int], from:int=0, amount:int=-1):
    if amount != 1 and amount < 1: return a
    if amount == -1: amount = a.size() - from
    var last_val:int = a.pop_at(from + amount - 1)
    a.insert(from, last_val)
    return a

## last becomes first
func inverted_shift(a:Array[int], from:int=0, amount:int=-1):
    if amount != -1 and amount <= 1: return a
    if amount == -1: amount = a.size() - from
    var last_val:int = a.pop_at(from)
    a.insert(from+amount, last_val)
    return a

func reset_empties():
    var colors = cursor_state.pack_colors()
    if empty_char.size() != 16:
        empty_char = PackedByteArray()
        empty_char.resize(16)
    empty_char.encode_float(0, 0)
    empty_char.encode_float(4, colors[0])
    empty_char.encode_float(8, colors[1])
    empty_char.encode_float(12, cursor_state.attributes)
    
    empty_line = empty_char.duplicate()
    var double_count:int = int(floor(log(viewport_size.x) / log(2)))
    var remaining:int = viewport_size.x - (1<<double_count)
    for x in double_count:
        empty_line.append_array(empty_line)
    for x in remaining:
        empty_line.append_array(empty_char)

    color_cache = cursor_state._cache_id
    

### Cursor position functions ###
func set_cursor(x:int=0, y:int=0):
    cursor_position.x = clamp(x, 0, viewport_size.x - 1)
    cursor_position.y = clamp(y, 0, viewport_size.y - 1)
    wrap_pending = false

func set_cursor_x(x:int=0):
    cursor_position.x = clamp(x, 0, viewport_size.x-1)

func set_cursor_y(y:int):
    cursor_position.y = clamp(y, 0, viewport_size.y-1)

func move_cursor(x:int=0, y:int=0):
    var in_header = cursor_position.y < scroll_region.x
    var in_footer = cursor_position.y > scroll_region.y
    cursor_position.x = clamp(cursor_position.x+x, 0, viewport_size.x-1)

    if not (in_header or in_footer) and y != 0:
        cursor_position.y = clamp(cursor_position.y+y, scroll_region.x, scroll_region.y)
    elif y != 0:
        cursor_position.y = clamp(cursor_position.y+y, 0, viewport_size.y-1)
    wrap_pending = false

func save_cursor():
    saved_state = cursor_state.get_state()
    saved_cursor = cursor_position

func restore_cursor():
    cursor_state.set_state(saved_state)
    cursor_position = saved_cursor

func restore_cursor_state():
    cursor_state.set_state(saved_state)

func next_line(reset_cursor:bool=true, count:int=1):
    for x in count:
        if cursor_position.y == scroll_region.y:
            scroll_up()
            wrap_pending = false
        else:
            move_cursor(0, 1)

    if reset_cursor:
        cursor_position.x = 0

func reverse_index(reset_cursor:bool=false, count:int=1, pull_from_history:bool=false):
    for x in count:
        if cursor_position.y == scroll_region.x:
            scroll_down(pull_from_history)
        else:
            move_cursor(0, -1)

    if reset_cursor:
        cursor_position.x = 0


func pop_last_from_buffer() -> Array:
    if buffer_head == buffer_shift:
        return [create_empty_lines(1), 0]

    var target:int = posmod(buffer_head-1, buffer_size.y) * viewport_size.x * BYTE_SIZE
    buffer_stream.seek(target)
    var data = buffer_stream.get_data(buffer_size.x * BYTE_SIZE)
    var depth := buffer_line_depth[buffer_head]

    buffer_line_depth[buffer_head] = 0
    buffer_stream.seek(target)
    buffer_stream.put_data(create_empty_lines(1))
    buffer_head = posmod(buffer_head - 1, buffer_size.y)

    return [data[1], depth]

func insert_into_buffer(data:PackedByteArray, depth:int):
    if buffer_line_depth.size() == 0: return
    buffer_stream.seek(buffer_head * viewport_size.x * BYTE_SIZE)
    buffer_stream.put_data(data)
    buffer_line_depth[buffer_head] = depth
    buffer_head = (buffer_head + 1) % buffer_size.y
    if buffer_head == buffer_shift:
        buffer_shift = (buffer_shift+1) % buffer_size.y


### Screen state functions ###

# Take last line from history back into viewport
func scroll_down(pull_from_history:bool=false, count:int=1):
    for x in count:
        shift(viewport_indices, scroll_region.x, scroll_region.y - scroll_region.x)
        var index = viewport_indices[scroll_region.x]
        var new_line:PackedByteArray = create_empty_lines(1)
        var new_depth:int = 0
        if pull_from_history:
            var data = pop_last_from_buffer()
            new_line = data[0]
            new_depth = data[1]

        viewport_line_depth[scroll_region.x] = new_depth
        viewport_stream.seek(index * viewport_size.x * BYTE_SIZE)
        viewport_stream.put_data(new_line)


# Move first line into scroll history
func scroll_up(count:int=1):
    var empty := create_empty_lines(1)
    if scroll > 0:
        scroll = max(0, scroll - count)

    for i in count:
        var physical_line:int = viewport_indices[scroll_region.x]
        var sliced_line_index:int = physical_line * viewport_size.x * BYTE_SIZE
        var depth:int             = viewport_line_depth[physical_line]
        viewport_stream.seek(sliced_line_index)
        insert_into_buffer(viewport_stream.get_data(viewport_size.x * BYTE_SIZE)[1], depth)

        physical_line = viewport_indices[scroll_region.x]
        sliced_line_index = physical_line * viewport_size.x * BYTE_SIZE

        viewport_stream.seek(sliced_line_index)
        viewport_stream.put_data(empty)

        viewport_line_depth[physical_line] = 0
        inverted_shift(viewport_indices, scroll_region.x, scroll_region.y - scroll_region.x)


func clear_line():
    var physical = viewport_indices[cursor_position.y]
    var start_index = physical * buffer_size.x * BYTE_SIZE

    viewport_stream.seek(start_index)
    viewport_stream.put_data(create_empty_lines(1))

    viewport_line_depth[physical] = 0

func clear_rest_of_line():
    var physical:int = viewport_indices[cursor_position.y]
    var start_index:int = (physical * viewport_size.x + cursor_position.x) * BYTE_SIZE
    var count:int = (viewport_size.x - cursor_position.x)
    
    viewport_stream.seek(start_index)
    viewport_stream.put_data(create_empty_chars(count))

    viewport_line_depth[physical] = cursor_position.x

func clear_begin_of_line():
    var physical:int = viewport_indices[cursor_position.y]
    var start_index:int = (physical * viewport_size.x) * BYTE_SIZE
    var depth:int = viewport_line_depth[physical]

    viewport_stream.seek(start_index)
    viewport_stream.put_data(create_empty_chars(cursor_position.x + 1))

    if cursor_position.x >= depth and depth != -1:
        viewport_line_depth[physical] = 0

func clear_rest_of_screen():
    var empty:PackedByteArray = create_empty_lines(1)    
    clear_rest_of_line()

    for x in viewport_size.y - cursor_position.y - 1:
        var physical:int = viewport_indices[cursor_position.y + x + 1]
        var idx:int = physical * viewport_size.x * BYTE_SIZE
        viewport_stream.seek(idx)
        viewport_stream.put_data(empty)
        viewport_line_depth[physical] = 0

func clear_begin_of_screen():
    var empty:PackedByteArray = create_empty_lines(1)
    clear_begin_of_line()

    for x in cursor_position.y:
        var physical:int = viewport_indices[x]
        var idx:int = physical * viewport_size.x * BYTE_SIZE
        viewport_stream.seek(idx)
        viewport_stream.put_data(empty)
        viewport_line_depth[physical] = 0

func clear_scroll_region():
    var empty:PackedByteArray = create_empty_lines(1)
    for x in range(scroll_region.x, scroll_region.y):
        var physical:int = viewport_indices[x + scroll_region.x]
        var idx:int = physical * viewport_size.x * BYTE_SIZE
        viewport_stream.seek(idx)
        viewport_stream.put_data(empty)
        viewport_line_depth[physical] = 0
    cursor_position.y = scroll_region.x
    cursor_position.x = 0

func clear_screen():
    viewport = create_empty_lines(viewport_size.y)
    viewport_stream.data_array = viewport
    viewport_line_depth.fill(0)

func clear_history():
    buffer = PackedByteArray()
    buffer.resize(buffer_size.x * buffer_size.y * BYTE_SIZE)
    buffer_line_depth.fill(0)
    buffer_head = 0
    buffer_shift = 0

func clear_all():
    clear_screen()
    clear_history()
    cursor_position = Vector2i(0,0)
    scroll_region = Vector2i(0, viewport_size.y-1)

func tab(count:int=1):
    var offset = 8 - (cursor_position.x % 8)
    cursor_position.x += offset + (8*(count-1))
    cursor_position.x = min(cursor_position.x, viewport_size.x-1)

func back_tab(count:int=1):
    var offset = 8 -(cursor_position.x % 8)
    cursor_position.x -= offset + (count-1) * 8
    cursor_position.x = max(cursor_position.x, 0)

func soft_reset():
    cursor_state.reset()
    set_scroll_region()

func hard_reset():
    soft_reset()
    clear_all()
    cursor_position = Vector2i(0,0)



## Visual functions ###
func resize(new_width:int, new_height:int):
    flush_buffers()
    var data_length:Array[int]        = []  # Depth of line (negative for empty line-count)
    var data_offsets: Array[Vector2i] = []  # Byte offsets for logical line

    var old_width:int = viewport_size.x

    var old_buffer:PackedByteArray = PackedByteArray()
    var old_depth:Array[int] = []

    var old_buffer_length:int

    var buffer_shift_index:int = buffer_shift * old_width * BYTE_SIZE
    var buffer_head_index:int = buffer_head * old_width * BYTE_SIZE
    if buffer_head >= buffer_shift:
        old_buffer.append_array(buffer.slice(buffer_shift_index, buffer_head_index))
        old_depth.append_array(buffer_line_depth.slice(buffer_shift, buffer_head))
        old_buffer_length = buffer_head - buffer_shift
    else:
        old_buffer_length = buffer_line_depth.size() - buffer_shift + buffer_head

        old_buffer.append_array(buffer.slice(buffer_shift_index))
        old_buffer.append_array(buffer.slice(0, buffer_head_index))

        old_depth.append_array(buffer_line_depth.slice(buffer_shift))
        old_depth.append_array(buffer_line_depth.slice(0, buffer_head))
 
    var trailing_empties:int = 0
    for i in viewport_indices.size():
        var physical:int =  viewport_indices[i]
        var idx:int = physical * old_width * BYTE_SIZE
        var depth:int = viewport_line_depth[physical]
        if depth != 0 or cursor_position.y == i:
            trailing_empties = 0
        elif depth == 0:
            trailing_empties += 1

        old_buffer.append_array(viewport.slice(idx, idx + old_width * BYTE_SIZE))
        old_depth.append(depth)
    
    var rows = 0
    var old_cursor:Vector2i # x = logical line, y = position in line
    var byte_start:int = 0
    var wraps:int = 0
    for x in old_depth.size() - trailing_empties:
        var depth:int = old_depth[x]
        var is_wrapped_line:bool = depth == -1
        var is_empty_line:bool = depth == 0

        if x - old_buffer_length == cursor_position.y:
            old_cursor = Vector2i(rows, (wraps * old_width) + cursor_position.x)
        
        if is_empty_line:
            rows += 1
            data_length.append(0)
            data_offsets.append(Vector2i()) # Empty because empty line, handle differently in second loop
            byte_start = byte_start + (old_width * BYTE_SIZE)
            continue

        if is_wrapped_line:
            wraps += 1
            continue
        
        rows += 1
        data_length.append((wraps * old_width) + depth)
        data_offsets.append(Vector2i(byte_start, byte_start + (wraps * old_width + depth) * BYTE_SIZE))
        byte_start = byte_start + ((wraps+1) * old_width ) * BYTE_SIZE
        wraps = 0

    var new_data = PackedByteArray()
    var new_depths:Array[int] = []

    var new_rows   := 0
    var empty_rows := 0
    for line_idx in data_length.size():
        var depth = data_length[line_idx]
        var offsets = data_offsets[line_idx]

        if old_cursor.x == line_idx:
            cursor_position.x = old_cursor.y % new_width
            cursor_position.y = new_rows + (old_cursor.y / new_width)
            if cursor_position.x == 0 and depth != 0 and old_cursor.y == depth:
                wrap_pending = true
                cursor_position.y -= 1
                cursor_position.x = new_width-1
            elif wrap_pending == true:
                cursor_position.x += 1
                wrap_pending = false

        if depth == 0:
            new_rows += 1
            empty_rows += 1
            continue
        
        if empty_rows > 0:
            new_data.resize(new_data.size() + empty_rows * new_width * BYTE_SIZE)
            new_depths.resize(new_depths.size() + empty_rows)
            empty_rows = 0
        
        var line_count = (depth + new_width -1) / new_width
        var src = old_buffer.slice(offsets.x, offsets.y)
        src.resize(line_count * new_width * BYTE_SIZE)
        new_data.append_array(src)

        for x in line_count-1:
            new_depths.append(-1)
        new_depths.append(depth - new_width * (line_count - 1))

        new_rows += line_count
    
    if empty_rows > 0:
        new_data.resize(new_data.size() + empty_rows * new_width * BYTE_SIZE)
        new_depths.resize(new_depths.size() + empty_rows)

    viewport_size = Vector2i(new_width, new_height)
    buffer_size = Vector2i(new_width, buffer_size.y)

    viewport = new_data.slice(-(new_height * new_width * BYTE_SIZE))
    viewport_line_depth = new_depths.slice(-new_height)

    if new_rows < new_height:
        viewport.resize(new_height * new_width * BYTE_SIZE)
        viewport_line_depth.resize(new_height)

    cursor_position.y = max(0, cursor_position.y - max(0, new_rows - new_height))

    var buffer_line_count = clamp(new_rows - new_height, 0, buffer_size.y)
    var buffer_start = max(new_rows - new_height - buffer_size.y, 0)
    var buffer_byte_start = buffer_start * new_width * BYTE_SIZE

    buffer = new_data.slice(buffer_byte_start, (buffer_start + buffer_line_count) * new_width * BYTE_SIZE)
    buffer_line_depth = new_depths.slice(buffer_start, buffer_start + buffer_line_count)
    if buffer_line_depth.size() > 0 and buffer_line_depth[0] == -1:
        buffer_line_depth[0] = new_width

    buffer_head = buffer_line_depth.size()

    buffer.resize(new_width * buffer_size.y * BYTE_SIZE)
    buffer_line_depth.resize(buffer_size.y)

    scroll_region = Vector2i(0, new_height-1)
    viewport_indices.resize(new_height)
    for x in new_height:
        viewport_indices[x] = x
    
    viewport_stream.data_array = viewport
    buffer_stream.data_array = buffer

    buffer_shift = 0

func set_scroll_region(start:int=1, end:int=-1):
    print("Scroll region: x", start, " y", end)
    if start < 1 or end > viewport_size.y: return
    if end == -1: end = viewport_size.y
    if start > end: return

    scroll_region = Vector2i(start-1, end-1)

func do_visual_scroll(amount:int):
    var buffer_content:int = posmod(buffer_head - buffer_shift, buffer_size.y)
    var min_scroll = buffer_content
    var max_scroll = buffer_size.y - min_scroll
    scroll = clamp(scroll+amount, -min_scroll, max_scroll)

func set_visual_scroll(to:int):
    var min_scroll = -len(buffer_line_depth)
    var max_scroll = buffer_size.y
    scroll = clamp(to, min_scroll, max_scroll)



### Writing / ouput functions ###

func write(data: String):
    if cursor_position.y - scroll < 0: # Scroll future
        scroll = cursor_position.y
    elif cursor_position.y - scroll >= viewport_size.y: # Scroll back
        scroll = (viewport_size.y - 1 - cursor_position.y)

    var empty:PackedByteArray = create_empty_chars(1)
    var width:int = viewport_size.x
    var last_column:int = width -1
    var physical:int = viewport_indices[cursor_position.y]
    var idx:int = (physical * width + cursor_position.x) * BYTE_SIZE
    viewport_stream.seek(idx)

    for x in data.length():
        if x % _check_interval:
            if await _time_check.call():
                flush_buffers()
                await _parent_flush.call()

        var code:int = data.unicode_at(x)
        if auto_wrap and wrap_pending:
            viewport_line_depth[physical] = -1
            next_line()
            physical = viewport_indices[cursor_position.y]
            idx = (physical * width + cursor_position.x) * BYTE_SIZE
            viewport_stream.seek(idx)
        elif wrap_pending:
            viewport_stream.seek(idx)
        
        empty.encode_float(0, code)
        viewport_stream.put_data(empty)

        if cursor_position.x == last_column:
            wrap_pending = true
        else:
            cursor_position.x = cursor_position.x + 1
            wrap_pending = false

    var depth:int = viewport_line_depth[physical]
    if depth != -1:
        viewport_line_depth[physical] = max(depth, cursor_position.x + 1)


func write_codes(data:Array[int]):
    var empty:PackedByteArray = create_empty_chars(1)
    var width:int = viewport_size.x
    var last_column:int = width -1
    var physical:int = viewport_indices[cursor_position.y]
    var idx:int = (physical * width + cursor_position.x) * BYTE_SIZE
    viewport_stream.seek(idx)

    for x in data:
        if auto_wrap and wrap_pending:
            viewport_line_depth[physical] = -1
            next_line()
            physical = viewport_indices[cursor_position.y]
            idx = (physical * width + cursor_position.x) * BYTE_SIZE
            viewport_stream.seek(idx)
        elif wrap_pending:
            viewport_stream.seek(idx)
        
        empty.encode_float(0, x)
        viewport_stream.put_data(empty)

        if cursor_position.x == last_column:
            wrap_pending = true
        else:
            cursor_position.x = cursor_position.x + 1
            wrap_pending = false
    
    var depth:int = viewport_line_depth[physical]
    if depth != -1:
        viewport_line_depth[physical] = max(depth, cursor_position.x + 1)


func set_char(chr:String): # Sets at current cursor position
    set_code(chr.unicode_at(0))

### Sets at current cursor position
func set_code(code:int): 
    set_code_at(cursor_position.x, cursor_position.y, code)

func set_code_at(x:int, y:int, code:int): # Sets at x,y position (relative to viewport)
    if x < 0 or x >= viewport_size.x or y < 0 or y >= viewport_size.y: return
    var character:PackedByteArray = create_empty_chars(1)
    var physical:int = viewport_indices[y]
    var idx:int = (physical * viewport_size.x + x) * BYTE_SIZE
    var depth = viewport_line_depth[physical]

    character.encode_float(0, code)

    viewport_stream.seek(idx)
    viewport_stream.put_data(character)

    if depth != -1:
        viewport_line_depth[physical] = max(depth, x+1)

func erase(count:int=1): # Clear current cursor
    var physical:int = viewport_line_depth[cursor_position.y]
    var to_erase = min(viewport_size.x - cursor_position.x, count)
    var idx:int = physical * viewport_size.x * BYTE_SIZE
    var depth = viewport_line_depth[physical]
    if cursor_position.x + to_erase >= depth:
        viewport_line_depth[physical] = cursor_position.x
    elif depth == -1:
        viewport_line_depth[physical] = viewport_size.x - to_erase

    viewport_stream.seek(idx)
    viewport_stream.put_data(create_empty_chars(count))

func create_packed_byte(char_code:int, fg_color:int, bg_color:int, attributes:int):
    var temp = PackedByteArray()
    temp.resize(16)
    temp.encode_float(0, char_code)
    temp.encode_float(4, fg_color)
    temp.encode_float(8, bg_color)
    temp.encode_float(12, attributes)
    return temp


func insert_empty_chars(count:int):
    if count == 0: return
    var physical:int = viewport_indices[cursor_position.y]
    var idx = (physical * viewport_size.x + cursor_position.x) * BYTE_SIZE
    var replaced_characters = min(count, viewport_size.x - cursor_position.x)
    var shifted_count:int = viewport_size.x - cursor_position.x - replaced_characters

    viewport_stream.seek(idx)
    var shifted_characters:PackedByteArray = viewport_stream.get_data(shifted_count * BYTE_SIZE)[1]

    viewport_stream.seek(idx)
    viewport_stream.put_data(create_empty_chars(replaced_characters))
    viewport_stream.put_data(shifted_characters)

    var depth = viewport_line_depth[physical]
    if depth != -1:
        depth = min(depth + count, viewport_size.x)
        viewport_line_depth[physical] = depth

func delete_chars(count:int):
    if count == 0: return
    var physical:int = viewport_indices[cursor_position.y]
    var idx:int = (physical * viewport_size.x + cursor_position.x) * BYTE_SIZE
    var deleted_characters:int = min(count, viewport_size.x - cursor_position.x)
    var shifted_count:int = viewport_size.x - cursor_position.x - deleted_characters
    var empty:PackedByteArray = create_empty_chars(deleted_characters)

    viewport_stream.seek(idx + (deleted_characters * BYTE_SIZE))
    var shifted_chars:PackedByteArray = viewport_stream.get_data(shifted_count * BYTE_SIZE)[1]

    viewport_stream.seek(idx)
    viewport_stream.put_data(shifted_chars)
    viewport_stream.put_data(empty)

    var depth = viewport_line_depth[physical]
    if depth == -1: depth = viewport_size.x
    var depth_adjust = clamp(depth - cursor_position.x, 0, count)

    viewport_line_depth[physical] = depth - depth_adjust
    
func insert_empty_lines(count:int):
    if cursor_position.y < scroll_region.x or cursor_position.y > scroll_region.y or count == 0: return
    var shifted:int = min(scroll_region.y - cursor_position.y + 1, count)
    var affected_count:int = scroll_region.y - cursor_position.y + 1
    var empty:PackedByteArray = create_empty_lines(1)

    for i in affected_count:
        var physical:int = viewport_indices[scroll_region.y - i]
        var idx:int = physical * viewport_size.x * BYTE_SIZE

        if i < affected_count - shifted:
            var previous_physical:int = viewport_indices[scroll_region.y - i - 1]
            var previous_idx:int = previous_physical * viewport_size.x * BYTE_SIZE
            viewport_stream.seek(previous_idx)
            var previous_line:PackedByteArray = viewport_stream.get_data(viewport_size.x * BYTE_SIZE)[1]
            viewport_stream.seek(idx)
            viewport_stream.put_data(previous_line)
            viewport_line_depth[physical] = viewport_line_depth[previous_physical]
        else:
            viewport_stream.seek(idx)
            viewport_stream.put_data(empty)
            viewport_line_depth[physical] = 0
    

func delete_lines(count:int):
    if cursor_position.y < scroll_region.x or cursor_position.y > scroll_region.y or count == 0: return
    var shifted:int = min(scroll_region.y - cursor_position.y + 1, count)
    var affected_count:int = scroll_region.y - cursor_position.y + 1
    var empty:PackedByteArray = create_empty_lines(1)

    for i in affected_count:
        var physical:int = viewport_indices[cursor_position.y + i]
        var idx:int = physical * viewport_size.x * BYTE_SIZE

        if i < affected_count - shifted:
            var next_physical:int = viewport_indices[cursor_position.y + i + shifted]
            var next_idx:int = next_physical * viewport_size.x * BYTE_SIZE

            viewport_stream.seek(next_idx)
            var next_line:PackedByteArray = viewport_stream.get_data(viewport_size.x * BYTE_SIZE)
            viewport_stream.seek(idx)
            viewport_stream.put_data(next_line)
            viewport_line_depth[physical] = viewport_line_depth[next_physical]
        else:
            viewport_stream.seek(idx)
            viewport_stream.put_data(empty)
            viewport_line_depth[physical] = 0
    
