--!strict
-- Procedural R15 animation for streamed-in enemy actors (tag `BatEnemy`). No animation assets:
-- drive the full joint chain from the server state. Legacy staged models retain six-joint playback.
-- (EnemyState/EnemyStateAt) and the active cast (EnemyCastMove → Roster.Moves[key].pose, timed by
-- EnemyCastLockAt / EnemyCastImpactAt / EnemyCastEndAt on the server clock). The leading limb
-- crosses the release beat at speed and reaches extension just after it. Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Roster = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Enemies"):WaitForChild("Roster"))
local Settings = require(script.Parent.Parent.feedback.Settings)
local Marshal = require(script.Parent:WaitForChild("MarshalDrive"))
local Regent = require(script.Parent:WaitForChild("RegentDrive"))
local Drives = {
	RimeAstronomer = require(script.Parent:WaitForChild("RimeDrive")),
	FurnaceWarden = require(script.Parent:WaitForChild("ForgeDrive")),
	PurgeOverseer = require(script.Parent:WaitForChild("PurgeDrive")),
	GildedConductor = require(script.Parent:WaitForChild("ConductorDrive")),
	ButtressColossus = require(script.Parent:WaitForChild("SpanDrive")),
	MeridianSeer = require(script.Parent:WaitForChild("SeerDrive")),
	SpireSealkeeper = require(script.Parent:WaitForChild("SealDrive")),
}

local EnemyAnimator = {}

-- ── Pose parameters ──────────────────────────────────────────────────────────────────────────────
-- One pose is a flat vector. Lead side is Right; a Left-lead rig is mirrored.
--   y, f        root drop/rise and forward offset (studs at mob scale)
--   lean, yaw, roll   torso pitch (+ forward), turn (+ left, brings the right shoulder forward), tilt (+ left)
--   nP, nY      neck pitch (+ down) and turn (+ left)
--   rP, rO, rT  right arm pitch (+ forward/up), abduction (+ outward), twist
--   lP, lO, lT  left arm, same signs
--   rhP, rhO, lhP, lhO   hips: pitch (+ forward, relative to world vertical while planted), abduction
local FIELDS = { "y", "f", "lean", "yaw", "roll", "nP", "nY", "rP", "rO", "rT", "lP", "lO", "lT", "rhP", "rhO", "lhP", "lhO" }
-- Secondary articulation is filtered and frozen with the rest of the pose.
local RE, LE, RW, LW, RK, RA, COIL = 18, 19, 20, 21, 22, 24, 26
local N = COIL
local INDEX: { [string]: number } = {}
for i, name in FIELDS do
	INDEX[name] = i
end
local Y, F, LEAN, YAW, ROLL, NP, NY = 1, 2, 3, 4, 5, 6, 7

-- Ability overhaul (package 5): an optional reaction overlay set by EnemyReaction. It runs only while
-- ReplicatedStorage.AbilityOverhaul is true; otherwise this module behaves exactly as before.
EnemyAnimator.PoseIndex = INDEX
local reaction: any = nil
local reducedMotion = false
function EnemyAnimator.SetReaction(provider: any)
	reaction = provider
end
local RP, RO, RT, LP, LO, LT, RHP, RHO, LHP, LHO = 8, 9, 10, 11, 12, 13, 14, 15, 16, 17

type Pose = { number }

local function P(t: { [string]: number }): Pose
	local out = table.create(N, 0)
	for k, v in t do
		local i = INDEX[k]
		assert(i, "EnemyAnimator: unknown pose field " .. k)
		out[i] = v
	end
	return out
end

type Family = {
	windup: Pose,
	release: Pose,
	dash: boolean?, -- legs run while the server drives root motion during release
	circle: boolean?, -- lead wrist traces a circle during wind-up
	shutter: boolean?, -- close the hinged lantern shutter during wind-up
}

