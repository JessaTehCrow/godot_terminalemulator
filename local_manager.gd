extends Node

@export var fonts: Array[TerminalFont]

var terminal: TerminalBuffer3
var line_editor: LineEditor
var raw_events: Array[int]
var trie: Dictionary

const prompt:String = "\u001b[0m\u001b[44;30m blackfeather@devbuild \u001b[34;45m\u001b[90m ~/debug_commands \u001b[35;49m\u001b[0m\n$ "

func menu_input(message:String, options:Array):
    await terminal.print(message)
    await terminal.write('\u001b[?25h')

    var selected = 0
    for x in options.size():
        var option = options[x]
        await terminal.write("\u001b[0K  ")
        if x == selected:
            await terminal.write("\u001b[7m ")
        await terminal.write(str(option) + " \u001b[0m\n", true)

    line_editor.input_state = line_editor.INPUT_STATES.RAW
    while true:
        var result = await line_editor.send_raw
        if result == Key.KEY_UP:
            selected -= 1
        elif result == Key.KEY_DOWN:
            selected += 1
        elif result == Key.KEY_ENTER:
            break
        elif result == Key.KEY_ESCAPE:
            selected = -1
            break
        elif result < 419_000:
            var temp = []
            for i in options.size():
                var option = options[i]
                if str(option).to_lower()[0] == char(result).to_lower():
                    temp.append(i)

            if temp.size() != 1: continue
            selected = temp[0]
            break

        selected = posmod(selected, options.size())
        await terminal.write("\u001b[%dA\r" % options.size())
        for x in options.size():
            var option = options[x]
            await terminal.write("\u001b[0K  ")
            if x == selected:
                await terminal.write("\u001b[7m ")
            await terminal.write(str(option) + " \u001b[0m\n", true)
    
    await terminal.write("\u001b[%dA\r" % options.size())
    for x in options.size():
        var option = options[x]
        await terminal.write("\u001b[0K  ")
        if x == selected:
            await terminal.write("\u001b[42;30m ")
        await terminal.write(str(option) + " \u001b[0m\n", true)
    
    if selected == -1:
        return
    return options[selected]

func print_title(title:String):
    var width = terminal.window_size.x - 1
    var middle = (width/2) - (title.length()/2)
    await terminal.write("\u001b[53m" + " ".repeat(width))
    await terminal.write("\u001b[" + str(middle) + "G" + title + "\u001b[0m\n")

func info(args: Array[String]):
    var width = terminal.window_size.x
    var middle = width/2 - 2
    await terminal.write("\u001b[1;34;4m\u001b[0K")
    await terminal.write("\u001b["+str(middle-3)+"GInfo\n\u001b[0m")
    # await terminal.print("\u001b[1;54;4m  Info  \u001b[0m")
    await terminal.print("Welcome to the Black Feather terminal emulator!")
    await terminal.print("This is a debug build to test out some functions of the terminal, as well as to see what others (like you) think about it.\nAnd if you have any suggestions on what to improve or add, please tell me.\n")
    await terminal.print("All commands used in this demo, are done using ansi and font-available characters. Nothing is done using engine-rendered items\n")
    await terminal.print("Use the \u001b[33mhelp \u001b[0mcommand to see a list of current commands.")
    await terminal.print("\u001b[34;53m\u001b[0K\u001b[0m")
    await terminal.print("\u001b[31;55;3;1;5m!! Reminder: This is a debug build, there will be bugs, please report these !!")

func swap_font(_args: Array[String]):
    # Set shader font stuff
    var new_font = await menu_input("\u001b[33mSelect font:\u001b[0m", fonts)
    if new_font == null:
        return

    await terminal.print("Now using font: \u001b[33m" + new_font.name + "\u001b[0m")
    terminal.material.set_shader_parameter("font_atlas", new_font.atlas)
    terminal.material.set_shader_parameter("font_weight", new_font.weight_offset)
    terminal.material.set_shader_parameter("font_lut", new_font.lookup_table)
    terminal.material.set_shader_parameter("invalid_character_code", new_font.invalid_character_code)

