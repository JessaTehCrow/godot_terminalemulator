shader_type canvas_item;

uniform vec2 uv_offset;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

// Background stuff
uniform float background_opacity: hint_range(0.0, 1.0) = 1.0;
uniform float background_blur: hint_range(0.0, 5.0) = 0.0;

// Buffers
uniform sampler2D window_buffer : filter_nearest;
uniform sampler2D font_atlas : filter_linear;
uniform sampler2D font_lut : filter_nearest;
uniform int lutsize = 512;
uniform ivec2 grid_size;


// Cursor stuff
uniform ivec2 selection = ivec2(-1, -1);
uniform ivec2 cursor_pos;
uniform bool cursor_visible = true;
uniform float cursor_blink_speed = 1.0;
uniform bool blink_active = true; // False if blink delay is active; At which point the cursor is always visible
uniform bool blink_enabled = true;


// Color stuff
uniform bool rainbow_enabled = true;
uniform float rainbow_speed = 0.1;

uniform float character_blink_speed = 1;

// Character stuff
uniform float bold_weight = 0.2;
uniform float msdf_pixel_range = 4.0;
uniform int invalid_char_code = 65533;
uniform float font_weight = 1;

uniform float line_thickness = 0.03;


// Attributes (By bit packing)
const int          attr_bold = 1;
const int           attr_dim = 1<<1;
const int        attr_italic = 1<<2;
const int     attr_underline = 1<<3;
const int         attr_blink = 1<<4;
const int      attr_overline = 1<<5;
const int      attr_inverted = 1<<6;
const int        attr_hidden = 1<<7;
const int attr_strikethrough = 1<<8;
const int       attr_rainbow = 1<<9;  // 0 = default; 1 = custom
const int default_background = 1<<10; // 0 = default; 1 = custom

// Color functions
vec4 invert_color(vec4 color) {
    return vec4(1.0 - vec3(color.r, color.g, color.b), color.a);
}


ivec3 int_to_rgb(int value){
    return ivec3(
        value & 255,
        (value >> 8) & 255,
        (value >> 16) & 255
    );
}