-- Every pose family named by Roster.Moves[*].pose. Wind-ups keep the feet planted.
local FAMILIES: { [string]: Family } = {
	-- Pusher: pull the square cuff back, plant the front foot, thrust straight down the box.
	jab = {
		windup = P({ yaw = -0.35, rP = -0.4, lP = 0.5, lean = 0.05, rhP = -0.25, lhP = 0.3, y = -0.1 }),
		release = P({ yaw = 0.4, rP = 1.55, rO = -0.1, lP = 0.2, lean = 0.15, f = 0.3, rhP = -0.35, lhP = 0.4, nP = 0.05, y = -0.1 }),
	},
	-- Sweeper: crescent forearm low across the hips, twist, skim a low arc around the body.
	sweep = {
		windup = P({ yaw = 0.6, rP = 0.5, rO = -0.6, lean = 0.2, y = -0.2, rhO = 0.15, lhO = 0.15, nY = -0.3 }),
		release = P({ yaw = -0.9, rP = 0.8, rO = 0.9, lean = 0.25, y = -0.2, lO = 0.3, rhO = 0.15, lhO = 0.15, nY = 0.4 }),
	},
	-- Charger / Lineman: present the lead shoulder, stamp, drive down the lane.
	charge = {
		windup = P({ lean = 0.35, yaw = 0.5, rP = -0.2, lP = -0.3, rhP = -0.4, lhP = 0.35, y = -0.25, nY = -0.4 }),
		release = P({ lean = 0.5, yaw = 0.65, rP = -0.4, lP = -0.6, f = 0.2, nY = -0.5, rhP = -0.6, lhP = 0.6, y = -0.2 }),
		dash = true,
	},
	-- Scout: tool raised beside the hood, swing across the box, finish at the opposite hip.
	swing = {
		windup = P({ rP = 2.6, rO = 0.35, yaw = -0.3, lean = -0.05, nY = 0.1, lP = 0.2 }),
		release = P({ rP = 0.6, rO = -0.7, yaw = 0.5, lean = 0.25, lhP = 0.3, rhP = -0.2, y = -0.1 }),
	},
	-- Both arms rise (rods chime / cuffs lift), body lifts on release.
	raiseBoth = {
		windup = P({ rP = 2.5, lP = 2.5, rO = 0.3, lO = 0.3, lean = -0.12, nP = -0.25 }),
		release = P({ rP = 3.0, lP = 3.0, rO = 0.1, lO = 0.1, lean = -0.18, y = 0.15, nP = -0.35 }),
	},
	-- Salvager: plant the shield, drag the spade into a low diagonal cut.
	sweepLow = {
		windup = P({ lP = 0.6, lO = 0.2, rP = -0.6, rO = 0.5, yaw = -0.45, lean = 0.25, y = -0.3, lhP = 0.35, rhP = -0.3 }),
		release = P({ rP = 0.9, rO = -0.6, yaw = 0.6, lean = 0.4, y = -0.35, lP = 0.5, lhP = 0.35, rhP = -0.3 }),
	},
	-- Raise both hands over the head, then strike down into the ground.
	overheadSlam = {
		windup = P({ lP = 2.9, rP = 2.9, lO = 0.1, rO = 0.1, lean = -0.15, y = 0.1, nP = -0.2 }),
		release = P({ lP = 0.9, rP = 0.9, lean = 0.55, y = -0.4, nP = 0.2, lhP = 0.2, rhP = -0.15 }),
	},
	-- Acolyte: blade behind the hip, then lunge down the strip.
	lunge = {
		windup = P({ rP = -0.8, rO = 0.2, yaw = -0.6, lean = 0.1, y = -0.25, lhP = 0.45, rhP = -0.4, lP = 0.4, nY = 0.5 }),
		release = P({ rP = 1.5, yaw = 0.45, lean = 0.35, f = 0.6, y = -0.35, lhP = 0.6, rhP = -0.6, lP = -0.4, nY = -0.3 }),
		dash = true,
	},
	-- Point the blade / sight at the locked spot, flick at release.
	point = {
		windup = P({ rP = 1.2, rO = 0.15, yaw = 0.25, nP = 0.15, lP = 0.1, nY = -0.2 }),
		release = P({ rP = 1.35, rT = 0.4, lean = 0.08, yaw = 0.35, nP = 0.25, nY = -0.3 }),
	},
	-- Raise a knee, then plant both boots.
	stamp = {
		windup = P({ rhP = 1.1, lean = -0.1, rP = 0.35, rO = 0.35, lP = 0.35, lO = 0.35, y = 0.15 }),
		release = P({ rhP = 0.1, lhP = -0.05, y = -0.3, lean = 0.2, rO = 0.5, lO = 0.5, rP = 0.1, lP = 0.1, rhO = 0.12, lhO = 0.12 }),
	},
	-- Brace the forearm nozzle / filters across the chest, then aim and recoil.
	brace = {
		windup = P({ rP = 1.2, rO = -0.7, lP = 1.0, lO = -0.5, lean = 0.15, y = -0.2, lhP = 0.3, rhP = -0.35 }),
		release = P({ rP = 1.5, rO = -0.1, lP = 1.2, lO = -0.3, lean = 0.25, y = -0.25, f = -0.15, lhP = 0.3, rhP = -0.35 }),
	},
	-- Underhand lob to the mark.
	underhand = {
		windup = P({ rP = -1.0, rO = 0.15, yaw = -0.35, lean = 0.25, y = -0.25, lP = 0.5, lhP = 0.35, rhP = -0.25 }),
		release = P({ rP = 1.3, yaw = 0.25, lean = 0.05, lP = 0.1, lhP = 0.35, rhP = -0.25 }),
	},
	-- Fold both forearms before the face and drive forward.
	guardRam = {
		windup = P({ rP = 1.9, rO = -0.75, lP = 1.9, lO = -0.75, lean = 0.3, y = -0.25, nP = 0.25, lhP = 0.35, rhP = -0.4 }),
		release = P({ rP = 1.9, rO = -0.75, lP = 1.9, lO = -0.75, lean = 0.45, f = 0.4, y = -0.25, nP = 0.3, lhP = 0.5, rhP = -0.5 }),
		dash = true,
	},
	-- Trace a circle with one wrist, then release outward.
	traceCircle = {
		windup = P({ rP = 1.1, rO = 0.3, yaw = 0.15, nP = 0.2 }),
		release = P({ rP = 0.4, rO = 0.9, yaw = -0.2, lean = 0.1, lO = 0.3 }),
		circle = true,
	},
	-- Square seal braced in both hands, edge forward, surge.
	thrustBoth = {
		windup = P({ rP = 1.1, lP = 1.1, rO = -0.35, lO = -0.35, lean = -0.05, y = -0.15, lhP = 0.3, rhP = -0.3 }),
		release = P({ rP = 1.55, lP = 1.55, rO = -0.3, lO = -0.3, lean = 0.35, f = 0.5, lhP = 0.45, rhP = -0.45 }),
		dash = true,
	},
	-- Spread both arms wide (paddles, seals, guards), then drop them.
	spreadDrop = {
		windup = P({ rO = 1.45, lO = 1.45, rP = 0.2, lP = 0.2, lean = -0.1, nP = -0.1, y = 0.05 }),
		release = P({ rO = 0.5, lO = 0.5, rP = 0.6, lP = 0.6, lean = 0.3, y = -0.3, rhO = 0.1, lhO = 0.1 }),
	},
	-- Guardian lane: draw the lead forearm back, then thrust it down the strip.
	leadThrust = {
		windup = P({ rP = -0.6, yaw = -0.5, lean = 0.05, lP = 0.4, y = -0.15, lhP = 0.35, rhP = -0.3, nY = 0.45 }),
		release = P({ rP = 1.6, yaw = 0.45, lean = 0.25, f = 0.3, nY = -0.4, lP = -0.2, y = -0.15, lhP = 0.4, rhP = -0.35 }),
	},
	-- Lift the near plate to shoulder height, knock down, recoil.
	plateKnock = {
		windup = P({ rP = 1.6, rO = 0.25, lean = -0.08, lP = 0.1 }),
		release = P({ rP = 0.5, rO = 0.1, lean = 0.25, y = -0.15 }),
	},
	-- Lift both arms wide, plant, clap overhead.
	clapOverhead = {
		windup = P({ rP = 2.8, lP = 2.8, rO = 0.55, lO = 0.55, lean = -0.15, y = 0.05, nP = -0.3, rhO = 0.12, lhO = 0.12 }),
		release = P({ rP = 2.1, lP = 2.1, rO = -0.15, lO = -0.15, lean = 0.2, y = -0.25, rhO = 0.12, lhO = 0.12 }),
	},
	-- Marshal: shade the lantern with the off arm and close the shutter, then flash.
	chestFlash = {
		windup = P({ lP = 1.1, lO = -0.6, lean = -0.05, rP = 0.2 }),
		release = P({ lP = 0.4, lO = 0.4, lean = -0.15, rO = 0.3, rP = 0.3, nP = -0.1 }),
		shutter = true,
	},
	-- Regent: level the two-ended staff down the lane.
	staffLevel = {
		windup = P({ rP = 1.0, yaw = -0.3, lP = 0.9, lO = -0.4, lean = 0.05, nY = 0.25 }),
		release = P({ rP = 1.57, yaw = 0.2, lP = 1.4, lO = -0.6, lean = 0.15, f = 0.2, nY = -0.15 }),
	},
	-- Regent: turn the dial, plant the staff butt.
	staffPlant = {
		windup = P({ rP = 0.9, rO = 0.2, lean = -0.1, y = 0.1, nP = -0.1 }),
		release = P({ rP = 0.15, rO = 0.1, lean = 0.15, y = -0.25 }),
	},
	-- Regent: tip the staff at the near, mid and far sections (+0 / +0.18 / +0.36 s).
	staffTip = {
		windup = P({ rP = 1.0, lP = 0.4, lean = 0, nP = 0.1 }),
		release = P({ rP = 1.25, lP = 0.5, lean = 0.12, nP = 0.2 }),
	},
	-- Astronomer: turn the rings edge-on to the lane, head stays on target.
	ringsEdge = {
		windup = P({ yaw = 1.2, nY = -1.0, rP = 0.3, lP = 0.3, rO = 0.5, lO = 0.5 }),
		release = P({ yaw = 1.5, nY = -1.2, lean = 0.1, rO = 0.8, lO = 0.8, f = 0.1 }),
	},
	-- Raise one hand high, then tilt it toward the locked circle.
	raiseOne = {
		windup = P({ rP = 3.0, rO = 0.1, lean = -0.12, nP = -0.25, lP = -0.1 }),
		release = P({ rP = 1.9, lean = 0.15, nP = 0.1, lP = 0.1 }),
	},
	-- Hunch the shoulders, then raise both housings.
	hunchRaise = {
		windup = P({ lean = 0.45, y = -0.35, rP = 0.2, lP = 0.2, rO = -0.25, lO = -0.25, nP = 0.3 }),
		release = P({ lean = -0.2, y = 0.15, rP = 2.3, lP = 2.3, rO = 0.6, lO = 0.6, nP = -0.25 }),
	},
	-- Zones 8–10 (authored 2026-11-28).
	-- Brace Warden Plate Rebound: hoist the tower shield overhead in both hands, then drive its rim into
	-- the floor in front with a deep crouch.
	shieldSlam = {
		windup = P({ rP = 2.85, lP = 2.85, rO = -0.2, lO = -0.2, lean = -0.2, y = 0.12, nP = -0.25, rhP = 0.2 }),
		release = P({ rP = 0.55, lP = 0.55, rO = -0.35, lO = -0.35, lean = 0.7, y = -0.55, nP = 0.3, lhP = 0.45, rhP = -0.45 }),
	},
	-- Buttress Colossus Buttress Drive: close both shoulder guards in front of the chest, then shove the
	-- shield wall away with both palms. The feet stay planted (no root motion).
	wallDrive = {
		windup = P({ rP = 1.4, lP = 1.4, rO = -0.9, lO = -0.9, lean = 0.25, y = -0.3, nP = 0.2, lhP = 0.35, rhP = -0.45 }),
		release = P({ rP = 1.6, lP = 1.6, rO = 0.15, lO = 0.15, lean = 0.45, f = 0.35, y = -0.3, nP = 0.1, lhP = 0.5, rhP = -0.55 }),
	},
	-- Buttress Colossus Twin Press: open both arms forward-out until each lines up with its strip, then
	-- slam both forward along the lanes.
	twinPress = {
		windup = P({ rP = 1.25, lP = 1.25, rO = 1.05, lO = 1.05, lean = -0.1, y = 0.05, nP = -0.1 }),
		release = P({ rP = 1.55, lP = 1.55, rO = 0.42, lO = 0.42, lean = 0.4, f = 0.3, y = -0.3, lhP = 0.4, rhP = -0.4 }),
	},
	-- Seal Bearer Seal Thrust: couch the lance at the hip with the seal guard forward, then lunge on it.
	lanceThrust = {
		windup = P({ rP = 0.75, lP = 1.0, rO = -0.25, lO = -0.45, yaw = -0.35, lean = 0.12, y = -0.25, lhP = 0.4, rhP = -0.35, nY = 0.3 }),
		release = P({ rP = 1.5, lP = 1.45, rO = -0.15, lO = -0.3, yaw = 0.2, lean = 0.45, f = 0.55, y = -0.3, lhP = 0.55, rhP = -0.55, nY = -0.2 }),
		dash = true,
	},
	-- Spire Sealkeeper Closing Seal: raise the seal over the head with both hands, stamp it down on the
	-- mark, recoil, then throw it forward down the lane on the second beat.
	sealClose = {
		windup = P({ rP = 2.75, lP = 2.75, rO = 0.25, lO = 0.25, lean = -0.18, y = 0.1, nP = -0.25 }),
		release = P({ rP = 1.35, lP = 1.35, rO = -0.1, lO = -0.1, lean = 0.4, y = -0.3, f = 0.2, nP = 0.15, lhP = 0.35, rhP = -0.35 }),
	},
}

