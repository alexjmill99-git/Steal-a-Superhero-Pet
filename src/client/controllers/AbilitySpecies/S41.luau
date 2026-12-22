--!nonstrict
-- S41 Moonphase species hero layers (pet ability overhaul, Phase 4 batch 6). Loaded by CastDirector's species loader.
-- Template seam: batch 5 S20 Rainlope (S13 seam: skinned body-plan rig, channel -> bone map, J3 Reduced fix, K3 law 11
-- fix, SkySetPiece). Decisions: D:\Roblox\SuperheroPetsbility\S41\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S41". The Cast Director draws the shared spectacle stack; this module
-- draws Moonphase's intangibility: ghost-silver mantas built from faceted triangles (silver metal when solid, pale
-- see-through silver while a ghost) with a moonlit blue outline and a deep navy mist behind; M1's after-images that
-- solidify into crescent blades, E's five mantas rising through the pack and turning solid, F's pleated silver phase
-- wall, R's giant wingtip reaching up through the floor and dragging the pack under, and the Q: a huge full moon, the
-- field turned to moonlit cobalt glass with the enemies outlines only, a 46-wide manta swimming through them and
-- surfacing through the moon's reflection, and the snap back into pale-blue glass shards.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map; hidden on the client only while it is "under the floor" in E). Avatar casts never pose
-- the avatar: a ghost manta leaves the hand and performs ahead of it.
--
-- Hook "Intangible" has no server op (lead pre-ruling, 3 Dec): the kit rows carry it (Slow on the passing parts, a
-- heavier solid part). Clients read no hook state. Enemies the mist passes through are made see-through on this
-- client only (LocalTransparencyModifier, restored at End) and outlined by one Highlight per touched enemy.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16, K3).
-- The Q's sky goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/S41 (NS_GhostMist, NS_GlassShatter, NS_PhaseRipple, NS_MoonHalo), registered by the
-- generated Vfx/S41MoonphaseNiagara module as library "Moonphase" once baked.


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
local RigOk, Rig = pcall(function()
	return require(controllers:WaitForChild("AbilityRigDouble", 5))
end)
if not RigOk then
	Rig = nil