func cmd_header(args: Array[String]):
    if args.size() == 0:
        terminal.print("Cleared header. Use \u001b[33mheader [text]\u001b[0m to set a new header")
        terminal.write("\u001b[?r")
        return
    
    var msg = " ".join(args)
    
    var center = msg.length() / 2
    var middle = terminal.window_size.x / 2
    var window_height = terminal.window_size.y

    await terminal.write("\u001b7")
    await terminal.write("\u001b[46;30m\u001b[?2;%dr" % window_height)
    await terminal.write("\u001b[" + str(middle - center) +";1H\u001b[2K")
    await terminal.write("\u001b[1;30m" + msg)
    await terminal.write("\u001b8", true)


func perf_test(_args: Array[String]):
    var char_count = 1_000_000
    terminal.print("Printing \u001b[33m1 million \u001b[0mcharacters")
    var count_down:int = 3
    while count_down > 0:
        await terminal.write("\rIn " + str(count_down) + " seconds", true)
        count_down -= 1
        await get_tree().create_timer(1).timeout
    var start = Time.get_ticks_msec()
    await terminal.print("a".repeat(char_count))
    # await terminal.print("\u001b[31ma\u001b[33mb".repeat(char_count/4) + "\u001b[0m")
    var end = Time.get_ticks_msec()
    await terminal.print("\n")

    await terminal.print("\u001b[38;5;248mTotal time: \u001b[0m" + str(end-start) + "ms")
    var chars_per_sec = char_count / ((end-start) / 1000.0)
    await terminal.print("\u001b[38;5;248mChar/s: \u001b[0m" + str(chars_per_sec))
    
    await terminal.write("\u001b[38;5;248mPerformance evaluation: \u001b[0m")
    if chars_per_sec > 900_000:
        await terminal.print("\u001b[1;54mPristine")
    elif chars_per_sec > 700_000:
        await terminal.print("\u001b[1;92mExcellent")
    elif chars_per_sec > 500_000:
        await terminal.print("\u001b[1;32mGood")
    elif chars_per_sec > 300_000:
        await terminal.print("\u001b[1;33mOkay")
    elif chars_per_sec > 150_000:
        await terminal.print("\u001b[1;38;5;166mNot great")
    elif chars_per_sec > 75_000:
        await terminal.print("\u001b[1;31mPoor")
    else:
        await terminal.print("\u001b[1;91mHorrendous")
    await terminal.write("\u001b[0m\n")

    var test = await menu_input("\u001b[1;93mSend to server for telementry?\u001b[0m", ["Yes", "No"])
    if test == null:
        await terminal.print("No response, ignoring")
    elif test == "Yes":
        await terminal.print("Not yet implemented, but thank you for the consideration!")


func alt_buffer(_args: Array[String]):
    await terminal.print("\u001b[?47hAlt buffer")
    await get_tree().create_timer(2).timeout
    await terminal.print("\u001b[?1047lNormal buffer")


func display_truecolor(size:int=24):
    var real_size = size/2*2

    for y in range(real_size/2):
        var y_offset = y * 2

        for x in range(real_size):
            var hue = float(x) / float(real_size -1)
            var value = 1.0 - (float(y_offset) / float(real_size))
            var value_2 = 1.0 - (float(y_offset+1) / float(real_size))
            var color1 = Color.from_hsv(hue, 1.0, value)
            var color2 = Color.from_hsv(hue, 1.0, value_2)

            await terminal.write("\u001b[38;2;%d;%d;%dm" % [color1.r8, color1.g8, color1.b8])
            await terminal.write("\u001b[48;2;%d;%d;%dm" % [color2.r8, color2.g8, color2.b8])
            await terminal.write("▀")
        await terminal.write("\u001b[0m\n")


