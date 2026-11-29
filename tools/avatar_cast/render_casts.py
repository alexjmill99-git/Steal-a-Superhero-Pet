"""Review renders for AvatarCasts.blend: per-clip contact sheets and 60 fps MP4 previews.

  "$B" -b tools/avatar_cast/AvatarCasts.blend --python tools/avatar_cast/render_casts.py -- \
      --dir D:/Roblox/SuperheroPets/avatar-cast-review [--clips MB1,E] [--no-video] [--no-sheet]

Sheets: one column per listed frame, the 3/4 front camera on top and the side camera below.
"""
import os
import sys

import bpy
import numpy as np

# Frames worth seeing for each clip (anticipation, release, follow-through, settle).
SHEET_FRAMES = {
    "MB1": [4, 6, 10, 19, 37, 39, 43, 52],
    "E": [7, 21, 27, 31, 45, 63],
    "F": [5, 7, 9, 13, 26, 34],
    "R": [10, 17, 22, 37, 49],
    "Q": [15, 23, 27, 33, 51, 67, 87, 105],
}
CELL = 300


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"dir": "D:/Roblox/SuperheroPets/avatar-cast-review", "clips": None, "video": True, "sheet": True}
    for i, a in enumerate(argv):
        if a == "--dir":
            out["dir"] = argv[i + 1]
        elif a == "--clips":
            out["clips"] = argv[i + 1].split(",")
        elif a == "--no-video":
            out["video"] = False
        elif a == "--no-sheet":
            out["sheet"] = False
    return out


def read_pixels(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)


def write_pixels(path, arr):
    h, w = arr.shape[:2]
    img = bpy.data.images.new("sheet", w, h, alpha=True)
    img.pixels.foreach_set(arr.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def render_still(scene, camera, frame, path):
    scene.camera = camera
    scene.frame_set(frame)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def set_still_output(scene):
    settings = scene.render.image_settings
    if hasattr(settings, "media_type"):
        settings.media_type = "IMAGE"
    settings.file_format = "PNG"


def set_video_output(scene):
    settings = scene.render.image_settings
    if hasattr(settings, "media_type"):
        settings.media_type = "VIDEO"
    settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "HIGH"


def main():
    opts = args()
    os.makedirs(opts["dir"], exist_ok=True)
    scene = bpy.context.scene
    arm = bpy.data.objects["AvatarRig"]
    cams = {"Cam34": bpy.data.objects["Cam34"], "CamSide": bpy.data.objects["CamSide"]}
    clips = opts["clips"] or list(SHEET_FRAMES)
    for key in clips:
        action = bpy.data.actions["Cast_" + key]
        arm.animation_data.action = action
        stop = int(action.frame_range[1])
        if opts["sheet"]:
            set_still_output(scene)
            scene.render.resolution_x = scene.render.resolution_y = CELL
            frames = SHEET_FRAMES[key]
            sheet = np.ones((CELL * 2, CELL * len(frames), 4), dtype=np.float32)
            for c, frame in enumerate(frames):
                for r, cam in enumerate(("Cam34", "CamSide")):
                    path = os.path.join(opts["dir"], f"_cell_{key}_{frame}_{cam}.png")
                    render_still(scene, cams[cam], frame, path)
                    # Blender rows start at the bottom: the 3/4 view goes in the top band.
                    band = 1 - r
                    sheet[band * CELL:(band + 1) * CELL, c * CELL:(c + 1) * CELL] = read_pixels(path)
                    os.remove(path)
            out = os.path.join(opts["dir"], f"sheet_{key}.png")
            write_pixels(out, sheet)
            print("sheet", out)
        if opts["video"]:
            set_video_output(scene)
            scene.render.resolution_x = scene.render.resolution_y = 540
            scene.camera = cams["Cam34"]
            scene.frame_start, scene.frame_end = 0, stop + 12
            scene.render.filepath = os.path.join(opts["dir"], f"preview_{key}.mp4")
            bpy.ops.render.render(animation=True)
            print("video", scene.render.filepath)


if __name__ == "__main__":
    main()