local POSE_NAMES = {
	"jab", "sweep", "charge", "swing", "raiseBoth", "sweepLow", "overheadSlam", "lunge", "point", "stamp",
	"brace", "underhand", "guardRam", "traceCircle", "thrustBoth", "spreadDrop", "leadThrust", "plateKnock",
	"clapOverhead", "chestFlash", "staffLevel", "staffPlant", "staffTip", "ringsEdge", "raiseOne", "hunchRaise",
	"shieldSlam", "wallDrive", "twinPress", "lanceThrust", "sealClose",
}
EnemyAnimator.PoseNames = POSE_NAMES

-- Idle ready stances, keyed by the rig's EnemyStance attribute (EnemyRigs wardrobe).
local STANCES: { [string]: Pose } = {
	neutral = P({}),
	fists = P({ rP = 0.35, lP = 0.2, rO = -0.1, lO = -0.1, lhP = 0.12, rhP = -0.08 }),
	crossLow = P({ rP = 0.3, rO = -0.35, yaw = 0.1, lean = 0.05 }),
	shoulderLead = P({ lean = 0.12, yaw = 0.3, nY = -0.25, rP = -0.1, lhP = 0.15, rhP = -0.1 }),
	tool = P({ rP = 0.3, lP = 0.05 }),
	bladeLead = P({ yaw = 0.25, nY = -0.2, rP = 0.25, rO = 0.1, lhP = 0.15, rhP = -0.1 }),
	brace = P({ rP = 0.4, rO = -0.2, lP = 0.15 }),
	guard = P({ rP = 0.5, lP = 0.5, rO = -0.2, lO = -0.2 }),
	sealHold = P({ rP = 0.45, lP = 0.45, rO = -0.25, lO = -0.35 }),
	plates = P({ rP = 0.08, lP = 0.08, rO = 0.08, lO = 0.08 }),
	paddles = P({ rO = 0.12, lO = 0.12 }),
	staff = P({ rP = 0.12 }),
	rings = P({ rO = 0.15, lO = 0.15 }),
	hunch = P({ lean = 0.12, nP = 0.1, rO = 0.1, lO = 0.1 }),
}

-- Grounded K.O.: fall back onto the floor, legs follow the torso (not planted).
local KO_POSE = P({ y = -2.4, lean = -1.45, rO = 0.5, lO = 0.6, rP = 0.3, lP = 0.15, nP = -0.15, rhO = 0.1, lhO = 0.15 })
-- A 02:16.4–02:17.3: a field costume tips over and stays down beside the K.O.
-- The flash covers the apex. The lift and R6 limb angles are presentation choices.
local FIELD_DOWN = P({ y = -2.1, f = -1.25, lean = -1.37, roll = 0.38, nY = -0.25,
	rP = 0.9, rO = 0.62, lP = -0.28, lO = 0.48, rhP = 0.45, lhP = -0.12, lhO = 0.23 })

-- ── Runtime ──────────────────────────────────────────────────────────────────────────────────────
local TAG = "BatEnemy"
local MAX_DISTANCE = 180 -- camera distance beyond which a rig is not animated
local HALF_RATE_DISTANCE = 90 -- beyond this, update every other frame
local MAX_UPDATES = 40 -- full rig updates per frame; the rest rotate into later frames
local STRIDE = 4.2 -- studs per run cycle at mob scale
local TAU = math.pi * 2
-- Resolve by driven segment so Motor6Ds and AnimationConstraints use the
-- same index even when the engine changes their parent or joint name.
local SEGMENTS = {
	"LowerTorso", "Head", "RightUpperArm", "LeftUpperArm", "RightUpperLeg", "LeftUpperLeg", "UpperTorso",
	"RightLowerArm", "LeftLowerArm", "RightHand", "LeftHand", "RightLowerLeg", "LeftLowerLeg", "RightFoot", "LeftFoot",
}
local JOINTS = { "RootJoint", "Neck", "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip" }

local function mirror(p: Pose): Pose
	local m = table.clone(p)
	m[YAW], m[ROLL], m[NY] = -p[YAW], -p[ROLL], -p[NY]
	m[RP], m[RO], m[RT], m[LP], m[LO], m[LT] = p[LP], p[LO], p[LT], p[RP], p[RO], p[RT]
	m[RHP], m[RHO], m[LHP], m[LHO] = p[LHP], p[LHO], p[RHP], p[RHO]
	return m
end

local mirroredFamilies: { [string]: Family } = {}
local function family(name: string, mirrored: boolean): Family?
	local f = FAMILIES[name]
	if not f or not mirrored then
		return f
	end
	local m = mirroredFamilies[name]
	if not m then
		m = table.clone(f)
		m.windup, m.release = mirror(f.windup), mirror(f.release)
		mirroredFamilies[name] = m
	end
	return m
end

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end
local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function lerpInto(out: Pose, a: Pose, b: Pose, w: number)
	for i = 1, N do
		out[i] = a[i] + (b[i] - a[i]) * w
	end
end

type Cast = {
	seq: number,
	key: string,
	family: Family,
	windup: number,
	recover: number,
	start: number,
	lock: number,
	impact: number,
	ending: number,
	beats: { number },
}

-- The catalog heads have a working jaw but their eyes have no visible eyebrows.
-- Fit each pair of brows or lenses to the actual visor, in unscaled head space.
--                  temple offset, eye height, depth, span, tilt around cheek, tint
local EXPRESSIONS: { [string]: { any } } = {
	YardCustodian = {0.137, 0.327, 0.568, 0.224, 0.19},
	RelayMarshal = {0.137, 0.327, 0.568, 0.224, 0.19},
	SunwellRegent = {0.137, 0.327, 0.568, 0.224, 0.19},
	RimeAstronomer = {0.115, 0.251, 0.579, 0.194, 0.19, Color3.fromRGB(104, 236, 255)},
	FurnaceWarden = {0.126, 0.012, 0.739, 0.201, 0.08, Color3.fromRGB(255, 99, 24)},
	PurgeOverseer = {0.254, 0.275, 0.804, 0.161, 0.68, Color3.fromRGB(143, 255, 47)},
	GildedConductor = {0.172, 0.293, 0.685, 0.281, 0.22, Color3.fromRGB(111, 220, 255)},
	ButtressColossus = {0.237, 0.13, 0.816, 0.259, 0.24, Color3.fromRGB(255, 182, 41)},
	MeridianSeer = {0.17, 0.062, 0.76, 0.249, 0.22, Color3.fromRGB(128, 249, 255)},
	SpireSealkeeper = {0.17, 0.062, 0.708, 0.249, 0.22, Color3.fromRGB(255, 254, 231)},
}
type Expression = {
	head: BasePart,
	controls: FaceControls?,
	fit: {any},
	pair: {BoxHandleAdornment},
	scale: number,
}

local function bindFace(head: BasePart, key: string, scale: number): Expression?
	local fit = EXPRESSIONS[key]
	if not fit then return nil end
	if not head:IsA("MeshPart") then
		fit = EXPRESSIONS.YardCustodian
	end
	local pair: { BoxHandleAdornment } = {}
	for i = 1, 2 do
		local brow = Instance.new("BoxHandleAdornment")
		brow.Name = "BattleBrow"
		brow.Adornee = head
		brow.AlwaysOnTop = false
		brow.Color3 = fit[6] or Color3.fromRGB(29, 17, 15)
		brow.Visible = false
		brow.Parent = head
		pair[i] = brow
	end
	return { head = head, controls = head:FindFirstChildOfClass("FaceControls"), fit = fit, pair = pair, scale = scale }
end

