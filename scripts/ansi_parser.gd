extends RefCounted
class_name AnsiParser

enum ANSI_STATES { GROUND, ESCAPE, CSI_ENTRTY, CSI_PARAM, CSI_IGNORE, OSC_IGNORE, OSC_PARAM, OSC_STRING, OSC_ESC }
const colors_8bit = [0, 95, 135, 175, 215, 255]

var state: ANSI_STATES = ANSI_STATES.GROUND
var params: Array[int]
var current_param: String
var private_marker: String
var osc_buffer: String    
var osc_mode: String
var renderer: TerminalBuffer3

func _init(buffer: TerminalBuffer3):
    params = []
    current_param = ""
    private_marker = ""
    osc_buffer = ""
    renderer = buffer


# Utility
func _get_arg(args:Array[int], index:int, default:int):
    if args.size() <= index:
        return default
    return args[index]


# Handlers
func _set_attribute(index:int):
    # set Attribute
    var cursor = renderer.cursor
    if index == 0:
        cursor.reset()
        return

    var is_custom = index in cursor.custom_attributes
    if index >= 30 and not is_custom: return
    if index in [6, 26]: index -= 1  # Set fast/slow blink to same index

    var new_state:bool = (index < 20) or (index in cursor.custom_attributes_on)
    if is_custom:
        cursor.set_attribute(cursor.custom_attributes[index], new_state)
    else:
        cursor.set_attribute(index-1, new_state)

func _set_index_color(index:int):
    # CSI[{index}m - Set predefined color
    if index < 30 and index > 49 and index < 90 and index > 97 and index < 100 and index > 107:
        return
    
    var color_id:int = index % 10
    var is_bright:bool = index >= 90
    var is_background:bool = (index >= 40 and index <= 49) or index >= 100
    var color:Color = renderer.terminal_settings.colors[color_id]
    if is_bright:
        color = renderer.terminal_settings.bright_colors[color_id]
    
    if is_background:
        renderer.cursor.set_background(color)
    else:
        renderer.cursor.set_foreground(color)

func _get_8bit_color(index:int) -> Color:
    # CSI[38;5;index - Set 8 bit color
    if index < 16:
        var is_bright = index > 7
        if is_bright:
            return renderer.terminal_settings.bright_colors[index - 8]
        else:
            return renderer.terminal_settings.colors[index]
    elif index < 232:
        index -= 16
        var red:int = colors_8bit[index/36]
        var green:int = colors_8bit[(index/6)%6]
        var blue:int = colors_8bit[index % 6]
        return Color(red / 255.0, green / 255.0, blue / 255.0)
    else:
        index = index - 232
        var shade = 8 + (index*10)
        return Color(shade / 255.0, shade / 255.0, shade / 255.0)

func _set_ansi_color(args:Array[int]):
    var arg_count = args.size()
    if arg_count == 0: return
    
    var i:int = 0
    while i < args.size():
        var x = args[i]
        
        if x == 38 or x == 48:
            # Extended color logic
            if i + 2 < args.size():
                var mode = args[i + 1]
                var color: Color
                if mode == 5: # 8 bit color
                    color = _get_8bit_color(args[i + 2])
                    i += 1
                elif mode == 2 and i + 4 < args.size(): # TrueColor
                    color = Color(args[i+2]/255.0, args[i+3]/255.0, args[i+4]/255.0)
                    i += 3

                i += 1
                if x == 38: renderer.cursor.set_foreground(color)
                else: renderer.cursor.set_background(color)
        elif x == 39:
            renderer.cursor.reset_foreground()
        elif x == 49:
            renderer.cursor.reset_background()
        elif x < 30 or x in renderer.cursor.custom_attributes:
            _set_attribute(x)
        else:
            _set_index_color(x)
        i += 1


func _parse_DEC(args:Array[int], target:bool):
    match args[0]:
        7: renderer.active_buffer.auto_wrap = target # Set autowrap
        25: renderer.set_cursor_visibility(not target)   # Set cursor invisible
        47, 1047:                                    # Swap from/to alt-buffer
            # Clear alt buffer on exit
            if not target:
                renderer.active_buffer.hard_reset()    
            renderer.swap_buffer(target)             
        1000: renderer.report_mouse = target         # Report mouse clicks
        # 1048: renderer.active_buffer.save_cursor()   # Save cursor
        # 1049: renderer.swap_buffer(target)           # Swap to alt buffer
        1006: renderer.mouse_mode = renderer.MOUSE_REPORT_MODE.CELL  # Set mouse report to cells
        1016: renderer.mouse_mode = renderer.MOUSE_REPORT_MODE.PIXEL # Set mouse report to pixels
        1004: renderer.send_focus = target                           # Report focus
    
    if args[0] == 1048: # Save / Restore cursor
        if target:
            renderer.active_buffer.save_cursor()
        else:
            renderer.active_buffer.restore_cursor()
    
    elif args[0] == 1049: # Swap buffer
        renderer.swap_buffer(target)
        if target:
            renderer.active_buffer.clear_all()