end

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S41MoonphaseNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Moonphase (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Moonphase = Library.Moonphase or entries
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

local KIT_ID = "S41"
-- Species art palette (Decisions): white-hot core (cores and edges only), ghost silver metal (solid bodies), moonlit
-- blue (the glowing outline and lit edges: `lime` is the ROLE edge role), cobalt (the saturated role), deep cobalt,
-- deep navy (the palette dark, never near-black), slate silver (`grey`), the ghost tint (see-through bodies) and moon.
local ART = {
	core = Color3.fromRGB(236, 244, 255),
	saturated = Color3.fromRGB(46, 90, 196),
	deep = Color3.fromRGB(30, 56, 132),
	dark = Color3.fromRGB(20, 28, 66),
	complement = Color3.fromRGB(168, 180, 204),
	lime = Color3.fromRGB(150, 200, 255),
	grey = Color3.fromRGB(98, 110, 136),
	silver = Color3.fromRGB(150, 162, 188),
	silverHi = Color3.fromRGB(186, 196, 218),
	ghost = Color3.fromRGB(170, 196, 236),
	glass = Color3.fromRGB(34, 66, 150),
	moon = Color3.fromRGB(206, 216, 238),
	maria = Color3.fromRGB(120, 134, 170),
}
local SPECIES_LIB = "Moonphase"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (batch 6 template: the channel -> bone map and the fallback groups are in the head part) ──
-- Cast performance (MoonphaseRig, ray; skinned body-plan seam from S13/S20)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Channels (model space, the pet faces -Z): +X pitch lifts the nose; Root carries the whole body (translation sinks or
-- lifts it); WingL / WingR are the pectoral discs (the profile's lead joint Fin{S}: the root starts every stroke and the
-- wave runs out to FinOuter and FinTip), keyed as a roll about the forward axis: performPet's flap() gives each side
-- its own sign so "+" lifts both wings; Lobes are the cephalic lobes (both, a pitch); Tail the whip. Retarget is a
-- map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Root = { { "Root", 1 } },
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	Lobes = { { "LobeL", 1 }, { "LobeR", 1 } },
	WingL = { { "FinL", 0.45 }, { "FinOuterL", 0.35 }, { "FinTipL", 0.2 } },
	WingR = { { "FinR", 0.45 }, { "FinOuterR", 0.35 }, { "FinTipR", 0.2 } },
	Tail = { { "Tail1", 0.45 }, { "Tail2", 0.35 }, { "TailTip", 0.2 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", WingL = "FinL", WingR = "FinR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "FinL", "FinR", "Tail" }
-- ownPart's default colour when a call passes none (batch 6: the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- unused (no hook cue); Species.Debug reads it
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, mantas = 0, ghosted = 0, hiddenFrames = 0,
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
	for _, part in cast.rigParts or {} do
		if part.Parent then
			law11Part(part, floorY)
		end
	end
end

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("MoonphaseFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MoonphaseFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

-- Soft-hero retrofit (G07, 10 Dec): own parts may be pooled MeshKit stand-ins (G06 kitstand, `kit`).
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

local function ownPart(cast, shape, material, color, extra, kit)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	if kit then
		local kp = kitPart({ name = "S41Kit", shape = SHAPES[shape] or Enum.PartType.Block, size = Vector3.one, color = color or OWN_DEFAULT_COLOR,
			material = material or Enum.Material.Neon, kit = kit }, tostring(cast.id) .. "#kit")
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


-- (BONE_MAP, GROUP_MAP and GROUP_ORDER are in the head part.)

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- Pet performance on the rig: deltas per channel at cast time t. The manta performs every move itself (hidden only while
-- it is under the floor in E). Joints that start each move (Decisions): the pectoral fin roots (the profile's lead joint)
-- start every stroke; M1 a fins-high draw then a power downstroke and lunge (beat 2 adds a barrel roll, the finisher a
-- slam that jolts it solid); E the nose (it pitches down and sinks through the floor, resurfacing nose-up); F both fins
-- (a high raise, then a double downstroke that pushes the wall off); R the right fin (it reaches up and over, then pulls
-- down); Q the head (it rises nose-up to the moon on slow wide strokes and jolts at the snap).
-- flap(deg): + lifts both wings (the left and right fins roll about the forward axis with opposite signs; Studio checks
-- the sign on MoonphaseRig and flips WING_SIGN if the wings go down).
local WING_SIGN = 1
local function flap(out, left, right_)
	out.WingL = (out.WingL or CFrame.identity) * CFrame.Angles(0, 0, rad(-WING_SIGN * left))
	out.WingR = (out.WingR or CFrame.identity) * CFrame.Angles(0, 0, rad(WING_SIGN * (right_ or left)))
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
		local load = ramp(t, W, R) * (1 - ramp(t, R, R + 0.08))
		local stroke = ramp(t, R - 0.02, R + 0.12) * (1 - ramp(t, C + 0.1, E)) * settle
		local wave = math.sin((t - W) * 9)
		out.Body = pitch(-10 * load + 6 * stroke)
		flap(out, 34 * load - 26 * stroke + 6 * wave * stroke)
		out.Tail = ang(12 * load - 10 * stroke, 0, 0)
		out.Lobes = pitch(-10 * load + 14 * stroke)
		if beat == 2 then
			local roll = smooth(ramp(t, R - 0.04, C + 0.16))
			out.Body = out.Body * ang(0, 0, 360 * roll * settle)
		elseif beat == 3 then
			local slam = ramp(t, C - 0.03, C + 0.04) * (1 - ramp(t, C + 0.2, E))
			flap(out, 20 * load - 18 * slam)
			out.Body = out.Body * pitch(16 * slam)
			out.Head = pitch(-12 * slam)
			out.Root = CFrame.new(0, 0.8 * slam, 0)
		end
	elseif slot == "E" then
		-- It sinks through the floor nose-first through the wind-up; hidden from the release (cast.hideFrom); it
		-- resurfaces nose-up in the tail (cast.hideTo) and settles.
		local dive = smooth(ramp(t, W, R))
		local rise = smooth(ramp(t, cast.hideTo or (E - 0.5), E - 0.1))
		local under = dive * (1 - rise)
		out.Root = CFrame.new(0, -4.5 * under, 0)
		out.Body = pitch(-30 * dive * (1 - rise) + 24 * rise * (1 - ramp(t, E - 0.15, E + 0.3)))
		flap(out, 28 * dive * (1 - rise) - 12 * rise)
		out.Tail = ang(22 * dive, 0, 0)
		out.Lobes = pitch(-16 * dive + 12 * rise)
	elseif slot == "F" then
		local raise = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.05))
		local push = ramp(t, R - 0.05, R + 0.06) * (1 - ramp(t, C + 0.35, C + 0.7)) * settle
		local second = math.max(0, math.sin(math.clamp((t - R) / 0.4, 0, 1) * math.pi * 2)) * push
		out.Body = pitch(12 * raise - 8 * push) * CFrame.new(0, 0, -0.8 * push)
		flap(out, 46 * raise - 32 * push + 18 * second)
		out.Head = pitch(8 * raise - 6 * push)
		out.Tail = ang(-16 * raise + 14 * push, 0, 0)
		out.Lobes = pitch(20 * raise)
	elseif slot == "R" then
		local reach = ramp(t, W, R) * (1 - ramp(t, C, C + 0.12))
		local pull = ramp(t, C - 0.04, C + 0.1) * (1 - ramp(t, C + 0.8, E)) * settle
		out.Body = ang(0, 8 * reach, 24 * reach - 10 * pull) * pitch(-6 * pull)
		flap(out, 10 * reach - 8 * pull, 62 * reach - 36 * pull)
		out.Head = ang(0, -10 * reach, 0)
		out.Tail = ang(10 * pull, -16 * reach, 0)
		out.Lobes = pitch(18 * reach)
	elseif slot == "Q" then
		local snapAt = (cast.qSnapAt or (C + 2.0))
		local rise = smooth(ramp(t, W, R)) * settle
		local swim = math.sin((t - W) * 3.2)
		local jolt = ramp(t, snapAt - 0.03, snapAt + 0.03) * (1 - ramp(t, snapAt + 0.08, snapAt + 0.45))
		out.Root = CFrame.new(0, 2.5 * rise, 0)
		out.Body = pitch(18 * rise - 10 * jolt)
		flap(out, (22 * swim + 6) * rise + 24 * jolt)
		out.Head = pitch(10 * rise)
		out.Tail = ang(8 * swim * rise, 6 * swim * rise, 0)
		out.Lobes = pitch(20 * rise)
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
-- Mantas: faceted triangle bodies (two Wedge own parts per triangle), vertices posed per frame
-- ════════════════════════════════════════════════════════════════════════════════════════════════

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

-- A triangle a, b, c (world points) from two wedges, `thick` studs thick (EgoMoose's method).
local function tri(w1, w2, a, b, c, thick)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local cross = ac:Cross(ab)
	if cross.Magnitude < 1e-4 or bc.Magnitude < 1e-4 then
		w1.CFrame = PARK
		w2.CFrame = PARK
		return
	end
	local rightV = cross.Unit
	local upV = bc:Cross(rightV).Unit
	local backV = bc.Unit
	local height = math.abs(ab:Dot(upV))
	w1.Size = Vector3.new(thick, math.max(0.05, height), math.max(0.05, math.abs(ab:Dot(backV))))
	w1.CFrame = CFrame.fromMatrix((a + b) / 2, rightV, upV, backV)
	w2.Size = Vector3.new(thick, math.max(0.05, height), math.max(0.05, math.abs(ac:Dot(backV))))
	w2.CFrame = CFrame.fromMatrix((a + c) / 2, -rightV, upV, -backV)
end

-- Manta vertices in the manta's frame (half-span units; -Z the nose, +Y the back, +X its right). flapL/flapR lift the
-- wing tips (half-span units); the leading and trailing facets follow at 0.45 and 0.35.
local function mantaVerts(flapL, flapR)
	-- Studio r04: the first outline (tips level with the centre, short thin tail) read as a faceted diamond or
	-- crystal. Now the manta's own outline: a blunt head set back between two forward cephalic lobes, a convex
	-- leading edge, tips swept well back, a concave trailing edge and a long tail.
	local v = {
		H = Vector3.new(0, 0.02, -0.5),
		C = Vector3.new(0, 0.05, -0.02),
		B = Vector3.new(0, 0.02, 0.44),
		Tt = Vector3.new(0.34, 0.0, 1.42), -- r1: a thin whip tail flicked aside (straight back it read as an umbrella pole)
	}
	for _, side in { { "L", -1, flapL }, { "R", 1, flapR } } do
		local n, s, f = side[1], side[2], side[3]
		v["LE" .. n] = Vector3.new(s * 0.58, 0.45 * f, -0.2)
		v["T" .. n] = Vector3.new(s * 1.0, 1.0 * f, 0.46)
		v["TE" .. n] = Vector3.new(s * 0.36, 0.35 * f, 0.16)
		-- r1 (lead return 2, Edit-mode probes): a manta outline, not a kite or umbrella: tips swept well back (z 0.46), a
		-- deeply concave trailing edge (TE forward at 0.16), a flat back (no centre ribs), forward horn-like cephalic lobes
		v["Lt" .. n] = Vector3.new(s * 0.16, 0.03, -0.8)
		v["La" .. n] = Vector3.new(s * 0.05, 0.02, -0.5)
		v["Lb" .. n] = Vector3.new(s * 0.24, 0.02, -0.42)
	end
	return v
end

-- Triangles: { a, b, c, colour role }. Full: four facets a wing (leading facets lit silver, trailing slate) and the
-- cephalic lobes in cobalt; lite: the diamond (two a side).
local MANTA_FULL = {
	{ "H", "LEL", "C", "hi" }, { "LEL", "TL", "C", "body" }, { "TL", "TEL", "C", "trail" }, { "TEL", "B", "C", "body" },
	{ "H", "LER", "C", "hi" }, { "LER", "TR", "C", "body" }, { "TR", "TER", "C", "trail" }, { "TER", "B", "C", "body" },
	{ "LaL", "LtL", "LbL", "lobe" }, { "LaR", "LtR", "LbR", "lobe" },
}
local MANTA_LITE = { -- r04: the leading-edge facet and the lobes too (8 triangles + tail = 17 parts)
	{ "H", "LEL", "C", "hi" }, { "LEL", "TL", "C", "body" }, { "TL", "B", "C", "trail" },
	{ "H", "LER", "C", "hi" }, { "LER", "TR", "C", "body" }, { "TR", "B", "C", "trail" },
	{ "LaL", "LtL", "LbL", "lobe" }, { "LaR", "LtR", "LbR", "lobe" },
}
-- Studio r01: Metal bodies read near-black against the night sky and the dark floor. Solid now = lit leading facets
-- (Neon steel-blue silver), SmoothPlastic silver bodies, slate trailing facets, Neon cobalt lobes (checklist 1: lit
-- silver with a moonlit blue edge and a navy dark layer behind, never white).
-- full1 checklist: silverHi bodies read pale grey (item 1); bodies are steel-blue silver, trailing facets deep cobalt.
local MANTA_SOLID = { hi = ART.silver:Lerp(ART.saturated, 0.3), body = ART.silver:Lerp(ART.saturated, 0.35), trail = ART.deep, lobe = ART.saturated }
local MANTA_MAT = { hi = Enum.Material.Neon, body = Enum.Material.SmoothPlastic, trail = Enum.Material.SmoothPlastic, lobe = Enum.Material.Neon }

-- The belly (r1, lead return 2: "a pale belly / dark back"): the wing triangles again, just under the back, in pale
-- silver, so a banked or climbing manta shows its pale underside against its dark steel back.
local BELLY = { hi = true, body = true, trail = true }
local BELLY_COLOR = Color3.fromRGB(176, 188, 214)


-- Soft-hero retrofit (G07, 10 Dec): every manta is a copy of the pet's own MoonphaseRig mesh (AbilityRigDouble): one
-- rest-pose snapshot per client, its texture stripped so the ghost-to-silver colour and the outline Highlight carry over;
-- the flap poses each copy's fin bones (BONE_MAP weights). The wedge manta stays as the fallback when no S41 companion
-- with a mesh body is in the workspace.
local mantaSnap, mantaTried, mantaSpan = nil, 0, 1
local FIN_BONES = { L = { { "FinL", 0.45 }, { "FinOuterL", 0.35 }, { "FinTipL", 0.2 } }, R = { { "FinR", 0.45 }, { "FinOuterR", 0.35 }, { "FinTipR", 0.2 } } }
local finSign = nil -- { flap = +-1, sweep = +-1 } per side, measured on the first copy
local mantaAxes = nil -- the manta frame (-Z nose, +X right fin, +Y back) in the double's pivot space
local function mantaSource(cast)
	if mantaSnap or not Rig or os.clock() - mantaTried < 2 then
		return mantaSnap
	end
	mantaTried = os.clock()
	local model = companion(cast.userId, KIT_ID)
	if not (model and model.PrimaryPart) then
		local folder_ = Workspace:FindFirstChild("EchowingCompanions")
		for _, mm in (if folder_ then folder_:GetChildren() else {}) do
			if mm:IsA("Model") and mm:GetAttribute("SpeciesId") == KIT_ID and mm.PrimaryPart then
				model = mm
				break
			end
		end
	end
	if not (model and model.PrimaryPart) then
		return nil
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "S41Manta" })
	if not ok or not snap or snap.kind ~= "mesh" or snap.height < 0.2 then
		return nil
	end
	for _, b in snap.bones do -- the rest pose (the live pet may be mid-stroke)
		b.transform = CFrame.identity
		b.bone.Transform = CFrame.identity
	end
	for _, d in snap.model:GetDescendants() do
		if d:IsA("SurfaceAppearance") or d:IsA("Decal") or d:IsA("Texture") then
			d:Destroy()
		end
	end
	for _, e in snap.parts do
		if e.part:IsA("MeshPart") then
			e.part.TextureID = ""
		end
		e.part.Material = Enum.Material.SmoothPlastic
	end
	local _, size = snap.model:GetBoundingBox()
	mantaSpan = math.max(0.5, size.X)
	mantaSnap = snap
	return snap
end

local function boneIndex(d)
	local byName = {}
	for _, b in d.bones do
		byName[b.bone.Name] = b.bone
	end
	return byName
end

-- On the first copy: which way a +angle about each fin bone's Z lifts the tip (flap) and about its Y sweeps it forward.
local function measureAxes(d, bones)
	local pv = d.model:GetPivot()
	local function at(n)
		local b = bones[n]
		return b and pv:PointToObjectSpace(b.TransformedWorldCFrame.Position)
	end
	local head, tail, tipR, tipL = at("Head"), at("TailTip") or at("Tail1"), at("FinTipR"), at("FinTipL")
	if not (head and tail and tipR and tipL) then
		return CFrame.identity
	end
	local back = Vector3.new(tail.X - head.X, 0, tail.Z - head.Z).Unit
	local rightV = Vector3.new(tipR.X - tipL.X, 0, tipR.Z - tipL.Z)
	rightV = (rightV - back * rightV:Dot(back)).Unit
	local upV = back:Cross(rightV)
	if upV.Y < 0 then
		rightV = -rightV
		upV = -upV
	end
	local _, size = d.model:GetBoundingBox()
	mantaSpan = math.max(0.5, math.abs(rightV.X) * size.X + math.abs(rightV.Z) * size.Z)
	return CFrame.fromMatrix(Vector3.zero, rightV, upV, back)
end

local function measureFins(bones)
	local function tipMove(root, tip, delta)
		if not (root and tip) then
			return Vector3.zero
		end
		local p0 = tip.TransformedWorldCFrame.Position
		root.Transform = delta
		local p1 = tip.TransformedWorldCFrame.Position
		root.Transform = CFrame.identity
		return p1 - p0
	end
	local signs = {}
	for side, list in FIN_BONES do
		local root, tip = bones[list[1][1]], bones[list[3][1]]
		local up = tipMove(root, tip, CFrame.Angles(0.4, 0, 0))
		local fw = tipMove(root, tip, CFrame.Angles(0, 0.4, 0))
		local nose = -(mantaAxes or CFrame.identity).ZVector
		signs[side] = { flap = if up.Y >= 0 then 1 else -1, sweep = if fw:Dot(nose) >= 0 then 1 else -1 }
	end
	return signs
end

local function newRigManta(cast)
	local snap = mantaSource(cast)
	if not snap then
		return nil
	end
	local ok, d = pcall(Rig.Copy, snap, { parent = getFolder(), name = "Manta" })
	if not ok or not d then
		return nil
	end
	local bones = boneIndex(d)
	if not mantaAxes then
		mantaAxes = measureAxes(d, bones)
	end
	if not finSign then
		finSign = measureFins(bones)
	end
	cast.rigParts = cast.rigParts or {}
	local parts = {}
	for _, e in d.parts do
		table.insert(parts, e.part)
		table.insert(cast.rigParts, e.part)
	end
	return { rig = d, bones = bones, parts = parts, model = d.model, tris = {} }
end

-- Fin pose: lift (tip rise in half-span units, as mantaVerts) and sweep (radians, tip toward the nose) per side.
local function poseFins(m, liftL, liftR, sweepL, sweepR)
	for side, list in FIN_BONES do
		local sg = finSign[side]
		local lift = if side == "L" then liftL else liftR
		local sweep = (if side == "L" then sweepL else sweepR) or 0
		local a = math.atan(lift) * 1.25
		for _, bw in list do
			local b = m.bones[bw[1]]
			if b then
				b.Transform = CFrame.Angles(sg.flap * a * bw[2], sg.sweep * sweep * bw[2], 0)
			end
		end
	end
end

-- A manta (own parts in a Model with one moonlit blue outline Highlight). Returns the manta or nil.
-- opts.belly adds the pale belly layer.
local function newManta(cast, detail, extra, palette, opts)
	local list = if detail == "full" then MANTA_FULL else MANTA_LITE
	local rm = newRigManta(cast)
	local m = rm or { tris = {} }
	m.cast, m.list, m.pal, m.mats = cast, list, palette or MANTA_SOLID, opts and opts.mats
	if not rm then
		m.model = Instance.new("Model")
		m.model.Name = "Manta"
		m.model.Parent = getFolder()
	end
	local model = m.model
	for _, t in (if rm then {} else list) do
		local w1 = ownPart(cast, "wedge", Enum.Material.Metal, MANTA_SOLID[t[4]], extra)
		local w2 = ownPart(cast, "wedge", Enum.Material.Metal, MANTA_SOLID[t[4]], extra)
		if w1 and w2 then
			w1.Parent, w2.Parent = model, model
			table.insert(m.tris, { w1, w2, t })
		end
	end
	if opts and opts.belly and not rm then
		m.belly = {}
		for _, t in list do
			if BELLY[t[4]] then
				local w1 = ownPart(cast, "wedge", Enum.Material.SmoothPlastic, BELLY_COLOR, extra)
				local w2 = ownPart(cast, "wedge", Enum.Material.SmoothPlastic, BELLY_COLOR, extra)
				if w1 and w2 then
					w1.Parent, w2.Parent = model, model
					table.insert(m.belly, { w1, w2, t })
				end
			end
		end
	end
	m.tail = if rm then nil else ownPart(cast, "block", Enum.Material.Metal, ART.grey, extra)
	if m.tail then
		m.tail.Parent = model
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.lime
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	m.highlight = hl
	stats.mantas += 1
	table.insert(cast.forms, m) -- endCast destroys the Model after freeOwn parks its parts
	return m
end

-- Pose a manta: cf = its frame (-Z nose, +Y back), S = half-span in studs (<= 0.05 hides it), flapL/R in half-span units,
-- solid 0 (a see-through ghost) .. 1 (silver metal), fade 0..1 (1 = shown).
local function drawManta(m, cf, S, flapL, flapR, solid, fade)
	if not m or m.dead then
		return
	end
	local hidden = S <= 0.05 or (fade or 1) <= 0.02
	if m.rig then
		if hidden then
			m.model:PivotTo(PARK)
			m.highlight.Enabled = false
			return
		end
		m.highlight.Enabled = true
		local solidK = clamp(solid or 1, 0, 1)
		local tr = 1 - (fade or 1) * (0.28 + 0.72 * solidK)
		local k = 2 * S / mantaSpan / m.rig.baseScale
		-- the wedge manta's frame is its body centre; the double's pivot is its belly at the centre
		Rig.Place(m.rig, cf * CFrame.new(0, -0.35 * m.rig.height * k, 0) * mantaAxes:Inverse(), k)
		poseFins(m, flapL or 0, flapR or flapL or 0, m.sweepL, m.sweepR)
		local col = ART.ghost:Lerp(m.pal.hi:Lerp(m.pal.body, 0.5), solidK)
		local mat = if solidK > 0.5 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		for _, p in m.parts do
			p.Color = col
			p.Material = mat
			p.Transparency = tr
		end
		m.highlight.OutlineColor = m.outline or ART.lime:Lerp(ART.core, 0.25 * solidK)
		return
	end
	if hidden then
		for _, t in m.tris do
			t[1].CFrame = PARK
			t[2].CFrame = PARK
		end
		for _, t in m.belly or {} do
			t[1].CFrame = PARK
			t[2].CFrame = PARK
		end
		if m.tail then
			m.tail.CFrame = PARK
		end
		m.highlight.Enabled = false
		return
	end
	m.highlight.Enabled = true
	local v = mantaVerts(flapL or 0, flapR or flapL or 0)
	local solidK = clamp(solid or 1, 0, 1)
	-- a ghost is mostly see-through (full2: half-opaque ghosts out-covered E's solid beat), solid is opaque
	local tr = 1 - (fade or 1) * (0.28 + 0.72 * solidK)
	local thick = math.max(0.08, S * 0.05)
	local function w(name)
		return cf:PointToWorldSpace(v[name] * S)
	end
	for _, t in m.tris do
		local spec = t[3]
		tri(t[1], t[2], w(spec[1]), w(spec[2]), w(spec[3]), thick)
		local col = ART.ghost:Lerp(m.pal[spec[4]], solidK)
		local mat = if solidK > 0.5 then (m.mats or MANTA_MAT)[spec[4]] else Enum.Material.SmoothPlastic
		for i = 1, 2 do
			local p = t[i]
			p.Color = col
			p.Material = mat
			p.Transparency = tr
		end
	end
	if m.belly then
		-- the belly: the same triangles pushed 1.6 thicknesses down the manta's -Y (its underside)
		local down = -cf.UpVector * (thick * 1.6)
		for _, t in m.belly do
			local spec = t[3]
			tri(t[1], t[2], w(spec[1]) + down, w(spec[2]) + down, w(spec[3]) + down, thick)
			local col = ART.ghost:Lerp(BELLY_COLOR, solidK)
			for i = 1, 2 do
				t[i].Color = col
				t[i].Transparency = tr
			end
		end
	end
	if m.tail then
		local a, b = w("B"), w("Tt")
		m.tail.Size = Vector3.new(math.max(0.2, S * 0.028), math.max(0.2, S * 0.024), (b - a).Magnitude)
		m.tail.CFrame = CFrame.lookAt((a + b) / 2, b)
		m.tail.Color = ART.ghost:Lerp(ART.grey, solidK)
		m.tail.Transparency = tr
	end
	m.highlight.OutlineColor = m.outline or ART.lime:Lerp(ART.core, 0.25 * solidK)
end

-- ── Intangibility on enemies (client only): see-through + an outline, restored at End ─────────────
local function enemiesIn(test)
	local out = {}
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		if m:IsA("Model") and m.Parent then
			local ok, pivot = pcall(m.GetPivot, m)
			if ok and test(pivot.Position) then
				table.insert(out, m)
			end
		end
	end
	return out
end

-- Set an enemy's see-through amount (0 = normal, 1 = invisible) and outline it; whiten = Highlight fill 0..1.
local function ghostEnemy(cast, model, amount, whiten)
	cast.ghosted = cast.ghosted or {}
	local g = cast.ghosted[model]
	if not g then
		local count = 0
		for _ in cast.ghosted do
			count += 1
		end
		g = { parts = {} }
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(g.parts, d)
			end
		end
		if count < 8 then -- Highlight budget (12 a cast): at most eight enemy outlines
			local hl = Instance.new("Highlight")
			hl.FillColor = ART.core
			hl.FillTransparency = 1
			hl.OutlineColor = ART.lime
			hl.OutlineTransparency = 0.1
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = model
			hl.Parent = getFolder()
			g.highlight = hl
		end
		cast.ghosted[model] = g
		stats.ghosted += 1
	end
	for _, p in g.parts do
		if p.Parent then
			p.LocalTransparencyModifier = amount
		end
	end
	if g.highlight then
		g.highlight.Enabled = amount > 0.02 or (whiten or 0) > 0.02
		g.highlight.FillTransparency = 1 - 0.75 * clamp(whiten or 0, 0, 1)
	end
end

local function restoreEnemies(cast)
	for _, g in cast.ghosted or {} do
		for _, p in g.parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		if g.highlight then
			g.highlight:Destroy()
		end
	end
	cast.ghosted = nil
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

-- A white-hot glint where a body turns solid: four thin white Neon blades (a moonlight star) snapping open toward the
-- camera over 0.06 s and gone by 0.36 s, over a white ImpactFlash (the brightest 5% sits on the hero's contact).
local function glint(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.4, color = { emissive = ART.core } })
	local blades = {}
	for i = 1, 4 do
		blades[i] = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "GlassPane")
	end
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.06)
		local fade = 1 - lin(t, t0 + 0.14, t0 + 0.36)
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - pos, -Vector3.zAxis) else -Vector3.zAxis
		for i, b in blades do
			if b then
				if fade <= 0 then
					b.CFrame = PARK
				else
					local len = size * (if i % 2 == 0 then 0.55 else 1) * (0.35 + 0.65 * outBack(a))
					b.Size = Vector3.new(len * 0.07, len, 0.15)
					b.CFrame = look(pos, -toCam) * CFrame.Angles(0, 0, rad(i * 45))
					b.Transparency = 1 - fade
				end
			end
		end
		return fade > 0
	end)