func display_colors(_args: Array[String]):
    await print_title("Base colors")
    # Show the primary 8 colors and their bright versions
    await terminal.write(" ".repeat(3))
    for x in range(16):
        if x %8 == 0 and x != 0:
            terminal.write("\u001b[0m\n" + " ".repeat(3))

        if x >= 8:
            await terminal.write("\u001b[10" + str(x%8) + "m  ")
        else:
            await terminal.write("\u001b[4" + str(x) + "m  ")

    await terminal.print("\u001b[0m\n")

    await print_title("Extended color")

    await terminal.write(" ")
    # Show the 8bit color spectrum
    for y in range(6):
        if (y%3 == 0 and y != 0):
            await terminal.write("\n ")
        
        var y_offset = ((y*2)*6) + (y/3*72)

        for x in range(6*3):
            var x_offset = 16 + x + (x/6*30)
            if (x%6 == 0 and x != 0):
                await terminal.write("\u001b[0m  ")

            var color_index_1 = x_offset + y_offset
            var color_index_2 = x_offset + y_offset + 6
            await terminal.write("\u001b[38;5;" + str(color_index_1) + "m\u001b[48;5;" + str(color_index_2) + "m▀")
        await terminal.write("\u001b[0m\n ")

    # Show the 8 bit greyscale spectrum
    await terminal.print("\u001b[0m")
    for x in range(232, 256):
        await terminal.write("\u001b[38;5;" + str(x) + 'm▀')

    await terminal.print("\u001b[0m")

    await print_title("True color")
    await display_truecolor(24)
    await terminal.print(" ")
    await terminal.print(" \u001b[54m" + "█".repeat(22) + "\u001b[56m")
    await print_title("")
    

func help_cmd(_args: Array[String]):
    await terminal.print("\n\u001b[32;4;1m        Available commands                        \u001b[0m")
    for x in commands:
        await terminal.write("\u001b[32m▎  \u001b[33m" + x + " \t\u001b[90m│\u001b[38;5;247m " + commands[x][0])
        var remainder = 49 - terminal.active_buffer.cursor_position.x
        await terminal.write(" ".repeat(remainder) + "\u001b[32m🭵\n")
    await terminal.print("\u001b[32;53;1m                                                  \u001b[0m")


func clear(_args: Array[String]):
    await terminal.write("\u001b[4J\u001b[5J")

func print_lines(args: Array[String]):
    if args.size() != 1 or not args[0].is_valid_int():
        await terminal.print("Usage: \u001b[33mprint_lines [count:\u001b[34mint\u001b[33m]")
        return

    var lines = args[0].to_int()
    for x in range(lines):
        await terminal.print("---")
        await get_tree().create_timer(0.05).timeout


func echo(args):
    if args.size() == 0:
        await terminal.print("Usage: \u001b[33mecho [text]\u001b[0m")
        await terminal.print("\u001b[38;5;247;3mYou can use ansi using: \u001b[38;5;251m\\e, \\x1b \u001b[38;5;247mor \u001b[38;5;251m\\u001b\u001b[38;5;247m as the escape character")
        return
    var msg = " ".join(args)
    for x in ["\\u001b", "\\x1b", "\\e"]:
        msg = msg.replace(x, "\u001b")
    await terminal.print(msg.c_unescape())

func wait(args: Array[String]):
    if args.size() != 1 or not args[0].is_valid_float():
        await terminal.print("Usage: \u001b[33mwait [time(s):\u001b[34mfloat\u001b[33m]")
        return

    var time = args[0].to_float()
    await get_tree().create_timer(time).timeout

func known_bugs(_args):
    await terminal.write("\u001b[31m")

    await terminal.print("- Some ansi color sequences crash the game lol")
    await terminal.print("- Selected region is visible when scrolling up")

    await terminal.write("\u001b[33m")

    await terminal.print("- Selection is currently not implemented")

    await terminal.write("\u001b[0m")

func progress_bar(args: Array[String]):
    if args.size() != 1 or not args[0].is_valid_float():
        await terminal.print("Usage: \u001b[33mprogress_bar [time(s):\u001b[34mfloat\u001b[33m]")
        return
    
    var time = args[0].to_float()
    var bar_size = 15
    var step_time = time / (bar_size * 7.0)
    var progress = 0

    while progress != 15*7:
        await terminal.write("\r🮇\u001b[90m")
        await terminal.write("█".repeat(progress/7))
        await terminal.write("▎▍▌▋▊▉█"[progress%7])
        await terminal.write(" ".repeat(14 - progress/7))
        await terminal.write("\u001b[0m▎\u001b[0K", true)
        await get_tree().create_timer(step_time).timeout
        progress += 1
    await terminal.print("")

