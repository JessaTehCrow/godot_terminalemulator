extends ColorRect
class_name TerminalBuffer3

signal terminal_resized(new_width:int, new_height:int)
signal mouse_update(pos_x:int, pos_y:int, button_id:int, pressed:bool)
signal focus_update(focused:bool)
signal title_changed(new_title:String)
signal initialized()
signal bell()


@export var line_buffer_amount:int = 1000
@export var terminal_settings:TerminalSettings
var character_size:int = 1
var font

var ansi_parser:AnsiParser
var selection_active:bool
var cursor:CursorState

var window_size:Vector2i

enum MOUSE_REPORT_MODE {
    CELL,
    PIXEL
}

var focused:bool
var report_focus:bool
var report_mouse:bool
var mouse_mode:MOUSE_REPORT_MODE
var cursor_blink_delay:float = 0

var is_alt_buffer:bool
var main_buffer:BufferState4
var alt_buffer:BufferState4
var active_buffer:BufferState4

var data_texture: ImageTexture

var uv_offset:Vector2
var cell_size:Vector2
var title:String

static var _frame_start:int = 0
static var _ms_impact_max:int = 12
static var _impact_check_interval:int = 1000
static var _tree:SceneTree
static var _last_frame:int

func check_time() -> bool:
    var current_frame := Engine.get_process_frames()
    if current_frame != _last_frame:
        _last_frame = current_frame
        _frame_start = Time.get_ticks_msec()

    var now:int = Time.get_ticks_msec()
    if now - _frame_start > _ms_impact_max:
        await _tree.process_frame
        return true
    return false

var awawa:int = 0
func debug_write():
    awawa = (awawa+1)
    write("New line (Should reset scroll)\n")
    # active_buffer.set_char("𜷥𜷤𜷠𜷊𜵰𜶫𜷚𜷣"[awawa])
    # flush_buffer()

## Alt stuff
func _ready():
    terminal_settings.initialize_arrays()
    focused = false
    report_mouse = false
    mouse_mode = MOUSE_REPORT_MODE.CELL
    material = material.duplicate()
    is_alt_buffer = false
    ansi_parser = AnsiParser.new(self)
    cursor = CursorState.new()
    font = terminal_settings.font
    title = "Terminal"
    # var e:Timer = get_parent().get_node("Timer")
    # e.timeout.connect(debug_write)
    character_size = terminal_settings.character_size

    cell_size = Vector2(1*character_size, 2*character_size)
    _calc_window_size()

    # Setup static stuffs
    if _frame_start == -1:
        _frame_start = Time.get_ticks_msec()
        
    if _tree == null:
        _tree = get_tree()

    # Set cursor settings
    cursor.bg_color = terminal_settings.background_color
    cursor.fg_color = terminal_settings.foreground_color
    cursor.default_bg = terminal_settings.background_color
    cursor.default_fg = terminal_settings.foreground_color

    _init_buffers()

    active_buffer = main_buffer
        
    # Set shader buffer stuff
    material.set_shader_parameter("window_buffer", data_texture)
    material.set_shader_parameter("total_buffer_height", line_buffer_amount) 
    material.set_shader_parameter("grid_size", window_size)

    # Set shader font stuff
    material.set_shader_parameter("font_atlas", font.atlas)
    material.set_shader_parameter("font_weight", font.weight_offset)
    material.set_shader_parameter("font_lut", font.lookup_table)
    material.set_shader_parameter("invalid_character_code", font.invalid_character_code)

    # Set shader visual stuff
    material.set_shader_parameter("msdf_pixel_range", min(6, terminal_settings.character_size / 3.0))
    material.set_shader_parameter("blink_enabled", terminal_settings.blink_enabled)
    material.set_shader_parameter("cursor_blink_speed", terminal_settings.cursor_blink_speed)
    material.set_shader_parameter("rainbow_enabled", terminal_settings.rainbow_enabled)
    material.set_shader_parameter("rainbow_speed", terminal_settings.rainbow_speed)
    material.set_shader_parameter("background_opacity", terminal_settings.background_opacity)
    set_blink_delay(cursor_blink_delay)
    initialized.emit()

    # await write("\u001b[8A\u001b[2K")
        
    # active_buffer.scroll_down(true, 10)
    # flush_buffer()

