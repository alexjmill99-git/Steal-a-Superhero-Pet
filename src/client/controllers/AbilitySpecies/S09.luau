--!nonstrict
-- S09 Frostveil species hero layers (pet ability overhaul, Phase 4 batch 2). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S09.luau (Ice, hook Heat theft). Template: S13 (skinned body-plan seam); plumbing from
-- batch 1's S04 (ZipjackRig, same quadruped_jointed family) and S05 (channel map).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S09". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Frostveil's own:
-- the hero shapes (ice jaws and the finisher crystal, the glacier curtain and its frost sheet, the reverse heat cone and
-- the whitening lane, the rolling frost-fog crest and its ice lace, the drained world, the flash-freeze ring and the crown
-- of ice spires), the species Niagara layers (S09FrostveilNiagara, library "Frostveil", plus the shared Impact and Energy
-- libraries), the hook's heat threads, and the pet's performance.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15),
-- never on a real-time net, so the gate tool's Director holds keep their layers (batch 1, G19). Pooled geometry is
-- acquired under the castId and quality; endCast releases it. Every species part fades through
-- GroundReaction.WarningFactor each frame (law 11, column tested no lower than the floor, B7).
--
-- Rig: FrostveilRig (skinned, BodyPlanPose profile S09, model forward -Z, L = -X). Performance data is keyed by
-- anatomical channel; CHANNELS maps each channel to rig bones with weights (a retarget is a map edit). On the live pet the
-- deltas multiply onto profile.drives (the S13 seam: model-pivot basis, as PetController setBone); other bones are written
-- absolutely and reset when no cast poses them. The avatar's body belongs to the universal avatar cast clip: no avatar
-- joint is posed here; hand-side layers follow the avatar's RightHand every frame.
--
-- Hook (Heat theft): every damaging part that hits draws an orange thread from each enemy it hit back to the caster's
-- socket (CastPulse targets, CastResolved hits). abilityKit.hook.charge.before shows as that many embers circling the
-- socket through the wind-up; abilityKit.hook.empowered (the fifth thread spent) adds the flash-freeze layer: a white-blue
-- flare at release, white rims on the hero, and a FreezeBurst under every enemy the Freeze verb reaches.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local VfxFolder = Shared:WaitForChild("Vfx")
local Library = require(VfxFolder:WaitForChild("AbilityLibrary"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local KIT_ID = "S09"
local LIB = "Frostveil"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local ICE = Enum.Material.Ice
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)
local ENEMY_TAG = "BatEnemy"
local EMBER = Color3.fromRGB(255, 196, 92) -- the ember's hot yellow-orange (inside the accent orange)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Frostveil.
local FV = nil
do
	local mine = VfxFolder:FindFirstChild("S09FrostveilNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Frostveil = Library.Frostveil or entries
			FV = entries
		end
	end
end
Species.Library = FV

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local threads = {} -- hook heat threads (outlive their cast)
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	threads = 0, peakThreads = 0, empowered = 0, freezes = 0, errors = 0, lastError = nil, law11Faded = 0,
}
Species.Stats = stats

local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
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

local function outQuad(u)
	u = clamp(u, 0, 1)
	return 1 - (1 - u) * (1 - u)
end

local function outBack(x)
	local u = clamp(x, 0, 1)
	local c = 1.7
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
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

local function turnY(d, degrees)
	local a = rad(degrees)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast and cast.floorY or p.Y, p.Z), nil
end

local function warnFactor(p)
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

-- A frame whose +Y is `up` (unit) at `p`, with -Z kept as close to `facing` as possible.
local function upFrame(p, up, facing)
	local f = facing or -Vector3.zAxis
	local x = f:Cross(up)
	if x.Magnitude < 1e-3 then
		x = Vector3.xAxis:Cross(up)
	end
	x = x.Unit
	return CFrame.fromMatrix(p, x, up)
end

-- A crescent (MeshKit: arc in its XZ plane, bulging to -Z) whose chord runs along `chord` and whose bulge points `bulge`.
local function archFrame(p, chord, bulge)
	local z = -bulge.Unit
	local x = chord.Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix(p, x, y, z)
end

-- ── Law 11 (S13 law11Pass, B7) ───────────────────────────────────────────────────────────────────
-- Every frame, after the elements have posed this cast, each pooled mesh and own part whose bottom is below floor + 6 and
-- whose column (tested no lower than the floor) lies inside a live enemy warning keeps at most the warning opacity. Wide
-- parts (sheets, rings) also test the four quarter points of their footprint.
local LAW11_LOW = 6
local law11Own = setmetatable({}, { __mode = "k" })

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	return warnFactor(p)
end

local function law11Wide(part, floorY)
	local f = law11Factor(part.Position, floorY)
	local s = part.Size
	if f >= 1 and (s.X > 8 or s.Z > 8) then
		local cf = part.CFrame
		for _, o in { Vector3.new(0.35, 0, 0.35), Vector3.new(-0.35, 0, 0.35), Vector3.new(0.35, 0, -0.35), Vector3.new(-0.35, 0, -0.35) } do
			f = math.min(f, law11Factor(cf:PointToWorldSpace(Vector3.new(o.X * s.X, 0, o.Z * s.Z)), floorY))
			if f < 1 then
				break
			end
		end
	end
	return f
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Wide(part, floorY) else 1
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
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Wide(part, floorY) else 1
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

-- ── Folder and own parts (embers, lamps, the curtain's sheets) ───────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S09Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S09Fx"
		folder.Parent = Workspace
	end
	return folder
end

local function newPart(shape)
	local part = Instance.new("Part")
	part.Shape = if shape == "ball" then Enum.PartType.Ball elseif shape == "cyl" then Enum.PartType.Cylinder else Enum.PartType.Block
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part:SetAttribute("Shape", shape)
	part.Name = "S09_" .. shape
	part.Parent = getFolder()
	return part
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 30 else 70
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = newPart(shape)
	end
	part.Transparency = 0
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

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
		outline = if brick and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if not brick and material ~= Enum.Material.Neon then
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
kitPrewarm()

-- An own item drawn as a pooled kit mesh (retrofit G06): the same cap and the same cast.own list as ownPart, so the
-- law 11 pass and freeOwn treat it like a part. Falls back to a plain part when the pool refuses.
local function ownKit(cast, shape, kit, thin)
	local cap = if qualityOf(cast) == "Reduced" then 30 else 70
	if cast.ownCount >= cap then
		return nil
	end
	local kp = kitPart({ name = "S09_" .. kit, shape = if shape == "ball" then Enum.PartType.Ball else Enum.PartType.Block,
		size = Vector3.one, color = Color3.new(1, 1, 1), material = NEON, kit = kit, thin = thin }, cast.id)
	if not kp then
		return ownPart(cast, shape)
	end
	kp.Transparency = 0
	cast.ownCount += 1
	stats.ownParts += 1
	table.insert(cast.own, kp)
	return kp
end

local function parkPart(part)
	if typeof(part) ~= "Instance" then
		law11Own[part] = nil
		part:Release()
		return
	end
	part.CFrame = PARK
	law11Own[part] = nil
	local light = part:FindFirstChildOfClass("PointLight")
	if light then
		light.Enabled = false
	end
	for _, child in part:GetChildren() do
		if child:IsA("Beam") then
			child.Enabled = false -- F's arches ride on own parts; a parked part never draws its beam
		end
	end
	local shape = part:GetAttribute("Shape") or "block"
	partFree[shape] = partFree[shape] or {}
	table.insert(partFree[shape], part)
end

local function freeOwn(cast)
	for _, part in cast.own do
		parkPart(part)
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	if opts.outline == nil then
		opts.outline = false -- ice reads through its slate under-layer, never a black stroke (pilot returns)
	end
	opts.cframe = opts.cframe or PARK
	opts.lifetime = 120 -- only a leak guard: endCast on the cast clock releases everything (G19)
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (FV and FV[effect]) then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- Place a handle with an opacity (0..1); law11Pass fades it inside live warnings after every element ran.
local function show(h, cf, opacity)
	if not h then
		return
	end
	if opacity <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - opacity)
end

local function lamp(cast, color, range)
	if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
		return nil
	end
	local part = ownPart(cast, "block")
	if not part then
		return nil
	end
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	local light = part:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
	light.Color, light.Range, light.Shadows, light.Brightness, light.Enabled = color, range or 50, false, 0, true
	light.Parent = part
	return part, light
end

-- ── Scheduler: events fire once at their time; elements update until they return false ──────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

-- The camera cone rule (law 8, S13 R): no opaque hero piece between the follow camera and the caster.
local function inCameraCone(cast, p, half, near)
	local cam = Workspace.CurrentCamera
	if not cam then
		return false
	end
	local c = cast.casterFloor
	local toCam = flat(cam.CFrame.Position - c)
	local toP = flat(p - c)
	if toP.Magnitude < (near or 6) then
		return true
	end
	if toCam.Magnitude < 1 then
		return false
	end
	local cosA = toCam.Unit:Dot(toP.Unit)
	return cosA > math.cos(rad(half or 32)) and toP.Magnitude < toCam.Magnitude + 4
end

-- ── Rig: anatomical channels -> FrostveilRig bones (weights) ─────────────────────────────────────
-- Deltas are model space (-Z forward, +X right): positive pitch raises the nose, swings a leg forward, folds an ear back
-- and drops the tail (it points +Z); negative pitch lifts the tail. Positive yaw turns the head left (and swings the tail
-- to +X). Translations are studs at the authored scale (rig scale applied).
local CHANNELS = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	earL = { { "EarL", 1 } },
	earR = { { "EarR", 1 } },
	foreL = { { "FrontL", 1 } },
	foreR = { { "FrontR", 1 } },
	foreLowerL = { { "FrontLowerL", 1 } },
	foreLowerR = { { "FrontLowerR", 1 } },
	forePawL = { { "FrontPawL", 1 } },
	forePawR = { { "FrontPawR", 1 } },
	hindL = { { "HindL", 1 } },
	hindR = { { "HindR", 1 } },
	hindLowerL = { { "HindLowerL", 1 } },
	hindLowerR = { { "HindLowerR", 1 } },
	hindPawL = { { "HindPawL", 1 } },
	hindPawR = { { "HindPawR", 1 } },
	tailBase = { { "TailBase", 1 } },
	tailMid = { { "TailArc", 1 } },
	tailTip = { { "TailTip", 1 } },
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local rigs = setmetatable({}, { __mode = "k" })
local function rigOf(model)
	local cached = rigs[model]
	if cached ~= nil then
		return cached or nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		rigs[model] = false
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, scale = model:GetScale(), touched = {} }
	for channel, targets in CHANNELS do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	rigs[model] = rig
	return rig
end

local function applyPose(rig, motion)
	local seen = {}
	for channel, d in motion do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local localDelta = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * localDelta
			else
				entry.bone.Transform = localDelta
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