local function express(face: Expression, focus: number, shout: number)
	local fc = face.controls or face.head:FindFirstChildOfClass("FaceControls")
	face.controls = fc
	if fc and fc.Parent then
		fc.LeftBrowLowerer, fc.RightBrowLowerer = focus, focus
		fc.Corrugator = focus
		local narrow = 0.44 * focus - 0.26 * shout
		fc.LeftEyeClosed, fc.RightEyeClosed = narrow, narrow
		fc.LeftLipCornerDown, fc.RightLipCornerDown = focus, focus
		fc.LeftUpperLipRaiser, fc.RightUpperLipRaiser = focus * 0.5, focus * 0.39
		fc.LeftLowerLipDepressor, fc.RightLowerLipDepressor = shout * 0.66, shout * 0.66
		fc.LipPresser = (focus - shout) * 0.73
		fc.JawDrop = shout * 0.72
	end
	local fit, s = face.fit, face.scale
	local lens = fit[6] ~= nil
	for i, brow in face.pair do
		brow.Visible = focus > 0.025
		if not brow.Visible then continue end
		local side = if i == 1 then -1 else 1
		local y = fit[2] + (if lens then 0.01 else 0.026) * (1 - focus)
		local tilt = 0.05 + focus * (if lens then 0.31 else 0.41) - 0.07 * shout
		local height = if lens then 0.057 + 0.041 * shout else 0.056
		brow.Size = Vector3.new(fit[4], height, 0.046) * s
		brow.CFrame = CFrame.new(side * fit[1] * s, y * s, -fit[3] * s)
			* CFrame.Angles(0, -side * fit[5], 0) * CFrame.Angles(0, 0, side * tilt)
		brow.Transparency = 1 - math.min(1, focus * 2)
	end
end

type Rec = {
	marshal: any?,
	face: Expression?,
	expressive: boolean,
	model: Model,
	root: BasePart?,
	joints: { Motor6D | AnimationConstraint },
	shutter: Motor6D?,
	closed: number,
	shutterW: number,
	scale: number,
	mirrored: boolean,
	stance: Pose,
	cur: Pose,
	target: Pose,
	plant: number,
	lastPos: Vector3?,
	speed: number,
	phase: number,
	flinchAt: number,
	fieldKOAt: number?,
	guardian: boolean,
	hp: number?,
	cast: Cast?,
	conns: { RBXScriptConnection },
	ready: boolean,
	nextResolve: number,
	pending: number,
	seed: number,
}

local records: { [Model]: Rec } = {}
local order: { Rec } = {}
local owners: { [Instance]: Model } = {}
local cursor, frame = 0, 0

local function resolve(rec: Rec)
	rec.nextResolve = os.clock() + 0.25
	local model = rec.model
	local root = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("Torso")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local joints: { Motor6D | AnimationConstraint } = {}
	if torso then
		for i, name in JOINTS do
			local j = (if i == 1 then root else torso):FindFirstChild(name)
			if not (j and j:IsA("Motor6D")) then return end
			joints[i] = j
		end
	else
		for _, joint in model:GetDescendants() do
			if joint:IsA("Motor6D") or joint:IsA("AnimationConstraint") then
				local part = joint.Part1
				if part and part.Parent == model then
					local i = table.find(SEGMENTS, part.Name)
					if i then
						joints[i] = joint
					end
				end
			end
		end
		for i = 1, #SEGMENTS do
			if not joints[i] then return end
		end
	end
	local shutter = model:FindFirstChild("LanternShutter", true)
	rec.shutter = if shutter and shutter:IsA("Motor6D") then shutter else nil
	local closed = rec.shutter and rec.shutter:GetAttribute("ClosedAngle")
	rec.closed = if type(closed) == "number" then closed else -math.pi / 2
	rec.root, rec.joints = root, joints
	local rigScale = model:GetAttribute("EnemyRigScale")
	rec.scale = if type(rigScale) == "number" and rigScale > 0 then rigScale else model:GetScale()
	rec.mirrored = model:GetAttribute("EnemyLeadSide") == "Left"
	rec.guardian = model:GetAttribute("EnemyGuardian") == true
	local stance = STANCES[tostring(model:GetAttribute("EnemyStance") or "neutral")] or STANCES.neutral
	rec.stance = if rec.mirrored then mirror(stance) else stance
	local hp = model:GetAttribute("EnemyHP")
	rec.hp = if type(hp) == "number" then hp else nil
	rec.ready = true
end

-- The glare builds ahead of the body. Open the jaw (or widen the lens)
-- just before each accepted beat, then carry the scowl into the recovery.
local function performFace(rec: Rec, now: number)
	local c = rec.cast
	local focus, shout = 0, 0
	if c then
		local release = 1 - smooth((now - c.ending - 0.06) / math.max(0.16, c.recover - 0.06))
		focus = smooth((now - c.start) / (0.56 * c.windup)) * release
		for _, offset in c.beats do
			local t = now - c.impact - offset
			local jaw = smooth((t + 0.19) / 0.17) * (1 - smooth((t - 0.045) / 0.25))
			shout = math.max(shout, jaw * focus)
		end
	elseif rec.model:GetAttribute("EnemyState") == "Notice" then
		local start = rec.model:GetAttribute("EnemyStateAt")
		if type(start) == "number" then
			local t = clamp01((now - start) / Roster.NOTICE_TIME)
			focus = smooth(t / 0.24) * (1 - smooth((t - 0.72) / 0.28))
			shout = focus * math.sin(math.pi * t)
		end
	end
	local face = rec.face
	if focus <= 0 and not face then return end
	if not face then
		local head = rec.model:FindFirstChild("Head")
		if not (head and head:IsA("BasePart")) then return end
		face = bindFace(head, tostring(rec.model:GetAttribute("EnemyTemplate")), rec.scale)
		if not face then return end
		rec.face = face
	end
	if focus > 0 or rec.expressive then
		express(face, focus, shout)
		rec.expressive = focus > 0
	end
end

local function rest(rec: Rec)
	Regent.reset(rec)
	if rec.face then
		express(rec.face, 0, 0)
		for _, brow in rec.face.pair do
			brow:Destroy()
		end
		rec.face = nil
		rec.expressive = false
	end
	for _, j in rec.joints do
		j.Transform = CFrame.identity
	end
	if rec.shutter then
		rec.shutter.Transform = CFrame.identity
	end
end

-- Refresh the cached cast from the contract attributes. The cache outlives the attributes so the
-- follow-through can finish after the server clears the cast on resolve.
local function readCast(rec: Rec, now: number)
	local model = rec.model
	local key = model:GetAttribute("EnemyCastMove")
	if type(key) ~= "string" or key == "" then
		-- Resolve clears the attributes on the final beat. A clear before
		-- that beat is an interruption, so do not finish the phantom swing.
		local pending = rec.cast
		if pending and now < pending.ending and not Workspace:GetAttribute("EnemyFxFrozenAt") then
			rec.cast = nil
		end
		return
	end
	local impact = model:GetAttribute("EnemyCastImpactAt")
	if type(impact) ~= "number" then
		return
	end
	local seqAttr = model:GetAttribute("EnemyCastSeq")
	local seq = if type(seqAttr) == "number" then seqAttr else 0
	local endAttr = model:GetAttribute("EnemyCastEndAt")
	local ending = if type(endAttr) == "number" then math.max(endAttr, impact) else impact
	local c = rec.cast
	if c and c.seq == seq and c.key == key then
		c.impact, c.ending = impact, ending
		return
	end
	-- Studio review hold: a cast that starts after the held time must not replace the held pose.
	local held = Workspace:GetAttribute("EnemyFxFrozenAt")
	if c and type(held) == "number" and impact - (Roster.Moves[key] and Roster.Moves[key].windup or 0) > held then
		return
	end
	local move = Roster.Moves[key]
	local fam = move and family(move.pose, rec.mirrored)
	if not (move and fam) then
		return
	end
	local start = impact - move.windup
	local lockAttr = model:GetAttribute("EnemyCastLockAt")
	local lock = if type(lockAttr) == "number" then math.clamp(lockAttr, start, impact) else start + move.windup * 0.5
	local template = model:GetAttribute("EnemyTemplate")
	if type(lockAttr) == "number" then
		if template == "ButtressColossus" then lock, start = lockAttr, lockAttr
		elseif template == "MeridianSeer" then start = lockAttr end
	end
	local recovery = math.clamp(move.recover * 0.5, 0.25, 0.7)
	if template == "RelayMarshal" or template == "FurnaceWarden" or template == "SpireSealkeeper"
		or (template == "PurgeOverseer" and model:GetAttribute("EnemyTowerFloor") == 12)
		or Drives.RimeAstronomer.owns(key) then
		recovery = move.recover
	elseif template == "ButtressColossus" or template == "GildedConductor" then
		recovery = move.recover - 0.115
	elseif template == "MeridianSeer" then
		recovery = move.recover * 0.88
	end
	local beats = { 0 }
	for _, part in move.parts do
		local beat = part.beat or 0
		if not table.find(beats, beat) then
			table.insert(beats, beat)
		end
	end
	table.sort(beats)
	rec.cast = {
		seq = seq,
		key = key,
		family = fam,
		windup = move.windup,
		recover = recovery,
		start = if Drives.RimeAstronomer.owns(key) and type(lockAttr) == "number" then lockAttr else math.min(start, now),
		lock = lock,
		impact = impact,
		ending = ending,
		beats = beats,
	}
end

