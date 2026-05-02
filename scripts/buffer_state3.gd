extends RefCounted
class_name BufferState3

const BYTE_SIZE:int = 16

var terminal_settings:TerminalSettings
var cursor_state:CursorState

var buffer:PackedByteArray
var max_buffer_byte_size:int

var viewport_size:Vector2i
var viewport_line_depth:Array[int]
var viewport:PackedByteArray
var scroll_region:Vector2i
var scroll_offset:int

var buffer_line_depth:Array[int]
var cursor_position:Vector2i
var selection:Vector2i
var scroll:int
var buffer_size:Vector2i

var auto_wrap:bool
var wrap_pending:bool

var saved_cursor:Vector2i
var saved_buffer:PackedByteArray

func _init(size_x:int, size_y:int, buffer_lines:int, settings:TerminalSettings, cursor:CursorState):
    buffer_line_depth = []
    cursor_state = cursor
    
    terminal_settings = settings
    cursor_state = cursor
    scroll = 0
    max_buffer_byte_size = size_x * buffer_lines * BYTE_SIZE
    auto_wrap = true
    wrap_pending = false
    buffer_size = Vector2i(size_x, buffer_lines)
    cursor_position = Vector2i.ZERO
    selection = Vector2i(-1, -1)
    scroll_region = Vector2i(0, size_y-1)

    viewport_size = Vector2i(size_x, size_y)
    var viewport_length = size_x * size_y
    viewport.resize(viewport_length*BYTE_SIZE)
    viewport_line_depth.resize(size_y)

### Utility functions ###

# Note: Maybe insert a \n at a line change somehow?
func get_data(from:Vector2i, to:Vector2i, width:int, target:Array[int]) -> String:
    var start_index = (from.y * width) + from.x
    var end_index   = (to.y * width) + to.x
    var result = []

    for x in range(start_index, end_index+1):
        var code = target[x]
        if code == 0: continue
        result.append(char(target[x]))

    return "".join(result)

func get_raw_data(from:Vector2i, to:Vector2i, width:int, target:PackedByteArray) -> PackedByteArray:
    var start_index = (from.y * width) + from.x
    var end_index = (to.y * width) + to.x

    return target.slice(start_index, end_index+1)

func get_byte_data(from:Vector2i, to:Vector2i, width:int, from_buffer:PackedByteArray) -> PackedByteArray:
    var start_index = (from.y * width) + from.x
    var end_index   = (to.y * width) + to.x

    return from_buffer.slice(start_index * BYTE_SIZE, (end_index+1)*BYTE_SIZE)

func blit() -> Image:
    if scroll == 0:
        return Image.create_from_data(viewport_size.x, viewport_size.y, false, Image.FORMAT_RGBAF, viewport)
    var result = buffer.slice(-(min(scroll, 0) * viewport_size.x)*BYTE_SIZE)

    var visible_viewport = abs(viewport_size.y - abs(scroll))
    var slice_start = max(0, scroll * viewport_size.x)*BYTE_SIZE
    result.append_array(viewport.slice(slice_start, slice_start + (visible_viewport * viewport_size.x * BYTE_SIZE)))
    result.resize(viewport_size.x * viewport_size.y * BYTE_SIZE)

    return Image.create_from_data(viewport_size.x, viewport_size.y, false, Image.FORMAT_RGBAF, result)

func get_lines(start:int, end:int, data:PackedByteArray, width:int=-1) -> PackedByteArray:
    if width == -1: width = viewport_size.x
    if end == -1:
        return data.slice(start * width * BYTE_SIZE)
    
    if end < 0: end += 1
    return data.slice(start * width * BYTE_SIZE, end * width * BYTE_SIZE)

func create_empty_chars(count:int):
    var initial := get_empty_packed_byte()
    var double:int = floor(log(count) / log(2))
    var remaining:int = viewport_size.x - (1<<double)
    for d in double:
        initial.append_array(initial)
    
    if remaining > 0:
        initial.append_array(initial.slice(0, remaining * BYTE_SIZE))
    
    return initial

func create_empty_lines(count:int) -> PackedByteArray:
    var result = create_empty_chars(viewport_size.x)
    var double = int(floor(log(count) / log(2)))
    var remaining = count - (1<<double)
    for d in double:
        result.append_array(result)
    
    if remaining > 0:
        result.append_array(result.slice(0, remaining * viewport_size.x * BYTE_SIZE))

    return result
    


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

    if not (in_header or in_footer) and y > 0:
        cursor_position.y = clamp(cursor_position.y+y, scroll_region.x, scroll_region.y)
    elif y > 0:
        cursor_position.y = clamp(cursor_position.y+y, 0, viewport_size.y-1)
    wrap_pending = false