-- ── Performances ─────────────────────────────────────────────────────────────────────────────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function add(out, channel, cf)
	out[channel] = (out[channel] or CFrame.identity) * cf
end

local function both(out, base, cfL, cfR)
	add(out, base .. "L", cfL)
	add(out, base .. "R", cfR or cfL)
end

local Perform = {}

-- M1 "Frost fang": the head draws back and snaps (beat 1 a downward bite, beat 2 a sideways snap with the spine
-- twisting), the finisher rears up on the hinds and slams the head down as the big jaws shut. The brush whips each bite.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA - 0.02)
	local snap = ramp(t, rA - 0.03, rA + 0.05)
	local rec = ramp(t, cA + 0.1, tU)
	local a = load * (1 - snap)
	local s = snap * (1 - rec)
	if beat == 1 then
		add(out, "spine", T(0, -0.15 * a, 0.25 * a - 0.45 * s) * A(-5 * a + 7 * s))
		add(out, "head", A(16 * a - 24 * s))
		both(out, "ear", A(-12 * a + 34 * s))
		both(out, "fore", A(-10 * a + 16 * s))
		both(out, "foreLower", A(12 * a - 14 * s))
		both(out, "hind", A(10 * a - 8 * s))
		add(out, "tailBase", A(-14 * a + 10 * s, 20 * a - 26 * s))
		add(out, "tailMid", A(0, 10 * a - 18 * s))
		add(out, "tailTip", A(0, 8 * a - 22 * s))
	elseif beat == 2 then
		add(out, "spine", T(0, -0.12 * a, -0.35 * s) * A(-3 * a, 14 * a - 18 * s, 6 * s))
		add(out, "head", A(6 * a - 10 * s, 28 * a - 36 * s, -10 * s))
		add(out, "earL", A(-10 * a + 30 * s, 0, -12 * s))
		add(out, "earR", A(-10 * a + 30 * s, 0, 12 * s))
		add(out, "foreL", A(-8 * a + 12 * s, 0, 8 * s))
		add(out, "foreR", A(4 * a + 6 * s, 0, -6 * a))
		add(out, "tailBase", A(-10 * a, -24 * a + 30 * s))
		add(out, "tailMid", A(0, -14 * a + 20 * s))
		add(out, "tailTip", A(0, -10 * a + 24 * s))
	else
		-- Finisher: rear up on the hinds (forelegs lifted and curled), then slam the head and forepaws down.
		local rise = load * (1 - ramp(t, rA - 0.02, rA + 0.06))
		local slam = ramp(t, rA - 0.04, rA + 0.06) * (1 - rec)
		add(out, "spine", T(0, 0.8 * rise - 0.25 * slam, 0.35 * rise - 0.4 * slam) * A(30 * rise - 12 * slam))
		both(out, "fore", A(62 * rise - 28 * slam))
		both(out, "foreLower", A(-58 * rise + 10 * slam))
		both(out, "forePaw", A(30 * rise))
		both(out, "hind", A(-24 * rise + 10 * slam))
		both(out, "hindLower", A(18 * rise))
		add(out, "head", A(-18 * rise - 34 * slam))
		both(out, "ear", A(-20 * rise + 50 * slam))
		add(out, "tailBase", A(-40 * rise + 6 * slam))
		add(out, "tailMid", A(-18 * rise + 12 * slam))
		add(out, "tailTip", A(-10 * rise + 16 * slam))
	end
end

-- E "Glacier veil": the fox rises onto its hinds with its nose to the sky (calling the curtain down), then drops its
-- forepaws and sweeps its muzzle down and forward as the curtain falls, holding the point while the curtain slides.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local call = ramp(t, wA, rA) * (1 - ramp(t, rA, cA))
	local drop = ramp(t, rA, cA) * (1 - ramp(t, tU - 0.6, tU))
	add(out, "spine", T(0, 0.9 * call - 0.2 * drop, 0.4 * call - 0.3 * drop) * A(26 * call - 8 * drop))
	add(out, "head", A(44 * call - 28 * drop))
	both(out, "fore", A(56 * call + 24 * drop))
	both(out, "foreLower", A(-50 * call - 8 * drop))
	both(out, "forePaw", A(24 * call))
	both(out, "hind", A(-20 * call + 6 * drop))
	both(out, "hindLower", A(14 * call))
	both(out, "ear", A(-16 * call + 30 * drop))
	add(out, "tailBase", A(-42 * call - 10 * drop))
	add(out, "tailMid", A(-20 * call + 8 * drop))
	add(out, "tailTip", A(-14 * call + 12 * drop))
end

-- F "Cold sink": a braced inhale. Forelegs splay and lock, the body leans back, the muzzle points down the lane and the
-- ears flatten while the heat pours in (a small tremble), then a gulp lifts the head and flicks the ears.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local part = cast.parts[1]
	local sweepEnd = cA + ((part and part.sweep and part.sweep.duration) or 0.5)
	local brace = ramp(t, wA, rA) * (1 - ramp(t, sweepEnd + 0.05, tU))
	local gulp = ramp(t, sweepEnd - 0.04, sweepEnd + 0.06) * (1 - ramp(t, sweepEnd + 0.12, tU))
	local tremble = math.sin(t * 60) * 1.6 * ramp(t, rA, rA + 0.05) * (1 - ramp(t, sweepEnd - 0.05, sweepEnd))
	add(out, "spine", T(0, -0.3 * brace, 0.45 * brace) * A(-6 * brace + 6 * gulp, 0, tremble * 0.4))
	add(out, "head", A(-14 * brace + 26 * gulp + tremble))
	add(out, "foreL", A(-22 * brace, 0, -10 * brace))
	add(out, "foreR", A(-22 * brace, 0, 10 * brace))
	both(out, "foreLower", A(10 * brace))
	both(out, "hind", A(18 * brace))
	both(out, "hindLower", A(-20 * brace))
	both(out, "ear", A(48 * brace - 40 * gulp))
	add(out, "tailBase", A(10 * brace - 20 * gulp, 0))
	add(out, "tailTip", A(8 * brace, 14 * gulp))
end

-- R "White breath": a long exhale. The head stretches forward and low and sweeps the fan from left to right while the fog
-- rolls; the body crouches and the brush curls round; when the lace cracks (part 2) the head snaps up.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local p1 = cast.parts[1]
	local p2 = cast.parts[2]
	local sweepEnd = cA + ((p1 and p1.sweep and p1.sweep.duration) or 0.5)
	local crack = (p2 and p2.at) or (cA + 0.85)
	local draw = ramp(t, wA, rA) * (1 - ramp(t, rA - 0.02, rA + 0.12))
	local blow = ramp(t, rA - 0.04, rA + 0.1) * (1 - ramp(t, crack - 0.05, crack + 0.05))
	local snap = ramp(t, crack - 0.04, crack + 0.05) * (1 - ramp(t, crack + 0.2, tU))
	local sweepU = lin(t, cA, sweepEnd)
	local yaw = (40 - 80 * sweepU) * blow
	add(out, "spine", T(0, 0.25 * draw - 0.35 * blow, 0.2 * draw - 0.25 * blow) * A(8 * draw - 6 * blow, yaw * 0.3))
	add(out, "head", A(22 * draw - 16 * blow + 18 * snap, yaw * 0.7))
	both(out, "ear", A(-14 * draw + 40 * blow - 20 * snap))
	both(out, "fore", A(-6 * draw - 14 * blow))
	both(out, "foreLower", A(16 * blow))
	both(out, "hind", A(8 * blow))
	add(out, "tailBase", A(-14 * draw + 6 * blow, -yaw * 0.5 + 24 * blow))
	add(out, "tailMid", A(0, 18 * blow))
	add(out, "tailTip", A(0, 22 * blow))
end

-- Q "Heat eclipse": wind-up crouch with the brush raised and fanned, the head low and a shiver as the heat pours in; at
-- release it sits back on its hinds and lifts its muzzle straight up (the howl), holding it through the crown; when the
-- crown shatters the head drops and the body shakes the frost off.
function Perform.Q(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local p2 = cast.parts[2]
	local shatter = (p2 and p2.at) or (cA + 1.5)
	local gather = ramp(t, wA, rA - 0.1) * (1 - ramp(t, rA - 0.1, rA + 0.05))
	local howl = ramp(t, rA - 0.12, rA + 0.08) * (1 - ramp(t, shatter, shatter + 0.25))
	local shake = ramp(t, shatter, shatter + 0.1) * (1 - ramp(t, shatter + 0.5, tU))
	local shiver = math.sin(t * 48) * 1.4 * gather
	local wobble = math.sin(t * 34) * 7 * shake
	add(out, "spine", T(0, -0.35 * gather + 0.25 * howl, 0.15 * gather + 0.55 * howl) * A(-6 * gather + 30 * howl, 0, shiver * 0.5 + wobble))
	add(out, "head", A(-16 * gather + 58 * howl - 10 * shake, 0, wobble * 0.6))
	both(out, "ear", A(20 * gather - 26 * howl + 10 * shake))
	both(out, "fore", A(-8 * gather - 18 * howl))
	both(out, "foreLower", A(10 * gather + 6 * howl))
	both(out, "hind", A(14 * gather + 46 * howl))
	both(out, "hindLower", A(-18 * gather - 62 * howl))
	both(out, "hindPaw", A(24 * howl))
	add(out, "tailBase", A(-38 * gather - 10 * howl, shiver * 2))
	add(out, "tailMid", A(-18 * gather + 8 * howl, shiver * 3))
	add(out, "tailTip", A(-12 * gather + 10 * howl, shiver * 4))
end

-- ── Enemies and hook threads ─────────────────────────────────────────────────────────────────────
local enemyIndex = {}
local function enemyModel(id)
	if type(id) ~= "string" then
		return nil
	end
	local model = enemyIndex[id]
	if model and model.Parent and model:GetAttribute("EnemyId") == id then
		return model
	end
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		local mid = m:GetAttribute("EnemyId")
		if type(mid) == "string" then
			enemyIndex[mid] = m
		end
	end
	model = enemyIndex[id]
	return if model and model.Parent then model else nil
end

local function enemyPoint(target)
	local model = enemyModel(target.enemyId or target.id)
	if model then
		local ok, cf = pcall(model.GetPivot, model)
		if ok then
			return cf.Position
		end
	end
	local p = target.position or target.point or target.to or target.from
	return if typeof(p) == "Vector3" then p + UP * 2 else nil
end

local threadFree = {}
local function threadParts()
	local rec = table.remove(threadFree)
	if rec and rec.p0.Parent then
		return rec
	end
	local p0, p1 = newPart("block"), newPart("block")
	p0.Transparency, p1.Transparency = 1, 1
	p0.Size, p1.Size = Vector3.new(0.2, 0.2, 0.2), Vector3.new(0.2, 0.2, 0.2)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = p0, p1
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 16
	beam.Enabled = false
	beam.Parent = p0
	local mote = newPart("ball")
	mote.Name = "S09_ThreadMote"
	mote.Material = NEON
	mote.Transparency = 1
	return { p0 = p0, p1 = p1, a0 = a0, a1 = a1, beam = beam, mote = mote }
end

local function freeThread(th)
	th.rec.beam.Enabled = false
	th.rec.p0.CFrame, th.rec.p1.CFrame, th.rec.mote.CFrame = PARK, PARK, PARK
	if th.strip then
		pcall(Flip.Stop, th.strip)
	end
	table.insert(threadFree, th.rec)
end

local function bezier(p0, c0, c1, p1, u)
	local v = 1 - u
	return p0 * (v * v * v) + c0 * (3 * v * v * u) + c1 * (3 * v * u * u) + p1 * (u * u * u)
end

-- One heat thread: an orange arc from `from` to the caster's socket, drawn out over 0.12 s, an ember mote running its
-- length, a Niagara-baked strip (Energy BeamStrip, tinted orange) on the arc, then it thins and is gone at 0.75 s.
local MAX_THREADS = 48
local function spawnThread(cast, from, life, bright)
	local n = 0
	for _ in threads do
		n += 1
	end
	if n >= MAX_THREADS then
		return
	end
	local rec = threadParts()
	local th = { rec = rec, from = from, socket = cast.socket, born = serverNow(), life = life or 0.75, bright = bright or 1,
		pal = cast.palette, lift = 4 + math.random() * 5, side = (math.random() - 0.5) * 6 }
	rec.beam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 92, 20)), ColorSequenceKeypoint.new(1, cast.palette.accent) })
	rec.beam.LightEmission = 0.7
	rec.mote.Color = EMBER
	rec.mote.Size = Vector3.new(1.3, 1.3, 1.3)
	rec.beam.Enabled = true
	if not cast.reduced then
		local ok, h = pcall(Flip.Beam, "Energy", "BeamStrip", rec.a0, rec.a1, {
			width = 0.9, textureSpeed = -2.2, color = { emissive = cast.palette.accent, core = EMBER }, castId = cast.id, quality = qualityOf(cast),
			curveSize0 = th.lift, curveSize1 = th.lift * 0.7,
		})
		th.strip = if ok then h else nil
	end
	threads[th] = true
	stats.threads += 1
	stats.peakThreads = math.max(stats.peakThreads, n + 1)
