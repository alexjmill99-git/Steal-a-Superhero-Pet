-- Shared, data-driven pose controller for skinned pets built by the batch pipeline
-- (reference-analysis/build/production/pet-batch-pipeline.md, F1/F2).
-- A body-plan motion kind supplies the motion structure; the species' motion profile
-- (tools/pet_forge/batch/settings/<ID>.json -> BodyPlanProfiles) supplies every number.
-- The caller passes its own bone setter, so the same model-pivot basis PetController
-- already uses for Bone.Transform applies here.
--
-- Angles are degrees {pitch, yaw, roll} authored for the L side. R mirrors as
-- {pitch, -yaw, -roll}. Pose keys may name both sides as "Name{S}". Positions are studs
-- at authored scale; the setter applies the species' Scale. Side signs follow each
-- template's "sides": quadruped v1 uses L = +X; avian and every new template use L = -X.
--
-- Every driven bone eases toward its layered target through a damped spring (ported
-- from Kit7Poses, owner decision 28 Nov 2026), so tails, ears and wingtips lag and
-- overshoot. Profiles tune it with `springs` ({bone or Name{S} = stiffness, default = n};
-- 0 snaps a bone; `springs = false` snaps every bone), `spring_damping` and
-- `spring_cast_boost`.
--
-- Motion kinds are modules in BodyPlanKinds/<kind>.luau (one per kind, owned by its pilot),
-- built on BodyPlanCore helpers. An unknown kind is an error, never a silent fallthrough to
-- another body plan's motion. Kinds in STUB_KINDS only breathe, lean and lead with the head
-- until their pilot adds the module (template-pilot-handoff.md, Phase 0).

local BodyPlanPose = {}

local tau, rad = math.pi * 2, math.rad
local identity = CFrame.identity

local profilesModule = script.Parent:FindFirstChild("BodyPlanProfiles")
local Profiles = if profilesModule then require(profilesModule) else {}

local Core = require(script.Parent.BodyPlanCore)
local angles, offset, sided = Core.angles, Core.offset, Core.sided
local addPose, accent, finish, castBody = Core.addPose, Core.accent, Core.finish, Core.castBody

---------------------------------------------------------------- springs (from Kit7Poses)

local DAMPING = 0.72
local CAST_BOOST = 1.45
local SUBSTEP = 1 / 120

-- Kit 7 stiffness (rad/s) by bone; prefixes cover the jointed and new-template bones.
local STIFF = {
	Root = 18,
	Body = 17,
	Head = 19,
	FrontL = 26,
	FrontR = 26,
	HindL = 26,
	HindR = 26,
	TailBase = 17,
	TailArc = 13,
	TailTip = 10,
	EarL = 12,
	EarR = 12,
	WingL = 24,
	WingR = 24,
	WristL = 18,
	WristR = 18,
}
local STIFF_PREFIX = {
	{ "Front", 26 },
	{ "Hind", 26 },
	{ "Leg", 26 },
	{ "Arm", 24 },
	{ "Tail", 13 },
	{ "Ear", 12 },
	{ "Wing", 24 },
	{ "Wrist", 18 },
	{ "Fin", 16 },
	{ "Spine", 15 },
	{ "Neck", 18 },
	{ "Jaw", 30 },
	{ "Mid", 26 },
	{ "Forearm", 22 },
	{ "Blade", 20 },
	{ "Abdomen", 14 },
}
local DEFAULT_STIFF = 18