func save_cursor():
    saved_cursor = cursor_position

func restore_cursor():
    cursor_position = saved_cursor

func separate_regions():
    var regions = {
        "header": {"data": PackedByteArray(), "line_count": 0, "depth": []},
        "scroll": {"data": PackedByteArray(), "line_count": 0, "depth": []},
        "footer": {"data": PackedByteArray(), "line_count": 0, "depth": []}
    }

    # Line counts
    regions.header.line_count = scroll_region.x
    regions.scroll.line_count = scroll_region.y - scroll_region.x + 1
    regions.footer.line_count = viewport_size.y - (scroll_region.y + 1)

    # Byte indices
    var row_bytes = viewport_size.x * BYTE_SIZE
    var scroll_start_byte = regions.header.line_count * row_bytes
    var footer_start_byte = (scroll_region.y + 1) * row_bytes

    # Slicing Data
    regions.header.data = viewport.slice(0, scroll_start_byte)
    regions.scroll.data = viewport.slice(scroll_start_byte, footer_start_byte)
    regions.footer.data = viewport.slice(footer_start_byte)

    # Slicing Depths
    # Using slice(start, end) where end is exclusive
    regions.header.depth = viewport_line_depth.slice(0, regions.header.line_count)
    regions.scroll.depth = viewport_line_depth.slice(regions.header.line_count, scroll_region.y + 1)
    regions.footer.depth = viewport_line_depth.slice(scroll_region.y + 1)
    return regions

func reconstruct_regions(regions:Dictionary):
    viewport = regions.header.data
    viewport.append_array(regions.scroll.data)
    viewport.append_array(regions.footer.data)
    if viewport.size() != viewport_size.x * viewport_size.y * BYTE_SIZE:
        viewport.resize(viewport_size.x * viewport_size.y * BYTE_SIZE)

    viewport_line_depth = regions.header.depth
    viewport_line_depth.append_array(regions.scroll.depth)
    viewport_line_depth.append_array(regions.footer.depth)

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



### Screen state functions ###
func scroll_down(pull_from_history:bool=false, count:int=1): # Move text down
    var regions = separate_regions()

    var to_clear:int = min(count, regions.scroll.line_count)
    var overflow:int = max(0, count - regions.scroll.line_count)
    var buffer_offset:int = buffer_line_depth.size() - to_clear - overflow
    var empty_lines:int = clamp((to_clear + overflow) - buffer_line_depth.size(), 0, regions.scroll.line_count)

    if not pull_from_history:
        empty_lines += to_clear

    if empty_lines == viewport_size.y: # Scroll region, and buffer gets cleared
        regions.scroll.data = create_empty_lines(viewport_size.y)
        regions.scroll.depth.fill(0)
        buffer.resize(0)
        buffer_line_depth.resize(0)
        reconstruct_regions(regions)
        return

    var new_data = PackedByteArray()
    var new_depth:Array[int] = []

    if buffer_offset >= 0 and pull_from_history:
        new_data.append_array(get_lines(-(buffer_offset+1), -(buffer_offset+1) + (to_clear - overflow), buffer))
        new_depth.append_array(buffer_line_depth.slice(-(buffer_offset+1), -(buffer_offset+1) + (to_clear - overflow)))

    if empty_lines > 0:
        new_data.append_array(create_empty_lines(empty_lines))
        new_depth.resize(regions.scroll.depth.size() + empty_lines)
    
    if to_clear < regions.scroll.line_count:
        new_data.append_array(get_lines(0, -(to_clear+1), regions.scroll.data))
        new_depth.append_array(regions.scroll.depth.slice(to_clear))

    regions.scroll.data = new_data
    regions.scroll.depth = new_depth

    # Reconstruct viewport
    reconstruct_regions(regions)

func scroll_down_old(pull_from_history:bool=false): # Move text down
    var regions = separate_regions()

    # Strip last line from scrollable region
    var stripped_scroll = regions.scroll.data.slice(0, -(buffer_size.x*BYTE_SIZE))
    regions.scroll.depth.pop_back()

    # Clear top most line
    if pull_from_history == false or buffer_line_depth.size() == 0:
        regions.scroll.data = PackedByteArray()
        regions.scroll.data.resize(buffer_size.x * BYTE_SIZE)
        regions.scroll.data.append_array(stripped_scroll)
        regions.scroll.depth.insert(0, 0)
    else:
        var depth = buffer_line_depth.pop_back()
        if buffer_line_depth.size() > 0 and buffer_line_depth[-1] == -1:
            buffer_line_depth[-1] = buffer_size.x
        regions.scroll.data = buffer.slice(-(viewport_size.x*BYTE_SIZE))
        regions.scroll.data.append_array(stripped_scroll)
        regions.scroll.depth.insert(0, 0)

        buffer = buffer.slice(0, -(viewport_size.x * BYTE_SIZE))

    # Reconstruct viewport
    reconstruct_regions(regions)

