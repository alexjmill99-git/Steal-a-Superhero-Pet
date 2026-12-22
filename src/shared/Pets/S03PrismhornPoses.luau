-- S03 Prismhorn cast performances for the reworked kit (pet ability overhaul, Phase 4 batch 1).
-- Kit: src/shared/Pets/AbilityKits/S03.luau. The skinned PrismhornJointedRig is driven by
-- BodyPlanProfiles/S03 (kind quadruped_jointed) at RenderPriority Character+1; the older PrismhornRig fallback by
-- PetController's legacy starter branch. The S03 species module (AbilitySpecies/S03) composes these performances on
-- top at Character+2, only while a migrated S03 pet cast is active, and the next frame's base write resets every
-- bone (lead decision, 30 Nov). No Kit7Poses hook. The old rig lacks the knee and paw bones, so those channels are
-- skipped there. L is the creature's left (-X) on the jointed rig and +X on the old one; outward() covers rolls.
-- Conventions are Kit7Poses': degrees in the follower pivot frame (facing -Z; +X pitches the front up and swings a
-- leg forward, +Y yaws left, +Z rolls the top left), translations in studs at body scale 1. t is seconds after
-- release (negative during the wind-up); wind runs 0..1 over the wind-up. Each returns its length after release.
-- Joints from the bighorn's anatomy: the horns ride Head, so every construct is thrown, butted or hooked by the head
-- and neck; the hind legs drive the charges and the rears; the front hooves stamp the cage and the dome down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Poses = {}

local sin, max, min, clamp = math.sin, math.max, math.min, math.clamp

local function smooth(x)
	local t = clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rises over [a, a+r], holds, falls over [b, b+f].
local function window(t, a, r, b, f)
	return smooth((t - a) / r) * (1 - smooth((t - b) / f))
end

local function add(p, bone, x, y, z, tx, ty, tz, w)
	w = w or 1
	local v = p[bone]
	v[1] += (x or 0) * w
	v[2] += (y or 0) * w
	v[3] += (z or 0) * w
	v[4] += (tx or 0) * w
	v[5] += (ty or 0) * w
	v[6] += (tz or 0) * w
end

local function fronts(p, x, w)
	add(p, "FrontL", x, 0, 0, 0, 0, 0, w)
	add(p, "FrontR", x, 0, 0, 0, 0, 0, w)
end

local function hinds(p, x, w)
	add(p, "HindL", x, 0, 0, 0, 0, 0, w)
	add(p, "HindR", x, 0, 0, 0, 0, 0, w)
end

-- Knees and paws. Pitch is added to both legs of a pair; a negative knee folds the hoof back under the body.
local function knees(p, which, lower, paw, w)
	for _, side in { "L", "R" } do
		add(p, which .. "Lower" .. side, lower, 0, 0, 0, 0, 0, w)
		add(p, which .. "Paw" .. side, paw, 0, 0, 0, 0, 0, w)
	end
end

-- Holds a planted hoof level: the paw cancels the pitch this performance put on the body and its leg. `planted`
-- runs 0..1 so a lifted or galloping leg keeps its own paw curl.
local function plant(p, which, planted)
	for _, side in { "L", "R" } do
		local pitch = p.Body[1] + p[which .. side][1] + p[which .. "Lower" .. side][1]
		add(p, which .. "Paw" .. side, -pitch, 0, 0, 0, 0, 0, planted)
	end
end

-- Roll sign that splays the left foreleg outward on whichever rig is live.
local function outward()
	return if ReplicatedStorage:FindFirstChild("PrismhornJointedRig") then 1 else -1
end

local perf = {}

