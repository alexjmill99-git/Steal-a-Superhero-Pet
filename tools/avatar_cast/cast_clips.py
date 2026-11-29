"""Key poses for the player avatar's universal cast animations (one per ability key).

Every pet brings its own ability for each key (a beam on one pet, a ground burst or a summon on
another), so these are deliberately GENERIC casting gestures. They never imply a delivery shape
(no slams, sweeps or swings). Keys differ by intensity and rhythm, in step with their juice tier:
  MB1 Quick cast     light, one hand, alternates high and low pushes
  F   Snap point     fast, lean and snap the arm to a point
  R   Command        deliberate, raise the hand overhead and bring it down to point
  E   Charged blast  heavy, gather both hands at the hip and thrust both palms
  Q   Power surge    ultimate, trembling power-up, arms flung wide, braced point
Each release ends with the right hand (the avatar's Hand effect socket) aimed straight ahead at
the target, so whatever the pet casts leaves from the hand along the line the body sells.

build_casts.py turns these into Blender Actions on the R15 armature (AvatarCasts.blend).
The Actions are the source of truth: edit them in Blender's Dope Sheet or Graph Editor,
then run export_casts.py to bake and upload. This file only seeds a fresh build.

Conventions (degrees and studs, offsets from the R15 rest pose):
  Joint = (pitch, yaw, roll) in the PARENT part's Roblox axes, composed yaw * pitch * roll.
    pitch +  arm/thigh raises forward, elbow flexes, torso/head tilts back (looks up)
    yaw   +  turns toward the avatar's left (a right arm swings across the chest)
    roll  +  a hanging limb swings out to the avatar's right; a torso bends to its left
  World arm direction = shoulder angle + torso angle: a forward lean (negative torso pitch)
    needs more shoulder pitch to keep the arm level, and a chest twist adds to the arm's yaw.
  Root = pelvis (pitch, yaw, roll, x, y, z); x right, y up, z back (Roblox axes).
  FootR / FootL = (x, y, z, heel) ankle controller offset in studs and heel lift in degrees;
    the legs follow by IK, so the feet stay planted while the pelvis drops, twists or steps.
  Key time: u = fraction of the nominal wind-up (1 = the release frame) or a = seconds after it.
  flat = True makes an extreme: zero-slope handles (slow in, slow out). Other keys use
    auto-clamped handles and flow through. Unlisted joints return to rest in that key.
  end = True marks where the game starts fading the clip back to locomotion.

Craft notes: compact anticipation, a 2-3 frame release, a long settle (startup/active/recovery);
the pelvis leads and the wrist trails (successive breaking of joints, applied as per-bone key
offsets in build_casts.LEAD_FRAMES); the off hand pulls back as the casting hand drives out; the
head counter-rotates to hold the target; every release overshoots and settles.
"""

# In game the wind-up is time-warped so "Release" lands on each move's server release.
CLIPS = {}

# A: palm pushed out from beside the shoulder.
MB1_A = [
    dict(u=0.6, flat=True, pose=dict(
        Root=(0, -6, 0, 0, -0.08, 0.03), Waist=(2, -10, 0), Neck=(0, 14, 0),
        RShoulder=(-28, 4, 14), RElbow=(118, 0, 0), RWrist=(-18, 0, 0),
        LShoulder=(24, 16, -6), LElbow=(44, 0, 0))),
    dict(u=1, pose=dict(
        Root=(-3, 6, 0, 0, -0.14, -0.06), Waist=(-5, 8, 0), Neck=(3, -12, 0),
        RShoulder=(94, -12, 0), RElbow=(4, 0, 0), RWrist=(-24, 0, 0),
        LShoulder=(-14, 4, -14), LElbow=(64, 0, 0))),
    dict(a=0.06, flat=True, pose=dict(
        Root=(-4, 8, 0, 0, -0.16, -0.08), Waist=(-6, 10, 0), Neck=(4, -15, 0),
        RShoulder=(96, -16, 0), RElbow=(0, 0, 0), RWrist=(-30, 0, 0),
        LShoulder=(-18, 4, -16), LElbow=(68, 0, 0))),
    dict(a=0.22, end=True, pose=dict(
        Root=(-1, 3, 0, 0, -0.06, -0.03), Waist=(-2, 4, 0), Neck=(1, -6, 0),
        RShoulder=(40, -8, 4), RElbow=(30, 0, 0), RWrist=(-8, 0, 0),
        LShoulder=(-4, 2, -6), LElbow=(34, 0, 0))),
    dict(a=0.4, flat=True, pose=dict()),
]