end

-- A solid crescent blade standing ACROSS `facing` (never end-on): a crescent moon on its lower tip, its chord vertical
-- (`h` tall) and its broad face toward the camera. Moonlit-silver body (CrescentThick, SmoothPlastic: Metal reads black
-- against the night sky), a white-hot edge (CrescentThin) on the outer arc just in front, a moonlit blue rim a size up
-- behind and a deep navy haze behind that. pose(t) returns pos (floor point), facing, scale (0 hides), fade, alive,
-- cant (degrees rolled about `facing`). MeshKit: the chord is X, the bulge -Z, the pivot the curvature centre
-- (pivot.z / nativeSize.z = 1.107 thick, 0.810 thin, in Z studs from the bbox centre).
local function crescentPivot(centre, facing, cant, zs, k, mirror, lean)
	local f = unitFlat(facing)
	local up = UP
	local cf = CFrame.fromMatrix(centre, up, f, up:Cross(f))
	-- r1 (lead return 1): `lean` tips the blade's top along `facing` (its travel), degrees, forward positive
	local rot = CFrame.fromAxisAngle(f, rad(cant or 0)) * CFrame.fromAxisAngle(f:Cross(UP), rad(-(lean or 0)))
	cf = rot * (cf - cf.Position) + cf.Position
	if mirror then
		cf = cf * CFrame.Angles(0, math.pi, 0)
	end
	return cf * CFrame.new(0, 0, k * zs)