func snake(_args):
    line_editor.input_state = line_editor.INPUT_STATES.RAW
    raw_events.clear()
    await terminal.write("\u001b[?47h\u001b[?25h")
    var end_game = false
    var board_size = terminal.window_size
    board_size.x /= 2

    var points = -1
    var grow = 4
    var body_parts = []

    var head = board_size / 2
    var direction = Vector2i(1, 0)
    var food = head + direction

    while not end_game:
        while raw_events.size() > 0:
            var event = raw_events.pop_front()
            var new_direction: Vector2i
            match event:
                Key.KEY_UP:
                    new_direction = Vector2i(0, -1)
                Key.KEY_DOWN:
                    new_direction = Vector2i(0, 1)
                Key.KEY_RIGHT:
                    new_direction = Vector2i(1, 0)
                Key.KEY_LEFT:
                    new_direction = Vector2i(-1, 0)
                Key.KEY_ESCAPE:
                    end_game = true
                    break
                _:
                    continue
            if new_direction * -1 != direction:
                direction = new_direction
                break

        head += direction
        if head in body_parts or head.x < 0 or head.x >= board_size.x or head.y < 0 or head.y >= board_size.y:
            end_game = true
            break
        if head == food:
            grow += 5
            points += 1
            food = Vector2i(randi_range(0, board_size.x-1), randi_range(0, board_size.y-1))
            await terminal.write("\u001b[%d;%dH\u001b[41m  " % [food.x*2 + 1, food.y + 1])

        body_parts.append(head)
        # Draw head to screen
        await terminal.write("\u001b[%d;%dH\u001b[54m██" % [(head.x * 2) + 1, head.y + 1])

        if grow > 0:
            grow -= 1
        else:
            # Remove last part of tail from screen
            var tail = body_parts.pop_front()
            if tail != food:
                await terminal.write("\u001b[%d;%dH\u001b[0m  " % [(tail.x * 2)+1, tail.y+1])

        terminal.flush_buffer()
        await get_tree().create_timer(0.05).timeout

    await terminal.write("\u001b[?47l")
    await terminal.write("\u001b[31;1mYou fucking died\u001b[0m\n")
    await terminal.write("\u001b[38;5;247mFinal points: \u001b[0m%d" % [points * 100], true)



var commands:Dictionary = {
    "help": ["Prints help", help_cmd],
    "info": ["Show build info", info],
    "header": ["Set terminal header", cmd_header],
    "colors": ["Show available color spectrum", display_colors],
    "clear": ["Clear screen", clear],
    "echo": ["Print text to screen", echo],
    "perf_test": ["Do a quick performance check", perf_test],
    "print_lines": ["Print N amount of lines", print_lines],
    "wait": ["Wait N seconds", wait],
    "alt_buffer": ["Check if alt buffer works", alt_buffer],
    "swap_font": ["Swap to alternative font", swap_font],
    "known_bugs": ["List of known issues", known_bugs],
    "loading_bar": ["Show a progress bar", progress_bar],
    "snake" : ["play snake", snake]
}

func _lineedit_send(message:String):
    terminal.set_blink_delay(0)
    var raw = message.split(" ")
    if message != "":
        if raw[0] in commands:
            var err = await commands[raw[0]][1].call(raw.slice(1))
            if err != null:
                await terminal.print("\u001b[31m"+err+"\u001b[0m")
        else:
            await terminal.print("Unknown command: " + raw[0])

    line_editor.input_state = line_editor.INPUT_STATES.INACTIVE
    await terminal.write("\u001b[?25l")
    line_editor.set_prompt(prompt, trie)


func _initialized():
    await info([])
    line_editor.set_prompt(prompt, trie)

func _sigint():
    await terminal.print("\u001b[31mSigint received; Non functioning for now\u001b[0m")
    if line_editor.input_state == line_editor.INPUT_STATES.ACTIVE:
        line_editor.set_prompt(prompt)

func raw_data(keycode:int):
    raw_events.append(keycode)

func resized():
    terminal.rescale()

func build_trie():
    var result:Dictionary = {}
    for command in commands.keys():
        var temp = result
        for c in command:
            if c in temp:
                temp = temp[c]
            else:
                temp[c] = {}
                temp = temp[c]
        temp["_meta"] = {
            "type": "command"
        }
    trie = result


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
    get_tree().root.size_changed.connect(resized)

    terminal = get_parent()
    line_editor = $"../LineEditor"

    line_editor.send_line.connect(_lineedit_send)
    terminal.initialized.connect(_initialized)
    line_editor.sigint.connect(_sigint)
    line_editor.send_raw.connect(raw_data)
    build_trie()