-- M1 headbutt (side -1 left horn leads, +1 right): the head cocks up and to the side, the hind legs load, then the
-- whole body drives the horns down and forward through the skull's release and recoils.
local function headbutt(p, t, wind, side)
	local cock = if t < 0 then wind else max(0, 1 - t / 0.06)
	add(p, "Head", 26, 14 * side, -10 * side, 0, 0.1, 0.15, cock)
	add(p, "Body", 8, 6 * side, 0, 0, 0, 0.35, cock)
	hinds(p, -10, cock)
	fronts(p, 8, cock)
	knees(p, "Hind", -14, 0, cock) -- the hocks load behind the cocked horns
	knees(p, "Front", -14, 0, cock)
	local butt = window(t, 0, 0.04, 0.12, 0.2)
	add(p, "Head", -38, -10 * side, 12 * side, 0, -0.15, -0.45, butt)
	add(p, "Body", -10, -4 * side, 4 * side, 0, -0.1, -0.6, butt)
	fronts(p, -16, butt)
	hinds(p, 14, butt)
	knees(p, "Hind", -6, 0, butt)
	knees(p, "Front", -26, 0, butt) -- the knees give under the horns as they land
	plant(p, "Front", min(1, 3 * max(cock, butt)))
	plant(p, "Hind", 1)
	return 0.55
end

perf.Ram1 = function(p, t, wind)
	return headbutt(p, t, wind, -1)
end

perf.Ram2 = function(p, t, wind)
	return headbutt(p, t, wind, 1)
end

-- M1 finisher: a crouched, head-low coil, then two galloping strides (the Dash) with the horns levelled, a hard stop
-- that snaps the head up as the 14-tall skull flies on.
perf.Charge = function(p, t, wind, now)
	local coil = if t < 0 then wind else max(0, 1 - t / 0.05)
	add(p, "Body", -6, 0, 0, 0, -0.35, 0.45, coil)
	add(p, "Head", -24, 0, 0, 0, -0.1, 0.1, coil)
	hinds(p, 22, coil)
	fronts(p, -12, coil)
	knees(p, "Hind", -26, 0, coil)
	knees(p, "Front", -46, 0, coil) -- the forelegs fold under the coil
	local run = window(t, 0, 0.03, 0.18, 0.08)
	local stride = sin(now * 34)
	add(p, "Body", -8 + 4 * stride, 0, 0, 0, 0.12 + 0.15 * stride, -0.5, run)
	add(p, "Head", -32, 0, 0, 0, -0.1, -0.3, run)
	add(p, "FrontL", 34 * stride, 0, 0, 0, 0, 0, run)
	add(p, "FrontR", -34 * stride, 0, 0, 0, 0, 0, run)
	add(p, "HindL", -30 * stride, 0, 0, 0, 0, 0, run)
	add(p, "HindR", 30 * stride, 0, 0, 0, 0, 0, run)
	local swing = math.cos(now * 34)
	knees(p, "Front", -18, 0, run) -- gathered legs: the gallop skims the floor
	knees(p, "Hind", -18, 0, run)
	for _, side in { "L", "R" } do
		-- a knee folds while its leg swings forward and straightens for the strike
		local sgn = if side == "L" then 1 else -1
		local front, hind = max(0, swing * sgn), max(0, -swing * sgn)
		add(p, "FrontLower" .. side, -34 * front, 0, 0, 0, 0, 0, run)
		add(p, "FrontPaw" .. side, -18 * front, 0, 0, 0, 0, 0, run)
		add(p, "HindLower" .. side, -22 * hind, 0, 0, 0, 0, 0, run)
		add(p, "HindPaw" .. side, 16 * hind, 0, 0, 0, 0, 0, run)
	end
	local stop = window(t, 0.18, 0.04, 0.4, 0.25)
	add(p, "Head", 20, 0, 0, 0, 0.1, -0.2, stop)
	add(p, "Body", -10, 0, 0, 0, -0.1, -0.4, stop)
	fronts(p, -24, stop)
	hinds(p, 20, stop)
	knees(p, "Hind", -18, 0, stop) -- the haunches soak the stop while the forelegs brace straight
	plant(p, "Front", min(1, 3 * max(coil, stop)))
	plant(p, "Hind", 1 - run)
	return 0.75
end