end
local function moonBlade(cast, w, h, pose, mirror)
	local zB = 0.4358 * h
	-- r02: plain silver read white in daylight (checklist 1); the body is a steel-blue silver, white only on the edge
	-- r1 (lead return 1: "pale white crescents"): the body is a mid steel-silver (silver -> deep cobalt 0.55), the rim
	-- behind it moonlit blue (the pale lime Neon rim read white), the white-hot edge a thin cutting line only, and a
	-- navy haze behind at every quality (the dark value layer)
	local EDGE_K = 0.3
	local body = mesh(cast, "CrescentThick", ART.silver:Lerp(ART.deep, 0.55), Enum.Material.SmoothPlastic, Vector3.new(h, 0.9, zB))
	local edge = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(h * 1.0, 0.4, 0.4315 * h * EDGE_K))
	local rim = mesh(cast, "CrescentThick", ART.lime:Lerp(ART.saturated, 0.55), Enum.Material.Neon, Vector3.new(h * 1.07, 0.6, zB * 1.12))
	local back = haze(cast, "CrescentThick", Vector3.new(h * 1.22, 0.7, zB * 1.4))
	element(cast, function(t)
		local pos, facing, s, fade, alive, cant, lean = pose(t)
		if not pos or (s or 0) <= 0.02 or (fade or 0) <= 0 then
			hide(body)
			hide(edge)
			hide(rim)
			hide(back)
			return alive ~= false
		end
		local f = unitFlat(facing)
		local centre = pos + UP * (h * 0.5 * s + 0.4)
		if body then
			body:SetSize(Vector3.new(h * s, 0.9 * s, zB * s))
			body:PivotTo(crescentPivot(centre, f, cant, zB * s, 1.107, mirror, lean))
			body:SetTransparency(1 - fade)
		end
		if edge then
			-- the thin crescent's outer arc on the body's outer arc: bbox fronts aligned (front at -0.5 zs for both)
			local zs = 0.4315 * h * EDGE_K * s
			local off = (zB * s - zs) * 0.5
			local c2 = centre - f * 0.55 + (crescentPivot(centre, f, cant, 0, 0, mirror, lean).ZVector * -off)
			edge:SetSize(Vector3.new(h * s, 0.4 * s, zs))
			edge:PivotTo(crescentPivot(c2, f, cant, zs, 0.810, mirror, lean))
			edge:SetTransparency(1 - fade)
		end
		if rim then
			rim:SetSize(Vector3.new(h * 1.07 * s, 0.6 * s, zB * 1.12 * s))
			rim:PivotTo(crescentPivot(centre + f * 0.5, f, cant, zB * 1.12 * s, 1.107, mirror, lean))
			rim:SetTransparency(1 - fade)
		end
		if back then
			back:SetSize(Vector3.new(h * 1.22 * s, 0.7 * s, zB * 1.4 * s))
			back:PivotTo(crescentPivot(centre + f * 1.3, f, cant, zB * 1.4 * s, 1.107, mirror, lean))
			back:SetTransparency(1 - 0.8 * fade)
		end
		return alive ~= false
	end)
end

-- A flat floor disc (own Cylinder part) of radius r at p (a palette dark: J8, never a bright floor disc).
local function floorDisc(part, p, r, y)
	part.Size = Vector3.new(0.2, r * 2, r * 2)
	part.CFrame = CFrame.new(p + UP * (y or 0.08)) * CFrame.Angles(0, 0, rad(90))
end

local function ripple(cast, p, size)
	speciesBurst(cast, "PhaseRipple", { at = p, size = size, color = { emissive = ART.lime, dark = ART.dark } }, { "Impact", "ShockRingGround" })
end

local function mist(cast, p, size, loopFor)
	-- r05: a navy-black dark pass read as black smoke blobs; the mist's dark layer is deep cobalt
	return speciesBurst(cast, "GhostMist", { at = p, size = size, loopFor = loopFor, color = { emissive = ART.silver:Lerp(ART.saturated, 0.4), dark = ART.deep } }, { "Impact", "SmokeLinger" })
end

local function shatter(cast, p, size)
	-- r1: the t02 GlassShatter sheet fills about half its 100-stud cell; the size doubles so it keeps the stand-in's reach
	if Library[SPECIES_LIB] and Library[SPECIES_LIB].GlassShatter then
		size *= 2
	end
	speciesBurst(cast, "GlassShatter", { at = p, size = size, color = { emissive = ART.lime, dark = ART.dark } }, { "Impact", "RubbleSpray" })
end

-- A frame whose -Z points along `nose` and whose +Y (the manta's back) faces `back` as closely as possible.
local function noseFrame(pos, nose, back)
	local z = -nose.Unit
	local y = (back - z * back:Dot(z))
	if y.Magnitude < 1e-3 then
		y = UP - z * UP:Dot(z)
	end
	y = y.Unit
	local x = y:Cross(z)
	return CFrame.fromMatrix(pos, x, y, z)
end

local M = {}

-- ── M1 Ghost glide: three glides through the pack; each after-image solidifies into a blade 12 tall ───────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local mv = type(k.movement) == "table" and k.movement or {}
	local from = typeof(mv.from) == "Vector3" and Vector3.new(mv.from.X, cast.floorY, mv.from.Z) or cast.casterFloor
	local to = typeof(mv.to) == "Vector3" and Vector3.new(mv.to.X, cast.floorY, mv.to.Z) or (from + dir * (mv.distance or 10))
	local reduced = qualityOf(cast) == "Reduced"
	-- The after-image: a lite ghost manta (span 9) that leaves the socket at the release, glides the path ahead of the
	-- caster and, at the contact, pitches up and solidifies into the blade (it hands over to the blade over 0.08 s).
	local ghost = newManta(cast, "lite")
	local src
	local endAt = if beat == 3 then from + dir * 4 else to + dir * 4
	element(cast, function(t)
		if t < R - 0.03 then
			drawManta(ghost, CFrame.identity, 0)
			return true
		end
		src = src or socketOf(cast)
		local u = smooth(lin(t, R - 0.03, C))
		local up = lin(t, C - 0.04, C + 0.06)
		local p = src:Lerp(endAt + UP * 3, u) + UP * (3 * up)
		local nose = (dir * (1 - up) + UP * up)
		local fade = 1 - lin(t, C + 0.02, C + 0.1)
		local roll = if beat == 2 then 360 * u else 0
		drawManta(ghost, noseFrame(p, nose, UP * (1 - up) - dir * up) * CFrame.Angles(0, 0, rad(roll)), 4.5,
			0.25 * math.sin((t - R) * 18), nil, 0.15, fade)
		return t < C + 0.12
	end)
	-- The path layer: ghost mist peeling off the glide.
	-- full1: the finisher's mist at the caster (4 ahead) washed the release frame white and the picker held it; the
	-- finisher's mist now rises at the blade line just before the contact
	if beat == 3 then
		at(cast, C - 0.12, function()
			local o = fp.origin and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or from
			local fd = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, dir) or dir
			mist(cast, o + fd * 14 + UP * 4, 16, 0.4)
		end)
	else
		at(cast, R, function()
			mist(cast, from:Lerp(endAt, 0.5) + UP * 3, 16, math.max(0.3, C - R + 0.25))
		end)
	end
	if beat == 1 or beat == 2 then
		-- Beat 1: one blade 12 tall upright across the path; beat 2: canted 40 deg (the barrel roll's exit).
		-- r01-r02: 5.6 ahead of the lane origin it filled the frame (cover 0.27); it stands at the glide's end instead
		local at_ = endAt + dir * 2
		local cant = if beat == 2 then -35 else 12
		moonBlade(cast, 12, 12, function(t)
			if t < C - 0.04 then
				return nil, dir, 0, 0, true
			end
			local a = lin(t, C - 0.04, C + 0.1)
			local fade = 1 - lin(t, C + 0.22, C + 0.42)
			return at_, dir, 0.35 + 0.65 * outBack(a), fade, t < E, cant
		end, beat == 2)
		at(cast, C, function()
			-- r1: the glint sits on the cutting edge at mid height, small (the top-tip stars read as white tips)
			glint(cast, at_ + UP * 7 - dir * 0.8, 4)
			shatter(cast, at_ + UP * 6, 14)
		end)
	else
		-- The finisher: all three after-images turn solid at once across the F-M fan: three blades 16 tall.
		-- r1 (lead return 1: three upright crescents side by side read as a crown / standing fan): each blade stands at
		-- its own depth on the fan front (13, 22, 17 ahead; lateral -13, 0, +15), all face the camera, and each cuts
		-- along its own travel: the side blades slide outward 6 studs leaning 30 deg into the slide, the centre one
		-- drives forward 6 studs with its top leaning 24 deg forward.
		local o = fp.origin and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or from
		local fd = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, dir) or dir
		local frg = right(fd)
		local LAYOUT = {
			{ side = -13, fwd = 13, travel = -frg, cant = -30, lean = 0, born = 0.06 },
			{ side = 0, fwd = 22, travel = fd, cant = 6, lean = 24, born = 0 },
			{ side = 15, fwd = 17, travel = frg, cant = 30, lean = 0, born = 0.03 },
		}
		for i, L in LAYOUT do
			local p0 = o + fd * L.fwd + frg * L.side
			moonBlade(cast, 11, 16, function(t)
				local born = C - 0.04 + L.born
				if t < born then
					return nil, fd, 0, 0, true
				end
				local a = lin(t, born, born + 0.12)
				local slide = 6 * smooth(lin(t, born, C + 0.35))
				local fade = 1 - lin(t, C + 0.3, C + 0.55)
				return p0 + L.travel * slide, fd, 0.35 + 0.65 * outBack(a), fade, t < E, L.cant, L.lean
			end, i == 3)
			at(cast, C + L.born, function()
				glint(cast, p0 + UP * 9 - fd * 0.8, if i == 2 then 6 else 5)
				shatter(cast, p0 + UP * 7, if i == 2 then 24 else 18)
			end)
		end
		local r = 17
		if not reduced then
			at(cast, C, function()
				ripple(cast, o + fd * r, 26)
			end)
		end
	end
end