func print(text:String, end:String="\n"):
    await write(text + end, true)

func write(text:String, auto_flush:bool=false):
    var last:int = 0

    for x in text.length():
        var code = text.unicode_at(x)
        if x % _impact_check_interval == 0:
            await check_time()

        if x - last > 100_000:
            await active_buffer.write(text.substr(last, x-last))
            last = x + 1

        if ansi_parser.state != ansi_parser.ANSI_STATES.GROUND or code < 0x20:
            if last < x:
                await active_buffer.write(text.substr(last, x-last))
            ansi_parser._process_char(code)
            last = x + 1
            continue

    if last != text.length():
        active_buffer.write(text.substr(last, -1))
        
    if auto_flush:
        flush_buffer()


func write_new(text:String, auto_flush:bool=true):
    var unicode_characters := text.to_utf32_buffer().to_int32_array()
    var last:int = 0

    for x in unicode_characters.size():
        var code := unicode_characters[x]
        if ansi_parser.state != ansi_parser.ANSI_STATES.GROUND:
            ansi_parser._process_char(code)
            last = x + 1
            continue
        
        elif code < 0x20 or code == 27: # control code or \x1b
            if last != x:
                active_buffer.write_codes(unicode_characters.slice(last, x))
            last = x + 1
            ansi_parser._process_char(code)
            continue

    if last != unicode_characters.size():
        if last == 0:
            active_buffer.write_codes(unicode_characters)
        else:
            active_buffer.write_codes(unicode_characters.slice(last))
        
    if auto_flush:
        print(text)
        flush_buffer()



func _calc_window_size():
    window_size = floor(size / Vector2(cell_size.x, cell_size.y))
    uv_offset.x = size.x / (size.x-fmod(size.x, float(cell_size.x)))
    uv_offset.y = size.y / (size.y-fmod(size.y, float(cell_size.y)))
    material.set_shader_parameter("uv_offset", uv_offset)


func _init_buffers():
    main_buffer = BufferState4.new(window_size.x, window_size.y, line_buffer_amount, terminal_settings, cursor)
    main_buffer._parent_flush = flush_buffer
    main_buffer._time_check = check_time
    main_buffer._check_interval = _impact_check_interval

    alt_buffer = BufferState4.new(window_size.x, window_size.y, 0, terminal_settings, cursor)
    alt_buffer._parent_flush = flush_buffer
    alt_buffer._time_check = check_time
    alt_buffer._check_interval = _impact_check_interval

    data_texture = ImageTexture.create_from_image(main_buffer.blit())


func soft_reset():
    report_mouse = false
    mouse_mode = MOUSE_REPORT_MODE.CELL
    report_focus = false
    active_buffer = main_buffer
    is_alt_buffer = false
    active_buffer.soft_reset()
    set_cursor_visibility(true)

func hard_reset():
    soft_reset()
    set_title("Terminal")
    active_buffer.hard_reset()


func rescale():
    var old_size = window_size
    _calc_window_size()
    if window_size == old_size: return
    terminal_resized.emit(window_size.x, window_size.y)

    material.set_shader_parameter("grid_size", window_size)

    main_buffer.resize(window_size.x, window_size.y)
    alt_buffer.resize(window_size.x, window_size.y)

    data_texture = ImageTexture.create_from_image(active_buffer.blit())

    material.set_shader_parameter("window_buffer", data_texture)
    flush_buffer()


func flush_buffer():
    active_buffer.flush_buffers()
    material.set_shader_parameter("cursor_pos", active_buffer.cursor_position - Vector2i(0, active_buffer.scroll))
    material.set_shader_parameter("selection", active_buffer.selection - (Vector2i(active_buffer.scroll, active_buffer.scroll)*window_size.x))
    data_texture.update(active_buffer.blit())


