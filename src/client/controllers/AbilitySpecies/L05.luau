--!nonstrict
-- L05 Duskfang species hero layers (pet ability overhaul, Phase 4 batch 5). Loaded by CastDirector's species loader.
-- Template seam: the batch 4 skinned mongoose template (S13 seam: skinned body-plan rig, channel -> {bone, weight} map, the J3 Reduced
-- Effects fix and the law 11 probe plan). Decisions: D:\Roblox\SuperheroPetsbility\L05\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "L05". The Cast Director draws the shared spectacle stack; this module
-- draws Duskfang's own: the purple wing arcs and white-hot fangs of the bites, the colony of small bats pouring down the
-- lane, the purple mist and the re-forming wing slash, the spectral bat face whose orange eyes throw the thrall gaze,
-- and the Night feast (a dusk sky through SkySetPiece, a full blood-orange moon low behind a black bat 40 across, its
-- shadow on the field, orange motes spiralling up into it, the fold and the ring of stolen light); the species Niagara
-- layers; the pet's own performance on DuskbellRig (re-posed at RenderPriority Character+2, after PetController and
-- BodyPlanPose); and the hook.
--
-- Pet casts hide the rig on the client (LocalTransparencyModifier, re-applied after PetController each frame; never a
-- rig edit) only while it is the colony (E), the mist (F) or the giant bat (Q). Avatar casts never hide or pose the
-- avatar: hand-side effects start at the avatar's hand.
--
-- Hook "Drain" (server op `drain`): abilityKit.hook.drain = { perMote, shield, shieldMax }. After each part that hit,
-- the owner attribute AbilityDrainL05 lists the motes (enemy id and hit point): each draws a stream of orange motes from
-- the enemy back to the caster (the Q bat's chest during Night feast). AbilityDrainShieldL05 (fraction of max health)
-- draws the shield cue: orange motes orbiting the pet and the owner, one per 0.1 of shield.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/L05 (NS_BatSwarm for E, NS_MistBurst for F, NS_MoteStream for the hook, NS_MoteVortex for
-- Q), registered by the generated Vfx/L05DuskfangNiagara module as library "Duskfang" once baked.


local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("L05DuskfangNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Duskfang (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Duskfang = Library.Duskfang or entries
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

local KIT_ID = "L05"
-- Species art palette (Decisions): warm white-hot core, dusk purple energy, deep plum haze (never near-black), blood-orange
-- motes, eyes and moon, the Q bat's near-black plum body. `lime`, `grey` and `deep` are the keys the template's shared
-- ROLE table reads (unused forms; kept defined).
local ART = {
	core = Color3.fromRGB(255, 238, 220),
	saturated = Color3.fromRGB(140, 66, 196),
	dark = Color3.fromRGB(44, 24, 64),
	complement = Color3.fromRGB(236, 86, 32),
	mote = Color3.fromRGB(255, 150, 52),
	moon = Color3.fromRGB(255, 118, 38),
	night = Color3.fromRGB(26, 14, 36),
	violet = Color3.fromRGB(96, 46, 140),
	lime = Color3.fromRGB(255, 150, 52),
	grey = Color3.fromRGB(120, 110, 130),
	deep = Color3.fromRGB(70, 34, 100),
}
local SPECIES_LIB = "Duskfang"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- owner userId -> shield cue { userId, shield, parts }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, armedCues = 0, hiddenFrames = 0, motes = 0, drainWrites = 0, shieldCues = 0,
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
	-- batch 5 law 11 template fix (L14): test against the live warning floor when it is higher than the cast's own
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
end

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("DuskfangFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DuskfangFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

-- Soft-hero retrofit (G07, 10 Dec): own parts may be drawn as pooled MeshKit meshes (G06 kit stand-ins, `kit`), or
-- the R cone's lit triangles as Beams ("tri"); floor art stays Parts.
-- Soft-hero retrofit (G06, 9 Dec): construct parts as pooled kit meshes. Each spec may name `kit` (a MeshKit name,
-- "lens", "none" or false for a plain Part) and `thin` ("X", "Y" or "Z", the box axis a pane is thin along). Defaults:
-- a thin bar (both small sides under 0.3 of its length and at most 2 studs) is a Neon BeamCylinder a third wider; any
-- other Block is a GlassPane on its thinnest axis; a Cylinder disc is a flattened SphereShell lens (4.5% wider); a Ball is
-- a SphereShell at the size a Ball draws (its smallest axis); a Wedge stays a Part. A stand-in answers CFrame, Position,
-- Size, Color, Transparency and Name like a Part; a construct owns one pool castId, released with the construct.
local KitMeshKit = (function()
	local ok, m = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	return if ok then m else nil
end)()
local kitSerial = 0
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name" }

local function kitThin(cf, size, axis)
	local x, y, z = size.X, size.Y, size.Z
	axis = axis or (if z <= x and z <= y then "Z" elseif x <= y then "X" else "Y")
	if axis == "Z" then
		return cf, size
	elseif axis == "X" then
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(z, y, x)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitLong(cf, size)
	local x, y, z = size.X, size.Y, size.Z
	if y >= x and y >= z then
		return cf, size
	elseif x >= z then
		return CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(y, x, z)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitChoose(spec)
	if spec.kit ~= nil then
		return spec.kit
	end
	local shape = spec.shape or Enum.PartType.Block
	if shape == Enum.PartType.Cylinder then
		return "lens"
	elseif shape == Enum.PartType.Ball then
		return "SphereShell"
	elseif shape ~= Enum.PartType.Block then
		return false
	end
	local s = spec.size
	local long = math.max(s.X, s.Y, s.Z)
	local mid = s.X + s.Y + s.Z - long - math.min(s.X, s.Y, s.Z)
	if mid <= 0.3 * long and mid <= 2 and not spec.thin then
		return "BeamCylinder"
	end
	return "GlassPane"
end

-- Pivot frame and mesh size for a part box (centre cf, size) drawn as kit mesh `name`.
local function kitBox(self, cf, size)
	local name = self._kit
	local f, d
	if name == "lens" then
		local dd = math.max(size.Y, size.Z) * 1.045
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(dd, dd, math.max(size.X, 0.05))
	elseif name == "SphereShell" then
		local dd = math.min(size.X, size.Y, size.Z)
		return cf, Vector3.new(dd, dd, dd)
	elseif name == "GlassPane" then
		f, d = kitThin(cf, size, self._thin)
	elseif name == "RimDisc" then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	elseif name == "Shard" then
		f, d = kitLong(cf, size)
	elseif name == "BeamCylinder" then
		f, d = kitLong(cf, size)
		d = Vector3.new(d.X * 1.33, d.Y, d.Z * 1.33)
	else
		f, d = cf, size
	end
	return f * CFrame.new(KitMeshKit.PivotLocal(name, d)), d
end

function KitPart.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = KIT_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return KitPart[k]
end

function KitPart:Put(cf, size)
	if size then
		rawset(self, "_size", size)
	end
	if cf then
		rawset(self, "_cf", cf)
	end
	local h = rawget(self, "_h")
	if not h then
		return
	end
	local pivot, meshSize = kitBox(self, self._cf, self._size)
	if meshSize ~= rawget(self, "_meshSize") then
		rawset(self, "_meshSize", meshSize)
		h:SetSize(meshSize)
	end
	h:PivotTo(pivot)
end

function KitPart:Release()
	local h = rawget(self, "_h")
	if h then
		rawset(self, "_h", nil)
		pcall(function()
			h:Release()
		end)
	end
end

function KitPart.__newindex(self, k, v)
	if k == "CFrame" then
		self:Put(v, nil)
	elseif k == "Size" then
		self:Put(nil, v)
	elseif k == "Color" then
		rawset(self, "_color", v)
		if self._h then
			self._h:SetColor(v)
		end
	elseif k == "Transparency" then
		rawset(self, "_t", v)
		if self._h then
			self._h:SetTransparency(v)
		end
	elseif k == "Material" then
		rawset(self, "_material", v)
		if self._h then
			self._h.Part.Material = v
		end
	else
		rawset(self, k, v)
	end
end

-- A stand-in for one spec, or nil when the spec stays a plain Part (the pool refuses, or kit = false).
local function kitPart(spec, poolId, outline)
	local name = kitChoose(spec)
	if not name or not Pool or not KitMeshKit then
		return nil
	end
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = PARK, _size = spec.size, _color = spec.color, _t = 1,
		_name = spec.name, _kit = name, _thin = spec.thin }
	if name == "none" then
		return setmetatable(base, KitPart)
	end
	local meshName = if name == "lens" then "SphereShell" else name
	local entry = KitMeshKit.Get(meshName)
	if not entry then
		return nil
	end
	local material = spec.material or Enum.Material.SmoothPlastic
	local brick = entry.kind == "brick"
	local ok, h = pcall(Pool.Acquire, meshName, {
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if (brick or spec.hull) and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if material ~= h.Part.Material then
		h.Part.Material = material
	end
	base._h = h
	return setmetatable(base, KitPart)
end

local function kitPrewarm()
	if Pool and Pool.Prewarm then
		task.spawn(function()
			pcall(Pool.Prewarm, { "SphereShell", "GlassPane", "BeamCylinder" }, 0)
		end)
	end
end

KitPart.Destroy = KitPart.Release

-- Moves a mixed list of Parts and stand-ins: Parts in one BulkMoveTo, stand-ins through their CFrame setter.
local function bulkMove(parts, frames)
	local real, realFrames = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(real, p)
			table.insert(realFrames, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #real > 0 then
		Workspace:BulkMoveTo(real, realFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- A lit triangle (R cone facets): one untextured Beam from an apex (Width0 0.02) to the opposite side's midpoint, the
-- attachment's Y along that side (G05 S19), standing in for the two-wedge triangle. Answers CFrame, Position, Size,
-- Transparency and Color like a Part, so the cast's law-11 pass and park() work unchanged.
local TriBeam = {}
local TRI_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t" }
function TriBeam.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = TRI_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return TriBeam[k]
end
function TriBeam.__newindex(self, k, v)
	if k == "Transparency" then
		rawset(self, "_t", v)
		self._beam.Transparency = NumberSequence.new(math.clamp(v - 0.07, 0, 1))
	elseif k == "Color" then
		rawset(self, "_color", v)
		self._beam.Color = ColorSequence.new(v)
	elseif k == "CFrame" then
		rawset(self, "_cf", v)
		if v == PARK then
			self._a0.WorldPosition = PARK.Position
			self._a1.WorldPosition = PARK.Position + Vector3.new(0, -1, 0)
		end
	elseif k == "Size" then
		rawset(self, "_size", v)
	else
		rawset(self, k, v)
	end
end
function TriBeam:Release()
	if self._a0 then
		self._a0:Destroy()
		self._a1:Destroy()
	end
end
TriBeam.Destroy = TriBeam.Release
function TriBeam:Pose(a, b, c)
	local chord = c - b
	local n = (b - a):Cross(c - a)
	if n.Magnitude < 1e-4 or chord.Magnitude < 1e-3 then
		self.CFrame = PARK
		return
	end
	local mid = (b + c) * 0.5
	self._a0.WorldCFrame = CFrame.new(a)
	self._a1.WorldCFrame = CFrame.fromMatrix(mid, n.Unit, chord.Unit)
	self._beam.Width1 = chord.Magnitude
	rawset(self, "_cf", CFrame.new((a + b + c) / 3))
	local span = math.max((b - a).Magnitude, (c - a).Magnitude, chord.Magnitude)
	rawset(self, "_size", Vector3.new(span * 0.5, span * 0.5, 0.2))
end
local function newTriBeam(color)
	local terrain = Workspace.Terrain
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name, a1.Name = "L05TriA", "L05TriB"
	a0.WorldPosition, a1.WorldPosition = PARK.Position, PARK.Position + Vector3.new(0, -1, 0)
	a0.Parent, a1.Parent = terrain, terrain
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = false
	beam.Texture = ""
	beam.Width0, beam.Width1 = 0.02, 1
	beam.Segments = 1
	beam.LightEmission = 0.6
	beam.LightInfluence = 0
	beam.Brightness = 4
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(1)
	beam.Parent = a0
	return setmetatable({ _beam = beam, _a0 = a0, _a1 = a1, _cf = PARK, _size = Vector3.one, _color = color, _t = 1 }, TriBeam)
end

local function ownPart(cast, shape, material, color, extra, kit)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	if kit then
		local kp
		if kit == "tri" then
			kp = newTriBeam(color or Color3.new(1, 1, 1))
		else
			kp = kitPart({ name = "L05Kit", shape = SHAPES[shape] or Enum.PartType.Block, size = Vector3.one, color = color or Color3.new(1, 1, 1),
				material = material or Enum.Material.Neon, kit = kit }, tostring(cast.id) .. "#kit")
		end
		if kp then
			kp.Transparency = 0
			cast.ownCount += 1
			stats.ownParts += 1
			stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
			table.insert(cast.own, kp)
			return kp
		end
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
	part.Color = color or Color3.new(1, 1, 1)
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
			part:Release()
		elseif part:GetAttribute("Shape") == "silhouette" then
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


-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast performance (DuskfangRig, quadruped_jointed; skinned body-plan seam from S13)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The mongoose's own body performs only while it is visible: the anticipation before each shift (it starts every move
-- itself: the tail cocks, the spine coils or rears) and the shake after it returns. Between, the rig is hidden on the
-- client and the beast form performs. Channels (model space, the mongoose faces -Z): +X pitch lifts the front; legs:
-- +X swings a leg forward. Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 0.6 }, { "FrontLowerL", 0.4 } },
	ForeR = { { "FrontR", 0.6 }, { "FrontLowerR", 0.4 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.4 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.4 } },
	Tail = { { "TailBase", 0.45 }, { "TailArc", 0.35 }, { "TailTip", 0.2 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", ForeL = "FrontL", ForeR = "FrontR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "FrontL", "FrontR", "HindL", "HindR", "Tail" }

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- ── Channel map (DuskbellRig, avian; read 2 Dec from cloud v299) ────────────────────────────────────────────────────
-- This shadows the template's quadruped map for every function below it (boneRigFor reads BONE_MAP as an upvalue
-- declared after this point). Retarget is a map edit (B6, H3): channel -> { { bone, weight } }. Profile drives: Body,
-- Head, EarL, EarR, WingL, WingR, WristL, WristR (multiplied); WingTipL/R are written absolutely and reset.
-- Channels are model space (the bat faces -Z, +Y up, +X its right): pitch(+x) lifts the front; wing(side, up, fwd, twist)
-- raises a wing by `up` degrees (rolling it about Z), sweeps it forward by `fwd` (yaw about Y) and twists the leading edge
-- up by `twist`. WingL is on -X. Wing signs are a Studio check (Decisions: rest -> cast -> rest).
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	EarL = { { "EarL", 1 } },
	EarR = { { "EarR", 1 } },
	WingL = { { "WingL", 1 } },
	WingR = { { "WingR", 1 } },
	WristL = { { "WristL", 0.75 }, { "WingTipL", 0.25 } },
	WristR = { { "WristR", 0.75 }, { "WingTipR", 0.25 } },
}
-- Atlas / native fallback (no atlas body for L05 today): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", WingL = "WingL", WingR = "WingR", EarL = "EarL", EarR = "EarR" }
local GROUP_ORDER = { "Body", "Head", "WingL", "WingR", "EarL", "EarR" }

local function wing(side, up, fwd, twist)
	-- side -1 = WingL (-X), +1 = WingR (+X).
	-- Model space, as BodyPlanPose's avian flap: lift is a roll about Z (mirrored), sweep a yaw about Y (mirrored),
	-- twist a pitch about the span axis X (same sign both sides). Measured on DuskfangRig (identity model basis).
	return CFrame.Angles(rad(twist or 0), rad(fwd or 0) * side, rad(up or 0) * side)
end

local function wings(out, up, fwd, twist, wristUp, wristFwd)
	out.WingL, out.WingR = wing(-1, up, fwd, twist), wing(1, up, fwd, twist)
	out.WristL, out.WristR = wing(-1, wristUp or 0, wristFwd or 0), wing(1, wristUp or 0, wristFwd or 0)
end

local function ears(out, back)
	out.EarL, out.EarR = ang(back, 0, back * 0.4), ang(back, 0, -back * 0.4) -- +X tips the ear back, Z splays it
end

-- Pet performance on the rig: deltas per channel at cast time t (only while the rig is visible; the colony, the mist and
-- the giant bat stand in while it is hidden). The wings carry every release (the anatomy's lead joints), the head drives
-- the bite and the gaze, the ears flatten on the strike and prick on the gaze.
local PERFORM = {}

-- M1: rear back with the wings cocked up and back, snap forward into the bite with the head lunging and the wings
-- whipping down and forward (the purple arc leaves them), then a settling flap. Beat 1 banks right, beat 2 left, the
-- finisher climbs (wings fully up) and dives into the jaw snap.
PERFORM.M1 = function(cast, t, out)
	local k = cast.info
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local fin = cast.finisher or beat >= 3
	local bank = if beat == 2 then -1 else 1
	local cock = ramp(t, W, R) * (1 - ramp(t, R, R + 0.06))
	local strike = ramp(t, R, C + 0.02) * (1 - ramp(t, C + 0.12, E))
	local flap = math.sin((t - C) * 22) * (1 - ramp(t, C, E)) * (if t > C then 1 else 0)
	local rise = if fin then 1.6 * cock else 0.5 * cock
	out.Body = CFrame.new(0, rise - 0.6 * strike, -0.9 * strike) * pitch(14 * cock - 22 * strike) * ang(0, 0, 16 * bank * (cock - strike))
	out.Head = pitch(18 * cock - 34 * strike)
	local up = (if fin then 62 else 40) * cock - 34 * strike + 18 * flap
	wings(out, up, -28 * cock + 42 * strike, 10 * cock, 20 * cock - 30 * strike, 25 * strike)
	ears(out, 30 * strike)
end

-- E: the wings beat faster and faster and the body lifts before it bursts into the colony; at the far end it drops out
-- of the re-forming whirl with the wings flared, then folds them with a shake.
PERFORM.E = function(cast, t, out)
	local k = cast.info
	local W = k.windupAt
	local hideTo = cast.hideTo or k.tailUntil
	if t < (cast.hideFrom or k.releaseAt) then
		local a = ramp(t, W, cast.hideFrom or k.releaseAt)
		local beat = math.sin((t - W) * (14 + 26 * a))
		out.Body = CFrame.new(0, 1.4 * a, 0) * pitch(10 * a)
		out.Head = pitch(-12 * a)
		wings(out, 20 + 45 * beat * a, -10 * a, 0, 25 * beat * a, 0)
		ears(out, 20 * a)
	else
		local u = 1 - ramp(t, hideTo, hideTo + 0.5)
		local shake = math.sin((t - hideTo) * 34) * u
		out.Body = CFrame.new(0, 0.8 * u, 0) * ang(0, 0, 8 * shake)
		out.Head = ang(0, 14 * shake, 0)
		wings(out, 55 * u, -20 * u, 0, -20 * u, 0)
	end
end

-- F: it folds its wings tight round itself and sinks (the dissolve), then re-forms behind the pack with the wing slash:
-- the right wing sweeps from far back to far forward while the body twists into it.
PERFORM.F = function(cast, t, out)
	local k = cast.info
	local W = k.windupAt
	local hideFrom = cast.hideFrom or k.releaseAt
	local hideTo = cast.hideTo or k.contactAt
	if t < hideFrom then
		local a = ramp(t, W, hideFrom)
		out.Body = CFrame.new(0, -0.5 * a, 0) * pitch(-8 * a)
		out.Head = pitch(-14 * a)
		wings(out, -35 * a, 55 * a, 0, -40 * a, 50 * a)
		ears(out, 40 * a)
	else
		local s = ramp(t, hideTo, hideTo + 0.16)
		local settle = 1 - ramp(t, hideTo + 0.3, k.tailUntil)
		out.Body = ang(0, (-30 + 60 * s) * settle, 0)
		out.Head = ang(0, 20 * s * settle, 0)
		out.WingR = wing(1, 30 * settle, (-50 + 110 * s) * settle, 0)
		out.WingL = wing(-1, 25 * settle, -20 * settle, 0)
		out.WristR = wing(1, 0, 30 * s * settle)
	end
end

-- R: it cloaks itself in its wings (wrapped forward), lifts its head with its ears pricked, then throws the wings wide
-- and up and stares down the fan, holding the gaze through the stun.
PERFORM.R = function(cast, t, out)
	local k = cast.info
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local cloak = ramp(t, W, R) * (1 - ramp(t, R, R + 0.08))
	local flare = ramp(t, R, R + 0.08) * (1 - ramp(t, E - 0.35, E))
	local hover = math.sin((t - R) * 9) * flare
	out.Body = CFrame.new(0, 0.6 * cloak + (1.2 + 0.2 * hover) * flare, 0) * pitch(-6 * cloak + 8 * flare)
	out.Head = pitch(22 * cloak - 12 * flare)
	wings(out, -15 * cloak + (48 + 6 * hover) * flare, 60 * cloak - 15 * flare, 0, -30 * cloak + 10 * flare, 40 * cloak)
	out.EarL, out.EarR = ang(-18 * (cloak + flare), 0, -10 * flare), ang(-18 * (cloak + flare), 0, 10 * flare)
end

-- Q: it rises with its head thrown back and its wings opening slowly (the moon is rising); then the giant bat takes over
-- (hidden); it reappears in the fold with its wings wrapped and shakes them out.
PERFORM.Q = function(cast, t, out)
	local k = cast.info
	local W = k.windupAt
	local hideFrom = cast.hideFrom or k.releaseAt
	local hideTo = cast.hideTo or k.tailUntil
	if t < hideFrom then
		local a = ramp(t, W, hideFrom)
		out.Body = CFrame.new(0, 2.2 * a, 0) * pitch(16 * a)
		out.Head = pitch(26 * a)
		wings(out, 20 + 40 * a, -25 * a, 15 * a, 15 * a, -10 * a)
		ears(out, -15 * a)
	else
		local u = 1 - ramp(t, hideTo, hideTo + 0.6)
		local shake = math.sin((t - hideTo) * 30) * u
		out.Body = CFrame.new(0, 1 * u, 0) * ang(0, 0, 6 * shake)
		wings(out, -25 * u, 50 * u, 0, -30 * u, 40 * u)
		out.Head = pitch(-10 * u)
	end
end

local function performPet(cast, t)
	local info = cast.info
	local W, E = info.windupAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.6 then
		return out
	end
	if cast.hideFrom and t >= cast.hideFrom and t < (cast.hideTo or 0) then
		return out
	end
	local fn = PERFORM[cast.slot]
	if fn then
		fn(cast, t, out)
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
			bones[d.Name] = d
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

local function nativeSize(name, k)
	local ok, e = pcall(MeshKit.Get, name)
	local n = (ok and type(e) == "table" and e.nativeSize) or Vector3.one
	return n * k
end

-- A pooled mesh in the species palette with the deep plum outline shell.
local function mesh(cast, name, color, material, size, transparency)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = transparency or 0, outline = true, outlineColor = ART.dark, size = size })
end

-- A pooled mesh without an outline (haze layers, floor rings).
local function plain(cast, name, color, material, size, transparency)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = transparency or 0, outline = false, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function park(part)
	if part then
		part.CFrame = PARK
	end
end

-- Pet casts hide the rig from `from` to `to`; avatar casts never hide anything.
local function hideWindow(cast, from, to)
	if cast.casterKind == "pet" then
		cast.hideFrom, cast.hideTo = from, to
	end
end

local function partTimes(cast)
	local list = {}
	for _, p in cast.parts do
		if type(p.at) == "number" then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos` (base + UP * h/2, the template's measured convention): chord
-- across, bulging up.
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- The avatar caster's live floor point (its root); nil for a pet.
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

-- The footprint centre of MULTI part `i` (or the single footprint), on the cast floor.
local function partCentre(cast, i, forward, side)
	local fpPart = cast.fp.parts and cast.fp.parts[i]
	local o = (fpPart and typeof(fpPart.origin) == "Vector3" and fpPart.origin) or (typeof(cast.fp.origin) == "Vector3" and cast.fp.origin) or nil
	if o and (forward == nil or forward == 0 or (flat(o - cast.casterFloor)).Magnitude > 1) then
		return Vector3.new(o.X, cast.floorY, o.Z)
	end
	return cast.casterFloor + cast.dir * (forward or 0) + right(cast.dir) * (side or 0)
end

-- A white-hot strike flash (contact accent): a six-point star of Neon core blades facing the camera, fading by 0.36 s,
-- over an orange ImpactFlash.
local function hitFlash(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.6, color = { emissive = ART.mote } })
	local blades = {}
	for i = 1, 3 do
		blades[i] = ownPart(cast, "block", Enum.Material.Neon, ART.core, 20, "GlassPane")
	end
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.06)
		local fade = 1 - lin(t, t0 + 0.16, t0 + 0.36)
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - pos, -cast.dir) else -cast.dir
		for i, b in blades do
			if b then
				if fade <= 0 then
					b.CFrame = PARK
				else
					local len = size * (0.35 + 0.65 * outBack(a))
					b.Size = Vector3.new(len * 0.12, len, 0.2)
					b.CFrame = look(pos, -toCam) * CFrame.Angles(0, 0, rad(i * 60))
					b.Transparency = 1 - fade
				end
			end
		end
		return fade > 0
	end)
end

-- ── Wing arcs: the bites' hero (purple body, white-hot inner edge, deep plum haze behind, an orange trailing rim) ──────
local function newArc(cast, trail)
	return {
		main = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(12, 1, 10)),
		core = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(10, 0.6, 8)),
		haze = plain(cast, "CrescentThick", ART.dark, Enum.Material.SmoothPlastic, Vector3.new(14, 1.4, 12), 0.45),
		trail = if trail then mesh(cast, "CrescentThin", ART.complement, Enum.Material.Neon, Vector3.new(11, 0.5, 9)) else nil,
	}
end

local function hideArc(a)
	hide(a.main)
	hide(a.core)
	hide(a.haze)
	hide(a.trail)
end

-- A crescent's pivot is the centre of its circle, below the tips: shift by this fraction of its height so the tips sit
-- on the arch frame's point and the crown `h` above it (Studio r01: the arcs floated 0.6 h too high).
local function tipShift(name)
	local ok, e = pcall(MeshKit.Get, name)
	if ok and type(e) == "table" and e.pivot and e.anchors and e.anchors.tipR and e.nativeSize then
		return (e.pivot.Z - e.anchors.tipR.Z) / e.nativeSize.Z
	end
	return 0.5
end
local SHIFT_THICK, SHIFT_THIN = tipShift("CrescentThick"), tipShift("CrescentThin")

-- cf: the arch frame (archFrame) at the tips' midpoint, w chord, h height (tips to crown), vis 0..1.
local function drawArc(a, cf, w, h, vis)
	if vis <= 0.01 then
		hideArc(a)
		return
	end
	local tr = 1 - vis
	if a.haze then
		a.haze:SetSize(Vector3.new(w * 1.08, 1.4, h * 1.1))
		a.haze:PivotTo(cf * CFrame.new(0, 0.8, SHIFT_THICK * h * 1.1 + h * 0.04))
		a.haze:SetTransparency(0.45 + 0.55 * tr)
	end
	if a.main then
		a.main:SetSize(Vector3.new(w, 1, h))
		a.main:PivotTo(cf * CFrame.new(0, 0, SHIFT_THICK * h))
		a.main:SetTransparency(tr)
	end
	if a.core then
		a.core:SetSize(Vector3.new(w * 0.86, 0.6, h * 0.82))
		a.core:PivotTo(cf * CFrame.new(0, -0.5, SHIFT_THIN * h * 0.82 - h * 0.05))
		a.core:SetTransparency(math.min(1, tr * 1.2))
	end
	if a.trail then
		a.trail:SetSize(Vector3.new(w * 0.95, 0.5, h * 0.9))
		a.trail:PivotTo(cf * CFrame.new(0, 0.6, SHIFT_THIN * h * 0.9 + h * 0.08))
		a.trail:SetTransparency(math.min(1, 0.15 + tr))
	end
end

-- ── Fangs: two white-hot fangs over two orange ones that snap shut (upper and lower), own wedge parts ─────────────────
local function newFangs(cast, extra)
	local f = {}
	for i = 1, 4 do
		f[i] = ownPart(cast, "wedge", Enum.Material.Neon, if i <= 2 then ART.core else ART.mote, extra or 20, "SpikeSingle")
	end
	return f
end

-- Draw the fangs at `pos` facing `facing` (the bite direction), `size` tall each, `close` 0 open .. 1 shut.
local function drawFangs(f, pos, facing, size, close, vis)
	if vis <= 0.01 then
		for _, p in f do
			park(p)
		end
		return
	end
	local base = look(pos, facing)
	local gap = size * (0.9 - 0.8 * close)
	for i, p in f do
		if p then
			local upper = i % 2 == 1
			local side = if i <= 2 then -1 else 1
			local s = if i <= 2 then size else size * 0.75
			p.Size = Vector3.new(size * 0.28, s, size * 0.5)
			local cf = base * CFrame.new(side * size * 0.32, (if upper then gap * 0.5 + s * 0.5 else -gap * 0.5 - s * 0.5), 0)
			if not upper then
				cf *= CFrame.Angles(0, 0, math.pi)
			end
			p.CFrame = cf * CFrame.Angles(0, math.pi, 0)
			p.Transparency = 1 - vis
		end
	end
end

-- ── Small bats (the colony): readable silhouettes (rework 1, lead return item 1). Two triangular wedge wings (straight
-- leading edge, swept trailing edge) spread from a dusk-purple body, violet Neon wings on every third bat, and a
-- blood-orange eye glint on the head.
local function newBat(cast, neon, extra, eyeColor)
	local color = if neon then ART.saturated else ART.violet
	local mat = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local l = ownPart(cast, "wedge", mat, color, extra, "Bat")
	local kitBat = l ~= nil and typeof(l) ~= "Instance"
	return {
		l = l,
		r = ownPart(cast, "wedge", mat, color, extra, if kitBat then "none" else nil),
		body = ownPart(cast, "ball", Enum.Material.SmoothPlastic, ART.deep, extra, if kitBat then "none" else nil),
		eye = ownPart(cast, "ball", Enum.Material.Neon, eyeColor or ART.moon, extra, "SphereShell"),
		kitBat = kitBat,
	}
end

-- cf looks along the bat's heading; span tip to tip; flap 0 (down) .. 1 (up).
local function drawBat(b, cf, span, flap)
	local look, rv, uv = cf.LookVector, cf.RightVector, cf.UpVector
	local p = cf.Position
	if b.kitBat then
		b.l.Size = Vector3.new(span, span * 0.125 * (1 + 2 * flap), span * 0.37)
		b.l.CFrame = cf
		if b.eye then
			local d = math.max(0.45, span * 0.12)
			b.eye.Size = Vector3.new(d, d, d)
			b.eye.CFrame = CFrame.new(p + look * span * 0.14 + uv * span * 0.08)
		end
		return
	end
	local a = rad(-10 + 45 * flap)
	local w = span * 0.5
	local chord = span * 0.36
	for sd = -1, 1, 2 do
		local wp = if sd < 0 then b.l else b.r
		if wp then
			local spanDir = rv * sd * math.cos(a) + uv * math.sin(a)
			local Y = -look
			local Z = -spanDir
			local X = Y:Cross(Z)
			wp.Size = Vector3.new(0.15, chord, w)
			wp.CFrame = CFrame.fromMatrix(p + spanDir * (w * 0.5 + span * 0.05) - look * (chord * 0.5 - span * 0.08), X, Y)
		end
	end
	if b.body then
		b.body.Size = Vector3.new(span * 0.16, span * 0.14, span * 0.32)
		b.body.CFrame = cf
	end
	if b.eye then
		local d = math.max(0.45, span * 0.12)
		b.eye.Size = Vector3.new(d, d, d)
		b.eye.CFrame = CFrame.new(p + look * span * 0.14 + uv * span * 0.08)
	end
end

local function hideBat(b)
	park(b.l)
	park(b.r)
	park(b.body)
	park(b.eye)
end

-- True when `p` sits in the cone between the camera and the caster or within `clear` studs of it (law 8).
local function cameraNear(p, root, clear)
	local cam = Workspace.CurrentCamera
	if not cam then
		return false
	end
	local c = cam.CFrame.Position
	if (p - c).Magnitude < 18 then
		return true
	end
	if not root then
		return false
	end
	if (p - root).Magnitude < clear then
		return true
	end
	local toRoot = root - c
	local along = (p - c):Dot(toRoot.Unit)
	if along < 0 or along > toRoot.Magnitude then
		return false
	end
	local off = ((p - c) - toRoot.Unit * along).Magnitude
	return off < 4 + 4 * (along / toRoot.Magnitude)
end

-- ── Drain motes (hook): a stream of orange motes from each hit enemy back to the caster ───────────────────────────────
local function drainTargetOf(cast)
	if cast.drainTarget then
		local ok, p = pcall(cast.drainTarget)
		if ok and typeof(p) == "Vector3" then
			return p
		end
	end
	return socketOf(cast)
end

local function moteStream(cast, from, t0, count)
	local balls = {}
	for j = 1, count do
		balls[j] = ownPart(cast, "ball", Enum.Material.Neon, if j == 1 then ART.core else ART.mote, 40)
	end
	local rng = rngFor(cast, math.floor(t0 * 1000) % 997)
	local side = (rng:NextNumber() - 0.5) * 8
	element(cast, function(t)
		local target = drainTargetOf(cast)
		local alive = false
		for j, b in balls do
			if b then
				local s0 = t0 + (j - 1) * 0.06
				local u = lin(t, s0, s0 + 0.5)
				if t < s0 or u >= 1 then
					b.CFrame = PARK
					alive = alive or t < s0
				else
					alive = true
					local mid = (from + target) * 0.5 + UP * 7 + right(cast.dir) * side
					local a = from:Lerp(mid, u)
					local p = a:Lerp(mid:Lerp(target, u), u)
					local s = (if j == 1 then 1.1 else 0.8) * (1 - 0.5 * u)
					b.Size = Vector3.new(s, s, s)
					b.CFrame = CFrame.new(p)
					b.Transparency = 0.1 * u
				end
			end
		end
		return alive
	end)
end

-- One AbilityDrainL05 write (one part that hit): a MoteStream burst at each enemy and a stream back to the caster.
-- Q casts hand the enemies to the whirlpool's feeders instead (continuous streams into the bat's chest).
local function drainMotes(cast, data)
	local motes = type(data.motes) == "table" and data.motes or {}
	stats.motes += #motes
	stats.drainWrites += 1
	local reduced = qualityOf(cast) == "Reduced"
	local cap = if reduced then 5 else 12 -- visual streams only; the heal counts every mote (no hit cap)
	local t0 = clockOf(cast)
	local drawn = 0
	for _, m in motes do
		local id = m[1]
		local p = if type(m[2]) == "number" then Vector3.new(m[2], m[3], m[4]) else nil
		local model = type(id) == "string" and findEnemy(id) or nil
		if model then
			local top, ext = enemyTop(model)
			p = top + UP * (ext.Y * 0.2)
		end
		if p then
			if drawn < cap then
				speciesBurst(cast, "MoteStream", { at = p + UP * 1.5, size = 16, color = { emissive = ART.mote, dark = ART.dark } }, { "Energy", "EnergyMotes" })
			end
			if cast.feeders then
				if model and not cast.feeders[id] and cast.feederCount < cap then
					cast.feeders[id] = { model = model, since = t0 }
					cast.feederCount += 1
				end
			elseif drawn < cap then
				moteStream(cast, p, t0 + drawn * 0.02, if reduced then 2 else 3)
			end
			drawn += 1
		end
	end
	if drawn > 0 and not cast.feeders then
		at(cast, t0 + 0.5, function()
			burst(cast, "Impact", "ImpactFlash", { at = drainTargetOf(cast), size = 5, color = { emissive = ART.mote } })
		end)
	end
end

local M = {}

-- ── M1 Night bite: three swooping bites, each a purple wing arc 10 tall (finisher crossed arcs 13 and a jaw snap) ─────
M.M1 = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local dir = cast.dir
	local base = cast.casterFloor
	local fp = cast.fp
	-- Source: orange motes gathering at the socket through the wind-up.
	at(cast, W + (R - W) * 0.3, function()
		burst(cast, "Energy", "EnergyMotes", { at = socketOf(cast), size = 6, color = { emissive = ART.saturated } })
	end)
	if beat == 1 then
		-- A swoop bite: the wing arc sweeps across the fan right to left at bite height, the fangs snap at its middle.
		local arc = newArc(cast, true)
		local fangs = newFangs(cast)
		local r = (fp.radius or 21.6) * 0.45
		element(cast, function(t)
			local a = lin(t, C - 0.05, C + 0.1)
			local vis = if t < C - 0.05 then 0 else (1 - lin(t, C + 0.14, C + 0.42))
			local d = turnFlat(dir, 42 - 84 * smooth(a))
			local grow = 0.5 + 0.5 * outBack(lin(t, C - 0.05, C + 0.04))
			drawArc(arc, archFrame(base + d * r + UP * 1, d) * CFrame.Angles(0, rad(-25), 0), 12 * grow, 10 * grow, vis)
			drawFangs(fangs, base + dir * 6 + UP * 3.2, dir, 3.4, ramp(t, C - 0.04, C + 0.02), spike(t, C, 0.05, 0.3))
			return t < E
		end)
		at(cast, C, function()
			hitFlash(cast, base + dir * 6 + UP * 3.2, 7)
		end)
	elseif beat == 2 then
		-- A backhand swoop: the wing arc leaves the wing tilted 25 degrees and flies down the short lane, its orange
		-- rim trailing and sparks peeling off it; the fangs snap as it leaves.
		local arc = newArc(cast, true)
		local fangs = newFangs(cast)
		local len = (fp.length or 40) * 0.85
		element(cast, function(t)
			local u = lin(t, C - 0.04, C + 0.2)
			local vis = if t < C - 0.04 then 0 else (1 - lin(t, C + 0.18, C + 0.4))
			local p = base + dir * (4 + (len - 4) * smooth(u)) + UP * 1.2
			local grow = 0.6 + 0.4 * outBack(lin(t, C - 0.04, C + 0.06))
			drawArc(arc, archFrame(p, dir) * CFrame.Angles(0, rad(25), 0), 13 * grow, 10 * grow, vis)
			drawFangs(fangs, base + dir * 5 + UP * 3, dir, 3.2, ramp(t, C - 0.06, C), spike(t, C - 0.02, 0.05, 0.25))
			return t < E
		end)
		local nextAt = C
		element(cast, function(t)
			if t >= nextAt and t <= C + 0.2 then
				nextAt = t + 0.07
				local u = lin(t, C - 0.04, C + 0.2)
				burst(cast, "Energy", "SparkShower", { at = base + dir * (4 + (len - 4) * u) + UP * 6, size = 7, color = { emissive = ART.complement } })
			end
			return t < C + 0.25
		end)
	else
		-- The finisher: the pounce climbs, crashes on the D-S and two wing arcs 13 tall cross over the landing while a
		-- jaw 6 tall snaps shut in white-hot fangs; an orange ring runs out over the floor.
		local landing = partCentre(cast, 1, 8) + dir * 8
		local arcs = { newArc(cast, true), newArc(cast, false) }
		local fangs = newFangs(cast)
		local ring = plain(cast, "RingTorus", ART.complement, Enum.Material.Neon, nativeSize("RingTorus", 4))
		-- law 10 (full1 M1 drawn p95 0.12): the floor ring stays on the D-S itself, never past its edge.
		local ringCentre = partCentre(cast, 1, 8)
		local ringMax = math.min(16, 2 * ((fp.parts and fp.parts[1] and fp.parts[1].radius) or fp.radius or 8) - 1)
		element(cast, function(t)
			local open = outBack(lin(t, C - 0.03, C + 0.07))
			local vis = if t < C - 0.03 then 0 else (1 - lin(t, C + 0.22, C + 0.5))
			for i, a in arcs do
				local roll = if i == 1 then 34 else -34
				drawArc(a, archFrame(landing + UP * 1, dir) * CFrame.Angles(0, rad(roll), 0), 13 * open, 12.5 * open, vis)
			end
			drawFangs(fangs, landing + UP * 4.5, dir, 6, ramp(t, C - 0.05, C + 0.03), spike(t, C, 0.06, 0.4))
			if ring then
				local u = lin(t, C, C + 0.35)
				if t < C or u >= 1 then
					hide(ring)
				else
					local d = 4 + (ringMax - 4) * smooth(u)
					ring:SetSize(Vector3.new(d, 0.6, d))
					ring:PivotTo(CFrame.new(ringCentre + UP * 0.4))
					ring:SetTransparency(0.15 + 0.85 * u)
				end
			end
			return t < E
		end)
		at(cast, C, function()
			hitFlash(cast, landing + UP * 4.5, 11)
			burst(cast, "Energy", "Starburst", { at = landing + UP * 6, size = 18, color = { emissive = ART.saturated } })
			burst(cast, "Impact", "ShockRingGround", { at = ringCentre, size = 16, color = { emissive = ART.violet, dark = ART.night } })
		end)
	end
end

-- ── E Colony: a hundred small bats pour down the lane as a dark cloud 22 tall and re-form at the far end ────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = type(k.movement) == "table" and k.movement or {}
	local ms, mf = mv.start or R, mv.finish or (C + 0.95)
	local dir = cast.dir
	local reduced = qualityOf(cast) == "Reduced"
	local avatar = cast.casterKind ~= "pet"
	local from = if typeof(mv.from) == "Vector3" then mv.from else cast.casterFloor
	local to = if typeof(mv.to) == "Vector3" then mv.to else cast.casterFloor + dir * 80
	from = Vector3.new(from.X, cast.floorY, from.Z)
	to = Vector3.new(to.X, cast.floorY, to.Z)
	local lane = math.max(10, (to - from):Dot(dir))
	local parts = partTimes(cast)
	local reformAt = (parts[2] and parts[2].at) or (mf + 0.15)
	local endPoint = from + dir * lane
	hideWindow(cast, R - 0.05, reformAt + 0.12)
	-- The swarm's tail point follows the server's front (the moving caster). For an avatar it leads the live avatar
	-- by 8, so the swarm (0..24 ahead of the tail point) pours away from the camera and never sits between it and the
	-- caster; it stops 18 short of the lane end so the art stays inside the L-L (law 10).
	-- w03: the stream runs the L-L's whole length even when the dash is cut short (gate arena: lane ~25, so the old
	-- clamp at lane - 18 parked the swarm round the camera), and never comes within 16 of the live caster.
	local fpPart = cast.fp.parts and cast.fp.parts[1]
	local fpLen = (fpPart and type(fpPart.length) == "number" and fpPart.length) or cast.fp.length or 60
	local vlane = math.max(lane, fpLen)
	local function tailAt(t)
		local u = lin(t, ms, mf)
		local along = (vlane - 14) * u ^ 1.5 -- w07: near (large in frame) through the first half, at the far end by mf
		local live = liveCasterFloor(cast) or cast.casterFloor
		local minAhead = math.max(0, (live - from):Dot(dir)) + (if avatar then 10 else 8) * ramp(t, R - 0.1, ms)
		return from + dir * math.max(math.min(along, vlane - 14), minAhead), u
	end
	-- w06: the colony is a free cloud of bats wheeling down the lane (a rolling tube 3..19 up, readable silhouettes with
	-- wings out, facing away from the camera) led by its front: an arch of bats pouring over the cloud's leading edge
	-- from the floor to 24 up, close enough that their wings overlap (one mass on the floor, the cloud 22+ tall).
	-- w05's banked ring of bats read as a tunnel round the lane axis (a ring stack, G4) and was dropped.
	local nCloud = if reduced then 14 else 34
	local nArch = if reduced then 14 else 16
	local nBats = nCloud + nArch
	local bats = {}
	local rng = rngFor(cast, 5)
	for i = 1, nBats do
		local arch = i > nCloud
		bats[i] = {
			b = newBat(cast, i % 3 == 0, 150, if arch and i % 2 == 0 then ART.core else nil), -- w10: white-hot eyes on the front (three values)
			arch = arch,
			slot = if arch then (i - nCloud - 0.5) / nArch else 0,
			theta = rng:NextNumber() * math.pi * 2,
			radius = 4.5 + rng:NextNumber() * 5.5,
			along = rng:NextNumber() * 16,
			span = if arch then 7.6 + rng:NextNumber() * 1.2 else 7 + rng:NextNumber() * 2.5,
			freq = 16 + rng:NextNumber() * 8,
		}
	end
	-- The leading edge: an upright violet arch 26 across and 22 tall with a white-hot inner edge rides the swarm's front
	-- (the brightest pixels on the hero's leading edge, law 2); a deep plum floor shadow rides under the swarm.
	-- Rework 1: the upright arch is gone (with the black BatSwarm smudge it read as a shape round the camera); the
	-- stream's front is its own bats (orange eye glints, violet Neon wings).
	local rim, rimCore = nil, nil
	local shadow = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.night, 60)
	-- Source: the burst into bats (a MistBurst and a starburst at the socket) as the body breaks apart.
	at(cast, R - 0.05, function()
		local s = socketOf(cast)
		speciesBurst(cast, "MistBurst", { at = s, size = 20, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		burst(cast, "Energy", "Starburst", { at = s, size = 12, color = { emissive = ART.saturated } })
	end)
	local nextCloud = ms
	element(cast, function(t)
		local tail = tailAt(t)
		local travelling = t >= R - 0.05 and t <= reformAt
		local reform = lin(t, mf, reformAt)
		local after = t > reformAt
		local live = liveCasterFloor(cast) or cast.casterFloor
		local liveRoot = live + UP * 3
		local swell = 0.75 + 0.4 * math.sin(math.pi * lin(t, ms, mf)) -- widest mid-lane (the held frame)
		-- Wind-up: the bats peel off the caster and gather into the rolling tube.
		local gather = ramp(t, R - 0.05, ms + 0.12)
		local sock = if gather < 1 then socketOf(cast) else nil
		for i, bat in bats do
			if after or t < R - 0.05 then
				hideBat(bat.b)
			else
				local th = bat.theta + t * 3.2
				local p, radial
				if bat.arch then
					-- The front arch: the bats creep along it (floor to crest to floor) as the cloud pours forward.
					local phi = ((bat.slot + t * 0.12) % 1) * math.pi
					radial = right(dir) * math.cos(phi) + UP * math.sin(phi)
					p = tail + dir * (17 + 6 * (swell - 0.75)) + right(dir) * math.cos(phi) * 13 + UP * (1.6 + math.sin(phi) * 21.5)
				else
					local rr = bat.radius * swell
					local centre = tail + dir * (bat.along + 6 * (swell - 0.75)) + UP * 11
					p = centre + right(dir) * math.cos(th) * rr + UP * math.sin(th) * rr
				end
				if sock then
					p = sock:Lerp(p, gather)
				end
				if reform > 0 then
					-- Re-form: every bat spirals into the end point (the caster's new spot).
					local sp = endPoint + UP * 3 + right(dir) * math.cos(th * 2) * 5 * (1 - reform) + UP * math.sin(th * 2) * 4 * (1 - reform)
					p = p:Lerp(sp, smooth(reform))
				end
				if cameraNear(p, liveRoot, 8) then
					hideBat(bat.b)
				else
					local heading = (dir + right(dir) * -math.sin(th) * 0.4 + UP * math.cos(th) * 0.3).Unit
					local flap = 0.5 + 0.5 * math.sin(t * bat.freq + i)
					-- arch bats bank half-way along the arch so the wings overlap up its sides
					local cf = if radial then CFrame.lookAt(p, p + dir, (UP + radial).Unit) else CFrame.lookAt(p, p + heading)
					drawBat(bat.b, cf, bat.span * (1 - 0.5 * reform), flap)
				end
			end
		end
		-- The rim and the floor shadow.
		local vis = gather * (1 - ramp(t, mf - 0.05, reformAt))
		if vis > 0.02 and travelling then
			if rim then
				rim:SetSize(Vector3.new(26, 0.6, 24))
				rim:PivotTo(archFrame(tail + dir * 24 + UP * 0.5, dir) * CFrame.new(0, 0, SHIFT_THIN * 24))
				rim:SetTransparency(0.15 + 0.85 * (1 - vis))
			end
			if rimCore then
				rimCore:SetSize(Vector3.new(20, 0.3, 15))
				rimCore:PivotTo(archFrame(tail + dir * 24.6 + UP * 3, dir) * CFrame.new(0, 0, SHIFT_THIN * 15))
				rimCore:SetTransparency(0.35 + 0.65 * (1 - vis))
			end
			if shadow then
				shadow.Size = Vector3.new(0.12, 14, 24)
				shadow.CFrame = CFrame.fromMatrix(from + dir * math.min((tail - from):Dot(dir) + 8, fpLen - 13) + UP * 0.08, UP, dir:Cross(UP)) -- floor art inside the L-L (law 10)
				shadow.Transparency = 0.6 + 0.4 * (1 - vis)
			end
		else
			hide(rim)
			hide(rimCore)
			park(shadow)
		end
		-- The dark cloud: BatSwarm sheets planted along the swarm every 0.12 s (path layer), speed lines behind it.
		if travelling and t >= nextCloud and t <= mf and not cameraNear(tail + dir * 10 + UP * 12, nil, 0) and not (Workspace.CurrentCamera and (Workspace.CurrentCamera.CFrame.Position - (tail + dir * 10 + UP * 12)).Magnitude < 34) then
			nextCloud = t + (if reduced then 0.24 else 0.12)
			-- Rework 1: smaller, purple (not black) sheets at the stream's far half only, never near the camera.
			local mid = tail + dir * 10 + UP * 12
			speciesBurst(cast, "BatSwarm", { at = mid, size = 44, lifetime = 0.7, color = { emissive = ART.saturated, dark = ART.violet } }, { "Impact", "SmokeLinger" })
			if not reduced then
				burst(cast, "Impact", "SpeedCone", { at = mid + dir * 4, size = 16, direction = dir, color = { emissive = ART.violet, dark = ART.deep } })
			end
		end
		return t < E
	end)
	-- Second set piece (Tier 2): the re-forming whirl ends in a wing flare at the far end: two violet wing arcs 26 tall
	-- open like wings over the caster's new spot, white-hot cores, a starburst and a floor ring.
	local wingArcs = { newArc(cast, true), newArc(cast, true) }
	for _, a in wingArcs do
		hide(a.core)
		a.core = nil -- r03: the flare's white cores out-shone the colony at the held peak
	end
	element(cast, function(t)
		local open = outBack(lin(t, reformAt - 0.02, reformAt + 0.12))
		local vis = if t < reformAt - 0.02 then 0 else (1 - lin(t, reformAt + 0.45, reformAt + 0.95))
		for i, a in wingArcs do
			local side = if i == 1 then -1 else 1
			local cf = archFrame(endPoint + dir * 8 + right(dir) * side * 6 * open + UP * 2, -dir) * CFrame.Angles(0, rad(side * (60 - 20 * open)), 0)
			drawArc(a, cf, 8 * open, 11 * open, 0) -- w09: the gate arena re-forms beside the camera, so the flare arcs are off (the whirl is the set piece) -- w02: the flare stays secondary to the stream
		end
		return t < E
	end)
	at(cast, reformAt, function()
		speciesBurst(cast, "MistBurst", { at = endPoint + dir * 8 + UP * 6, size = 10, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
		burst(cast, "Energy", "Starburst", { at = endPoint + dir * 8 + UP * 8, size = 8, color = { emissive = ART.saturated } })
		burst(cast, "Impact", "ShockRingGround", { at = endPoint, size = 24, color = { emissive = ART.violet, dark = ART.night } })
		hitFlash(cast, endPoint + dir * 8 + UP * 6, 4)
	end)
end

-- ── F Mist form: purple mist flows through the pack and re-forms behind it with a wing slash 14 tall ───────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = type(k.movement) == "table" and k.movement or {}
	local ms, mf = mv.start or R, mv.finish or (C - 0.05)
	local dir = cast.dir
	local reduced = qualityOf(cast) == "Reduced"
	local from = if typeof(mv.from) == "Vector3" then mv.from else cast.casterFloor
	local to = if typeof(mv.to) == "Vector3" then mv.to else cast.casterFloor + dir * 34
	from = Vector3.new(from.X, cast.floorY, from.Z)
	to = Vector3.new(to.X, cast.floorY, to.Z)
	local pack = partCentre(cast, 1, 18)
	hideWindow(cast, R - 0.04, mf + 0.06)
	-- The dissolve at the source.
	at(cast, R - 0.04, function()
		-- rework 1: dim at the Director's release light (J7), so the ribbon frames win the held peak
		speciesBurst(cast, "MistBurst", { at = socketOf(cast), size = 8, color = { emissive = ART.violet, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	-- The flow (rework 1, lead return item 2): a purple-mist ribbon with dark plum edges snakes through the pack with the
	-- dash and contracts into the re-form point; no bright cloud. Its head leads the dash, its tail follows 0.1 s later.
	local nSeg = if reduced then 8 else 14
	local ribbon = {}
	for i = 1, nSeg do
		ribbon[i] = {
			core = ownPart(cast, "block", Enum.Material.Neon, if i % 4 == 0 then ART.saturated else ART.violet, 40, "GlassPane"),
			edge = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.dark, 40, "GlassPane"),
		}
	end
	local sideR = right(dir)
	local function ribbonAt(u, t)
		-- law 10: the ribbon rides 3.5..7 up, above the 3-stud ground layer (full1 F drawn p95 0.14)
		return from:Lerp(to, u) + sideR * math.sin(u * math.pi * 2.4 + t * 3) * 4.5 * math.sin(math.pi * math.clamp(u, 0, 1)) + UP * (5 + 1.5 * math.sin(u * math.pi * 3 + t * 2))
	end
	local nextMist = ms
	element(cast, function(t)
		local head = lin(t, ms - 0.02, mf)
		local tailU = lin(t, ms + 0.08, mf + 0.18)
		local vis = ramp(t, ms - 0.02, ms + 0.05) * (1 - lin(t, mf + 0.15, mf + 0.3))
		for i, seg in ribbon do
			local u0 = tailU + (head - tailU) * (i - 1) / nSeg
			local u1 = tailU + (head - tailU) * i / nSeg
			if vis <= 0.02 or head - tailU < 0.01 then
				park(seg.core)
				park(seg.edge)
			else
				local a, b = ribbonAt(u0, t), ribbonAt(u1, t)
				local mid = (a + b) * 0.5
				local len = math.max(0.2, (b - a).Magnitude + 0.3)
				local tw = (u0 * 3 + t * 4)
				local widthDir = UP * math.cos(tw) + sideR * math.sin(tw)
				local cf = CFrame.lookAt(mid, b, widthDir)
				local w = 2.6 * math.sin(math.pi * math.clamp((i - 0.5) / nSeg, 0, 1)) + 0.8
				if seg.core then
					seg.core.Size = Vector3.new(0.3, w, len)
					seg.core.CFrame = cf
					seg.core.Transparency = 1 - vis * 0.9
				end
				if seg.edge then
					seg.edge.Size = Vector3.new(0.2, w * 1.7, len * 1.02)
					seg.edge.CFrame = cf * CFrame.new(0.2, 0, 0)
					seg.edge.Transparency = 1 - vis * 0.7
				end
			end
		end
		if t >= nextMist and t >= ms + (mf - ms) * 0.5 and t <= ms + (mf - ms) * 0.85 then
			nextMist = t + (if reduced then 0.12 else 0.06)
			local u = lin(t, ms, mf)
			speciesBurst(cast, "MistBurst", { at = ribbonAt(u, t), size = 8, lifetime = 0.5, color = { emissive = ART.violet, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end
		return t < E
	end)
	-- The re-form behind the pack and the wing slash: an upright violet wing crescent 14 tall cuts back across the pack
	-- (rolling from -55 to +55 degrees over 0.12 s), white-hot inner edge, orange trailing rim, plum haze.
	local slash = newArc(cast, true)
	local slashAt = math.max(mf + 0.02, C - 0.06)
	element(cast, function(t)
		local a = lin(t, slashAt, slashAt + 0.12)
		local vis = if t < slashAt then 0 else (1 - lin(t, C + 0.2, C + 0.55))
		local grow = 0.6 + 0.4 * outBack(lin(t, slashAt, slashAt + 0.08))
		drawArc(slash, archFrame(to + dir * 5 + UP * 1, turnFlat(dir, 125)) * CFrame.Angles(0, rad(-55 + 110 * smooth(a)), 0), 17 * grow, 15 * grow, vis)
		return t < E
	end)
	at(cast, mf, function()
		speciesBurst(cast, "MistBurst", { at = to - dir * 3 + UP * 5, size = 10, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
	end)
	at(cast, C, function()
		-- r08: the pack sits between the camera and the re-formed caster, so the contact accents go on the slash
		-- (a flash at the pack filled the lens with white blades).
		hitFlash(cast, to + dir * 5 + UP * 7, 6)
		burst(cast, "Energy", "Starburst", { at = to + dir * 5 + UP * 8, size = 14, color = { emissive = ART.saturated } })
		burst(cast, "Impact", "ShockRingGround", { at = pack, size = 20, color = { emissive = ART.violet, dark = ART.night } })
	end)
end

-- ── Triangles from two wedges (the R cone's faceted panes) ──────────────────────────────────────────────────────────
local function drawTri(w1, w2, a, b, c, thick)
	if not w1 or not w2 then
		return
	end
	if getmetatable(w1) == TriBeam then
		w1:Pose(a, b, c)
		return
	end
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local n = ac:Cross(ab)
	if n.Magnitude < 1e-4 or bc.Magnitude < 1e-3 then
		park(w1)
		park(w2)
		return
	end
	local rv = n.Unit
	local uv = bc:Cross(rv).Unit
	local bv = bc.Unit
	local h = math.abs(ab:Dot(uv))
	w1.Size = Vector3.new(thick, h, math.abs(ab:Dot(bv)))
	w1.CFrame = CFrame.fromMatrix((a + b) * 0.5, rv, uv, bv)
	w2.Size = Vector3.new(thick, h, math.abs(ac:Dot(bv)))
	w2.CFrame = CFrame.fromMatrix((a + c) * 0.5, -rv, uv, -bv)
end

-- ── R Thrall gaze (rework 1, lead return item 3): its eyes glow orange and throw a wide cone of dusk light across the
-- fan. The cone lies on the floor (deep plum floor panes) and rises from the eyes to a lit far wall 18 tall: faceted
-- purple panes with lit violet ridges, blood-orange inner beams from the eyes, an orange lit crest along the far edge.
-- The frozen enemies stand inside it (the panes are see-through facets, the ridges and beams carry the read).
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local reduced = qualityOf(cast) == "Reduced"
	local radius = cast.fp.radius or 32
	local half = math.min(56, ((cast.fp.angle or 140) * 0.5) - 14) -- full4: wedge boxes past the fan edge read on law 10 (p95 0.12)
	local side = right(dir)
	local X = 70
	local function part(shape, mat, color, kit)
		return ownPart(cast, shape, mat, color, X, kit)
	end
	local K = if reduced then 4 else 6
	local H = 18
	local floorPanes, topPanes, walls, ridges, crest = {}, {}, {}, {}, {}
	for i = 1, K do
		floorPanes[i] = { part("wedge", Enum.Material.SmoothPlastic, ART.dark), part("wedge", Enum.Material.SmoothPlastic, ART.dark) }
		topPanes[i] = { part("wedge", Enum.Material.Neon, ART.violet, "tri"), part("wedge", Enum.Material.Neon, ART.violet, "none") }
		walls[i] = part("block", Enum.Material.SmoothPlastic, ART.deep, "GlassPane")
		crest[i] = part("block", Enum.Material.Neon, ART.mote, "BeamCylinder")
	end
	for i = 1, K + 1 do
		ridges[i] = part("block", Enum.Material.Neon, ART.saturated, "BeamCylinder")
	end
	local nRays = if reduced then 3 else 7
	local rays = {}
	for i = 1, nRays do
		rays[i] = part("block", Enum.Material.Neon, ART.complement, "BeamCylinder")
	end
	-- The caster's own eyes: two orange points with white-hot cores at the socket (wind-up to the tail).
	local glow = { part("ball", Enum.Material.Neon, ART.moon, "SphereShell"), part("ball", Enum.Material.Neon, ART.moon, "SphereShell") }
	local cores = { part("ball", Enum.Material.Neon, ART.core, "SphereShell"), part("ball", Enum.Material.Neon, ART.core, "SphereShell") }
	local function bar(p, a, b, thick, tr)
		if not p then
			return
		end
		local d = b - a
		p.Size = Vector3.new(thick, thick, math.max(0.1, d.Magnitude))
		p.CFrame = CFrame.lookAt(a + d * 0.5, b)
		p.Transparency = tr
	end
	local function parkAll()
		for i = 1, K do
			park(floorPanes[i][1]); park(floorPanes[i][2]); park(topPanes[i][1]); park(topPanes[i][2])
			park(walls[i]); park(crest[i])
		end
		for _, r in ridges do
			park(r)
		end
		for _, r in rays do
			park(r)
		end
	end
	element(cast, function(t)
		local s = socketOf(cast)
		local g = ramp(t, W, R) * (1 - ramp(t, E - 0.5, E - 0.1))
		for i = 1, 2 do
			local off = side * (if i == 1 then -0.55 else 0.55) + UP * 0.3 + dir * 0.4
			local d = (0.7 + 0.6 * g) * (1 + 0.6 * spike(t, R, 0.05, 0.4))
			if g <= 0.02 then
				park(glow[i])
				park(cores[i])
			else
				if glow[i] then
					glow[i].Size = Vector3.new(d, d, d)
					glow[i].CFrame = CFrame.new(s + off)
					glow[i].Transparency = 1 - g
				end
				if cores[i] then
					cores[i].Size = Vector3.new(d, d, d) * 0.5
					cores[i].CFrame = CFrame.new(s + off + dir * 0.2)
					cores[i].Transparency = 1 - g
				end
			end
		end
		-- The cone opens from the eyes at release (the NOVA front, R .. R + 0.24), holds through the stun, fades.
		local open = outBack(lin(t, R - 0.02, R + 0.24))
		local vis = (if t < R - 0.02 then 0 else 1) * (1 - lin(t, E - 0.6, E - 0.1))
		if vis <= 0.02 or open <= 0.02 then
			parkAll()
			return t < E
		end
		local apex = s + dir * 0.8
		local base = cast.casterFloor + UP * 0.12
		local rr = radius * 0.82 * math.clamp(open, 0, 1)
		local h = H * math.clamp(open, 0, 1.05)
		local fl, tp = {}, {}
		for i = 0, K do
			local d = turnFlat(dir, -half + 2 * half * i / K)
			fl[i] = base + d * rr
			tp[i] = fl[i] + UP * h
		end
		-- ev1: a gaze aimed back past the camera must not wrap the lens: standing pieces within 22 of the camera park.
		local camP = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position
		local function nearCam(p)
			return camP ~= nil and (p - camP).Magnitude < 22
		end
		for i = 1, K do
			local a, b = fl[i - 1], fl[i]
			drawTri(floorPanes[i][1], floorPanes[i][2], base, a, b, 0.2)
			if nearCam((apex + tp[i - 1] + tp[i]) / 3) then
				park(topPanes[i][1])
				park(topPanes[i][2])
			else
				drawTri(topPanes[i][1], topPanes[i][2], apex, tp[i - 1], tp[i], 0.2)
			end
			for _, w in floorPanes[i] do
				if w then
					w.Transparency = 1 - 0.62 * vis
				end
			end
			for _, w in topPanes[i] do
				if w then
					w.Transparency = 1 - 0.2 * vis
				end
			end
			local wl = walls[i]
			if wl then
				local mid = (a + b) * 0.5
				wl.Size = Vector3.new((b - a).Magnitude + 0.2, h, 0.3)
				wl.CFrame = CFrame.lookAt(mid + UP * (h * 0.5), mid + UP * (h * 0.5) + flat(mid - base).Unit)
				wl.Transparency = 1 - 0.3 * vis
			end
			bar(crest[i], tp[i - 1], tp[i], 0.7, 1 - vis)
			if nearCam((a + b) * 0.5 + UP * (h * 0.5)) then
				park(wl)
				park(crest[i])
			end
		end
		for i = 0, K do
			bar(ridges[i + 1], apex, tp[i], 0.45, 1 - 0.9 * vis)
		end
		-- Blood-orange inner beams: from the eyes to points across the far wall at staggered heights, flickering.
		for i, ray in rays do
			local u = (i - 0.5) / nRays
			local d = turnFlat(dir, -half * 0.85 + 2 * half * 0.85 * u)
			local hit = base + d * rr * 0.97 + UP * (h * (0.2 + 0.6 * ((i * 0.37) % 1)))
			local flick = 0.75 + 0.25 * math.sin(t * 9 + i * 1.7)
			bar(ray, apex, hit, 0.35 + 0.3 * (i % 2), 1 - 0.85 * vis * flick)
		end
		return t < E
	end)
	at(cast, R, function()
		local s = socketOf(cast)
		burst(cast, "Energy", "Starburst", { at = s + dir * 1, size = 10, color = { emissive = ART.moon } })
		burst(cast, "Energy", "MuzzleFlare", { at = s + side * 0.55 + dir * 0.8, size = 5, color = { emissive = ART.core } })
		burst(cast, "Energy", "MuzzleFlare", { at = s - side * 0.55 + dir * 0.8, size = 5, color = { emissive = ART.core } })
	end)
	at(cast, C, function()
		burst(cast, "Impact", "ShockRingGround", { at = cast.casterFloor + dir * 10, size = 30, color = { emissive = ART.violet, dark = ART.dark } })
		speciesBurst(cast, "MistBurst", { at = cast.casterFloor + dir * (radius * 0.85) + UP * 9, size = 34, color = { emissive = ART.violet, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
end

-- ── Q Night feast ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Dusk (one per client through SkySetPiece; a second Q extends it): the sky turns dusk purple while any Q is live.
-- Targets are computed from the piece's true base, never from the live value (batch 5 brief).
local skyCasts = {}
local skyPiece = nil
local function stepSky()
	local best = 0
	for cast in skyCasts do
		if cast.ended then
			skyCasts[cast] = nil
		else
			best = math.max(best, cast.dusk or 0)
		end
	end
	if not next(skyCasts) then
		if skyPiece then
			skyPiece:Pop()
			skyPiece = nil
		end
		return
	end
	if not skyPiece then
		skyPiece = SkySetPiece.Push("L05")
	end
	local d = best
	local function lerpBase(group, key, target)
		local b = skyPiece:Base(group, key)
		if b == nil then
			return nil
		end
		if typeof(b) == "Color3" then
			return b:Lerp(target, d)
		end
		return b + (target - b) * d
	end
	local props = {
		Lighting = {
			ClockTime = lerpBase("Lighting", "ClockTime", 18.3),
			Brightness = lerpBase("Lighting", "Brightness", 1.1),
			Ambient = lerpBase("Lighting", "Ambient", Color3.fromRGB(78, 46, 110)),
			OutdoorAmbient = lerpBase("Lighting", "OutdoorAmbient", Color3.fromRGB(96, 58, 128)),
		},
		ColorCorrection = {
			TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(246, 232, 255), d), -- r07: 232,206,255 capped white at lum 214 (< the 215 white-hot cut)
			Saturation = 0.12 * d,
			Contrast = 0.12 * d,
			Brightness = 0,
		},
	}
	local c = lerpBase("Atmosphere", "Color", Color3.fromRGB(120, 66, 150))
	if c ~= nil then
		props.Atmosphere = {
			Color = c,
			Decay = lerpBase("Atmosphere", "Decay", Color3.fromRGB(96, 40, 84)),
			Haze = lerpBase("Atmosphere", "Haze", 1.4),
		}
	end
	skyPiece:Set(props)
end

M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local side = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local ringAt = (parts[4] and parts[4].at) or (C + 1.9)
	local foldFrom, foldTo = ringAt - 0.4, ringAt - 0.04
	local centre = partCentre(cast, 1, 30)
	local radius = 30
	if cast.fp.parts and cast.fp.parts[1] and type(cast.fp.parts[1].radius) == "number" then
		radius = cast.fp.parts[1].radius
	end
	hideWindow(cast, R - 0.08, ringAt + 0.15)
	skyCasts[cast] = true
	cast.feeders, cast.feederCount = {}, 0
	cast.fed = 0
	local X = 60 -- own-part allowance above the per-cast cap for the set piece (bat, moon, whirlpool)
	local KIT = { ball = "SphereShell", cyl = "lens", wedge = "SpikeSingle" }
	local function part(shape, mat, color, kit)
		return ownPart(cast, shape, mat, color, X, if kit == false then nil else kit or KIT[shape])
	end
	-- The bat: hovering over the shadow's far half, facing back at the camera, its wing plane leaning back 25 degrees.
	-- Rework 1 (lead return item 4): nearer the camera and higher, so the spread wings span 43 across in the held frame
	-- against a huge moon (the r05 bat stood 50 ahead and its black membranes vanished into the dusk sky).
	-- ev1 (owner clip): a Q aimed back past the camera stood the bat in front of the lens. The bat and the moon go on
	-- the shadow's far side as the CAMERA sees it, at least 34 beyond the camera (same as dir in the usual aim).
	local cam0 = Workspace.CurrentCamera
	local farV = if cam0 then unitFlat(cam0.CFrame.LookVector, dir) else dir
	local batAt = centre + farV * 8 + UP * 15
	if cam0 then
		local d = (batAt - cam0.CFrame.Position):Dot(farV)
		if d < 34 then
			batAt += farV * (34 - d)
		end
	end
	local moonBase = Vector3.new(batAt.X, centre.Y, batAt.Z) + farV * 54
	local bat = {
		body = part("ball", Enum.Material.SmoothPlastic, ART.night),
		head = part("ball", Enum.Material.SmoothPlastic, ART.night),
		earL = part("wedge", Enum.Material.SmoothPlastic, ART.night),
		earR = part("wedge", Enum.Material.SmoothPlastic, ART.night),
		eyeL = part("ball", Enum.Material.Neon, ART.moon),
		eyeR = part("ball", Enum.Material.Neon, ART.moon),
		chest = part("ball", Enum.Material.Neon, ART.core),
		glow = part("ball", Enum.Material.Neon, ART.mote),
	}
	local wingsP = {}
	for sd = -1, 1, 2 do
		local w = { side = sd, arm = part("block", Enum.Material.Neon, ART.complement, "BeamCylinder"), fingers = {}, membranes = {} }
		for i = 1, 3 do
			w.fingers[i] = part("block", Enum.Material.Neon, ART.mote, "BeamCylinder")
		end
		for i = 1, 4 do
			w.membranes[i] = part("block", Enum.Material.SmoothPlastic, ART.night, "GlassPane")
		end
		table.insert(wingsP, w)
	end
	-- The moon: a full blood-orange disc low behind the bat, a darker orange halo and three craters.
	local moon = {
		disc = part("cyl", Enum.Material.Neon, ART.moon),
		halo = part("cyl", Enum.Material.Neon, ART.complement),
		limb = part("cyl", Enum.Material.Neon, ART.core), -- white-hot limb past the disc (the Q white core)
		c1 = part("cyl", Enum.Material.SmoothPlastic, Color3.fromRGB(214, 92, 40)),
		c2 = if reduced then nil else part("cyl", Enum.Material.SmoothPlastic, Color3.fromRGB(214, 92, 40)),
		c3 = if reduced then nil else part("cyl", Enum.Material.SmoothPlastic, Color3.fromRGB(226, 104, 44)),
	}
	-- The shadow on the field (the D-L), deep plum floor art with a faint orange rim.
	local shadow = part("cyl", Enum.Material.SmoothPlastic, ART.night, false)
	local shadowRim = nil -- r02: a RingTorus this wide is a 6-stud red band on the floor (bright floor wash); dropped
	-- The whirlpool: motes spiralling in from the shadow's edge up into the bat's chest.
	local nV = if reduced then 10 else 24
	local vortex = {}
	for i = 1, nV do
		vortex[i] = { part = part("ball", Enum.Material.Neon, if i % 3 == 0 then ART.core else ART.mote), phase = (i - 1) / nV, turn = (i * 0.618) % 1 }
	end
	-- Feeder streams (every enemy the drain hit): motes cycling from the enemy up into the chest.
	local per = if reduced then 2 else 3
	local feederBalls = {}
	for i = 1, (if reduced then 5 else 12) * per do
		feederBalls[i] = part("ball", Enum.Material.Neon, ART.mote)
	end
	-- The ring of stolen light.
	local ringFlat = plain(cast, "RingTorus", ART.complement, Enum.Material.Neon, nativeSize("RingTorus", 4))
	local ringCore = plain(cast, "RingTorus", ART.core, Enum.Material.Neon, nativeSize("RingTorus", 4))
	local ringUp = mesh(cast, "RingTorus", ART.mote, Enum.Material.Neon, nativeSize("RingTorus", 4))

	local function camFacing(p)
		local cam = Workspace.CurrentCamera
		return if cam then unitFlat(cam.CFrame.Position - p, -dir) else -dir
	end
	-- The bat's frame: facing the camera, leaning back; it grows out of the caster in the wind-up.
	local function batFrame(t)
		local grow = smooth(lin(t, W + (R - W) * 0.35, R))
		local p = socketOf(cast):Lerp(batAt, grow)
		local f = camFacing(p)
		return CFrame.lookAt(p, p + f) * CFrame.Angles(rad(18), 0, 0), (0.15 + 0.85 * grow) * 0.92
	end
	cast.drainTarget = function()
		local cf, s = batFrame(clockOf(cast))
		return (cf * CFrame.new(0, 0.5 * s, -2.4 * s)).Position
	end
	-- Wing openness: half open in the wind-up, snaps to full at release (peak within 0.1 s), folds before the ring.
	local function openAt(t)
		local half = 0.35 * ramp(t, W + (R - W) * 0.35, R - 0.05)
		local full = outBack(lin(t, R - 0.04, R + 0.06))
		local fold = smooth(lin(t, foldFrom, foldTo))
		return math.max(half, full) * (1 - fold)
	end
	local function bone(p, a, b, thick)
		if not p then
			return
		end
		local d = b - a
		p.Size = Vector3.new(thick, thick, math.max(0.1, d.Magnitude))
		p.CFrame = CFrame.lookAt(a + d * 0.5, b)
	end
	local function membrane(p, root, tipA, tipB, normal)
		if not p then
			return
		end
		local along = (tipA + tipB) * 0.5 - root
		local len = along.Magnitude
		local across = tipA - tipB
		local w = across.Magnitude * 0.78
		if len < 0.2 or w < 0.2 then
			park(p)
			return
		end
		local up = along.Unit
		local x = across - up * across:Dot(up)
		x = if x.Magnitude > 1e-3 then x.Unit else up:Cross(normal).Unit
		p.Size = Vector3.new(w, len * 0.96, 0.3)
		p.CFrame = CFrame.fromMatrix(root + along * 0.5, x, up, x:Cross(up))
	end
	local function setVis(list, v)
		for _, p in list do
			if p then
				p.Transparency = 1 - v
			end
		end
	end
	local fingerAngles = { 58, 22, -14 }
	local fingerLens = { 15, 14, 11 }
	element(cast, function(t)
		-- Dusk: falls through the wind-up, holds, lifts in the tail.
		cast.dusk = smooth(lin(t, W, R)) * (1 - smooth(lin(t, E - 0.8, E)))
		local cf, s = batFrame(t)
		local open = openAt(t)
		local vis = ramp(t, W + (R - W) * 0.3, W + (R - W) * 0.5) * (1 - lin(t, ringAt + 0.05, ringAt + 0.3))
		local fed = math.clamp(cast.fed / 10, 0, 1)
		local brighten = ramp(t, C, foldFrom) * 0.6 + 0.4 * fed -- it glows brighter as the motes arrive
		if vis <= 0.01 then
			for _, p in bat do
				park(p)
			end
			for _, w in wingsP do
				park(w.arm)
				for _, p in w.fingers do
					park(p)
				end
				for _, p in w.membranes do
					park(p)
				end
			end
		else
			local function put(p, size, offset, rot)
				if p then
					p.Size = size * s
					p.CFrame = cf * CFrame.new(offset * s) * (rot or CFrame.identity)
					p.Transparency = 1 - vis
				end
			end
			local earRot = CFrame.Angles(0, math.pi * 0.5, 0)
			put(bat.body, Vector3.new(6, 9, 4.6), Vector3.zero)
			put(bat.head, Vector3.new(4.6, 4.2, 4), Vector3.new(0, 6, -0.6))
			put(bat.earL, Vector3.new(0.8, 5, 3), Vector3.new(-1.8, 9.6, -0.2), CFrame.Angles(0, 0, rad(16)) * earRot)
			put(bat.earR, Vector3.new(0.8, 5, 3), Vector3.new(1.8, 9.6, -0.2), CFrame.Angles(0, 0, rad(-16)) * earRot)
			local eye = 1 + 0.4 * brighten
			put(bat.eyeL, Vector3.new(1.3, 0.8, 0.6) * eye, Vector3.new(-1.1, 6.4, -2.4))
			put(bat.eyeR, Vector3.new(1.3, 0.8, 0.6) * eye, Vector3.new(1.1, 6.4, -2.4))
			local core = 4.5 + 3.5 * brighten -- r06: the white chest core is the Q's white-hot read (bright 0.004 < 0.01)
			put(bat.chest, Vector3.new(core, core, core * 0.6), Vector3.new(0, 0.5, -2.4))
			put(bat.glow, Vector3.new(core * 1.5, core * 1.5, 0.4), Vector3.new(0, 0.5, -2.2))
			if bat.glow then
				bat.glow.Transparency = 1 - vis * (0.25 + 0.45 * brighten)
			end
			-- Wings in the wing plane (cf's X and Y): shoulder, wrist (the arm), three fingers splayed and four membranes
			-- between. Open: wrist out and up, fingers fanned to 58 degrees; folded: wrapped down the body.
			local normal = cf.LookVector
			local function world(v)
				return (cf * CFrame.new(v * s)).Position
			end
			for _, w in wingsP do
				local sd = w.side
				local shoulder = Vector3.new(sd * 2.6, 2.2, 0)
				local armA = rad(-45 + 75 * open)
				local wrist = shoulder + Vector3.new(sd * math.cos(armA), math.sin(armA), 0) * 9.5
				local tips = {}
				for i = 1, 3 do
					local a = rad(-80 + (fingerAngles[i] + 80) * open)
					tips[i] = world(wrist + Vector3.new(sd * math.cos(a), math.sin(a), 0.6 * (1 - open)) * fingerLens[i] * (0.55 + 0.45 * open))
				end
				local foot = world(Vector3.new(sd * 1.2, -4.2, 0))
				local wr, sh = world(wrist), world(shoulder)
				bone(w.arm, sh, wr, 0.9 * s)
				for i = 1, 3 do
					bone(w.fingers[i], wr, tips[i], 0.65 * s)
				end
				membrane(w.membranes[1], wr, tips[1], tips[2], normal)
				membrane(w.membranes[2], wr, tips[2], tips[3], normal)
				membrane(w.membranes[3], wr, tips[3], foot, normal)
				membrane(w.membranes[4], sh, wr, foot, normal)
				setVis({ w.arm }, vis * (0.75 + 0.25 * brighten))
				setVis(w.fingers, vis * (0.7 + 0.3 * brighten))
				setVis(w.membranes, vis)
			end
		end
		-- The moon rises low behind the bat through the wind-up and sets in the tail.
		local mr = smooth(lin(t, W, R + 0.3))
		local mvis = mr * (1 - lin(t, E - 0.6, E))
		local mc = moonBase + UP * (-40 + 58 * mr) -- rework 1: a huge moon backing the spread wings
		local mcf = CFrame.lookAt(mc, mc + camFacing(mc)) * CFrame.Angles(0, rad(90), 0)
		if mvis <= 0.01 then
			for _, p in moon do
				park(p)
			end
		else
			local function disc(p, d, offset, tr)
				if p then
					p.Size = Vector3.new(0.4, d, d)
					p.CFrame = mcf * CFrame.new(offset)
					p.Transparency = 1 - mvis * (1 - tr)
				end
			end
			disc(moon.halo, 82, Vector3.new(-0.6, 0, 0), 0.6)
			disc(moon.disc, 66, Vector3.zero, 0)
			disc(moon.c1, 13, Vector3.new(0.3, 14, -12), 0.2)
			disc(moon.c2, 9, Vector3.new(0.3, -17, 10), 0.25)
			disc(moon.c3, 7, Vector3.new(0.3, 5, 21), 0.3)
			disc(moon.limb, 71, Vector3.new(-0.3, 0, 0), 0.1 - 0.1 * brighten)
		end
		-- The shadow spreads as the wings open.
		local sv = smooth(lin(t, R - 0.05, R + 0.3)) * (1 - lin(t, ringAt, E - 0.2))
		local sd = radius * 2 * (0.4 + 0.6 * sv)
		if shadow then
			if sv <= 0.01 then
				park(shadow)
			else
				shadow.Size = Vector3.new(0.1, sd, sd)
				shadow.CFrame = CFrame.new(centre + UP * 0.06) * CFrame.Angles(0, 0, rad(90))
				shadow.Transparency = 1 - 0.7 * sv
			end
		end
		if shadowRim then
			if sv <= 0.01 then
				hide(shadowRim)
			else
				shadowRim:SetSize(Vector3.new(sd, 0.2, sd))
				shadowRim:PivotTo(CFrame.new(centre + UP * 0.12))
				shadowRim:SetTransparency(1 - 0.3 * sv)
			end
		end
		-- The whirlpool: from the shadow's edge, spiralling in and up into the chest over 1.1 s while the wings are open.
		local chest = (cf * CFrame.new(0, 0.5 * s, -2.4 * s)).Position
		local wv = ramp(t, R, R + 0.2) * (1 - ramp(t, foldFrom, foldTo))
		for _, m in vortex do
			if m.part then
				if wv <= 0.02 then
					park(m.part)
				else
					local u = ((t - R) / 1.1 + m.phase) % 1
					local a = (m.turn + u * 1.6) * math.pi * 2
					local r = radius * 0.9 * (1 - u)
					local radial = side * math.cos(a) + dir * math.sin(a)
					local p = (centre + radial * r + UP * 0.8):Lerp(chest, smooth(u) ^ 1.4) + radial * r * 0.15 * math.sin(math.pi * u)
					local d = 0.9 + 0.6 * u
					m.part.Size = Vector3.new(d, d, d)
					m.part.CFrame = CFrame.new(p)
					m.part.Transparency = 1 - wv * (0.4 + 0.6 * u)
				end
			end
		end
		-- Feeder streams from every enemy the drain hit.
		local i = 0
		for id, fd in cast.feeders do
			local model = fd.model
			if not model.Parent then
				cast.feeders[id] = nil
				cast.feederCount -= 1
			else
				local top, ext = enemyTop(model)
				local from = top + UP * (ext.Y * 0.2)
				for j = 1, per do
					i += 1
					local b = feederBalls[i]
					if b then
						if wv <= 0.02 then
							park(b)
						else
							local u = ((t - fd.since) / 0.7 + (j - 1) / per) % 1
							local spin = u * math.pi * 3
							local p = from:Lerp(chest, u) + (side * math.cos(spin) + dir * math.sin(spin)) * 2.5 * math.sin(math.pi * u) + UP * 6 * math.sin(math.pi * u)
							local d = 1.1 - 0.4 * u
							b.Size = Vector3.new(d, d, d)
							b.CFrame = CFrame.new(p)
							b.Transparency = 0.05
							if u > 0.92 then
								cast.fed += 0.01
							end
						end
					end
				end
			end
		end
		for j = i + 1, #feederBalls do
			park(feederBalls[j])
		end
		-- The ring of stolen light at the fold: a flat orange ring with a white-hot inner ring sweeping out to the
		-- shadow's edge, and a tilted ring opening round the bat (an ellipse from the camera, never a bullseye).
		local u = lin(t, ringAt, ringAt + 0.4)
		local rvis = if t < ringAt then 0 else (1 - lin(t, ringAt + 0.3, ringAt + 0.9))
		if rvis <= 0.01 then
			hide(ringFlat)
			hide(ringCore)
			hide(ringUp)
		else
			local d = 6 + (radius * 2 - 6) * smooth(u)
			if ringFlat then
				ringFlat:SetSize(Vector3.new(d, 2.2, d))
				ringFlat:PivotTo(CFrame.new(centre + UP * 2.4))
				ringFlat:SetTransparency(1 - 0.6 * rvis)
			end
			if ringCore then
				ringCore:SetSize(Vector3.new(d * 0.94, 0.5, d * 0.94))
				ringCore:PivotTo(CFrame.new(centre + UP * 2.6))
				ringCore:SetTransparency(1)
			end
			if ringUp then
				local du = 8 + 30 * smooth(u)
				local axis = (UP * 0.8 + camFacing(batAt) * 0.6).Unit
				local rx = side - axis * side:Dot(axis)
				ringUp:SetSize(Vector3.new(du, 1.6, du))
				ringUp:PivotTo(CFrame.fromMatrix(batAt, rx.Unit, axis))
				ringUp:SetTransparency(1 - 0.6 * rvis)
			end
		end
		return t < E
	end)
	-- Niagara: the whirlpool's sheet between the shadow and the chest, held while the wings are open (source and path),
	-- MoteStream sheets lifting off the shadow's rim, the Starburst and the dark MistBurst at the ring (contact, decay).
	at(cast, R, function()
		speciesBurst(cast, "MoteVortex", { at = centre:Lerp(batAt, 0.5), size = 70, loopFor = math.max(0.3, foldFrom - R), color = { emissive = ART.mote, dark = ART.dark } }, { "Energy", "EnergyMotes" })
		burst(cast, "Energy", "Starburst", { at = batAt + UP * 2, size = 30, color = { emissive = ART.mote } })
	end)
	local nextLift = C
	element(cast, function(t)
		if t >= nextLift and t < foldFrom then
			nextLift = t + (if reduced then 0.4 else 0.2)
			local a = (t * 2.3) % (math.pi * 2)
			local p = centre + (side * math.cos(a) + dir * math.sin(a)) * radius * 0.8
			speciesBurst(cast, "MoteStream", { at = p + UP * 2, size = 18, color = { emissive = ART.mote, dark = ART.dark } }, { "Energy", "EnergyMotes" })
		end
		return t < foldFrom
	end)
	at(cast, ringAt, function()
		burst(cast, "Energy", "Starburst", { at = batAt, size = 22, color = { emissive = ART.mote } })
		burst(cast, "Energy", "EnergyImpact", { at = centre + UP * 3, size = 18, color = { emissive = ART.complement } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2.2, color = { emissive = ART.complement, dark = ART.dark } })
		speciesBurst(cast, "MistBurst", { at = batAt, size = 40, color = { emissive = ART.violet, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Hook cue: the shield (orange motes orbiting the L05 pet and its owner, one per 0.1 of shield, up to five each)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local cuePool = {}
local function cuePart()
	local p = table.remove(cuePool)
	if not p then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = ART.mote
		p.Size = Vector3.new(0.7, 0.7, 0.7)
		p.Parent = getFolder()
	end
	return p
end

local function dropCue(key, cue)
	for _, p in cue.parts do
		p.CFrame = PARK
		table.insert(cuePool, p)
	end
	table.clear(cue.parts)
	cues[key] = nil
end

local function stepCues()
	for _, player in Players:GetPlayers() do
		local shield = player:GetAttribute("AbilityDrainShieldL05")
		local key = player.UserId
		local cue = cues[key]
		if type(shield) == "number" and shield > 0.001 then
			if not cue then
				cue = { userId = key, shield = shield, parts = {} }
				cues[key] = cue
				stats.shieldCues += 1
			end
			cue.shield = shield
			local n = math.clamp(math.ceil(shield * 10), 1, 5)
			local anchors = {}
			local pet = companion(key, KIT_ID)
			if pet then
				local ok, pv = pcall(pet.GetPivot, pet)
				if ok then
					table.insert(anchors, { p = pv.Position + Vector3.new(0, 3, 0), r = 4.5 }) -- r11: chest height (at floor level the cue read as floor art past F's disc, law 10)
				end
			end
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				table.insert(anchors, { p = root.Position + Vector3.new(0, 1.2, 0), r = 2.6 })
			end
			local want = n * #anchors
			while #cue.parts < want do
				table.insert(cue.parts, cuePart())
			end
			while #cue.parts > want do
				local p = table.remove(cue.parts)
				p.CFrame = PARK
				table.insert(cuePool, p)
			end
			local now = serverNow()
			local i = 0
			for _, a in anchors do
				for j = 1, n do
					i += 1
					local p = cue.parts[i]
					local th = now * 2.4 + j / n * math.pi * 2
					p.CFrame = CFrame.new(a.p + Vector3.new(math.cos(th) * a.r, 0.6 + 0.5 * math.sin(now * 3 + j), math.sin(th) * a.r))
					p.Transparency = 0.15
					law11Part(p, a.p.Y - 4.5)
				end
			end
		elseif cue then
			dropCue(key, cue)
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
	freeOwn(cast)
	table.clear(cast.forms)
	cast.feeders = nil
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

-- With AbilityOverhaul on, CastDirector poses only the avatar, so the follower's skinned profile casts
-- (BodyPlanProfiles/L05, keyed by the legacy action names) are armed here on the cast clock (as S50 does).
local PROFILE_CAST = { M1 = "L05ClapperPulse", E = "L05DuskToll", F = "L05BelfryReturn", R = "L05MutedBronze", Q = "L05NightCarillon" }

local function posePetCaster(cast, payload)
	local action = PROFILE_CAST[cast.slot]
	if action and PetController and PetController.Pose then
		local k = cast.k
		pcall(PetController.Pose, cast.userId, action, k.windupAt, k.releaseAt, "Pet", payload.aim, payload.solo,
			payload.targetId, nil, cast.speciesId or KIT_ID)
	end
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local hook = type(k.hook) == "table" and k.hook or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		drain = type(hook.drain) == "table" and hook.drain or nil,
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
		posePetCaster(cast, payload)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[L05] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[L05] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[L05] element: " .. tostring(alive))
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
			if clockOf(cast) > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
	local ok, err = pcall(stepSky)
	if not ok then
		warn("[L05] sky: " .. tostring(err))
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
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

-- Hook: one AbilityDrainL05 write per part that hit (server op `drain`); the motes stream back to that cast's caster.
local shieldOwners = {}
local function onDrain(player)
	local raw = player:GetAttribute("AbilityDrainL05")
	if type(raw) ~= "string" then
		return
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return
	end
	local cast = data.castId and casts[data.castId]
	if cast and not cast.ended then
		local ok2, err = pcall(drainMotes, cast, data)
		if not ok2 then
			warn("[L05] drain: " .. tostring(err))
		end
	end
end

local function onShield(player)
	local v = player:GetAttribute("AbilityDrainShieldL05")
	shieldOwners[player.UserId] = if type(v) == "number" and v > 0.001 then true else nil
end

local function watchPlayer(player)
	player:GetAttributeChangedSignal("AbilityDrainL05"):Connect(function()
		onDrain(player)
	end)
	player:GetAttributeChangedSignal("AbilityDrainShieldL05"):Connect(function()
		onShield(player)
	end)
	onShield(player)
end

local MESHES = { "CrescentThick", "CrescentThin", "RingTorus" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		shieldOwners[player.UserId] = nil
	end)
	-- The pet performance (and the hide while the colony, the mist or the giant bat stands in) is written just before
	-- render, after PetController's pose and BodyPlanPose. The avatar's body belongs to the universal avatar cast clip:
	-- L05 writes no avatar joints and never hides the avatar.
	RunService:BindToRenderStep("DuskfangCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(cues) or next(shieldOwners) or next(skyCasts) or skyPiece then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "BatSwarm" }, { SPECIES_LIB, "MistBurst" }, { SPECIES_LIB, "MoteStream" }, { SPECIES_LIB, "MoteVortex" },
			{ "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "MuzzleFlare" }, { "Energy", "EnergyMotes" },
			{ "Energy", "EnergyImpact" }, { "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" }, { "Impact", "SpeedCone" },
			{ "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("DuskfangStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "DuskfangStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live L05 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no L05 companion" }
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