-- ── E Solid again: it sinks; five ghost mantas rise through the pack and turn solid at once ─────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.3 }
	local centre = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 16)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (p1.footprint and p1.footprint.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	local n = if reduced then 3 else 5
	local rgt = right(dir)
	-- Where they rise (r1, lead return 2: the five merged into one faceted tent over the caster): a fixed school across
	-- the disc, every spot ahead of the caster (>= 16 ahead, none over the caster's head or between camera and
	-- caster), spaced so no two silhouettes overlap from the follow camera: the biggest at the far centre (33 ahead),
	-- two at +-15 lateral (25 ahead), two at +-29 lateral (16 ahead). Each rises through the enemies standing there.
	local FORMATION = {
		-- full4 (law 10: the outer holes lay 11 past the disc): every spot and hole now inside the disc, offsets from
		-- its centre; separation comes from depth, size and each one's own diagonal leap (tilt, degrees outward)
		{ side = -2, fwd = 12, S = 12, tilt = -35 },
		{ side = -13, fwd = 4, S = 7.5, tilt = -55 },
		{ side = 13, fwd = 4, S = 7.5, tilt = 55 },
		{ side = -16, fwd = -7, S = 6, tilt = -62 },
		{ side = 16, fwd = -7, S = 6, tilt = 48 },
	}
	local spots, specs = {}, {}
	local fs = math.clamp(radius / 22, 0.6, 1.3)
	for i = 1, n do
		local L = FORMATION[i]
		table.insert(spots, centre + dir * (L.fwd * fs) + rgt * (L.side * fs))
		table.insert(specs, L)
	end
	-- The pet goes under at the release and resurfaces in the tail (client-side hide; the rig is never edited).
	cast.hideFrom = R - 0.02
	cast.hideTo = E - 0.5
	-- Avatar casts: a small ghost manta leaves the hand and dives into the floor at the avatar's feet.
	if cast.casterKind ~= "pet" then
		local diver = newManta(cast, "lite")
		local src
		element(cast, function(t)
			local u = lin(t, W + 0.1, R)
			if u <= 0 or t > R + 0.05 then
				drawManta(diver, CFrame.identity, 0)
				return t < R + 0.1
			end
			src = src or socketOf(cast)
			local target = cast.casterFloor + dir * 3 - UP * 2
			local p = src:Lerp(target, smooth(u)) + UP * (2 * math.sin(math.pi * u))
			drawManta(diver, noseFrame(p, (target - src).Unit, UP), 3, 0.3 * math.sin(t * 16), nil, 0, 1 - lin(t, R - 0.05, R + 0.05))
			return true
		end)
	end
	at(cast, R - 0.1, function()
		ripple(cast, cast.casterFloor + dir * 2, 18) -- the source: it sinks through the floor
	end)
	-- The holes they rise from: deep navy discs that open under each spot during the anticipation (palette dark floor).
	local holes = {}
	for i, p in spots do
		local d = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.dark)
		if d then
			table.insert(holes, { part = d, p = p, i = i })
		end
	end
	element(cast, function(t)
		local open = smooth(lin(t, W + 0.2, R)) * (1 - smooth(lin(t, C + 0.6, E - 0.2)))
		for _, h in holes do
			if open <= 0.02 then
				h.part.CFrame = PARK
			else
				floorDisc(h.part, h.p, (if h.i == 1 then 5 else 3.5) * open, 0.06)
				h.part.Transparency = 0.15
			end
		end
		return t < E
	end)
	for i, p in spots do
		at(cast, R - 0.25 + i * 0.03, function()
			ripple(cast, p, if i == 1 then 26 else 20)
		end)
	end
	-- The mantas: nose up, their backs to the camera, rising from under the floor through the enemies.
	for i, p in spots do
		local L = specs[i]
		-- r1: every manta a manta: lite outline (lobes, swept wings, whip tail) with the pale belly layer under a dark
		-- steel back; the far centre one in full detail
		local m = newManta(cast, if i == 1 and not reduced then "full" else "lite", if reduced then 40 else 100, {
			hi = ART.silver:Lerp(ART.saturated, 0.3), body = ART.silver:Lerp(ART.deep, 0.5), trail = ART.silver:Lerp(ART.deep, 0.62), lobe = ART.saturated, -- w05: navy trailing facets read as umbrella ribs
		}, { belly = true })
		-- Studio r01-r05 (nose-up pentagon = parasols; knife-edge banks merged into a tent, lead return 2): each now
		-- breaches three-quarter: nose up 50 deg and heading 35 deg out from the lane (the side ones away from the
		-- centre), back toward the camera with its own roll, wings spread, so the outline (lobes, wings, tail) reads.
		-- Top = about 2 S + 4 (centre S 10.5: 25, slot 24+).
		local S = L.S
		-- w01: nose-up and heading away showed each wing plane edge-on (umbrellas); the wing plane now faces the camera
		-- and the nose climbs 48 deg across the view (outward), a little away from the camera: a breaching manta seen
		-- three-quarter from behind, its whole outline in the screen plane.
		local peakY = 1.3 * S + 3
		local riseAt = R - 0.06 + (i - 1) * 0.03
		local sgn = if L.side < 0 then -1 else 1
		element(cast, function(t)
			if t < riseAt then
				drawManta(m, CFrame.identity, 0)
				return true
			end
			local rise = outBack(lin(t, riseAt, C + 0.22))
			local float = 1.5 * smooth(lin(t, C + 0.22, C + 0.7))
			local dive = smooth(lin(t, C + 0.7, E - 0.15)) -- they arc over and dive back through the floor into mist
			local y = -2 * S + (peakY + 2 * S) * rise + float - 2.4 * S * dive * dive
			local cam = Workspace.CurrentCamera
			local toCam = if cam then (cam.CFrame.Position - (p + UP * y)).Unit else -dir
			local flatCam = unitFlat(toCam, -dir)
			local across = -right(flatCam)
			-- probes 3-5: face-on (the manta outline standing in the screen plane); full4: nose-up read as umbrellas, so
			-- each leaps on its own diagonal (L.tilt from vertical, + = screen right)
			local tl = rad(L.tilt)
			local nose = UP * (math.cos(tl) * (1 - 2 * dive)) + across * math.sin(tl) - flatCam * 0.25 -- in the tail it noses over and dives
			local frame = noseFrame(p + UP * y, nose, toCam)
			local solid = if t >= p2.at - 0.02 then 1 - 0.6 * dive else 0.1
			local fade = 1 - lin(t, E - 0.45, E - 0.1)
			drawManta(m, frame, S, 0.22 * math.sin((t - riseAt) * 6 + i), nil, solid, fade)
			return t < E
		end)
		-- The wake: ghost mist through the rise; the solidify: a white glint and glass shatter at each body.
		at(cast, riseAt, function()
			mist(cast, p + UP * 9, if i == 1 then 26 else 22, math.max(0.3, p2.at - riseAt + 0.25))
		end)
		at(cast, p2.at, function()
			glint(cast, p + UP * (peakY + S * 0.75), if i == 1 then 12 else 9)
			if not reduced or i == 1 then
				shatter(cast, p + UP * peakY, if i == 1 then 34 else 26)
			end
		end)
	end
	at(cast, C + 1.0, function()
		ripple(cast, centre, radius * 1.6) -- the tail: they sink back through the floor
	end)
end

-- ── F Phase wall: a sheet of silver mist 20 tall slides down the lane; what it touches flickers, then jolts ─────────
-- r3 (3 Dec, owner rule "hard and soft heroes"): mist is a soft hero. The wall's mass is two locked GhostMist volumes
-- riding the front (a silver-grey body sheet from the dark pass, `hero = true`, and a pale moonlit-blue lit layer from
-- the emissive pass) over one dark DomeScallop core (~55% of the wall). The pleated SmoothPlastic panes, Neon top bars
-- and foot blocks are gone. Same height (20), width (26), sweep, flicker and jolt.
local F_BODY_CELL = 22 -- studs per body sprite (a churning puff about half its cell wide)
local F_LIT_CELL = 16
local F_LIFE = 0.95
local F_TINT = 1.5 -- the baked mist is mid grey: lift the wanted colour so it lands on it on screen

local function liftTint(c, k)
	return Color3.new(math.min(1, c.R * k), math.min(1, c.G * k), math.min(1, c.B * k))
end

local function mistVolume(cast, pass, cell, rate, tint, extra)
	local lib = Library[SPECIES_LIB]
	if not (Flip.Volume and lib and lib.GhostMist) then
		return nil
	end
	local opts = { at = PARK, box = Vector3.one, size = cell, rate = 0, lifetime = F_LIFE, color = tint, passes = { pass },
		spin = 30, rise = 0.6, locked = true, castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID }
	for key, v in extra or {} do
		opts[key] = v
	end
	local ok, h = pcall(Flip.Volume, SPECIES_LIB, "GhostMist", opts)
	if ok and h and #h.emitters > 0 then
		cast.volumes = cast.volumes or {}
		table.insert(cast.volumes, h)
		return { h = h, rate = rate }
	end
	return nil
end

