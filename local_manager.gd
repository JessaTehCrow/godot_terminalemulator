extends Node

var terminal: TerminalBuffer3
var line_editor: LineEditor

const prompt:String = "\u001b[44;30m jessa@cowvid \u001b[34;45m🭬\u001b[90m ~ \u001b[35;49m🭬\u001b[0m\n$ "


func cmd_header(args: Array[String]):
	if args.size() == 0:
		terminal.write("\u001b[?r")
		return
	
	var msg = " ".join(args)
	
	var center = msg.length() / 2
	var middle = terminal.window_size.x / 2

	terminal.write("\u001b7")
	terminal.write("\u001b[46;30m\u001b[?2;36r")
	terminal.write("\u001b[" + str(middle - center) +";1H\u001b[2K")
	terminal.write("\u001b[1;30m" + msg)
	terminal.write("\u001b8", true)


func display_colors(args: Array[String]):
	for x in range(8):
		terminal.write("\u001b[4" + str(x) + "m  ")
	
	terminal.print("")

	for x in range(8):
		terminal.write("\u001b[10" + str(x) + "m  ")

	terminal.print("")
	

func help_cmd(args: Array[String]):
	terminal.print("\n\u001b[32;4;1mAvailable commands\u001b[0m")
	for x in commands:
		terminal.print(" \u001b[36;1m-\u001b[0m " + x)


func clear(args):
	terminal.active_buffer.clear_scroll()


func echo(args):
	var msg = " ".join(args)
	for x in ["\\u001b", "\\x1b", "\\e"]:
		msg = msg.replace(x, "\u001b")
	terminal.print(msg)

var commands:Dictionary = {
	"help": help_cmd,
	"header": cmd_header,
	"colors": display_colors,
	"clear": clear,
	"echo": echo
}

func _lineedit_send(message:String):
	var raw = message.split(" ")
	if message != "":
		if raw[0] in commands:
			var err = commands[raw[0]].call(raw.slice(1))
			if err != null:
				await terminal.print("\u001b[31m"+err+"\u001b[0m")
		else:
			await terminal.print("Unknown command: " + raw[0])
	line_editor.set_prompt(prompt)


func _initialized():
	line_editor.set_prompt(prompt)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	terminal = get_parent()
	line_editor = $"../LineEditor"

	line_editor.send_line.connect(_lineedit_send)
	terminal.initialized.connect(_initialized)
