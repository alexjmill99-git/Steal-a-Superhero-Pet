--!nonstrict
-- S45 Starlace species hero layers (pet ability overhaul, Phase 4 batch 6). Loaded by CastDirector's species loader.
-- Template seam: the batch 5 skinned template (S13 seam: skinned body-plan rig, channel -> bone map, J3 Reduced fix,
-- K3 law 11 fix, SkySetPiece). Decisions: D:/Roblox/SuperheroPets/ability/S45/PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S45". The Cast Director draws the shared spectacle stack; this module
-- draws Starlace's stellar current: jagged violet bolts with white cores arching off the jaw onto small bursting stars
-- (M1), the relay's star-web hanging 26 high over the disc before every star detonates (E), the ribbon of light that
-- swims across the fan and the live wire it leaves (F), the current gate that runs the lane and back twice as bright
-- (R), and the Q: night falls, stars join into a great eel across the sky, and a lightning dragon 100 long uncoils,
-- winds a descending spiral rim to centre and bites its own tail in a white flash.
-- Every hero has a white-hot core or edge, a lit violet body and a blackberry (palette dark) haze or outline behind it.
--
-- The pet performs every move itself (the lead eel of the pack of four, re-posed at RenderPriority Character+2 after
-- PetController and BodyPlanPose through the channel map; the in-rig PackEcho moves the other three). Avatar casts
-- never pose the avatar: the bolts and the ribbon leave from the hand.
--
-- Hook "Relay" (server op `nodes` + init `gain`): abilityKit.hook.nodes = { lit, added, spent, max }; the lights are
-- drawn from the owner's AbilityHook<key> counters.Nodes as five star pips on the lead eel's Node1-5 bones (avatar: an
-- arc behind the shoulders). Server chain hops (CastPulse `chain`) draw a hop arc and a small star at each node.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
-- The Q's night goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus species systems from /Game/AbilityLib/Species/S45
-- (NS_JawSpark, NS_StarPop, NS_StarDetonate, NS_RibbonTrail, NS_CurrentFront, NS_StarField, NS_EelArc, NS_CircuitFlash,
-- NS_NightHaze), registered by the generated Vfx/S45StarlaceNiagara module as library "Starlace" once baked.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Library = require(Shared:WaitForChild("Vfx"):WaitForChild("AbilityLibrary"))
local MeshKit = require(Shared:WaitForChild("Vfx"):WaitForChild("MeshKit"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local SkySetPiece = require(controllers:WaitForChild("SkySetPiece"))
-- Retrofit G04 (9 Dec): bolts and lines as Beams (AbilitySoftLine), star hearts as orbs (AbilitySoftOrb), the F eel as
-- copies of the pet's own body (AbilityRigDouble). Each is optional: without it the move keeps its old parts.
local function optionalController(name)
	local m = controllers:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, r = pcall(require, m)
		if ok then
			return r
		end
	end
	return nil
end
local Line = optionalController("AbilitySoftLine")
local Orb = optionalController("AbilitySoftOrb")
local RigDouble = optionalController("AbilityRigDouble")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S45StarlaceNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Starlace (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Starlace = Library.Starlace or entries
		end
	end
end

local PetController
do
	local module = controllers:FindFirstChild("PetController")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			PetController = result
		end
	end
end

local KIT_ID = "S45"
-- Species art palette (Decisions): star-white core and arc edges, lit violet bodies, deep violet, blackberry dark (the
-- palette dark, never near-black) for haze and outlines, gold-white stars (Tier 3 third accent), night for the Q sky.
-- `lime` is the ROLE edge role (pale lilac Neon), `grey` a dusk violet, `cloud`/`black` the night nebula.
local ART = {
	core = Color3.fromRGB(246, 244, 255),
	saturated = Color3.fromRGB(122, 80, 255),
	deep = Color3.fromRGB(74, 38, 176),
	dark = Color3.fromRGB(46, 18, 72),
	complement = Color3.fromRGB(236, 206, 130),
	lime = Color3.fromRGB(214, 198, 255),
	grey = Color3.fromRGB(70, 52, 104),
	cloud = Color3.fromRGB(34, 16, 56),
	black = Color3.fromRGB(22, 12, 40),
	gold = Color3.fromRGB(255, 232, 168),
}
local SPECIES_LIB = "Starlace"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (batch 6 template: the channel -> bone map and the fallback groups are in the head part) ──
-- Cast performance (StarlacePackRig, serpent pack of four; skinned body-plan seam from S13)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The lead eel performs every move (never hidden). Bone names repeat in each eel: boneKey scopes them, so a plain name
-- is the lead eel's bone and the pack's are "E2.Head" ... "E4.TailTip" (the joined module's boneRigFor keys bones by
-- boneKey through the build's --sub). Channels (model space, the pet faces -Z): +X pitch lifts the front, yaw turns
-- left/right, Jaw -X opens. Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local function boneKey(d)
	local m = d:FindFirstAncestorWhichIsA("Model")
	local n = m and string.match(m.Name, "^PackEel(%d+)$")
	return if n then ("E" .. n .. "." .. d.Name) else d.Name
end
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	Jaw = { { "Jaw", 1 } },
	S1 = { { "Spine1", 1 } },
	S2 = { { "Spine2", 1 } },
	S3 = { { "Spine3", 1 } },
	S4 = { { "Spine4", 1 } },
	Tail = { { "TailBase", 0.6 }, { "TailTip", 0.4 } },
	FinL = { { "FinL", 1 } },
	FinR = { { "FinR", 1 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", Jaw = "Jaw", S1 = "Spine1", S2 = "Spine2", S3 = "Spine3", S4 = "Spine4", Tail = "Tail", FinL = "FinL", FinR = "FinR" }
local GROUP_ORDER = { "Body", "Spine1", "Spine2", "Spine3", "Spine4", "Tail", "Head", "Jaw", "FinL", "FinR" }
-- ownPart's default colour when a call passes none (batch 6: the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- caster key -> node-light cue { userId, kind, speciesId, lit, changedAt, parts }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, cues = 0, hops = 0, eelSegments = 0, hiddenFrames = 0,
}
Species.Stats = stats

-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────
local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	-- Batch 4 template defect (L08, 2 Dec): the Director answered "Full" at acceptance for a Reduced Effects player,
	-- so the local player's ReducedEffects attribute wins; the Director's answer is used otherwise.
	if localPlayer and localPlayer:GetAttribute("ReducedEffects") == true then
		cast.q = "Reduced"
		return "Reduced"
	end
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
end

local function reduceFlashes()
	local ok, r = pcall(CastDirector.ReduceFlashes)
	return ok and r == true
end

local function smooth(x)
	local u = clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

local function ramp(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return smooth((t - a) / (b - a))
end

local function lin(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return clamp((t - a) / (b - a), 0, 1)
end

local function outBack(x)
	local u = clamp(x, 0, 1)
	local c = 1.9
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

-- 0 -> 1 -> 0 spike at `at`: rises over `up`, falls over `down`.
local function spike(t, at, up, down)
	if t < at - up or t > at + down then
		return 0
	end
	if t <= at then
		return smooth(1 - (at - t) / up)
	end
	return 1 - smooth((t - at) / down)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function right(d)
	return Vector3.new(-d.Z, 0, d.X)
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

local function cameraPos()
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

-- A frame at `p` whose -Z faces the camera in plan, turned `turn` degrees off it (no flat camera cards: the
-- comic stars are crossed in pairs and turned off the view axis).
local function facingCamera(p, turn)
	local toCam = unitFlat(cameraPos() - p)
	local cf = CFrame.lookAt(p, p + toCam)
	return if turn then cf * CFrame.Angles(0, rad(turn), 0) else cf
end

-- ── Law 11 (warnings win): S13's per-part pass with the S30/S39 probe-plan test (G16) ───────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }
local liveWarnings = {}
local liveWarningFloor = nil

local function refreshWarnings()
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	liveWarningFloor = nil
	local first = liveWarnings[1]
	if first then
		local o = first:GetAttribute("WarningOrigin")
		liveWarningFloor = if typeof(o) == "Vector3" then o.Y else first.Position.Y
	end
end

local function insideWarningPlan(w, pos)
	local o = w:GetAttribute("WarningOrigin")
	if typeof(o) ~= "Vector3" then
		return false
	end
	local f = Vector3.new(pos.X - o.X, 0, pos.Z - o.Z)
	if w:GetAttribute("WarningShape") == "Lane" then
		local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
		d = Vector3.new(d.X, 0, d.Z)
		if d.Magnitude < 1e-3 then
			return false
		end
		d = d.Unit
		local along = f:Dot(d)
		local across = math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X)))
		return along >= 0 and along <= (w:GetAttribute("WarningLength") or 0) and across <= (w:GetAttribute("WarningWidth") or 0) / 2
	end
	local r = w:GetAttribute("WarningRadius") or 0
	local inner = w:GetAttribute("WarningInner") or 0
	return f.Magnitude <= r and f.Magnitude >= inner
end

local function probeFactor(part)
	if not liveWarningFloor then
		return 1
	end
	if part.Position.Y - part.Size.Y * 0.5 >= liveWarningFloor + LAW11_LOW then
		return 1
	end
	local pos = part.Position
	for _, w in liveWarnings do
		if w.Parent and insideWarningPlan(w, pos) then
			return 0.35
		end
	end
	return 1
end

local function warningOpacity(position, anyHeight)
	local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
	return if ok and type(k) == "number" then k else 1
end

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	local y = floorY or p.Y
	return math.min(warningOpacity(Vector3.new(p.X, y + 0.5, p.Z), true), warningOpacity(Vector3.new(p.X, y + 3, p.Z), true))
end

local function partFactor(part, floorY)
	-- law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
				Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
				f = math.min(f, law11Factor(cf * c, floorY))
				if f < 1 then
					break
				end
			end
		end
	end
	return math.min(f, probeFactor(part))
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local f = partFactor(h.Part, floorY)
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded += 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local f = if part.Transparency < 1 then partFactor(part, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded += 1
	elseif rec then
		law11Own[part] = nil
	end
end

local function law11Pass(cast)
	local floorY = cast.floorY or 0
	for _, h in cast.handles do
		law11Handle(h, floorY)
	end
	for _, part in cast.own do
		law11Part(part, floorY)
	end
	for _, h in cast.softHandles or {} do
		law11Handle(h, floorY)
	end
end

-- ── Kit stand-ins (legacy-29 phase 2, claude-legacy29-p2b-1211) ─────────────────────────────────────
-- A table that answers Size, CFrame, Position, Transparency, Color, Parent and Destroy like a Part and draws its box as
-- a pooled kit mesh or a Beam: pane = GlassPane on the box's XY face (thin on Z, pivot at its bottom edge); bar =
-- BeamCylinder along the box's longest axis (or opts.axis), a third wider (it draws about 1/1.33 of its box); orb =
-- SphereShell at the smallest axis (as a Ball draws); flat = a Beam in the box's XY plane (length X, width Y); ribbon = a
-- camera-facing Beam along the longest axis (or opts.axis). A refused mesh falls back to opts.fallback ("flat" or
-- "ribbon"), or returns nil so the caller keeps its Part. `_h.Part` is the drawn mesh (law 11 probes test it).
local KitStand = {}
local KIT_MESH = { pane = "GlassPane", bar = "BeamCylinder", orb = "SphereShell" }
local KIT_ENERGY = { [Enum.Material.Neon] = true, [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true }
local KIT_PARK = CFrame.new(0, -4096, 0)

local function kitLong(size, axis)
	if axis == "X" or (axis == nil and size.X >= size.Y and size.X >= size.Z) then
		return size.X, size.Y, size.Z, CFrame.Angles(0, 0, -math.pi / 2), Vector3.xAxis
	elseif axis == "Z" or (axis == nil and size.Z >= size.Y) then
		return size.Z, size.X, size.Y, CFrame.Angles(math.pi / 2, 0, 0), Vector3.zAxis
	end
	return size.Y, size.X, size.Z, CFrame.identity, Vector3.yAxis
end

local function kitDraw(s)
	local size, cf = s._size, s._cf
	local h = s._h
	if h then
		if h.released then
			return
		end
		if s.kind == "pane" then
			h:SetSize(size)
			h:PivotTo(cf * CFrame.new(0, -size.Y * 0.5, 0))
		elseif s.kind == "bar" then
			local len, w1, w2, rot = kitLong(size, s.axis)
			h:SetSize(Vector3.new(math.max(0.05, w1 * 1.33), math.max(0.05, len), math.max(0.05, w2 * 1.33)))
			h:PivotTo(cf * rot * CFrame.new(0, -len * 0.5, 0))
		else
			local d = math.max(0.05, math.min(size.X, size.Y, size.Z))
			h:SetSize(Vector3.new(d, d, d))
			h:PivotTo(cf)
		end
		return
	end
	local b = s._beam
	if not b then
		return
	end
	local len, axisLocal, w
	if s.kind == "flat" then
		len, axisLocal, w = size.X, Vector3.xAxis, size.Y
	else
		local l, w1, w2, _, ax = kitLong(size, s.axis)
		len, axisLocal, w = l, ax, math.max(w1, w2)
	end
	local half = cf:VectorToWorldSpace(axisLocal) * (len * 0.5)
	local p0, p1 = cf.Position - half, cf.Position + half
	if s.kind == "flat" then
		s._a0.WorldCFrame = CFrame.fromMatrix(p0, cf.ZVector, cf.YVector)
		s._a1.WorldCFrame = CFrame.fromMatrix(p1, cf.ZVector, cf.YVector)
	else
		s._a0.WorldPosition, s._a1.WorldPosition = p0, p1
	end
	local ww = w * s.widthK
	b.Width0, b.Width1 = ww, ww
end

local function kitAlpha(s)
	local t = math.clamp(s._tr, 0, 1)
	if s._h then
		if not s._h.released then
			s._h:SetTransparency(t)
		end
	elseif s._beam then
		s._beam.Transparency = NumberSequence.new(t)
	end
end

KitStand.__index = function(s, k)
	if k == "CFrame" then
		return s._cf
	elseif k == "Position" then
		return s._cf.Position
	elseif k == "Size" then
		return s._size
	elseif k == "Transparency" then
		return s._tr
	elseif k == "Color" then
		return s._color
	elseif k == "Parent" then
		return if s._dead then nil else Workspace
	end
	return KitStand[k]
end

KitStand.__newindex = function(s, k, v)
	if s._dead then
		return
	end
	if k == "CFrame" then
		s._cf = v
		kitDraw(s)
	elseif k == "Size" then
		s._size = v
		kitDraw(s)
	elseif k == "Transparency" then
		s._tr = v
		kitAlpha(s)
	elseif k == "Color" then
		s._color = v
		if s._h then
			if not s._h.released then
				s._h:SetColor(v)
			end
		elseif s._beam then
			s._beam.Color = ColorSequence.new(v)
		end
	elseif k ~= "Parent" then
		rawset(s, k, v) -- Material, Shape, Name ...: kept, not drawn
	end
end

function KitStand.Destroy(s)
	if s._dead then
		return
	end
	s._dead = true
	if s._h then
		pcall(function()
			s._h:Release()
		end)
	end
	if s._beam then
		s._beam:Destroy()
		s._a0:Destroy()
		s._a1:Destroy()
	end
end

function KitStand.GetAttribute()
	return nil
end

function KitStand.SetAttribute() end

-- The drawn instance for a law 11 probe: the pooled mesh, or the stand-in itself (its box) for a Beam.
local function kitDrawn(p)
	if typeof(p) ~= "Instance" and p._h and not p._h.released and p._h.Part then
		return p._h.Part
	end
	return p
end

-- opts: { castId, quality, lifetime, fallback, axis, outline, outlineColor, emission, brightness, unlit, zOffset, widthK, name }
local function kitStand(kind, color, material, opts)
	opts = opts or {}
	local s = { kind = kind, axis = opts.axis or false, widthK = opts.widthK or 1, _size = Vector3.one, _cf = KIT_PARK, _tr = 1,
		_color = color, _dead = false, _h = false, _beam = false, _a0 = false, _a1 = false }
	if s.axis == false then
		s.axis = nil
	end
	local meshName = KIT_MESH[kind]
	if meshName and Pool then
		local energy = KIT_ENERGY[material] == true
		local ok, h = pcall(Pool.Acquire, meshName, { castId = opts.castId, quality = opts.quality, lifetime = opts.lifetime or 40,
			material = if energy then material else Enum.Material.Neon, color = color, outline = opts.outline or false,
			outlineColor = opts.outlineColor, transparency = 1, size = Vector3.one, cframe = KIT_PARK })
		if ok and h then
			if not energy and material then
				h.Part.Material = material
			end
			s._h = h
		end
	end
	if not s._h then
		local fb = if meshName then opts.fallback else kind
		if fb ~= "flat" and fb ~= "ribbon" then
			return nil
		end
		s.kind = fb
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "KitStandA0", "KitStandA1"
		a0.Parent, a1.Parent = Workspace.Terrain, Workspace.Terrain
		local b = Instance.new("Beam")
		b.Name = opts.name or "KitStand"
		b.Attachment0, b.Attachment1 = a0, a1
		b.FaceCamera = fb == "ribbon"
		b.Segments = 1
		local glow = opts.emission or (if material == Enum.Material.Neon then 0.6 else 0)
		b.LightEmission = glow
		b.LightInfluence = if glow > 0 or opts.unlit then 0 else 1
		b.Brightness = if glow > 0 then (opts.brightness or 4) else 1
		b.ZOffset = opts.zOffset or 0
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new(1)
		b.Width0, b.Width1 = 0, 0
		b.Parent = Workspace.Terrain
		s._beam, s._a0, s._a1 = b, a0, a1
	end
	return setmetatable(s, KitStand)
end

-- BulkMoveTo for a list that may hold stand-ins.
local function kitBulkMove(parts, frames)
	local ps, fs = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(ps, p)
			table.insert(fs, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #ps > 0 then
		Workspace:BulkMoveTo(ps, fs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- legacy-29 phase 2: a polyline leg Line cannot follow (R's floor rivers, Q's flank crawl, F's live wire) is one
-- camera-facing Beam ribbon per old block (white core toward the camera, violet sheath, unlit blackberry haze behind),
-- kept in cast.own so the per-part law 11 pass fades it exactly as it faded the block.
local function ownRibbon(cast, material, color, zOffset)
	local s = kitStand("ribbon", color, material, { axis = "Z", zOffset = zOffset or 0, unlit = material ~= Enum.Material.Neon, name = "S45Leg" })
	table.insert(cast.own, s)
	return s
end

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("StarlaceFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "StarlaceFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

local function ownPart(cast, shape, material, color, extra)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = getFolder()
	end
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or OWN_DEFAULT_COLOR
	part.Transparency = 0
	part.LocalTransparencyModifier = 0 -- a recycled form part may carry the near-camera fade
	part.CFrame = PARK
	part.Size = Vector3.new(1, 1, 1)
	part.Reflectance = 0
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		if typeof(part) ~= "Instance" then
			part:Destroy() -- a Beam stand-in (ownRibbon)
			continue
		end
		if part:GetAttribute("Shape") == "silhouette" then
			part:Destroy()
		else
			part.CFrame = PARK
			if part.Parent ~= folder then
				part.Parent = getFolder()
			end
			local shape = part:GetAttribute("Shape") or "block"
			partFree[shape] = partFree[shape] or {}
			table.insert(partFree[shape], part)
		end
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120 -- leak guard only; endCast on the cast clock releases everything (G19)
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- A species burst with a shared stand-in drawn alongside until the species sheet exists (never instead of it).
local function speciesBurst(cast, effect, opts, fallback)
	local lib = Library[SPECIES_LIB]
	if lib and lib[effect] then
		return burst(cast, SPECIES_LIB, effect, opts)
	end
	if fallback then
		local f = table.clone(opts)
		return burst(cast, fallback[1], fallback[2], f)
	end
	return nil
end

local function stopFlip(h)
	if h then
		pcall(Flip.Stop, h)
	end
end

-- ── Scheduler ────────────────────────────────────────────────────────────────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

local function rngFor(cast, salt)
	local seed = 0
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Enemy lookup (same tag and attribute as EnemyReaction) ────────────────────────────────────────
local enemyById = {}
local function findEnemy(enemyId)
	local model = enemyById[enemyId]
	if model and model.Parent and model:GetAttribute("EnemyId") == enemyId then
		return model
	end
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		local id = m:GetAttribute("EnemyId")
		if type(id) == "string" then
			enemyById[id] = m
		end
	end
	model = enemyById[enemyId]
	return if model and model.Parent then model else nil
end

local extentsCache = setmetatable({}, { __mode = "k" })
local function enemyTop(model)
	local ext = extentsCache[model]
	if not ext then
		local ok, size = pcall(model.GetExtentsSize, model)
		ext = if ok then size else Vector3.new(4, 5, 4)
		extentsCache[model] = ext
	end
	local ok, pivot = pcall(model.GetPivot, model)
	local p = if ok then pivot.Position else Vector3.zero
	return p, ext
end


-- (BONE_MAP, GROUP_MAP and GROUP_ORDER are in the head part.)

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- Pet performance on the rig: deltas per channel at cast time t. The lead eel performs every move itself (never
-- hidden); the head leads (profile lead_note). Joints that start each move (Decisions): M1 the tail coils and the whip
-- runs tail -> jaw, the jaw snapping open at the release; E it rears, jaw wide, and bites down on the release; F it
-- coils back into a tight S and lunges with a fast swim wave; R the tail lifts, a pulse runs tail -> jaw, then back
-- jaw -> tail twice as hard; Q the head lifts to the sky (calling the stars), then it coils and snaps its jaw on its own
-- tail tip at the bite.
local SPINE = { "S1", "S2", "S3", "S4", "Tail" }

-- A travelling yaw wave along the spine: amplitude `amp` deg, phase `ph`, `k` radians of lag per joint, `dir` 1 runs
-- head -> tail, -1 runs tail -> head.
local function spineWave(out, amp, ph, k, dir)
	for i, ch in SPINE do
		local j = if dir > 0 then i - 1 else #SPINE - i
		local a = amp * math.sin(ph - j * k) * (0.7 + 0.3 * (i / #SPINE))
		out[ch] = (out[ch] or CFrame.identity) * ang(0, a, 0)
	end
end

local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.25, E + 0.35) -- everything eases back to rest over the tail's end
	if slot == "M1" then
		local beat = cast.beat or 1
		local side = if beat == 2 then -1 else 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.04))
		local whip = ramp(t, R - 0.04, C + 0.05) * settle
		-- coil: the tail and rear spine cock to one side; the whip runs tail -> jaw through the release
		out.S3 = ang(0, 18 * side * load, 0)
		out.S4 = ang(0, 26 * side * load, 0)
		out.Tail = ang(0, 34 * side * load, 0)
		local ph = (t - R) * 22
		spineWave(out, (if beat == 3 then 24 else 16) * whip * (1 - ramp(t, C + 0.1, E)), ph, 0.9, -1)
		out.Head = ang(-8 * load + (if beat == 3 then 14 else 6) * whip, -10 * side * load + 12 * side * whip, 0)
		out.Jaw = pitch(-6 * load - 30 * spike(t, C, 0.06, 0.22))
		out.Body = CFrame.new(0, (if beat == 3 then 0.6 else 0.25) * whip, -0.15 * whip) * ang(if beat == 3 then 10 * whip else 0, 0, 0)
		out.FinL, out.FinR = ang(0, 0, -20 * whip), ang(0, 0, 20 * whip)
	elseif slot == "E" then
		local rear = ramp(t, W, R - 0.06) * (1 - ramp(t, R + 0.02, R + 0.16))
		local bite = ramp(t, R - 0.05, R + 0.06) * settle
		local hum = math.sin((t - C) * 30) * ramp(t, C, C + 0.1) * (1 - ramp(t, C + 0.7, C + 1.0))
		out.Body = CFrame.new(0, 0.9 * rear, 0.3 * rear) * pitch(24 * rear - 6 * bite)
		out.Head = pitch(28 * rear - 18 * bite + 3 * hum)
		out.Jaw = pitch(-34 * rear - 18 * spike(t, R + 0.02, 0.05, 0.3))
		out.S1, out.S2 = pitch(-10 * rear), pitch(-8 * rear)
		out.S3, out.S4 = ang(0, 4 * hum, 0), ang(0, -4 * hum, 0)
		out.Tail = ang(-12 * rear, 10 * hum, 0)
		out.FinL, out.FinR = ang(30 * bite, 0, -40 * rear), ang(30 * bite, 0, 40 * rear)
	elseif slot == "F" then
		local coil = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.05))
		local lunge = ramp(t, R - 0.05, R + 0.05) * (1 - ramp(t, C + 0.3, C + 0.7))
		-- the tight S of the coil, then a fast swim wave head -> tail while it lunges
		out.S1, out.S2 = ang(0, -22 * coil, 0), ang(0, 26 * coil, 0)
		out.S3, out.S4 = ang(0, -26 * coil, 0), ang(0, 22 * coil, 0)
		out.Tail = ang(0, -18 * coil, 0)
		spineWave(out, 20 * lunge, (t - R) * 26, 1.0, 1)
		out.Body = CFrame.new(0, 0.3 * lunge, 0.6 * coil - 0.8 * lunge) * pitch(6 * lunge)
		out.Head = ang(8 * coil - 6 * lunge, 0, 0)
		out.Jaw = pitch(-14 * lunge)
		out.FinL, out.FinR = ang(-25 * lunge, 0, -15 * lunge), ang(-25 * lunge, 0, 15 * lunge)
	elseif slot == "R" then
		local lift = ramp(t, W, R - 0.05) * (1 - ramp(t, R, R + 0.15))
		-- pulse out: tail -> jaw at the release; pulse back: jaw -> tail twice as hard on the return (part 2)
		local parts = info.parts or {}
		local back = (parts[2] and parts[2].at) or (C + 0.75)
		local out1 = spike(t, R + 0.05, 0.08, 0.35)
		local out2 = spike(t, back, 0.06, 0.45)
		out.Tail = pitch(-28 * lift) * ang(0, 14 * math.sin((t - R) * 18) * out1, 0)
		out.S4 = pitch(-12 * lift)
		spineWave(out, 12 * out1 + 26 * out2, (t - R) * 24, 0.8, if t < back - 0.05 then -1 else 1)
		out.Head = pitch(8 * lift - 10 * out2)
		out.Jaw = pitch(-10 * lift - 24 * out1 - 32 * out2)
		out.Body = CFrame.new(0, 0.2 * out2, 0) * pitch(-4 * out2)
		out.FinL, out.FinR = ang(20 * out2, 0, -30 * out2), ang(20 * out2, 0, 30 * out2)
	elseif slot == "Q" then
		local call = ramp(t, W, W + 0.6) * (1 - ramp(t, R - 0.4, R))
		local coil = ramp(t, R - 0.4, R + 0.1) * settle
		local parts = info.parts or {}
		local biteAt = (parts[3] and parts[3].at) or (C + 1.6)
		local bite = spike(t, biteAt, 0.08, 0.5)
		out.Body = CFrame.new(0, 0.8 * call, 0) * pitch(14 * call)
		out.Head = pitch(36 * call - 6 * coil) * ang(0, 30 * bite, 0)
		out.Jaw = pitch(-30 * call - 26 * spike(t, biteAt - 0.12, 0.1, 0.02) + 8 * bite)
		local curl = -16 * coil - 10 * bite
		out.S1, out.S2, out.S3, out.S4 = ang(0, curl, 0), ang(0, curl, 0), ang(0, curl, 0), ang(0, curl, 0)
		out.Tail = ang(0, curl - 12 * bite, 0)
		out.FinL, out.FinR = ang(0, 0, -30 * call), ang(0, 0, 30 * call)
	end
	return out
end

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones of a plan rig with the same model-pivot basis PetController's setBone uses, so the deltas (model space)
-- compose onto whatever BodyPlanPose wrote this frame. Driven bones multiply; the rest are written absolutely and
-- reset when no cast poses them.
local function boneRigFor(model, species)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[boneKey(d)] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {}, bones = bones }
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	rig.socket = bones.CastOrigin or bones.Head
	rig.tail = { bones.TailBase, bones.TailArc, bones.TailTip }
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local local_ = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * local_
			else
				entry.bone.Transform = local_
				rig.touched[entry.bone] = true
				seen[entry.bone] = true
			end
		end
	end
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

local rigCache = setmetatable({}, { __mode = "k" })

local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		local boneRig = boneRigFor(model, model:GetAttribute("SpeciesId") or KIT_ID)
		rigCache[model] = boneRig or false
		return boneRig
	end
	if not articulation or not art or not model.PrimaryPart then
		rigCache[model] = false
		return nil
	end
	local groups = {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		if motor and motor.Part1 == pivot then
			local pieces = {}
			local f = art:FindFirstChild(pivot.Name)
			for _, part in f and f:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces }
		end
	end
	local rig = { kind = "groups", groups = groups, root = model.PrimaryPart }
	rigCache[model] = rig
	return rig
end

local function orderedGroups(rig)
	if rig.ordered then
		return rig.ordered
	end
	local ordered, seen = {}, {}
	local function visit(g)
		if seen[g] then
			return
		end
		for _, other in rig.groups do
			if other.pivot == g.parentPivot then
				visit(other)
			end
		end
		seen[g] = true
		local own = { g.pivot }
		for _, part in g.pieces do
			table.insert(own, part)
		end
		g.own = own
		table.insert(ordered, g)
	end
	for _, name in GROUP_ORDER do
		if rig.groups[name] then
			visit(rig.groups[name])
		end
	end
	for _, g in rig.groups do
		visit(g)
	end
	rig.ordered = ordered
	for _, g in ordered do
		for _, other in ordered do
			if other.pivot == g.parentPivot then
				g.parent = other
			end
		end
	end
	return ordered
end

local scratchParts, scratchFrames = {}, {}
local function repose(model, deltas)
	local rig = rigFor(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		reposeBones(rig, deltas)
		return
	end
	-- Atlas fallback: channel deltas by group name, hierarchical, one BulkMoveTo.
	local byGroup = {}
	for channel, d in deltas do
		byGroup[GROUP_MAP[channel] or channel] = d
	end
	local ordered = orderedGroups(rig)
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = byGroup[g.name]
		local T = parentT
		if d then
			local pivot = g.pivot.Position
			local local_ = CFrame.new(pivot) * (rootRot * d * rootInv) * CFrame.new(-pivot)
			T = if parentT then parentT * local_ else local_
		end
		if T then
			transforms[g] = T
			for _, part in g.own do
				n += 1
				scratchParts[n] = part
				scratchFrames[n] = T * part.CFrame
			end
		end
	end
	if n == 0 then
		return
	end
	for i = #scratchParts, n + 1, -1 do
		scratchParts[i] = nil
		scratchFrames[i] = nil
	end
	Workspace:BulkMoveTo(scratchParts, scratchFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function companion(userId, species)
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if not companions then
		return nil
	end
	for _, model in companions:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == species then
			return model
		end
	end
	return nil
end

-- Hiding the pet while a beast form stands in for it: LocalTransparencyModifier on the client only, never a rig edit.
-- PetController writes its body's modifier every frame (arrival fade), so a hidden pet is hidden again each frame
-- after it (S04/S07 pattern), and restored once when no cast hides it.
local hiddenModels = setmetatable({}, { __mode = "k" }) -- model -> parts list
local function setModelHidden(model, hidden)
	local parts = hiddenModels[model]
	if hidden then
		if not parts then
			parts = {}
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			hiddenModels[model] = parts
		end
		for _, p in parts do
			p.LocalTransparencyModifier = 1
		end
	elseif parts then
		for _, p in parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		hiddenModels[model] = nil
	end
end

local function performPets()
	local started = os.clock()
	local owner = {}
	local hide = {}
	for _, cast in casts do
		if cast.casterKind == "pet" and not cast.ended then
			local model = cast.model
			if not model or not model.Parent then
				model = companion(cast.userId, cast.speciesId)
				cast.model = model
			end
			if model then
				local current = owner[model]
				if not current or cast.k.windupAt > current.k.windupAt then
					owner[model] = cast
				end
				local t = clockOf(cast)
				if cast.hideFrom and t >= cast.hideFrom and t < (cast.hideTo or 0) then
					hide[model] = true
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local deltas = performPet(cast, clockOf(cast))
		if next(deltas) then
			any = true
			repose(model, deltas)
		end
	end
	for model in hide do
		setModelHidden(model, true)
		stats.hiddenFrames += 1
	end
	for model in hiddenModels do
		if not hide[model] then
			setModelHidden(model, false)
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The cast socket: the pet's CastOrigin bone or the avatar's hand.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local rig = rigFor(model)
			local bone = rig and rig.kind == "bones" and rig.socket
			if bone then
				return bone.TransformedWorldCFrame.Position
			end
			local att = model:FindFirstChild("CastOrigin", true)
			if att and att:IsA("Attachment") then
				return att.WorldPosition
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 1.5
			end
		end
	else
		if PetController and PetController.GetSocket then
			local ok, s = pcall(PetController.GetSocket, cast.userId, "Hand", cast.speciesId)
			if ok and s then
				if typeof(s) == "Vector3" then
					return s
				elseif typeof(s) == "CFrame" then
					return s.Position
				elseif typeof(s) == "Instance" then
					if s:IsA("Attachment") then
						return s.WorldPosition
					elseif s:IsA("BasePart") then
						return s.Position
					elseif s:IsA("Bone") then
						return s.TransformedWorldCFrame.Position
					end
				end
			end
		end
		local owner = Players:GetPlayerByUserId(cast.userId)
		local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
		if hand then
			return hand.Position
		end
	end
	return cast.casterFloor + UP * 2.5
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Beast forms
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- A form is a chain of rigid segments (own Parts) posed from the cast clock. Authored in studs at scale 1 in the form's
-- frame: origin on the floor under the body, facing -Z, +Y up, +X right. seg = { name, parent, joint = CFrame (in the
-- parent's joint frame; rest rotation included), centre = Vector3 (part centre from its own joint), size, shape,
-- role }. Roles colour the part: body jungle green studded brick, deep (belly and limbs), stripe rust, edge lime Neon
-- (lit edges), hot white-hot Neon (claws, horn, fangs, knuckles), tail rust and tail2 grey (the mongoose's own tail,
-- kept by every form), eye white-hot, horn ivory, mon/mon2 (the true mongoose's own grizzled grey and rust).
-- Each form's Model carries one Highlight with a dark moss outline (the brick world's dark outline shell, law 5).
local ROLE = {
	body = { ART.saturated, Enum.Material.Plastic, true },
	deep = { ART.deep, Enum.Material.Plastic, false },
	stripe = { ART.complement, Enum.Material.Plastic, false },
	edge = { ART.lime, Enum.Material.Neon, false },
	hot = { ART.core, Enum.Material.Neon, false },
	eye = { ART.core, Enum.Material.Neon, false },
	tail = { ART.complement, Enum.Material.Plastic, false },
	tail2 = { ART.grey, Enum.Material.Plastic, false },
	horn = { Color3.fromRGB(226, 196, 150), Enum.Material.SmoothPlastic, false },
	mon = { Color3.fromRGB(132, 124, 112), Enum.Material.Plastic, true },
	mon2 = { ART.complement, Enum.Material.Plastic, false },
}

local FORMS = {}

local function seg(list, name, parent, jx, jy, jz, cx, cy, cz, sx, sy, sz, shape, role, rx, ry, rz)
	table.insert(list, {
		name = name,
		parent = parent,
		joint = CFrame.new(jx, jy, jz) * ang(rx, ry, rz),
		centre = Vector3.new(cx, cy, cz),
		size = Vector3.new(sx, sy, sz),
		shape = shape or "block",
		role = role or "body",
	})
end

-- Starlace builds no rigid beast forms (its creature heroes are path-following segment chains, see eelChain in the
-- look part); the form system stays for the Studio Debug probes, with FORMS empty.

-- Build a form's parts (own parts, in a Model with one slate outline Highlight). Returns the form or nil.
local function newForm(cast, kind, extra)
	local def = FORMS[kind]
	if not def then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Form_" .. kind
	model.Parent = getFolder()
	local reduced = qualityOf(cast) == "Reduced"
	local form = { kind = kind, def = def, model = model, parts = {}, scale = -1, cast = cast }
	for _, s in def.segs do
		local skip = reduced and s.optional == true
		if not skip then
			local r = ROLE[s.role] or ROLE.body
			local part = ownPart(cast, s.shape, r[2], r[1], extra)
			if part then
				part.Parent = model
				if r[3] then
					part.TopSurface = Enum.SurfaceType.Studs
				end
				form.parts[s.name] = part
			end
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.dark
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	form.highlight = hl
	stats.forms += 1
	table.insert(cast.forms, form)
	return form
end

-- Pose a form: root CFrame (floor, facing -Z), pose = { [seg] = CFrame delta at its joint }, scale (studs per unit).
local function drawForm(form, root, pose, scale)
	if not form or form.dead then
		return nil
	end
	local frames = {}
	local hidden = scale <= 0.02
	local resize = not hidden and math.abs(scale - form.scale) > 1e-3
	for _, s in form.def.segs do
		local parent = if s.parent then frames[s.parent] else root
		if parent then
			local j = s.joint
			local jf = parent * CFrame.new(j.Position * scale) * j.Rotation
			local d = pose and pose[s.name]
			if d then
				jf *= d
			end
			frames[s.name] = jf
			local part = form.parts[s.name]
			if part then
				if hidden then
					part.CFrame = PARK
				else
					if resize then
						part.Size = s.size * scale
					end
					part.CFrame = jf * CFrame.new(s.centre * scale)
				end
			end
		end
	end
	if resize then
		form.scale = scale
	end
	return frames
end

-- Size in and out: 0 before `inAt`, outBack to 1 over `dur`, back down to 0 after `outAt`.
local function shiftScale(t, inAt, outAt, dur)
	if t < inAt then
		return 0
	end
	local up = outBack(lin(t, inAt, inAt + (dur or 0.12)))
	if outAt and t > outAt then
		up *= 1 - smooth(lin(t, outAt, outAt + (dur or 0.12)))
	end
	return math.max(0, up)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function look(pos, facing)
	return CFrame.lookAt(pos, pos + unitFlat(facing))
end

-- Turn a flat direction by `deg` toward its right (FootprintTokens.Turn convention).
local function turnFlat(d, deg)
	local a = rad(deg)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

-- A pooled mesh in the species palette with the slate outline shell.
local function mesh(cast, name, color, material, size)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = true, outlineColor = ART.dark, size = size })
end

-- A pooled translucent haze (no outline): the deep palette haze behind a glowing water hero (law 5).
local function haze(cast, name, size)
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0.45, outline = false, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function partTimes(cast)
	local list = {}
	-- Studio (2 Dec): the payload's parts carry only `token`; each part's placed footprint is the kit footprint's
	-- `parts[index]` (MULTI) or the kit footprint itself (single shape), so attach it here.
	local kfp = cast.fp
	for _, p in cast.parts do
		if type(p.at) == "number" then
			if p.footprint == nil and type(kfp) == "table" then
				p.footprint = if kfp.kind == "multi" and kfp.parts then kfp.parts[p.index] else kfp
			end
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos` (CrescentThick/Thin sized chord x thickness x height).
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- The avatar caster's live floor point (its root). nil for pet casts or a missing root.
local function liveCasterFloor(cast)
	if cast.casterKind == "pet" then
		return nil
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return Vector3.new(root.Position.X, cast.floorY, root.Position.Z)
end

-- The caster's current floor point (pet: its model pivot; avatar: its root), or the acceptance floor.
local function casterNow(cast)
	local live = liveCasterFloor(cast)
	if live then
		return live
	end
	local model = cast.model
	if model and model.Parent then
		local ok, pivot = pcall(model.GetPivot, model)
		if ok then
			return Vector3.new(pivot.Position.X, cast.floorY, pivot.Position.Z)
		end
	end
	return cast.casterFloor
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Starlace's look: crackling bolts (white core, lit violet sheath, blackberry haze), four-point stars, the eel chain
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local HttpService = game:GetService("HttpService")

-- Points of a jagged bolt from `a` to `b`: `n` segments, lifted by a parabolic `arch` (studs at the middle), each inner
-- point jittered up to `jitter` across the bolt. `seed` re-rolls the crackle (pass floor(t * rate) for a live flicker).
-- ── Retrofit G04: shared soft sets per cast ───────────────────────────────────────────────────────
local function softError(cast, what, err)
	if not cast.softWarned then
		cast.softWarned = true
		warn("[S45] " .. what .. ": " .. tostring(err))
	end
end

local function lineSet(cast)
	if cast.lines == nil then
		cast.lines = false
		if Line and Line.Ready() then
			cast.lines = Line.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, floorY = cast.floorY, library = "Energy",
				strip = "BoltStrip", colour = { emissive = ART.saturated, core = ART.core, dark = ART.dark },
				warning = function(p)
					return warningOpacity(p, true)
				end,
				onError = function(err)
					softError(cast, "line", err)
				end })
		end
	end
	return cast.lines or nil
end

local function orbSet(cast)
	if cast.orbs == nil then
		cast.orbs = false
		if Orb and Orb.Ready() then
			cast.orbs = Orb.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.gold, core = ART.core, tint = ART.gold,
				onError = function(err)
					softError(cast, "orb", err)
				end })
		end
	end
	return cast.orbs or nil
end

-- A single-shell glowing bead (a star's heart, a dragon node) in place of a Neon ball; nil without the shared module.
local function bead(cast, colour)
	local set = orbSet(cast)
	local o = set and Orb.Add(set, { size = 2, core = false, shell = 0, glow = false, colour = colour })
	if o then
		cast.softHandles = cast.softHandles or {}
		table.insert(cast.softHandles, o.body)
	end
	return o
end

-- A pooled kit mesh in a material its kind refuses at acquire (SmoothPlastic haze on an energy mesh, Neon on a brick
-- body): acquired in the pool's own material, then switched (S48's lesson).
local function kitMesh(cast, name, colour, material, outline)
	local h = acquire(cast, name, { material = Enum.Material.Neon, color = colour, transparency = 1, outline = outline == true, outlineColor = ART.dark,
		size = Vector3.one })
	if not h then
		h = acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = colour, transparency = 1, outline = outline == true,
			outlineColor = ART.dark, size = Vector3.one })
	end
	if h and material then
		pcall(function()
			h.Part.Material = material
			h.Part.Reflectance = 0
		end)
	end
	return h
end

-- A haze sleeve segment: a SmoothPlastic BeamCylinder on the old block's box (p1 -> p2, width w).
local function placeCylinder(h, p1, p2, w, transparency)
	local len = (p2 - p1).Magnitude
	if len < 0.05 or transparency >= 0.99 or w <= 0.01 then
		hide(h)
		return
	end
	local size = Vector3.new(w * 1.05, len + w * 0.6, w * 1.05)
	local cf = CFrame.lookAt((p1 + p2) * 0.5, p2) * CFrame.Angles(math.pi / 2, 0, 0)
	h:SetSize(size)
	h:PivotTo(cf * CFrame.new(MeshKit.PivotLocal("BeamCylinder", size)))
	h:SetTransparency(transparency)
end

local function boltPoints(a, b, n, arch, jitter, seed, bow)
	local pts = table.create(n + 1)
	local d = b - a
	local side = d:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local upish = side:Cross(d)
	upish = if upish.Magnitude > 1e-3 then upish.Unit else UP
	local rng = Random.new(seed or 1)
	for i = 0, n do
		local u = i / n
		local p = a + d * u + UP * (arch * 4 * u * (1 - u)) + side * ((bow or 0) * 4 * u * (1 - u))
		if i > 0 and i < n then
			p += side * rng:NextNumber(-jitter, jitter) + upish * rng:NextNumber(-jitter, jitter) * 0.6
		end
		pts[i + 1] = p
	end
	return pts
end

-- A bolt: `n` segments of white Neon core, lit-violet Neon sheath and (Full, unless opts.noHaze) a blackberry haze.
-- Retrofit G04: the core and sheath are one Line bolt (the solid jagged body with its white middle under the strip's
-- strands); the haze is a SmoothPlastic BeamCylinder per old segment. opts.straight: a straight constellation line on
-- the BeamStrip; opts.split: two Line bolts meeting at the middle point (a bolt bowed sideways); opts.block: keep the
-- old Neon blocks (polylines Line cannot follow: R's floor rivers, Q's flank crawl; needs lead).
local function newBolt(cast, n, opts)
	opts = opts or {}
	local reduced = qualityOf(cast) == "Reduced"
	local set = not opts.block and lineSet(cast)
	if set then
		local colour = { emissive = opts.color or ART.saturated, core = opts.coreColor or ART.core, dark = ART.dark }
		local bo = { body = 1, colour = colour }
		if opts.straight then
			bo.bodyLegs, bo.strip, bo.library = 1, "BeamStrip", "Energy"
		end
		local b = { soft = true, n = n, straight = opts.straight, lines = { Line.Bolt(set, bo) }, haze = {}, core = {}, sheath = {},
			set = set, bo = bo, floorY = cast.floorY or 0, split = opts.split }
		if opts.split then
			b.lines[2] = Line.Bolt(set, bo)
		end
		if not reduced and not opts.noHaze then
			for i = 1, n do
				b.haze[i] = kitMesh(cast, "BeamCylinder", ART.dark, Enum.Material.SmoothPlastic, false)
			end
		end
		return b
	end
	local b = { core = {}, sheath = {}, haze = {}, n = n }
	for i = 1, n do
		if opts.block then
			b.core[i] = ownRibbon(cast, Enum.Material.Neon, opts.coreColor or ART.core, 0.2)
			b.sheath[i] = ownRibbon(cast, Enum.Material.Neon, opts.color or ART.saturated, 0)
			if not reduced and not opts.noHaze then
				b.haze[i] = ownRibbon(cast, Enum.Material.SmoothPlastic, ART.dark, -0.3)
			end
			continue
		end
		b.core[i] = ownPart(cast, "block", Enum.Material.Neon, opts.coreColor or ART.core, opts.extra)
		b.sheath[i] = ownPart(cast, "block", Enum.Material.Neon, opts.color or ART.saturated, opts.extra)
		if not reduced and not opts.noHaze then
			b.haze[i] = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.dark, opts.extra)
		end
	end
	return b
end

local function segment(part, p1, p2, w, transparency)
	if not part then
		return
	end
	local len = (p2 - p1).Magnitude
	if len < 0.05 or transparency >= 0.99 then
		part.CFrame = PARK
		return
	end
	part.Size = Vector3.new(w, w, len + w * 0.6)
	part.CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2)
	part.Transparency = transparency
end

local function hideBolt(b)
	if b.soft then
		for _, l in b.lines do
			Line.Hide(l)
		end
		for _, h in b.haze do
			hide(h)
		end
		return
	end
	for _, list in { b.core, b.sheath, b.haze } do
		for _, p in list do
			p.CFrame = PARK
		end
	end
end

-- Draw a bolt along `pts` (#pts == n + 1). widths: core, sheath, haze; fade 0..1 (1 = solid).
-- Retrofit G04: arch and jitter (the boltPoints that made pts) shape the Line bolt: bow = arch, amp = jitter.
local function drawBolt(b, pts, coreW, sheathW, hazeW, fade, arch, jitter)
	if b.soft then
		local n = #pts - 1
		if fade <= 0.01 or n < 1 then
			hideBolt(b)
			return
		end
		local cam = cameraPos()
		for i = 1, b.n do
			local h = b.haze[i]
			if h then
				local p1, p2 = pts[i], pts[i + 1]
				if not p1 or not p2 or hazeW <= 0 then
					hide(h)
				else
					local mid = (p1 + p2) * 0.5
					local off = if cam and (mid - cam).Magnitude > 1 then (mid - cam).Unit * (hazeW * 0.7) else Vector3.zero
					placeCylinder(h, p1 + off, p2 + off, hazeW, 1 - 0.45 * fade)
				end
			end
		end
		local o
		if b.straight then
			o = { alpha = fade, width = sheathW, body = sheathW * 1.15, amp = 0, t = os.clock() }
		else
			local amp = jitter or math.max(0.4, sheathW * 0.5)
			o = { alpha = fade, width = 1.6 * (2 * amp + sheathW), body = 1.15 * sheathW, amp = amp, kink = amp * 3, bow = arch or 0, t = os.clock() }
		end
		-- Law 11 per piece: Line fades a whole bolt by the warning under its lower end, where the old blocks faded only
		-- their low segments. A bolt that dips under the warning band (floor + 4) is posed as up to three pieces cut where
		-- it crosses the band: the low pieces fade with the warning, the high ones stay drawn.
		local band = b.floorY + 4.05
		if not b.straight and not b.split and n >= 2 and (pts[1].Y < band or pts[n + 1].Y < band) and math.max(pts[1].Y, pts[n + 1].Y, pts[n // 2 + 1].Y) >= band then
			local runs, cur = {}, { pts[1] }
			for i = 2, n + 1 do
				local p0, p1 = pts[i - 1], pts[i]
				if (p0.Y < band) ~= (p1.Y < band) and #runs < 2 then
					local c = p0:Lerp(p1, (band - p0.Y) / (p1.Y - p0.Y))
					table.insert(cur, c)
					table.insert(runs, cur)
					cur = { c }
				end
				table.insert(cur, p1)
			end
			table.insert(runs, cur)
			o.bow = 0
			for k = 1, 3 do
				local run = runs[k]
				if run and (run[#run] - run[1]).Magnitude > 0.1 then
					b.lines[k] = b.lines[k] or Line.Bolt(b.set, b.bo)
					Line.Pose(b.lines[k], run[1], run[#run], o)
				elseif b.lines[k] then
					Line.Hide(b.lines[k])
				end
			end
			return
		end
		for k = 3, 2, -1 do
			if b.lines[k] and not b.split then
				Line.Hide(b.lines[k])
			end
		end
		if b.lines[2] and b.split then
			local m = pts[n // 2 + 1]
			o.bow = (arch or 0) * 0.25
			Line.Pose(b.lines[1], pts[1], m, o)
			Line.Pose(b.lines[2], m, pts[n + 1], o)
		else
			Line.Pose(b.lines[1], pts[1], pts[n + 1], o)
		end
		return
	end
	local cam = cameraPos()
	for i = 1, b.n do
		local p1, p2 = pts[i], pts[i + 1]
		if not p1 or not p2 or fade <= 0.01 then
			for _, list in { b.core, b.sheath, b.haze } do
				if list[i] then
					list[i].CFrame = PARK
				end
			end
		else
			segment(b.core[i], p1, p2, coreW, 1 - fade)
			segment(b.sheath[i], p1, p2, sheathW, 1 - 0.5 * fade)
			if b.haze[i] then
				local mid = (p1 + p2) * 0.5
				local off = if cam and (mid - cam).Magnitude > 1 then (mid - cam).Unit * (hazeW * 0.7) else Vector3.zero
				segment(b.haze[i], p1 + off, p2 + off, hazeW, 1 - 0.45 * fade)
			end
		end
	end
end

-- A four-point star: a pooled StarBurst mesh (white core, deep violet outline) turned off the view axis, with a
-- gold-white Neon ball at its heart. Returns { mesh, ball }; place with drawStar.
local function newStar(cast, extra)
	local m = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = ART.saturated, transparency = 0, outline = true, outlineColor = ART.core, size = Vector3.one })
	local orb = bead(cast, ART.gold) -- retrofit G04: the gold heart is an orb
	local ball = if orb then nil else ownPart(cast, "ball", Enum.Material.Neon, ART.gold, extra)
	return { mesh = m, ball = ball, orb = orb }
end

local function drawStar(s, pos, size, fade, spin)
	if not s then
		return
	end
	if fade <= 0.01 or size <= 0.05 then
		hide(s.mesh)
		if s.orb then
			Orb.Hide(s.orb)
		end
		if s.ball then
			s.ball.CFrame = PARK
		end
		return
	end
	if s.mesh then
		s.mesh:SetSize(Vector3.new(size, size, size * 0.3))
		s.mesh:PivotTo(facingCamera(pos, 25) * CFrame.Angles(0, 0, spin or 0))
		s.mesh:SetTransparency(1 - fade)
	end
	if s.orb then
		Orb.Place(s.orb, pos, size * 0.38, fade)
	end
	if s.ball then
		s.ball.Size = Vector3.one * (size * 0.38)
		s.ball.CFrame = CFrame.new(pos)
		s.ball.Transparency = 1 - fade
	end
end

-- A small star bursting at `pos` (the M1 and hop stars): a StarBurst snapping open and fading over `life`.
local function popStar(cast, pos, size, life)
	local s = newStar(cast, 40)
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = outBack(lin(t, t0, t0 + 0.08))
		local fade = 1 - lin(t, t0 + life * 0.45, t0 + life)
		drawStar(s, pos, size * (0.3 + 0.7 * a), fade, (t - t0) * 3)
		return fade > 0
	end)
	speciesBurst(cast, "StarPop", { at = pos, size = size * 2.4, color = { emissive = ART.core, dark = ART.dark } }, { "Energy", "Starburst" })
end

-- A crackling arched bolt from `from()` to `to()` (functions of t, or Vector3s) between t0 and t1, growing out over
-- `grow` s; the crackle re-rolls 20 times a second.
local function arcBolt(cast, n, from, to, arch, t0, t1, grow, widths, opts)
	if (widths.bow or 0) ~= 0 then
		opts = table.clone(opts or {})
		opts.split = true
	end
	local b = newBolt(cast, n, opts)
	local salt = math.random(1, 1e6)
	element(cast, function(t)
		if t < t0 or t > t1 then
			hideBolt(b)
			return t <= t1
		end
		local a = if typeof(from) == "function" then from(t) else from
		local z = if typeof(to) == "function" then to(t) else to
		local g = smooth(lin(t, t0, t0 + grow))
		local tip = a:Lerp(z, g)
		local fade = 1 - lin(t, t1 - 0.12, t1)
		local pts = boltPoints(a, tip, n, arch * g, (widths.jitter or 1.2) * (0.6 + 0.4 * g), salt + math.floor(t * 20), (widths.bow or 0) * g)
		drawBolt(b, pts, widths[1], widths[2], widths[3], fade, arch * g, (widths.jitter or 1.2) * (0.6 + 0.4 * g))
		return true
	end)
	return b
end

-- A server chain hop (CastPulse chain): a hop arc (apex 5) from the last node to this one and a 3-tall star.
local function hop(cast, chain)
	if cast.ended or type(chain) ~= "table" or typeof(chain.to) ~= "Vector3" then
		return
	end
	local to = chain.to
	local from = if typeof(chain.from) == "Vector3" then chain.from else cast.casterFloor
	local t0 = clockOf(cast)
	arcBolt(cast, 5, from + UP * 2, to + UP * 1.2, 5, t0, t0 + 0.32, 0.06, { 0.35, 1.0, 1.6, jitter = 0.8 }, { noHaze = true, extra = 40 })
	popStar(cast, to + UP * 3, 3.4, 0.4)
	stats.hops += 1
end

-- ── The eel chain (F's ribbon, Q's dragon): segments that follow a path by arc length ─────────────────────────────
-- path = { pts = {Vector3}, s = {cumulative length}, zero = arc length of a = 0 }. posAt(path, a) clamps to its ends.
local function buildPath(points, zeroIndex)
	local s = table.create(#points)
	s[1] = 0
	for i = 2, #points do
		s[i] = s[i - 1] + (points[i] - points[i - 1]).Magnitude
	end
	return { pts = points, s = s, zero = s[zeroIndex or 1], total = s[#points] }
end

local function posAt(path, a)
	local x = a + path.zero
	local s, pts = path.s, path.pts
	if x <= 0 then
		return pts[1]
	elseif x >= path.total then
		return pts[#pts]
	end
	local lo, hi = 1, #s
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if s[mid] <= x then
			lo = mid
		else
			hi = mid
		end
	end
	local span = s[hi] - s[lo]
	return if span > 1e-6 then pts[lo]:Lerp(pts[hi], (x - s[lo]) / span) else pts[lo]
end

local M = {}

-- ── M1 Node zap: three body whips, each cracking a bolt off the jaw onto bursting stars ──────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local function src()
		return socketOf(cast)
	end
	-- Source: a spark gathers on the jaw (avatar: the hand) through the wind-up.
	at(cast, W + (R - W) * 0.3, function()
		speciesBurst(cast, "JawSpark", { at = src(), size = 7, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ChargeOrb" })
	end)
	local hold = C + 0.24
	if beat == 1 then
		-- One high arch, apex 9, landing 26 down the short lane (inside its 45 x 14.4).
		local land = o + dir * math.min(24, (fp.length or 45) - 4) + right(dir) * 2 + UP * 0.8
		arcBolt(cast, 8, src, land, 9, R - 0.02, hold + 0.12, 0.07, { 0.9, 2.4, 3.6, jitter = 1.0, bow = 3.5 })
		at(cast, C, function()
			popStar(cast, land + UP * 3.5, 7, 0.42)
			burst(cast, "Energy", "ArcCrawl", { at = land, size = 10, color = { emissive = ART.saturated, dark = ART.dark } })
		end)
	elseif beat == 2 then
		-- A forked bolt: one trunk to 9 up over the fan, splitting into two arms landing 18 out at -30 and +30 deg.
		local fork = o + dir * 8 + UP * 9
		local ends = { o + turnFlat(dir, -30) * 18 + UP * 0.8, o + turnFlat(dir, 30) * 18 + UP * 0.8 }
		arcBolt(cast, 4, src, fork, 2, R - 0.02, hold + 0.1, 0.04, { 0.85, 2.3, 3.4, jitter = 0.9 })
		for i, e in ends do
			arcBolt(cast, 5, fork, e, 2.5, R + 0.02, hold + 0.12, 0.06, { 0.75, 2.1, if reduced then 0 else 3.2, jitter = 1.1 }, { noHaze = i == 2 })
		end
		at(cast, C, function()
			for _, e in ends do
				popStar(cast, e + UP * 3.5, 6.5, 0.42)
			end
		end)
	else
		-- The finisher (rework r1, 3 Dec): a lightning strike. One jagged bolt falls from 22 up onto the main contact in
		-- front (the 14-tall star stands there); from the caster, bolts fork out ALONG THE GROUND across the fan to the
		-- enemies in the disc (fan directions when there are fewer), each with a side branch and a small star where it
		-- lands. Nothing stands round the caster: the forks lie on the floor (0.6-1.6 up).
		local radius = fp.radius or 16
		local front = o + dir * 9 + UP * 7
		local frontFloor = o + dir * 9
		-- the strike from above onto the main contact
		arcBolt(cast, 6, frontFloor + UP * 22 + right(dir) * 2, frontFloor + UP * 0.5, 0, R - 0.04, hold + 0.1, 0.05, { 1.0, 2.6, if reduced then 0 else 3.6, jitter = 1.3 })
		-- targets: enemies inside the disc (nearest first), then fan directions (no exact centre line: never end-on)
		local targets = {}
		for _, m in CollectionService:GetTagged(ENEMY_TAG) do
			local pp = if m:IsA("Model") then m.PrimaryPart or m:FindFirstChild("HumanoidRootPart") else (if m:IsA("BasePart") then m else nil)
			if pp then
				local flat = Vector3.new(pp.Position.X, cast.floorY, pp.Position.Z)
				local d = (flat - o).Magnitude
				if d > 3 and d < radius - 1.5 then
					table.insert(targets, { p = flat, d = d })
				end
			end
		end
		table.sort(targets, function(a, b)
			return a.d < b.d
		end)
		local NF = if reduced then 4 else 6
		local fan = { -70, 70, -42, 42, -14, 14 }
		local ends = {}
		for i = 1, NF do
			if targets[i] then
				ends[i] = targets[i].p + UP * 0.8
			else
				ends[i] = o + turnFlat(dir, fan[i]) * (radius - 3) + UP * 0.8
			end
		end
		for i, e in ends do
			local from = o + unitFlat(e - o, dir) * 1.5 + UP * 1.2
			arcBolt(cast, 7, from, e, 0.6, C - 0.03 + i * 0.012, hold + 0.16, 0.09, { 0.7, 1.9, if reduced or i > 3 then 0 else 2.8, jitter = 0.7 }, { extra = 60 })
			if not reduced then
				-- a side branch off the fork's middle, 25 deg out
				local mid = from:Lerp(e, 0.5)
				local away = turnFlat(unitFlat(e - o, dir), if i % 2 == 0 then 25 else -25)
				arcBolt(cast, 3, mid, mid + away * ((e - from).Magnitude * 0.35) - UP * 0.2, 0.4, C + 0.04 + i * 0.012, hold + 0.12, 0.06, { 0.4, 1.2, 0, jitter = 0.5 }, { noHaze = true, extra = 60 })
			end
			at(cast, C + 0.05 + i * 0.012, function()
				popStar(cast, e + UP * 2.2, 4.2, 0.42)
			end)
		end
		local big = newStar(cast, 60)
		element(cast, function(t)
			local a = outBack(lin(t, C - 0.02, C + 0.1))
			local fade = 1 - lin(t, C + 0.3, C + 0.55)
			if t < C - 0.02 then
				drawStar(big, front, 0, 0)
				return true
			end
			drawStar(big, front, 14 * a, fade, (t - C) * 2)
			return t < E
		end)
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = front, size = 14, color = { emissive = ART.core } })
			speciesBurst(cast, "StarDetonate", { at = front, size = 22, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
			burst(cast, "Impact", "ShockRingGround", { at = o, size = radius * 1.8, color = { emissive = ART.deep, dark = ART.dark } })
		end)
	end
end

-- ── E Starlace relay: the bolt draws a star-web route over the disc and back, it hangs, then every star detonates ────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local relay = parts[1] or { at = C, footprint = cast.fp }
	local det = (parts[2] and parts[2].at) or (C + 0.7)
	local o = cast.casterFloor
	local rgt = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local centre = (relay.footprint and relay.footprint.origin) or (o + dir * 24)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = ((relay.footprint and relay.footprint.radius) or 22) - 3
	-- Seven nodes in the disc (seeded), ordered as a snaking route: near-left, out to the far apex, back near-right.
	local rng = rngFor(cast, 45)
	local nodes = {}
	local count = if reduced then 5 else 7
	for i = 1, count do
		local a = rad(-150 + (i - 1) * (300 / (count - 1)) + rng:NextNumber(-12, 12))
		local r = radius * (0.55 + 0.4 * rng:NextNumber())
		local flatP = centre + (dir * -math.cos(a) + rgt * math.sin(a)) * r
		local ahead = (flatP - o):Dot(dir)
		local h = 3 + 21 * clamp((ahead - 4) / (radius * 2), 0, 1)
		table.insert(nodes, { floor = flatP, h = h })
	end
	-- the far node is the apex star, 26 up
	local apexI, best = 1, -math.huge
	for i, n in nodes do
		local ahead = (n.floor - o):Dot(dir)
		if ahead > best then
			apexI, best = i, ahead
		end
	end
	nodes[apexI].h = 26
	nodes[apexI].apex = true
	local hangAt = C + 0.4
	local dt = (hangAt - C) / (count + 1)
	for i, n in nodes do
		n.reach = C + i * dt
	end
	local function nodePos(n, t)
		local rise = smooth(lin(t, n.reach, n.reach + 0.22))
		local crackle = math.sin(t * 23 + n.h) * 0.25 * ramp(t, hangAt, hangAt + 0.1)
		return n.floor + UP * (1.2 + (n.h - 1.2) * rise + crackle)
	end
	local function srcAt(t)
		return if t < hangAt + 0.1 then socketOf(cast) else (o + UP * 2.5)
	end
	-- Lines: the route (source -> nodes -> back to the caster) plus two cross links: straight constellation lines.
	local lines = {}
	local route = { "src" }
	for i = 1, count do
		table.insert(route, i)
	end
	table.insert(route, "home")
	for i = 1, #route - 1 do
		table.insert(lines, { a = route[i], b = route[i + 1], t0 = C + (i - 1) * dt, t1 = C + i * dt })
	end
	table.insert(lines, { a = 1, b = 4, t0 = hangAt - 0.08, t1 = hangAt + 0.04 })
	table.insert(lines, { a = 2, b = 5, t0 = hangAt - 0.02, t1 = hangAt + 0.1 })
	if not reduced then
		table.insert(lines, { a = 3, b = 6, t0 = hangAt - 0.04, t1 = hangAt + 0.08 })
		table.insert(lines, { a = 4, b = 7, t0 = hangAt, t1 = hangAt + 0.12 })
	end
	for _, l in lines do
		l.b1 = newBolt(cast, 1, { extra = 50, straight = true })
	end
	local function endPoint(key, t)
		if key == "src" then
			return srcAt(t)
		elseif key == "home" then
			return o + UP * 2.5
		end
		return nodePos(nodes[key], t)
	end
	local flash = function(t)
		return spike(t, det, 0.05, 0.3)
	end
	element(cast, function(t)
		local gone = 1 - lin(t, det + 0.12, det + 0.45)
		for _, l in lines do
			if t < l.t0 or gone <= 0 then
				hideBolt(l.b1)
			else
				local a = endPoint(l.a, t)
				local b = endPoint(l.b, t)
				local g = smooth(lin(t, l.t0, l.t1))
				local f = flash(t)
				drawBolt(l.b1, { a, a:Lerp(b, g) }, 1.0 + 0.8 * f, 2.6 + 1.0 * f, 4.2, gone)
			end
		end
		return t < E
	end)
	-- The jumping bolt's head: a short crackling bolt riding the route's newest line.
	local head = newBolt(cast, 4, { noHaze = true, extra = 50 })
	element(cast, function(t)
		if t < C or t > hangAt + 0.05 then
			hideBolt(head)
			return t < E
		end
		local idx = math.clamp(math.floor((t - C) / dt) + 1, 1, #route - 1)
		local a = endPoint(route[idx], t)
		local b = endPoint(route[idx + 1], t)
		local g = smooth(lin(t, C + (idx - 1) * dt, C + idx * dt))
		local tip = a:Lerp(b, g)
		drawBolt(head, boltPoints(a:Lerp(b, math.max(0, g - 0.35)), tip, 4, 1.5, 1.2, math.floor(t * 30)), 0.7, 2.2, 0, 1, 1.5, 1.2)
		return t < E
	end)
	-- Stars: one per node (the apex 8, the rest 4-6), popping when the bolt reaches them, swelling at the detonation.
	for i, n in nodes do
		local s = newStar(cast, 50)
		local base = if n.apex then 11 else 6 + (n.h / 24) * 3
		element(cast, function(t)
			if t < n.reach then
				drawStar(s, nodePos(n, t), 0, 0)
				return t < E
			end
			local pop = outBack(lin(t, n.reach, n.reach + 0.1))
			local swell = outBack(lin(t, det, det + 0.12))
			local fade = 1 - lin(t, det + 0.2, det + 0.6)
			drawStar(s, nodePos(n, t), base * pop + (if n.apex then 7 else 5) * swell, fade, t * 1.5 + i)
			return t < E
		end)
		at(cast, n.reach, function()
			burst(cast, "Energy", "ArcCrawl", { at = n.floor + UP * 1.5, size = 8, color = { emissive = ART.saturated, dark = ART.dark } })
		end)
		at(cast, det + (i % 3) * 0.02, function()
			local p = nodePos(n, det)
			speciesBurst(cast, "StarDetonate", { at = p, size = if n.apex then 30 else 20, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
			if not reduced or n.apex then
				burst(cast, "Energy", "SparkShower", { at = p, size = 12, color = { emissive = ART.gold, dark = ART.dark } })
			end
		end)
	end
	-- Source: the jaw sparks through the wind-up; dark: a blackberry night haze behind the web while it hangs.
	at(cast, W + (R - W) * 0.25, function()
		speciesBurst(cast, "JawSpark", { at = socketOf(cast), size = 10, loopFor = math.max(0.3, R - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ChargeOrb" })
	end)
	at(cast, C + 0.1, function()
		speciesBurst(cast, "NightHaze", { at = centre + dir * radius * 0.6 + UP * 14, size = 60, loopFor = math.max(0.3, det + 0.4 - clockOf(cast)), color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	at(cast, det, function()
		burst(cast, "Impact", "ImpactFlash", { at = nodePos(nodes[apexI], det), size = 26, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2, color = { emissive = ART.deep, dark = ART.dark } })
	end)
end

-- ── F Open circuit: a ribbon of light swims an S across the fan, leaving a live wire ──────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local mv = type(k.movement) == "table" and k.movement or {}
	local reduced = qualityOf(cast) == "Reduced"
	local from = typeof(mv.from) == "Vector3" and Vector3.new(mv.from.X, cast.floorY, mv.from.Z) or cast.casterFloor
	local to = typeof(mv.to) == "Vector3" and Vector3.new(mv.to.X, cast.floorY, mv.to.Z) or (from + dir * 26)
	local ms = mv.start or R
	local swimEnd = math.max(C + 0.3, (mv.finish or (ms + 0.35)) + 0.1)
	-- The swim path: an S across the fan (lateral 12) arcing up to 14 high mid way; the wire is its floor shadow
	-- (lateral 6, inside the Burn lane's 13.6 width).
	local function air(u)
		return from + dir * (18 + 10 * u + 4 * math.sin(2 * math.pi * u)) + rgt * (-17 + 34 * u) + UP * (2.5 + 11.5 * math.sin(math.pi * math.clamp(u, 0, 1)))
	end
	-- The live wire IS the Burn lane (lead ruling 3 Dec): the server plants the Burn field (L-S x0.85) at the F part's
	-- footprint origin (the fan's vertex at the cast start, full1 edge data); the CastVerb Burn event carries its placed footprint and expiry (onEvent -> cast.burn).
	-- Until it arrives, the predicted lane: from the dash end along the cast aim, 42.5 x 13.6. The wire zigzags across
	-- the lane's full width over its full length, appears when the Burn is planted and lives exactly as long.
	local laneO = typeof(cast.fp.origin) == "Vector3" and cast.fp.origin or from -- the server plants it at the fan's vertex
	cast.burnPredicted = { origin = laneO, direction = dir, length = 42.5, width = 13.6 }
	cast.holdUntil = C + 3
	local function lane()
		local f = cast.burn and cast.burn.footprint
		if type(f) == "table" and typeof(f.origin) == "Vector3" and typeof(f.direction) == "Vector3" and f.length and f.width then
			return f
		end
		return cast.burnPredicted
	end
	local function wire(u)
		local f = lane()
		local d = unitFlat(f.direction, dir)
		local o = Vector3.new(f.origin.X, cast.floorY, f.origin.Z)
		return o + d * (f.length * math.clamp(u, 0, 1)) + right(d) * ((f.width * 0.5 - 1) * math.sin(2 * math.pi * 3 * u)) + UP * 0.8
	end
	local function burnStart()
		return (cast.burn and cast.burn.at) or C
	end
	local function burnEnd()
		return (cast.burn and cast.burn.expiresAt) or (C + 3)
	end
	local function headU(t)
		return 1.1 * smooth(lin(t, ms - 0.05, swimEnd))
	end
	-- Retrofit G04: the ribbon eel is a copy of the pet's own body (AbilityRigDouble) swimming the same S at the ribbon's
	-- length, with a white outline; the two afterimages are copies at half and a third alpha. Without the companion's body
	-- the old ribbon of blocks swims instead.
	local comp = RigDouble and companion(cast.userId, KIT_ID)
	local doubles = {}
	if comp then
		for copy = 1, (if reduced then 1 else 3) do
			local ok, d = pcall(RigDouble.FromCompanion, comp, { name = "StarlaceRibbon" .. copy, parent = getFolder() })
			if ok and d then
				table.insert(doubles, { d = d, lag = (copy - 1) * 0.08, alpha = ({ 1, 0.5, 0.3 })[copy] })
				cast.doubles = cast.doubles or {}
				table.insert(cast.doubles, d)
				d.model:PivotTo(PARK)
				if copy == 1 then
					local hl = Instance.new("Highlight")
					hl.FillTransparency = 1
					hl.OutlineColor = ART.core
					hl.OutlineTransparency = 0.05
					hl.DepthMode = Enum.HighlightDepthMode.Occluded
					hl.Adornee = d.model
					hl.Parent = d.model
				end
			elseif not ok then
				softError(cast, "rig double", d)
			end
		end
	end
	if #doubles > 0 then
		local span = (if reduced then 8 else 14) * 0.045 -- the ribbon's length along the swim (u)
		local full = 0 -- the ribbon's length along its curve, mid swim
		for q = 0, 13 do
			full += (air(0.5 - span * q / 14) - air(0.5 - span * (q + 1) / 14)).Magnitude
		end
		element(cast, function(t)
			local fade = 1 - lin(t, swimEnd, swimEnd + 0.35)
			for _, r in doubles do
				local uh = headU(t - r.lag)
				if uh <= 0.001 or fade <= 0 or t < ms - 0.05 then
					r.d.model:PivotTo(PARK)
				else
					local head = air(uh + 0.02)
					local tail = air(math.max(0, uh - span))
					local facing = head - tail
					if facing.Magnitude < 0.05 then
						facing = air(uh + 0.06) - head
					end
					local k = full / math.max(0.5, r.d.across)
					local mid = head - facing.Unit * (full * 0.5)
					RigDouble.Place(r.d, CFrame.lookAlong(mid - UP * (r.d.height * k * 0.5), facing.Unit), k)
					RigDouble.SetAlpha(r.d, 1 - r.alpha * fade * math.min(1, uh / span + 0.25))
					for _, e in r.d.parts do
						local f = partFactor(e.part, cast.floorY or 0)
						if f < 1 then
							e.part.Transparency = 1 - (1 - e.part.Transparency) * f
						end
					end
				end
			end
			return t < E
		end)
	end
	if #doubles == 0 then
	-- Ribbon: 14 flat twisting segments in a Model with one white outline Highlight (its lit edges); two afterimages.
	local n = if reduced then 8 else 14
	local SEG = 0.045
	local ribbons = {}
	for copy = 1, (if reduced then 1 else 3) do
		local model
		if copy == 1 then
			model = Instance.new("Model")
			model.Name = "Ribbon"
			model.Parent = getFolder()
			cast.models = cast.models or {}
			table.insert(cast.models, model)
			local hl = Instance.new("Highlight")
			hl.FillTransparency = 1
			hl.OutlineColor = ART.core
			hl.OutlineTransparency = 0.05
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = model
			hl.Parent = model
		end
		local segs = {}
		for i = 1, n do
			local p = ownPart(cast, "block", Enum.Material.Neon, if i % 2 == 0 then ART.saturated else ART.deep, 40)
			if p and model then
				p.Parent = model
			end
			segs[i] = p
		end
		ribbons[copy] = { segs = segs, lag = (copy - 1) * 0.08, alpha = ({ 1, 0.5, 0.3 })[copy] }
	end
	local skull = ownPart(cast, "block", Enum.Material.Neon, ART.deep, 40)
	local jaw = ownPart(cast, "block", Enum.Material.Neon, ART.saturated, 40)
	local eye = ownPart(cast, "ball", Enum.Material.Neon, ART.core, 40)
	element(cast, function(t)
		local fade = 1 - lin(t, swimEnd, swimEnd + 0.35)
		for _, r in ribbons do
			local uh = headU(t - r.lag)
			for i, p in r.segs do
				if p then
					local u = uh - (i - 1) * SEG
					if u <= 0.001 or fade <= 0 or t < ms - 0.05 then
						p.CFrame = PARK
					else
						local a, b = air(u), air(math.max(0, u - SEG))
						local w = 4 * (1 - 0.5 * ((i - 1) / n)) -- tapers to the tail
						p.Size = Vector3.new(w, 0.35, (a - b).Magnitude + 0.3)
						p.CFrame = CFrame.lookAt((a + b) * 0.5, a) * CFrame.Angles(0, 0, rad(35 * math.sin(t * 9 + i * 0.6)))
						p.Transparency = 1 - r.alpha * fade
					end
				end
			end
		end
		local uh = headU(t)
		if uh <= 0.001 or fade <= 0 then
			for _, p in { skull, jaw, eye } do
				p.CFrame = PARK
			end
		else
			local hp = air(uh + 0.02)
			local cf = CFrame.lookAt(hp, air(uh + 0.06))
			skull.Size = Vector3.new(3.2, 1.6, 3.4)
			skull.CFrame = cf
			skull.Transparency = 1 - fade
			jaw.Size = Vector3.new(2.6, 0.6, 3)
			jaw.CFrame = cf * CFrame.new(0, -1.0, -0.4) * CFrame.Angles(rad(-18 - 10 * math.sin(t * 20)), 0, 0)
			jaw.Transparency = 1 - fade
			eye.Size = Vector3.one * 0.9
			eye.CFrame = cf * CFrame.new(0, 0.5, -1.3)
			eye.Transparency = 1 - fade
		end
		return t < E
	end)
	end
	-- The live wire: 12 violet segments on the floor shadow of the swim, drawn behind the head, flashing white at the
	-- cut-line detonation; small white arcs crackle along it.
	local NW = if reduced then 12 else 18
	local wires = {}
	for i = 1, NW do
		wires[i] = ownRibbon(cast, Enum.Material.Neon, ART.saturated, 0)
	end
	local det = C + 0.3
	element(cast, function(t)
		local uh = smooth(lin(t, burnStart(), burnStart() + 0.2))
		local fl = spike(t, det, 0.04, 0.25)
		local fade = if t < burnStart() then 0 else 1 - lin(t, burnEnd() - 0.25, burnEnd())
		for i, p in wires do
			local u0, u1 = (i - 1) / NW, i / NW
			if u0 >= uh or fade <= 0 then
				p.CFrame = PARK
			else
				local a, b = wire(u0), wire(math.min(u1, uh))
				p.Size = Vector3.new(0.45 + 0.5 * fl, 0.45 + 0.5 * fl, (a - b).Magnitude + 0.3)
				p.CFrame = CFrame.lookAt((a + b) * 0.5, b)
				p.Color = ART.saturated:Lerp(ART.core, fl)
				p.Transparency = 1 - fade
			end
		end
		return t < burnEnd()
	end)
	if not reduced then
		for j = 1, 2 do
			local b = newBolt(cast, 3, { noHaze = true, extra = 40 })
			element(cast, function(t)
				local uh = smooth(lin(t, burnStart(), burnStart() + 0.2))
				if uh < 0.15 or t > burnEnd() - 0.25 then
					hideBolt(b)
					return t < burnEnd()
				end
				local rng = Random.new(math.floor(t * 12) * 7 + j)
				local u = rng:NextNumber(0.05, uh)
				local a = wire(u)
				local z = wire(math.min(uh, u + 0.08))
				drawBolt(b, boltPoints(a, z, 3, 2.2, 0.6, math.floor(t * 24) + j), 0.25, 0.7, 0, 1, 2.2, 0.6)
				return t < burnEnd()
			end)
		end
	end
	at(cast, W + (R - W) * 0.3, function()
		speciesBurst(cast, "JawSpark", { at = socketOf(cast), size = 8, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ChargeOrb" })
	end)
	at(cast, ms, function()
		speciesBurst(cast, "RibbonTrail", { at = function()
			return CFrame.new(air(math.min(1.1, headU(clockOf(cast)))))
		end, size = 18, loopFor = math.max(0.3, swimEnd - ms), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "HelixStrip" })
	end)
	at(cast, det, function()
		for i = 1, (if reduced then 2 else 4) do
			burst(cast, "Energy", "SparkShower", { at = wire(i / 5), size = 10, color = { emissive = ART.core, dark = ART.dark } })
		end
		burst(cast, "Energy", "ArcCrawl", { at = wire(0.5), size = 18, color = { emissive = ART.saturated, dark = ART.dark } })
	end)
end

-- ── R Reverse polarity: a current gate runs the lane, stops, flips and runs back twice as bright ───────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.75 }
	local o = cast.casterFloor
	local len = (p1.footprint and p1.footprint.length) or 70
	local width = (p1.footprint and p1.footprint.width) or 20
	local reduced = qualityOf(cast) == "Reduced"
	local outEnd = p1.at + 0.45
	local backEnd = p2.at + 0.35
	local function frontX(t)
		if t < p2.at then
			return 3 + (len - 5) * smooth(lin(t, p1.at - 0.05, outEnd))
		end
		return len - 2 - (len - 16) * smooth(lin(t, p2.at, backEnd))
	end
	-- Rework r1 (3 Dec): no standing bars. The current is a crackling bolt RIVER along the lane floor (low, meandering,
	-- branching) from the caster to the moving front; the front is a thin wall of two or three arched arcs across the
	-- lane (apex 16 out, 20 back). At the far end it stops, flips white-hot and runs back twice as bright (thicker white
	-- cores, more strands, brighter arcs), the river now running from the far end to the returning front.
	local NRIV = if reduced then 3 else 4
	local RSEG = if reduced then 7 else 10
	local rivers = {}
	for i = 1, NRIV do
		rivers[i] = newBolt(cast, RSEG, { noHaze = reduced or i % 2 == 0, extra = 120, block = true }) -- needs lead: a floor polyline
	end
	local NBR = if reduced then 0 else 4
	local branches = {}
	for i = 1, NBR do
		branches[i] = newBolt(cast, 3, { noHaze = true, extra = 120 })
	end
	local NARCH = if reduced then 2 else 3 -- out: the first two only
	local arches = {}
	for i = 1, NARCH do
		arches[i] = newBolt(cast, 7, { noHaze = true, extra = 120 })
	end
	local half = width * 0.5 - 1.5
	element(cast, function(t)
		local show = ramp(t, p1.at - 0.08, p1.at) * (1 - ramp(t, backEnd + 0.05, backEnd + 0.3))
		if show <= 0.01 then
			for _, list in { rivers, branches, arches } do
				for _, b in list do
					hideBolt(b)
				end
			end
			return t < E
		end
		local back = t >= p2.at - 0.05
		local flip = spike(t, p2.at - 0.1, 0.08, 0.2)
		local x = frontX(t)
		local x0, x1 = 3, x
		if back then
			x0, x1 = len - 2, x
		end
		local seed = math.floor(t * 18)
		local coreW = (if back then 0.95 else 0.45) + 0.5 * flip
		local sheathW = if back then 2.3 else 1.4
		-- the river strands: meandering across the lane width, hugging the floor
		for i, b in rivers do
			local lat0 = -half + (i - 0.5) * (2 * half / NRIV)
			local pts = table.create(RSEG + 1)
			local rng = Random.new(seed * 31 + i)
			for q = 0, RSEG do
				local u = q / RSEG
				local xx = x0 + (x1 - x0) * u
				local lat = lat0 + 2.2 * math.sin(xx * 0.18 + i * 1.7) + (if q > 0 and q < RSEG then rng:NextNumber(-1.9, 1.9) else 0)
				lat = clamp(lat, -half, half)
				pts[q + 1] = o + dir * xx + rgt * lat + UP * (0.7 + (if q > 0 and q < RSEG then rng:NextNumber(0, 0.7) else 0))
			end
			drawBolt(b, pts, coreW * 1.1, sheathW * 1.05, 2.6, show)
			for _, p in b.sheath do
				p.Color = if back then ART.saturated:Lerp(ART.core, 0.3) else ART.saturated
			end
		end
		-- branches: short forks leaving the river toward the lane's edges
		for j, b in branches do
			local rng = Random.new(seed * 17 + j * 5)
			local u = rng:NextNumber(0.15, 0.9)
			local xx = x0 + (x1 - x0) * u
			local side = if j % 2 == 0 then 1 else -1
			local a = o + dir * xx + rgt * (side * rng:NextNumber(0, half * 0.5)) + UP * 0.8
			local z = a + rgt * side * rng:NextNumber(3, 5.5) + dir * rng:NextNumber(-3, 3)
			local zl = clamp((z - o):Dot(rgt), -half, half)
			z = o + dir * (z - o):Dot(dir) + rgt * zl + UP * 0.7
			drawBolt(b, boltPoints(a, z, 3, 0.4, 0.5, seed + j * 9), coreW * 0.6, sheathW * 0.6, 0, show, 0.4, 0.5)
		end
		-- the front: a thin wall of arched arcs across the lane, apex 16 going out, 20 coming back
		local H = (if back then 8 else 5.5) * show
		for i, b in arches do
			if not back and i > 2 then
				hideBolt(b)
				continue
			end
			local xx = x - (i - 1) * 1.6 * (if back then -1 else 1)
			local base = o + dir * xx
			local A, Z = base - rgt * half + UP * 0.6, base + rgt * half + UP * 0.6
			local pts = boltPoints(A, Z, 7, H - 0.6 - (i - 1) * 2.5, 1.7, seed + i * 13)
			local f = if i == 1 then 1 else 0.75
			drawBolt(b, pts, coreW * f, sheathW * f * 0.8, 3.2, show * f, H - 0.6 - (i - 1) * 2.5, 1.7)
			for _, p in b.sheath do
				p.Color = if back then ART.saturated:Lerp(ART.core, 0.25) else ART.saturated
			end
		end
		return t < E
	end)
	at(cast, W + (R - W) * 0.3, function()
		speciesBurst(cast, "JawSpark", { at = socketOf(cast), size = 9, loopFor = math.max(0.3, R - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ChargeOrb" })
	end)
	at(cast, p1.at, function()
		speciesBurst(cast, "CurrentFront", { at = function()
			return CFrame.lookAt(o + dir * frontX(clockOf(cast)) + UP * 8, o + dir * (frontX(clockOf(cast)) + 1) + UP * 8)
		end, size = 26, loopFor = math.max(0.3, outEnd - p1.at), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "BeamStrip" })
	end)
	-- The stop: the current piles up at the far end and discharges upward, 5 (Reduced 3) jagged bolts 20 tall across
	-- the lane for 0.35 s, before it runs back (the move's height; low and thin everywhere else).
	for i = 1, (if reduced then 3 else 5) do
		local n = if reduced then 3 else 5
		local lat = -half + (i - 1) * (2 * half / (n - 1))
		local base = o + dir * (len - 3 - (i % 2) * 2) + rgt * lat
		arcBolt(cast, 5, base + UP * 0.6, base + UP * (16 + (i % 3) * 2.5), 0, p2.at - 0.32 + i * 0.015, p2.at + 0.08, 0.1, { 0.6, 1.8, 0, jitter = 1.4 }, { noHaze = true, extra = 120 })
	end
	at(cast, p2.at - 0.1, function()
		local p = o + dir * (len - 2) + UP * 10
		burst(cast, "Impact", "ImpactFlash", { at = p, size = 18, color = { emissive = ART.core } })
		burst(cast, "Energy", "SparkShower", { at = p, size = 16, color = { emissive = ART.gold, dark = ART.dark } })
	end)
	at(cast, p2.at, function()
		speciesBurst(cast, "CurrentFront", { at = function()
			return CFrame.lookAt(o + dir * frontX(clockOf(cast)) + UP * 10, o + dir * (frontX(clockOf(cast)) - 1) + UP * 10)
		end, size = 28, loopFor = math.max(0.3, backEnd - p2.at), color = { emissive = ART.saturated:Lerp(ART.core, 0.5), dark = ART.dark } }, { "Energy", "BeamStrip" })
	end)
	at(cast, backEnd, function()
		burst(cast, "Impact", "ShockRingGround", { at = o + dir * 14, size = 16, color = { emissive = ART.deep, dark = ART.dark } })
	end)
end

-- ── Q Constellation circuit: night, the star eel in the sky, the lightning dragon's spiral and the closed circuit ─────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local biteAt = (parts[3] and parts[3].at) or (C + 1.6)
	local o = cast.casterFloor
	local fieldC = (parts[3] and parts[3].footprint and parts[3].footprint.origin) or (o + dir * 48)
	fieldC = Vector3.new(fieldC.X, cast.floorY, fieldC.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = reduceFlashes()
	local EXTRA = 100
	local LEN = 100

	-- Night (rework r1): a darker violet-black night through the arbiter. Midnight, low brightness, violet ambients
	-- (the green field goes violet-black), a mild desaturating grade (whites stay white: tint 232,224,255), stars up.
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	local NIGHT_AMB = Color3.fromRGB(62, 40, 108)
	local NIGHT_OUT = Color3.fromRGB(92, 58, 156)
	element(cast, function(t)
		if not piece then
			return false
		end
		local night = smooth(lin(t, W, W + 0.6)) * (1 - smooth(lin(t, E - 0.8, E - 0.05)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		local baseT = piece:Base("Lighting", "ClockTime") or 14
		local baseA = piece:Base("Lighting", "Ambient") or Color3.fromRGB(120, 120, 120)
		local baseO = piece:Base("Lighting", "OutdoorAmbient") or Color3.fromRGB(128, 128, 128)
		piece:Set({
			Lighting = {
				Brightness = baseB * (1 - 0.62 * night),
				ClockTime = baseT + (20.6 - baseT) * night,
				Ambient = baseA:Lerp(NIGHT_AMB, night),
				OutdoorAmbient = baseO:Lerp(NIGHT_OUT, night),
			},
			Sky = { StarCount = math.floor(500 + 4500 * night) },
			ColorCorrection = { Contrast = 0.12 * night, Saturation = -0.25 * night,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(232, 224, 255), night) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The path (rework r1). Field frame: x along the aim from the field centre, y to the right, h above the floor.
	-- 1. The sky line (the constellation eel): 175 ahead of the caster, lateral +60 (tail) -> -55 (head), 28-40 up.
	-- 2. The strike: from the sky head the eel climbs and dives (a quadratic curve through 90 up) onto the field's far
	--    left rim S (x 20, y -25, 8 up) at contact; at that moment its body runs from the floor up the dive (top ~55).
	-- 3. The spiral: from S one and a half turns rim -> centre (r 32 -> 6), on a plane banked to the right
	--    (h = 6 + 0.3 (y + 32): the left side low, the right side ~25 up) so the camera sees an open spiral, never
	--    edge-on. The head reaches the centre at the bite.
	local function fw(x, y, h)
		return fieldC + dir * x + rgt * y + UP * h
	end
	local function world(ahead, lat, h)
		return o + dir * ahead + rgt * lat + UP * h
	end
	local pts = {}
	local SKY_N = 40
	for i = 8, 1, -1 do -- a straight run beyond the tail, so the body never clamps onto the path's first point
		table.insert(pts, world(160, 60 + i * 6, 42))
	end
	for i = 0, SKY_N do
		local v = i / SKY_N
		table.insert(pts, world(160 + 9 * math.sin(v * math.pi * 2.2), 60 - 115 * v, 42 + 6 * math.sin(v * math.pi * 3)))
	end
	local zeroIndex = #pts
	local headSky = pts[#pts]
	local TILT = 0.12 -- the spiral lies low on the field, rising gently away from the camera: near side 5 up, far ~13
	local function plane(x)
		return 9 + TILT * x
	end
	-- S: the far-right rim. The head strikes there at contact, sweeps the rim (r 33) round the right side and across the
	-- near side to the near-left just past the near point by C+0.55 (the identity window: the whole 100-long body lies along the near half of
	-- the rim, a wide U across the frame, seen from outside), then spirals in to the centre (r 33 -> 8) by the bite.
	local RIM = 33
	local phi0, phi1 = 0.4, 3.5
	local S = fw(RIM * math.cos(phi0), RIM * math.sin(phi0), plane(RIM * math.cos(phi0)))
	local ctrl = fw(RIM * math.cos(phi0) + 6, RIM * math.sin(phi0) + 6, 98)
	for i = 1, 40 do
		local u = i / 40
		table.insert(pts, headSky * (1 - u) ^ 2 + ctrl * (2 * u * (1 - u)) + S * (u * u))
	end
	local strikeIndex = #pts
	local function onPlane(phi, r)
		local x, y = r * math.cos(phi), r * math.sin(phi)
		return fw(x, y, plane(x))
	end
	for i = 1, 60 do
		table.insert(pts, onPlane(phi0 + (phi1 - phi0) * i / 60, RIM))
	end
	local rimEndIndex = #pts
	local NSP = 90
	for i = 1, NSP + 20 do -- the inward spiral, plus a short run so the head's look-ahead never clamps
		local u = math.min(i / NSP, 1.1)
		table.insert(pts, onPlane(phi1 + 3.6 * u, math.max(4, RIM + (8 - RIM) * u)))
	end
	local path = buildPath(pts, zeroIndex)
	local aStrike = path.s[strikeIndex] - path.zero
	local aRimEnd = path.s[rimEndIndex] - path.zero
	local aEnd = path.s[rimEndIndex + NSP] - path.zero
	local uncoil = R - 0.45
	local sweepEnd = C + 0.55
	local function headA(t)
		if t < uncoil then
			return 0
		elseif t < C then
			return aStrike * (lin(t, uncoil, C) ^ 1.5)
		elseif t < sweepEnd then
			return aStrike + (aRimEnd - aStrike) * lin(t, C, sweepEnd)
		end
		return aRimEnd + (aEnd - aRimEnd) * smooth(lin(t, sweepEnd, biteAt))
	end
	-- The sky figure sways (the constellation moves) until it uncoils.
	local function sway(t, a)
		if a > 0 then
			return Vector3.zero
		end
		local w = 1 - ramp(t, uncoil - 0.2, uncoil)
		return (rgt * (3 * math.sin(t * 2.1 + a * 0.05)) + UP * (1.6 * math.sin(t * 1.4 + a * 0.08))) * w
	end
	local function eelAt(t, a)
		return posAt(path, a) + sway(t, a)
	end

	-- Retrofit G04: the dragon's kit head and segments are taken from the pool before the stars, so the hero always
	-- has its meshes inside the cast's budget (Reduced 50, outlines included).
	local preKit = nil
	if MeshKit.Get("SerpentSegment") and MeshKit.Get("SerpentSegmentTrim") and MeshKit.Get("DragonHead") then
		local head = kitMesh(cast, "DragonHead", ART.saturated, Enum.Material.Neon, true)
		if head then
			preKit = { head = head, teeth = kitMesh(cast, "DragonHeadTrim", ART.core, Enum.Material.Neon, false),
				eyes = kitMesh(cast, "DragonHeadGlow", ART.core, Enum.Material.Neon, false), segs = {} }
			for i = 1, (if reduced then 12 else 20) do
				preKit.segs[i] = kitMesh(cast, "SerpentSegment", ART.saturated, Enum.Material.Neon, not reduced)
			end
		end
	end
	-- The constellation (reads first): 18 bright gold-white stars (Reduced 14) along the sky eel plus two jaw stars,
	-- joined by thin gold lines, across the violet-black night.
	local NS = if reduced then 14 else 18
	local stars = {}
	for i = 1, NS do
		local a = -LEN + (i - 1) * (LEN / (NS - 1))
		stars[i] = { a = a, star = newStar(cast, EXTRA), born = W + 0.15 + (i % 5) * 0.08 + (i / NS) * 0.2 }
	end
	local jawOff = { rgt * -7 + UP * 6, rgt * -8 + UP * -3 }
	local jaws = {}
	for j = 1, 2 do
		jaws[j] = { star = newStar(cast, EXTRA), born = W + 0.5 + j * 0.06, link = nil }
		jaws[j].link = if lineSet(cast) then newBolt(cast, 1, { straight = true, noHaze = true, color = ART.gold })
			else ownPart(cast, "block", Enum.Material.Neon, ART.gold, EXTRA)
	end
	local links = {}
	for i = 1, NS - 1 do
		-- retrofit G04: a gold straight Line (BeamStrip) per link
		links[i] = if lineSet(cast) then newBolt(cast, 1, { straight = true, noHaze = true, color = ART.gold })
			else ownPart(cast, "block", Enum.Material.Neon, ART.gold, EXTRA)
	end
	local function drawLink(l, a, b, g, leave)
		if not l then
			return
		end
		if type(l) == "table" and l.soft then
			if g <= 0.01 or leave >= 0.99 then
				hideBolt(l)
			else
				drawBolt(l, { a, a:Lerp(b, g) }, 0.6, 1.4, 0, 0.95 * (1 - leave))
			end
			return
		end
		if g <= 0.01 or leave >= 0.99 then
			l.CFrame = PARK
			return
		end
		local bb = a:Lerp(b, g)
		l.Size = Vector3.new(1.4, 1.4, (bb - a).Magnitude + 0.2)
		l.CFrame = CFrame.lookAt((a + bb) * 0.5, bb)
		l.Transparency = 0.05 + 0.95 * leave
	end
	element(cast, function(t)
		local leave = lin(t, uncoil - 0.05, uncoil + 0.35)
		local gone = 1 - lin(t, biteAt + 0.2, biteAt + 0.8)
		for i, s in stars do
			local p = eelAt(t, s.a)
			local pop = outBack(lin(t, s.born, s.born + 0.15))
			local tw = 0.85 + 0.15 * math.sin(t * 9 + i)
			drawStar(s.star, p, (if i == NS then 18 else 14) * pop * tw * (1 - 0.35 * leave), (1 - 0.4 * leave) * gone * ramp(t, s.born, s.born + 0.05), t + i)
		end
		local head = eelAt(t, 0)
		for j, s in jaws do
			local p = head + jawOff[j]
			local pop = outBack(lin(t, s.born, s.born + 0.15))
			drawStar(s.star, p, 12 * pop * (1 - 0.35 * leave), (1 - 0.4 * leave) * gone * ramp(t, s.born, s.born + 0.05), t * 1.3 + j)
			drawLink(s.link, head, p, smooth(lin(t, s.born, s.born + 0.12)), leave)
		end
		for i, l in links do
			local j0 = W + 0.5 + (i / NS) * 0.45
			drawLink(l, eelAt(t, stars[i].a), eelAt(t, stars[i + 1].a), smooth(lin(t, j0, j0 + 0.12)), leave)
		end
		return t < E
	end)
	at(cast, W + 0.2, function()
		speciesBurst(cast, "StarField", { at = eelAt(W + 0.2, -LEN * 0.5) + UP * 2, size = 120, loopFor = math.max(0.5, uncoil - (W + 0.2)), color = { emissive = ART.gold, dark = ART.dark } }, { "Energy", "EnergyMotes" })
	end)

	-- The night nebula: blackberry puffs behind the sky line (the Q's dark value layer).
	local nebula = {}
	for i = 1, (if reduced then 3 else 8) do
		-- retrofit G04: a SmoothPlastic SphereShell (a dark puff, not a Ball part)
		local colour = if i % 2 == 0 then ART.cloud else ART.dark
		local h = kitMesh(cast, "SphereShell", colour, Enum.Material.SmoothPlastic, false)
		local p = if h then { kit = h } else ownPart(cast, "ball", Enum.Material.SmoothPlastic, colour, EXTRA)
		if p then
			table.insert(nebula, { part = p, i = i, lat2 = ((i - 1) % 4 - 1.5) * 55, ahead = 245 + (i % 3) * 18, h = 30 + ((i * 5) % 4) * 10, d = 52 + (i % 3) * 10 })
		end
	end
	element(cast, function(t)
		local show = smooth(lin(t, W + 0.1, W + 0.7)) * (1 - smooth(lin(t, E - 0.7, E - 0.1)))
		for _, n in nebula do
			if typeof(n.part) ~= "Instance" and n.part.kit then
				if show <= 0.02 then
					hide(n.part.kit)
				else
					local size = Vector3.one * n.d * (0.7 + 0.3 * show)
					n.part.kit:SetSize(size)
					n.part.kit:PivotTo(CFrame.new(world(n.ahead, n.lat2 + 3 * math.sin(t * 0.5 + n.i), n.h)) * CFrame.new(MeshKit.PivotLocal("SphereShell", size)))
					n.part.kit:SetTransparency(1 - 0.4 * show)
				end
			elseif show <= 0.02 then
				n.part.CFrame = PARK
			else
				n.part.Size = Vector3.one * n.d * (0.7 + 0.3 * show)
				n.part.CFrame = CFrame.new(world(n.ahead, n.lat2 + 3 * math.sin(t * 0.5 + n.i), n.h))
				n.part.Transparency = 1 - 0.4 * show
			end
		end
		return t < E
	end)
	for i = 1, (if reduced then 1 else 3) do
		at(cast, W + 0.15, function()
			speciesBurst(cast, "NightHaze", { at = world(200, (i - 2) * 60, 34), size = 110, loopFor = math.max(0.5, E - 0.6 - clockOf(cast)), color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	end

	-- The lightning eel (rework r1): 100 long, body 10 thick tapering to 4.5 at the tail (aspect 10:1), SEGMENTED: lit
	-- violet plates (alternating lit / deep violet) with a deep-violet collar at every joint, a gold-white star node on
	-- every second plate's back, a jawed head (cranium, open upper and lower jaws, white fangs and eyes), and one
	-- blackberry outline Highlight. Reduced keeps the size: 12 plates of 8.3 instead of 20 of 5.
	local model = Instance.new("Model")
	model.Name = "StarEel"
	model.Parent = getFolder()
	cast.models = cast.models or {}
	table.insert(cast.models, model)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.dark
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	local NSEG = if reduced then 12 else 20
	local SEGL = LEN / NSEG
	local segs = {}
	-- Retrofit G04: the dragon is the kit's DragonHead (teeth and eyes inlays) on a SerpentSegment chain with its white
	-- belly-plate trim, in Neon; the back nodes are gold beads. A refused piece keeps its old parts.
	local SEGK, TRIMK = MeshKit.Get("SerpentSegment"), MeshKit.Get("SerpentSegmentTrim")
	local dk = preKit
	local span = if SEGK then SEGK.anchors.back.Z - SEGK.anchors.front.Z else 1
	for i = 1, NSEG do
		local kb = dk and dk.segs[i]
		if kb then
			segs[i] = { kit = kb, trim = if not reduced and i % 2 == 1 then kitMesh(cast, "SerpentSegmentTrim", ART.core, Enum.Material.Neon, false) else nil,
				node = if i % 2 == 0 then bead(cast, ART.gold) else nil, i = i }
			stats.eelSegments += 1
			continue
		end
		local body = ownPart(cast, "cyl", Enum.Material.Neon, ART.saturated, EXTRA)
		local collar = ownPart(cast, "cyl", Enum.Material.Neon, ART.deep, EXTRA)
		local node = (i % 2 == 0) and ownPart(cast, "ball", Enum.Material.Neon, ART.gold, EXTRA) or nil
		for _, p in { body, collar, node } do
			if p then
				p.Parent = model
			end
		end
		segs[i] = { body = body, collar = collar, node = node, i = i }
		stats.eelSegments += 1
	end
	local function thickOf(i)
		return 10 * (1 - 0.55 * math.max(0, (i - NSEG * 0.5) / (NSEG * 0.5)))
	end
	local cranium, upper, lower, eyes, fangs, headParts
	if dk then
		eyes, fangs, headParts = {}, {}, {}
	else
		cranium = ownPart(cast, "cyl", Enum.Material.Neon, ART.deep, EXTRA)
		upper = ownPart(cast, "block", Enum.Material.Neon, ART.saturated, EXTRA)
		lower = ownPart(cast, "block", Enum.Material.Neon, ART.saturated, EXTRA)
		eyes = { ownPart(cast, "ball", Enum.Material.Neon, ART.core, EXTRA), ownPart(cast, "ball", Enum.Material.Neon, ART.core, EXTRA) }
		fangs = { ownPart(cast, "wedge", Enum.Material.Neon, ART.core, EXTRA), ownPart(cast, "wedge", Enum.Material.Neon, ART.core, EXTRA) }
		headParts = { cranium, upper, lower, eyes[1], eyes[2], fangs[1], fangs[2] }
	end
	for _, p in headParts do
		if p then
			p.Parent = model
		end
	end
	local formAt = uncoil - 0.15
	local pulseK = if soft then 0.3 else 1
	element(cast, function(t)
		local ah = headA(t)
		local form = smooth(lin(t, formAt, formAt + 0.3))
		local fade = 1 - lin(t, biteAt + 0.25, biteAt + 0.9)
		local visible = form > 0.01 and fade > 0
		for _, s in segs do
			local a0 = ah - (s.i - 1) * SEGL
			local a1 = a0 - SEGL
			local fs = smooth(lin(t, formAt + (s.i / NSEG) * 0.25, formAt + (s.i / NSEG) * 0.25 + 0.15))
			local pa, pb = eelAt(t, a0), eelAt(t, a1)
			if s.kit then
				if not visible or fs <= 0.01 or (pa - pb).Magnitude < 0.05 then
					hide(s.kit)
					hide(s.trim)
					if s.node then
						Orb.Hide(s.node)
					end
				else
					-- segment i from pa (its front pivot, toward the head) back to pb (S39's chain)
					local thick = thickOf(s.i) * (0.4 + 0.6 * fs)
					local pulse = spike(t, biteAt + s.i * 0.025, 0.04, 0.22) * pulseK
					local d = pa - pb
					local len = d.Magnitude
					local upv = if math.abs(d.Unit.Y) > 0.98 then dir else UP
					local cf = CFrame.lookAt(pa, pa + d, upv)
					local size = Vector3.new(thick, thick * SEGK.nativeSize.Y / SEGK.nativeSize.X, (len * 1.12) / span * SEGK.nativeSize.Z)
					s.kit:SetSize(size)
					s.kit:PivotTo(cf)
					s.kit:SetTransparency(1 - fade)
					pcall(function()
						s.kit.Part.Color = ART.saturated:Lerp(ART.deep, 0.12 * (s.i % 2)):Lerp(ART.core, pulse)
					end)
					if s.trim then
						-- the belly-plate inlay in its own place (the F4 inlay rule: the body's pivot, scaled with the body)
						s.trim:SetSize(TRIMK.nativeSize * (size / SEGK.nativeSize) * TRIMK.anchors.bodyScale.X)
						s.trim:PivotTo(cf)
						s.trim:SetTransparency(1 - fade)
					end
					if s.node then
						local along = CFrame.lookAt((pa + pb) * 0.5, pa)
						Orb.Place(s.node, (along * CFrame.new(0, thick * 0.55, 0)).Position, 3.2 + 0.7 * math.sin(t * 8 + s.i), fade)
					end
				end
				continue
			end
			if not visible or fs <= 0.01 or (pa - pb).Magnitude < 0.05 then
				for _, p in { s.body, s.collar, s.node } do
					if p then
						p.CFrame = PARK
					end
				end
			else
				local len = (pa - pb).Magnitude
				local mid = (pa + pb) * 0.5
				local thick = thickOf(s.i) * (0.4 + 0.6 * fs)
				local along = CFrame.lookAt(mid, pa)
				-- the circuit pulse: after the bite a white current runs head -> tail along the plates
				local pulse = spike(t, biteAt + s.i * 0.025, 0.04, 0.22) * pulseK
				if s.body then
					s.body.Size = Vector3.new(len * 0.86, thick, thick)
					s.body.CFrame = along * CFrame.Angles(0, rad(90), 0)
					s.body.Color = ART.saturated:Lerp(ART.deep, 0.12 * (s.i % 2)):Lerp(ART.core, pulse)
					s.body.Transparency = 1 - fade
				end
				if s.collar then
					-- the joint collar at the plate's tail end, wider and dark: it segments the body and links the plates
					s.collar.Size = Vector3.new(math.max(1.2, len * 0.22), thick * 1.1, thick * 1.1)
					s.collar.CFrame = CFrame.lookAt(pb:Lerp(pa, 0.06), pa) * CFrame.Angles(0, rad(90), 0)
					s.collar.Transparency = 1 - fade
				end
				if s.node then
					s.node.Size = Vector3.one * (3.2 + 0.7 * math.sin(t * 8 + s.i))
					s.node.CFrame = along * CFrame.new(0, thick * 0.55, 0)
					s.node.Color = ART.gold:Lerp(ART.core, pulse)
					s.node.Transparency = 1 - fade
				end
			end
		end
		if not visible then
			if dk then
				hide(dk.head)
				hide(dk.teeth)
				hide(dk.eyes)
			end
			for _, p in headParts do
				if p then
					p.CFrame = PARK
				end
			end
		else
			local hp = eelAt(t, ah + 2)
			local fwd = hp - eelAt(t, ah - 2)
			if fwd.Magnitude < 1e-3 then
				fwd = dir
			end
			local cf = CFrame.lookAt(hp, hp + fwd.Unit)
			local open = 0.55 + 0.45 * math.sin(t * 6)
			open = math.max(open * (1 - lin(t, biteAt - 0.2, biteAt)), spike(t, biteAt - 0.18, 0.08, 0.04))
			local sk = 0.4 + 0.6 * form
			if dk then
				-- The kit head's jaw is fixed at 24 deg open: the head pitches about its neck by half the difference, so the
				-- gape (upper 22 + lower 38 deg x open) still widens and the snout comes down for the bite (S39's rule).
				local fu = fwd.Unit
				local side = unitFlat(fu:Cross(UP), rgt)
				local up = side:Cross(fu).Unit
				local back = hp - fu * 2.25 * sk
				local hcf = CFrame.lookAt(back, back + fu, up) * CFrame.Angles(rad((60 * open - 24) * 0.5), 0, 0)
				local size = MeshKit.SizeFor("DragonHead", 16 * sk, "Z")
				dk.head:SetSize(size)
				dk.head:PivotTo(hcf)
				dk.head:SetTransparency(1 - fade)
				local largest = math.max(size.X, size.Y, size.Z)
				for name, h in { DragonHeadTrim = dk.teeth, DragonHeadGlow = dk.eyes } do
					if h then
						local e = MeshKit.Get(name)
						h:SetSize(MeshKit.SizeFor(name, largest * e.anchors.bodyScale.X))
						h:PivotTo(hcf)
						h:SetTransparency(1 - fade)
					end
				end
			else
			cranium.Size = Vector3.new(9, 9.5, 9.5) * sk
			cranium.CFrame = cf * CFrame.new(0, 0.3 * sk, -2.5 * sk) * CFrame.Angles(0, rad(90), 0)
			cranium.Transparency = 1 - fade
			upper.Size = Vector3.new(7, 2.4, 9) * sk
			upper.CFrame = cf * CFrame.new(0, 1.8 * sk, -9.5 * sk) * CFrame.new(0, 0, 4.5 * sk) * CFrame.Angles(rad(22 * open), 0, 0) * CFrame.new(0, 0, -4.5 * sk)
			upper.Transparency = 1 - fade
			lower.Size = Vector3.new(6.4, 1.8, 8.5) * sk
			lower.CFrame = cf * CFrame.new(0, -2.4 * sk, -9 * sk) * CFrame.new(0, 0, 4.2 * sk) * CFrame.Angles(rad(-38 * open), 0, 0) * CFrame.new(0, 0, -4.2 * sk)
			lower.Transparency = 1 - fade
			for j, e in eyes do
				e.Size = Vector3.one * 3.2 * sk
				e.CFrame = cf * CFrame.new((j * 2 - 3) * 3.6 * sk, 2.8 * sk, -4.5 * sk)
				e.Transparency = 1 - fade
			end
			for j, f in fangs do
				f.Size = Vector3.new(1.1, 3.0, 1.5) * sk
				f.CFrame = upper.CFrame * CFrame.new((j * 2 - 3) * 2.4 * sk, -2.2 * sk, -3.2 * sk) * CFrame.Angles(rad(180), 0, 0)
				f.Transparency = 1 - fade
			end
			end
		end
		return t < E
	end)
	-- Lightning crawling along the body: thin white-core / violet bolts on the flanks and back, each spanning about
	-- three plates, crawling head -> tail and re-rolled 20 times a second (Reduced: half as many, same size).
	local NARC = if reduced then 5 else 8
	for j = 1, NARC do
		local b = newBolt(cast, 5, { noHaze = true, extra = EXTRA, color = ART.lime, block = true }) -- needs lead: wraps the body
		element(cast, function(t)
			local ah = headA(t)
			local fade = 1 - lin(t, biteAt + 0.25, biteAt + 0.9)
			if t < formAt + 0.25 or fade <= 0 then
				hideBolt(b)
				return t < E
			end
			local span = 13
			local a0 = ah - 3 - ((t * 60 + j * (LEN / NARC)) % (LEN - span - 6))
			local roll = Random.new(math.floor(t * 10) * 13 + j)
			local theta = (if j % 2 == 0 then 1 else -1) * roll:NextNumber(0.15, 1.25)
			local pts = table.create(6)
			for q = 0, 5 do
				local a = a0 - q * span / 5
				local p = eelAt(t, a)
				local nxt = eelAt(t, a - 1)
				local tan = p - nxt
				if tan.Magnitude < 1e-3 then
					tan = dir
				end
				local i = math.clamp(math.floor((ah - a) / SEGL) + 1, 1, NSEG)
				local jit = Random.new(math.floor(t * 20) * 7 + q + j * 13)
				local rr = thickOf(i) * 0.5 + 0.5 + jit:NextNumber(0, 1.6)
				pts[q + 1] = (CFrame.lookAt(p, p + tan.Unit) * CFrame.Angles(0, 0, theta + jit:NextNumber(-0.35, 0.35)) * CFrame.new(0, rr, 0)).Position
			end
			local pulse = spike(t, biteAt, 0.04, 0.3) * pulseK
			drawBolt(b, pts, 0.55 + 0.6 * pulse, 1.4, 0, fade)
			return t < E
		end)
	end
	-- Niagara on the body: crackling arcs riding the head (path layer), refreshed along the body while it winds.
	at(cast, uncoil, function()
		speciesBurst(cast, "EelArc", { at = function()
			return CFrame.new(eelAt(clockOf(cast), headA(clockOf(cast)) - 6))
		end, size = 30, loopFor = math.max(0.5, biteAt - uncoil), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ArcCrawl" })
	end)
	local NA = if reduced then 6 else 18
	for i = 0, NA - 1 do
		at(cast, uncoil + 0.1 + i * (biteAt - uncoil - 0.1) / NA, function()
			local tt = clockOf(cast)
			for q = 1, (if reduced then 1 else 2) do
				speciesBurst(cast, "EelArc", { at = eelAt(tt, headA(tt) - 12 - ((i * 2 + q) % 5) * 18) + UP * 4, size = 34, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "ArcCrawl" })
			end
		end)
	end
	-- The strike: where the head hits the far rim at contact (a ground ring and sparks; the white flash only without
	-- Reduce flashes).
	at(cast, C, function()
		if not soft then
			burst(cast, "Impact", "ImpactFlash", { at = S + UP * 2, size = 22, color = { emissive = ART.core } })
		end
		burst(cast, "Impact", "ShockRingGround", { at = Vector3.new(S.X, cast.floorY, S.Z), size = 24, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Energy", "SparkShower", { at = S, size = 16, color = { emissive = ART.gold, dark = ART.dark } })
	end)
	-- The bite at the centre: the head snaps shut and the circuit closes (the white current runs the body above; the
	-- circuit flash at the head; the white impact flash only without Reduce flashes).
	at(cast, biteAt, function()
		local hp = eelAt(biteAt, headA(biteAt))
		speciesBurst(cast, "CircuitFlash", { at = hp, size = if soft then 50 else 80, color = { emissive = if soft then ART.saturated else ART.core, dark = ART.dark } }, { "Energy", "RingPulse" })
		if not soft then
			burst(cast, "Impact", "ImpactFlash", { at = hp + UP * 3, size = 32, color = { emissive = ART.core } })
		end
		burst(cast, "Impact", "ShockRingGround", { at = fieldC, size = 80, color = { emissive = ART.deep, dark = ART.dark } })
		for j = 1, (if reduced then 2 else 6) do
			burst(cast, "Energy", "SparkShower", { at = eelAt(biteAt, headA(biteAt) - j * 15), size = 14, color = { emissive = ART.gold, dark = ART.dark } })
		end
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The hook's cue: five star pips (the lit nodes) on the lead eel's Node1-5 bones, or behind the avatar's shoulders
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local NODE_LIFE = 8 -- the kit's Nodes lifetime: the lights go dark 8 s after the last change

local function cueKey(userId, kind, speciesId)
	return tostring(userId) .. ":" .. tostring(kind) .. ":" .. tostring(speciesId)
end

local function cueParts(cue)
	if cue.parts then
		return cue.parts
	end
	local list = {}
	for i = 1, 5 do
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = ART.lime
		p.CFrame = PARK
		p.Parent = getFolder()
		list[i] = p
	end
	cue.parts = list
	return list
end

local function dropCue(key, cue)
	for _, p in cue.parts or {} do
		p:Destroy()
	end
	cue.parts = nil
	cues[key] = nil
end

local function updateCue(cast)
	local key = cueKey(cast.userId, cast.casterKind, cast.speciesId)
	local cue = cues[key]
	if not cue then
		cue = { userId = cast.userId, kind = cast.casterKind, speciesId = cast.speciesId, lit = 0, changedAt = os.clock(), raw = nil }
		cues[key] = cue
		stats.cues += 1
	end
	cue.model = cast.model or cue.model
	cue.floorY = cast.floorY
	cue.lastCast = os.clock()
	local hook = type(cast.k.hook) == "table" and cast.k.hook.nodes or nil
	if type(hook) == "table" and hook.spent then
		cue.lit = 0
		cue.changedAt = os.clock()
	end
end

-- The owner's published hook state for this caster: AbilityHook<key> (pet: the species key first, then any non-avatar
-- key that carries Nodes; avatar: AbilityHookavatar). Returns the Nodes count or nil.
local function readNodes(cue)
	local owner = Players:GetPlayerByUserId(cue.userId)
	if not owner then
		return nil
	end
	local raw
	if cue.kind == "pet" then
		raw = owner:GetAttribute("AbilityHook" .. tostring(cue.speciesId))
		if type(raw) ~= "string" then
			for name, value in owner:GetAttributes() do
				if type(value) == "string" and string.sub(name, 1, 11) == "AbilityHook" and name ~= "AbilityHookavatar" and string.find(value, "Nodes", 1, true) then
					raw = value
					break
				end
			end
		end
	else
		raw = owner:GetAttribute("AbilityHookavatar")
	end
	if type(raw) ~= "string" then
		return nil
	end
	if raw == cue.raw then
		return cue.parsed
	end
	cue.raw = raw
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	cue.parsed = if ok and type(data) == "table" and type(data.counters) == "table" then (tonumber(data.counters.Nodes) or 0) else 0
	return cue.parsed
end

local function stepCues()
	local now = os.clock()
	for key, cue in cues do
		local n = readNodes(cue)
		if n and n ~= cue.reported then
			if n > (cue.lit or 0) then
				cue.flashAt = now
			end
			cue.reported = n
			cue.lit = n
			cue.changedAt = now
		end
		if now - (cue.changedAt or now) > NODE_LIFE then
			cue.lit = 0
		end
		if (cue.lit or 0) <= 0 and now - (cue.lastCast or 0) > 1.5 then
			dropCue(key, cue)
			continue
		end
		-- pip positions: the lead eel's Node bones, or an arc behind the avatar's shoulders
		local spots = {}
		if cue.kind == "pet" then
			local model = cue.model
			if not model or not model.Parent then
				model = companion(cue.userId, cue.speciesId)
				cue.model = model
			end
			local rig = model and rigFor(model)
			if rig and rig.kind == "bones" and rig.bones then
				for i = 1, 5 do
					local b = rig.bones["Node" .. i]
					spots[i] = b and (b.TransformedWorldCFrame.Position + UP * 0.35) or nil
				end
			end
		else
			local owner = Players:GetPlayerByUserId(cue.userId)
			local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			if root then
				for i = 1, 5 do
					local a = rad(-60 + (i - 1) * 30)
					spots[i] = (root.CFrame * CFrame.new(math.sin(a) * 1.4, 1.9 + math.cos(a) * 0.6, 1.0)).Position
				end
			end
		end
		local pulse = 1 - math.clamp((now - (cue.flashAt or -10)) / 0.35, 0, 1)
		local fadeOut = math.clamp((NODE_LIFE - (now - (cue.changedAt or now))) / 1.0, 0, 1)
		for i, p in cueParts(cue) do
			local spot = spots[i]
			if not spot or i > (cue.lit or 0) then
				p.CFrame = PARK
			else
				local f = law11Factor(spot, cue.floorY)
				local newest = i == cue.lit
				p.Size = Vector3.one * (0.75 + (if newest then 0.9 * pulse else 0) + 0.08 * math.sin(now * 7 + i))
				p.Color = if newest and pulse > 0 then ART.core else ART.lime
				p.CFrame = CFrame.new(spot)
				p.Transparency = 1 - fadeOut * f
			end
		end
	end
end
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle (on the cast clock; casts end on it, never on a real-time net, G19)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	for _, h in cast.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	freeOwn(cast) -- parks the form parts back in the folder first, so destroying a form's Model keeps them
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	for _, model in cast.models or {} do
		model:Destroy()
	end
	-- retrofit G04: the cast's Beam lines, orbs and body copies
	if cast.lines and Line then
		pcall(Line.End, cast.lines)
	end
	if cast.orbs and Orb then
		pcall(Orb.End, cast.orbs)
	end
	for _, d in cast.doubles or {} do
		pcall(RigDouble.Destroy, d)
	end
	if cast.sky then
		pcall(function()
			cast.sky:Pop() -- idempotent: the Q's sky element pops it at the tail; a canceled cast pops it here
		end)
		cast.sky = nil
	end
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function directionOf(k, fp, origin)
	local d = typeof(fp.direction) == "Vector3" and fp.direction
		or (fp.parts and fp.parts[1] and typeof(fp.parts[1].direction) == "Vector3" and fp.parts[1].direction)
		or (typeof(k.direction) == "Vector3" and k.direction)
		or nil
	if not d and type(k.movement) == "table" and typeof(k.movement.from) == "Vector3" and typeof(k.movement.to) == "Vector3" then
		d = k.movement.to - k.movement.from
	end
	if not d and fp.origin and origin then
		d = fp.origin - origin
	end
	return unitFlat(d or -Vector3.zAxis)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		forms = {},
		ownCount = 0,
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.dir = directionOf(k, fp, origin)
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	updateCue(cast)
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S45] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function step()
	refreshWarnings()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[S45] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S45] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
		end
	end
	for _, cast in casts do
		if not cast.ended then
			law11Pass(cast)
			if clockOf(cast) > math.max(cast.k.tailUntil, cast.holdUntil or 0) + 0.15 then
				endCast(cast)
			end
		end
	end
	stepCues()
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		local k = payload.abilityKit
		if type(k) == "table" and k.kitId == KIT_ID and not payload.replay then
			begin(payload)
		end
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if kind == "CastVerb" and payload.verb == "Burn" and type(payload.field) == "table" then
		-- F's live wire follows the planted Burn field exactly (footprint, plant time, expiry), on the cast clock
		cast.burn = { footprint = payload.field.footprint, at = clockOf(cast), expiresAt = payload.field.expiresAt }
		if type(payload.field.expiresAt) == "number" then
			cast.holdUntil = payload.field.expiresAt
		end
		return
	end
	if kind == "CastPulse" and type(payload.chain) == "table" then
		-- a server CHAIN hop of this cast (relay jumps, lit nodes included): the hop arc and its star
		local ok, err = pcall(hop, cast, payload.chain)
		if not ok then
			warn("[S45] hop: " .. tostring(err))
		end
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "StarBurst", "RingTorus", "GlassPane" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose and BodyPlanPose. The avatar's
	-- body belongs to the universal avatar cast clip: S45 writes no avatar joints; its bolts leave from the hand.
	RunService:BindToRenderStep("StarlaceCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(cues) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "JawSpark" }, { SPECIES_LIB, "StarPop" }, { SPECIES_LIB, "StarDetonate" },
			{ SPECIES_LIB, "RibbonTrail" }, { SPECIES_LIB, "CurrentFront" }, { SPECIES_LIB, "StarField" },
			{ SPECIES_LIB, "EelArc" }, { SPECIES_LIB, "CircuitFlash" }, { SPECIES_LIB, "NightHaze" },
			{ "Energy", "Starburst" }, { "Energy", "ArcCrawl" }, { "Energy", "SparkShower" }, { "Energy", "ChargeOrb" },
			{ "Energy", "HelixStrip" }, { "Energy", "BeamStrip" }, { "Energy", "EnergyMotes" }, { "Energy", "RingPulse" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, cues = {} }
	for id, cast in casts do
		table.insert(out.casts, {
			id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements,
			handles = #cast.handles, own = cast.ownCount, forms = #cast.forms, quality = cast.q, hideFrom = cast.hideFrom,
			hideTo = cast.hideTo, strike = cast.strike and cast.strike.index or nil, seq = cast.seq,
		})
	end
	for key, cue in cues do
		out.cues[key] = { forms = cue.forms, armed = cue.armed, untilAt = cue.untilAt }
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("StarlaceStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "StarlaceStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S45 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S45 companion" }
				end
				local fake = { slot = "E", info = { windupAt = 0, releaseAt = 0.75, contactAt = 1.4, tailUntil = 2.6 }, hideFrom = 0.3, hideTo = 2.2, k = {} }
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 0.2)
				local t0 = os.clock()
				for _ = 1, n do
					repose(model, deltas)
				end
				local each = (os.clock() - t0) / n * 1e6
				local rig = rigFor(model)
				return { microsPerPet = each, fivePets = each * 5, rig = rig and rig.kind or "none" }
			elseif command == "rig" then
				local model = companion(localPlayer.UserId, KIT_ID)
				local rig = model and rigFor(model)
				local mapped = {}
				for channel, entries in (rig and rig.map) or {} do
					local names = {}
					for _, e in entries do
						table.insert(names, e.bone.Name .. (if e.driven then "*" else ""))
					end
					mapped[channel] = table.concat(names, ",")
				end
				return { model = model and model:GetFullName(), kind = rig and rig.kind, mapped = mapped }
			elseif command == "forms" then
				-- Part counts per form (budget check without a cast).
				local out = {}
				for name, def in FORMS do
					out[name] = { segments = #def.segs, height = def.height }
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded, stats.forms, stats.strikes, stats.hiddenFrames = 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
