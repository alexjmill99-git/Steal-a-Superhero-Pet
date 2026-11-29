"""Render the saved Echowing Niagara System in the editor at fixed simulation ages.

Set ECHOWING_CAPTURE_DIR to an empty take directory. Run with -ExecutePythonScript
and a hardware RHI. The RGBA frames are inputs for tools/bake_vfx_flipbook.py.
"""

import os
from pathlib import Path
import struct
import traceback
import zlib

import unreal


CELL = 256
FRAMES = 16
INTERVAL = 0.01
SYSTEM = "/Game/PetVFX/Echowing/NS_EchowingHitBurst"


def chunk(name, content):
    return struct.pack(">I", len(content)) + name + content + struct.pack(">I", zlib.crc32(name + content))


def to_srgb(value):
    value = max(0, min(value, 1))
    return round(255 * (12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055))


def write_capture(world, target, path):
    samples = unreal.RenderingLibrary.read_render_target_raw(world, target, False)
    if samples is None or len(samples) != CELL * CELL:
        raise RuntimeError("GPU readback did not return the complete frame")
    rows = bytearray()
    visible = 0
    for index, pixel in enumerate(samples):
        if index % CELL == 0:
            rows.append(0)  # PNG scanline filter
        # SCS_SceneColorHDR returns a linear premultiplied color and inverse opacity.
        r, g, b, inverse_opacity = pixel.r, pixel.g, pixel.b, pixel.a
        alpha = max(0.0, min(1.0, 1.0 - inverse_opacity))
        if alpha < 0.5 / 255.0:
            rows.extend((0, 0, 0, 0))
        else:
            visible += 1
            rows.extend((to_srgb(r / alpha), to_srgb(g / alpha), to_srgb(b / alpha), round(255 * alpha)))
    header = struct.pack(">IIBBBBB", CELL, CELL, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
    return visible


def capture_frames(output, manual_step=False, render_wait=4):
    system = unreal.EditorAssetLibrary.load_asset(SYSTEM)
    if not system:
        raise RuntimeError(f"Could not open {SYSTEM}")
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    # Isolate both actors from the editor floor and keep them out of saved maps.
    center = unreal.Vector(0, 0, 20000)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, center, transient=True)
    camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-160, 0, 20000), transient=True)
    try:
        component = actor.get_component_by_class(unreal.NiagaraComponent)
        component.set_force_solo(True)
        component.set_asset(system)
        component.set_age_update_mode(unreal.NiagaraAgeUpdateMode.DESIRED_AGE)
        component.set_seek_delta(0.0025)
        component.set_can_render_while_seeking(True)
        component.set_desired_age(0)
        component.activate(True)
        if manual_step:
            component.set_age_update_mode(unreal.NiagaraAgeUpdateMode.TICK_DELTA_TIME)
            component.set_paused(True)
        capture = camera.get_component_by_class(unreal.SceneCaptureComponent2D)
        capture.set_editor_property("capture_every_frame", False)
        capture.set_editor_property("capture_on_movement", False)
        capture.set_editor_property("projection_type", unreal.CameraProjectionMode.ORTHOGRAPHIC)
        capture.set_editor_property("ortho_width", 107.0)
        capture.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_SCENE_COLOR_HDR)
        capture.set_editor_property("primitive_render_mode", unreal.SceneCapturePrimitiveRenderMode.PRM_USE_SHOW_ONLY_LIST)
        capture.show_only_actor_components(actor)
        target = unreal.RenderingLibrary.create_render_target2d(world, CELL, CELL, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
        capture.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(8):
            yield
        for frame in range(FRAMES):
            age = 0.005 + frame * INTERVAL
            if manual_step:
                component.set_paused(False)
                component.advance_simulation(2 if frame == 0 else 4, 0.0025)
                component.set_paused(True)
            else:
                component.set_desired_age(age)
            # Give the editor world time to seek, publish its particle data and
            # refresh the scene proxy before issuing the offscreen draw.
            for _ in range(render_wait):
                yield
            capture.capture_scene()
            yield
            count = write_capture(world, target, output / f"contact_{frame:02}.png")
            unreal.log(f"ECHOWING_FRAME {frame} age={age:.4f} visible={count}")
            if frame == 4 and count < 12:
                raise RuntimeError("The contact has no visible pixels at its expected peak")
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


class EditorTake:
    """Slow tasks may pump Slate and reenter a post-tick callback."""

    def __init__(self, output):
        self.frames = capture_frames(output)

    def __next__(self):
        if not self.frames.gi_running:
            return next(self.frames)


def take(output):
    return EditorTake(output)


def start():
    output = Path(os.environ["ECHOWING_CAPTURE_DIR"])
    output.mkdir(parents=True, exist_ok=True)
    if any(output.glob("contact_*.png")):
        raise RuntimeError(f"Choose a new take directory: {output}")
    sequence = take(output)
    def tick(_dt):
        try:
            next(sequence)
            return
        except StopIteration:
            unreal.log("ECHOWING_CAPTURE_COMPLETE")
        except Exception:
            unreal.log_error(traceback.format_exc())
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


if __name__ == "__main__":
    start()