-- E Split barrier: rears onto the hind legs, front hooves tucked, head high, gathering light into the horns; at
-- release it slams both hooves down and the dome snaps up; braced wide for the 0.5 s hold, head lowered behind the
-- horns; a hard upward head flick throws the panels out as blades.
perf.Barrier = function(p, t, wind, now)
	local rear = if t < 0 then smooth(wind / 0.85) else max(0, 1 - t / 0.06)
	add(p, "Body", 34, 0, 0, 0, 0.7, 0.4, rear)
	add(p, "Head", 18, 0, 0, 0, 0.15, 0, rear)
	fronts(p, 58, rear)
	hinds(p, -18, rear)
	knees(p, "Front", -56, -26, rear) -- forehooves tucked under the chest
	knees(p, "Hind", -16, 0, rear)
	local slam = window(t, 0, 0.05, 0.5, 0.12)
	local tremble = sin(now * 55) * window(t, 0.05, 0.05, 0.5, 0.1)
	add(p, "Body", -8, 0, 1.5 * tremble, 0, -0.3, 0, slam)
	add(p, "Head", -22, 0, 0, 0, -0.1, -0.15, slam)
	add(p, "FrontL", -14, 0, 10 * outward(), 0, 0, 0, slam)
	add(p, "FrontR", -14, 0, -10 * outward(), 0, 0, 0, slam)
	hinds(p, 10, slam)
	knees(p, "Hind", -12, 0, slam)
	knees(p, "Front", -30, 0, slam)
	local flick = window(t, 0.52, 0.05, 0.75, 0.45)
	add(p, "Head", 42, 0, 0, 0, 0.2, 0, flick)
	add(p, "Body", 10, 0, 0, 0, 0.15, 0.1, flick)
	fronts(p, 14, flick)
	knees(p, "Front", -20, -10, flick)
	plant(p, "Front", min(1, 3 * slam))
	plant(p, "Hind", 1)
	return 1.9
end

-- F Facet hinge: turns its head and shoulders toward the hinge side (left) and hooks the pane's edge with the near
-- horn; at release it whips the head across to the right, the door slamming with it, and braces on the front legs.
perf.Hinge = function(p, t, wind)
	local hook = if t < 0 then wind else max(0, 1 - t / 0.07)
	add(p, "Head", 6, 46, 18, 0, 0, 0, hook)
	add(p, "Body", 0, 22, 8, 0, 0, 0.15, hook)
	add(p, "FrontL", 10, 0, 0, 0, 0, 0, hook)
	add(p, "FrontLowerL", -38, 0, 0, 0, 0, 0, hook) -- the near forefoot lifts and curls as the horn takes the edge
	add(p, "FrontPawL", -18, 0, 0, 0, 0, 0, hook)
	hinds(p, -8, hook)
	knees(p, "Hind", -10, 0, hook)
	local slam = window(t, 0, 0.05, 0.35, 0.35)
	add(p, "Head", -16, -40, -16, 0, -0.1, -0.2, slam)
	add(p, "Body", -6, -18, -10, 0, -0.1, -0.25, slam)
	fronts(p, -18, slam)
	hinds(p, 12, slam)
	knees(p, "Hind", -16, 0, slam)
	knees(p, "Front", -22, 0, slam)
	plant(p, "Front", min(1, 3 * slam))
	plant(p, "Hind", 1)
	return 1.0
end