func scroll_up(count:int=1):
    var regions = separate_regions()
    var to_scroll = min(count, regions.scroll.line_count)
    var overflow = max(0, count - regions.scroll.line_count)

    if overflow > 0: # Entire scroll region is going into buffer
        buffer.append_array(regions.scroll.data)
        buffer_line_depth.append_array(regions.scroll.depth)

        buffer.resize(buffer.size() + overflow * viewport_size.x * BYTE_SIZE)
        buffer_line_depth.resize(buffer_line_depth.size() + overflow)

        regions.scroll.depth.fill(0)
        regions.scroll.data = create_empty_lines(regions.scroll.line_count)

    else: # Only a section of scroll region is going into buffer
        buffer.append_array(get_lines(0, to_scroll, regions.scroll.data))
        buffer_line_depth.append_array(regions.scroll.depth.slice(0, to_scroll))

        regions.scroll.data = get_lines(to_scroll, -1, regions.scroll.data)
        regions.scroll.depth = regions.scroll.depth.slice(to_scroll)
        
        regions.scroll.depth.resize(regions.scroll.line_count)
        regions.scroll.data.append_array(create_empty_lines(to_scroll))
    
    reconstruct_regions(regions)

func clear_line():
    var start_index = cursor_position.y * buffer_size.x
    for x in buffer_size.x:
        set_packed_byte((start_index+x)*BYTE_SIZE, 0,0,0,0)
    viewport_line_depth[cursor_position.y] = 0

func clear_rest_of_line():
    var start_index = (cursor_position.y * buffer_size.x) + cursor_position.x
    for x in buffer_size.x - cursor_position.x + 1:
        set_packed_byte((start_index + x) * BYTE_SIZE, 0,0,0,0)
    viewport_line_depth[cursor_position.y] = cursor_position.x

func clear_begin_of_line():
    var start_index = cursor_position.y * buffer_size.x
    for x in cursor_position.x+1:
        set_packed_byte((start_index + x) * BYTE_SIZE, 0,0,0,0)

    if cursor_position.x >= viewport_line_depth[cursor_position.y]:
        viewport_line_depth[cursor_position.y] = 0

func clear_rest_of_screen():
    var total = viewport_size.x * viewport_size.y
    var cursor_index = (cursor_position.y * viewport_size.x) + cursor_position.x
    viewport = viewport.slice(0, -(cursor_index*BYTE_SIZE))
    viewport.append_array(create_empty_chars(total - cursor_index))
    viewport_line_depth[cursor_position.y] = cursor_position.x

    for x in range(1, viewport_size.y - cursor_position.y+1):
        viewport_line_depth[cursor_position.y+x] = 0

func clear_begin_of_screen():
    var cursor_index = (cursor_position.y * viewport_size.x) + cursor_position.x
    var temp = viewport.slice(cursor_index*BYTE_SIZE)
    viewport = create_empty_chars(cursor_index)
    viewport.append_array(temp)

    for x in cursor_position.y:
        viewport_line_depth[x] = 0

func clear_screen():
    viewport = create_empty_lines(viewport_size.y)
    viewport_line_depth.fill(0)

func clear_all():
    clear_screen()
    buffer = PackedByteArray()
    buffer_line_depth = []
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



### Visual functions ###
func resize2(new_width:int, new_height:int):
    var data_length:Array[int]        = []  # Depth of line (negative for empty line-count)
    var data_offsets: Array[Vector2i] = []  # Byte offsets for logical line

    var trailing_empties:int = 0

    for x in range(viewport_line_depth.size(), 0, -1):
        if viewport_line_depth[x-1] != 0 or cursor_position.y == x-1:
            trailing_empties = viewport_line_depth.size() - x
            break

    var old_buffer:PackedByteArray = buffer.duplicate()
    old_buffer.append_array(viewport)

    var old_depth:Array[int] = buffer_line_depth.duplicate()
    old_depth.append_array(viewport_line_depth)

    var old_width:int = viewport_size.x

    var old_buffer_length:int = len(buffer_line_depth)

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

    cursor_position.y -= max(0, new_rows - new_height)

    var buffer_line_count = clamp(new_rows - new_height, 0, buffer_size.y)
    var buffer_start = max(new_rows - new_height - buffer_size.y, 0)
    var buffer_byte_start = buffer_start * new_width * BYTE_SIZE

    buffer = new_data.slice(buffer_byte_start, (buffer_start + buffer_line_count) * new_width * BYTE_SIZE)
    buffer_line_depth = new_depths.slice(buffer_start, buffer_start + buffer_line_count)
    if buffer_line_depth.size() > 0 and buffer_line_depth[0] == -1:
        buffer_line_depth[0] = new_width

    scroll_region = Vector2i(0, new_height-1)

