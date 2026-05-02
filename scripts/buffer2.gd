extends ColorRect
class_name TerminalBuffer2

@export var line_buffer_amount:int = 3
@export var character_size:int = 1
@export var terminal_settings:TerminalSettings
var font

var ansi_parser:AnsiParser
var selection_active:bool
var cursor:CursorState

# Buffer configuration
var window_size:Vector2i

var is_alt_buffer:bool
var main_buffer:BufferState
var alt_buffer:BufferState
var active_buffer:BufferState

var window_buffer: Image

var data_texture: ImageTexture

var cell_size:Vector2i


## Alt stuff
func _ready():
    is_alt_buffer = false
    ansi_parser = AnsiParser.new()
    cursor = CursorState.new()
    font = terminal_settings.font

    cell_size = Vector2i(8*character_size, 16*character_size)
    _calc_window_size()
    _init_buffers()

    material = material.duplicate()

    active_buffer = main_buffer
    
    # Set shader buffer stuff
    material.set_shader_parameter("window_buffer", data_texture)
    material.set_shader_parameter("total_buffer_height", line_buffer_amount) 
    material.set_shader_parameter("grid_size", window_size)

    # Set shader font stuff
    material.set_shader_parameter("font_atlas", font.atlas)
    material.set_shader_parameter("font_lut", font.lookup_table)
    material.set_shader_parameter("invalid_character_code", font.invalid_character_code)

    # Set shader visual stuff
    material.set_shader_parameter("blink_enabled", terminal_settings.blink_enabled)
    material.set_shader_parameter("cursor_blink_speed", terminal_settings.cursor_blink_speed)
    material.set_shader_parameter("rainbow_enabled", terminal_settings.rainbow_enabled)
    material.set_shader_parameter("rainbow_speed", terminal_settings.rainbow_speed)

    ## Debug / Testing stuff
    active_buffer.set_cursor(0,0)
    cursor.bg_color = Color("white")
    cursor.underline = true

    active_buffer.write("AB")
    flush_buffer()

    var temp = active_buffer.buffer.get_data()
    print(temp)

    for x in range(8):
        print(temp.decode_float(4*x))

func _calc_window_size():
    window_size = floor(size / Vector2(cell_size.x, cell_size.y))


func _init_buffers():
    main_buffer = BufferState.new(window_size.x, line_buffer_amount, terminal_settings, cursor)
    alt_buffer = BufferState.new(window_size.x, line_buffer_amount, terminal_settings, cursor)
    window_buffer = Image.create(window_size.x, window_size.y, false, Image.FORMAT_RGBAF)
    data_texture = ImageTexture.create_from_image(window_buffer)


func rescale():
    var old_size = window_size
    _calc_window_size()
    if window_size.y != old_size.y or window_size.x != old_size.x:
        material.set_shader_parameter("grid_size", window_size)

    if window_size.x == old_size.x: 
        return

    main_buffer.resize(window_size.x)
    alt_buffer.resize(window_size.x)

    window_buffer.resize(window_size.x, window_size.y)
    data_texture = ImageTexture.create_from_image(window_buffer)

    material.set_shader_parameter("window_buffer", data_texture)
    flush_buffer()



func flush_buffer():
    active_buffer.blit(window_buffer)

    material.set_shader_parameter("cursor_pos", active_buffer.cursor_position - Vector2i(0, active_buffer.scroll))
    material.set_shader_parameter("selection", active_buffer.selection - (Vector2i(active_buffer.scroll, active_buffer.scroll)*window_size.x))
    data_texture.update(window_buffer)


func get_mouse_coords() -> Vector2i:
    var local_mouse = get_local_mouse_position()
    return floor((local_mouse / size) * Vector2(window_size.x, window_size.y)) + Vector2(0, active_buffer.scroll)


func swap_buffer(to_alt=false):
    active_buffer = alt_buffer if to_alt else main_buffer


# ## TODO:
# ##   Move this to something else / Make it betterer
# func _on_gui_input(event: InputEvent) -> void:
#     if event is InputEventMouseButton:
#         var is_pressed = event.is_pressed()
#         if event.button_index == 5 and is_pressed:
#             active_buffer.do_scroll(2)
#         elif event.button_index == 4 and is_pressed:
#             active_buffer.do_scroll(-2)
#         elif event.button_index == 1:
#             selection_active = is_pressed
#             var mouse_pos = get_mouse_coords()
#             var pos_int = mouse_pos.x + (window_size.x * mouse_pos.y)
#             if is_pressed:
#                 active_buffer.selection = Vector2i(pos_int, pos_int)
#             else:
#                 active_buffer.selection.y = pos_int
#             if active_buffer.selection.x > active_buffer.selection.y:
#                 active_buffer.selection = Vector2i(active_buffer.selection.y, active_buffer.selection.x)
#         elif event.button_index == 2 and is_pressed:
#             if active_buffer.selection == Vector2i(-1, -1):
#                 var current_clipboard = DisplayServer.clipboard_get()
#                 active_buffer.write(current_clipboard)
#             else:
#                 active_buffer.selection = Vector2i(-1, -1)
#                 print("Copying")
#         elif event.button_index == 3 and is_pressed:
#             print(size)
#             var new_size:Vector2i
#             new_size.x = randi() % 1500 + 200
#             new_size.y = randi() % 700 + 100
#             size = new_size
#             rescale()
#         else:
#             return
#         flush_buffer()


# Margin in pixels to detect resizing
var resize_margin = 10
var resizing = false
var resize_dir = Vector2.ZERO

func _gui_input(event):
    if event is InputEventMouseMotion:
        if resizing:
            # Apply resizing based on direction
            if resize_dir.x != 0:
                size.x += event.relative.x * resize_dir.x
            if resize_dir.y != 0:
                size.y += event.relative.y * resize_dir.y
            # Clamp to minimum size
            size.x = max(size.x, 100)
            size.y = max(size.y, 100)
            rescale()
        else:
            # Change mouse cursor if near edges
            if _is_on_edge(event.position):
                if resize_dir.x != 0 and resize_dir.y != 0:
                    mouse_default_cursor_shape = CursorShape.CURSOR_DRAG
                elif resize_dir.x != 0:
                    mouse_default_cursor_shape = CursorShape.CURSOR_HSIZE
                elif resize_dir.y != 0:
                    mouse_default_cursor_shape = CursorShape.CURSOR_VSIZE
            else:
                mouse_default_cursor_shape = CursorShape.CURSOR_ARROW

    elif event is InputEventMouseButton:
        if event.pressed and _is_on_edge(event.position):
            resizing = true
        else:
            resizing = false

func _is_on_edge(pos):
    resize_dir = Vector2.ZERO
    if pos.x >= size.x - resize_margin:
        resize_dir.x = 1
    elif pos.x <= resize_margin:
        resize_dir.x = -1
    if pos.y >= size.y - resize_margin:
        resize_dir.y = 1
    elif pos.y <= resize_margin:
        resize_dir.y = -1
    return resize_dir != Vector2.ZERO
