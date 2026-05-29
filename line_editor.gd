extends Node

class_name LineEditor

enum INPUT_STATES {
    INACTIVE,
    ACTIVE,
    RAW,
    SUGGESTION
}

const LANDMARKS = " ;:,"
const KEYMAP = {
    KEY_BACKSPACE: "\b",
    KEY_ENTER: "\n",
    KEY_TAB: "\t",
}

var terminal: TerminalBuffer3
var input_state

signal send_raw(key: int)
signal send_line(content:String)
signal sigint()


# Inputted text while no prompt was active
# While not immediately used, we keep this for future prompts
var buffer: Array[InputEventKey]

# Previous executed commands
var history: Array[String]
var history_index: int

# Current input
var prompt_cache: String
var prompt_input: String
var cursor_position:int
var cursor_anchor: Vector2i

# System states
var prompt_message: String
var prompt_is_active: bool
var prompt_type: String
var prompt_extra: String

# Suggestions
var prompt_suggestions: Dictionary


func _ready():
    terminal = get_parent()

func add_to_history(command:String):
    if (history.size() > 0 and history[-1] == command) or command == "": 
        return
    
    history.append(command)

func set_prompt(message:String, suggestions:Dictionary={}, type:String="standard"):
    prompt_message = message
    prompt_is_active = true
    prompt_suggestions = suggestions
    prompt_type = type
    prompt_input = ""
    input_state = INPUT_STATES.ACTIVE
    cursor_position = 0

    if terminal.active_buffer.cursor_position.x != 0:
        await terminal.write("\n")

    await terminal.write(message, true)

    var temp_pos = terminal.active_buffer.cursor_position
    cursor_anchor = Vector2i(temp_pos.x, temp_pos.y)

    while buffer.size() > 0 and input_state == INPUT_STATES.ACTIVE:
        handle_active(buffer.pop_front())

func binhas(a:int, b:int):
    return (a & b) == b

func find_landmark(direction:int=1):
    var temp := cursor_position + direction
    var found := false
    while (temp > 0 and direction == -1) or (temp < prompt_input.length()-1 and direction == 1):
        temp += direction
        if prompt_input[temp] in LANDMARKS:
            found = true
            break

    if found: temp -= direction
    return clamp(temp, 0, prompt_input.length())

func update_viewport(event:InputEventKey, old_input:String):
    var height = ceil((cursor_anchor.x + old_input.length() + 1) / float(terminal.window_size.x))
    if cursor_anchor.y + height > terminal.window_size.y:
        cursor_anchor.y -= (cursor_anchor.y + height) - terminal.window_size.y

    var root = "\u001b[" + str(cursor_anchor.x +1 ) + ";" + str(cursor_anchor.y+1) + "H"
    var cursor_offset = Vector2i(
        (cursor_position + cursor_anchor.x) % terminal.window_size.x,
        (cursor_position + cursor_anchor.x) / terminal.window_size.x
    ) + Vector2i(1,1)
    
    await terminal.write(root)
    await terminal.write("\u001b[0J\u001b[1B\r".repeat(height))
    await terminal.write(root + prompt_input + " ", true)
    await terminal.write("\u001b[" + str(cursor_offset.x) + ";" + str(cursor_anchor.y + cursor_offset.y) + "H", true)

func handle_inactive(event: InputEventKey):
    buffer.append(event)
    match event.keycode:
        KEY_ESCAPE:
            buffer.clear()

    if event.keycode in KEYMAP:
        await terminal.write(KEYMAP[event.keycode], true)
    
    if event.unicode != 0:
        await terminal.write(char(event.unicode), true)

func handle_active(event: InputEventKey):
    var label = event.as_text_key_label()
    var old = prompt_input
    match label:
        "Ctrl+Left":
            cursor_position = find_landmark(-1)
        
        "Ctrl+Right":
            cursor_position = find_landmark(1)
        
        "Right":
            cursor_position = min(prompt_input.length(), cursor_position + 1)
        
        "Left":
            cursor_position = max(0, cursor_position - 1)
        
        "Ctrl+Backspace":
            var last_landmark = find_landmark(-1)
            var count = cursor_position - last_landmark
            prompt_input = prompt_input.erase(last_landmark, count)
            cursor_position -= count

        "Shift+Backspace", "Backspace":
            cursor_position = max(0, cursor_position -1)
            prompt_input = prompt_input.erase(cursor_position, 1)
        
        "Delete":
            prompt_input = prompt_input.erase(cursor_position, 1)
        
        "Escape":
            prompt_input = ""
            history_index = 0
            cursor_position = 0
        
        "Enter":
            history_index = 0
            add_to_history(prompt_input)
            input_state = INPUT_STATES.INACTIVE
            await terminal.print("")
            send_line.emit(prompt_input)
        
        "End":
            cursor_position = prompt_input.length()
        
        "Home":
            cursor_position = 0
        
        "Up":
            if history.size() > 0:
                history_index = min(history.size(), history_index + 1)
                prompt_input = history[-history_index]
                cursor_position = prompt_input.length()

        "Down":
            if history.size() > 0:
                history_index = max(0, history_index - 1)
                if history_index == 0:
                    prompt_input = ""
                else:
                    prompt_input = history[-history_index]
                cursor_position = prompt_input.length()

    if input_state == INPUT_STATES.ACTIVE:
        if event.keycode < 419000:
            prompt_input = prompt_input.insert(cursor_position, char(event.unicode))
            cursor_position += 1
        
        await update_viewport(event, old)

func handle_suggestion(event: InputEventKey):
    pass

func _user_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.is_pressed(): return
    var key:InputEventKey = event
    var modifiers = key.get_modifiers_mask()

    terminal.material.set_shader_parameter("cursor_blink_delay", (Time.get_ticks_msec() / 1000.0) + 0.1)

    if key.as_text_key_label() == "Ctrl+C":
        sigint.emit()
    
    elif input_state == INPUT_STATES.INACTIVE:
        await handle_inactive(key)

    elif input_state == INPUT_STATES.ACTIVE:
        await handle_active(key)

    elif input_state == INPUT_STATES.RAW:
        send_raw.emit(key.keycode)

    elif input_state == INPUT_STATES.SUGGESTION:
        await handle_suggestion(key)