-- Extra weight transfer on top of the move's authored pose. The hips load first,
-- then the torso unwinds and the striking shoulder follows through each beat.
local function guardianWeight(rec: Rec, c: Cast, now: number, out: Pose)
	local effort = if reducedMotion then 0.32 else 1
	local sign = if rec.mirrored then -1 else 1
	local lead = if rec.mirrored then LO else RO
	local off = if rec.mirrored then RO else LO
	local move = Roster.Moves[c.key]
	local paired = move.pose == "wallDrive" or move.pose == "twinPress"
		or move.pose == "clapOverhead" or move.pose == "spreadDrop" or move.pose == "sealClose"
	local slam = move.pose == "overheadSlam" or move.pose == "staffPlant" or move.pose == "stamp"
	local load = smooth((now - c.start) / (c.windup * 0.72)) * (1 - smooth((now - c.impact + 0.25) / 0.23))
	local drive, recoil = 0, 0
	for i, beat in c.beats do
		local age = now - c.impact - beat
		local span = if c.beats[i + 1] then math.min(0.32, c.beats[i + 1] - beat) else 0.32
		local attack = if i > 1 then 0.09 else 0.16
		drive += smooth((age + attack) / attack) * (1 - smooth(age / (span * 0.55)))
		recoil += math.sin(math.pi * clamp01(age / span)) ^ 2
	end
	local twist = sign * effort * (if paired then 0.11 else 0.34) * (drive - load - 0.4 * recoil)
	out[YAW] += twist
	out[NY] -= twist * 0.8
	out[LEAN] += effort * ((if slam then 0.24 else 0.15) * drive - 0.12 * load - 0.08 * recoil)
	out[NP] += effort * (0.13 * load - 0.08 * drive)
	out[F] += effort * (0.21 * drive - 0.12 * load - 0.08 * recoil)
	out[Y] -= effort * (0.1 * load + (if slam then 0.16 else 0.06) * drive)
	out[lead] += effort * (0.21 * load + 0.14 * recoil)
	out[off] += effort * (0.21 * load + (if paired then 0.14 * recoil else 0.28 * drive))
end

-- Lead-in → strike (peaks exactly at impact) → hold through the last beat → follow-through.
-- Returns whether the cast has fully recovered, and the smoothing rate to use.
local function castPose(rec: Rec, c: Cast, now: number, out: Pose): (boolean, number)
	local fam = c.family
	local leadP = if rec.mirrored then LP else RP
	local leadO = if rec.mirrored then LO else RO
	local strikeT = if rec.guardian then math.clamp(0.32 * c.windup, 0.16, 0.26) else math.clamp(0.3 * c.windup, 0.08, 0.16)
	local strikeAt = c.impact - strikeT
	local follow = math.min(0.075, strikeT * 0.55)
	local holdUntil = c.ending + follow + 0.04
	if now < strikeAt then
		local rampEnd = math.clamp(math.min(c.lock, c.start + 0.35), c.start + 0.12, math.max(strikeAt, c.start + 0.12))
		local w = smooth((now - c.start) / (rampEnd - c.start))
		lerpInto(out, rec.stance, fam.windup, w)
		if fam.circle then
			local a = (now - c.start) * 9
			w *= 1 - smooth((now - strikeAt + 0.12) / 0.12)
			out[leadP] += 0.35 * math.sin(a) * w
			out[leadO] += 0.35 * math.cos(a) * w
		end
		out[leadP] += 0.02 * math.sin(now * 40) * w -- held tension
		return false, 16
	elseif now <= holdUntil then
		local stroke = smooth((now - strikeAt) / (strikeT + follow))
		for index = 2, #c.beats do
			local from = c.impact + c.beats[index - 1] + follow
			local to = c.impact + c.beats[index] + follow
			if now > from and now < to then
				-- Pull back between contacts. Both ends have zero velocity where
				-- this rejoins full extension, even on closely spaced beats.
				local phase = (now - from) / (to - from)
				stroke -= 0.48 * math.sin(math.pi * phase)^2
				break
			end
		end
		lerpInto(out, fam.windup, fam.release, stroke)
		return false, 55
	end
	local u = (now - holdUntil) / c.recover
	if u >= 1 then
		return true, 14
	end
	lerpInto(out, fam.release, rec.stance, smooth(u))
	return false, 22
end

-- Run blend: 0 at a walk, 1 at a full sprint (mobs now chase at 24-68 studs/s).
local function runBlend(rec: Rec): number
	return clamp01((rec.speed / rec.scale - 12) / 22)
end

local function locomotion(rec: Rec, out: Pose, legsOnly: boolean)
	local a = clamp01(rec.speed / (10 * rec.scale))
	local run = runBlend(rec)
	local s = math.sin(rec.phase)
	local legs = (0.9 + 0.35 * run) * a
	out[RHP] = s * legs
	out[LHP] = -s * legs
	out[Y] += (0.12 + 0.1 * run) * a * math.abs(math.cos(rec.phase)) - (0.06 + 0.06 * run) * a
	if not legsOnly then
		local arms = (0.75 + 0.45 * run) * a
		out[RP] += -s * arms
		out[LP] += s * arms
		out[LEAN] += (0.12 + 0.2 * run) * a
		out[NP] -= 0.1 * run * a -- keep the head up against the lean
	end
end

local function fieldMotion(rec: Rec, defeated: boolean): boolean
	return not rec.guardian and not (reaction and reaction.OwnsFieldMotion(rec.model, defeated))
end

-- Build this frame's target pose. Returns whether the feet are planted, and the smoothing rate.
local function evaluate(rec: Rec, now: number, clock: number): (boolean, number)
	local model, out = rec.model, rec.target
	local state = model:GetAttribute("EnemyState")
	local stateAtAttr = model:GetAttribute("EnemyStateAt")
	local stateAt = if type(stateAtAttr) == "number" then stateAtAttr else now
	if state == "KO" or state == "Dead" or model:GetAttribute("EnemyDefeated") == true then
		rec.cast = nil
		if fieldMotion(rec, true) then
			-- Defeated and EnemyStateAt can arrive in separate replication steps.
			rec.fieldKOAt = rec.fieldKOAt or (if state == "KO" then stateAt else now)
			local duration = if reducedMotion then 0.19 else 0.34
			local t = if state == "Dead" then 1 else clamp01((now - (rec.fieldKOAt :: number)) / duration)
			local arc = 4 * t * (1 - t)
			lerpInto(out, rec.stance, FIELD_DOWN, smooth(t))
			out[Y] += (if reducedMotion then 0.36 else 1.65) * arc
			out[ROLL] *= if rec.mirrored then -1 else 1
			out[RP] += 0.5 * arc
			out[LHP] -= 0.45 * arc
			return false, 48
		end
		local p = if state == "Dead" then 1 else smooth((now - stateAt) / 0.4)
		lerpInto(out, rec.stance, KO_POSE, p)
		return false, 22
	end

	local rate = 14
	readCast(rec, now)
	local c = rec.cast
	local casting = false
	if c then
		local done, r = castPose(rec, c, now, out)
		if done then
			rec.cast = nil
		else
			casting, rate = true, r
			if rec.guardian then
				guardianWeight(rec, c, now, out)
			end
			local dashing = c.family.dash and now >= c.impact - 0.05 and now <= c.ending + 0.06 and rec.speed > 2
			-- Also run the legs when chasing resumes while the follow-through blends out.
			local chasing = now > c.ending + 0.1 and rec.speed > 1.5 * rec.scale
			if dashing or chasing then
				locomotion(rec, out, true)
			end
		end
	end

	if not casting then
		table.move(rec.stance, 1, N, 1, out)
		if rec.speed > 1.5 * rec.scale then
			locomotion(rec, out, false) -- Chase run / Return walk, driven by the measured root speed
		elseif state == "Notice" then
			local p = clamp01((now - stateAt) / Roster.NOTICE_TIME)
			local hop = math.sin(math.pi * p)
			if rec.guardian then
				local weight = if reducedMotion then 0.3 else 1
				local brace = math.sin(math.pi * math.min(1, p * 2.4)) * weight
				local roar = math.sin(math.pi * clamp01((p - 0.18) / 0.82)) * weight
				out[Y] -= 0.18 * brace
				out[LEAN] += 0.26 * brace - 0.19 * roar
				out[NP] += 0.27 * brace - 0.4 * roar
				out[RO] += 0.85 * roar
				out[LO] += 0.85 * roar
				out[RP] += 0.54 * roar
				out[LP] += 0.42 * roar
			else
				out[Y] += 0.45 * hop
				out[RO] += 0.35 * hop
				out[LO] += 0.35 * hop
				out[NP] -= 0.25 * hop
				out[LEAN] -= 0.1 * hop
				out[YAW] += 0.12 * math.sin(TAU * p)
			end
		end
		local b = math.sin(clock * 2.1 + rec.seed)
		out[Y] += 0.03 * b
		out[RO] += 0.03 + 0.02 * b
		out[LO] += 0.03 + 0.02 * b
		out[NP] += 0.03 * math.sin(clock * 2.1 + rec.seed + 1)
	end

	local since = clock - rec.flinchAt
	if since < 0.28 then
		if fieldMotion(rec, false) then
			local t = clamp01(since / (if reducedMotion then 0.14 else 0.26))
			local arc = 4 * t * (1 - t)
			local strength = if reducedMotion then 0.30 else 1
			out[Y] += 0.95 * strength * arc
			out[F] -= 0.38 * strength * arc
			out[LEAN] -= 0.24 * strength * arc
			out[RP] += 0.38 * strength * arc
			out[LHP] += 0.29 * strength * arc
			return false, math.max(rate, 48)
		end
		local w = math.sin(math.pi * since / 0.28)
		out[LEAN] -= 0.2 * w
		out[NP] -= 0.22 * w
		out[RO] += 0.25 * w
		out[LO] += 0.25 * w
		out[F] -= 0.12 * w
		out[Y] -= 0.05 * w
		rate = math.max(rate, 30)
	end
	return true, rate