# B: the hand drops to the hip and rises into the push.
MB1_B = [
    dict(u=0.6, flat=True, pose=dict(
        Root=(0, -10, 0, 0, -0.1, 0.03), Waist=(-2, -12, -3), Neck=(0, 18, 0),
        RShoulder=(-20, 10, 22), RElbow=(70, 0, 0), RWrist=(10, 0, 0),
        LShoulder=(30, 14, -8), LElbow=(50, 0, 0))),
    dict(u=1, pose=dict(
        Root=(-2, 6, 0, 0, -0.15, -0.06), Waist=(-4, 8, 2), Neck=(3, -12, 0),
        RShoulder=(84, -10, 4), RElbow=(6, 0, 0), RWrist=(-20, 0, 0),
        LShoulder=(-16, 4, -16), LElbow=(62, 0, 0))),
    dict(a=0.06, flat=True, pose=dict(
        Root=(-2, 9, 0, 0, -0.16, -0.08), Waist=(-4, 11, 2), Neck=(4, -16, 0),
        RShoulder=(104, -14, 2), RElbow=(8, 0, 0), RWrist=(-26, 0, 0),
        LShoulder=(-20, 4, -18), LElbow=(66, 0, 0))),
    dict(a=0.22, end=True, pose=dict(
        Root=(-1, 3, 0, 0, -0.06, -0.03), Waist=(-1, 4, 0), Neck=(1, -6, 0),
        RShoulder=(44, -6, 4), RElbow=(30, 0, 0),
        LShoulder=(-4, 2, -6), LElbow=(34, 0, 0))),
    dict(a=0.4, flat=True, pose=dict()),
]

# MB1 "Quick cast": two light palm pushes in one Action. The game alternates them while MB1 is
# pressed again inside 0.9 s, so held MB1 flows A, B, A, B instead of repeating one motion.
CLIPS["MB1"] = dict(name="Quick cast", windup=0.10, segments=[("A", MB1_A), ("B", MB1_B)])