function BodyPlanPose.Stiffness(profile, bone)
	local custom = profile and profile.springs
	if custom then
		local v = custom[bone]
		if v == nil then
			local base, side = sided(bone)
			if side then
				v = custom[base .. "{S}"]
			end
		end
		if v ~= nil then
			return v
		end
		if custom.default ~= nil then
			return custom.default
		end
	end
	local v = STIFF[bone]
	if v then
		return v
	end
	for _, entry in STIFF_PREFIX do
		if bone:sub(1, #entry[1]) == entry[1] then
			return entry[2]
		end
	end
	return DEFAULT_STIFF
end

-- One damped spring step over dt for a 6-component state {rx, ry, rz, tx, ty, tz}.
-- Units are the caller's (Kit7Poses springs degrees; BodyPlanPose springs radians).
function BodyPlanPose.SpringStep(sp, target, w, zeta, dt)
	local x, v = sp.x, sp.v
	local steps = math.max(1, math.ceil(dt / SUBSTEP))
	local h = dt / steps
	local k, c = w * w, 2 * zeta * w
	for _ = 1, steps do
		for i = 1, 6 do
			v[i] += (k * (target[i] - x[i]) - c * v[i]) * h
			x[i] += v[i] * h
		end
	end
end

local scratch = { 0, 0, 0, 0, 0, 0 }

local function settle(p, state, poses, dt, casting, set)
	if p.springs == false then
		for bone, cf in poses do
			set(bone, cf)
		end
		return
	end
	local springs = state.springs
	local zeta = p.spring_damping or DAMPING
	local boost = if casting then (p.spring_cast_boost or CAST_BOOST) else 1
	for bone, cf in poses do
		local rx, ry, rz = cf:ToEulerAnglesXYZ()
		local pos = cf.Position
		local sp = springs[bone]
		if not sp then
			sp = { x = { rx, ry, rz, pos.X, pos.Y, pos.Z }, v = { 0, 0, 0, 0, 0, 0 } }
			springs[bone] = sp
		end
		local x = sp.x
		-- Unwrap each angle next to the spring's value so a target crossing +-pi never spins.
		scratch[1] = x[1] + ((rx - x[1] + math.pi) % tau - math.pi)
		scratch[2] = x[2] + ((ry - x[2] + math.pi) % tau - math.pi)
		scratch[3] = x[3] + ((rz - x[3] + math.pi) % tau - math.pi)
		scratch[4], scratch[5], scratch[6] = pos.X, pos.Y, pos.Z
		local w = BodyPlanPose.Stiffness(p, bone) * boost
		if w <= 0 or dt <= 0 then
			for i = 1, 6 do
				x[i] = scratch[i]
				sp.v[i] = 0
			end
			if w <= 0 then
				set(bone, cf)
				continue
			end
		else
			BodyPlanPose.SpringStep(sp, scratch, w, zeta, dt)
		end
		set(bone, CFrame.new(x[4], x[5], x[6]) * CFrame.Angles(x[1], x[2], x[3]))
	end
end

---------------------------------------------------------------- profiles and state

function BodyPlanPose.Get(species)
	return Profiles[species]
end

-- A profile that names its own rig counts only once that rig is in ReplicatedStorage, so a
-- species never drives its old atlas body with the new rig's motion during integration.
function BodyPlanPose.Has(species)
	local p = Profiles[species]
	if not p then
		return false
	end
	if type(p.rig) == "string" then
		return game:GetService("ReplicatedStorage"):FindFirstChild(p.rig) ~= nil
	end
	return true
end

-- The species' own converted rig in ReplicatedStorage (profile `rig`, from settings
-- rig.rig_name), or nil. PetController spawns it ahead of native and atlas bodies.
function BodyPlanPose.RigFor(species)
	local p = Profiles[species]
	local name = p and p.rig
	if type(name) ~= "string" then
		return nil
	end
	local rig = game:GetService("ReplicatedStorage"):FindFirstChild(name)
	return if rig and rig:IsA("Model") then rig else nil
end

-- Per-follower state: cycle phase, a smoothed signed turn rate and the bone springs.
function BodyPlanPose.State()
	return { phase = 0, turn = 0, yaw = nil, accentAt = nil, springs = {} }
end

-- Cast pose for one bone: windup at full load, follow-through at full release.
-- The weights come from the server cast clock (castWeights in PetController).
local function castPose(cast, bone, load, release)
	if not cast then
		return identity
	end
	local base, side = sided(bone)
	local key = if side then base .. "{S}" else bone
	local mirror = side == "R"
	local w = cast.windup and (cast.windup[bone] or cast.windup[key])
	local f = cast.follow and (cast.follow[bone] or cast.follow[key])
	return angles(w, load, mirror) * angles(f, release, mirror)
end

-- Returns an add(boneName, CFrame) accumulator so several layers compose.
local function layered()
	local poses = {}
	local function add(bone, cf)
		poses[bone] = (poses[bone] or identity) * cf
	end
	return add, poses
end

local function turnRate(state, look, dt)
	local yaw = math.atan2(-look.X, -look.Z)
	local rate = 0
	if state.yaw and dt > 0 then
		local d = (yaw - state.yaw + math.pi) % tau - math.pi
		rate = d / dt
	end
	state.yaw = yaw
	state.turn += (rate - state.turn) * math.min(1, dt / 0.15)
	return state.turn
end

-- Placeholder for a kind whose pilot has not authored its motion yet: breath, a turn lean
-- and a head lead, plus the profile's secondary, accent and cast layers. It warns once so
-- a pet never ships on it unnoticed.
local warned = {}
local function stub(kind)
	return function(p, state, input, add)
		if not warned[kind] then
			warned[kind] = true
			warn(("BodyPlanPose: motion kind '%s' is a Phase 0 stub; its pilot worker authors the motion"):format(kind))
		end
		local f, load, release, now = input.travel, input.load, input.release, input.now
		local cast = input.cast
		local plant = 1 - math.max(load, release)
		local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 2.4))
		local turn = math.clamp(state.turn / ((p.turn and p.turn.full_rate) or 3), -1, 1)
		local acc = accent(p, state, now, f < 0.15 and not cast)
		local amp = (p.breath and p.breath.amp) or 0.025
		local body = offset({ 0, amp * listen * plant, 0 }) * castBody(cast, load, release)
		add("Body", body * CFrame.Angles(0, 0, rad(-((p.turn and p.turn.lean_deg) or 0) * turn)))
		add("Head", CFrame.Angles(0, rad(((p.turn and p.turn.head_lead_deg) or 0) * turn), 0))
		finish(
			p,
			add,
			{ listen = listen * plant, step = math.sin(state.phase), travel = f, idle = 1 - f, accent = acc }
		)
	end