M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.9 }
	local sweepEnd = p1.endsAt or (p1.at + 0.9)
	local o = fp.origin and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or cast.casterFloor
	local L = fp.length or 95
	local halfW = (fp.width or 26) * 0.5
	local rgt = right(dir)
	local H = 20
	local function frontAt(t)
		return 4 + (L - 6) * lin(t, p1.at, sweepEnd)
	end
	-- the mist: body and lit volumes, filled through the wall's whole width and height (the box is inset by about a
	-- quarter cell so the sprites' own spread lands on 26 x 20)
	local body = mistVolume(cast, "dark", F_BODY_CELL, 46, { dark = liftTint(ART.silver:Lerp(ART.deep, 0.25), F_TINT) },
		{ hero = true, reserve = 48, alpha = 0.92 })
	local lit = mistVolume(cast, "emissive", F_LIT_CELL, 26, { emissive = ART.lime }, { reserve = 28, brightness = 1.3, alpha = 0.85 })
	-- the dark core: a scalloped navy bank well inside the mist (~55% wide, ~55% tall), shown just after the mist
	local core = acquire(cast, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = ART.dark:Lerp(ART.deep, 0.35), outline = false, size = Vector3.one })
	local filled = false
	element(cast, function(t)
		local grow = smooth(lin(t, W + 0.08, R))
		local fade = 1 - lin(t, sweepEnd + 0.05, sweepEnd + 0.35)
		local f = frontAt(t)
		local live = grow > 0.02 and fade > 0
		local base = o + dir * f
		-- law 11: no mist is born where a live warning lies under the wall (three floor samples across it)
		local wb = base + UP * 0.5
		local warn = math.min(warningOpacity(wb), warningOpacity(wb + rgt * (halfW * 0.6)), warningOpacity(wb - rgt * (halfW * 0.6)))
		local h = H * grow
		local boxH = math.max(1, h - F_BODY_CELL * 0.3)
		local cf = look(base + UP * (boxH * 0.5 + 1), dir)
		local q = if live then fade * warn else 0
		for _, v in { body, lit } do
			if v then
				local cell = if v == body then F_BODY_CELL else F_LIT_CELL
				local box = Vector3.new(math.max(1, halfW * 2 - cell * 0.5), if v == body then boxH else boxH * 0.8, 3)
				local vcf = if v == body then cf else cf * CFrame.new(0, boxH * 0.1, -1.4) -- the lit layer a little high and in front
				pcall(Flip.VolumeSet, v.h, vcf, box, v.rate * q)
			end
		end
		if live and not filled and grow > 0.6 and q > 0.45 then
			filled = true
			if body then
				pcall(Flip.VolumeEmit, body.h, 14) -- the wall appears whole as it stands up
			end
			if lit then
				pcall(Flip.VolumeEmit, lit.h, 8)
			end
		end
		if core then
			if live and t > W + 0.2 then
				core:SetSize(Vector3.new(halfW * 2 * 0.55, h * 0.55, 4))
				core:PivotTo(look(base - dir * 0.5, dir))
				core:SetTransparency(1 - fade)
			else
				hide(core)
			end
		end
		return t < E
	end)
	at(cast, sweepEnd + 0.06, function()
		for _, v in { body, lit } do
			if v then
				pcall(Flip.VolumeEnd, v.h) -- the mist plays out where the wall stops
			end
		end
	end)
	-- Everything the front reaches flickers see-through for 0.25 s, then snaps back with a white jolt (Stun).
	local hitAt = {}
	element(cast, function(t)
		if t < p1.at or t > sweepEnd + 0.6 then
			return t < E
		end
		local f = frontAt(t)
		for _, m in enemiesIn(function(p)
			local d = p - o
			return math.abs(d:Dot(rgt)) < halfW and d:Dot(dir) > -2 and d:Dot(dir) < L
		end) do
			local along = (m:GetPivot().Position - o):Dot(dir)
			if not hitAt[m] and f >= along then
				hitAt[m] = t
			end
		end
		for m, t0 in hitAt do
			local age = t - t0
			if age < 0.25 then
				ghostEnemy(cast, m, if math.floor(age * 20) % 2 == 0 then 0.85 else 0.2, 0)
			elseif not (cast.jolted and cast.jolted[m]) then
				cast.jolted = cast.jolted or {}
				cast.jolted[m] = true
				ghostEnemy(cast, m, 0, 0)
				local p, ext = enemyTop(m)
				shatter(cast, p + UP * (ext.Y * 0.3), 12)
			end
		end
		return t < E
	end)
	-- Niagara source: a mist puff off the fins or the hand as the wall is pushed off.
	at(cast, R - 0.2, function()
		mist(cast, socketOf(cast), 12, nil)
	end)
	at(cast, C, function()
		glint(cast, o + dir * 7 + UP * (H + 0.5), 10)
	end)
end

-- ── R Reach through: a giant wingtip reaches up through the floor, closes on the pack and drags it under ────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.45 }
	local centre = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 18)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (p1.footprint and p1.footprint.radius) or 16
	local reduced = qualityOf(cast) == "Reduced"
	local rgt = right(dir)
	local inward = -rgt
	-- The fin: a tapered ribbon in the plane of UP and the across axis (it faces the camera, seen in profile as a hook),
	-- 6 spine points (5 quads, 20 wedges), banded silver and cobalt, a moonlit blue leading edge, one outline Highlight.
	local LEN = 32
	local base0 = centre + rgt * (radius - 5) + dir * 3
	local finModel = Instance.new("Model")
	finModel.Name = "Wingtip"
	finModel.Parent = getFolder()
	local fin = { model = finModel, quads = {}, rims = {} }
	table.insert(cast.forms, fin)
	local NQ = 5
	local wing = nil -- needs lead: a half-buried rig copy does not make the hook (retrofit r3/r4); the fin stays
	if wing then
		finModel:Destroy()
		fin.model = wing.model
		local whl = Instance.new("Highlight")
		whl.FillTransparency = 1
		whl.OutlineColor = ART.lime
		whl.OutlineTransparency = 0.05
		whl.DepthMode = Enum.HighlightDepthMode.Occluded
		whl.Adornee = wing.model
		whl.Parent = wing.model
		local HS = LEN -- half-span: the body centre 0.12 LEN under the floor, the right fin standing out of it
		element(cast, function(t)
			local grow = smooth(lin(t, W + 0.1, R - 0.05))
			local curl = smooth(lin(t, R - 0.12, C + 0.05))
			local sink = 22 * smooth(lin(t, p2.at - 0.05, p2.at + 0.45))
			local fade = 1 - lin(t, p2.at + 0.3, p2.at + 0.6)
			if grow <= 0.02 or fade <= 0 then
				wing.model:PivotTo(PARK)
				whl.Enabled = false
				return t < E
			end
			whl.Enabled = true
			local k = 2 * HS / mantaSpan / wing.rig.baseScale
			-- span up (+X = UP), back toward the camera (+Y = -dir), nose inward; the whole body leans a little inward and
			-- the fin bones curl the tip over (the ribbon's 30..155 degree hook)
			local centre0 = base0 - UP * (LEN * 0.12 * grow + LEN * (1 - grow) * 1.12 + sink)
			local cf = CFrame.fromMatrix(centre0, UP, -dir) * CFrame.Angles(0, rad(8 + 14 * curl), 0)
			Rig.Place(wing.rig, cf * CFrame.new(0, -0.35 * wing.rig.height * k, 0) * mantaAxes:Inverse(), k)
			poseFins(wing, 0, 0, 0, rad(20 + 70 * curl))
			local col = ART.deep:Lerp(ART.silverHi, 0.55)
			for _, p in wing.parts do
				p.Color = col
				p.Transparency = 1 - fade
			end
			whl.OutlineColor = ART.lime:Lerp(ART.core, spike(t, C, 0.04, 0.3))
			return t < E
		end)
	end
	for q = 1, (if wing then 0 else NQ) do
		-- Studio r01: alternating bands read as a rainbow arch. Now a fin: cobalt root fading to lit silver at the tip.
		local col = ART.deep:Lerp(ART.silverHi, (q - 1) / (NQ - 1))
		local mat = Enum.Material.SmoothPlastic
		local ws = {}
		for j = 1, 4 do
			ws[j] = ownPart(cast, "wedge", mat, col, 30)
			if ws[j] then
				ws[j].Parent = finModel
			end
		end
		table.insert(fin.quads, ws)
		local rim = ownPart(cast, "block", Enum.Material.Neon, ART.lime, 30)
		if rim then
			rim.Parent = finModel
		end
		table.insert(fin.rims, rim)
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.lime
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = finModel
	hl.Parent = if wing then nil else finModel
	local function spine(grow, curl, sink)
		local pts, norms = {}, {}
		local p = base0 - UP * sink
		local ds = LEN * grow / NQ
		local thetaMax = rad(30 + 125 * curl)
		for q = 0, NQ do
			local th = thetaMax * q / NQ
			local tang = UP * math.cos(th) + inward * math.sin(th)
			pts[q] = p
			norms[q] = inward * math.cos(th) - UP * math.sin(th) -- in-plane, toward the inner (leading) side
			p += tang * ds
		end
		return pts, norms
	end
	element(cast, if wing then function(t)
		return false
	end else function(t)
		local grow = smooth(lin(t, W + 0.1, R - 0.05))
		local curl = smooth(lin(t, R - 0.12, C + 0.05))
		local sink = 22 * smooth(lin(t, p2.at - 0.05, p2.at + 0.45))
		local fade = 1 - lin(t, p2.at + 0.3, p2.at + 0.6)
		if grow <= 0.02 or fade <= 0 then
			for _, ws in fin.quads do
				for _, w in ws do
					w.CFrame = PARK
				end
			end
			for _, r in fin.rims do
				if r then
					r.CFrame = PARK
				end
			end
			hl.Enabled = false
			return t < E
		end
		hl.Enabled = true
		local pts, norms = spine(grow, curl, sink)
		local function edge(q, s)
			local w = (15 * (1 - q / NQ) ^ 1.4 + 0.6) * 0.5
			return pts[q] + norms[q] * (w * s)
		end
		local tr = 1 - fade
		for q = 1, NQ do
			local ws = fin.quads[q]
			local a, b = edge(q - 1, 1), edge(q - 1, -1)
			local c, d = edge(q, 1), edge(q, -1)
			if ws[1] and ws[2] and ws[3] and ws[4] then
				tri(ws[1], ws[2], a, b, c, 0.6)
				tri(ws[3], ws[4], b, d, c, 0.6)
				for _, w in ws do
					w.Transparency = tr
				end
			end
			local rim = fin.rims[q]
			if rim then
				rim.Size = Vector3.new(0.5, 0.5, (c - a).Magnitude + 0.3)
				rim.CFrame = CFrame.lookAt((a + c) / 2, c)
				rim.Color = ART.lime:Lerp(ART.core, spike(t, C, 0.04, 0.3))
				rim.Transparency = tr
			end
		end
		return t < E
	end)
	-- The pool it reaches through: a deep navy disc (palette dark) opening over the D-S, rippling.
	local pool = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.dark)
	element(cast, function(t)
		local open = smooth(lin(t, W + 0.05, R)) * (1 - smooth(lin(t, E - 0.5, E)))
		if not pool then
			return false
		end
		if open <= 0.02 then
			pool.CFrame = PARK
		else
			floorDisc(pool, centre, (radius - 1) * open, 0.07)
			pool.Transparency = 0.2
		end
		return t < E
	end)
	at(cast, W + 0.1, function()
		ripple(cast, base0, 24) -- the source: the wingtip breaks the floor
	end)
	at(cast, R - 0.3, function()
		mist(cast, socketOf(cast), 10, nil)
		mist(cast, function()
			local pts = spine(1, smooth(lin(clockOf(cast), R - 0.12, C + 0.05)), 0)
			return CFrame.new(pts[2])
		end, 30, math.max(0.3, p2.at - clockOf(cast) + 0.3))
	end)
	at(cast, C, function()
		local pts = spine(1, 1, 0)
		glint(cast, pts[NQ] + UP * 1, 11)
		ripple(cast, centre, radius * 2)
	end)
	-- Drag under to the waist: a navy waterline collar at each enemy's waist from the second part.
	local collars = {}
	at(cast, p2.at, function()
		for _, m in enemiesIn(function(p)
			return (Vector3.new(p.X, 0, p.Z) - Vector3.new(centre.X, 0, centre.Z)).Magnitude < radius + 1
		end) do
			if #collars >= (if reduced then 4 else 8) then
				break
			end
			local d = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.deep, 30)
			local rim = not reduced and ownPart(cast, "cyl", Enum.Material.Neon, ART.lime, 30) or nil
			if d then
				table.insert(collars, { part = d, rim = rim, model = m })
			end
		end
		shatter(cast, centre + UP * 3, 30)
	end)
	element(cast, function(t)
		local show = smooth(lin(t, p2.at, p2.at + 0.15)) * (1 - smooth(lin(t, E - 0.45, E - 0.1)))
		for _, c in collars do
			local ok, pivot = pcall(c.model.GetPivot, c.model)
			if show <= 0.02 or not ok or not c.model.Parent then
				c.part.CFrame = PARK
				if c.rim then
					c.rim.CFrame = PARK
				end
			else
				local p = Vector3.new(pivot.Position.X, cast.floorY, pivot.Position.Z)
				floorDisc(c.part, p, 3.4 * show, 2.4)
				c.part.Transparency = 0.1
				if c.rim then
					floorDisc(c.rim, p, 3.7 * show, 2.35)
					c.rim.Transparency = 0.35
				end
			end
		end
		return t < E
	end)