end

local function stepThreads(now)
	for th in threads do
		local u = (now - th.born) / th.life
		local to = th.socket()
		if u >= 1 then
			threads[th] = nil
			freeThread(th)
		else
			local rec = th.rec
			local from = th.from
			local dir = unitFlat(to - from, Vector3.zAxis)
			local sideV = right(dir) * th.side
			-- attachment X axes: up at both ends, so the beam's cubic bows up between them (CurveSize = lift)
			rec.p0.CFrame = CFrame.fromMatrix(from + sideV * 0.2, UP, dir)
			rec.p1.CFrame = CFrame.fromMatrix(to, -UP, dir)
			rec.beam.CurveSize0 = th.lift
			rec.beam.CurveSize1 = th.lift * 0.7
			local grow = lin(u, 0, 0.16)
			local fade = 1 - ramp(u, 0.6, 1)
			local f = warnFactor(from)
			local alpha = clamp(grow * fade * f * th.bright, 0, 1)
			rec.beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - alpha * 0.85), NumberSequenceKeypoint.new(1, 1 - alpha) })
			rec.beam.Width0 = 1.1 * (1 - 0.5 * u)
			rec.beam.Width1 = 0.5
			local c0 = from + UP * th.lift
			local c1 = to + UP * (th.lift * 0.7)
			local mu = outQuad(lin(u, 0.05, 0.7))
			local mp = bezier(from, c0, c1, to, mu)
			rec.mote.CFrame = CFrame.new(mp)
			-- law 11: the mote fades by the warning under its own column (tested no lower than the thread's floor)
			local mf = warnFactor(Vector3.new(mp.X, math.max(mp.Y, from.Y - 2), mp.Z))
			local ma = clamp(grow * fade * th.bright * math.min(f, mf), 0, 1)
			rec.mote.Transparency = 1 - ma * (1 - ramp(u, 0.68, 0.74))
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

-- Embers already stolen (hook.charge.before) circle the socket through the wind-up; the empowered cast flares white-blue.
local function hookLayers(cast)
	local k, pal = cast.k, cast.palette
	local w, r = k.windupAt, k.releaseAt
	local charge = cast.hook and cast.hook.charge
	local count = if charge and type(charge.before) == "number" then math.min(5, math.floor(charge.before)) else 0
	if cast.empowered then
		count = 5
	end
	for i = 1, count do
		local ember = ownPart(cast, "ball")
		if ember then
			ember.Material = NEON
			ember.Color = if cast.empowered then pal.core else EMBER
			ember.Size = Vector3.new(0.7, 0.7, 0.7)
			element(cast, function(t)
				local alpha = ramp(t, w, w + 0.12) * (1 - ramp(t, r - 0.02, r + 0.08))
				if alpha <= 0.01 then
					ember.CFrame = PARK
					return t < r + 0.1
				end
				local a = t * 7 + i * (math.pi * 2 / count)
				local squeeze = 1 - 0.6 * ramp(t, r - 0.15, r)
				local p = cast.socket() + Vector3.new(math.cos(a) * 2.2 * squeeze, 0.6 * math.sin(a * 2), math.sin(a) * 2.2 * squeeze)
				ember.CFrame = CFrame.new(p)
				ember.Transparency = 1 - alpha
				return t < r + 0.1
			end)
		end
	end
	if cast.empowered then
		stats.empowered += 1
		at(cast, r - 0.02, function()
			local p = cast.socket()
			burst(cast, LIB, "FreezeBurst", { at = floorAt(cast, p), size = 22, color = { emissive = pal.saturated, dark = pal.dark } })
			burst(cast, "Energy", "Starburst", { at = p, size = 12, color = { emissive = pal.core } })
		end)
		local flare = acquire(cast, "ShardCluster", { material = NEON, color = pal.core, size = Vector3.new(6, 3.2, 5.2) })
		element(cast, function(t)
			local alpha = ramp(t, r - 0.06, r) * (1 - ramp(t, r + 0.05, r + 0.45))
			local s = 4 + 6 * lin(t, r - 0.06, r + 0.45)
			if flare then
				flare:SetSize(Vector3.new(s, s * 0.53, s * 0.87))
			end
			show(flare, CFrame.new(cast.socket()) * CFrame.Angles(0, t * 3, rad(20)), alpha)
			return t < r + 0.5
		end)
	end
end

-- An ice jaw: an arc of opaque glacier-blue ice (with a slate under-layer behind it) and four white-hot fangs along its
-- chord pointing at the other jaw. `chord` runs along the jaw, `bulge` is the jaw's outer side (fangs point -bulge).
local function newJaw(cast, H, coreColor)
	local pal = cast.palette
	local w = H * 0.6 / 0.4358 -- CrescentThick: depth = 0.4358 x width; each jaw a little over half the bite's height
	local jaw = {
		H = H, w = w,
		arc = acquire(cast, "CrescentThick", { material = ICE, color = pal.saturated, size = Vector3.new(w, H * 0.16, 0.4358 * w) }),
		dark = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(w * 1.08, H * 0.2, 0.4358 * w * 1.08) }),
		fangs = {},
	}
	local reduced = cast.reduced
	for i = 1, (if reduced then 3 else 5) do
		local kf = H * (if i == 1 or i == (if reduced then 3 else 5) then 0.22 else 0.3)
		table.insert(jaw.fangs, { h = acquire(cast, "SpikeSingle", { material = NEON, color = coreColor or pal.core, size = Vector3.new(0.14128, 1, 0.16314) * kf * Vector3.new(1.6, 1, 1.6) }), k = kf, i = i })
	end
	return jaw
end

-- Place a jaw: `mouth` is the bite line's centre, `chord` the jaw's long axis, `bulge` its outer side, `gap` how far the
-- fang tips stand off the bite line, `d` the camera-away direction for the dark layer.
local function placeJaw(jaw, mouth, chord, bulge, gap, d, alpha)
	local depth = 0.4358 * jaw.w
	-- the arc's chord (tips) sits at the bite line + gap; the CrescentThick pivot is its curvature centre
	local base = mouth + bulge * gap
	-- CrescentThick's pivot is its curvature centre, 0.264 w behind the tips (MeshKit anchors): tips land on `base`
	local cf = archFrame(base - bulge * (0.264 * jaw.w), chord, bulge)
	show(jaw.arc, cf, alpha)
	show(jaw.dark, cf + d * 0.8 + bulge * 0.4, alpha * 0.85)
	local n = #jaw.fangs
	for _, f in jaw.fangs do
		local s = (f.i - (n + 1) / 2) / ((n - 1) / 2) -- -1..1 along the chord
		local p = base + chord * (s * jaw.w * 0.36) + bulge * (depth * 0.5 * (1 - 0.8 * s * s))
		show(f.h, upFrame(p - d * 0.3, -bulge, d), alpha)
	end
end