end

-- Motion kinds live in BodyPlanKinds/<kind>.luau, one module per kind, each owned by its
-- pilot. A kind listed in STUB_KINDS has no module yet and uses the stub; anything else is an
-- error, never a silent fallthrough. tools/pet_forge/batch/make_profiles.py reads this list
-- and the BodyPlanKinds folder, so keep STUB_KINDS on one line.
local STUB_KINDS = {}
local KindsFolder = script.Parent:FindFirstChild("BodyPlanKinds")
local loadedKinds = {}

local function motion(kind)
	local fn = loadedKinds[kind]
	if fn then
		return fn
	end
	local module = KindsFolder and KindsFolder:FindFirstChild(tostring(kind))
	if module and module:IsA("ModuleScript") then
		fn = require(module)
	elseif table.find(STUB_KINDS, kind) then
		fn = stub(kind)
	else
		error(("BodyPlanPose: unknown motion kind '%s'"):format(tostring(kind)), 3)
	end
	loadedKinds[kind] = fn
	return fn
end

local function recovery(p, add, now)
	local r = p.recovery
	local breath = math.sin(now * tau / (r.breath_period_s or 2.5))
	add("Body", CFrame.new(0, -(r.body_drop or 0.16) + (r.breath_amp or 0.022) * breath, 0))
	-- Offsets precede joint rotation so the mandible can slide under the upper lip.
	for bone, translation in r.offsets or {} do
		add(bone, offset(translation))
	end
	addPose(add, r.pose or {}, 1)
end

-- input: now, dt, travel (0..1 flight/travel weight), load, release (server cast clock
-- weights), castName, role, look (pivot LookVector). set(bone, CFrame) writes one bone.
function BodyPlanPose.Apply(species, state, input, set)
	local p = Profiles[species]
	if not p then
		return false
	end
	local kindFn = motion(p.kind)
	state.springs = state.springs or {}
	local dt = math.clamp(input.dt, 0, 0.1)
	local add, poses = layered()
	for _, bone in p.drives do
		add(bone, identity) -- every driven bone is written each frame, so no pose lingers
	end
	local f = input.travel
	local cyc = p.cycle
	if cyc.stride_studs and input.moved then
		-- Opt-in distance clock (b06-1210, E01 + birdstride): travel advances the gait by ground distance
		-- (input.moved, studs this frame) over a stride that grows with ground speed, stride_studs at
		-- stride_ref_speed (30) times (speed / ref) ^ stride_speed_exp (0 = fixed), clamped to
		-- stride_min_scale..stride_max_scale; idle keeps its time cycle. state.stride and state.groundSpeed
		-- are the live values; state.timePhase keeps the time clock for parts that must not follow the
		-- ground (a bird's wing beat). Profiles without stride_studs, and callers without moved, keep time.
		local moved = input.moved
		local gs = state.groundSpeed or 0
		if dt > 0 then
			gs += (moved / dt - gs) * math.min(1, dt / 0.15)
			state.groundSpeed = gs
		end
		local stride = cyc.stride_studs
		if cyc.stride_speed_exp then
			local k = (math.max(gs, 1e-3) / (cyc.stride_ref_speed or 30)) ^ cyc.stride_speed_exp
			stride *= math.clamp(k, cyc.stride_min_scale or 0.5, cyc.stride_max_scale or 1.5)
		end
		state.stride = stride
		state.timePhase = ((state.timePhase or state.phase) + dt * tau * ((1 - f) / cyc.idle_s + f / cyc.travel_s))
			% tau
		state.phase = (state.phase + dt * tau * (1 - f) / cyc.idle_s + tau * f * moved / stride) % tau
	else
		state.phase = (state.phase + dt * tau * ((1 - f) / p.cycle.idle_s + f / p.cycle.travel_s)) % tau
	end
	turnRate(state, input.look or -Vector3.zAxis, dt)
	if input.role == "Recovery" then
		recovery(p, add, input.now)
		settle(p, state, poses, dt, false, set)
		return true
	end
	local cast = input.castName and p.casts and p.casts[input.castName] or nil
	input.cast = cast
	kindFn(p, state, input, add)
	if cast then
		for _, bone in p.drives do
			add(bone, castPose(cast, bone, input.load, input.release))
		end
	end
	settle(p, state, poses, dt, cast ~= nil, set)
	return true
end

return BodyPlanPose