end

-- ── Q The other side: a full moon, the field turned to glass, the manta swims through and surfaces through the
-- moon's reflection; the world snaps back and everything it touched shatters ─────────────────────────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 2.0 }
	local snapAt = p2.at
	cast.qSnapAt = snapAt
	local centre = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 20)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (p1.footprint and p1.footprint.radius) or 40
	local reduced = qualityOf(cast) == "Reduced"
	local extra = if reduced then 10 else 60
	local rgt = right(dir)
	local apex = cast.casterFloor
	local function world(side, fwd, h)
		return apex + rgt * side + dir * fwd + UP * h
	end

	-- Sky: the arbiter turns this client's world to a desaturated moonlit night through the wind-up and snaps it back.
	local piece
	local ok = pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	if not ok then
		piece = nil
	end
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local night = smooth(lin(t, W, R)) * (1 - 0.75 * smooth(lin(t, snapAt, snapAt + 0.3))) * (1 - smooth(lin(t, E - 0.6, E)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.55 * night) },
			ColorCorrection = { Brightness = -0.03 * night, Contrast = 0.15 * night, Saturation = -0.55 * night,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(228, 236, 255), night) }, -- r11: a (186,204,255) tint kept every white under the white-hot floor
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The full moon: 60 across, 190 ahead, rising from below the horizon to 38 up over the wind-up; a moonlit blue halo
	-- ring behind, navy maria in front, a white rim flash at the snap.
	-- r12: an ART.moon Neon disc read pure white (a white hero frame); the moon face is pale moonlit blue and its rim
	-- (the limb disc behind it) carries the white-hot value
	-- r1 (lead return 3d: a near-white flat disc, S19's family): the face is a moonlit blue (pale, not white) with five
	-- darker seas in an irregular band; the white stays on the limb only
	local moon = ownPart(cast, "cyl", Enum.Material.Neon, Color3.fromRGB(96, 124, 192), extra, "lens")
	local halo = ownPart(cast, "cyl", Enum.Material.Neon, ART.saturated, extra, "lens")
	local rimFlash = ownPart(cast, "cyl", Enum.Material.Neon, ART.core, extra, "lens")
	-- the lit limb: a white-hot sliver along the moon's upper right edge (a disc just behind it, offset), the moon's
	-- core value through the whole cast (r06: the held frame's white share was 0.009)
	local limb = ownPart(cast, "cyl", Enum.Material.Neon, ART.core, extra, "lens")
	local maria = {}
	for i = 1, (if reduced then 2 else 5) do
		local p = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, Color3.fromRGB(74, 96, 160), extra, "lens")
		if p then
			-- an irregular diagonal band of seas (r01's three round seas read as a face)
			table.insert(maria, { part = p, off = Vector2.new(({ -4, -14, 9, 15, -11 })[i], ({ 4, 12, -7, 13, -15 })[i]), r = ({ 10, 7.5, 6.5, 4.5, 5.5 })[i] })
		end
	end
	-- Studio r01 (lead ruling 13:16): the moon 190 ahead, 38 up, sat at the frame top and read small. It is now a
	-- huge low moon 100 ahead, radius 36, centre 30 up (its lower part behind the hills), the backdrop the manta
	-- crosses in front of at its own scale (40 ahead).
	local function moonAt(t)
		-- w02: the camera's top edge is ~24 up at 100 ahead: a low moon (centre 12, radius 30) sits behind the manta
		return world(4, 100, -40 + 52 * smooth(lin(t, W, C + 0.6)))
	end
	element(cast, function(t)
		local show = smooth(lin(t, W, W + 0.3)) * (1 - smooth(lin(t, E - 0.5, E)))
		local c = moonAt(t)
		local cam = Workspace.CurrentCamera
		local toCam = cam and unitFlat(cam.CFrame.Position - c, -dir) or -dir
		local function disc(part, offset, r, ahead)
			part.Size = Vector3.new(0.5, r * 2, r * 2)
			part.CFrame = CFrame.fromMatrix(c + toCam * ahead + right(toCam) * offset.X + UP * offset.Y, toCam, UP)
		end
		if show <= 0.02 then
			for _, p in { moon, halo, rimFlash, limb } do
				if p then
					p.CFrame = PARK
				end
			end
			for _, m in maria do
				m.part.CFrame = PARK
			end
			return t < E
		end
		if moon then
			disc(moon, Vector2.zero, 30, 0)
			moon.Transparency = 1 - show
		end
		if halo then
			disc(halo, Vector2.zero, 36, -2)
			halo.Transparency = 1 - 0.35 * show
		end
		if limb then
			disc(limb, Vector2.zero, 32, -0.6) -- r10: a white-hot rim all round the moon (white share 0.006)
			limb.Transparency = 1 - show
		end
		if rimFlash then
			local f = spike(t, snapAt, 0.12, 0.5)
			if f <= 0.02 then
				rimFlash.CFrame = PARK
			else
				disc(rimFlash, Vector2.zero, 31.3, -1)
				rimFlash.Transparency = 1 - f
			end
		end
		for _, m in maria do
			disc(m.part, m.off * 0.83, m.r * 0.83, 0.4)
			m.part.Transparency = 1 - 0.6 * show -- w01: opaque round seas read as a bowling ball
		end
		return t < E
	end)
	at(cast, W + 0.3, function()
		speciesBurst(cast, "MoonHalo", { at = function()
			return CFrame.new(moonAt(clockOf(cast)) - dir * 3)
		end, size = 96, loopFor = math.max(0.5, E - 0.4 - clockOf(cast)), color = { emissive = ART.lime, dark = ART.dark } }, { "Energy", "Starburst" })
	end)

	-- The field fades to glass: a cobalt glass disc (dark, J8) with moonlit blue outline strips (radial spokes and a
	-- polygon rim), and the moon's reflection (a glitter path) toward the surfacing point.
	-- r1 (lead return 3c: the concentric ring arena won the picker at 1.91): the glass is darker and its outline strips
	-- navy-cobalt SmoothPlastic (no emissive); the field spreads later (full at C+1.6)
	local glass = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.glass:Lerp(ART.dark, 0.35), extra)
	local spokes, ring = {}, {}
	local nSpoke, nRing = if reduced then 4 else 8, if reduced then 8 else 16
	local STRIP = ART.saturated:Lerp(ART.dark, 0.4)
	for i = 1, nSpoke do
		spokes[i] = ownPart(cast, "block", Enum.Material.SmoothPlastic, STRIP, extra)
	end
	for i = 1, nRing do -- the glass edge: navy cobalt (r12: white segments read as a bright floor ring, J8)
		ring[i] = ownPart(cast, "block", Enum.Material.SmoothPlastic, STRIP, extra)
	end
	local glitter = {}
	-- the moon path glitters white-hot (r08: the held frame's white share was 0.009 under the 0.01 floor)
	for i = 1, (if reduced then 4 else 10) do
		glitter[i] = ownPart(cast, "block", Enum.Material.Neon, if i % 3 == 0 then ART.lime else ART.core, extra)
	end
	local surf = world(-12, 34, 0)
	element(cast, function(t)
		-- the glass spreads out from the caster while the manta swims (full at C+1.4), so the frame fills toward the
		-- identity beat instead of peaking at the release (r01's picker held the bare field at C+0.24)
		local spread = (0.15 + 0.85 * smooth(lin(t, C + 0.5, C + 1.6))) * smooth(lin(t, R - 0.6, R - 0.3)) * (1 - smooth(lin(t, snapAt + 0.05, snapAt + 0.12)))
		local r = radius * spread
		if glass then
			if spread <= 0.02 then
				glass.CFrame = PARK
			else
				floorDisc(glass, centre, r, 0.05)
				glass.Transparency = 0.3
			end
		end
		for i, s in spokes do
			if s then
				if spread <= 0.02 then
					s.CFrame = PARK
				else
					local d = turnFlat(dir, (i - 0.5) * 360 / nSpoke)
					s.Size = Vector3.new(0.3, 0.12, r * 0.95)
					s.CFrame = look(centre + d * (r * 0.5) + UP * 0.14, d)
					s.Transparency = 0.25
				end
			end
		end
		for i, s in ring do
			if s then
				if spread <= 0.02 then
					s.CFrame = PARK
				else
					local a0, a1 = (i - 1) * 360 / nRing, i * 360 / nRing
					local q0, q1 = centre + turnFlat(dir, a0) * (r * 0.97), centre + turnFlat(dir, a1) * (r * 0.97)
					s.Size = Vector3.new(0.5, 0.14, (q1 - q0).Magnitude)
					s.CFrame = CFrame.lookAt((q0 + q1) / 2 + UP * 0.15, (q0 + q1) / 2 + UP * 0.15 + (q1 - q0))
					s.Transparency = 0.15
				end
			end
		end
		local gl = smooth(lin(t, R - 0.4, R + 0.3)) * (1 - smooth(lin(t, snapAt + 0.05, snapAt + 0.12)))
		for i, g in glitter do
			if g then
				if gl <= 0.02 then
					g.CFrame = PARK
				else
					local fwd = 20 + i * 2.4 + 1.5 * math.sin(t * 3 + i)
					local p = world(-12 + (fwd - 40) * 0.3 + 1.8 * math.sin(i * 2.1 + t * 4), fwd + 6, 0.16)
					g.Size = Vector3.new(0.6, 0.15, 4 + (i % 3) * 2)
					g.CFrame = look(p, rgt)
					g.Transparency = 1 - 0.55 * gl
				end
			end
		end
		return t < E
	end)

	-- Enemies on the field: see-through, outlines only; each manta crossing whitens them; the snap restores them.
	local onField = {}
	local crossings = {}
	at(cast, R - 0.6, function()
		onField = enemiesIn(function(p)
			return (Vector3.new(p.X, 0, p.Z) - Vector3.new(centre.X, 0, centre.Z)).Magnitude < radius
		end)
	end)

	-- The manta (46 across): enters low from the left, swims through the bodies, dives into the glass, surfaces through
	-- the moon's reflection and banks across the moon (identity beat C+1.75..C+2.25), then rises over and dissolves.
	-- Keys: { time after C, side, forward, height, pitch, roll, solid, fade }.
	local KEYS = {
		-- roll < 0 banks the back toward the camera (look(p, right) has its +X toward the camera)
		-- r04: the swim at forward 17-24 (full size) filled the frame near the camera and out-covered the identity beat;
		-- the ghost now swims at half size, 22-28 ahead, and surfaces full size 48 ahead, low enough to read whole
		{ -0.15, -50, 30, 8, 0, 10, 0, 0 },
		{ 0.1, -36, 28, 6, -4, -20, 0, 1 },
		{ 0.55, -8, 22, 5, 0, -25, 0.15, 1 },
		{ 0.95, 16, 28, 6, 5, 25, 0.3, 1 },
		-- r1 (lead return 3b: bigger in the frame): it surfaces 40 ahead (was 48) at half-span 32 (was 23): 64 across,
		-- about half the frame width at the identity beat
		{ 1.2, 10, 30, 1, -40, 10, 0.3, 1 },
		{ 1.33, 2, 32, -16, -10, 0, 0.3, 0 },
		{ 1.45, -12, 34, -2, 40, -40, 0.8, 1 },
		{ 1.75, -7, 36, 4, 10, -35, 1, 1 },
		{ 2.25, 3, 38, 6, 8, -35, 1, 1 },
		{ 3.0, 26, 56, 32, 5, -40, 0.5, 0.35 },
		{ 3.5, 34, 76, 36, 0, -30, 0.3, 0 },
	}
	local function key(t)
		local rel = t - C
		if rel <= KEYS[1][1] then
			return KEYS[1], KEYS[1], 0
		end
		for i = 1, #KEYS - 1 do
			local a, b = KEYS[i], KEYS[i + 1]
			if rel <= b[1] then
				return a, b, smooth((rel - a[1]) / (b[1] - a[1]))
			end
		end
		return KEYS[#KEYS], KEYS[#KEYS], 0
	end
	local function sample(t)
		local a, b, u = key(t)
		local function L(i)
			return a[i] + (b[i] - a[i]) * u
		end
		return world(L(2), L(3), L(4)), L(5), L(6), L(7), L(8)
	end
	-- r05: plain silver vanished against the pale moon; the colossus is a darker steel silver so it crosses the moon
	-- as a silhouette with its moonlit blue outline and lit leading facets
	-- r1 (lead return 3a: a dark steel silhouette read as folded paper): the ghost-silver hero lit: Neon steel-silver back
	-- and leading facets (lit silver, not white), deep cobalt trailing facets, cobalt lobes, a pale belly, and the
	-- glowing pale-blue outline (Highlight) all round; the moon behind is a deeper moonlit blue so the lit body reads
	local manta = newManta(cast, "full", extra, {
		hi = Color3.fromRGB(108, 124, 164), body = Color3.fromRGB(88, 102, 142), trail = Color3.fromRGB(74, 88, 130), lobe = ART.saturated,
	}, {
		belly = not reduced,
		mats = { hi = Enum.Material.Neon, body = Enum.Material.Neon, trail = Enum.Material.Neon, lobe = Enum.Material.Neon },
	})
	if manta then
		manta.outline = ART.lime
		manta.highlight.OutlineTransparency = 0
	end
	local S = 27
	local lastHeading = rgt
	element(cast, function(t)
		if t < C - 0.15 or t > E then
			drawManta(manta, CFrame.identity, 0)
			return t < E
		end
		local p, pitchDeg, rollDeg, solid, fade = sample(t)
		local p2_ = sample(t + 0.05)
		local flatV = Vector3.new(p2_.X - p.X, 0, p2_.Z - p.Z)
		if flatV.Magnitude > 0.05 then
			lastHeading = flatV.Unit
		end
		local frame = look(p, lastHeading) * CFrame.Angles(rad(pitchDeg), 0, 0) * CFrame.Angles(0, 0, rad(rollDeg))
		-- r06: banked keys read as a jagged crystal against the moon. Through the identity beat the manta turns its
		-- whole back to the camera (wing plane across the view ray), nose climbing 40 deg across the moon: the full
		-- manta outline (lobes, swept wings, tail) crossing the moon, wings spread.
		local idw = smooth(lin(t, C + 1.45, C + 1.7)) * (1 - smooth(lin(t, C + 2.3, C + 2.6)))
		if idw > 0 then
			local cam = Workspace.CurrentCamera
			local toCam = (if cam then cam.CFrame.Position - p else -dir * 60)
			-- r08: a 28 deg climb stood the 46 span upright and clipped it; the manta now rises nose-up out of the
			-- moon's reflection, back to the camera, wings spread level across the moon, tail still in the glass
			-- w01-w04 + Edit probe 2: the identity is the manta gliding up and away across the moon, wings spread level
			-- across the view (span 54), its back to the camera, nose climbing 46 deg and crossing a little to the right
			local nose = (UP * 0.72 + dir * 0.6 + rgt * 0.25).Unit
			-- (w02: a wings-vertical pose clipped at the camera top edge, ~19 up at this distance)
			-- (w03: nose-right read as a folded kite)
			local idf = noseFrame(p, nose, toCam.Unit)
			frame = frame:Lerp(idf, idw)
		end
		-- the crossing whitening: a manta passing within 9 studs (flat) of an enemy body marks it one step whiter
		if t < snapAt then
			for _, m in onField do
				local okp, pv = pcall(m.GetPivot, m)
				if okp and m.Parent then
					local d = Vector3.new(pv.Position.X - p.X, 0, pv.Position.Z - p.Z).Magnitude
					local near = d < 9 and math.abs(pv.Position.Y - p.Y) < 12
					local c = crossings[m] or { n = 0, inside = false }
					if near and not c.inside then
						c.n += 1
					end
					c.inside = near
					crossings[m] = c
				end
			end
		end
		drawManta(manta, frame, S * (0.42 + 0.58 * smooth(lin(t, C + 1.3, C + 1.6))), 0.22 * math.sin((t - C) * 3.4), nil, solid, fade)
		return t < E
	end)
	element(cast, function(t)
		local field = smooth(lin(t, R - 0.6, R)) * (1 - smooth(lin(t, snapAt + 0.05, snapAt + 0.12)))
		local flash = spike(t, snapAt, 0.02, 0.35)
		for _, m in onField do
			if m.Parent then
				local c = crossings[m]
				local white = math.min(1, (c and c.n or 0) * 0.45)
				ghostEnemy(cast, m, 0.75 * field, math.max(white * field, flash * (if c and c.n > 0 then 1 else 0.4)))
			end
		end
		return t < E
	end)
	-- Niagara: the wake mist rides the manta through the swim; ripples where it dives and where it surfaces.
	-- w03: wake mist still hanging at the identity beat hid the manta's head: four smaller puffs, the swim only
	for i = 0, (if reduced then 1 else 3) do
		at(cast, C + i * 0.18, function()
			mist(cast, (sample(clockOf(cast))) + UP * 2, 24, nil)
		end)
	end
	at(cast, C + 1.2, function()
		ripple(cast, world(8, 35, 0), 34)
	end)
	at(cast, C + 1.42, function()
		ripple(cast, surf, 46)
		shatter(cast, surf + UP * 4, 40)
		glint(cast, surf + UP * 6, 16)
	end)
	at(cast, R, function()
		mist(cast, socketOf(cast), 14, nil)
		burst(cast, "Energy", "Starburst", { at = socketOf(cast), size = 12, color = { emissive = ART.lime } })
	end)

	-- The snap: the glass breaks into shards that fly outward and up from the far three quarters of the field (none
	-- toward the camera), every touched body shatters, a white glint under the manta.
	local shards = {}
	local rng = rngFor(cast, 41)
	for i = 1, (if reduced then 8 else 24) do
		local part = ownPart(cast, "wedge", if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			if i % 3 == 0 then ART.lime else (if i % 2 == 0 then ART.glass else ART.saturated), extra, "Shard")
		if part then
			local a = rng:NextNumber(-150, 150)
			local d = turnFlat(dir, a)
			table.insert(shards, {
				part = part, start = centre + d * rng:NextNumber(6, radius - 3) + UP * 0.3, d = d,
				v = rng:NextNumber(16, 34), up = rng:NextNumber(10, 22), spin = rng:NextNumber(-8, 8),
				size = Vector3.new(rng:NextNumber(2, 5), 0.3, rng:NextNumber(3, 7)),
			})
		end
	end
	element(cast, function(t)
		local age = t - snapAt
		local fade = 1 - lin(t, snapAt + 0.7, snapAt + 1.3)
		for _, s in shards do
			if age < 0 or fade <= 0 then
				s.part.CFrame = PARK
			else
				local p = s.start + s.d * (s.v * age) + UP * (s.up * age - 22 * age * age)
				s.part.Size = s.size
				s.part.CFrame = CFrame.new(p) * CFrame.Angles(s.spin * age, s.spin * 0.7 * age, s.spin * 0.4 * age)
				s.part.Transparency = 1 - fade
			end
		end
		return t < E
	end)
	at(cast, snapAt, function()
		local n = 0
		for _, m in onField do
			if m.Parent and n < (if reduced then 4 else 10) then
				n += 1
				local p, ext = enemyTop(m)
				shatter(cast, p + UP * (ext.Y * 0.3), 22)
			end
		end
		for j = 1, (if reduced then 1 else 4) do
			local d = turnFlat(dir, -60 + (j - 1) * 40)
			shatter(cast, centre + d * (radius * 0.55) + UP * 3, 60)
		end
		local mp = sample(snapAt)
		glint(cast, mp + UP * 2, 22)
	end)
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
	for _, v in cast.volumes or {} do
		pcall(Flip.VolumeEnd, v) -- r3: the F mist volumes stop emitting with the cast
	end
	cast.volumes = nil
	freeOwn(cast) -- parks the form parts back in the folder first, so destroying a form's Model keeps them
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	restoreEnemies(cast) -- the client-only see-through on touched enemies ends with the cast
	for _, model in cast.models or {} do
		model:Destroy()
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
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S41] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S41] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S41] element: " .. tostring(alive))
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

local MESHES = { "CrescentThin", "CrescentThick", "GlassPane" }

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
	-- body belongs to the universal avatar cast clip: S41 writes no avatar joints; its ghost manta leaves the hand.
	RunService:BindToRenderStep("MoonphaseCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "GhostMist" }, { SPECIES_LIB, "GlassShatter" }, { SPECIES_LIB, "PhaseRipple" }, { SPECIES_LIB, "MoonHalo" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "RubbleSpray" }, { "Impact", "SmokeLinger" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("MoonphaseStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "MoonphaseStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S41 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S41 companion" }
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