func set_scroll_region(start:int=1, end:int=-1):
    if start < 1 or end > viewport_size.y: return
    if end == -1: end = viewport_size.y
    if start > end: return

    scroll_region = Vector2i(start-1, end-1)

func do_visual_scroll(amount:int):
    var min_scroll = -len(buffer_line_depth)
    var max_scroll = buffer_size.y
    scroll = clamp(scroll+amount, min_scroll, max_scroll)

func set_visual_scroll(to:int):
    var min_scroll = -len(buffer_line_depth)
    var max_scroll = buffer_size.y
    scroll = clamp(to, min_scroll, max_scroll)



### Writing / ouput functions ###

# 10483
func write(data: String):
    # Cache everything that won't change during a write call
    var colors = cursor_state.pack_colors()
    var fg: int = colors[0]
    var bg: int = colors[1]
    var attrs: int = cursor_state.attributes
    var width: int = viewport_size.x
    var last_col: int = width - 1
    var data_len: int = data.length()

    for i in data_len:
        if auto_wrap and wrap_pending:
            viewport_line_depth[cursor_position.y] = -1
            next_line()
            # next_line may scroll, re-read cursor after
        
        # Inline set_code_at
        var cx: int = cursor_position.x
        var cy: int = cursor_position.y
        var depth: int = viewport_line_depth[cy]
        if depth != -1:
            viewport_line_depth[cy] = max(depth, cx + 1)
        
        # Inline set_packed_byte — use unicode_at instead of string indexing
        var idx: int = (cy * width + cx) * BYTE_SIZE
        viewport.encode_float(idx,      data.unicode_at(i))
        viewport.encode_float(idx + 4,  fg)
        viewport.encode_float(idx + 8,  bg)
        viewport.encode_float(idx + 12, attrs)

        # Inline move_cursor(1, 0) — no y movement, no clamp needed, 
        # x can only go to last_col because wrap_pending catches it
        if cx == last_col:
            wrap_pending = true
        else:
            cursor_position.x = cx + 1
            wrap_pending = false
            
# 12711
func write2(data:String): # Writes from current cursor (and handles wrap/left)
    for c in data:
        if (auto_wrap and wrap_pending):
            viewport_line_depth[cursor_position.y] = -1 # Set current line depth to "is wrapped"
            next_line()

        set_char(c)

        if (cursor_position.x == buffer_size.x-1):
            wrap_pending = true
        else:
            move_cursor(1, 0)

func set_char(chr:String): # Sets at current cursor position
    set_code(chr.unicode_at(0))

func set_code(code:int): # Sets at current cursor position
    set_code_at(cursor_position.x, cursor_position.y, code)

func set_code_at(x:int, y:int, code:int): # Sets at x,y position (relative to viewport)
    if x < 0 or x >= viewport_size.x or y < 0 or y >= viewport_size.y: return
    var depth = viewport_line_depth[y]
    var index = (y * viewport_size.x) + x
    var colors = cursor_state.pack_colors()

    if depth != -1:
        viewport_line_depth[y] = max(depth, x+1)

    set_packed_byte(index*BYTE_SIZE, code, colors[0], colors[1], cursor_state.attributes)

func erase(count:int=1): # Clear current cursor
    var to_erase = min(viewport_size.x - cursor_position.x, count)
    var depth = viewport_line_depth[cursor_position.y]
    if cursor_position.x + to_erase >= depth:
        viewport_line_depth[cursor_position.y] = cursor_position.x
    elif depth == -1:
        viewport_line_depth[cursor_position.y] = viewport_size.x - to_erase

    for x in to_erase:
        set_code_at(cursor_position.x + x, cursor_position.y, 0)

func create_packed_byte(char_code:int, fg_color:int, bg_color:int, attributes:int):
    var temp = PackedByteArray()
    temp.resize(16)
    temp.encode_float(0, char_code)
    temp.encode_float(4, fg_color)
    temp.encode_float(8, bg_color)
    temp.encode_float(12, attributes)
    return temp