func get_mouse_coords() -> Vector2i:
    var local_mouse = get_local_mouse_position()
    return floor((local_mouse / size) * Vector2(window_size.x, window_size.y)) + Vector2(0, active_buffer.scroll)


func swap_buffer(to_alt=false):
    active_buffer = alt_buffer if to_alt else main_buffer


func set_cursor_visibility(to:bool):
    print("Setting cursor visibility to " + str(to))
    material.set_shader_parameter("cursor_visible", to)


func focus_gained():
    focused = true
    if not report_focus: return
    focus_update.emit(false)

func focus_lost():
    focused = false
    if not report_focus: return
    focus_update.emit(false)

func set_title(to:String):
    title_changed.emit(to)

## TODO:
##   Move this to something else / Make it betterer
func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var is_pressed = event.is_pressed()
        if event.button_index == 5 and is_pressed: # scroll down
            active_buffer.do_visual_scroll(3)
        elif event.button_index == 4 and is_pressed: # scroll up
            active_buffer.do_visual_scroll(-3)
        elif event.button_index == 1:
            # Selection
            return
            selection_active = is_pressed
            var mouse_pos = get_mouse_coords()
            var pos_int = mouse_pos.x + (window_size.x * mouse_pos.y)
            if is_pressed:
                active_buffer.selection = Vector2i(pos_int, pos_int)
            else:
                active_buffer.selection.y = pos_int
            if active_buffer.selection.x > active_buffer.selection.y:
                active_buffer.selection = Vector2i(active_buffer.selection.y, active_buffer.selection.x)
        elif event.button_index == 2 and is_pressed:
            # other stuff
            return
            if active_buffer.selection == Vector2i(-1, -1):
                var current_clipboard = DisplayServer.clipboard_get()
                active_buffer.write(current_clipboard)
            else:
                active_buffer.selection = Vector2i(-1, -1)
                print("Copying")
        elif event.button_index == 3 and is_pressed:
            print(size)
        else:
            return
        flush_buffer()


# Margin in pixels to detect resizing
var resize_margin = 10
var resizing = false
var resize_dir = Vector2.ZERO


# func _gui_input(event):
#     if event is InputEventMouseButton:
#         var is_pressed = event.is_pressed()
#         if event.button_index == 1 and is_pressed:
#             print(has_focus())

#     if event is InputEventMouseMotion:
#         if resizing:
#             # Apply resizing based on direction
#             size += (event.relative / 2) * resize_dir

#             # Clamp to minimum size
#             size.x = max(size.x, 200)
#             size.y = max(size.y, 100)

#             if resize_dir.x < 0:
#                 position.x += event.relative.x / 2
#             if resize_dir.y < 0:
#                 position.y += event.relative.y / 2

#             rescale()
#         else:
#             # Change mouse cursor if near edges
#             if _is_on_edge(event.position):
#                 if resize_dir.x != 0 and resize_dir.y != 0:
#                     mouse_default_cursor_shape = CursorShape.CURSOR_BDIAGSIZE
#                 elif resize_dir.x != 0:
#                     mouse_default_cursor_shape = CursorShape.CURSOR_HSIZE
#                 elif resize_dir.y != 0:
#                     mouse_default_cursor_shape = CursorShape.CURSOR_VSIZE
#             else:
#                 mouse_default_cursor_shape = CursorShape.CURSOR_ARROW

#     elif event is InputEventMouseButton:
#         if event.pressed and _is_on_edge(event.position):
#             resizing = true
#         else:
#             resizing = false


func set_blink_delay(time:float):
    cursor_blink_delay = max(0, time)
    if cursor_blink_delay == 0:
        material.set_shader_parameter("blink_active", true)
    else:
        material.set_shader_parameter("blink_active", false)

func _process(delta: float) -> void:
    if cursor_blink_delay > 0:
        cursor_blink_delay = max(0, cursor_blink_delay - delta)
        if cursor_blink_delay == 0:
            material.set_shader_parameter("blink_active", true)
