extends ColorRect
class_name TerminalBuffer

# Debug
@onready var timer:Timer = get_parent().get_node("Timer");
# End debug

@export var line_buffer_amount:int = 1000
@export var character_size:int = 1
@export var terminal_settings:TerminalSettings
var font

var cursor:CursorState = CursorState.new()
var selection_active:bool
var scroll:int

# Buffer configuration
var window_size:Vector2i
var data_image: Image
var data_texture: ImageTexture

const characters = 'abcdefghijklmnopqrstuvwxyz'

func test():
    write(characters[randi()%len(characters)])
    sync_to_gpu()

func _ready():
    scroll = 0;

    timer.timeout.connect(test)
    font = terminal_settings.font
    var cell_size: Vector2i = Vector2i(8*character_size, 16*character_size)
    window_size = floor(size / Vector2(cell_size.x, cell_size.y))
    material = material.duplicate()

    # 1. Initialize the Image (The CPU-side buffer)
    data_image = Image.create(window_size.x, line_buffer_amount, false, Image.FORMAT_RGBAF) # 32bit image
    data_texture = ImageTexture.create_from_image(data_image)
    
    # Set shader buffer stuff
    material.set_shader_parameter("terminal_buffer", data_texture)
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

    cursor.fg_color = terminal_settings.black
    cursor.bg_color = terminal_settings.cyan
    write("Initialized🭨")
    cursor.fg_color = terminal_settings.white
    cursor.bg_color = terminal_settings.black
    write(name)
    set_cursor(0,1)
    sync_to_gpu()

func set_cursor(x:int, y:int):
    cursor.position.x = min(max(x, 0), window_size.x)
    cursor.position.y = min(max(y, 0), line_buffer_amount)


func move_cursor(x:int=0, y:int=0):
    cursor.position.x += x 
    cursor.position.y += y
    
    cursor.position.y += cursor.position.x / window_size.x
    cursor.position.x = cursor.position.x % window_size.x


func write(text:String):
    # print(name, " wrote ", text)
    # print(data_texture, " | ", data_image)
    for c in text:
        set_char(c)
        move_cursor(1)


func set_char(character:String):
    var ascii_code = character.unicode_at(0)
    if ascii_code > terminal_settings.font.lut_size ** 2:
        ascii_code = terminal_settings.font.invalid_character_code    
    set_code(ascii_code)


# Shader writing stuffs
func set_code(character:int):
    if character > font.lut_size**2:
        character = font.invalid_character_code
    var pix_color = cursor.pack_character(character)
    data_image.set_pixel(cursor.position.x, cursor.position.y, pix_color)


func sync_to_gpu():
    # This sends the entire image to the GPU memory
    material.set_shader_parameter("scroll", scroll)
    material.set_shader_parameter("cursor_pos", cursor.position)
    material.set_shader_parameter("selection", cursor.selection)

    data_texture.update(data_image)


func get_mouse_coords() -> Vector2i:
    var local_mouse = get_local_mouse_position()
    return floor((local_mouse / size) * Vector2(window_size.x, window_size.y)) + Vector2(0, scroll)


func _on_gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var is_pressed = event.is_pressed()
        if event.button_index == 5 and is_pressed:
            scroll += 2
        elif event.button_index == 4 and is_pressed:
            scroll -= 2
        elif event.button_index == 1:
            selection_active = is_pressed
            var mouse_pos = get_mouse_coords()
            var pos_int = mouse_pos.x + (window_size.x * mouse_pos.y)
            if is_pressed:
                cursor.selection = Vector2i(pos_int, pos_int)
            else:
                cursor.selection.y = pos_int
            if cursor.selection.x > cursor.selection.y:
                cursor.selection = Vector2i(cursor.selection.y, cursor.selection.x)
        elif event.button_index == 2 and is_pressed:
            if cursor.selection == Vector2i(-1, -1):
                var current_clipboard = DisplayServer.clipboard_get()
                write(current_clipboard)
            else:
                cursor.selection = Vector2i(-1, -1)
                print("Copying")
        else:
            return

        scroll = max(min(line_buffer_amount, scroll), 0)
        sync_to_gpu()
