import OpenEXR
import json
import sys, os
import numpy as np

if len(sys.argv) == 2:
    font = sys.argv[1]
    os.system(f"msdf-atlas-gen -charset charset.txt -json atlas.json -imageout atlas.bmp -font \"{font}\" -pxrange 4 -format bmp")

header = {"compression" : OpenEXR.ZIP_COMPRESSION,
          "type" : OpenEXR.scanlineimage}
advance = 0.5859375

def generate_16bit_lut(json_path, output_name="font_lut.exr"):
    with open(json_path, 'r') as f:
        data = json.load(f)

    aw = float(data['atlas']['width'])
    ah = float(data['atlas']['height'])

    dist_range = data["atlas"]["distanceRange"]
    pad = dist_range/2
    metrics = data["metrics"]
    descent = metrics["descender"]
    line_height = metrics["lineHeight"]
    
    # 256x256 image, 16-bit, 4 channels (RGBA)
    # OpenCV uses BGRA order: B=Right, G=Bottom, R=Left, A=Top
    RGBA = np.zeros((512, 256, 4), np.float16)
    channels = {"RGBA" : RGBA}

    for glyph in data['glyphs']:
        # Use 'unicode' or 'id' depending on your JSON structure
        char_id = glyph.get('unicode', glyph.get('id'))
        if char_id > 65535: continue 
        
        y, x = divmod(char_id, 256)
        
        if 'atlasBounds' in glyph and "planeBounds" in glyph:
            b = glyph['atlasBounds']
            # Scale normalized 0.0-1.0 to 16-bit range (0-65535)
            # Store: R=Left, G=Bottom, B=Right, A=Top
            RGBA[y,x][0] = (b['left'] + pad) / aw 
            RGBA[y,x][1] = (b['bottom'] + pad) / ah 
            RGBA[y,x][2] = (b['right'] - pad) / aw 
            RGBA[y,x][3] = (b['top'] - pad) / ah 

            pb = glyph["planeBounds"]
            pb_left =  pb["left"] / advance
            pb_right = pb["right"] / advance

            pb_bottom = (pb["bottom"] - descent) / line_height
            pb_top = (pb["top"] - descent) / line_height
            RGBA[y+256, x] = (pb_left, pb_bottom, pb_right, pb_top)

    with OpenEXR.File(header, channels) as f:
        f.write(output_name)

    print(f"Success: {output_name} saved as 16-bit RGBA exr.")

generate_16bit_lut("atlas.json")