vec3 get_rgb_color() {
    float test = fract(TIME * rainbow_speed);
    vec3 rgb = clamp(abs(mod(test * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
    return rgb;
}


void get_bounds(int char_code, out vec4 atlas_bounds, out vec4 plane_bounds) {
    ivec2 lut_pixel = ivec2(char_code % lutsize, char_code / lutsize);
    atlas_bounds = texelFetch(font_lut, lut_pixel, 0);
    plane_bounds = texelFetch(font_lut, lut_pixel + ivec2(0, lutsize), 0);

    if (atlas_bounds.g != 0.0 || char_code <= 32){return;}

    // If character code doesn't exist, or is out of bounds, set as default 'Unknown' character
    lut_pixel = ivec2(invalid_char_code % lutsize, invalid_char_code / lutsize);
    atlas_bounds = texelFetch(font_lut, lut_pixel, 0);
    plane_bounds = texelFetch(font_lut, lut_pixel + ivec2(0, lutsize), 0);
}


// Misc functions
float median(float r, float g, float b) {
    return max(min(r, g), min(max(r, g), b));
}



bool check(int attributes, int to_check) {
    // Check if attribute is enabled
    return (attributes & to_check) == to_check;
}


bool is_selected(ivec2 pos) {
    // Check if x,y cell is currently selected
    if (selection == ivec2(-1, -1)){return false;}
    int current_int = pos.x + (grid_size.x * pos.y);
    return current_int >= selection[0] && current_int <= selection[1];
}

bool is_within_bounds(vec2 cell_uv, vec4 plane_bounds){
    return cell_uv.x < plane_bounds.r || cell_uv.x > plane_bounds.b || 1.0-cell_uv.y < plane_bounds.g || 1.0-cell_uv.y > plane_bounds.a;
}


//  Main shader part
void fragment() {
    // vec2 shifted_uv = UV * uv_offset;
    vec2 shifted_uv = UV * uv_offset;
    vec2 grid_uv = shifted_uv * vec2(grid_size);
    vec2 cell_coord = floor(grid_uv);
    vec2 cell_uv = fract(grid_uv);
    bool out_of_range = shifted_uv.x > 1.0 || shifted_uv.y > 1.0;
    if (out_of_range) {
        cell_coord.x -= mix(0.0, 1.0, floor(shifted_uv.x));
        cell_coord.y -= mix(0.0, 1.0, floor(shifted_uv.y));
    }

    vec4 buf_data = texelFetch(window_buffer, ivec2(cell_coord), 0);

    // Read data from LUT
    int char_id = int(round(buf_data.r));
    vec3 fg_color = vec3(int_to_rgb(int(round(buf_data.g)))) / 255.0;
    vec3 bg_color = vec3(int_to_rgb(int(round(buf_data.b)))) / 255.0;
    int attributes = int(round(buf_data.a));
    float opacity = mix(background_opacity, 1.0, float((attributes & default_background) != 0));

    float is_strikethrough = float((attributes & attr_strikethrough) != 0);
    float is_underline = float((attributes & attr_underline) != 0);
    float is_overline  = float((attributes & attr_overline) != 0);

    if (attributes > 0){
        // Apply some attributes, if applicable
        if (check(attributes, attr_rainbow)) {
            fg_color = get_rgb_color();
        }
        if (check(attributes, attr_blink) && fract(TIME * character_blink_speed) < 0.2 || check(attributes, attr_dim)) {
            fg_color /= 2.0;
        }
        if (check(attributes, attr_italic)) {
            float slant = 0.25;
            cell_uv.x -= (0.5 - cell_uv.y) * slant;
        }
    }

    // Get character bounds from atlas
    vec4 atlas_bounds;
    vec4 plane_bounds;
    get_bounds(char_id, atlas_bounds, plane_bounds);

    // Get UV relative to the actual glyph
    vec2 in_glyph_uv;
    in_glyph_uv.x = (cell_uv.x - plane_bounds.r) / (plane_bounds.b - plane_bounds.r);
    in_glyph_uv.y = (1.0-cell_uv.y - plane_bounds.g) / (plane_bounds.a - plane_bounds.g);

    vec2 atlas_uv;
    atlas_uv.x = mix(atlas_bounds.r, atlas_bounds.b, in_glyph_uv.x);
    atlas_uv.y = mix(1.0-atlas_bounds.g, 1.0-atlas_bounds.a, in_glyph_uv.y);

    // Grid colors
    // if ((int(grid_uv.y) + int(grid_uv.x)) % 2 == 0) {
    //     bg_color = vec3(bg_color.r + 0.1, bg_color.g + 0.1, bg_color.b + 0.1);
    // }
    
    vec3 background = textureLod(SCREEN_TEXTURE, SCREEN_UV, background_blur).rgb;
    if (is_within_bounds(cell_uv, plane_bounds) || check(attributes, attr_hidden) || out_of_range || char_id == 0) {
        COLOR.rgb = mix(background, bg_color, opacity);
    } else {
        // Get sharp text from msdf
        vec3 msdf_sample = texture(font_atlas, atlas_uv).rgb;
        float sig_dist = median(msdf_sample.r, msdf_sample.g, msdf_sample.b) - 0.5 + font_weight;
        if (check(attributes, attr_bold)){
            sig_dist += bold_weight;
        }

        float visibility = clamp(sig_dist * msdf_pixel_range + 0.25, 0.0, 1.0);

        COLOR.rgb = vec3(mix(background, mix(bg_color, fg_color, visibility), mix(opacity, 1.0, visibility)));
    }

    float line_mask = 0.0;
    line_mask += step(0.9 - line_thickness, cell_uv.y) * step(cell_uv.y, 0.9 + line_thickness) * is_underline;
    line_mask += step(0.6 - line_thickness, cell_uv.y) * step(cell_uv.y, 0.6 + line_thickness) * is_strikethrough;
    line_mask += step(0.1 - line_thickness, cell_uv.y) * step(cell_uv.y, 0.1 + line_thickness) * is_overline;
    COLOR = mix(COLOR, vec4(fg_color, 1.0), clamp(line_mask, 0.0, 1.0));

    if (check(attributes, attr_inverted) != is_selected(ivec2(cell_coord))) {
        COLOR = invert_color(COLOR);
    }

    bool is_cursor_cell = ivec2(cell_coord)  == cursor_pos;
    bool do_cursor_blink = fract(TIME * cursor_blink_speed) < 0.5;
    if (is_cursor_cell && cursor_visible && cell_uv.y > 0.75 && (do_cursor_blink || !blink_active || !blink_enabled) && !out_of_range) {
        COLOR = invert_color(COLOR);
        COLOR.w = 1.0;
    }
}