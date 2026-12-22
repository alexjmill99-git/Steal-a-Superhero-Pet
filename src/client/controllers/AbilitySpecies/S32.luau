--!nonstrict
-- S32 Faultline species hero layers (pet ability overhaul, Phase 4 batch 4). Loaded by CastDirector's species loader.
-- Template seam: S13 Haildrum (skinned body-plan rig), plumbing via the S31 batch-4 copy. Decisions:
-- D:\Roblox\SuperheroPets\ability\S32\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S32". The Cast Director draws the shared spectacle stack; this module
-- draws Faultline's own: the scoop fans and the finisher's earth wave, the racing mound and the fault cliff, the dirt
-- geyser, the offset-fault trench and its clamping lips, the crack web, sinkhole and rock-and-crystal plug, the species
-- Niagara layers and the pet performance (re-posed at RenderPriority Character+2, after PetController and BodyPlanPose).
--
-- Hook "Underground": E, F and Q state a caster movement with immunity (server); the client shows the window as a
-- dive (the pet's body sinks under the floor; the avatar, whose body is not ours, stands in a dirt collar) and a mound
-- racing to where it surfaces. Every damaging part lands as it surfaces.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
--
-- Niagara: shared /Game/AbilityLib Impact effects plus five species systems from /Game/AbilityLib/Species/S32
-- (NS_EarthFan, NS_FaultRupture for E, NS_DirtGeyser for F, NS_CrackGlow and NS_PlugBlast for Q), registered by the
-- generated Vfx/S32FaultlineNiagara module as library "Faultline" once baked; until then each species burst falls
-- back to a shared Impact stand-in (logged open, never shipped).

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
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S32FaultlineNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Faultline (S05/S31 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Faultline = Library.Faultline or entries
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

local KIT_ID = "S32"
-- Species art palette (Decisions "Palette"): white-pink core, crystal pink, black-brown loam dark (never near-black),
-- loam brown rock; rockMid/rockLit are the rock's own value steps, pit the sinkhole and trench, accent the Tier 3
-- third hue (lilac crystal hearts).
local ART = {
	core = Color3.fromRGB(255, 236, 246),
	saturated = Color3.fromRGB(255, 84, 178),
	dark = Color3.fromRGB(52, 30, 22),
	complement = Color3.fromRGB(138, 92, 58),
	rockMid = Color3.fromRGB(116, 76, 48),
	rockLit = Color3.fromRGB(176, 128, 88),
	pit = Color3.fromRGB(38, 22, 16),
	accent = Color3.fromRGB(190, 160, 255),
}
local SPECIES_LIB = "Faultline"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0,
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
	-- Batch 4 template defect (L08, 2 Dec): the local player's Reduced Effects setting wins; the Director answered
	-- "Full" at acceptance for a Reduced player, so Reduced casts built Full species geometry.
	if cast.reducedLocked or (localPlayer and localPlayer:GetAttribute("ReducedEffects") == true) then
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
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z) } do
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

-- ── Folder and own parts (rock blocks, seams, furrows, web lines) ─────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("FaultlineFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "FaultlineFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block }

local function ownPart(cast, shape, material, color, extra)
	-- Own parts per cast: Full 90, Reduced 40 (`extra` raises it for a layer with its own budget).
	local cap = (if qualityOf(cast) == "Reduced" then 40 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or Color3.new(1, 1, 1)
	part.Transparency = 0
	part.CFrame = PARK
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		part.CFrame = PARK
		local shape = part:GetAttribute("Shape") or "block"
		partFree[shape] = partFree[shape] or {}
		table.insert(partFree[shape], part)
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- G09 retrofit (10 Dec): the G06/G07 kit stand-in. ownKit returns a stand-in on the cast's own pool id whose
-- handle sits in cast.handles, so the law 11 handle pass and endCast's release cover it; nil if the pool refuses.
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
	elseif name == "RimDisc" or name == "Coin" then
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

local function ownKit(cast, kitName, material, color, thin)
	cast.kitPool = cast.kitPool or (tostring(cast.id) .. "#kit")
	local kp = kitPart({ name = "S32Kit", shape = Enum.PartType.Block, size = Vector3.one, color = color, material = material,
		kit = kitName, thin = thin }, cast.kitPool, nil)
	if kp and kp._h then
		table.insert(cast.handles, kp._h)
	end
	return kp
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
-- Cast performance (FaultlineRig, quadruped_jointed; skinned body-plan seam from S13)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Channels (model space, the mole faces -Z): +X pitch lifts the front of the body; on a hanging limb +X swings the
-- foot forward (-Z). Fore/Paw `out` rolls the limb outward to its own side (left limbs sit at -X). The shovel forepaws
-- lead every cast; the snout (Head) leads every dive. Body may translate (studs at rig scale 1): -Y sinks the mole
-- under the floor (the Underground hook) and the Q ride lifts it onto the plug. Retarget is a map edit (B6, H3):
-- channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 0.6 }, { "FrontLowerL", 0.4 } },
	ForeR = { { "FrontR", 0.6 }, { "FrontLowerR", 0.4 } },
	PawL = { { "FrontPawL", 1 } },
	PawR = { { "FrontPawR", 1 } },
	HindL = { { "HindL", 0.7 }, { "HindLowerL", 0.3 } },
	HindR = { { "HindR", 0.7 }, { "HindLowerR", 0.3 } },
	Tail = { { "TailBase", 1 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", ForeL = "FrontL", ForeR = "FrontR", PawL = "FrontPawL", PawR = "FrontPawR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "FrontL", "FrontR", "FrontPawL", "FrontPawR", "HindL", "HindR", "Tail" }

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
	rig.socket = bones.CastOrigin or bones.FrontPawR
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

local SINK = 6.5 -- studs (rig scale 1) the body drops to go under the floor; the rig is 5.31 tall

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

-- Both forelimbs: swing forward (deg), roll outward to their own side (deg), shovel pitch (deg). `bias` adds to the
-- right limb only (the right shovel carries CastOrigin and leads the single-handed accents).
local function fores(out, swing, outward, paw, bias)
	bias = bias or 0
	out.ForeL = rot(swing, 0, -outward)
	out.ForeR = rot(swing + bias, 0, outward + bias * 0.5)
	out.PawL = rot(paw, 0, 0)
	out.PawR = rot(paw + bias * 0.6, 0, 0)
end

local function hinds(out, swing, outward)
	out.HindL = rot(swing, 0, -outward)
	out.HindR = rot(swing, 0, outward)
end

-- Depth 0..1 under the floor from the cast's dive windows { down0, down1, up0, up1 } (server clock).
local function sinkDepth(cast, t)
	local d = 0
	for _, w in cast.dives or {} do
		d = math.max(d, ramp(t, w[1], w[2]) * (1 - ramp(t, w[3], w[4])))
	end
	return d
end

-- Breast-stroke digging while underground: the shovels sweep out and back at 5 Hz.
local function dig(t)
	return math.sin(t * math.pi * 2 * 5)
end

-- Pet performance: deltas per channel at cast time t.
local function performPet(cast, t)
	local info = cast.info
	local W, R, C = info.windupAt, info.releaseAt, info.contactAt
	local E = info.tailUntil
	local out = {}
	local env = ramp(t, W, W + 0.08) * (1 - ramp(t, E - 0.35, E))
	if env <= 0 then
		return out
	end
	local slot = cast.slot
	local depth = sinkDepth(cast, t)
	local lift = 0
	local bodyPitch, bodyYaw, bodyRoll = 0, 0, 0
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, R + 0.05))
		local heave = ramp(t, R - 0.01, R + 0.07) * (1 - ramp(t, R + 0.2, C + 0.3))
		if beat == 1 then
			-- Low two-handed flick across the front, the right shovel leading.
			fores(out, -24 * load + 46 * heave, 10 * load + 18 * heave, 20 * load - 30 * heave, 10 * heave)
			bodyYaw = 10 * load - 12 * heave
			bodyPitch = -6 * load + 4 * heave
			out.Head = rot(-8 * load + 6 * heave, -10 * heave, 0)
		elseif beat == 2 then
			-- Both shovels heave outward to the two sides (twin plumes).
			fores(out, -14 * load + 22 * heave, -6 * load + 46 * heave, 16 * load - 24 * heave, 0)
			bodyPitch = -4 * load + 8 * heave
			lift = 0.25 * heave
			out.Head = rot(-6 * load + 10 * heave, 0, 0)
		else
			-- The finisher: dig deep, then rear and heave both shovels overhead.
			fores(out, -36 * load + 74 * heave, 8 * load + 16 * heave, 26 * load - 40 * heave, 0)
			bodyPitch = -8 * load + 20 * heave
			lift = -0.2 * load + 0.5 * heave
			out.Head = rot(-10 * load + 16 * heave, 0, 0)
			hinds(out, -10 * heave, 6 * heave)
		end
		out.Tail = rot(10 * heave, 0, 0)
	elseif slot == "E" then
		-- Snout dives, the body noses under and digs down the tunnel; at contact it bursts up out of the fault, shovels
		-- thrown wide, and settles.
		local nose = ramp(t, W, W + 0.18) * (1 - ramp(t, C - 0.06, C + 0.02))
		local surf = ramp(t, C - 0.05, C + 0.1) * (1 - ramp(t, C + 0.5, E - 0.3))
		local d = depth * dig(t)
		bodyPitch = -18 * nose + 22 * surf
		out.Head = rot(-26 * nose + 16 * surf, 0, 0)
		fores(out, 18 * nose + 22 * d * nose - 10 * surf, 14 * nose + 30 * d * nose + 44 * surf, -20 * nose - 26 * surf, 0)
		hinds(out, -12 * nose + 8 * surf, 4 * surf)
		out.Tail = rot(18 * nose - 10 * surf, 0, 0)
		lift = 1.0 * surf * (1 - ramp(t, C + 0.2, C + 0.45))
	elseif slot == "F" then
		-- Dive, run under, pop up riding the geyser head, dive again into the hole, resurface.
		local nose = ramp(t, W, W + 0.15) * (1 - ramp(t, C - 0.05, C))
		local ride = cast.geyserLift and cast.geyserLift(t) or 0
		local pop = ramp(t, C - 0.04, C + 0.08) * (1 - ramp(t, C + 0.42, C + 0.52))
		local renose = ramp(t, C + 0.42, C + 0.52) * (1 - ramp(t, C + 0.8, C + 0.92))
		local surface = ramp(t, C + 0.86, C + 1.0) * (1 - ramp(t, E - 0.25, E))
		local d = depth * dig(t)
		bodyPitch = -20 * math.max(nose, renose) + 18 * pop + 8 * surface
		out.Head = rot(-28 * math.max(nose, renose) + 20 * pop + 10 * surface, 0, 0)
		fores(out, 16 * nose + 20 * d - 24 * pop + 10 * renose, 12 * nose + 26 * d + 52 * pop + 20 * surface, -18 * nose - 30 * pop, 0)
		hinds(out, -14 * pop, 10 * pop)
		out.Tail = rot(16 * nose - 18 * pop, 0, 0)
		lift = ride
	elseif slot == "R" then
		-- Shovels plant wide and drag the two cracks open, the body squats; on the close they clap in together.
		local drag = ramp(t, W, C) * (1 - ramp(t, C + 0.24, C + 0.34))
		local clap = ramp(t, C + 0.24, C + 0.34) * (1 - ramp(t, C + 0.8, E - 0.2))
		fores(out, 10 * drag - 6 * clap, 42 * drag - 28 * clap, -16 * drag + 18 * clap, 0)
		bodyPitch = -6 * drag + 10 * clap
		bodyRoll = 0
		lift = -0.35 * drag + 0.3 * clap
		out.Head = rot(-10 * drag + 14 * clap, 0, 0)
		hinds(out, 6 * drag, 8 * drag)
		out.Tail = rot(-8 * drag + 14 * clap, 0, 0)
	elseif slot == "Q" then
		-- Dive and vanish; under the floor through the web and the sinkhole; ride the plug up out of the hole, rearing
		-- with both shovels raised; come down with it in the tail.
		local nose = ramp(t, W, W + 0.3) * (1 - ramp(t, (cast.plugAt or C + 0.9) - 0.05, (cast.plugAt or C + 0.9)))
		local up = cast.rideK and cast.rideK(t) or 0
		local d = depth * dig(t * 0.8)
		bodyPitch = -22 * nose + 24 * up
		out.Head = rot(-30 * nose + 22 * up, 0, 0)
		fores(out, 18 * nose + 22 * d + 70 * up, 14 * nose + 30 * d + 30 * up, -24 * nose - 20 * up, 0)
		hinds(out, -10 * up, 8 * up)
		out.Tail = rot(16 * nose - 14 * up, 0, 0)
		if up > 0 and cast.rideAt and cast.model then
			-- Translate the body to the plug top (world) in model space, divided by the rig scale (reposeBones
			-- multiplies by it).
			local top = cast.rideAt(t)
			local ok, pivot = pcall(cast.model.GetPivot, cast.model)
			if ok and top then
				local rig = rigFor(cast.model)
				local sc = (rig and rig.scale) or 1
				local off = pivot:VectorToObjectSpace(top - pivot.Position) / sc
				out.Body = CFrame.new(off * up + Vector3.new(0, -SINK * depth, 0)) * rot(bodyPitch, 0, 0)
			end
		end
	end
	if not out.Body then
		out.Body = CFrame.new(0, -SINK * depth + lift, 0) * rot(bodyPitch, bodyYaw, bodyRoll)
	end
	if env < 1 then
		for k, v in out do
			out[k] = CFrame.identity:Lerp(v, env)
		end
	end
	return out