-- M1 "Frost fang": three bites at range. Beats 1-2 close a pair of jaws 10 tall on the target (top/bottom, then side to
-- side); the finisher's 14-tall jaws slam down and fuse into a faceted crystal 13 tall that stands through the tail and
-- shatters. A cold streak from the muzzle to the target carries each bite.
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local centre = fp.origin or cast.casterFloor
	local radius = fp.radius or 13
	local d = unitFlat(centre - cast.casterFloor, cast.facing)
	local fin = beat >= 3
	local H = if fin then 16 else 10
	local mouthY = H * 0.5 + 0.4
	local mouth = centre + UP * mouthY
	local coreCol = if cast.empowered then Color3.new(1, 1, 1) else pal.core
	local jA, jB = newJaw(cast, H, coreCol), newJaw(cast, H, coreCol)
	-- the cold streak: muzzle to target during the travel
	local streak = acquire(cast, "StreakSheaf", { material = NEON, color = pal.saturated:Lerp(pal.core, 0.4), size = Vector3.new(2.4, 1.2, 10) })
	element(cast, function(t)
		local u = lin(t, r - 0.02, c + 0.02)
		local alpha = ramp(t, r - 0.04, r) * (1 - ramp(t, c, c + 0.1))
		local s0 = cast.socket()
		local p = s0:Lerp(mouth, outQuad(u))
		local dir = (mouth - s0).Magnitude > 0.5 and (mouth - s0).Unit or d
		show(streak, CFrame.lookAt(p, p + dir), alpha)
		return t < c + 0.12
	end)
	local open = H * (if fin then 0.55 else 0.42)
	element(cast, function(t)
		local appear = ramp(t, r - 0.06, r + 0.02)
		local shut = outQuad(lin(t, r, c)) -- jaws close exactly on the first damaging frame
		local fade = if fin then 1 - ramp(t, c + 0.06, c + 0.16) else 1 - ramp(t, c + 0.08, tU - 0.02)
		local alpha = appear * fade
		local gap = open * (1 - shut) + 0.15
		local bite = 1 + 0.06 * math.sin(clamp((t - c) / 0.12, 0, 1) * math.pi) -- a little overbite shudder
		if beat == 2 then
			-- side to side: chords stand vertical, the jaws come in from the left and the right
			local side = right(d)
			placeJaw(jA, mouth, UP, -side, gap * bite, d, alpha)
			placeJaw(jB, mouth, UP, side, gap * bite, d, alpha)
		else
			local drop = if fin then (1 - shut) * 3 else 0 -- the finisher's upper jaw slams down from higher
			placeJaw(jA, mouth + UP * drop, right(d), UP, gap * bite, d, alpha)
			placeJaw(jB, mouth, right(d), -UP, gap * bite * (if fin then 0.6 else 1), d, alpha)
		end
		return t < tU
	end)
	-- contact: a frost ring across the target disc, a white snap, a ground glint
	local ring = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated:Lerp(pal.core, 0.5), size = Vector3.new(4, 0.4, 4) })
	local shade = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.25, 4) })
	element(cast, function(t)
		local g = outQuad(lin(t, c, c + 0.14))
		local size = 4 + (radius * 2 * 0.9 - 4) * g
		if ring then
			ring:SetSize(Vector3.new(size, 0.4, size))
		end
		if shade then
			shade:SetSize(Vector3.new(size * 1.02, 0.25, size * 1.02))
		end
		local alpha = (if t >= c then 1 else 0) * (1 - ramp(t, c + 0.08, tU))
		show(ring, CFrame.new(centre + UP * 0.12), alpha)
		show(shade, CFrame.new(centre + UP * 0.06), alpha * 0.6)
		return t < tU
	end)
	at(cast, r - 0.01, function()
		burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = if fin then 8 else 5, color = { emissive = pal.saturated } })
	end)
	at(cast, c, function()
		burst(cast, "Impact", "ImpactFlash", { at = mouth, size = if fin then 14 else 10, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, LIB, "FreezeBurst", { at = centre, size = (if fin then 22 else 16) * 1.23, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	if fin then
		-- the jaws fuse into a crystal: opaque glacier ice, a white-hot inner spike in front, a slate shell behind
		local cx = acquire(cast, "SpikeCluster", { material = ICE, color = pal.saturated, size = Vector3.new(0.82439, 1, 0.61883) * 18 })
		local core = acquire(cast, "SpikeSingle", { material = NEON, color = coreCol, size = Vector3.new(0.14128, 1, 0.16314) * 15 * Vector3.new(2, 1, 2) })
		local shell = acquire(cast, "SpikeCluster", { material = PLASTIC, color = pal.dark, size = Vector3.new(0.82439, 1, 0.61883) * 19 })
		local breakAt = tU - 0.16
		element(cast, function(t)
			local rise = outBack(lin(t, c + 0.02, c + 0.14))
			local alpha = ramp(t, c, c + 0.04) * (1 - ramp(t, breakAt, breakAt + 0.08))
			local base = centre - UP * 0.4
			local s = math.max(0.05, rise)
			if cx then
				cx:SetSize(Vector3.new(0.82439, 1, 0.61883) * 18 * s)
			end
			if shell then
				shell:SetSize(Vector3.new(0.82439, 1, 0.61883) * 19 * s)
			end
			if core then
				core:SetSize(Vector3.new(0.14128, 1, 0.16314) * 15 * s * Vector3.new(2, 1, 2))
			end
			local face = CFrame.lookAt(base, base + d)
			show(cx, face, alpha)
			show(shell, face + d * 0.6 + right(d) * 1.6, alpha * 0.95)
			show(core, face - d * 1.6 + UP * 0.2, alpha)
			return t < tU
		end)
		at(cast, breakAt, function()
			burst(cast, LIB, "IceShatter", { at = centre + UP * 6, size = 40, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	end
end

-- E "Glacier veil": the curtain (a white-hot leading edge, opaque glacier-blue icicle columns hanging from a frosted top
-- bar, a slate sheet behind) drops 40 studs onto the disc's centre line during the travel and lands on the first damaging
-- frame with a frost flood across the whole disc; then it slides through the far half like a blade (columns trimmed to the
-- disc) and breaks upward, leaving a frost sheet. VeilSpray Niagara rides its foot; the Director adds the heavy stack.
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local centre = fp.origin or cast.casterFloor
	local R = fp.radius or 22
	local d = unitFlat(centre - cast.casterFloor, cast.facing)
	local side = right(d)
	local HEIGHT = 28
	local cols = {}
	local n = if reduced then 9 else 15
	local span = R * 2 * 0.96
	for i = 1, n do
		local s = (i - (n + 1) / 2) / ((n - 1) / 2) -- -1..1 across
		local len = HEIGHT * (0.78 + 0.22 * (0.5 + 0.5 * math.cos(i * 2.3))) -- ragged icicle lengths 22-28
		local wide = span / n * 1.25
		table.insert(cols, {
			s = s, len = len, wide = wide,
			body = acquire(cast, "SpikeSingle", { material = PLASTIC, color = if i % 2 == 0 then pal.dark:Lerp(pal.saturated, 0.35) else pal.saturated, size = Vector3.new(wide, len, wide * 0.55) }),
			core = (not reduced or i % 2 == 1) and acquire(cast, "SpikeSingle", { material = NEON, color = pal.core, size = Vector3.new(wide * 0.3, len * 0.92, wide * 0.2) }) or nil,
		})
	end
	-- Retrofit G06: the curtain's sheets are GlassPanes (slate in SmoothPlastic; the ice glaze Neon, since Ice on a thin
	-- pane draws hollow outlines), the leading edge and the top bar Neon BeamCylinders. The foot stays floor art.
	local sheet = ownKit(cast, "block", "GlassPane", "Z")
	if sheet then
		sheet.Material, sheet.Color = PLASTIC, pal.dark
	end
	local glaze = ownKit(cast, "block", "GlassPane", "Z")
	if glaze then
		glaze.Material, glaze.Color = if typeof(glaze) == "Instance" then ICE else NEON, pal.saturated:Lerp(pal.core, 0.25)
	end
	local edge = ownKit(cast, "block", "BeamCylinder")
	if edge then
		edge.Material, edge.Color = NEON, if cast.empowered then Color3.new(1, 1, 1) else pal.core
	end
	local foot = ownPart(cast, "block")
	if foot then
		foot.Material, foot.Color = PLASTIC, pal.dark
	end
	local bar = ownKit(cast, "block", "BeamCylinder")
	if bar then
		bar.Material, bar.Color = NEON, pal.saturated:Lerp(pal.core, 0.6)
	end
	local slideEnd = c + 0.55
	local breakAt = tU - 0.55
	-- curtain position along d from the disc centre: falls at s = 0, slides to 0.82 R, then breaks
	local function slideOf(t)
		return R * 0.82 * outQuad(lin(t, c + 0.04, slideEnd))
	end
	element(cast, function(t)
		local fall = outQuad(lin(t, r, c))
		local lift = (1 - fall) * 40 + ramp(t, breakAt, tU) * 10
		local alpha = ramp(t, r - 0.12, r + 0.02) * (1 - ramp(t, breakAt + 0.05, tU - 0.05))
		local s = slideOf(t)
		local line = centre + d * s
		local chordHalf = math.sqrt(math.max(0, R * R - s * s)) * 1.02
		for _, col in cols do
			local x = col.s * span * 0.5
			local inside = math.abs(x) <= chordHalf
			local a = if inside then alpha else 0
			local colFoot = floorAt(cast, line + side * x)
			local topY = colFoot.Y + col.len + lift
			local mid = Vector3.new(colFoot.X, topY, colFoot.Z)
			-- an icicle hangs from the bar: spike pointing down (its +Y toward -UP), base at the bar
			show(col.body, upFrame(mid, -UP, d), a)
			show(col.core, upFrame(mid - d * (col.wide * 0.32), -UP, d), a)
		end
		local w = chordHalf * 2
		local groundY = centre.Y
		if sheet then
			sheet.Size = Vector3.new(math.max(0.2, w * 0.96), HEIGHT * 0.9, 0.4)
			sheet.CFrame = CFrame.lookAt(line + UP * (HEIGHT * 0.45 + lift) + d * 1.2, line + UP * (HEIGHT * 0.45 + lift) + d * 2.2)
			sheet.Transparency = 1 - alpha * 0.8
		end
		if glaze then
			glaze.Size = Vector3.new(math.max(0.2, w * 0.98), HEIGHT * 0.95, 0.25)
			glaze.CFrame = CFrame.lookAt(line + UP * (HEIGHT * 0.48 + lift) + d * 0.5, line + UP * (HEIGHT * 0.48 + lift) + d * 1.5)
			glaze.Transparency = 1 - alpha * (if typeof(glaze) == "Instance" then 0.6 else 0.36) -- a Neon pane at the ice's opacity reads solid white (L03): x 0.6
		end
		if edge then
			edge.Size = Vector3.new(math.max(0.2, w), 0.7, 0.9)
			edge.CFrame = CFrame.lookAt(Vector3.new(line.X, groundY + 0.35 + lift, line.Z) - d * 0.3, Vector3.new(line.X, groundY + 0.35 + lift, line.Z) + d)
			edge.Transparency = 1 - alpha
		end
		if foot then
			foot.Size = Vector3.new(math.max(0.2, w * 0.9), 0.2, 4)
			local fp0 = Vector3.new(line.X, groundY + 0.1, line.Z) - d * 2.2
			foot.CFrame = CFrame.lookAt(fp0, fp0 + d)
			foot.Transparency = 1 - alpha * 0.55 * ramp(t, c - 0.02, c)
		end
		if bar then
			bar.Size = Vector3.new(math.max(0.2, w * 1.0), 1.4, 1.6)
			bar.CFrame = CFrame.lookAt(line + UP * (HEIGHT + lift + 0.4), line + UP * (HEIGHT + lift + 0.4) + d)
			bar.Transparency = 1 - alpha
		end
		return t < tU
	end)
	-- the frost flood on the first damaging frame (law 10: the whole disc reads hit), then the frost sheet left behind
	local flood = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated:Lerp(pal.core, 0.45), size = Vector3.new(4, 0.5, 4) })
	local frost = ownPart(cast, "cyl")
	if frost then
		frost.Material, frost.Color = ICE, pal.saturated:Lerp(pal.core, 0.3)
	end
	local crack = acquire(cast, "CrackPlane", { material = NEON, color = pal.core, size = Vector3.new(R * 1.32, R * 1.32 * 0.969, 0.3) })
	element(cast, function(t)
		local g = outQuad(lin(t, c, c + 0.12))
		local sz = 4 + (R * 2 * 0.95 - 4) * g
		if flood then
			flood:SetSize(Vector3.new(sz, 0.5, sz))
		end
		show(flood, CFrame.new(centre + UP * 0.15), (if t >= c then 1 else 0) * (1 - ramp(t, c + 0.06, c + 0.3)))
		if frost then
			local fa = ramp(t, c, c + 0.08) * (1 - ramp(t, tU - 0.5, tU))
			frost.Size = Vector3.new(0.3, R * 2 * 0.94 * g, R * 2 * 0.94 * g)
			frost.CFrame = CFrame.new(centre + UP * 0.08) * CFrame.Angles(0, 0, rad(90))
			frost.Transparency = 1 - fa * 0.4
		end
		show(crack, CFrame.new(centre + UP * 0.2) * CFrame.Angles(rad(-90), 0, 0), ramp(t, c + 0.02, c + 0.1) * (1 - ramp(t, c + 0.6, tU)) * 0.55)
		return t < tU
	end)
	local light
	at(cast, r, function()
		local _, l = lamp(cast, pal.saturated:Lerp(pal.core, 0.4), 60)
		light = l
		if light then
			light.Parent.CFrame = CFrame.new(centre + UP * 16)
		end
	end)
	element(cast, function(t)
		if light then
			light.Brightness = 4 * ramp(t, r, c) * (1 - ramp(t, c + 0.3, tU))
		end
		return t < tU
	end)
	-- Niagara: the foot spray on landing, then along the slide; glitter falling off the top; the break.
	at(cast, c, function()
		local s = 0
		local chordHalf = R * 0.95
		local count = if reduced then 3 else 5
		for i = 1, count do
			local x = ((i - 0.5) / count * 2 - 1) * chordHalf
			burst(cast, LIB, "VeilSpray", { at = floorAt(cast, centre + d * s + side * x), size = 44, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = R * 2, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = centre + UP * 2, size = 18, color = { emissive = pal.core } })
	end)
	if not reduced then
		at(cast, c + 0.3, function()
			local s = slideOf(c + 0.3)
			local chordHalf = math.sqrt(math.max(0, R * R - s * s)) * 0.8
			for i = 1, 3 do
				local x = ((i - 0.5) / 3 * 2 - 1) * chordHalf
				burst(cast, LIB, "VeilSpray", { at = floorAt(cast, centre + d * s + side * x), size = 37, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end)
	end
	at(cast, breakAt + 0.05, function()
		local s = slideOf(breakAt)
		for i = 1, (if reduced then 2 else 4) do
			local x = ((i - 0.5) / (if reduced then 2 else 4) * 2 - 1) * R * 0.45
			burst(cast, LIB, "IceShatter", { at = centre + d * s + side * x + UP * 18, size = 44, color = { emissive = pal.saturated, dark = pal.dark } })
		end
	end)
	at(cast, r - 0.12, function()
		burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = 8, color = { emissive = pal.saturated } })
	end)
end

-- F "Cold sink": a reverse beam. During the inhale the lane's far end glimmers; at release the heat is pulled out of the
-- lane as arching orange streams (lead review: no end-on read down the view axis): from the damage front, which sweeps
-- from the far end to the mouth on the server clock, three streams rise 12-15 studs and bow over into the fox's mouth, hot
-- streak sheaves running along them, a source plume standing at the front. Behind the front the lane turns white (a frost
-- sheet with rime spikes) and the arches shorten, so the orange is drained into the mouth; a gulp flash ends it. The mouth
-- funnel tilts up toward the falling streams, off the view axis.
function M.F(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local far = fp.origin or (cast.casterFloor + cast.facing * 70)
	local d = fp.direction or -cast.facing -- toward the caster
	local L = fp.length or 70
	local W = fp.width or 20
	local part = cast.parts[1]
	local dur = (part and part.sweep and part.sweep.duration) or 0.5
	local sweepEnd = c + dur
	local side = right(d)
	local HOT = Color3.fromRGB(255, 92, 20)
	local function frontAt(t)
		return L * lin(t, c, sweepEnd)
	end
	-- the arches: Beams on own anchor parts (a Beam needs attachments), plus the Niagara-baked strip on the same pair
	local arches = {}
	for i, x in (if reduced then { -0.22, 0.22 } else { -0.32, -0.12, 0.08, 0.28 }) do
		local p0, p1 = ownPart(cast, "block"), ownPart(cast, "block")
		if p0 and p1 then
			p0.Transparency, p1.Transparency = 1, 1
			p0.Size, p1.Size = Vector3.new(0.2, 0.2, 0.2), Vector3.new(0.2, 0.2, 0.2)
			local a0 = p0:FindFirstChild("S09A") or Instance.new("Attachment")
			a0.Name = "S09A"
			a0.Parent = p0
			local a1 = p1:FindFirstChild("S09A") or Instance.new("Attachment")
			a1.Name = "S09A"
			a1.Parent = p1
			local beam = p0:FindFirstChild("S09Arch") or Instance.new("Beam")
			beam.Name = "S09Arch"
			beam.Attachment0, beam.Attachment1 = a0, a1
			beam.FaceCamera = true
			beam.LightEmission, beam.LightInfluence = 0.8, 0
			beam.Segments = 24
			beam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, HOT), ColorSequenceKeypoint.new(0.7, pal.accent), ColorSequenceKeypoint.new(1, EMBER) })
			beam.Enabled = true
			beam.Parent = p0
			local core = p1:FindFirstChild("S09ArchCore") or Instance.new("Beam")
			core.Name = "S09ArchCore"
			core.Attachment0, core.Attachment1 = a0, a1
			core.FaceCamera = true
			core.LightEmission, core.LightInfluence = 1, 0
			core.Segments = 24
			core.Color = ColorSequence.new(Color3.fromRGB(255, 248, 232))
			core.Enabled = true
			core.Parent = p1
			local strip
			if not reduced then
				local ok, h = pcall(Flip.Beam, "Energy", "BeamStrip", a0, a1, { width = 5, textureSpeed = -2.6, color = { emissive = pal.accent, core = EMBER }, castId = cast.id, quality = qualityOf(cast) })
				strip = if ok then h else nil
			end
			table.insert(arches, { x = x, p0 = p0, p1 = p1, beam = beam, core = core, strip = strip, lift = 11 + 4 * ((i * 0.618) % 1), lead = ((i - 1) % 2) * 0.35 })
		end
	end
	local streaks = {}
	for i = 1, (if reduced then 4 else 9) do
		table.insert(streaks, { h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 3 == 0 then EMBER else HOT, size = Vector3.new(3.4, 1.8, 7) }), off = i / (if reduced then 4 else 9), arch = (i - 1) % math.max(1, #arches) + 1 })
	end
	local plume = acquire(cast, "PillarColumn", { material = NEON, color = HOT, size = Vector3.new(0.48226 * 9, 14, 0.48226 * 9) })
	local plumeDark = acquire(cast, "PillarColumn", { material = PLASTIC, color = pal.dark, transparency = 0.35, size = Vector3.new(0.48226 * 10.5, 14.5, 0.48226 * 10.5) })
	local funnel = acquire(cast, "FunnelTornado", { material = NEON, color = HOT, transparency = 0.2, size = Vector3.new(0.99237, 0.92103, 1) * 4.6 })
	local funnelDark = acquire(cast, "FunnelTornado", { material = PLASTIC, color = pal.dark, transparency = 0.45, size = Vector3.new(0.99237, 0.92103, 1) * 5.1 })
	local function archPoints(a, t)
		local mouth = cast.socket()
		local f = frontAt(t)
		local remaining = math.max(0, L - f)
		local src = far + d * (f + remaining * a.lead) + side * (a.x * W)
		local lenNow = math.max(1, flat(mouth - src).Magnitude)
		local lift = a.lift * clamp(lenNow / 20, 0.25, 1)
		return src, mouth, lift
	end
	element(cast, function(t)
		local alpha = ramp(t, r - 0.03, r + 0.04) * (1 - ramp(t, sweepEnd - 0.06, sweepEnd + 0.08))
		for _, a in arches do
			local src, mouth, lift = archPoints(a, t)
			local toMouth = unitFlat(mouth - src, d)
			-- X axes up at the source and down into the mouth: the cubic bows up between them by `lift`
			a.p0.CFrame = CFrame.fromMatrix(src + UP * 0.5, UP, toMouth)
			a.p1.CFrame = CFrame.fromMatrix(mouth, -UP, toMouth)
			a.beam.CurveSize0, a.beam.CurveSize1 = lift * 1.3, lift * 0.9
			a.core.CurveSize0, a.core.CurveSize1 = lift * 1.3, lift * 0.9
			local f = warnFactor(src)
			a.beam.Width0, a.beam.Width1 = 7.5, 2.2
			a.core.Width0, a.core.Width1 = 2.8, 1.0
			a.beam.Transparency = NumberSequence.new(1 - alpha * 0.92 * f)
			a.core.Transparency = NumberSequence.new(1 - alpha * f)
			a.beam.Enabled, a.core.Enabled = alpha > 0.01, alpha > 0.01
		end
		for _, s in streaks do
			local a = arches[s.arch]
			if a then
				local src, mouth, lift = archPoints(a, t)
				local c0 = src + UP * (lift * 1.3)
				local c1 = mouth + UP * (lift * 0.9)
				local u = (s.off + t * 2.2) % 1
				local p = bezier(src, c0, c1, mouth, u)
				local q = bezier(src, c0, c1, mouth, math.min(1, u + 0.04))
				local tan = (q - p).Magnitude > 1e-3 and (q - p).Unit or d
				show(s.h, CFrame.lookAt(p, p + tan), alpha * ramp(u, 0, 0.08) * (1 - ramp(u, 0.9, 1)))
			else
				show(s.h, PARK, 0)
			end
		end
		local srcFloor = far + d * frontAt(t)
		local fade = 1 - 0.4 * lin(t, c, sweepEnd)
		show(plume, CFrame.new(srcFloor) * CFrame.Angles(0, t * 6, 0), alpha * fade)
		show(plumeDark, CFrame.new(srcFloor - d * 0.6) * CFrame.Angles(0, -t * 3, 0), alpha * 0.6 * fade)
		-- the mouth funnel opens up and back along the falling streams (55 degrees off the floor, off the view axis)
		local mouth = cast.socket()
		local up = (UP * 0.82 + (-d) * 0.57).Unit
		local fcf = upFrame(mouth, up, d)
		show(funnel, fcf * CFrame.Angles(0, -t * 10, 0), alpha * 0.85)
		show(funnelDark, fcf * CFrame.Angles(0, t * 4, 0), alpha * 0.55)
		return t < sweepEnd + 0.1
	end)
	-- the whitening lane behind the front, with rime spikes and an edge line
	local sheetH = acquire(cast, "ShockDisc", { material = NEON, color = pal.core, size = Vector3.new(4, 0.3, 4) })
	local sheet = ownPart(cast, "block")
	if sheet then
		sheet.Material, sheet.Color = NEON, pal.core
	end
	local frontLine = ownKit(cast, "block", "GlassPane", "Z")
	if frontLine then
		frontLine.Material, frontLine.Color = NEON, Color3.new(1, 1, 1)
	end
	local rimes = {}
	for i = 1, (if reduced then 6 else 14) do
		local u = (i - 0.5) / (if reduced then 6 else 14)
		local x = ((i * 0.618) % 1 * 2 - 1) * W * 0.38
		table.insert(rimes, { u = u, x = x, h = 4 + 4 * ((i * 0.37) % 1), spike = acquire(cast, "SpikeSingle", { material = PLASTIC, color = pal.dark:Lerp(pal.saturated, 0.4), size = Vector3.new(0.14128, 1, 0.16314) * 6 * Vector3.new(2.2, 1, 2.2) }) })
	end
	element(cast, function(t)
		local f = frontAt(t)
		local alpha = ramp(t, c - 0.02, c + 0.04) * (1 - ramp(t, tU - 0.3, tU))
		if sheet then
			local len = math.max(0.2, f)
			sheet.Size = Vector3.new(W * 0.95, 0.4, len)
			local mid = far + d * (len * 0.5) + UP * 0.12
			sheet.CFrame = CFrame.lookAt(mid, mid + d)
			sheet.Transparency = 1 - alpha * 0.95
		end
		if frontLine then
			frontLine.Size = Vector3.new(W * 0.92, 5, 1.6)
			local p = far + d * f + UP * 2.5
			frontLine.CFrame = CFrame.lookAt(p, p + d)
			frontLine.Transparency = 1 - alpha * (1 - ramp(t, sweepEnd, sweepEnd + 0.15))
		end
		if sheetH then
			sheetH:SetSize(Vector3.new(W * 0.8, 0.3, W * 0.8))
		end
		show(sheetH, CFrame.new(far + d * (W * 0.42) + UP * 0.15), alpha * (1 - ramp(t, c + 0.1, c + 0.4)))
		for _, rm in rimes do
			local tp = c + rm.u * dur
			local grow = outBack(lin(t, tp, tp + 0.12))
			local a = (if t >= tp then 1 else 0) * alpha
			if rm.spike then
				rm.spike:SetSize(Vector3.new(0.14128, 1, 0.16314) * rm.h * math.max(0.05, grow) * Vector3.new(2.2, 1, 2.2))
			end
			local p = floorAt(cast, far + d * (rm.u * L) + side * rm.x)
			show(rm.spike, upFrame(p - UP * 0.3, (UP + side * (rm.x / W) * 0.5).Unit, d), a)
		end
		return t < tU
	end)
	at(cast, w + 0.05, function()
		burst(cast, "Energy", "EnergyMotes", { at = cast.socket(), size = 8, color = { emissive = pal.saturated } })
	end)
	at(cast, r - 0.01, function()
		burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = 9, color = { emissive = pal.accent } })
		burst(cast, "Energy", "MuzzleFlare", { at = far + d * 3 + UP * 6.5, size = 14, color = { emissive = pal.accent } })
		burst(cast, LIB, "HeatDrain", { at = cast.socket(), size = 20, lifetime = 0.9, color = { emissive = pal.accent, dark = pal.dark } })
	end)
	at(cast, c, function()
		burst(cast, "Energy", "Starburst", { at = far + d * 3 + UP * 7, size = 16, color = { emissive = pal.accent } })
		burst(cast, LIB, "FreezeBurst", { at = far + d * 6, size = 25, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	for k2 = 1, (if reduced then 3 else 5) do
		local tt = c + dur * (k2 / ((if reduced then 3 else 5) + 1))
		at(cast, tt, function()
			local f = frontAt(tt)
			for _, x in (if reduced then { 0 } else { -0.25, 0.25 }) do
				burst(cast, LIB, "FreezeBurst", { at = floorAt(cast, far + d * f + side * (x * W)), size = 22, color = { emissive = pal.core, dark = pal.dark } })
			end
		end)
	end
	at(cast, sweepEnd, function()
		burst(cast, "Energy", "Starburst", { at = cast.socket(), size = 10, color = { emissive = EMBER } })
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = 8, color = { emissive = pal.core, dark = pal.dark } })
	end)
	at(cast, sweepEnd + 0.12, function()
		for _, a in arches do
			a.beam.Enabled, a.core.Enabled = false, false
			if a.strip then
				pcall(Flip.Stop, a.strip)
			end
		end
	end)
	local light
	at(cast, r, function()
		local _, l = lamp(cast, pal.accent, 22)
		light = l
	end)
	element(cast, function(t)
		if light then
			light.Parent.CFrame = CFrame.new(cast.socket() + UP)
			light.Brightness = 1.2 * ramp(t, r, r + 0.05) * (1 - ramp(t, sweepEnd, sweepEnd + 0.25))
		end
		return t < tU
	end)
end

-- R "White breath": a rolling crest of frost fog sweeps the fan on the server clock: a row of curling fog walls (slate
-- bodies, glacier-blue faces, white crests) whose height grows from 5 at the mouth to 18 at the rim (the cone), FrostFog
-- Niagara banks along the front and in its wake. Ice lace (glowing crack webs) crawls over the floor behind the front and
-- on every enemy it touches; at part 2 the lace flashes and cracks into shards.
function M.R(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local fan = (fp.parts and fp.parts[1]) or fp
	local origin = fan.origin or cast.casterFloor
	local d = fan.direction or cast.facing
	local RAD = fan.radius or 32
	local half = (fan.angle or 140) * 0.5
	local p1 = cast.parts[1]
	local p2 = cast.parts[2]
	local dur = (p1 and p1.sweep and p1.sweep.duration) or 0.5
	local sweepEnd = c + dur
	local crackAt = (p2 and p2.at) or (c + 0.85)
	local nSeg = if reduced then 5 else 8
	local segs = {}
	for i = 1, nSeg do
		local a = -half + (i - 0.5) / nSeg * half * 2
		table.insert(segs, {
			a = a,
			body = acquire(cast, "WaveCurl", { material = PLASTIC, color = pal.dark:Lerp(pal.saturated, 0.45), size = Vector3.new(10, 4.6, 4.8) }),
			face = acquire(cast, "WaveCurl", { material = NEON, color = pal.core:Lerp(pal.saturated, 0.4), size = Vector3.new(9.4, 4.4, 4.5) }),
			crest = acquire(cast, "CrescentThin", { material = NEON, color = Color3.new(1, 1, 1), size = Vector3.new(9, 0.5, 3.9) }),
		})
	end
	local function frontR(t)
		return 3 + (RAD * 0.95 - 3) * outQuad(lin(t, c - 0.03, sweepEnd))
	end
	element(cast, function(t)
		local alpha = ramp(t, r - 0.04, r + 0.03) * (1 - ramp(t, sweepEnd + 0.1, crackAt + 0.25))
		local fr = frontR(t)
		local height = 5 + 13 * (fr / RAD)
		local arcLen = rad(half * 2) * fr / nSeg
		local width = math.max(2, arcLen * 1.15)
		for _, s in segs do
			local dir = turnY(d, s.a)
			local p = floorAt(cast, origin + dir * fr)
			local roll = math.sin(t * 9 + s.a) * 0.08
			-- WaveCurl: wall along X curling toward -Z, pivot at the floor under its back: -Z points outward (dir)
			local cf = CFrame.lookAt(p, p + dir) * CFrame.Angles(roll, 0, 0)
			local sy = height / 0.4617
			if s.body then
				s.body:SetSize(Vector3.new(width * 1.05, height, height / 0.4617 * 0.47711 * 0.62))
			end
			if s.face then
				s.face:SetSize(Vector3.new(width, height * 0.96, height / 0.4617 * 0.47711 * 0.6))
			end
			show(s.body, cf - dir * 0.7, alpha * 0.7)
			show(s.face, cf, alpha * 0.85)
			if s.crest then
				s.crest:SetSize(Vector3.new(width * 0.95, 1.2, width * 0.95 * 0.43152))
				local top = p + UP * (height * 0.96) + dir * (height * 0.25)
				show(s.crest, CFrame.lookAt(top, top + dir), alpha)
			end
			local _ = sy
		end
		return t < crackAt + 0.3
	end)
	-- lace on the floor behind the front: crack webs that light up as the front passes, then flash and break
	local laces = {}
	for i = 1, (if reduced then 4 else 8) do
		local a = -half * 0.85 + ((i * 0.618) % 1) * half * 1.7
		local dist = RAD * (0.3 + 0.6 * ((i * 0.37) % 1))
		table.insert(laces, { a = a, dist = dist, h = acquire(cast, "CrackPlane", { material = NEON, color = pal.core:Lerp(pal.saturated, 0.3), size = Vector3.new(9, 9 * 0.969, 0.2) }) })
	end
	element(cast, function(t)
		local fr = frontR(t)
		for _, l in laces do
			local reached = fr >= l.dist
			local crawl = if reached then outQuad(lin(t, c + (l.dist / RAD) * dur, c + (l.dist / RAD) * dur + 0.25)) else 0
			local flash = ramp(t, crackAt - 0.04, crackAt) * (1 - ramp(t, crackAt + 0.04, crackAt + 0.3))
			local alpha = crawl * (1 - ramp(t, crackAt + 0.05, crackAt + 0.35)) * (0.75 + 0.25 * flash)
			if l.h then
				local s = 4 + 7 * crawl
				l.h:SetSize(Vector3.new(s, s * 0.969, 0.2))
				l.h:SetColor(pal.core:Lerp(pal.saturated, 0.3 * (1 - flash)))
			end
			local p = floorAt(cast, origin + turnY(d, l.a) * l.dist) + UP * 0.15
			show(l.h, CFrame.new(p) * CFrame.Angles(rad(-90), rad(l.a * 3), 0), alpha)
		end
		return t < tU
	end)
	-- Niagara: the fog banks on the front and in its wake, breath at the mouth, the crack bursts
	at(cast, r - 0.02, function()
		burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = 8, color = { emissive = pal.core } })
	end)
	local stepsFog = if reduced then 2 else 4
	for i = 0, stepsFog - 1 do
		local tt = c + dur * (i / stepsFog)
		at(cast, tt, function()
			local fr = frontR(tt + 0.05)
			for j = 1, (if reduced then 2 else 3) do
				local a = -half * 0.7 + (j - 1) / math.max(1, (if reduced then 1 else 2)) * half * 1.4
				burst(cast, LIB, "FrostFog", { at = floorAt(cast, origin + turnY(d, a) * fr), size = (22 + 10 * (fr / RAD)) * 1.38, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end)
	end
	at(cast, crackAt, function()
		for i, l in laces do
			if i % (if reduced then 2 else 1) == 0 or reduced == false then
				burst(cast, LIB, "IceShatter", { at = floorAt(cast, origin + turnY(d, l.a) * l.dist) + UP * 1.5, size = 22, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end
		burst(cast, "Impact", "ShockRingGround", { at = origin + d * (RAD * 0.55), size = RAD * 1.3, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
end

-- Q "Heat eclipse": the wind-up drains colour from the world (one client grade, extended by a second cast) while hundreds
-- of orange threads (streak sheaves streaming in from the disc rim, HeatDrain Niagara round the fox) pour into the caster
-- and its fur glows like an ember. At release it howls: a flash-freeze ring races out on the server sweep, and behind it a
-- crown of opaque faceted ice spires (glacier-blue ice, white-hot edge, slate shell) erupts, tallest (50) at the rim,
-- leaving the camera's cone open. Threads keep feeding the ember through the held crown. At part 2 the crown shatters
-- from the centre outward; the colour returns through the tail.
local grade = { level = 0, cc = nil, holders = {} }

local function gradeTarget()
	local best = 0
	for _, f in grade.holders do
		local ok, v = pcall(f)
		if ok and type(v) == "number" then
			best = math.max(best, v)
		end
	end
	return best
end

local function stepGrade()
	local target = gradeTarget()
	grade.level = target
	if target <= 0.001 and next(grade.holders) == nil then
		if grade.cc then
			grade.cc.Enabled = false
		end
		return
	end
	if not grade.cc or not grade.cc.Parent then
		local cc = Lighting:FindFirstChild("S09HeatEclipse")
		if not cc then
			cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "S09HeatEclipse"
			cc.Parent = Lighting
		end
		grade.cc = cc
	end
	local v = grade.level
	grade.cc.Enabled = v > 0.001
	grade.cc.Saturation = -0.3 * v
	grade.cc.Contrast = 0.12 * v
	grade.cc.Brightness = -0.04 * v
	grade.cc.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(222, 228, 240), v)
end

local function spireRows(R)
	return {
		{ r = R * 0.32, h = 24, n = 6, phase = 0.4 },
		{ r = R * 0.6, h = 36, n = 8, phase = 0.1 },
		{ r = R * 0.88, h = 50, n = 10, phase = 0.25 },
	}
end

function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local disc = (fp.parts and fp.parts[1]) or fp
	local centre = disc.origin or cast.casterFloor
	local R = disc.radius or 30
	local d = cast.facing
	local p1 = cast.parts[1]
	local p2 = cast.parts[2]
	local ringDur = (p1 and p1.sweep and p1.sweep.duration) or 0.4
	local shatter = (p2 and p2.at) or (c + 1.5)
	local function ringR(t)
		return R * outQuad(lin(t, c, c + ringDur))
	end
	-- the drained world (one client grade, max over live Qs; owner manual casts only)
	if cast.casterKind == "avatar" and localPlayer and cast.userId == localPlayer.UserId then
		grade.holders[cast.id] = function()
			local t = clockOf(cast)
			if cast.ended then
				return 0
			end
			return ramp(t, w + 0.1, r - 0.1) * (1 - ramp(t, shatter + 0.15, tU - 0.1))
		end
	end
	-- ember fur: a Highlight on the fox model and an orange lamp at the socket
	local model = cast.model
	if model and model.Parent then
		local hl = Instance.new("Highlight")
		hl.Name = "S09Ember"
		hl.FillColor = pal.accent
		hl.OutlineColor = EMBER
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = 1
		hl.OutlineTransparency = 1
		hl.Adornee = model
		hl.Parent = model
		cast.ember = hl
		element(cast, function(t)
			local glow = ramp(t, w + 0.2, r) * (1 - ramp(t, shatter + 0.2, tU - 0.2))
			local flick = 0.06 * math.sin(t * 23)
			hl.FillTransparency = 1 - (0.62 + flick) * glow
			hl.OutlineTransparency = 1 - 0.9 * glow
			return t < tU
		end)
	end
	local lampPart, light = lamp(cast, pal.accent, 45)
	element(cast, function(t)
		if light then
			lampPart.CFrame = CFrame.new(cast.socket() + UP * 1.5)
			light.Brightness = 5 * ramp(t, w + 0.2, r) * (1 - ramp(t, shatter, shatter + 0.4))
		end
		return t < tU
	end)
	-- the threads: streak sheaves pouring in from the rim to the socket (each sheaf is nine threads), dense in the wind-up
	-- and thinner through the held crown
	local sheaves = {}
	for i = 1, (if reduced then 6 else 18) do
		table.insert(sheaves, { h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 4 == 0 then EMBER else Color3.fromRGB(255, 84, 12), size = Vector3.new(5.5, 2.8, 18) }),
			a = (i * 137.5) % 360, off = (i * 0.618) % 1, y = 1 + (i % 5) * 1.6, spd = 0.55 + (i % 3) * 0.12 })
	end
	element(cast, function(t)
		local dense = ramp(t, w, w + 0.4) * (1 - ramp(t, shatter - 0.05, shatter + 0.1))
		local held = dense
		local target = cast.socket()
		for idx, s in sheaves do
			local on = math.max(dense, held * (if idx % 3 == 0 then 0.6 else 1))
			local u = (s.off + t * s.spd) % 1
			local dir = turnY(Vector3.zAxis, s.a)
			local start = Vector3.new(centre.X, centre.Y + s.y, centre.Z) + dir * (R * 1.05)
			local p = start:Lerp(target, u * 0.82) -- threads stream in from the rim and vanish into the ember before the socket
			local v = (target - start)
			local alpha = on * ramp(u, 0, 0.1) * (1 - ramp(u, 0.62, 0.85))
			if v.Magnitude > 0.5 then
				show(s.h, CFrame.lookAt(p, p + v.Unit), alpha)
			else
				show(s.h, PARK, 0)
			end
		end
		return t < tU
	end)
	at(cast, w + 0.05, function()
		burst(cast, LIB, "HeatDrain", { at = cast.socket(), size = 38, lifetime = (r - w) - 0.05, color = { emissive = pal.accent, dark = pal.dark } })
	end)
	at(cast, w + 0.7, function()
		burst(cast, LIB, "HeatDrain", { at = cast.socket(), size = 28, lifetime = (r - w) - 0.7, color = { emissive = pal.accent, dark = pal.dark } })
	end)
	-- release: the howl flash
	at(cast, r - 0.02, function()
		burst(cast, "Energy", "Starburst", { at = cast.socket() + UP * 1.5, size = 16, color = { emissive = EMBER } })
		burst(cast, "Energy", "RingPulse", { at = cast.socket() + UP * 2, size = 18, direction = UP, color = { emissive = pal.core } })
	end)
	-- the flash-freeze ring (white crest band over a glacier ring and a slate shadow band)
	local ringBand = acquire(cast, "RingWall", { material = NEON, color = pal.core, size = Vector3.new(4, 4 * 0.38314, 4) })
	local ringIce = acquire(cast, "ShockDisc", { material = ICE, color = pal.saturated, size = Vector3.new(4, 0.6, 4) })
	local ringShade = acquire(cast, "ShockDisc", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.3, 4) })
	element(cast, function(t)
		local rr = ringR(t)
		local alpha = (if t >= r - 0.03 then 1 else 0) * (1 - ramp(t, c + ringDur, c + ringDur + 0.35))
		local dia = math.max(6 + 10 * lin(t, r - 0.03, c), rr * 2)
		if ringBand then
			ringBand:SetSize(Vector3.new(dia, 5.5, dia))
		end
		if ringIce then
			ringIce:SetSize(Vector3.new(dia * 1.02, 0.6, dia * 1.02))
		end
		if ringShade then
			ringShade:SetSize(Vector3.new(dia * 1.06, 0.3, dia * 1.06))
		end
		show(ringBand, CFrame.new(centre) * CFrame.Angles(0, t * 4, 0), alpha)
		show(ringIce, CFrame.new(centre + UP * 0.1), alpha)
		show(ringShade, CFrame.new(centre + UP * 0.04), alpha * 0.7)
		return t < c + ringDur + 0.4
	end)
	-- rim bursts as the ring passes (Niagara FreezeBurst)
	for i = 1, (if reduced then 4 else 8) do
		local a = i * (360 / (if reduced then 4 else 8))
		local tt = c + ringDur * 0.85
		at(cast, tt, function()
			burst(cast, LIB, "FreezeBurst", { at = floorAt(cast, centre + turnY(d, a) * (R * 0.9)), size = 25, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	end
	-- the crown of spires
	local spires = {}
	for row, spec in spireRows(R) do
		local n = if reduced then math.ceil(spec.n * 0.5) else spec.n
		for i = 1, n do
			local a = (i - 1 + spec.phase) * (360 / n)
			local dir = turnY(d, a)
			local base = centre + dir * spec.r
			if not inCameraCone(cast, base, 34, 6) then
				local h = spec.h * (0.88 + 0.12 * ((i * 0.618) % 1))
				local wide = h * 0.22
				local lean = (dir * 0.16 + UP).Unit
				table.insert(spires, {
					row = row, dir = dir, base = floorAt(cast, base), h = h, wide = wide, lean = lean, r = spec.r,
					body = acquire(cast, "SpikeSingle", { material = PLASTIC, color = pal.saturated, size = Vector3.new(wide * 0.62, h * 0.97, wide * 0.55) }),
					shell = acquire(cast, "SpikeSingle", { material = PLASTIC, color = pal.dark, size = Vector3.new(wide * 1.12, h * 1.02, wide * 0.96) }),
					crack = (not reduced and row >= 2) and acquire(cast, "CrackPlane", { material = NEON, color = Color3.fromRGB(255, 84, 12), size = Vector3.new(wide * 1.1, wide * 1.1 * 0.969, 0.25) }) or nil,
					edge = acquire(cast, "SpikeSingle", { material = NEON, color = if cast.empowered then Color3.new(1, 1, 1) else pal.core, size = Vector3.new(wide * 0.4, h * 0.94, wide * 0.3) }),
				})
			end
		end
	end
	local cam = Workspace.CurrentCamera
	element(cast, function(t)
		local camPos = cam and cam.CFrame.Position or (centre - d * 30 + UP * 14)
		for _, s in spires do
			local tp = if s.row == 1 then r + 0.02 else c + ringDur * (s.r / R) -- the ring passes it (the inner row rises with the howl)
			local rise = math.max(if t >= r then 0.14 else 0, outBack(lin(t, tp, tp + 0.16)))
			local ts = shatter + 0.45 * (s.r / R) -- shatter runs centre-out
			local gone = ramp(t, ts, ts + 0.12)
			local alpha = (if t >= r then 1 else 0) * (1 - gone)
			local hNow = math.max(0.1, s.h * rise * (1 - 0.5 * gone))
			if s.body then
				s.body:SetSize(Vector3.new(s.wide * 0.62, hNow * 0.97, s.wide * 0.55))
			end
			if s.shell then
				s.shell:SetSize(Vector3.new(s.wide * 1.12, hNow * 1.02, s.wide * 0.96))
			end
			if s.edge then
				s.edge:SetSize(Vector3.new(s.wide * 0.4, hNow * 0.94, s.wide * 0.3))
			end
			local toCam = unitFlat(camPos - s.base, -d)
			local cf = upFrame(s.base - UP * 0.5, s.lean, -toCam)
			-- two-tone facets: the slate shell is the spire's shadow side and silhouette, the glacier face its lit side
			-- (toward the camera), the white-hot edge runs up the face's outer edge
			local sideV = toCam:Cross(UP).Unit
			show(s.shell, cf, alpha)
			show(s.body, cf + toCam * (s.wide * 0.28) + sideV * (s.wide * 0.16), alpha)
			show(s.edge, cf + toCam * (s.wide * 0.4) + sideV * (s.wide * 0.38), alpha)
			if s.crack then
				local cp = s.base + UP * math.min(hNow * 0.2, s.wide * 0.9) + toCam * (s.wide * 0.52)
				show(s.crack, CFrame.lookAt(cp, cp - toCam), alpha * (0.75 + 0.25 * math.sin(t * 9 + s.r)))
			end
		end
		return t < tU
	end)
	-- heat threads from the crown's base into the ember while the crown holds (Beams, a few per frame)
	for i = 1, (if reduced then 5 else 12) do
		at(cast, c + 0.2 + i * 0.09, function()
			local a = (i * 97) % 360
			spawnThread(cast, floorAt(cast, centre + turnY(d, a) * (R * 0.7)) + UP * 2, 0.8, 1)
		end)
	end
	-- the shatter: bursts centre-out, a ground frost sheet, the colour returning
	for row, spec in spireRows(R) do
		at(cast, shatter + 0.45 * (spec.r / R), function()
			local n = if reduced then 3 else spec.n
			for i = 1, n, (if reduced then 1 else 2) do
				local a = (i - 1 + spec.phase) * (360 / n)
				local p = centre + turnY(d, a) * spec.r
				burst(cast, LIB, "IceShatter", { at = p + UP * (spec.h * 0.35), size = ((18 + row * 6) * 1.33) * 1.38, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end)
	end
	at(cast, shatter, function()
		burst(cast, "Energy", "Starburst", { at = centre + UP * 6, size = 22, color = { emissive = pal.core } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = R * 2, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	local emberCol = acquire(cast, "PillarColumn", { material = NEON, color = Color3.fromRGB(255, 84, 12), transparency = 0.15, size = Vector3.new(0.48226 * 7, 9, 0.48226 * 7) })
	local emberHalo = acquire(cast, "RingWall", { material = NEON, color = EMBER, size = Vector3.new(7, 7 * 0.38314, 7) })
	local whiteCore = ownKit(cast, "ball", "SphereShell")
	if whiteCore then
		whiteCore.Material, whiteCore.Color = NEON, Color3.new(1, 1, 1)
	end
	element(cast, function(t)
		local glow = ramp(t, w + 0.3, r) * (1 - ramp(t, shatter, shatter + 0.3))
		local beat = 1 + 0.12 * math.sin(t * 14)
		local base = cast.casterFloor
		if emberCol then
			emberCol:SetSize(Vector3.new(0.48226 * 7 * beat, 9 * (0.6 + 0.4 * glow), 0.48226 * 7 * beat))
		end
		show(emberCol, CFrame.new(base) * CFrame.Angles(0, t * 5, 0), glow * 0.9)
		if emberHalo then
			emberHalo:SetSize(Vector3.new(7 * beat, 3, 7 * beat))
		end
		show(emberHalo, CFrame.new(base + UP * 0.2) * CFrame.Angles(0, -t * 3, 0), glow)
		if whiteCore then
			local howl = ramp(t, r - 0.1, r + 0.05) * (1 - ramp(t, shatter, shatter + 0.2))
			local sz = 2.6 * beat * howl + 0.01
			whiteCore.Size = Vector3.new(sz, sz, sz)
			whiteCore.CFrame = CFrame.new(cast.socket() + UP * 0.6)
			whiteCore.Transparency = 1 - howl
		end
		return t < tU
	end)
	local frost = acquire(cast, "CrackPlane", { material = NEON, color = pal.core:Lerp(pal.saturated, 0.25), size = Vector3.new(R * 1.6, R * 1.6 * 0.969, 0.3) })
	element(cast, function(t)
		local a = ramp(t, c + 0.1, c + 0.4) * (1 - ramp(t, tU - 0.8, tU)) * 0.85
		show(frost, CFrame.new(centre + UP * 0.2) * CFrame.Angles(rad(-90), 0, 0), a)
		return t < tU
	end)
end

-- ── Hook events ──────────────────────────────────────────────────────────────────────────────────
local function threadsFor(cast, list)
	cast.threaded = cast.threaded or {}
	local drawn = 0
	for _, target in list or {} do
		local id = target.enemyId or target.id
		local key = tostring(id) .. ":" .. tostring(target.beat or cast.pulseBeat or 0)
		if id and not cast.threaded[key] then
			cast.threaded[key] = true
			local p = enemyPoint(target)
			if p then
				drawn += 1
				spawnThread(cast, p, 0.75, 1)
			end
		end
	end
	return drawn
end

local function onPulse(cast, payload)
	cast.pulseBeat = payload.beat
	threadsFor(cast, payload.targets)
end

local function onResolved(cast, payload)
	if payload.hitsAlreadyShown then
		return
	end
	cast.pulseBeat = "resolved"
	threadsFor(cast, payload.hits or payload.targets)
end

local function onVerb(cast, payload)
	if payload.verb ~= "Freeze" then
		return
	end
	local pal = cast.palette
	for _, target in payload.targets or {} do
		if target.enemyId and not target.boss then
			local p = enemyPoint(target)
			if p then
				stats.freezes += 1
				burst(cast, LIB, "FreezeBurst", { at = floorAt(cast, p), size = 17, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end
	end
end

-- ── Cast lifecycle ───────────────────────────────────────────────────────────────────────────────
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
	if cast.ember then
		cast.ember:Destroy()
		cast.ember = nil
	end
	grade.holders[cast.id] = nil
	stats.active -= 1
	task.delay(0.5, function()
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
	local pal = k.palette or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = k.parts or {},
		hook = type(k.hook) == "table" and k.hook or {},
		palette = {
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(236, 246, 255),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(88, 150, 236),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(36, 48, 72),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(255, 124, 34),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
	}
	cast.empowered = type(cast.hook.empowered) == "table"
	cast.reduced = qualityOf(cast) == "Reduced"
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	local fpOrigin = fp.origin or (fp.parts and fp.parts[1] and fp.parts[1].origin)
	cast.floorY = (fpOrigin and fpOrigin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	local aimDir = fp.direction or (fp.parts and fp.parts[1] and fp.parts[1].direction)
	if k.slot == "F" and aimDir then
		aimDir = -aimDir -- the reversed lane points at the caster
	end
	cast.facing = unitFlat(aimDir or (typeof(payload.aim) == "Vector3" and (payload.aim - origin)) or -Vector3.zAxis, -Vector3.zAxis)
	cast.model = companion(cast.userId, cast.speciesId or KIT_ID)
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model.Parent and model:FindFirstChild("CastOrigin", true)
			socket = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local ok0, err0 = pcall(hookLayers, cast)
	if not ok0 then
		stats.errors += 1
		stats.lastError = tostring(err0)
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			warn("[S09] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live pet per frame: the newest active cast of that pet owns its pose.
local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if not cast.ended then
			local model = cast.model
			if model and model.Parent then
				local current = owner[model]
				if not current or cast.k.windupAt > current.k.windupAt then
					owner[model] = cast
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local fn = Perform[cast.slot]
		local rig = fn and rigOf(model)
		if rig then
			local out = {}
			fn(cast, clockOf(cast), out)
			if next(out) then
				any = true
				applyPose(rig, out)
			end
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

local function step()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
					warn("[S09] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S09] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
			if t > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if kind == "CastVerb" then
		if cast then
			onVerb(cast, payload)
		end
		return
	elseif kind == "CastPulse" then
		if cast then
			onPulse(cast, payload)
		end
		return
	end
	if kind == "CastAccepted" then
		local k = payload.abilityKit
		if type(k) == "table" and k.kitId == KIT_ID and not payload.replay then
			begin(payload)
		end
		return
	end
	if not cast then
		return
	end
	if kind == "CastResolved" then
		if payload.outcome == "canceled" then
			endCast(cast)
		else
			onResolved(cast, payload)
		end
	elseif kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = {
	"CrescentThick", "CrescentThin", "SpikeSingle", "SpikeCluster", "ShockDisc", "DiscRipple", "StreakSheaf", "ConeSpeed",
	"BeamCylinder", "PillarColumn", "FunnelTornado", "FunnelBands", "WaveCurl", "CrackPlane", "RingWall", "ShardCluster",
}

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(function(kind, payload)
		local ok, err = pcall(onEvent, kind, payload)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	-- The pet performance is written just before render, after PetController's pose (Character + 2).
	RunService:BindToRenderStep("FrostveilCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
		if next(threads) then
			local ok, err = pcall(stepThreads, serverNow())
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
		if next(grade.holders) or (grade.cc and grade.cc.Enabled) then
			local ok, err = pcall(stepGrade)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
	end)
	task.spawn(function()
		if enabled() then
			pcall(Pool.Prewarm, MESHES, 2)
		end
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when it
	-- turns on; no species re-warm).
	local list = {
		{ "Impact", "ImpactFlash" }, { "Impact", "ShockRingGround" }, { "Energy", "MuzzleFlare" }, { "Energy", "Starburst" },
		{ "Energy", "EnergyMotes" }, { "Energy", "RingPulse" },
	}
	if FV then
		for _, effect in { "VeilSpray", "FrostFog", "IceShatter", "HeatDrain", "FreezeBurst" } do
			if FV[effect] then
				table.insert(list, { LIB, effect })
			end
		end
	end
	task.spawn(function()
		pcall(Flip.Preload, list)
	end)
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, threads = 0, library = FV ~= nil, grade = grade.level }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, empowered = cast.empowered, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q })
	end
	for _ in threads do
		out.threads += 1
	end
	return out
end

-- Cost of one live re-pose (Q howl, 19 bones) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and rigOf(model)
	if not rig then
		return { error = "no S09 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.7, contactAt = 1.85, tailUntil = 5.25 }, parts = { { at = 1.85 }, { at = 3.35 } } }
	local deltas = {}
	Perform.Q(fake, 2.4, deltas)
	n = n or 200
	local t0 = os.clock()
	for _ = 1, n do
		applyPose(rig, deltas)
	end
	local each = (os.clock() - t0) / n * 1e6
	return { microsPerPet = each, fivePets = each * 5 }
end

-- Studio: command-bar and MCP code run in a separate VM. The game's copy publishes a BindableFunction on the local
-- player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("FrostveilStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FrostveilStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n)
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
