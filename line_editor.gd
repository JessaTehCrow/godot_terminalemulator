extends Node

class_name LineEditor

enum INPUT_STATES {
	INACTIVE,
	ACTIVE,
	RAW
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
var history_: int

# Current input
var prompt_cache: String
var prompt_input: String
var cursor_position:int
var cursor_anchor: Vector2i

# System states
var prompt_message: String
var prompt_is_active: bool
var prompt_type: String

# Suggestions
var prompt_suggestions: Dictionary


func _ready():
	terminal = get_parent()


func set_prompt(message:String, suggestions:Dictionary={}, type:String="standard"):
	prompt_message = message
	prompt_is_active = true
	prompt_suggestions = suggestions
	prompt_type = type
	prompt_input = ""
	input_state = INPUT_STATES.ACTIVE
	cursor_position = 0

	await terminal.write(message, true)

	var temp_pos = terminal.active_buffer.cursor_position
	cursor_anchor = Vector2i(temp_pos.x, temp_pos.y)

	while buffer.size() > 0 and input_state == INPUT_STATES.ACTIVE:
		handle_active(buffer.pop_front())



func binhas(a:int, b:int):
	return (a & b) == b


func find_landmark(direction:int=1):
	var temp = cursor_position
	while (temp > 0 and direction == -1) or (temp < prompt_input.length()-1 and direction == 1):
		temp += direction
		if prompt_input[temp] in LANDMARKS:
			break

	return temp


func update_viewport(event:InputEventKey, old_input:String):
	var height = (prompt_message + old_input).length() / float(terminal.window_size.x)
	var root = "\u001b[" + str(cursor_anchor.x +1 ) + ";" + str(cursor_anchor.y+1) + "H"
	var cursor_offset = Vector2i(
		(cursor_position + cursor_anchor.x) % terminal.window_size.x,
		(cursor_position + cursor_anchor.x) / terminal.window_size.x
	) + Vector2i(1,1)
	
	terminal.write(root)
	for x in height:
		terminal.write("\u001b[0J\u001b[1B\r")
	terminal.write(root + prompt_input)
	terminal.write("\u001b[" + str(cursor_offset.x) + ";" + str(cursor_anchor.y + cursor_offset.y) + "H", true)

func handle_inactive(event: InputEventKey):
	buffer.append(event)
	match event.keycode:
		KEY_ESCAPE:
			buffer.clear()

	if event.keycode in KEYMAP:
		terminal.write(KEYMAP[event.keycode], true)
	
	if event.unicode != 0:
		terminal.write(char(event.unicode), true)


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

		"Backspace":
			prompt_input = prompt_input.erase(cursor_position-1, 1)
			cursor_position = max(0, cursor_position -1)
		
		"Escape":
			prompt_input = ""
			cursor_position = 0
		
		"Enter":
			input_state = INPUT_STATES.INACTIVE
			terminal.print("")
			send_line.emit(prompt_input)
		
	if input_state == INPUT_STATES.ACTIVE:
		if event.keycode < 419000:
			prompt_input = prompt_input.insert(cursor_position, char(event.unicode))
			cursor_position += 1
		
		update_viewport(event, old)


func handle_raw(event: InputEventKey):
	pass


func _user_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed(): return
	var key:InputEventKey = event
	var modifiers = key.get_modifiers_mask()

	if key.as_text_key_label() == "Ctrl+C":
		sigint.emit()
	
	elif input_state == INPUT_STATES.INACTIVE:
		handle_inactive(key)

	elif input_state == INPUT_STATES.ACTIVE:
		handle_active(key)