# F "Snap point": the arm swings back low while the off hand reaches out, then the body leans in
# on a short step and the arm snaps up to a straight point.
CLIPS["F"] = dict(name="Snap point", windup=0.15, segments=[("", [
    dict(u=0.55, flat=True, pose=dict(
        Root=(3, -16, 0, 0, -0.14, 0.14), Waist=(2, -16, 0), Neck=(0, 28, 0),
        RShoulder=(-42, 0, 12), RElbow=(24, 0, 0),
        LShoulder=(48, 30, -4), LElbow=(20, 0, 0),
        FootR=(0.04, 0, 0.12, 0), FootL=(-0.04, 0, -0.18, 0))),
    dict(u=0.8, pose=dict(
        Root=(-2, 0, 0, 0, -0.2, -0.1), Waist=(-2, 0, 0), Neck=(0, 4, 0),
        RShoulder=(36, -6, 6), RElbow=(30, 0, 0),
        LShoulder=(20, 10, -10), LElbow=(40, 0, 0),
        FootR=(0.08, 0.26, -0.3, 0), FootL=(-0.04, 0, -0.06, 8))),
    dict(u=1, pose=dict(
        Root=(-6, 16, 0, 0, -0.24, -0.36), Waist=(-8, 12, 0), Neck=(8, -24, 0),
        RShoulder=(104, -28, 0), RElbow=(0, 0, 0), RWrist=(-6, 0, 0),
        LShoulder=(-36, 6, -20), LElbow=(60, 0, 0),
        FootR=(0.1, 0, -0.62, 0), FootL=(-0.06, 0, 0.24, 18))),
    dict(a=0.07, flat=True, pose=dict(
        Root=(-7, 18, 0, 0, -0.26, -0.4), Waist=(-9, 14, 0), Neck=(9, -27, 0),
        RShoulder=(106, -31, 0), RElbow=(0, 0, 0), RWrist=(-10, 0, 0),
        LShoulder=(-40, 6, -22), LElbow=(64, 0, 0),
        FootR=(0.1, 0, -0.62, 0), FootL=(-0.06, 0, 0.24, 18))),
    dict(a=0.28, pose=dict(
        Root=(-3, 8, 0, 0, -0.12, -0.2), Waist=(-4, 6, 0), Neck=(4, -12, 0),
        RShoulder=(60, -16, 4), RElbow=(24, 0, 0),
        LShoulder=(-12, 2, -8), LElbow=(40, 0, 0),
        FootR=(0.1, 0, -0.5, 0), FootL=(-0.05, 0, 0.16, 8))),
    dict(a=0.42, end=True, pose=dict(
        Root=(0, 2, 0, 0, -0.05, -0.06),
        RShoulder=(18, -4, 2), RElbow=(20, 0, 0), LElbow=(22, 0, 0),
        FootR=(0.06, 0.22, -0.26, 0), FootL=(-0.03, 0, 0.05, 0))),
    dict(a=0.58, flat=True, pose=dict()),
])])

# R "Command": the casting hand rises overhead with the chest lifting and the off fist at the
# heart, then drives down to point at the target and holds the order a beat before settling.
CLIPS["R"] = dict(name="Command", windup=0.28, segments=[("", [
    dict(u=0.6, flat=True, pose=dict(
        Root=(3, -6, 0, 0, 0.02, 0.04), Waist=(6, -8, -4), Neck=(6, 10, 0),
        RShoulder=(165, -10, 10), RElbow=(22, 0, 0), RWrist=(12, 0, 0),
        LShoulder=(30, 30, -6), LElbow=(100, 0, 0),
        FootR=(0.18, 0, 0.04, 6), FootL=(-0.18, 0, -0.04, 0))),
    dict(u=1, pose=dict(
        Root=(-4, 6, 0, 0, -0.22, -0.12), Waist=(-8, 8, 2), Neck=(8, -12, 0),
        RShoulder=(100, -14, 2), RElbow=(2, 0, 0), RWrist=(-10, 0, 0),
        LShoulder=(24, 26, -8), LElbow=(104, 0, 0),
        FootR=(0.18, 0, 0.04, 0), FootL=(-0.18, 0, -0.04, 0))),
    dict(a=0.08, flat=True, pose=dict(
        Root=(-5, 7, 0, 0, -0.26, -0.14), Waist=(-10, 9, 2), Neck=(10, -14, 0),
        RShoulder=(94, -15, 2), RElbow=(0, 0, 0), RWrist=(-14, 0, 0),
        LShoulder=(22, 26, -8), LElbow=(106, 0, 0),
        FootR=(0.18, 0, 0.04, 0), FootL=(-0.18, 0, -0.04, 0))),
    dict(a=0.34, pose=dict(
        Root=(-4, 6, 0, 0, -0.2, -0.12), Waist=(-8, 8, 2), Neck=(8, -12, 0),
        RShoulder=(96, -14, 2), RElbow=(4, 0, 0),
        LShoulder=(20, 22, -8), LElbow=(96, 0, 0),
        FootR=(0.18, 0, 0.04, 0), FootL=(-0.18, 0, -0.04, 0))),
    dict(a=0.54, end=True, pose=dict(
        Root=(-1, 2, 0, 0, -0.07, -0.04), Waist=(-2, 3, 0), Neck=(2, -4, 0),
        RShoulder=(36, -6, 4), RElbow=(24, 0, 0),
        LShoulder=(8, 8, -6), LElbow=(40, 0, 0),
        FootR=(0.08, 0, 0.02, 0), FootL=(-0.08, 0, -0.02, 0))),
    dict(a=0.74, flat=True, pose=dict()),
])])