func _csi(command: String, args: Array[int], private: String):
    var arg_count:int = args.size()
    var buffer := renderer.active_buffer
    if command == "m" and private == "":
        _set_ansi_color(args)

    elif command == "p" and "!" in private:
        renderer.soft_reset()

    elif command in "lh" and private == '?' and arg_count == 1:
        _parse_DEC(args, command == 'h')

    elif arg_count == 0 and command in "su" and private == "":
        match command:
            "s": renderer.active_buffer.save_cursor()    # SCORC - Save cursor
            "u": renderer.active_buffer.restore_cursor() # SCORC - Restore cursor

    if arg_count == 1 and command in "JK" and private == "":
        var arg = _get_arg(args, 0, 0)
        match command:
            "J": 
                match arg:
                    0: buffer.clear_rest_of_screen()  # ED - Clear everyhing past cursor
                    1: buffer.clear_begin_of_screen() # ED - Clear everything up to cursor
                    2: buffer.clear_screen()          # ED - Clear entire screen
                    3: buffer.clear_all()             # ED - Clear screen and scrollback
                    4: buffer.clear_scroll_region()   # ED - Clear scroll region and leave headers in tact
                    5: buffer.clear_history()         # ED - Clear scrollback
            "K":
                match arg:
                    0: buffer.clear_rest_of_line()   # EL - Clear line past cursor
                    1: buffer.clear_begin_of_line()  # EL - Clear line up to cursor
                    2: buffer.clear_line()           # EL - Clear entire line

    elif arg_count <= 1 and command in "@ABCDEFGHILMPSTXZdrf" and private == "":
        match command:
            "@": buffer.insert_empty_chars(_get_arg(args, 0, 1))   # ICH - Insert characters
            "A": buffer.move_cursor(0, -_get_arg(args, 0, 1))      # CUP - Move cursor up (Respect scroll region)
            "B", 'e': buffer.move_cursor(0, _get_arg(args, 0, 1))  # CUD - Move cursor down (Respect scroll region)
            "C", "a": buffer.move_cursor(_get_arg(args, 0, 1), 0)  # CUF - Move cursor right (No wrap)
            "D": buffer.move_cursor(-_get_arg(args, 0, 1), 0)      # CUB - Move cursor left (No wrap)
            "E": buffer.next_line(true, _get_arg(args, 0, 1))      # CNL - Cursor next line (Scroll if needed)
            "F": buffer.reverse_index(true, _get_arg(args, 0, 1))  # CPL - Cursor previous line (Scroll if needed)
            "G", "`": buffer.set_cursor_x(_get_arg(args, 0, 0))    # CHA - Set cursor X position (Clamp to screen)
            "H", "f": buffer.set_cursor(_get_arg(args, 0, 1)-1, 1)   # CUP - Set cursor X,Y position (Clamp to screen)
            "I": buffer.tab(_get_arg(args, 0, 1))                  # CHT - Move cursor to next tab (Clamp to screen)
            "L": buffer.insert_empty_lines(_get_arg(args, 0, 1))   # IL  - Insert empty lines at cursor (Scrolled data is gone)
            "M": buffer.delete_lines(_get_arg(args, 0, 1))         # DL  - Delete lines from cursor 
            "P": buffer.delete_chars(_get_arg(args, 0, 1))         # DCH - Delete characters from cursor (Characters are scrolled left)
            "S": buffer.scroll_up(_get_arg(args, 0, 1))            # SU  - Scroll up (Text gooes up)
            "T": buffer.scroll_down(true, _get_arg(args, 0, 1))          # SD  - Scroll down (Text goes down. Scrolled lines are gone)
            "X": buffer.erase(_get_arg(args, 0, 1))                # ECH - Deletes character from cursor to right (Does not scroll data)
            "Z": buffer.back_tab(_get_arg(args, 0,1))              # CBT - Moves cursor to last tab location
            "d": buffer.set_cursor_y(_get_arg(args,0,0))           # VPA - Move cursor to Y position (Clamp to screen)
            "r": buffer.set_scroll_region(_get_arg(args,0,0), buffer.viewport_size.y) # DECSTMB - Set scroll region to from line x to line y exclusive
    
    elif arg_count <= 2 and command in "r" and private == "?":
        match command:
            "r": buffer.set_scroll_region(_get_arg(args,0,1), _get_arg(args, 1, buffer.viewport_size.y)) # DECSTMB - Set scroll region to from line x to line y exclusive

    elif arg_count <= 2 and command in "Hf" and private == "":
        match command:
            "H", "f": buffer.set_cursor(_get_arg(args, 0, 1)-1, _get_arg(args, 1, 1)-1) # CUP - Set cursor X,Y position (Clamp to screen)

