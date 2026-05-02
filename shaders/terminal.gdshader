shader_type canvas_item;

// Buffers
uniform sampler2D terminal_buffer : filter_nearest;
uniform sampler2D font_atlas : filter_linear; 
uniform sampler2D font_lut : filter_nearest;
uniform int lutsize = 512;
uniform int scroll = 0;
uniform ivec2 grid_size; 


// Cursor stuff
uniform ivec2 selection = ivec2(-1, -1);
uniform ivec2 cursor_pos;
uniform bool cursor_visible = true;
uniform float cursor_blink_speed = 1.0;


// Color stuff
uniform bool rainbow_enabled = true;
uniform float rainbow_speed = 0.1;
uniform float background_opacity = 1.0;

uniform bool blink_enabled = true;
uniform float character_blink_speed = 0.5;

// Character stuff
uniform float bold_weight = 0.2;
uniform float msdf_pixel_range = 4.0;
uniform int invalid_char_code = 65533;

uniform float line_thickness = 0.03;


// Attributes (By bit packing)
const int        attr_hidden = 1;
const int      attr_inverted = 1<<1;
const int        attr_italic = 1<<2;
const int attr_strikethrough = 1<<3;
const int     attr_underline = 1<<4;
const int          attr_bold = 1<<5;
const int         attr_blink = 1<<6;
const int      attr_overline = 1<<7;
const int       attr_rainbow = 1<<8;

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

    if (char_code <= (lutsize*lutsize) && atlas_bounds != vec4(0,0,0,0) && plane_bounds != vec4(0,0,0,0) || char_code <= 32){return;}
    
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
    vec2 grid_uv = UV * vec2(grid_size);
    vec2 cell_index = floor(grid_uv);
    vec2 cell_uv = fract(grid_uv);

    ivec2 buf_coord = ivec2(
        int(cell_index.x),
        int(cell_index.y) + scroll
    );
    vec4 buf_data = texelFetch(terminal_buffer, buf_coord, 0);
    
    // Read data from LUT 
    int char_id = int(round(buf_data.r));
    vec3 fg_color = vec3(int_to_rgb(int(round(buf_data.g)))) / 255.0;
    vec3 bg_color = vec3(int_to_rgb(int(round(buf_data.b)))) / 255.0;
    int attributes = int(round(buf_data.a));

    // Apply some attributes, if applicable
    if (check(attributes, attr_rainbow)) {
        fg_color = get_rgb_color();
    }
    if (check(attributes, attr_blink) && fract(TIME * character_blink_speed) < 0.2) {
        fg_color /= 2.0;
    }
    if (check(attributes, attr_italic)) {
        float slant = 0.25;
        cell_uv.x -= (0.5 - cell_uv.y) * slant;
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
    
    if (is_within_bounds(cell_uv, plane_bounds) || check(attributes, attr_hidden)) {
        COLOR = vec4(bg_color, background_opacity);
    } else {
        // Get sharp text from msdf
        vec3 msdf_sample = texture(font_atlas, atlas_uv).rgb;
        float sig_dist = median(msdf_sample.r, msdf_sample.g, msdf_sample.b) - 0.48;
        if (check(attributes, attr_bold)){
            sig_dist += bold_weight;
        }
        
        float opacity = clamp(sig_dist * msdf_pixel_range + 0.5, 0.0, 1.0);
        
        COLOR = vec4(mix(bg_color, fg_color, opacity), background_opacity);
    }

    // Check some more attributes + some magic numbers for the lines
    if (check(attributes, attr_underline) && cell_uv.y > (0.9-line_thickness) && cell_uv.y < (0.9+line_thickness)) {
        COLOR = vec4(fg_color, background_opacity);
    }
    if (check(attributes, attr_strikethrough) && cell_uv.y > (0.5-line_thickness) && cell_uv.y < (0.5+line_thickness)) {
        COLOR = vec4(fg_color, background_opacity);
    }
    if (check(attributes, attr_overline) && cell_uv.y > (0.1-line_thickness) && cell_uv.y < (0.1+line_thickness)){
        COLOR = vec4(fg_color, background_opacity);
    }
    if (check(attributes, attr_inverted) != is_selected(buf_coord)) {
        COLOR = invert_color(COLOR);
    }

    bool is_cursor_cell = ivec2(buf_coord)  == cursor_pos;
    bool is_blink = fract(TIME * cursor_blink_speed) < 0.5;
    if (is_cursor_cell && cursor_visible && cell_uv.y > 0.75 && is_blink) {
        COLOR = invert_color(COLOR);
    }
    //COLOR = vec4(float(attributes & attr_inverted), 0.0,background_opacity);
}