end

-- The shoulders retain the original intent of each swing. These values add
-- the independent forearm draw, hand break and off-hand guard in radians.
-- Each row is lead flex at load/contact, off flex at load/contact, wrist snap.
local BENDS: { [string]: { number } } = {
	jab = {1.48, 0.04, 1.13, 1.28, -0.12}, sweep = {0.88, 0.22, 0.48, 0.77, 0.42},
	charge = {1.06, 0.83, 0.61, 0.33, -0.18}, swing = {1.16, 0.12, 0.56, 0.99, -0.57},
	raiseBoth = {0.74, 0.16, 0.74, 0.16, 0.28}, sweepLow = {0.8, 0.23, 0.4, 0.57, -0.4},
	overheadSlam = {1.04, 0.16, 1.04, 0.16, -0.48}, lunge = {1.36, 0.03, 0.93, 0.25, 0.19},
	point = {0.85, 0.1, 0.48, 0.87, -0.47}, stamp = {1.15, 0.31, 1.15, 0.31, -0.26},
	brace = {1.23, 0.27, 1.45, 1.02, -0.24}, underhand = {0.33, 0.85, 1.01, 0.36, 0.61},
	guardRam = {1.34, 1.09, 1.34, 1.09, 0.24}, traceCircle = {0.73, 0.21, 0.59, 0.3, 0.67},
	thrustBoth = {1.19, 0.13, 1.19, 0.13, -0.16}, spreadDrop = {0.34, 0.91, 0.34, 0.91, -0.36},
	leadThrust = {1.61, 0.03, 0.84, 1.27, -0.16}, plateKnock = {1.61, 0.28, 0.52, 1.17, -0.56},
	clapOverhead = {0.95, 0.17, 0.95, 0.17, 0.37}, chestFlash = {1.26, 0.17, 1.46, 0.25, -0.42},
	staffLevel = {0.94, 0.15, 1.23, 0.57, -0.31}, staffPlant = {1.11, 0.1, 0.35, 1.19, -0.24},
	staffTip = {0.96, 0.38, 0.71, 0.26, -0.56}, ringsEdge = {0.38, 0.81, 0.86, 0.19, 0.51},
	raiseOne = {0.82, 0.14, 1.14, 0.23, -0.61}, hunchRaise = {1.43, 0.24, 1.43, 0.24, 0.41},
	shieldSlam = {1.13, 0.28, 1.13, 0.28, -0.25}, wallDrive = {1.33, 0.11, 1.33, 0.11, -0.22},
	twinPress = {1.07, 0.13, 1.07, 0.13, 0.23}, lanceThrust = {1.29, 0.06, 0.76, 0.28, -0.21},
	sealClose = {1.28, 0.18, 1.28, 0.18, -0.36},
}

local function articulate(rec: Rec, now: number, planted: boolean)
	local p = rec.target
	local run = clamp01(rec.speed / (rec.scale * 12))
	local swing = math.cos(rec.phase) * run
	local readyFlex = if rec.stance == STANCES.fists then 0.82 elseif rec.guardian then 0.43 else 0.31
	p[RE], p[LE] = readyFlex + run * 0.49 - swing * 0.22, readyFlex + run * 0.49 + swing * 0.22
	p[RW], p[LW] = -0.12, -0.11
	p[COIL] = -0.13 * math.sin(rec.phase) * run
	local c = rec.cast
	if c then
		local pose = Roster.Moves[c.key].pose
		local bend = BENDS[pose]
		local load = smooth((now - c.start) / (c.windup * 0.53))
		local weight = load * (1 - smooth((now - c.ending - 0.12) / c.recover))
		-- The shoulder starts the stroke. The elbow opens later and the wrist
		-- finishes last. A delayed contact reloads the same chain between beats.
		local open, snap = 0, 0
		for i, beat in c.beats do
			local age = now - c.impact - beat
			local lead = if i == 1 then (if rec.guardian then 0.15 else 0.09) else 0.07
			local span = if c.beats[i+1] then c.beats[i+1] - beat else 0.46
			open = math.max(open, smooth((age + lead) / (lead + 0.045)) * (1 - 0.75 * smooth((age - 0.05) / (span * 0.64))))
			snap = math.max(snap, smooth((age + 0.035) / 0.115) * (1 - smooth((age - 0.08) / 0.16)))
		end
		local a, b = if rec.mirrored then LE else RE, if rec.mirrored then RE else LE
		local wrist = if rec.mirrored then LW else RW
		p[a] += (bend[1] + (bend[2]-bend[1])*open - p[a]) * weight
		p[b] += (bend[3] + (bend[4]-bend[3])*open - p[b]) * weight
		p[wrist] = (snap - 0.35 * (1 - open)) * bend[5] * weight
		local sign = if rec.mirrored then -1 else 1
		-- Sink first and hang at the top of the draw. The pelvis reverses
		-- ahead of the ribs. Carry the swing beyond contact, then rebound.
		local force = (if rec.guardian then 1 else 0.74) * (if reducedMotion then 0.6 else 1)
		local draw = weight * (1 - open) * (1 - smooth((now - c.ending) / 0.11))
		local punch = weight * open
		local elbowDrive = (0.38*draw - 0.08*punch)*force
		p[a] = math.clamp(p[a]+elbowDrive, 0.03, 1.96)
		p[b] = math.min(1.9,p[b]+0.19*draw*force)
		p[COIL] += sign * force * (0.28*draw - 0.21*punch)
		local heavy = pose == "overheadSlam" or pose == "shieldSlam" or pose == "sealClose"
			or pose == "clapOverhead" or pose == "staffPlant" or pose == "stamp"
		local raised = heavy or pose == "raiseOne" or pose == "raiseBoth" or pose == "swing"
		local turn = if raised or pose == "spreadDrop" then 0.13 else 0.34
		p[YAW] += force * sign * turn * (0.61*punch - draw)
		p[NY] -= force * sign * turn * 0.64 * (0.61*punch - draw)
		p[LEAN] += force * (0.13*punch - (if raised then 0.21 else 0.09)*draw)
		p[F] += force * (0.28*punch - 0.23*draw)
		p[Y] += force * ((if raised then 0.09 else -0.27)*draw - (if heavy then 0.17 else 0.05)*punch)
		p[ROLL] += force * sign * (0.14*draw - 0.11*punch)
		p[NP] += force * (0.16*draw - 0.09*punch)
		local driveArm = if rec.mirrored then LP else RP
		local backArm = if rec.mirrored then RP else LP
		if pose == "leadThrust" or pose == "jab" or pose == "lanceThrust" or pose == "lunge" then
			p[driveArm] += force * (0.17*punch - 0.44*draw)
			p[driveArm+1] += force * 0.41*draw
			p[backArm] += force * (0.58*draw - 0.47*punch)
		elseif raised then
			p[driveArm] += force * (0.34*draw - 0.26*punch)
			if heavy then
				p[backArm] += force * (0.34*draw - 0.26*punch)
			end
		else
			p[driveArm+1] += force * (0.36*draw - 0.12*punch)
		end
		-- Distinct guardian signatures within shared base poses.
		local familyFx = Roster.Moves[c.key].fx
		local lead = if rec.mirrored then LP else RP
		local off = if rec.mirrored then RP else LP
		if familyFx == "signalBeam" then
			p[off+1] += weight * (1.25 - open) -- signal the lane with the other paddle
		elseif familyFx == "whitePulse" then
			p[off] += weight * (1 + 0.55*open)
			p[off+1] += weight * (0.51 - 0.74*open)
			p[b] *= 1 - 0.8*weight*open
		elseif familyFx == "flameSeam" then
			p[lead+1] += weight * (1-open) * 0.87
			p[ROLL] += sign * weight * (0.18 - 0.36*open)
		elseif familyFx == "sparkBeam" or familyFx == "boltDown" then
			p[lead+2] += weight * (0.83 - 1.4*snap)
			p[off] += weight * (1-open) * 1.24
		elseif familyFx == "steppedOrbit" or familyFx == "fallingMarkers" then
			local angle = (now-c.start) * 6
			p[lead+1] += weight * 0.45 * math.sin(angle)
			p[lead] += weight * 0.34 * math.cos(angle)
			p[off] += weight * (0.6 + 0.46*open)
		elseif familyFx == "closingSeal" and now < c.ending-0.1 then
			p[RP] -= open*0.86
			p[LP] -= open*0.86
			p[LEAN] += open*0.22
		end
	end
	-- A planted boot stays level as the knee folds. On a run only the
	-- recovering shin tucks back, then the ankle rolls through toe-off.
	local crouch = if planted then math.clamp(-p[Y], 0, 0.52) else 0
	local flex = 2 * math.acos(1 - crouch / 1.82)
	for i = 0, 1 do
		local hip = if i == 0 then RHP else LHP
		local recover = math.max(0, if i == 0 then swing else -swing)
		local lift = math.max(0, p[hip] - 0.56)
		local knee = math.min(1.85, 0.1 + flex + 1.12 * recover + lift)
		p[RK+i] = knee
		p[RA+i] = if planted then 0.5 * knee - p[hip] * (1 - 0.6 * run) - 0.37 * recover else 0
	end
