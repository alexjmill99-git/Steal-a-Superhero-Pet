--!strict
-- Procedural R6 animation for streamed-in enemy actors (tag `BatEnemy`). No animation assets:
-- every RenderStepped this writes Motor6D.Transform on the six stock joints from the server state
-- (EnemyState/EnemyStateAt) and the active cast (EnemyCastMove → Roster.Moves[key].pose, timed by
-- EnemyCastLockAt / EnemyCastImpactAt / EnemyCastEndAt on the server clock). The leading limb
-- crosses the release beat at speed and reaches extension just after it. Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Roster = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Enemies"):WaitForChild("Roster"))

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
local N = #FIELDS
local INDEX: { [string]: number } = {}
for i, name in FIELDS do
	INDEX[name] = i
end
local Y, F, LEAN, YAW, ROLL, NP, NY = 1, 2, 3, 4, 5, 6, 7

-- Ability overhaul (package 5): an optional reaction overlay set by EnemyReaction. It runs only while
-- ReplicatedStorage.AbilityOverhaul is true; otherwise this module behaves exactly as before.
EnemyAnimator.PoseIndex = INDEX
local reaction: any = nil
local overhaul = ReplicatedStorage:GetAttribute("AbilityOverhaul") == true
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

-- ── Runtime ──────────────────────────────────────────────────────────────────────────────────────
local TAG = "BatEnemy"
local MAX_DISTANCE = 180 -- camera distance beyond which a rig is not animated
local HALF_RATE_DISTANCE = 90 -- beyond this, update every other frame
local MAX_UPDATES = 40 -- full rig updates per frame; the rest rotate into later frames
local STRIDE = 4.2 -- studs per run cycle at mob scale
local TAU = math.pi * 2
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

type Rec = {
	model: Model,
	root: BasePart?,
	joints: { Motor6D },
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
	if not (root and root:IsA("BasePart") and torso) then
		return
	end
	local joints = {}
	for i, name in JOINTS do
		local j = (if i == 1 then root else torso):FindFirstChild(name)
		if not (j and j:IsA("Motor6D")) then
			return
		end
		joints[i] = j
	end
	local shutter = model:FindFirstChild("LanternShutter", true)
	rec.shutter = if shutter and shutter:IsA("Motor6D") then shutter else nil
	local closed = rec.shutter and rec.shutter:GetAttribute("ClosedAngle")
	rec.closed = if type(closed) == "number" then closed else -math.pi / 2
	rec.root, rec.joints = root, joints
	local rigScale = model:GetAttribute("EnemyRigScale")
	rec.scale = if type(rigScale) == "number" and rigScale > 0 then rigScale else model:GetScale()
	rec.mirrored = model:GetAttribute("EnemyLeadSide") == "Left"
	local stance = STANCES[tostring(model:GetAttribute("EnemyStance") or "neutral")] or STANCES.neutral
	rec.stance = if rec.mirrored then mirror(stance) else stance
	local hp = model:GetAttribute("EnemyHP")
	rec.hp = if type(hp) == "number" then hp else nil
	rec.ready = true
end

local function rest(rec: Rec)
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
		recover = math.clamp(move.recover * 0.5, 0.25, 0.7),
		start = math.min(start, now),
		lock = lock,
		impact = impact,
		ending = ending,
		beats = beats,
	}
end

-- Lead-in → strike (peaks exactly at impact) → hold through the last beat → follow-through.
-- Returns whether the cast has fully recovered, and the smoothing rate to use.
local function castPose(rec: Rec, c: Cast, now: number, out: Pose): (boolean, number)
	local fam = c.family
	local leadP = if rec.mirrored then LP else RP
	local leadO = if rec.mirrored then LO else RO
	local strikeT = math.clamp(0.3 * c.windup, 0.08, 0.16)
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

-- Build this frame's target pose. Returns whether the feet are planted, and the smoothing rate.
local function evaluate(rec: Rec, now: number, clock: number): (boolean, number)
	local model, out = rec.model, rec.target
	local state = model:GetAttribute("EnemyState")
	local stateAtAttr = model:GetAttribute("EnemyStateAt")
	local stateAt = if type(stateAtAttr) == "number" then stateAtAttr else now
	if state == "KO" or state == "Dead" or model:GetAttribute("EnemyDefeated") == true then
		rec.cast = nil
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
			out[Y] += 0.45 * hop
			out[RO] += 0.35 * hop
			out[LO] += 0.35 * hop
			out[NP] -= 0.25 * hop
			out[LEAN] -= 0.1 * hop
			out[YAW] += 0.12 * math.sin(TAU * p)
		end
		local b = math.sin(clock * 2.1 + rec.seed)
		out[Y] += 0.03 * b
		out[RO] += 0.03 + 0.02 * b
		out[LO] += 0.03 + 0.02 * b
		out[NP] += 0.03 * math.sin(clock * 2.1 + rec.seed + 1)
	end

	local since = clock - rec.flinchAt
	if since < 0.28 then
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

local function apply(rec: Rec)
	local p, s, w = rec.cur, rec.scale, rec.plant
	local lean = p[LEAN]
	local f = p[F] + math.sin(lean) * w -- pivot the lean about the hips while planted
	local y = p[Y] - (1 - math.cos(lean)) * w
	local j = rec.joints
	local rootT = CFrame.new(0, -f * s, y * s) * CFrame.Angles(lean, p[ROLL], p[YAW])
	if overhaul and reaction then
		-- World-space reaction delta W (torso' = W * torso), carried into the root joint's frame.
		local w = reaction.Root(rec.model, rec.root, os.clock())
		if w then
			local jf = (rec.root :: BasePart).CFrame * j[1].C0
			rootT = jf:Inverse() * w * jf * rootT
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

	local planted, rate = evaluate(rec, now, clock)
	local hold = false
	if overhaul and reaction then
		local r, h = reaction.Pose(rec.model, rec.target, clock)
		if r then
			rate = math.max(rate, r)
		end
		hold = h == true -- Freeze / Stun keep the pose where the shell caught it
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
	apply(rec)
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
		local rec = order[(cursor + n) % count + 1]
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
			rec.lastPos, rec.pending = nil, 0
			continue
		end
		if budget <= 0 or (dist > HALF_RATE_DISTANCE and (frame + n) % 2 == 1) then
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

function EnemyAnimator.Init(_context: any) end

function EnemyAnimator.Start()
	ReplicatedStorage:GetAttributeChangedSignal("AbilityOverhaul"):Connect(function()
		overhaul = ReplicatedStorage:GetAttribute("AbilityOverhaul") == true
	end)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
	for _, inst in CollectionService:GetTagged(TAG) do
		track(inst)
	end
	RunService.RenderStepped:Connect(step)
end

return EnemyAnimator