func get_empty_packed_byte() -> PackedByteArray:
    var colors = cursor_state.pack_colors()
    return create_packed_byte(0, colors[0], colors[1], cursor_state.attributes)

func set_packed_byte(index:int, char_code:int, fg_color:int, bg_color:int, attributes:int):
    # print(char_code, " ", index/16)
    viewport.encode_float(index, char_code)
    viewport.encode_float(index+4, fg_color)
    viewport.encode_float(index+8, bg_color)
    viewport.encode_float(index+12, attributes)

func insert_empty_chars(count:int):
    var byte_offset = ((cursor_position.y * viewport_size.x) + cursor_position.x) * BYTE_SIZE
    var replaced_characters = clamp(count, 0, viewport_size.x - cursor_position.x)

    var new_line = PackedByteArray()
    new_line.resize(replaced_characters*BYTE_SIZE)

    var old_line = viewport.slice(byte_offset , byte_offset + (viewport_size.x-replaced_characters)*BYTE_SIZE)
    new_line.append_array(old_line)
    for x in new_line.size():
        viewport[byte_offset + x] = new_line[x]

    erase(count)

    var depth = viewport_line_depth[cursor_position.y] + count
    if depth != -1:
        depth = min(depth, viewport_size.x)

func delete_chars(count:int):
    var deleted_characters = min(count, viewport_size.x - cursor_position.x)

    var depth = viewport_line_depth[cursor_position.y]
    if depth == -1: depth = viewport_size.x
    var depth_adjust = clamp(depth - cursor_position.x, 0, count)
    depth = depth - depth_adjust

    var index = (cursor_position.y * viewport_size.x) + cursor_position.x
    var affected_characters = (viewport_size.x - cursor_position.x)

    var colors = cursor_state.pack_colors()
    var empty_char = create_packed_byte(0, colors[0], colors[1], cursor_state.attributes)

    for x in affected_characters * BYTE_SIZE:
        if x < (affected_characters - deleted_characters) * BYTE_SIZE:
            viewport[index * BYTE_SIZE + x] = viewport[(index + deleted_characters) * BYTE_SIZE + x]
        else:
            viewport[index * BYTE_SIZE + x] = empty_char[x%16]
    
func insert_empty_lines(count:int):
    if cursor_position.y < scroll_region.x or cursor_position.y > scroll_region.y: return
    var regions = separate_regions()
    var scroll_data = regions.scroll.data
    var scroll_cursor = Vector2i(cursor_position.x, cursor_position.y - scroll_region.x)

    var to_insert = min(regions.scroll.line_count - scroll_cursor.y, count)

    # Unaffected section
    var unaffected = get_lines(scroll_cursor.y, -(to_insert + 1), scroll_data)
    var unaffected_depth = regions.scroll.depth.slice(scroll_cursor.y, -(to_insert+1))

    # Affected section
    scroll_data = get_lines(0, scroll_cursor.y, scroll_data)
    scroll_data.append_array(create_empty_lines(to_insert))

    var new_depth = regions.scroll.depth.slice(0, scroll_cursor.y)
    new_depth.resize(new_depth.size() + to_insert * viewport_size.x *  BYTE_SIZE)
    
    scroll_data.append_array(unaffected)
    new_depth.append_array(unaffected_depth)

    regions.scroll.data = scroll_data
    regions.scroll.depth = new_depth

    reconstruct_regions(regions)

func delete_lines(count:int):
    if cursor_position.y < scroll_region.x or cursor_position.y > scroll_region.y: return
    var regions = separate_regions()
    var scroll_cursor = Vector2i(cursor_position.x, cursor_position.y - scroll_region.x)
    var to_delete:int = min(count, regions.scroll.line_count - scroll_cursor.y)

    # Top size
    var top := get_lines(0, scroll_cursor.y, regions.scroll.data)
    var depth_data:Array[int] = regions.scroll.depth.slice(0, scroll_cursor.y)

    # Bottom side
    var bottom = get_lines(scroll_cursor.y+to_delete, -1, regions.scroll.data)
    top.append_array(bottom)
    # top.resize(viewport_size.x * viewport_size.y * BYTE_SIZE)
    depth_data.append_array(regions.scroll.depth.slice(scroll_cursor.y+to_delete))

    regions.scroll.data = top
    regions.scroll.depth = depth_data

    depth_data.resize(regions.scroll.line_count * viewport_size.x * BYTE_SIZE)
    regions.scroll.data.append_array(create_empty_lines(to_delete))
    
    reconstruct_regions(regions)