end

local function applyR15(rec: Rec)
	local j, p = rec.joints, rec.cur
	local s, plant = rec.scale, rec.plant
	local rot = CFrame.Angles
	local pelvis = p[YAW] * 0.24 + p[COIL]
	local pitch = -p[LEAN] * (1 - 0.82 * plant)
	local rootT = CFrame.new(0, p[Y] * s, -p[F] * s) * rot(pitch, pelvis, p[ROLL] * 0.45)
	if reaction then
		local delta = reaction.Root(rec.model, rec.root, os.clock())
		if delta then
			local jf = (rec.root :: BasePart).CFrame * j[1].C0
			rootT = jf:Inverse() * delta * jf * rootT
		end
	end
	j[1].Transform = rootT
	j[7].Transform = rot(-p[LEAN] - pitch, p[YAW] - pelvis, p[ROLL] * 0.55)
	j[2].Transform = rot(-p[NP], p[NY], -p[ROLL] * 0.24)
	for i = 0, 1 do
		local side = if i == 0 then 1 else -1
		local arm, hip = RP + 3*i, RHP + 2*i
		local elbow, knee = p[RE+i], p[RK+i]
		j[3+i].Transform = rot(p[arm] - 0.42 * elbow, side * p[arm+2], side * p[arm+1])
		j[8+i].Transform = rot(elbow, 0, 0)
		j[10+i].Transform = rot(p[RW+i], -side * p[arm+2] * 0.4, -side * elbow * 0.09)
		j[5+i].Transform = rot(p[hip] - pitch * plant + 0.5*knee, -pelvis * plant, side * p[hip+1])
		j[12+i].Transform = rot(-knee, 0, 0)
		j[14+i].Transform = rot(p[RA+i], 0, -side * p[hip+1] * plant)
	end
end

