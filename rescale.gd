extends ColorRect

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