# E "Charged blast": both hands draw back and cup at the right hip as the body coils and sinks,
# then the hips drive through a step and both palms thrust out together. The release compresses,
# holds while it drifts, and recovers slowly: the heaviest key gets the longest tail.
CLIPS["E"] = dict(name="Charged blast", windup=0.45, segments=[("", [
    dict(u=0.25, pose=dict(
        Root=(0, -10, 0, 0, -0.12, 0.04), Waist=(0, -14, 0), Neck=(0, 18, 0),
        RShoulder=(10, 10, 14), RElbow=(70, 0, 0),
        LShoulder=(40, 40, 0), LElbow=(80, 0, 0))),
    dict(u=0.78, flat=True, pose=dict(
        Root=(2, -26, 0, 0, -0.32, 0.14), Waist=(2, -30, -4), Neck=(2, 44, 0),
        RShoulder=(-24, 18, 20), RElbow=(96, 0, 0), RWrist=(10, 0, 0),
        LShoulder=(34, 62, -4), LElbow=(92, 0, 0), LWrist=(0, 0, 10),
        FootR=(0.12, 0, 0.16, 0), FootL=(-0.12, 0, -0.22, 0))),
    dict(u=1, pose=dict(
        Root=(-6, 4, 0, 0, -0.3, -0.4), Waist=(-10, 6, 0), Neck=(10, -8, 0),
        RShoulder=(100, 8, 0), RElbow=(6, 0, 0), RWrist=(-24, 0, 0),
        LShoulder=(100, -28, 0), LElbow=(6, 0, 0), LWrist=(-24, 0, 0),
        FootR=(0.12, 0, -0.5, 0), FootL=(-0.12, 0, 0.3, 22))),
    dict(a=0.06, flat=True, pose=dict(
        Root=(-7, 5, 0, 0, -0.34, -0.45), Waist=(-12, 7, 0), Neck=(12, -10, 0),
        RShoulder=(102, 8, 0), RElbow=(2, 0, 0), RWrist=(-28, 0, 0),
        LShoulder=(102, -28, 0), LElbow=(2, 0, 0), LWrist=(-28, 0, 0),
        FootR=(0.12, 0, -0.5, 0), FootL=(-0.12, 0, 0.3, 24))),
    dict(a=0.3, pose=dict(
        Root=(-6, 4, 0, 0, -0.3, -0.42), Waist=(-10, 6, 0), Neck=(10, -8, 0),
        RShoulder=(98, 8, 0), RElbow=(8, 0, 0), RWrist=(-20, 0, 0),
        LShoulder=(98, -26, 0), LElbow=(8, 0, 0), LWrist=(-20, 0, 0),
        FootR=(0.12, 0, -0.5, 0), FootL=(-0.12, 0, 0.3, 20))),
    dict(a=0.6, end=True, pose=dict(
        Root=(-2, 1, 0, 0, -0.12, -0.18), Waist=(-4, 2, 0), Neck=(4, -2, 0),
        RShoulder=(40, 4, 4), RElbow=(26, 0, 0),
        LShoulder=(40, -12, -4), LElbow=(26, 0, 0),
        FootR=(0.06, 0.2, -0.28, 0), FootL=(-0.06, 0, 0.12, 6))),
    dict(a=0.86, flat=True, pose=dict()),
])])