-- R Bevel lock: lowers the head and sweeps the horns in a circle as the six prisms rise, then jerks the head up as
-- their tips meet (release) and stamps both front hooves on the crush.
perf.Bevel = function(p, t, wind, now)
	local sweep = if t < 0 then wind else max(0, 1 - t / 0.06)
	add(p, "Head", -18, 28 * sin(now * 9), 0, 0, -0.1, 0, sweep)
	add(p, "Body", 4, 8 * sin(now * 9), 0, 0, 0, 0.1, sweep)
	knees(p, "Hind", -8, 0, sweep)
	local jerk = window(t, 0, 0.04, 0.22, 0.2)
	add(p, "Head", 34, 0, 0, 0, 0.15, 0, jerk)
	add(p, "Body", 16, 0, 0, 0, 0.35, 0.1, jerk)
	fronts(p, 36, jerk)
	knees(p, "Front", -48, -22, jerk) -- both forehooves snap up with the head
	local stamp = window(t, 0.22, 0.04, 0.5, 0.35)
	fronts(p, -22, stamp)
	add(p, "Body", -10, 0, 0, 0, -0.25, -0.1, stamp)
	add(p, "Head", -20, 0, 0, 0, -0.1, -0.15, stamp)
	hinds(p, 8, stamp)
	knees(p, "Hind", -14, 0, stamp)
	knees(p, "Front", -30, 0, stamp)
	plant(p, "Front", min(1, 3 * stamp))
	plant(p, "Hind", 1)
	return 1.15
end

-- Q Vault of facets: rears to full height with the head thrown back while the vault assembles; holds the rear,
-- turning the horns slowly with the seven searchlights; tucks down tight as the vault implodes, then rears and
-- bellows at the burst.
perf.Vault = function(p, t, wind, now)
	local rear = if t < 0 then smooth(wind) else 1 - smooth((t - 1.55) / 0.12)
	add(p, "Body", 40, 0, 0, 0, 0.9, 0.5, rear)
	add(p, "Head", 30, 0, 0, 0, 0.2, 0, rear)
	fronts(p, 62, rear)
	hinds(p, -20, rear)
	knees(p, "Front", -62, -28, rear)
	knees(p, "Hind", -18, 0, rear)
	local search = window(t, 0.1, 0.2, 1.5, 0.15)
	add(p, "Head", 0, 24 * sin(now * 3.2), 10 * sin(now * 3.2), 0, 0, 0, search)
	add(p, "FrontLowerL", -14 * sin(now * 5), 0, 0, 0, 0, 0, search) -- the raised forehooves paw the air
	add(p, "FrontLowerR", 14 * sin(now * 5), 0, 0, 0, 0, 0, search)
	local tuck = window(t, 1.55, 0.08, 1.85, 0.06)
	add(p, "Body", -14, 0, 0, 0, -0.45, 0.2, tuck)
	add(p, "Head", -36, 0, 0, 0, -0.2, 0.1, tuck)
	fronts(p, -10, tuck)
	hinds(p, 24, tuck)
	knees(p, "Hind", -34, 0, tuck) -- folds tight as the vault implodes
	knees(p, "Front", -52, 0, tuck)
	local bellow = window(t, 1.9, 0.05, 2.35, 0.5)
	add(p, "Body", 26, 0, 0, 0, 0.5, 0.2, bellow)
	add(p, "Head", 40, 0, 0, 0, 0.2, 0, bellow)
	fronts(p, 40, bellow)
	knees(p, "Front", -46, -20, bellow)
	knees(p, "Hind", -14, 0, bellow)
	plant(p, "Front", min(1, 3 * tuck))
	plant(p, "Hind", 1)
	return 3.0
end

local BY_SLOT = { E = perf.Barrier, F = perf.Hinge, R = perf.Bevel, Q = perf.Vault }
local BEATS = { perf.Ram1, perf.Ram2, perf.Charge }

-- The performance for a slot and beat, or nil.
function Poses.For(slot, beat)
	if slot == "M1" then
		return BEATS[clamp(beat or 1, 1, #BEATS)]
	end
	return BY_SLOT[slot]
end

-- A fresh pose table: bone name -> { pitch, yaw, roll, tx, ty, tz }.
function Poses.Pose()
	return setmetatable({}, { __index = function(t, k)
		local v = { 0, 0, 0, 0, 0, 0 }
		rawset(t, k, v)
		return v
	end })
end

Poses.Performances = perf -- Studio review
Poses.Bones = { "Body", "Head", "FrontL", "FrontR", "HindL", "HindR", "FrontLowerL", "FrontLowerR", "FrontPawL", "FrontPawR",
	"HindLowerL", "HindLowerR", "HindPawL", "HindPawR" }

return Poses