local function apply(rec: Rec)
	if rec.joints[7] then
		applyR15(rec)
		return
	end
	local p, s, w = rec.cur, rec.scale, rec.plant
	local lean = p[LEAN]
	local f = p[F] + math.sin(lean) * w -- pivot the lean about the hips while planted
	local y = p[Y] - (1 - math.cos(lean)) * w
	local j = rec.joints
	local rootT = CFrame.new(0, -f * s, y * s) * CFrame.Angles(lean, p[ROLL], p[YAW])
	if reaction then
		-- World-space reaction delta W (torso' = W * torso), carried into the root joint's frame.
		local delta = reaction.Root(rec.model, rec.root, os.clock())
		if delta then
			local jf = (rec.root :: BasePart).CFrame * j[1].C0
			rootT = jf:Inverse() * delta * jf * rootT
		end
	end
	j[1].Transform = rootT
	j[2].Transform = CFrame.Angles(p[NP], 0, p[NY])
	j[3].Transform = CFrame.Angles(0, 0, p[RP]) * CFrame.Angles(-p[RO], p[RT], 0)
	j[4].Transform = CFrame.Angles(0, 0, -p[LP]) * CFrame.Angles(-p[LO], -p[LT], 0)
	j[5].Transform = CFrame.Angles(0, 0, p[RHP] + lean * w) * CFrame.Angles(-p[RHO], 0, 0)
	j[6].Transform = CFrame.Angles(0, 0, -(p[LHP] + lean * w)) * CFrame.Angles(-p[LHO], 0, 0)
	if rec.shutter then
		rec.shutter.Transform = CFrame.Angles(rec.closed * rec.shutterW, 0, 0)
	end
end

local YardDrive = require(script.Parent:WaitForChild("RaidDrive"))
local function update(rec: Rec, dt: number, now: number, clock: number)
	local root = rec.root :: BasePart
	local pos = root.Position
	if rec.lastPos and dt > 0 then
		local d = pos - (rec.lastPos :: Vector3)
		local measured = Vector3.new(d.X, 0, d.Z).Magnitude / dt
		local v = root.AssemblyLinearVelocity
		local physical = Vector3.new(v.X, 0, v.Z).Magnitude
		local speed = math.max(measured, physical)
		if speed < 150 then -- ignore teleports and respawn snaps
			rec.speed += (speed - rec.speed) * math.min(1, dt * 8)
		end
	end
	rec.lastPos = pos
	-- Longer strides at a sprint keep the cadence near 3.5-4 steps a second instead of a blur.
	local stride = STRIDE * rec.scale * (1 + math.max(0, rec.speed / rec.scale - 12) / 18)
	rec.phase = (rec.phase + rec.speed * dt / stride * TAU) % TAU

	local template = if rec.guardian then rec.model:GetAttribute("EnemyTemplate") else nil
	local marshal = rec.joints[7] ~= nil and template == "RelayMarshal"
	local sun = rec.joints[7] ~= nil and template == "SunwellRegent"
	local liveSun = sun and not rec.model:GetAttribute("EnemyDefeated")
		and rec.model:GetAttribute("EnemyState") ~= "KO" and rec.model:GetAttribute("EnemyState") ~= "Dead"
	local planted, rate
	if marshal then
		readCast(rec, now)
		planted, rate = Marshal.Target(rec, now, dt, reducedMotion)
	elseif liveSun then
		readCast(rec, now)
		planted, rate = true, Regent.pose(rec, now, dt, reducedMotion)
	else
		if sun then Regent.reset(rec) end
		planted, rate = evaluate(rec, now, clock)
	end
	local drive = Drives[template] or YardDrive
	if template == "GildedConductor" and not drive.owns(rec) then drive = YardDrive end
	local custom, customRate = drive.pose(rec, now)
	if custom then
		rate = if template == "RimeAstronomer" then 31 else customRate
		planted = template == "RimeAstronomer" or template == "ButtressColossus"
			or template == "PurgeOverseer" or template == "MeridianSeer"
			or rec.cast ~= nil or rec.speed < 1.2 * rec.scale
	end
	local hold = false
	if reaction then
		local r, h = reaction.Pose(rec.model, rec.target, clock)
		if r then
			rate = math.max(rate, r)
		end
		hold = h == true -- Freeze / Stun keep the pose where the shell caught it
	end
	if custom and template == "RimeAstronomer" then
		rec.target[LEAN] = math.clamp(rec.target[LEAN], -0.32, 0.72)
		rec.target[NP] = math.clamp(rec.target[NP], -0.36, 0.1)
		rec.target[NY] = math.clamp(rec.target[NY], -0.41, 0.41)
	end
	if (not custom or template == "MeridianSeer") and not marshal and not liveSun and rec.joints[7] then
		articulate(rec, now, planted)
	end
	local alpha = 1 - math.exp(-rate * dt)
	local cur, target = rec.cur, rec.target
	if not hold then
		for i = 1, N do
			cur[i] += (target[i] - cur[i]) * alpha
		end
	end
	rec.plant += ((if planted then 1 else 0) - rec.plant) * alpha

	if rec.shutter then
		local c = rec.cast
		local closing = c ~= nil and c.family.shutter == true and now < c.impact - 0.02
		rec.shutterW += ((if closing then 1 else 0) - rec.shutterW) * (1 - math.exp(-25 * dt))
	end
	if rec.guardian then
		performFace(rec, now)
	end
	apply(rec)
	if marshal then
		Marshal.Apply(rec, dt, hold)
	elseif liveSun then
		Regent.finish(rec, dt)
	elseif custom then
		drive.solve(rec, now)
	end
	if template == "FurnaceWarden" then Drives.FurnaceWarden.cape(rec, dt) end
	-- BossChest slides the owner's fallen guardian off the chest's spot
	local clear = rec.model:GetAttribute("FallClear")
	if typeof(clear) == "Vector3" then
		local jf = root.CFrame * rec.joints[1].C0
		rec.joints[1].Transform = jf:Inverse() * CFrame.new(clear) * jf * rec.joints[1].Transform
	end
end

local function step(dt: number)
	local count = #order
	local camera = Workspace.CurrentCamera
	if count == 0 or not camera then
		return
	end
	local camPos = camera.CFrame.Position
	-- Studio review hold (EnemyCastFx.Freeze) keeps poses on the same frozen server time as the effects.
	local frozen = if RunService:IsStudio() then Workspace:GetAttribute("EnemyFxFrozenAt") else nil
	local now = if type(frozen) == "number" then frozen else Workspace:GetServerTimeNow()
	local clock = os.clock()
	frame += 1
	local budget = MAX_UPDATES
	for n = 0, count - 1 do
		-- Use the actor's slot for alternating frames. The loop offset n
		-- moves opposite to frame as the budget cursor advances.
		local slot = (cursor + n) % count + 1
		local rec = order[slot]
		rec.pending = math.min(rec.pending + dt, 0.25)
		if not rec.ready then
			if clock < rec.nextResolve then
				continue
			end
			resolve(rec)
			if not rec.ready then
				continue
			end
		end
		local root = rec.root :: BasePart
		local dist = (root.Position - camPos).Magnitude
		if dist > MAX_DISTANCE then
			if rec.face and rec.expressive then
				express(rec.face, 0, 0)
				rec.expressive = false
			end
			rec.lastPos, rec.pending = nil, 0
			continue
		end
		if budget <= 0 or (dist > HALF_RATE_DISTANCE and (frame + slot) % 2 == 1) then
			continue
		end
		budget -= 1
		update(rec, rec.pending, now, clock)
		rec.pending = 0
	end
	cursor = (cursor + 1) % count
end

local function track(inst: Instance)
	local model = if inst:IsA("Model") then inst else inst:FindFirstAncestorOfClass("Model")
	if not model or records[model] then
		return
	end
	owners[inst] = model
	local rec: Rec = {
		face = nil,
		expressive = false,
		model = model,
		root = nil,
		joints = {},
		shutter = nil,
		closed = -math.pi / 2,
		shutterW = 0,
		scale = 1,
		mirrored = false,
		stance = STANCES.neutral,
		cur = table.create(N, 0),
		target = table.create(N, 0),
		plant = 1,
		lastPos = nil,
		speed = 0,
		phase = 0,
		flinchAt = -math.huge,
		fieldKOAt = nil,
		guardian = false,
		hp = nil,
		cast = nil,
		conns = {},
		ready = false,
		nextResolve = 0,
		pending = 0,
		seed = (#order * 1.7) % TAU,
	}
	table.insert(rec.conns, model:GetAttributeChangedSignal("EnemyHP"):Connect(function()
		local hp = model:GetAttribute("EnemyHP")
		if type(hp) ~= "number" then
			return
		end
		if rec.hp and hp < rec.hp and model:GetAttribute("EnemyDefeated") ~= true then
			rec.flinchAt = os.clock()
		end
		rec.hp = hp
	end))
	table.insert(rec.conns, model:GetAttributeChangedSignal("EnemyGeneration"):Connect(function()
		-- A fresh life: drop the previous cast, flinch and K.O. state.
		local hp = model:GetAttribute("EnemyHP")
		rec.cast, rec.flinchAt = nil, -math.huge
		rec.fieldKOAt = nil
		if not rec.guardian then
			table.move(rec.stance, 1, N, 1, rec.cur)
			rec.plant = 1
		end
		rec.hp = if type(hp) == "number" then hp else nil
	end))
	records[model] = rec
	table.insert(order, rec)
	resolve(rec)
end

local function untrack(inst: Instance)
	local model = owners[inst]
	owners[inst] = nil
	local rec = model and records[model]
	if not (model and rec) then
		return
	end
	records[model] = nil
	for _, conn in rec.conns do
		conn:Disconnect()
	end
	if rec.ready then
		rest(rec)
	end
	local i = table.find(order, rec)
	if i then
		order[i] = order[#order]
		order[#order] = nil
	end
end

-- ── Staged rigs (client-only scenes) ────────────────────────────────────────────────────────────
-- The opening cinematic poses a local copy of a guardian. A staged rig is not tagged, reads no
-- server attributes and is never tracked by the loop above: the caller names a pose and steps it.
-- Pose names: a `cine*` pose below, a stance, or "<family>:windup" / "<family>:release".
local CINE: { [string]: Pose } = {
	-- Floating at rest, seal plates held in front (the sealHold stance, lifted off its feet).
	cineHover = P({ rP = 0.45, lP = 0.45, rO = -0.25, lO = -0.35, lean = -0.05, rhP = 0.08, lhP = -0.06 }),
	-- Diving forward, arms swept back.
	cineDash = P({ lean = 0.75, rP = -0.9, lP = -0.9, rO = 0.2, lO = 0.2, rhP = -0.55, lhP = -0.35, nP = -0.35 }),
	-- Seal plates (left arm) thrown across the body to take a hit.
	cineGuard = P({ lP = 1.55, lO = -0.55, rP = 0.35, rO = -0.1, lean = -0.12, yaw = 0.3, nY = -0.2, lhP = 0.2 }),
	-- Both arms driven forward behind the seal beam, weight low.
	cineBrace = P({ lP = 1.55, rP = 1.45, rO = -0.25, lO = -0.3, lean = 0.24, y = -0.2, lhP = 0.42, rhP = -0.36, nP = 0.1 }),
	-- The faceplate inclines toward the beam.
	cineLens = P({ lP = 1.5, rP = 1.4, rO = -0.25, lO = -0.3, lean = 0.1, nP = -0.08, y = -0.2, lhP = 0.3, rhP = -0.25 }),
	-- Standing tall with the arms a little out, after the win.
	cineTriumph = P({ rP = 0.2, lP = 0.2, rO = 0.5, lO = 0.5, lean = -0.14, nP = -0.22 }),
	-- Folding inward as the seal closes on itself.
	cineCollapse = P({ rP = 1.9, lP = 1.9, rO = -0.65, lO = -0.65, lean = 0.55, y = -0.5, nP = 0.5, rhP = 0.5, lhP = 0.5 }),
}

local function stagedPose(name: string, mirrored: boolean): Pose?
	local familyName, half = string.match(name, "^(%w+):(%a+)$")
	local pose: Pose? = nil
	if familyName then
		local f = FAMILIES[familyName]
		pose = f and (if half == "release" then f.release else f.windup)
	else
		pose = CINE[name] or STANCES[name]
	end
	return if pose and mirrored then mirror(pose) else pose
end

-- Returns { Set(name, seconds?), Step(dt), Destroy() } or nil while the skeleton is still streaming.
function EnemyAnimator.Stage(model: Model)
	local rec: any = { model = model, joints = {}, closed = 0, shutterW = 0, plant = 0, cur = P({}), ready = false }
	resolve(rec)
	if not rec.ready then
		return nil
	end
	rec.shutter = nil
	local from, goal = P({}), stagedPose("cineHover", rec.mirrored) or P({})
	local elapsed, duration = 0, 0
	local stage = {}
	function stage.Set(name: string, seconds: number?)
		local pose = stagedPose(name, rec.mirrored)
		if pose then
			from = table.clone(rec.cur)
			goal = pose
			elapsed, duration = 0, seconds or 0.2
		end
	end
	function stage.Step(dt: number)
		elapsed += dt
		lerpInto(rec.cur, from, goal, if duration <= 0 then 1 else smooth(elapsed / duration))
		apply(rec)
	end
	function stage.Destroy()
		rest(rec)
	end
	lerpInto(rec.cur, goal, goal, 1)
	apply(rec)
	return stage
end

function EnemyAnimator.Init(_context: any) end

function EnemyAnimator.Start()
	Settings.Start()
	reducedMotion = Settings.Reduced()
	Settings.Changed:Connect(function(name)
		if name == "ReducedEffects" or name == "ReducedMotionEnabled" then
			reducedMotion = Settings.Reduced()
		end
	end)
	for _, tag in { TAG, "SpectatorGuardian" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(track)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(untrack)
		for _, inst in CollectionService:GetTagged(tag) do
			track(inst)
		end
	end
	RunService.PreSimulation:Connect(step)
end

return EnemyAnimator