# Q "Power surge": fists pull to the hips with elbows back in a low, trembling power-up; the body
# bursts onto its toes with both arms flung wide and high, holds the surge, then plants and points
# with the off hand bracing the casting arm to unleash.
CLIPS["Q"] = dict(name="Power surge", windup=0.45, tremble=(0.45, 1.0, 2.6), segments=[("", [
    dict(u=0.55, flat=True, pose=dict(
        Root=(-4, 0, 0, 0, -0.38, 0.06), Waist=(-12, 0, 0), Neck=(-6, 0, 0),
        RShoulder=(-30, 0, 22), RElbow=(100, 0, 0),
        LShoulder=(-30, 0, -22), LElbow=(100, 0, 0),
        FootR=(0.26, 0, 0, 0), FootL=(-0.26, 0, 0, 0))),
    dict(u=0.86, pose=dict(
        Root=(-6, 0, 0, 0, -0.44, 0.08), Waist=(-16, 0, 0), Neck=(-8, 0, 0),
        RShoulder=(-36, 0, 26), RElbow=(108, 0, 0),
        LShoulder=(-36, 0, -26), LElbow=(108, 0, 0),
        FootR=(0.26, 0, 0, 0), FootL=(-0.26, 0, 0, 0))),
    dict(u=1, pose=dict(
        Root=(2, 0, 0, 0, 0.14, 0), Waist=(7, 0, 0), Neck=(9, 0, 0),
        RShoulder=(26, 0, 132), RElbow=(8, 0, 0), RWrist=(0, 0, 12),
        LShoulder=(26, 0, -132), LElbow=(8, 0, 0), LWrist=(0, 0, -12),
        FootR=(0.26, 0.03, 0, 22), FootL=(-0.26, 0.03, 0, 22))),
    dict(a=0.1, flat=True, pose=dict(
        Root=(3, 0, 0, 0, 0.18, 0), Waist=(9, 0, 0), Neck=(11, 0, 0),
        RShoulder=(24, 0, 146), RElbow=(4, 0, 0),
        LShoulder=(24, 0, -146), LElbow=(4, 0, 0),
        FootR=(0.26, 0.03, 0, 24), FootL=(-0.26, 0.03, 0, 24))),
    dict(a=0.4, pose=dict(
        Root=(2, 0, 0, 0, 0.05, 0), Waist=(6, 0, 0), Neck=(7, 0, 0),
        RShoulder=(26, 0, 134), RElbow=(10, 0, 0),
        LShoulder=(26, 0, -134), LElbow=(10, 0, 0),
        FootR=(0.26, 0, 0, 8), FootL=(-0.26, 0, 0, 8))),
    dict(a=0.66, pose=dict(
        Root=(-5, 14, 0, 0, -0.24, -0.18), Waist=(-7, 16, 0), Neck=(5, -26, 0),
        RShoulder=(102, -30, 0), RElbow=(0, 0, 0), RWrist=(-18, 0, 0),
        LShoulder=(80, -55, 0), LElbow=(40, 0, 0),
        FootR=(0.2, 0, -0.4, 0), FootL=(-0.24, 0, 0.08, 10))),
    dict(a=1.0, flat=True, pose=dict(
        Root=(-4, 12, 0, 0, -0.22, -0.16), Waist=(-6, 14, 0), Neck=(4, -22, 0),
        RShoulder=(100, -26, 0), RElbow=(2, 0, 0), RWrist=(-14, 0, 0),
        LShoulder=(78, -50, 0), LElbow=(42, 0, 0),
        FootR=(0.2, 0, -0.4, 0), FootL=(-0.24, 0, 0.08, 10))),
    dict(a=1.3, end=True, pose=dict(
        Root=(0, 4, 0, 0, -0.07, -0.04), Waist=(-1, 4, 0),
        RShoulder=(28, -6, 0), RElbow=(20, 0, 0),
        LShoulder=(20, -10, -6), LElbow=(30, 0, 0),
        FootR=(0.1, 0.22, -0.2, 0), FootL=(-0.1, 0, 0.03, 0))),
    dict(a=1.5, flat=True, pose=dict()),
])])

# Numeric combat slots (BatCombatController keyboard map) in order.
SLOT_ORDER = ["MB1", "E", "F", "R", "Q"]