func _osc(command:int, data: String):
    match command:
        2: renderer.set_title(data)

func _execute_control(character: int):
    var buffer = renderer.active_buffer
    match character:
        8: ## Backspace
            buffer.move_cursor(-1)
            buffer.set_code(0)
        
        10: ## Newline
            buffer.next_line()
        
        13: ## Carriage return
            buffer.set_cursor(0, buffer.cursor_position.y)
        
        9: ## Tab
            buffer.tab()
        
        7: ## Bell / notification
            renderer.bell.emit()

func _esc(character: String):
    match character:
        "7": renderer.active_buffer.save_cursor()    # Save cursor
        "8": renderer.active_buffer.restore_cursor() # Restore cursor
        "D": renderer.active_buffer.next_line(false) # Move cursor down without resetting
        "M": renderer.active_buffer.reverse_index(false, 1, true)  # 
        "E": renderer.active_buffer.next_line()      # 
        "c": renderer.hard_reset()


# Parser
func _process_char(code: int):    
    match state:
        ANSI_STATES.GROUND:
            if code == 27: # ESC 
                state = ANSI_STATES.ESCAPE
            elif code < 0x20: 
                _execute_control(code)
            else: 
                renderer.active_buffer.write_codes([code])
        
        ANSI_STATES.ESCAPE:
            var character := char(code)
            match character:
                "[": 
                    state = ANSI_STATES.CSI_ENTRTY
                    params = []; current_param = ""; private_marker = ""
                "]": 
                    state = ANSI_STATES.OSC_PARAM
                    osc_buffer = ""; osc_mode = ""
                "7", "8", "D", "M", "E", "c": # 2-byte sequences
                    _esc(character)
                    state = ANSI_STATES.GROUND
                _: 
                    state = ANSI_STATES.GROUND

        ANSI_STATES.CSI_ENTRTY:
            var character := char(code)
            if code >= 0x30 and code <= 0x39: # Digits
                current_param += character
                state = ANSI_STATES.CSI_PARAM
            elif code == 0x3B: # Semicolon
                params.append(0)
                state = ANSI_STATES.CSI_PARAM
            elif code >= 0x3C and code <= 0x3F or code == 33: # Markers < = > ? !
                private_marker += character
            elif code >= 0x40 and code <= 0x7E: # Final Byte
                _csi(character, [], private_marker)
                state = ANSI_STATES.GROUND
            else:
                state = ANSI_STATES.CSI_IGNORE

        ANSI_STATES.CSI_PARAM:
            var character := char(code)
            if code >= 0x30 and code <= 0x39: # Digits
                current_param += character

            elif code == 0x3B or code == 0x3A: # ; or :
                if current_param != "":
                    params.append(int(current_param))
                    current_param = ""
                else:
                    params.append(0)

            elif code >= 0x40 and code <= 0x7E: # Final Byte
                if current_param != "":
                    params.append(int(current_param))
                else:
                    params.append(0)
                _csi(character, params, private_marker)
                state = ANSI_STATES.GROUND

            else:
                state = ANSI_STATES.CSI_IGNORE

        ANSI_STATES.CSI_IGNORE:
            if code >= 0x40 and code <= 0x7E: # Final Byte
                state = ANSI_STATES.GROUND

        ANSI_STATES.OSC_IGNORE:
            var character := char(code)
            if character == "\u0007":
                state = ANSI_STATES.GROUND
            elif character == "\u001b":
                osc_mode = character
            elif osc_mode == "\u001b" and character == "\\":
                state = ANSI_STATES.GROUND
            else:
                osc_mode = ""
        
        ANSI_STATES.OSC_PARAM:
            var character := char(code)
            if character == ";":
                if osc_mode == "": 
                    state = ANSI_STATES.OSC_IGNORE
                else:
                    state = ANSI_STATES.OSC_STRING
            elif code >= 0x30 and code <= 0x39:
                osc_mode += character

        ANSI_STATES.OSC_STRING:
            var character := char(code)
            if character == "\u0007":
                _osc(int(osc_mode), osc_buffer)
                state = ANSI_STATES.GROUND
            elif character == "\u001b":
                state = ANSI_STATES.OSC_ESC
            else:
                osc_buffer += character

        ANSI_STATES.OSC_ESC:
            var character := char(code)
            if character == "\\":
                _osc(int(osc_mode), osc_buffer)
                state = ANSI_STATES.GROUND
            else:
                osc_buffer += "\u001b" + character
                state = ANSI_STATES.OSC_STRING