end

local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if (cast.casterKind == "pet" or cast.slot == "Q") and not cast.ended then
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
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- The cast socket: the pet's right shovel (CastOrigin bone on FrontPawR) or the avatar's hand.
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
				return pivot.Position + UP * 2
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
-- Shared earth pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local ROCK = Enum.Material.Slate
local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

-- A floor-lying bar from a to b (floor points): width across, height up, lifted `y` over the floor.
local function bar(part, a, b, width, height, y)
	local d = flat(b - a)
	local len = d.Magnitude
	if len < 1e-3 then
		part.CFrame = PARK
		return
	end
	local mid = (a + b) * 0.5 + UP * (y + height * 0.5)
	part.Size = Vector3.new(width, height, len)
	part.CFrame = CFrame.lookAt(mid, mid + d)
end

-- The dive at a point: a loam splash and a ring of thrown clods (Niagara EarthFan + shared dust), plus a dark dirt
-- collar that stays while the caster is under (the avatar can't be posed, so its feet stand in a dirt mound).
local function diveSplash(cast, p, t0, holdUntil, opts)
	opts = opts or {}
	local pal = cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	at(cast, t0, function()
		speciesBurst(cast, "EarthFan", { at = p, size = opts.size or 22, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
		if not reduced and opts.skid ~= false then
			burst(cast, "Impact", "SkidDust", { at = p, size = 12, color = { emissive = pal.dark, dark = pal.dark } })
		end
	end)
	if opts.collar == false then
		return
	end
	local collar = acquire(cast, "DomeScallop", { material = SMOOTH, color = pal.complement, outline = false, transparency = 0 })
	if not collar then
		return
	end
	element(cast, function(t)
		local up = outBack(lin(t, t0, t0 + 0.2))
		local down = lin(t, holdUntil, holdUntil + 0.25)
		local k = up * (1 - down)
		if k <= 0.01 then
			collar:SetTransparency(1)
		else
			collar:SetSize(Vector3.new(5.5, 2.6, 5.5) * k)
			collar:PivotTo(CFrame.new(p) * CFrame.Angles(0, t * 0.6, 0))
			collar:SetTransparency(0)
		end
		return t < holdUntil + 0.3
	end)
end

-- The Underground mound: a loam hump racing from `from` to `to` over [t0, t1] (eased), a pink glow at its crest, a
-- dark furrow left behind it and dirt kicked off it. `pathOf(u)` may override the straight line (u in 0..1).
local function mound(cast, from, to, t0, t1, opts)
	opts = opts or {}
	local pal = cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local hump = acquire(cast, "DomeScallop", { material = SMOOTH, color = pal.complement, outline = false, transparency = 0 })
	local crest = ownPart(cast, "ball", NEON, pal.saturated)
	local n = if reduced then 4 else (opts.furrow or 8)
	local furrow = {}
	for i = 1, n do
		local f = ownPart(cast, "block", SMOOTH, pal.dark)
		if f then
			table.insert(furrow, f)
		end
	end
	local size = opts.size or 4.4
	local untilAt = opts.untilAt or (t1 + 0.6)
	local function posAt(u)
		local p = from:Lerp(to, u)
		return floorAt(cast, p)
	end
	local nextKick = t0
	element(cast, function(t)
		local u = 1 - (1 - lin(t, t0, t1)) ^ 1.6
		local alive = t >= t0 and t <= t1 + 0.05
		local p = posAt(u)
		if hump then
			if alive then
				local wob = 1 + 0.08 * math.sin(t * 40)
				hump:SetSize(Vector3.new(size, size * 0.42 * wob, size * 1.25))
				hump:PivotTo(CFrame.lookAt(p, p + unitFlat(to - from)))
				hump:SetTransparency(0)
			else
				hump:SetTransparency(1)
			end
		end
		if crest then
			crest.Size = Vector3.one * (size * 0.42)
			crest.CFrame = CFrame.new(p + UP * size * 0.3)
			crest.Transparency = if alive then 0.15 else 1
		end
		-- The furrow: segments appear behind the mound and fade after untilAt.
		local fade = lin(t, untilAt, untilAt + 0.4)
		for i, f in furrow do
			local a0, a1 = (i - 1) / n, i / n
			if t < t0 or u < a0 then
				f.Transparency = 1
			else
				local a = posAt(a0)
				local b = posAt(math.min(a1, u))
				bar(f, a, b, 1.3, 0.35, 0.02)
				f.Transparency = 0.1 + 0.9 * fade
			end
		end
		if alive and t >= nextKick then
			nextKick = t + (opts.kick or (if reduced then 0.2 else 0.1))
			burst(cast, "Impact", "SkidDust", { at = p, size = size * (opts.kickSize or 2.2), direction = unitFlat(to - from), color = { emissive = pal.dark, dark = pal.dark } })
		end
		return t < untilAt + 0.45
	end)
end

-- A pink crystal cluster (SpikeCluster, Neon) rising out of the floor at `base` to `height` tall over [t0, t0 + rise],
-- held to `holdUntil`, then sinking. `tilt` leans it (CFrame rotation). A lilac inner cluster (Tier 3 accent) rides
-- inside the bigger ones.
local function crystal(cast, base, height, t0, rise, holdUntil, tilt, opts)
	opts = opts or {}
	local pal = cast.palette
	local h = acquire(cast, "SpikeCluster", { material = NEON, color = opts.color or pal.saturated, outline = false, transparency = 0 })
	if not h then
		return nil
	end
	local inner = (height >= 8 and qualityOf(cast) ~= "Reduced") and acquire(cast, "SpikeCluster", { material = NEON, color = ART.accent, outline = false, transparency = 0 }) or nil
	local width = opts.width or height * 0.62
	element(cast, function(t)
		if t < t0 then
			h:SetTransparency(1)
			if inner then
				inner:SetTransparency(1)
			end
			return true
		end
		local up = outBack(lin(t, t0, t0 + rise))
		local down = lin(t, holdUntil, holdUntil + 0.35)
		local k = math.max(0.02, up * (1 - down))
		local glint = spike(t, t0 + rise, 0.04, 0.18)
		local cf = CFrame.new(base) * (tilt or CFrame.identity)
		h:SetSize(Vector3.new(0.82439 * width, height * k, 0.61883 * width))
		h:PivotTo(cf)
		h:SetColor((opts.color or pal.saturated):Lerp(pal.core, clamp((opts.hot or 0) + glint * 0.8, 0, 1)))
		h:SetTransparency(if up <= 0.01 or k <= 0.03 then 1 else 0)
		if inner then
			inner:SetSize(Vector3.new(0.82439 * width * 0.5, height * 0.72 * k, 0.61883 * width * 0.5))
			inner:PivotTo(cf * CFrame.Angles(0, 0.9, 0))
			inner:SetTransparency(if k <= 0.03 then 1 else 0)
		end
		return t < holdUntil + 0.4
	end)
	return h
end

-- Clods (studded brick chunks, loam) thrown on arcs from `from` to land at `to`, apex `apex` over the higher end,
-- leaving at `t0` and landing after `flight` s. Pink crystal shards ride with them when `shards` is set.
local function throwClods(cast, list, t0, flight, opts)
	opts = opts or {}
	local pal = cast.palette
	local items = {}
	for i, c in list do
		local isShard = c.shard == true
		local h = if isShard
			then acquire(cast, "Shard", { material = NEON, color = pal.saturated:Lerp(pal.core, opts.shardHeat or 0.45), outline = false, transparency = 0 })
			else acquire(cast, "BrickChunk", { material = SMOOTH, color = if c.dark then ART.rockMid else (if i % 3 == 0 then pal.rockLit else pal.complement), outline = true, outlineColor = pal.dark, transparency = 0 })
		if h then
			table.insert(items, { h = h, c = c, spin = Vector3.new(4 + i % 5, 3 + i % 3, 2 + i % 4) * (if i % 2 == 0 then 1 else -1) })
		end
	end
	element(cast, function(t)
		for _, it in items do
			local c = it.c
			local s = t0 + (c.delay or 0)
			if t < s then
				it.h:SetTransparency(1)
			else
				local fl = c.flight or flight
				local u = clamp((t - s) / fl, 0, 1)
				local p = c.from:Lerp(c.to, u) + UP * (4 * c.apex * u * (1 - u))
				local settle = lin(t, s + fl, s + fl + (opts.settle or 0.3))
				local sz = c.size * (1 - 0.6 * settle)
				local r = it.spin * (t - s) * (1 - settle * 0.5)
				it.h:PivotTo(CFrame.new(p) * CFrame.Angles(r.X, r.Y, r.Z))
				if c.shard then
					it.h:SetSize(Vector3.new(0.13849 * (opts.shardFat or 1), 1, 0.16238 * (opts.shardFat or 1)) * sz)
				else
					it.h:SetSize(Vector3.new(1, 0.62667, 0.65587) * sz)
				end
				it.h:SetTransparency(if settle >= 0.98 then 1 else 0)
			end
		end
		local last = t0 + flight + 0.4
		for _, it in items do
			last = math.max(last, t0 + (it.c.delay or 0) + (it.c.flight or flight) + (opts.settle or 0.3))
		end
		return t < last + 0.05
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- M1 Shovel slap: three two-handed scoops, each throwing earth 10 tall with pink crystals in it.
-- Beat 1 (F-S): a low fan of clods flicked across the front. Beat 2 (MULTI): twin plumes heaved out left and right.
-- Beat 3 finisher (D-S): a standing wave of earth slabs 11 tall heaved up in an arc with a crystal cluster 14 tall
-- bursting out of its crest, then the wave topples forward onto the disc.
M.M1 = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local reduced = qualityOf(cast) == "Reduced"
	local beat = cast.beat or 1
	local dir = unitFlat(fp.direction or (fp.parts and fp.parts[1] and fp.parts[1].direction) or -Vector3.zAxis)
	local side = right(dir)
	local origin = cast.casterFloor
	local src = floorAt(cast, socketOf(cast))
	local rng = rngFor(cast, beat * 17)
	if beat ~= 3 then
		-- Anticipation (Studio phase): both shovels dig in and a scoop of loam lifts off the floor into the paws over the
		-- wind-up; the thrown clods take over at the release.
		local load = {}
		for i = 1, (if reduced then 2 else 4) do
			local a = (i - 0.5) / 4 * math.pi * 2
			local p0 = floorAt(cast, src + (dir * math.cos(a) + side * math.sin(a)) * 1.8)
			table.insert(load, { from = p0 + UP * 0.3, to = src + UP * 1.4, apex = 0.6, size = 1.4, delay = 0, flight = math.max(0.08, R - W) })
		end
		throwClods(cast, load, W, math.max(0.08, R - W), { settle = 0.03 })
	end
	if beat == 1 then
		-- F-S fan (120 deg): clods leave the paws and land across the fan at 35-90% of its radius; apex 10.
		local radius = fp.radius or 20
		local list = {}
		local count = if reduced then 14 else 18
		for i = 1, count do
			local a = math.rad(-55 + 110 * (i - 0.5) / count + rng:NextNumber(-5, 5))
			local d = (dir * math.cos(a) + side * math.sin(a)).Unit
			local land = floorAt(cast, origin + d * radius * rng:NextNumber(0.4, 0.88))
			table.insert(list, { from = src + UP * 0.8 + d * 2.5, to = land + UP * 0.6, apex = rng:NextNumber(7.5, 10), size = rng:NextNumber(3.0, 4.2), dark = i % 4 == 2, delay = rng:NextNumber(0, 0.04), shard = i % 2 == 1, flight = rng:NextNumber(0.28, 0.34) })
		end
		throwClods(cast, list, R, 0.38, { shardHeat = 0.9, shardFat = 2.4 })
		-- Rework 1: a white-hot crystal flash bursts out of the floor inside the fan as the earth leaves the paws.
		for ci, a in { -28, 4, 32 } do
			if not reduced or ci ~= 3 then
				local d = (dir * math.cos(math.rad(a)) + side * math.sin(math.rad(a))).Unit
				local base = floorAt(cast, origin + d * radius * (0.42 + 0.08 * ci))
				crystal(cast, base, 8.5 - 0.5 * ci, R + 0.01 + 0.02 * ci, 0.06, R + 0.4, CFrame.Angles(0, ci, math.rad(a * 0.5)), { hot = 1, width = 8 })
			end
		end
		for i = 1, 5 do
			local a = math.rad(-50 + 100 * (i - 0.5) / 5)
			local d = (dir * math.cos(a) + side * math.sin(a)).Unit
			local furrow = ownPart(cast, "block", SMOOTH, pal.dark)
			if furrow then
				local a0 = floorAt(cast, origin + d * 2.5)
				local a1 = floorAt(cast, origin + d * radius * 0.8)
				element(cast, function(t)
					local grow = smooth(lin(t, R - 0.02, R + 0.08))
					local g = lin(t, k.tailUntil - 0.2, k.tailUntil)
					if grow <= 0.01 then
						furrow.Transparency = 1
					else
						bar(furrow, a0, a0:Lerp(a1, grow), 2.2, 0.14, 0.02)
						furrow.Transparency = 0.05 + 0.95 * g
					end
					return t < k.tailUntil + 0.05
				end)
			end
		end
		at(cast, R, function()
			for _, a in { -30, 0, 30 } do
				local d = (dir * math.cos(math.rad(a)) + side * math.sin(math.rad(a))).Unit
				speciesBurst(cast, "EarthFan", { at = floorAt(cast, origin + d * radius * 0.45), size = 40, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
				if reduced then
					break
				end
			end
		end)
	elseif beat == 2 then
		-- Twin plumes at the two MULTI discs: a fountain of clods up 10 and out, a crystal cluster 5 tall at each foot.
		for pi, part in fp.parts or {} do
			local centre = floorAt(cast, part.origin)
			local out = unitFlat(centre - origin)
			local list = {}
			local count = if reduced then 4 else 8
			for i = 1, count do
				local a = (i - 0.5) / count * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
				local land = floorAt(cast, centre + (out * math.cos(a) + right(out) * math.sin(a)) * rng:NextNumber(4, (part.radius or 13) * 0.8))
				table.insert(list, { from = centre + UP * 0.5, to = land + UP * 0.6, apex = rng:NextNumber(8, 10.5), size = rng:NextNumber(1.4, 2.2), delay = rng:NextNumber(0, 0.05), shard = i % 3 == 0, flight = rng:NextNumber(0.36, 0.44) })
			end
			throwClods(cast, list, C - 0.02, 0.4, { shardHeat = 0.9, shardFat = 1.8 })
			-- Rework 1: the crystal at each plume's foot flashes white-hot (brightest on the plume, not the floor).
			crystal(cast, centre, 5.5, C - 0.02, 0.08, C + 0.32, CFrame.Angles(0, pi * 1.3, math.rad(if pi == 1 then -10 else 10)), { hot = 0.85, width = 4.6 })
			at(cast, C - 0.02, function()
				speciesBurst(cast, "EarthFan", { at = centre, size = 30, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
			end)
		end
	else
		-- Finisher: a standing wave of slabs in an arc across the disc, crest leaning forward, crystal cluster out of the
		-- crest, toppling forward in the tail.
		local centre = floorAt(cast, fp.origin or (origin + dir * 10))
		local arcR = (fp.radius or 16) * 0.6
		local n = if reduced then 7 else 11
		local slabs = {}
		for i = 1, n do
			local a = math.rad(-60 + 120 * (i - 0.5) / n)
			local d = (dir * math.cos(a) + side * math.sin(a)).Unit
			local base = floorAt(cast, centre - dir * arcR * 0.5 + d * arcR)
			-- F4 proof: the slab is the SlabTorn kit mesh (its flat face toward the caster), same size and hinge.
			local slab = acquire(cast, "SlabTorn", { material = SMOOTH, color = if i % 2 == 0 then pal.complement else pal.rockLit, transparency = 1 })
			local seam = ownPart(cast, "block", NEON, pal.saturated)
			if slab then
				table.insert(slabs, { part = slab, seam = seam, base = base, d = d, h = 13 + 2 * math.cos(a * 1.4) + rng:NextNumber(-0.6, 0.6), lag = math.abs(a) * 0.04 })
			end
		end
		local topple = C + 0.18
		element(cast, function(t)
			local fallK = ramp(t, topple, topple + 0.22)
			local gone = lin(t, k.tailUntil - 0.25, k.tailUntil)
			for _, s in slabs do
				local up = outBack(lin(t, R - 0.02 + s.lag, R + 0.1 + s.lag))
				local h = s.h * math.max(0.02, up)
				local lean = math.rad(-14 - 70 * fallK) -- crest leans forward, then the wave falls onto the disc
				local cf = CFrame.lookAt(s.base, s.base + s.d) * CFrame.Angles(lean, 0, 0)
				s.part:SetSize(Vector3.new(6, h, 1.8))
				s.part:PivotTo(cf * CFrame.Angles(0, math.pi, 0))
				s.part:SetTransparency(if up <= 0.01 then 1 else gone)
				if s.seam then
					s.seam.Size = Vector3.new(6.2, 0.7, 1.9)
					s.seam.Color = pal.saturated:Lerp(pal.core, 0.7 - 0.4 * fallK)
					s.seam.CFrame = cf * CFrame.new(0, h + 0.1, 0)
					s.seam.Transparency = if up <= 0.01 then 1 else 0.1 + 0.9 * math.max(gone, fallK * 0.6)
				end
			end
			return t < k.tailUntil + 0.05
		end)
		crystal(cast, centre + dir * 0.5, 15, R + 0.02, 0.1, topple + 0.12, CFrame.Angles(math.rad(-12), 0, 0), { width = 9, hot = 0.4 })
		at(cast, topple + 0.2, function()
			speciesBurst(cast, "EarthFan", { at = centre + dir * 4, size = 34, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
			if not reduced then
				burst(cast, "Impact", "BrickBurst", { at = centre + dir * 6, size = 16, color = { emissive = pal.saturated, dark = pal.complement } })
			end
		end)
		at(cast, R, function()
			speciesBurst(cast, "EarthFan", { at = centre, size = 40, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
		end)
	end
end

-- E Fault shove: the mole dives into its tunnel (untargetable), a mound races the lane over the wind-up and splits the
-- ground behind it; on the first damaging frame the left side of the split rises as a cliff 22 tall, crowned with pink
-- crystals to 27, the right side sags, and the mole bursts up at the cliff's foot.
local E_CLIFF = 22
local E_SPLIT = -4 -- the fault runs 4 studs left of the lane centre; the cliff is the lane's left side beyond it

M.E = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local reduced = qualityOf(cast) == "Reduced"
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = right(dir)
	local length = fp.length or 95
	local half = (fp.width or 26) * 0.5
	local origin = fp.origin or cast.casterFloor
	local mv = k.movement
	local surfaceAt = C
	local start0 = 10 -- the cliff begins 10 studs down the lane (camera-to-caster line stays clear)
	-- Underground window for the pet performance and the avatar's dirt collar.
	cast.dives = { { W, W + 0.28, C - 0.06, C + 0.06 } }
	diveSplash(cast, cast.casterFloor, W + 0.05, C - 0.05)
	local splitA = origin + side * E_SPLIT
	mound(cast, floorAt(cast, splitA + dir * 2), floorAt(cast, splitA + dir * (length - 2)), W + 0.08, C - 0.03, { size = 5, furrow = 10, untilAt = C + 0.1 })
	if type(mv) == "table" and typeof(mv.to) == "Vector3" then
		at(cast, surfaceAt - 0.02, function()
			speciesBurst(cast, "EarthFan", { at = mv.to, size = 26, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
		end)
	end
	-- The fault seam: a white-hot / pink Neon line along the split with a black-brown gap beside it, lit behind the mound.
	local n = if reduced then 6 else 12
	local seams, gaps = {}, {}
	for i = 1, n do
		local s = ownPart(cast, "block", NEON, pal.saturated)
		local g = ownPart(cast, "block", SMOOTH, pal.dark)
		table.insert(seams, s or false)
		table.insert(gaps, g or false)
	end
	-- Cliff segments: rock block, studded top slab (pool), pink veins on the lane-facing face, crystal crown.
	local segs = {}
	local segLen = (length - start0) / n
	for i = 1, n do
		local a = start0 + (i - 1) * segLen
		local midAlong = a + segLen * 0.5
		local outerX = -half
		local innerX = E_SPLIT
		local width = innerX - outerX -- 9
		local centre = floorAt(cast, origin + dir * midAlong + side * ((outerX + innerX) * 0.5))
		-- G09: the cliff block is a SlabTorn turned so its flat face looks into the lane (see the element).
		local block = acquire(cast, "SlabTorn", { material = SMOOTH, color = if i % 2 == 0 then pal.complement else pal.rockMid, transparency = 1 })
		local top = acquire(cast, "BrickStudSlab", { material = SMOOTH, color = pal.rockLit, outline = true, outlineColor = pal.dark, transparency = 0 })
		local vein = (not reduced) and ownKit(cast, "GlassPane", NEON, pal.saturated, "X") or nil
		local strata = (not reduced) and ownKit(cast, "BeamCylinder", SMOOTH, pal.dark) or nil
		local riseAt = C - 0.05 + (i - 1) / n * 0.08 -- near to far inside 0.08 s: the whole lane is up by C + 0.05
		-- Rework 1: the near end steps up (0.55, 0.8, then full) so it reads as broken rock, not one plank end.
		local step = if i == 1 then 0.55 elseif i == 2 then 0.8 else 1
		local seg = { block = block, top = top, vein = vein, strata = strata, centre = centre, width = width, len = segLen + 0.2, riseAt = riseAt, h = (E_CLIFF + (if i % 3 == 0 then 1.5 elseif i % 3 == 1 then -1 else 0)) * step, frac = midAlong / length }
		-- Rock relief: jitter each block off the common plane, boulders jutting from the lane face and the near cap.
		local erng = rngFor(cast, 70 + i)
		seg.yaw = math.rad(erng:NextNumber(-4, 4))
		seg.roll = erng:NextNumber(-2.5, 2.5)
		seg.jx = erng:NextNumber(-0.8, 0.8)
		seg.boulders = {}
		local nb = if reduced then 1 else (if i <= 3 then 4 else 2)
		for b = 1, nb do
			local part = ownKit(cast, "BoulderRound", SMOOTH, if b % 2 == 0 then pal.rockLit else pal.complement)
			if part then
				local onCap = i <= 3 and b >= 3
				table.insert(seg.boulders, {
					part = part,
					size = Vector3.new(erng:NextNumber(2.6, 4.2), erng:NextNumber(2.4, 4.0), erng:NextNumber(2.6, 4.4)),
					x = if onCap then erng:NextNumber(-0.3, 0.3) * width else width * 0.5 + 0.2,
					f = erng:NextNumber(0.2, 0.78),
					z = if onCap then (segLen + 0.2) * 0.5 + 0.2 else erng:NextNumber(-0.35, 0.35) * segLen,
					rot = CFrame.Angles(erng:NextNumber(-0.5, 0.5), erng:NextNumber(-0.6, 0.6), erng:NextNumber(-0.5, 0.5)),
				})
			end
		end
		-- Crystal-pink seams: a zig-zag up the near cap of the first three blocks and a diagonal across the lane face.
		seg.seams = {}
		local zig = if i <= 3 then { { -0.32, 0.05 }, { 0.12, 0.42 }, { -0.12, 0.7 }, { 0.2, 0.96 } } else nil
		if zig then
			for z = 1, (if reduced then 2 else 3) do
				local part = ownKit(cast, "BeamCylinder", NEON, pal.saturated)
				if part then
					table.insert(seg.seams, { part = part, cap = true, p = zig[z], q = zig[z + 1] })
				end
			end
		end
		if not reduced or i % 2 == 0 then
			local part = ownKit(cast, "BeamCylinder", NEON, pal.saturated)
			if part then
				local sgn = if i % 2 == 0 then 1 else -1
				table.insert(seg.seams, { part = part, cap = false, p = { -0.42 * sgn, 0.08 }, q = { 0.42 * sgn, 0.9 } })
			end
		end
		table.insert(segs, seg)
		-- White-hot glints along the split edge (the cliff foot on the lane side), Reduced too.
		for gI = 1, (if reduced then 1 else 2) do
			local along = (gI - 0.5) / (if reduced then 1 else 2) - 0.5
			local gb = floorAt(cast, origin + dir * (midAlong + along * segLen) + side * (innerX + 0.6))
			crystal(cast, gb, 2.4 + 0.6 * ((i + gI) % 2), riseAt + 0.02, 0.05, k.tailUntil - 0.75, CFrame.Angles(0, i + gI, math.rad(-22)), { hot = 0.9, width = 2.2 })
		end
		-- Crystal crown on alternate segments (to ~27), leaning out over the lane.
		if i % 2 == 1 or not reduced then
			local cb = centre + side * (width * 0.3) + UP * seg.h
			crystal(cast, cb, if i % 2 == 1 then 8 else 5.5, riseAt + 0.06, 0.1, k.tailUntil - 0.75, CFrame.Angles(0, i * 0.7, math.rad(-18)), { hot = 0.45 })
		end
	end
	local sinkAt = k.tailUntil - 0.7
	element(cast, function(t)
		local lit = lin(t, W + 0.08, C - 0.03) -- the mound's progress
		local gone = lin(t, k.tailUntil - 0.35, k.tailUntil)
		for i = 1, n do
			local a0 = (i - 1) / n
			local a = floorAt(cast, splitA + dir * (length * a0))
			local b = floorAt(cast, splitA + dir * (length * i / n))
			local on = lit >= a0
			local hot = spike(t, C, 0.03, 0.25)
			local s, g = seams[i], gaps[i]
			if s then
				if on then
					bar(s, a, b, 0.9 + 0.5 * hot, 0.22, 0.03)
					s.Color = pal.saturated:Lerp(pal.core, clamp(hot + (if lit < a0 + 1 / n then 0.6 else 0) + (if t >= C then 0.55 else 0), 0, 1))
					s.Transparency = 0.05 + 0.95 * gone
				else
					s.Transparency = 1
				end
			end
			if g then
				if on then
					bar(g, a + side * 1.3, b + side * 1.3, 2.4, 0.12, 0.01)
					g.Transparency = 0.05 + 0.95 * gone
				else
					g.Transparency = 1
				end
			end
		end
		local sink = ramp(t, sinkAt, k.tailUntil - 0.05)
		for _, seg in segs do
			local up = outBack(lin(t, seg.riseAt, seg.riseAt + 0.12)) * (1 - sink)
			local h = seg.h * math.max(0.02, up)
			local visible = t >= seg.riseAt and up > 0.01
			local cf = CFrame.lookAt(seg.centre, seg.centre + dir) * CFrame.Angles(0, seg.yaw, math.rad(6 + seg.roll)) * CFrame.new(seg.jx, 0, 0) -- leans out, away from the lane (face tilts up to the camera); jittered per block (rework 1)
			if seg.block then
				-- SlabTorn (F4 proof rule): flat face to the lane (+X), torn sides overlapping the next block along the
				-- lane (x1.15), notched crest averaging the old top (x1.06), rock back filling the old depth (x1.2, added
				-- outward so the lane face, its vein and strata stay where they were).
				if visible then
					seg.block:SetSize(Vector3.new(seg.len * 1.15, h * 1.06, seg.width * 1.2))
					seg.block:PivotTo(cf * CFrame.new(-seg.width * 0.1, -0.3, 0) * CFrame.Angles(0, -math.pi / 2, 0))
					seg.block:SetTransparency(0)
				else
					seg.block:SetTransparency(1)
				end
			end
			if seg.top then
				if visible then
					seg.top:SetSize(Vector3.new(seg.width * 0.8, 0.6, seg.len * 0.7))
					seg.top:PivotTo(cf * CFrame.new(0, h - 0.2, 0))
					seg.top:SetTransparency(0)
				else
					seg.top:SetTransparency(1)
				end
			end
			if seg.vein then
				-- A glowing vein up the lane-facing face (the fault's pink heat), brightest at the first damaging frame.
				seg.vein.Size = Vector3.new(0.3, h * 0.85, 1.6)
				seg.vein.CFrame = cf * CFrame.new(seg.width * 0.5 + 0.05, h * 0.42, seg.len * 0.18)
				seg.vein.Color = pal.saturated:Lerp(pal.core, clamp(0.4 + 0.6 * spike(t, seg.riseAt + 0.1, 0.05, 0.3), 0, 1))
				seg.vein.Transparency = if visible then 0.05 else 1
			end
			if seg.strata then
				seg.strata.Size = Vector3.new(0.25, 1.1, seg.len * 0.7)
				seg.strata.CFrame = cf * CFrame.new(seg.width * 0.5 + 0.04, h * 0.62, 0)
				seg.strata.Transparency = if visible then 0.1 else 1
			end
			local kH = h / math.max(1, seg.h)
			for _, b in seg.boulders do
				if visible then
					b.part.Size = b.size * math.max(0.1, kH)
					b.part.CFrame = cf * CFrame.new(b.x, h * b.f, b.z) * b.rot
					b.part.Transparency = 0
				else
					b.part.Transparency = 1
				end
			end
			local heat = clamp(0.3 + 0.7 * spike(t, seg.riseAt + 0.08, 0.04, 0.3), 0, 1)
			for _, sm in seg.seams do
				if visible then
					local w, hh = seg.width, h
					local px, py, qx, qy
					if sm.cap then
						px, py, qx, qy = sm.p[1] * w, sm.p[2] * hh, sm.q[1] * w, sm.q[2] * hh
						local dx, dy = qx - px, qy - py
						local L = math.sqrt(dx * dx + dy * dy)
						sm.part.Size = Vector3.new(0.6, L + 0.4, 0.3)
						sm.part.CFrame = cf * CFrame.new((px + qx) * 0.5, (py + qy) * 0.5, seg.len * 0.5 + 0.06) * CFrame.Angles(0, 0, math.atan2(-dx, dy))
					else
						local pz, qz = sm.p[1] * seg.len, sm.q[1] * seg.len
						py, qy = sm.p[2] * hh, sm.q[2] * hh
						local dz, dy = qz - pz, qy - py
						local L = math.sqrt(dz * dz + dy * dy)
						sm.part.Size = Vector3.new(0.3, L, 0.6)
						sm.part.CFrame = cf * CFrame.new(w * 0.5 + 0.07, (py + qy) * 0.5, (pz + qz) * 0.5) * CFrame.Angles(math.atan2(dz, dy), 0, 0)
					end
					sm.part.Color = pal.saturated:Lerp(pal.core, heat)
					sm.part.Transparency = 0.02
				else
					sm.part.Transparency = 1
				end
			end
		end
		return t < k.tailUntil + 0.05
	end)
	-- Niagara: the rupture curtain along the fault (source: the seam; path: dust boiling up the face; contact/decay: rubble
	-- off the rising cliff), the shared debris on the low side.
	at(cast, C - 0.03, function()
		local pts = if reduced then 2 else 4
		for i = 1, pts do
			local frac = (i - 0.5) / pts
			local p = floorAt(cast, splitA + dir * (start0 + (length - start0) * frac))
			speciesBurst(cast, "FaultRupture", { at = p, size = 52, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "FissureLine" })
		end
		if not reduced then
			burst(cast, "Impact", "BrickBurst", { at = floorAt(cast, origin + dir * length * 0.35 + side * 4), size = 18, color = { emissive = pal.saturated, dark = pal.complement } })
		end
	end)
	at(cast, sinkAt, function()
		burst(cast, "Impact", "SmokeLinger", { at = floorAt(cast, splitA + dir * length * 0.4 - side * 4), size = 30, color = { emissive = pal.dark, dark = pal.complement } })
	end)
end

-- F Blind tunnel: dive (untargetable), the mound runs under the pack, pop up under them on a geyser of dirt 18 tall,
-- dive again into the hole, resurface 0.6 s later.
local F_GEYSER = 13 -- rework 1: 18 -> 13 so the white-hot crown sits inside the follow camera's frame

M.F = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local reduced = qualityOf(cast) == "Reduced"
	local mv = k.movement
	local from = (type(mv) == "table" and typeof(mv.from) == "Vector3") and mv.from or cast.casterFloor
	local to = (type(mv) == "table" and typeof(mv.to) == "Vector3") and mv.to or (fp.origin or cast.casterFloor)
	local jumpAt = (type(mv) == "table" and type(mv.finish) == "number") and mv.finish or R
	local hole = floorAt(cast, fp.origin or to)
	cast.dives = { { W, W + 0.22, C - 0.05, C + 0.02 }, { C + 0.42, C + 0.52, C + 0.8, C + 0.92 } }
	-- Rework 1: no dirt collar and a small splash at the start (it sat in front of the camera); a smaller mound.
	diveSplash(cast, floorAt(cast, from), W + 0.03, jumpAt, { collar = false, skid = false, size = 14 })
	mound(cast, floorAt(cast, from), hole, W + 0.08, jumpAt, { size = 3.0, furrow = 4, untilAt = C + 0.5, kick = 0.22, kickSize = 1.6 })
	-- The geyser: a dirt jet (PillarColumn, loam, spinning: the twisted body reads as rising) with a hot pink core jet
	-- inside, clods and shards thrown up and out, then collapsing back into the hole.
	local jet = acquire(cast, "PillarColumn", { material = SMOOTH, color = pal.rockMid, outline = true, outlineColor = pal.dark, transparency = 0 })
	local core = acquire(cast, "PillarColumn", { material = NEON, color = pal.saturated, outline = false, transparency = 0.1 })
	local holeDisc = ownPart(cast, "disc", SMOOTH, pal.dark)
	-- Rework 1: the white-hot crown on the jet head carries the brightest pixels.
	local crown = acquire(cast, "SpikeCluster", { material = NEON, color = pal.core, outline = false, transparency = 0 })
	local function jetHeight(t)
		local up = outBack(lin(t, C - 0.04, C + 0.1))
		local collapse = ramp(t, C + 0.42, C + 0.62)
		return F_GEYSER * up * (1 - collapse)
	end
	cast.geyserLift = function(t)
		-- The mole rides the jet head up to 8 and drops back with the collapse.
		local h = jetHeight(t)
		return math.min(7, h * 0.5)
	end
	element(cast, function(t)
		local h = jetHeight(t)
		local gone = lin(t, C + 0.85, k.tailUntil)
		if jet then
			if h > 0.2 then
				jet:SetSize(Vector3.new(0.48226 * 5.5, h, 0.48226 * 5.5))
				jet:PivotTo(CFrame.new(hole) * CFrame.Angles(0, t * 7, 0))
				jet:SetTransparency(0)
			else
				jet:SetTransparency(1)
			end
		end
		if core then
			if h > 0.2 then
				core:SetSize(Vector3.new(0.48226 * 2.4, h * 1.04, 0.48226 * 2.4))
				core:PivotTo(CFrame.new(hole) * CFrame.Angles(0, -t * 9, 0))
				core:SetColor(pal.saturated:Lerp(pal.core, 0.25))
				core:SetTransparency(0.1)
			else
				core:SetTransparency(1)
			end
		end
		if crown then
			if h > 1 then
				local s = 7.5 + 2 * spike(t, C + 0.04, 0.04, 0.3)
				crown:SetSize(Vector3.new(0.82439 * s, s * 1.2, 0.61883 * s))
				crown:PivotTo(CFrame.new(hole + UP * (h - 0.6)) * CFrame.Angles(0, t * 5, 0))
				crown:SetTransparency(0)
			else
				crown:SetTransparency(1)
			end
		end
		if holeDisc then
			local open = ramp(t, C - 0.06, C) * (1 - ramp(t, C + 0.9, k.tailUntil))
			holeDisc.Size = Vector3.new(0.12, 6 * open + 0.01, 6 * open + 0.01)
			holeDisc.CFrame = CFrame.new(hole + UP * 0.04) * CFrame.Angles(0, 0, math.rad(90))
			holeDisc.Transparency = if open <= 0.02 then 1 else 0.05 + 0.9 * gone
		end
		return t < k.tailUntil + 0.05
	end)
	local rng = rngFor(cast, 5)
	local list = {}
	for i = 1, (if reduced then 4 else 7) do
		local a = rng:NextNumber(0, math.pi * 2)
		local land = floorAt(cast, hole + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(4, 10))
		table.insert(list, { from = hole + UP * 1, to = land + UP * 0.6, apex = rng:NextNumber(13, 19), size = rng:NextNumber(1.3, 2.2), delay = rng:NextNumber(0, 0.08), shard = i % 2 == 0, flight = rng:NextNumber(0.6, 0.8) })
	end
	throwClods(cast, list, C - 0.02, 0.7, { shardHeat = 0.9, shardFat = 1.8 })
	at(cast, C - 0.03, function()
		speciesBurst(cast, "DirtGeyser", { at = hole, size = 34, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "DustColumn" })
		if not reduced then
			burst(cast, "Impact", "ShockRingGround", { at = hole + UP * 0.2, size = 12, color = { emissive = pal.complement, dark = pal.dark } })
		end
	end)
	at(cast, C + 0.44, function()
		speciesBurst(cast, "EarthFan", { at = hole, size = 18, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
	end)
	at(cast, C + 0.86, function()
		speciesBurst(cast, "EarthFan", { at = hole, size = 18, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
	end)
end

-- R Offset fault: two parallel cracks race down the lane in the wind-up; the strip between them drops into a black-brown
-- trench (first hit); both sides rise as rock lips 16 tall and clamp shut over it from the far end to the near end,
-- pink crystals squeezing up out of the seam to ~20 (second hit, Stun).
local R_LIP = 16
local R_HALF = 6 -- the strip is 12 wide; the lips hinge on the two cracks

M.R = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local reduced = qualityOf(cast) == "Reduced"
	local p1 = (fp.parts and fp.parts[1]) or fp
	local dir = unitFlat(p1.direction or fp.direction or -Vector3.zAxis)
	local side = right(dir)
	local length = p1.length or 70
	local origin = p1.origin or cast.casterFloor
	local closeAt = C + 0.32
	for _, info in cast.parts or {} do
		if (info.index or 0) == 2 and type(info.at) == "number" then
			closeAt = info.at
		end
	end
	local start0 = 6
	-- Cracks: per side, n segments lit near -> far over the wind-up with a white-hot running tip.
	local n = if reduced then 4 else 8
	local cracks = {}
	for _, s in { -1, 1 } do
		for i = 1, n do
			local glow = ownPart(cast, "block", NEON, pal.saturated)
			local lip = ownPart(cast, "block", SMOOTH, pal.dark)
			table.insert(cracks, { s = s, i = i, glow = glow, lip = lip })
		end
	end
	local trench = ownPart(cast, "block", SMOOTH, pal.pit)
	-- Lips: m segments per side; each rises on its crack and leans in to meet its partner over the centre line.
	local m = if reduced then 4 else 7
	local lips = {}
	local segLen = (length - start0) / m
	for i = 1, m do
		local along = start0 + (i - 0.5) * segLen
		local frac = (i - 0.5) / m
		local zipAt = C + 0.06 + (1 - frac) * (closeAt - C - 0.1) -- far closes first, nearest on closeAt - 0.04
		for _, s in { -1, 1 } do
			local hinge = floorAt(cast, origin + dir * along + side * (R_HALF * s))
			local rock = acquire(cast, "SlabTorn", { material = SMOOTH, color = if (i + (s > 0 and 1 or 0)) % 2 == 0 then pal.complement else pal.rockMid, transparency = 1 })
			local edge = ownPart(cast, "block", NEON, pal.saturated)
			local band = ownPart(cast, "block", NEON, pal.saturated)
			table.insert(lips, { s = s, hinge = hinge, rock = rock, edge = edge, band = band, zipAt = zipAt, len = segLen + 0.15, lipH = R_LIP * (0.95 + 0.75 * frac) })
		end
		-- Crystals squeezed out of the closed seam.
		if i % 2 == 1 or not reduced then
			local top = floorAt(cast, origin + dir * along) + UP * (R_LIP * (0.95 + 0.75 * frac) * 0.92)
			crystal(cast, top, if i % 2 == 1 then 5 else 3.5, zipAt + 0.02, 0.08, k.tailUntil - 0.45, CFrame.Angles(0, i, math.rad((i % 2 == 0) and 14 or -14)))
		end
	end
	element(cast, function(t)
		local run = lin(t, W + 0.05, C - 0.02)
		local gone = lin(t, k.tailUntil - 0.3, k.tailUntil)
		for _, c in cracks do
			local a0 = (c.i - 1) / n
			local a1 = c.i / n
			local on = run >= a0
			local a = floorAt(cast, origin + dir * (start0 + (length - start0) * a0) + side * (R_HALF * c.s))
			local b = floorAt(cast, origin + dir * (start0 + (length - start0) * math.min(a1, math.max(a0, run))) + side * (R_HALF * c.s))
			if c.glow then
				if on then
					bar(c.glow, a, b, 1.0, 0.2, 0.03)
					local tip = if run < a1 then 1 else 0
					c.glow.Color = pal.saturated:Lerp(pal.core, clamp(tip * 0.8 + 0.25 + 0.4 * ramp(t, C - 0.03, C) * (1 - ramp(t, closeAt, closeAt + 0.2)) + spike(t, C, 0.03, 0.2), 0, 1))
					c.glow.Transparency = 0.05 + 0.95 * gone
				else
					c.glow.Transparency = 1
				end
			end
			if c.lip then
				if on then
					bar(c.lip, a - side * (0.9 * c.s), b - side * (0.9 * c.s), 1.6, 0.14, 0.01)
					c.lip.Transparency = 0.05 + 0.95 * gone
				else
					c.lip.Transparency = 1
				end
			end
		end
		if trench then
			-- The dropped strip: the floor between the cracks turns into a black-brown pit at the first damaging frame.
			local drop = ramp(t, C - 0.03, C + 0.05)
			if drop > 0.01 then
				local a = floorAt(cast, origin + dir * start0)
				local b = floorAt(cast, origin + dir * length)
				bar(trench, a, b, (R_HALF * 2 - 0.8) * drop, 0.1, 0.02)
				trench.Transparency = 0.02 + 0.98 * gone
			else
				trench.Transparency = 1
			end
		end
		local sink = ramp(t, k.tailUntil - 0.55, k.tailUntil - 0.1)
		for _, l in lips do
			local rise = outBack(lin(t, C, C + 0.1)) -- every lip stands up at the drop
			local clampK = ramp(t, l.zipAt - 0.08, l.zipAt) -- then leans in to meet its partner
			local h = l.lipH * math.max(0.02, rise) * (1 - sink)
			local lean = math.rad(8 + 14 * clampK) -- 22 deg at the close: tops meet over the centre line
			local visible = t >= C and rise > 0.01 and h > 0.3
			local cf = CFrame.lookAt(l.hinge, l.hinge + dir) * CFrame.Angles(0, 0, lean * l.s)
			if l.rock then
				-- SlabTorn turned a quarter so its width runs along the lane and its face looks into the trench. Its torn
				-- sides overlap the next segment (x1.15), its notched crest averages the old block's top (x1.06) and its
				-- tapering rock back fills the old block's depth (x1.2, added outward: the inner face stays on the hinge
				-- so the glowing band on it stays clear).
				l.rock:SetSize(Vector3.new(l.len * 1.15, h * 1.06, 4.6 * 1.2))
				l.rock:PivotTo(cf * CFrame.new(2.3 * 1.2 * l.s, -0.2, 0) * CFrame.Angles(0, math.pi / 2 * l.s, 0))
				l.rock:SetTransparency(if visible then 0 else 1)
			end
			if l.band then
				l.band.Size = Vector3.new(0.3, h * 0.22, l.len * 0.9)
				l.band.CFrame = cf * CFrame.new(2.3 * l.s - 2.32 * l.s, h * 0.72, 0)
				l.band.Color = pal.saturated:Lerp(pal.core, clamp(0.55 + 0.45 * spike(t, l.zipAt, 0.04, 0.25), 0, 1))
				l.band.Transparency = if visible then 0.05 else 1
			end
			if l.edge then
				l.edge.Size = Vector3.new(2.2, 1.2, l.len)
				l.edge.CFrame = cf * CFrame.new(-0.35 * l.s, h, 0)
				l.edge.Color = pal.saturated:Lerp(pal.core, clamp(0.6 + 0.4 * spike(t, l.zipAt, 0.04, 0.25) + 0.4 * spike(t, C, 0.03, 0.2), 0, 1))
				l.edge.Transparency = if visible then 0.05 else 1
			end
		end
		return t < k.tailUntil + 0.05
	end)
	-- Niagara: crack glow running with the cracks (source), dust out of the trench (path), seam spray on the clamp (contact).
	at(cast, W + 0.1, function()
		for _, s in { -1, 1 } do
			for i = 1, (if reduced then 1 else 3) do
				local p = floorAt(cast, origin + dir * (start0 + (length - start0) * (i - 0.5) / 3) + side * (R_HALF * s))
				speciesBurst(cast, "CrackGlow", { at = p, size = 22, loopFor = (closeAt - W) + 0.2, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "FissureLine" })
			end
		end
	end)
	at(cast, C, function()
		speciesBurst(cast, "EarthFan", { at = floorAt(cast, origin + dir * (length * 0.3)), size = 30, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
	end)
	at(cast, closeAt - 0.03, function()
		for i = 1, (if reduced then 1 else 3) do
			local p = floorAt(cast, origin + dir * (start0 + (length - start0) * (i - 0.5) / 3))
			speciesBurst(cast, "FaultRupture", { at = p, size = 40, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "FissureLine" })
		end
	end)
end

-- Q Epicenter: it dives and is gone; a spider web of glowing pink cracks spreads slowly across the whole field from the
-- epicenter with a rising rumble (CrackGlow along the spokes, brighter as it grows); the centre drops into a sinkhole
-- 30 across (black-brown pit, broken rim) and enemies slide in (Pull); then a plug of studded rock and pink crystal
-- 50 tall blasts up out of the hole with the mole riding it, crystal geysers popping along the web (Launch).
local Q_PLUG = 50
local Q_PLUG_W = 27 -- Studio phase: 14 -> 27 (fills the r15 hole) so the plug, not the sinkhole, is the held peak
local Q_SINK_R = 15
local Q_WEB_R = 40

M.Q = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local reduced = qualityOf(cast) == "Reduced"
	local p1 = (fp.parts and fp.parts[1]) or fp
	local epi = floorAt(cast, p1.origin or cast.casterFloor)
	local dir = unitFlat(p1.direction or fp.direction or -Vector3.zAxis)
	local side = right(dir)
	local webR = p1.radius or Q_WEB_R
	local plugAt = C + 0.32
	for _, info in cast.parts or {} do
		if (info.index or 0) == 2 and type(info.at) == "number" then
			plugAt = info.at
		end
	end
	cast.plugAt = plugAt
	local mv = k.movement
	local from = (type(mv) == "table" and typeof(mv.from) == "Vector3") and mv.from or cast.casterFloor
	local to = (type(mv) == "table" and typeof(mv.to) == "Vector3") and mv.to or cast.casterFloor
	-- Underground from the dive to the plug (the pet is lifted by the ride from then on).
	cast.dives = { { W, W + 0.35, plugAt - 0.02, plugAt } }
	diveSplash(cast, floorAt(cast, from), W + 0.05, plugAt)
	mound(cast, floorAt(cast, from), floorAt(cast, to), W + 0.1, W + 1.2, { size = 5, furrow = 6, untilAt = C + 0.5 })
	local webStart, webFull = W + 0.25, C - 0.02 -- the web reaches the D-XL edge on the first damaging frame
	-- The web: radial spokes (dark lip + glowing line, two kinked segments each) and concentric ring chords.
	local spokesN = if reduced then 6 else 8
	local ringsN = if reduced then 2 else 3
	local rng = rngFor(cast, 41)
	local spokes = {}
	for i = 1, spokesN do
		local a = (i - 1) / spokesN * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local d = (dir * math.cos(a) + side * math.sin(a)).Unit
		local kink = (dir * math.cos(a + rng:NextNumber(-0.25, 0.25)) + side * math.sin(a + rng:NextNumber(-0.25, 0.25))).Unit
		local mid = epi + d * (webR * 0.5)
		local tip = mid + kink * (webR * 0.5)
		table.insert(spokes, {
			a = a,
			pts = { epi, mid, tip },
			glow = { ownPart(cast, "block", NEON, pal.saturated) or false, ownPart(cast, "block", NEON, pal.saturated) or false },
			core = { ownPart(cast, "block", NEON, pal.core) or false, ownPart(cast, "block", NEON, pal.core) or false },
			lip = { (not reduced) and ownPart(cast, "block", SMOOTH, pal.dark) or false, ownPart(cast, "block", SMOOTH, pal.dark) or false },
		})
	end
	local rings = {}
	for r = 1, ringsN do
		local rr = webR * (r / (ringsN + 1) + 0.12)
		for i = 1, spokesN do
			local a0 = spokes[i].a
			local a1 = spokes[i % spokesN + 1].a + (if i == spokesN then math.pi * 2 else 0)
			local pa = epi + (dir * math.cos(a0) + side * math.sin(a0)) * rr
			local pb = epi + (dir * math.cos(a1) + side * math.sin(a1)) * rr
			local sag = epi + ((pa + pb) * 0.5 - epi) * 0.9 -- web chords sag toward the centre
			table.insert(rings, { r = rr, a = pa, m = sag, b = pb, part = ownPart(cast, "block", NEON, pal.saturated) or false })
		end
	end
	-- Organic branching under the geometric web: CrackPlane meshes laid flat around the epicenter.
	local planes = {}
	-- Kept to 4 (2 Reduced) so the branching reads as cracks, never as a pink floor disc.
	for i = 1, (if reduced then 2 else 4) do
		local h = acquire(cast, "CrackPlane", { material = NEON, color = pal.saturated, outline = true, outlineColor = pal.dark, transparency = 0.3 })
		if h then
			table.insert(planes, { h = h, yaw = (i - 1) / 4 * math.pi * 2 + 0.4 })
		end
	end
	local function webRadius(t)
		-- Rework 1: drawn in toward the hole after the first damaging frame (the Pull: the field slides into the
		-- sinkhole), blasting back out to the full field with the plug.
		local pull = ramp(t, C + 0.08, C + 0.3) * (1 - ramp(t, plugAt - 0.02, plugAt + 0.1))
		return webR * smooth(lin(t, webStart, webFull)) ^ 0.85 * (1 - 0.55 * pull)
	end
	local gone = function(t)
		return lin(t, k.tailUntil - 0.6, k.tailUntil)
	end
	element(cast, function(t)
		local rad_ = webRadius(t)
		local g = gone(t)
		local grow = lin(t, webStart, webFull)
		local pulse = 0.5 + 0.5 * math.sin(t * (8 + 10 * grow))
		-- brightening rumble over the wind-up; white-hot on the drop and again from the plug blast through its hold
		local hot = spike(t, C, 0.05, 0.3) + spike(t, plugAt, 0.04, 0.35) + 0.35 * ramp(t, plugAt, plugAt + 0.1) * (1 - ramp(t, k.tailUntil - 0.9, k.tailUntil - 0.5))
		local drain = ramp(t, C + 0.08, C + 0.25) * (1 - ramp(t, plugAt - 0.02, plugAt + 0.05))
		for _, sp in spokes do
			for j = 1, 2 do
				local a, b = floorAt(cast, sp.pts[j]), floorAt(cast, sp.pts[j + 1])
				local r0 = (sp.pts[j] - epi).Magnitude
				local r1 = (sp.pts[j + 1] - epi).Magnitude
				local reach = clamp((rad_ - r0) / math.max(0.1, r1 - r0), 0, 1)
				local glow, lip, core = sp.glow[j], sp.lip[j], sp.core[j]
				if reach <= 0.01 then
					if glow then
						glow.Transparency = 1
					end
					if core then
						core.Transparency = 1
					end
					if lip then
						lip.Transparency = 1
					end
				else
					local bEnd = a:Lerp(b, reach)
					if lip then
						bar(lip, a, bEnd, 2.2, 0.12, 0.01)
						lip.Transparency = 0.05 + 0.95 * g
					end
					if glow then
						bar(glow, a, bEnd, 1.0 + 0.5 * hot, 0.2, 0.04)
						glow.Color = pal.saturated:Lerp(pal.core, clamp(0.08 + 0.2 * grow * pulse + 0.25 * hot, 0, 1))
						glow.Transparency = 0.02 + 0.98 * g
					end
					if core then
						-- white-hot core line; it dims while the hole drains the field and flares with the plug
						bar(core, a, bEnd, 0.32 + 0.2 * hot, 0.22, 0.07)
						local dim = clamp(0.05 + 0.6 * drain + (1 - grow) * 0.4, 0, 1)
						core.Transparency = dim + (1 - dim) * g
					end
				end
			end
		end
		for _, rg in rings do
			if rg.part then
				if rad_ < rg.r then
					rg.part.Transparency = 1
				else
					-- a two-leg chord drawn as one bar through the sag point (cheap): a -> m -> b approximated by a -> b
					-- lowered toward the centre.
					local a, b = floorAt(cast, rg.a:Lerp(rg.m, 0.5)), floorAt(cast, rg.b:Lerp(rg.m, 0.5))
					bar(rg.part, a, b, 0.75, 0.16, 0.04)
					rg.part.Color = pal.saturated:Lerp(pal.core, clamp(0.15 * pulse + 0.5 * hot, 0, 1))
					rg.part.Transparency = 0.05 + 0.95 * g
				end
			end
		end
		for _, pl in planes do
			local s = math.max(0.5, rad_ * 0.6)
			-- CrackPlane: the web in XY facing -Z; laid flat (rotate -90 about X), spun about the epicenter.
			pl.h:SetSize(Vector3.new(s, s * 0.96902, 0.3))
			pl.h:PivotTo(CFrame.new(epi + UP * 0.06) * CFrame.Angles(0, pl.yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0))
			pl.h:SetTransparency(if rad_ < 0.6 then 1 else 0.3 + 0.35 * ramp(t, cast.plugAt, cast.plugAt + 0.3) + 0.7 * g)
		end
		return t < k.tailUntil + 0.05
	end)
	-- The rumble: CrackGlow along the spokes, replayed brighter as the web grows (source + path).
	for wave = 1, 3 do
		local tw = webStart + (wave - 1) * (webFull - webStart) / 3
		at(cast, tw, function()
			local count = if reduced then 2 else 3
			for i = 1, count do
				local sp = spokes[((i - 1) * 2 + wave) % #spokes + 1]
				local p = floorAt(cast, epi + (sp.pts[2] - epi).Unit * (webR * wave / 3 * 0.8))
				-- the rumble belongs to the wind-up: it stops at the collapse (Studio phase; it was crowding the sinkhole frames)
				speciesBurst(cast, "CrackGlow", { at = p, size = 20, loopFor = (C + 0.05 - tw), brightness = 1.0 + 0.5 * wave, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "FissureLine" })
			end
		end)
	end
	-- Phase one: the sinkhole (r15). A black-brown pit opens, a broken rim (CraterRim, loam) tilts in, a pink glow edge.
	local pit = ownPart(cast, "disc", SMOOTH, pal.pit)
	local rim = acquire(cast, "CraterRim", { material = SMOOTH, color = pal.complement, outline = true, outlineColor = pal.dark, transparency = 0 })
	local rimGlow = {}
	for i = 1, (if reduced then 6 else 10) do
		local g = ownPart(cast, "block", NEON, pal.saturated)
		if g then
			table.insert(rimGlow, { part = g, a = (i - 1) / (if reduced then 6 else 10) * math.pi * 2 })
		end
	end
	element(cast, function(t)
		local open = outBack(lin(t, C - 0.04, C + 0.2))
		local close = ramp(t, k.tailUntil - 0.7, k.tailUntil - 0.1)
		local r = Q_SINK_R * open * (1 - close)
		local g = gone(t)
		if pit then
			if r > 0.2 then
				pit.Size = Vector3.new(0.14, r * 2, r * 2)
				pit.CFrame = CFrame.new(epi + UP * 0.07) * CFrame.Angles(0, 0, math.rad(90))
				pit.Transparency = 0
			else
				pit.Transparency = 1
			end
		end
		if rim then
			if r > 0.2 then
				rim:SetSize(Vector3.new(r * 2.25, r * 0.16, r * 2.25 * 0.96825))
				rim:PivotTo(CFrame.new(epi) * CFrame.Angles(0, t * 0.15, 0))
				rim:SetTransparency(0)
			else
				rim:SetTransparency(1)
			end
		end
		local hot = spike(t, C, 0.04, 0.3) + 0.6 * spike(t, plugAt, 0.04, 0.4)
		for _, rgl in rimGlow do
			if r > 0.5 then
				local p = epi + (dir * math.cos(rgl.a) + side * math.sin(rgl.a)) * (r * 0.97)
				local tangent = (side * math.cos(rgl.a) - dir * math.sin(rgl.a))
				local len = 2 * math.pi * r / #rimGlow * 0.8
				rgl.part.Size = Vector3.new(1.1, 0.4, len)
				rgl.part.CFrame = CFrame.lookAt(p + UP * 0.12, p + UP * 0.12 + tangent)
				rgl.part.Color = pal.saturated:Lerp(pal.core, clamp(0.6 + hot, 0, 1))
				rgl.part.Transparency = 0.05 + 0.95 * g
			else
				rgl.part.Transparency = 1
			end
		end
		return t < k.tailUntil + 0.05
	end)
	at(cast, C - 0.02, function()
		burst(cast, "Impact", "DustColumn", { at = epi, size = 22, color = { emissive = pal.dark, dark = pal.complement } })
		if not reduced then
			burst(cast, "Impact", "BrickBurst", { at = epi, size = 26, color = { emissive = pal.saturated, dark = pal.complement } })
		end
	end)
	-- Debris sliding into the hole from the web (the Pull made visible on the ground).
	do
		local list = {}
		for i = 1, (if reduced then 4 else 8) do
			local a = (i - 0.5) / (if reduced then 4 else 8) * math.pi * 2
			local p = epi + (dir * math.cos(a) + side * math.sin(a)) * rng:NextNumber(20, 30)
			table.insert(list, { from = floorAt(cast, p) + UP * 0.6, to = epi + UP * 0.3, apex = 1.2, size = rng:NextNumber(1.8, 2.8), delay = rng:NextNumber(0, 0.1), flight = 0.4 })
		end
		throwClods(cast, list, C + 0.02, 0.4, { settle = 0.12 })
	end
	-- Phase two: the plug. Studded hex rock (HexColumns, loam) 50 tall blasting up out of the hole, pink crystal clusters
	-- bursting from its flanks and crown (lilac hearts, the Tier 3 accent), a black-brown haze behind it, the species
	-- PlugBlast eruption around it, crystal geysers popping outward along the web.
	local plug = acquire(cast, "HexColumns", { material = ROCK, color = pal.rockMid, outline = true, outlineColor = pal.dark, transparency = 0 })
	local plugCore = acquire(cast, "HexColumns", { material = NEON, color = pal.saturated, outline = false, transparency = 0.2 })
	local haze = (not reduced) and acquire(cast, "BeamCylinder", { material = SMOOTH, color = pal.pit, outline = false, transparency = 0.3 }) or nil
	local function plugHeight(t)
		local up = outBack(lin(t, plugAt - 0.03, plugAt + 0.2))
		local down = ramp(t, k.tailUntil - 0.75, k.tailUntil - 0.1)
		return Q_PLUG * up * (1 - down)
	end
	cast.rideK = function(t)
		return ramp(t, plugAt - 0.03, plugAt + 0.05) * (1 - ramp(t, k.tailUntil - 0.75, k.tailUntil - 0.2))
	end
	cast.rideAt = function(t)
		return epi + UP * (plugHeight(t) + 1.2)
	end
	element(cast, function(t)
		local h = plugHeight(t)
		local visible = h > 0.4
		-- Stays upright, leaning 6 degrees away from the camera so the crown reads against the sky.
		local away = unitFlat(epi - cameraPos())
		local leanAxis = right(away)
		local cf = CFrame.new(epi) * CFrame.fromAxisAngle(leanAxis, math.rad(-6))
		if plug then
			if visible then
				plug:SetSize(Vector3.new(0.79796 * Q_PLUG_W, h, 0.83481 * Q_PLUG_W))
				plug:PivotTo(cf * CFrame.Angles(0, t * 0.2, 0))
				plug:SetTransparency(0)
			else
				plug:SetTransparency(1)
			end
		end
		if plugCore then
			-- The hot seams between the columns: a slightly thinner Neon copy showing through the gaps.
			if visible then
				plugCore:SetSize(Vector3.new(0.79796 * Q_PLUG_W * 0.9, h * 0.98, 0.83481 * Q_PLUG_W * 0.9))
				plugCore:PivotTo(cf * CFrame.Angles(0, t * 0.2 + 0.25, 0))
				plugCore:SetColor(pal.saturated:Lerp(pal.core, clamp(0.55 + 0.45 * spike(t, plugAt + 0.1, 0.06, 0.4), 0, 1)))
				plugCore:SetTransparency(0.2)
			else
				plugCore:SetTransparency(1)
			end
		end
		if haze then
			if visible then
				haze:SetSize(Vector3.new(Q_PLUG_W + 10, h * 0.8, Q_PLUG_W + 10))
				haze:PivotTo(CFrame.new(epi + away * 9 + UP * h * 0.4))
				haze:SetTransparency(0.3 + 0.7 * gone(t))
			else
				haze:SetTransparency(1)
			end
		end
		return t < k.tailUntil + 0.05
	end)
	-- Crystal clusters on the plug: they ride its top and flanks (bases follow plugHeight through a follower element).
	local crowns = {}
	-- Rework 1: { across, height frac, size, roll, toward camera }. Flanks sit on the plug's surface (+-12.5); three
	-- white-hot facets jut from the camera side inside the held frame (the crown is above it, G17).
	for i, spec in { { 0, 1.0, 18, 0, 0 }, { 5, 0.3, 15, 2, 11 }, { -12.5, 0.55, 12, -1, 0 }, { 12.5, 0.72, 13, 1, 0 }, { -5, 0.52, 14, -2, 11 }, { 2, 0.76, 13, 3, 11 } } do
		if i <= 4 or not reduced then
			local h = acquire(cast, "SpikeCluster", { material = NEON, color = pal.saturated, outline = false, transparency = 0 })
			local heart = (i == 1 and not reduced) and acquire(cast, "SpikeCluster", { material = NEON, color = ART.accent, outline = false, transparency = 0 }) or nil
			if h then
				table.insert(crowns, { h = h, heart = heart, x = spec[1], frac = spec[2], size = spec[3], roll = spec[4], fwd = spec[5] })
			end
		end
	end
	element(cast, function(t)
		local ph = plugHeight(t)
		local pop = outBack(lin(t, plugAt + 0.01, plugAt + 0.13))
		for _, cr in crowns do
			if ph < 0.5 or pop < 0.01 then
				cr.h:SetTransparency(1)
				if cr.heart then
					cr.heart:SetTransparency(1)
				end
			else
				local toward = unitFlat(cameraPos() - epi)
				local base = epi + UP * (ph * cr.frac) + side * cr.x + toward * cr.fwd
				local out = if cr.fwd > 0 then toward elseif cr.x ~= 0 then side * math.sign(cr.x) else nil
				local tilt = if out then CFrame.fromAxisAngle(UP:Cross(out), math.rad(if cr.fwd > 0 then 42 else 48)) else CFrame.identity
				local cf = CFrame.new(base) * tilt * CFrame.Angles(0, cr.roll, 0)
				local s = cr.size * pop
				cr.h:SetSize(Vector3.new(0.82439 * s * 0.75, s, 0.61883 * s * 0.75))
				cr.h:PivotTo(cf)
				cr.h:SetColor(pal.saturated:Lerp(pal.core, clamp(0.5 + 0.5 * spike(t, plugAt + 0.1, 0.05, 0.3), 0, 1)))
				cr.h:SetTransparency(0)
				if cr.heart then
					cr.heart:SetSize(Vector3.new(0.82439 * s * 0.36, s * 0.7, 0.61883 * s * 0.36))
					cr.heart:PivotTo(cf * CFrame.Angles(0, 0.8, 0))
					cr.heart:SetTransparency(0)
				end
			end
		end
		return t < k.tailUntil + 0.05
	end)
	-- ERUPT: crystal geysers pop outward along the web after the plug.
	for i = 1, (if reduced then 4 else 8) do
		local sp = spokes[(i - 1) % #spokes + 1]
		local r = webR * (0.45 + 0.4 * ((i - 1) % 2))
		local p = floorAt(cast, epi + (sp.pts[2] - epi).Unit * r)
		local tPop = plugAt + 0.03 + 0.03 * i
		crystal(cast, p, 9 + 1.5 * (i % 3), tPop, 0.08, k.tailUntil - 0.6, CFrame.Angles(0, i, math.rad((i % 2 == 0) and 12 or -12)), { hot = 0.45 })
		at(cast, tPop, function()
			speciesBurst(cast, "EarthFan", { at = p, size = 24, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "RubbleSpray" })
		end)
	end
	do
		local list = {}
		local count = if reduced then 8 else 18
		for i = 1, count do
			local a = (i - 0.5) / count * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
			local d = dir * math.cos(a) + side * math.sin(a)
			local land = floorAt(cast, epi + d * rng:NextNumber(20, 34))
			-- rework 1: thrown off the plug's surface, none across its camera face (they hid the white-hot facets)
			if d:Dot(unitFlat(cameraPos() - epi)) > math.cos(math.rad(40)) then
				continue
			end
			table.insert(list, { from = epi + d * 14 + UP * 8, to = land + UP * 0.8, apex = rng:NextNumber(16, 28), size = rng:NextNumber(4.2, 6.5), delay = rng:NextNumber(0, 0.06), shard = i % 4 == 0, flight = rng:NextNumber(0.7, 0.9) })
		end
		throwClods(cast, list, plugAt, 0.8, { settle = 0.25 })
	end
	-- Rework 1: the rim bursts as the plug comes through: studded rock slabs thrown up and back around the hole with
	-- pink hot edges (the near arc toward the camera is left open, so no slab stands between the camera and the plug).
	do
		local toward = unitFlat(cameraPos() - epi)
		local slabs = {}
		local nS = if reduced then 6 else 12
		for i = 1, nS do
			local a = (i - 0.5) / nS * math.pi * 2
			local d = (dir * math.cos(a) + side * math.sin(a)).Unit
			if d:Dot(toward) < math.cos(math.rad(42)) then
				local rock = acquire(cast, "SlabTorn", { material = SMOOTH, color = if i % 2 == 0 then pal.complement else pal.rockMid, transparency = 1 })
				local edge = ownKit(cast, "BeamCylinder", NEON, pal.saturated)
				if rock then
					table.insert(slabs, { rock = rock, edge = edge, hinge = floorAt(cast, epi + d * (Q_SINK_R + 1.5)), d = d, h = 14 + 3 * ((i * 7) % 3) / 2, lag = ((i * 5) % 4) * 0.015 })
				end
			end
		end
		element(cast, function(t)
			local down = ramp(t, k.tailUntil - 0.75, k.tailUntil - 0.1)
			for _, sl in slabs do
				local up = outBack(lin(t, plugAt - 0.01 + sl.lag, plugAt + 0.12 + sl.lag))
				local h = sl.h * math.max(0.02, up) * (1 - down)
				local visible = up > 0.02 and h > 0.3
				local cf = CFrame.lookAt(sl.hinge, sl.hinge + sl.d) * CFrame.Angles(-math.rad(34), 0, 0)
				sl.rock:SetSize(Vector3.new(8, h, 2.2))
				sl.rock:PivotTo(cf * CFrame.Angles(0, math.pi, 0))
				sl.rock:SetTransparency(if visible then 0 else 1)
				if sl.edge then
					sl.edge.Size = Vector3.new(8.2, 0.9, 2.3)
					sl.edge.CFrame = cf * CFrame.new(0, h, 0)
					sl.edge.Color = pal.saturated:Lerp(pal.core, clamp(0.45 + 0.55 * spike(t, plugAt + 0.06, 0.04, 0.3), 0, 1))
					sl.edge.Transparency = if visible then 0.02 else 1
				end
			end
			return t < k.tailUntil + 0.05
		end)
	end
	do
		local toward = unitFlat(cameraPos() - epi)
		local heaves = {}
		local nH = if reduced then 5 else 9
		for i = 1, nH do
			local a = (i - 0.25) / nH * math.pi * 2
			local d = (dir * math.cos(a) + side * math.sin(a)).Unit
			if d:Dot(toward) < math.cos(math.rad(48)) then
				local hh = acquire(cast, "DomeScallop", { material = SMOOTH, color = if i % 2 == 0 then pal.dark else ART.pit, outline = true, outlineColor = pal.dark, transparency = 0 })
				if hh then
					table.insert(heaves, { h = hh, at = floorAt(cast, epi + d * (Q_SINK_R + 6 + 3 * (i % 3))), d = d, w = 12 + 3 * (i % 3), lag = (i % 4) * 0.02 })
				end
			end
		end
		element(cast, function(t)
			local down = ramp(t, k.tailUntil - 0.75, k.tailUntil - 0.1)
			for _, hv in heaves do
				local up = outBack(lin(t, plugAt + hv.lag, plugAt + 0.22 + hv.lag)) * (1 - down)
				if up > 0.02 then
					hv.h:SetSize(Vector3.new(hv.w, hv.w * 0.55, hv.w * 0.8) * up)
					hv.h:PivotTo(CFrame.lookAt(hv.at, hv.at + hv.d) * CFrame.Angles(0, t * 0.3, 0))
					hv.h:SetTransparency(0)
				else
					hv.h:SetTransparency(1)
				end
			end
			return t < k.tailUntil + 0.05
		end)
	end
	at(cast, plugAt, function()
		if not reduced then
			for _, s in { -1, 1 } do
				burst(cast, "Impact", "SmokeLinger", { at = floorAt(cast, epi + side * (22 * s)), size = 44, color = { emissive = pal.dark, dark = pal.complement } })
			end
		end
	end)
	at(cast, plugAt - 0.02, function()
		-- behind the plug (away from the camera) so the rock column stands in front of its own dark blast
		speciesBurst(cast, "PlugBlast", { at = epi + unitFlat(epi - cameraPos()) * 16, size = 170, brightness = 0.55, color = { emissive = pal.saturated, dark = pal.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = epi + UP * 0.2, size = 46, color = { emissive = pal.complement, dark = pal.dark } })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifetime, render step and CastFX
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
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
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
		-- The species art palette (the kit's palette roles are earth tones for the shared Director/reaction layers).
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
	}
	-- Reduced Effects at acceptance (batch 4 template defect, L08): the local player's setting wins over the Director's
	-- first answer, so a Reduced player never builds Full species geometry.
	if localPlayer and localPlayer:GetAttribute("ReducedEffects") == true then
		cast.q = "Reduced"
		cast.reducedLocked = true
	end
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S32] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S32] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S32] element: " .. tostring(alive))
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
			-- Casts end on the cast clock, never on a real-time net (G19).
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

local MESHES = { "SlabTorn", "SpikeCluster", "BrickChunk", "Shard", "DomeScallop", "BrickStudSlab", "PillarColumn", "CrackPlane", "CraterRim", "HexColumns", "BeamCylinder" }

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
	-- body belongs to the universal avatar cast clip: S32 writes no avatar joints; its hand effects read the hand.
	RunService:BindToRenderStep("FaultlineCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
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
			{ SPECIES_LIB, "EarthFan" }, { SPECIES_LIB, "FaultRupture" }, { SPECIES_LIB, "DirtGeyser" }, { SPECIES_LIB, "CrackGlow" }, { SPECIES_LIB, "PlugBlast" },
			{ "Impact", "RubbleSpray" }, { "Impact", "SkidDust" }, { "Impact", "BrickBurst" }, { "Impact", "FissureLine" },
			{ "Impact", "DustColumn" }, { "Impact", "ShockRingGround" }, { "Impact", "SmokeLinger" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {} }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, dives = cast.dives })
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("FaultlineStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FaultlineStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the Q ride at the plug blast), averaged over `n` calls on a live S32 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S32 companion" }
				end
				local fake = {
					slot = "Q", model = model, info = { windupAt = 0, releaseAt = 1.5, contactAt = 1.6, tailUntil = 4.5 }, plugAt = 2.5, k = {},
					dives = { { 0, 0.35, 2.48, 2.5 } },
					rideK = function()
						return 1
					end,
					rideAt = function()
						local ok, pivot = pcall(model.GetPivot, model)
						return (if ok then pivot.Position else Vector3.zero) + Vector3.new(0, 30, -18)
					end,
				}
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 2.7)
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
				return { model = model and model:GetFullName(), kind = rig and rig.kind, scale = rig and rig.scale, socket = rig and rig.socket and rig.socket.Name, mapped = mapped }
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded = 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
