--!nonstrict
-- S14 Skyrush species hero layers (pet ability overhaul, Phase 4 batch 2). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S14.luau (Elastic body, hook Stretch). Template: S13's skinned body-plan seam, with
-- plumbing copied from batch 1's S04 (ZipjackRig).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S14". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Skyrush's own:
-- the hero shapes (M1 vane arcs and the wrap blade, E's body ribbon and silver current, F's tether loop band, R's
-- bowstring band, Q's snap sail, air blade and parted cloud line), the species Niagara layers (S14SkyrushNiagara,
-- library "Skyrush", plus the shared Impact and Energy libraries), the hold-to-stretch preview and the pet's performance.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15),
-- never on a real-time net, so the gate tool's Director holds keep their layers (batch 1, G19). Pooled geometry is
-- acquired under the castId and quality; endCast releases it. Every species part fades through
-- GroundReaction.WarningFactor each frame (law 11, law11Pass after the elements).
--
-- Hook (Stretch): abilityKit.hook.stretch = { hold, scale, from } (server op `stretch`). Every hero size multiplies by
-- `scale` (the server scaled the footprint by the same factor), and the pet's spine stretches by `hold`. While the local
-- player holds a stretch key (BatCombatController sets the player attribute StretchHold = "<slot>:<server start>"), the
-- live pet stretches and a silver tether tightens from the avatar's hand to it, before any cast exists.
--
-- Rig: SkyrushRig (skinned, BodyPlanPose profile S14, model forward -Z, L = -X). Performances are keyed by anatomical
-- channel (spine, head, foreL, ..., tail) through CHANNEL_MAP to bones with weights, so a rebuilt rig is a map edit. On
-- the live pet the deltas multiply onto profile.drives (the S13 seam: model-pivot basis, as PetController setBone).
-- Elastic stretch: each stretch bone's rest offset from its parent along the body axis (model Z) is scaled by k, written
-- as a translation through the same basis (Body→Head, the four limb roots and the tail chain).
-- E hides the live pet from release to contact on a pet cast: the pet is the ribbon. The avatar's body belongs to the
-- universal avatar cast clip: no avatar joint is posed here.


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
local Pets = Shared:WaitForChild("Pets")
local BodyPlanPose = require(Pets:WaitForChild("BodyPlanPose"))
local MeshKit = require(VfxFolder:WaitForChild("MeshKit"))

local KIT_ID = "S14"
local LIB = "Skyrush"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local SILVER = Enum.Material.SmoothPlastic -- silver bodies: lit plastic (silver Neon renders white glare)
local STEEL = Color3.fromRGB(70, 92, 136) -- steel blue between the palette silver and dark (sail facets)
local SAIL = Color3.fromRGB(168, 184, 214) -- sail silver, a step under the palette silver so it reads against a pale sky
local PARK = CFrame.new(0, -4096, 0)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Skyrush.
local SKY = nil
do
	local mine = VfxFolder:FindFirstChild("S14SkyrushNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Skyrush = Library.Skyrush or entries
			SKY = entries
		end
	end
end
Species.Library = SKY

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	errors = 0, lastError = nil, holdFrames = 0,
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
	local c = 1.9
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

-- Law 11 (lead's batch-1 finding, pattern from baseline-A S13): every frame, after the elements have posed this cast,
-- each pooled mesh and own part whose centre lies inside a live enemy warning and whose bottom is below floor + 4
-- keeps at most GroundReaction's warning opacity. Elements set the unfaded value each frame; a part its element left
-- alone gets its unfaded value back first. The column is tested no lower than the floor, because WarningFactor
-- ignores points more than 3 studs under the warning floor while a rising or sinking shape still shows its top.
-- The live pet is never faded here (it is not species effect art).
local LAW11_LOW = 6 -- wider than the probe's floor + 4, so a shape riding just above it still fades
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	return warnFactor(p)
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded = (stats.law11Faded or 0) + 1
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
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded = (stats.law11Faded or 0) + 1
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

-- ── Folder and own parts (wake streak lines, lamps) ──────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S14Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S14Fx"
		folder.Parent = Workspace
	end
	return folder
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 45 else 110
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = if shape == "ball" then Enum.PartType.Ball else Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		part.CFrame = PARK
		law11Own[part] = nil
		local light = part:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = false
		end
		local shape = part:GetAttribute("Shape") or "block"
		partFree[shape] = partFree[shape] or {}
		table.insert(partFree[shape], part)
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
		opts.outline = false -- energy reads through a deep palette haze, never a black stroke (pilot returns)
	end
	opts.cframe = opts.cframe or PARK
	-- The pool's real-time expiry is only a leak guard: endCast on the cast clock releases everything (G19).
	opts.lifetime = 120
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (SKY and SKY[effect]) then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- Place a handle with an opacity (0..1) faded by any live enemy warning at `p` (law 11).
local function show(h, cf, opacity, p)
	if not h then
		return
	end
	if opacity <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - opacity) -- law11Pass fades it inside live warnings after every element ran
	local _ = p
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

-- A vertical crescent facing along d (the camera sees its face from behind the caster): mesh X stands up, its thin
-- axis lies along d and it bulges to `side` (+1 right, -1 left). `front` is the floor point under the blade.
local function crescentFrame(front, d, height, side, lift)
	local vx = if side >= 0 then UP else -UP
	local vz = vx:Cross(d)
	local centre = front + UP * (height * 0.5 + (lift or 0.2)) - right(d) * side * (0.36 * height)
	return CFrame.fromMatrix(centre, vx, d, vz)
end


-- A part placed between two points (own blocks for ribbons, tethers and band edges).
local function between(a, b, upHint)
	local dir = b - a
	local len = dir.Magnitude
	local mid = (a + b) * 0.5
	if len < 1e-3 then
		return CFrame.new(mid), 0
	end
	local up = upHint or UP
	if math.abs(dir.Unit:Dot(up)) > 0.98 then
		up = if math.abs(dir.Unit:Dot(Vector3.xAxis)) > 0.9 then Vector3.zAxis else Vector3.xAxis
	end
	return CFrame.lookAt(mid, b, up), len
end

-- Pool handles take the mesh's pivot frame; these place a mesh by its box centre.
local function meshAt(name, centre, size)
	local ok, offset = pcall(MeshKit.PivotLocal, name, size)
	return if ok then centre * CFrame.new(offset) else centre
end

-- ── Kit stand-ins (soft-hero retrofit G05, 9 Dec) ───────────────────────────────────────────────
-- panel(cast, color, material, kit) with a kit returns a pooled kit mesh in cast.handles (law 11 and endCast cover it)
-- that setPanel fits to the same box the block had. Without the pool or MeshKit it is the old plain block.
--   pane  GlassPane, the box's thinnest axis its thickness (Neon, or lit SmoothPlastic for silver bodies and haze)
--   beam  Neon BeamCylinder along the box's long axis, a third wider (tethers, edge bars, the hold band)
local KIT_MESH = { pane = "GlassPane", beam = "BeamCylinder" }
local Stand = {}
Stand.__index = Stand

-- The box's longest axis turned onto local Y (BeamCylinder stands along Y).
local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

-- The box's thinnest axis turned onto local Z (a pane's thickness).
local function thinZ(cf, size)
	if size.Z <= size.X and size.Z <= size.Y then
		return cf, size
	elseif size.Y <= size.X then
		return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	end
	return cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
end

local function kitPanel(cast, color, material, kit)
	local name = KIT_MESH[kit]
	local ok, entry = pcall(function()
		return MeshKit.Get(name)
	end)
	if not (name and ok and entry and Pool) then
		return nil
	end
	local h = acquire(cast, name, { color = color, material = NEON, transparency = 1 })
	if not h then
		return nil
	end
	if kit == "pane" and material and material ~= NEON then
		h.Part.Material = material -- silver bodies and dark haze stay lit plastic, as the blocks were
	end
	h.Part.Color = color
	h:SetTransparency(1)
	return setmetatable({ h = h, kit = kit, name = name }, Stand)
end

local function setStand(s, cf, size, opacity, base)
	local h = s.h
	if h.released then
		return
	end
	if opacity <= 0.01 or cf == PARK then
		h:SetTransparency(1)
		return
	end
	local mcf, msize
	if s.kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	else
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(s.name, msize)))
	h:SetTransparency(1 - (1 - (base or 0)) * opacity)
end

local function panel(cast, color, material, kit)
	if kit then
		local s = kitPanel(cast, color, material, kit)
		if s then
			return s
		end
	end
	local part = ownPart(cast, "block")
	if part then
		part.Material = material or NEON
		part.Color = color
		part.CFrame = PARK
	end
	return part
end

local function setPanel(part, cf, size, opacity, base)
	if not part then
		return
	end
	if getmetatable(part) == Stand then
		setStand(part, cf, size, opacity, base)
		return
	end
	if opacity <= 0.01 then
		part.CFrame = PARK
		return
	end
	part.Size = size
	part.CFrame = cf
	part.Transparency = 1 - (1 - (base or 0)) * opacity
end

-- A vertical arch crescent across d (chord along the lane's right, bulge up, thin along d): Q's air blade.
local function archFrame(centreFloor, d, height)
	return CFrame.fromMatrix(centreFloor + UP * (height * 0.5), right(d), -d)
end

-- ── Rig: anatomical channels mapped to SkyrushRig bones ──────────────────────────────────────────
-- Performances write channels; CHANNEL_MAP spreads each channel over bones with weights (rotation and translation
-- scaled by the weight). A rebuilt rig changes only this table and STRETCH_BONES.
local CHANNEL_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	foreL = { { "FrontL", 1 } },
	foreLowerL = { { "FrontLowerL", 1 } },
	forePawL = { { "FrontPawL", 1 } },
	foreR = { { "FrontR", 1 } },
	foreLowerR = { { "FrontLowerR", 1 } },
	forePawR = { { "FrontPawR", 1 } },
	hindL = { { "HindL", 1 } },
	hindLowerL = { { "HindLowerL", 1 } },
	hindPawL = { { "HindPawL", 1 } },
	hindR = { { "HindR", 1 } },
	hindLowerR = { { "HindLowerR", 1 } },
	hindPawR = { { "HindPawR", 1 } },
	tailBase = { { "TailBase", 1 } },
	tailMid = { { "TailArc", 1 } },
	tailTip = { { "TailTip", 1 } },
	tail = { { "TailBase", 0.45 }, { "TailArc", 0.33 }, { "TailTip", 0.22 } }, -- one whip spread down the vane
}
-- Bones whose rest offset from their parent along the body axis (model Z) is scaled by the elastic stretch k.
local STRETCH_BONES = { "Head", "FrontL", "FrontR", "HindL", "HindR", "TailBase", "TailArc", "TailTip" }
-- Gain on the elastic stretch: at 1 a k of 1.5 moved the head 0.55 studs, which did not read at follower distance.
local STRETCH_GAIN = 1.8
local POSE_BONES = {
	"Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR",
	"HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip",
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones with the same model-pivot basis PetController's setBone uses, so the deltas (model space, nose along -Z, right
-- +X) compose onto whatever BodyPlanPose wrote this frame. Driven bones are multiplied; the others are written.
local function buildRig(model)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local pivot = model:GetPivot()
	local pivotInv = pivot:Inverse()
	local scale = model:GetScale()
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, bones = bones, scale = scale, axial = {} }
	for _, name in POSE_BONES do
		local bone = bones[name]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[name] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[name] == true }
		end
	end
	-- Axial rest offsets (model units at scale 1) for the stretch.
	for _, name in STRETCH_BONES do
		local bone = bones[name]
		local parent = bone and bone.Parent
		if bone and parent and parent:IsA("Bone") then
			local here = (pivotInv * restWorld(bone)).Position
			local there = (pivotInv * restWorld(parent)).Position
			rig.axial[name] = (here.Z - there.Z) / math.max(scale, 1e-3)
		end
	end
	rig.cast = bones.CastOrigin
	rig.ground = bones.GroundFX
	return rig
end

-- channels: { [channel] = CFrame (model space) }; k: elastic stretch along the body axis (1 = rest).
local function applyPose(rig, channels, k)
	local deltas = {}
	for channel, cf in channels do
		local list = CHANNEL_MAP[channel]
		if list then
			for _, pair in list do
				local name, w = pair[1], pair[2]
				local d = if w >= 0.999 then cf else CFrame.new():Lerp(cf, w)
				deltas[name] = (deltas[name] or CFrame.identity) * d
			end
		end
	end
	if k and math.abs(k - 1) > 1e-3 then
		for name, z in rig.axial do
			deltas[name] = CFrame.new(0, 0, z * (k - 1) * STRETCH_GAIN) * (deltas[name] or CFrame.identity)
		end
	end
	for name, entry in rig.map do
		local d = deltas[name]
		if d then
			if d.Position.Magnitude > 0 then
				d = CFrame.new(d.Position * rig.scale) * d.Rotation
			end
			local l = entry.inv * d * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * l
			else
				entry.bone.Transform = l
			end
		end
	end
end

local rigCache = setmetatable({}, { __mode = "k" })
local function liveRig(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local rig = buildRig(model)
	rigCache[model] = rig or false
	return rig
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

local function setLiveHidden(cast, hidden)
	local model = cast.model
	if not model or not model.Parent then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
	cast.liveHidden = hidden
end

-- ── Performances (model-space deltas per channel; +X pitch lifts the nose and swings a leg forward) ──────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

local function holdOf(cast)
	return (cast.stretch and cast.stretch.hold) or 0
end

-- Both forelegs stretched out as long thin wings (spread sideways by `spread`, reaching forward by `reach`).
local function wings(out, amount, spread, reach)
	addTo(out, "foreL", A(reach * amount, 0, -spread * amount))
	addTo(out, "foreR", A(reach * amount, 0, spread * amount))
	addTo(out, "foreLowerL", A(-18 * amount))
	addTo(out, "foreLowerR", A(-18 * amount))
	addTo(out, "forePawL", A(-30 * amount))
	addTo(out, "forePawR", A(-30 * amount))
end

local Perform = {}

-- M1: the forelegs stretch into wings; beats 1-2 whip a wing across (left, then right), beat 3 rears and cuts down,
-- the finisher spins once with both wings out and the tail whipping round.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA)
	local strike = ramp(t, rA - 0.03, rA + 0.07)
	local recover = ramp(t, cA + 0.1, tU)
	local a = load * (1 - strike)
	local s = strike * (1 - recover)
	local stretch = 1 + 0.35 * (a + s)
	if beat == 1 or beat == 2 then
		local yaw = if beat == 1 then -1 else 1
		addTo(out, "spine", T(0, -0.2 * a, 0.2 * a - 0.5 * s) * A(-6 * a + 4 * s, 18 * yaw * a - 26 * yaw * s, 8 * yaw * s))
		wings(out, a + s, 50, 30 + 40 * s)
		addTo(out, if beat == 1 then "foreL" else "foreR", A(0, 40 * yaw * a - 70 * yaw * s, 0))
		addTo(out, "head", A(8 * s, -14 * yaw * s, 0))
		addTo(out, "tail", A(0, -30 * yaw * a + 40 * yaw * s, 0))
	elseif beat == 3 then
		addTo(out, "spine", T(0, 0.8 * a, 0.3 * a - 0.4 * s) * A(38 * a - 26 * s))
		wings(out, a + s, 30, 80 * a + 20 * s)
		addTo(out, "hindL", A(-28 * a))
		addTo(out, "hindR", A(-28 * a))
		addTo(out, "head", A(-10 * a - 18 * s))
		addTo(out, "tail", A(-30 * a + 20 * s))
	else
		local spin = ramp(t, rA - 0.06, cA + 0.12)
		addTo(out, "spine", T(0, -0.3 * a + 0.7 * math.sin(math.pi * spin), 0) * A(-8 * a, 360 * spin, 0))
		wings(out, a + s, 85, 20)
		addTo(out, "tail", A(-10 * s, 50 * math.sin(math.pi * spin), 0))
		addTo(out, "head", A(10 * s))
		stretch += 0.25 * s
	end
	return stretch
end

-- E: flattens low with the legs splayed and the spine stretched; launches nose-up into the ribbon (hidden on a pet
-- cast while it is the ribbon), lands long and recoils.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local h = holdOf(cast)
	local flat_ = ramp(t, wA, rA - 0.05) * (1 - ramp(t, rA - 0.05, rA + 0.05))
	local fly = ramp(t, rA - 0.05, rA + 0.05) * (1 - ramp(t, cA - 0.05, cA + 0.12))
	local land = ramp(t, cA - 0.05, cA + 0.12) * (1 - ramp(t, tU - 0.6, tU))
	addTo(out, "spine", T(0, -0.75 * flat_ - 0.3 * land, 0) * A(-4 * flat_ + 24 * fly - 8 * land))
	for _, side in { "L", "R" } do
		local sg = if side == "L" then -1 else 1
		addTo(out, "fore" .. side, A(30 * flat_ + 60 * fly, 0, sg * 55 * flat_))
		addTo(out, "hind" .. side, A(-30 * flat_ - 60 * fly, 0, sg * 45 * flat_))
		addTo(out, "foreLower" .. side, A(-20 * flat_))
		addTo(out, "hindLower" .. side, A(20 * flat_))
	end
	addTo(out, "head", A(-10 * flat_ + 14 * fly + 10 * land))
	addTo(out, "tail", A(-12 * flat_ - 20 * fly + 26 * land))
	return 1 + (0.45 + 0.35 * h) * flat_ + 0.7 * fly + 0.25 * land
end

-- F: the tail plants (vane driven down into the floor), the body coils, then flings round a full turn on the tether
-- with the forelegs flung wide, and snaps back short (a squash under 1) before it settles.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local h = holdOf(cast)
	local anchor = ramp(t, wA, rA) * (1 - ramp(t, cA + 0.4, tU))
	local loop = ramp(t, rA - 0.02, cA)
	local fling = math.sin(math.pi * clamp((t - (rA - 0.02)) / math.max(0.05, cA - rA + 0.06), 0, 1))
	local snap = ramp(t, cA + 0.22, cA + 0.32) * (1 - ramp(t, cA + 0.36, tU))
	addTo(out, "spine", T(0, -0.25 * anchor, 0) * A(-6 * anchor, -360 * loop, 16 * fling))
	addTo(out, "tailBase", A(-48 * anchor))
	addTo(out, "tailMid", A(-20 * anchor))
	addTo(out, "tailTip", A(18 * anchor))
	wings(out, fling, 70, 30)
	addTo(out, "hindL", A(16 * anchor))
	addTo(out, "hindR", A(16 * anchor))
	addTo(out, "head", A(10 * fling - 8 * snap))
	return 1 + (0.3 + 0.3 * h) * anchor * (1 - fling) + 0.8 * fling - 0.25 * snap
end

-- R: the forelegs splay across like the band's ends, the body draws back like a bowstring (spine back and up), then
-- lunges as it lets go and recovers.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local h = holdOf(cast)
	local draw = ramp(t, wA, rA) * (1 - ramp(t, rA - 0.02, rA + 0.05))
	local loose = ramp(t, rA - 0.02, rA + 0.06) * (1 - ramp(t, cA + 0.35, tU))
	local spread = ramp(t, wA, wA + 0.2) * (1 - ramp(t, cA + 0.3, tU))
	addTo(out, "spine", T(0, 0.35 * draw, 1.1 * draw - 0.7 * loose) * A(16 * draw - 10 * loose))
	wings(out, spread, 80, 20 * draw + 50 * loose)
	addTo(out, "hindL", A(-20 * draw + 18 * loose))
	addTo(out, "hindR", A(-20 * draw + 18 * loose))
	addTo(out, "hindLowerL", A(26 * draw))
	addTo(out, "hindLowerR", A(26 * draw))
	addTo(out, "head", A(-14 * draw + 12 * loose))
	addTo(out, "tail", A(28 * draw - 34 * loose))
	return 1 + (0.4 + 0.3 * h) * draw + 0.55 * loose
end

-- Q: rears up on the hind legs with the forelegs splayed wide as the sail's corners, the spine stretched long and
-- trembling under the strain; at the snap it collapses forward short (squash) and recovers.
function Perform.Q(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local h = holdOf(cast)
	local rear = ramp(t, wA, wA + 0.45) * (1 - ramp(t, rA - 0.02, rA + 0.06))
	local strain = ramp(t, wA + 0.3, rA - 0.05) * (1 - ramp(t, rA - 0.02, rA + 0.04))
	local snap = ramp(t, rA - 0.02, rA + 0.06) * (1 - ramp(t, cA + 0.6, tU - 0.3))
	local shake = math.sin(t * 47) * 3.5 * strain
	addTo(out, "spine", T(0, 1.2 * rear - 0.4 * snap, 0.4 * rear) * A(52 * rear - 18 * snap, shake * 0.6, shake))
	wings(out, rear, 82, 50)
	addTo(out, "hindL", A(-36 * rear, 0, -14 * rear))
	addTo(out, "hindR", A(-36 * rear, 0, 14 * rear))
	addTo(out, "hindLowerL", A(26 * rear))
	addTo(out, "hindLowerR", A(26 * rear))
	addTo(out, "head", A(18 * rear - 16 * snap + shake))
	addTo(out, "tail", A(-36 * rear + 30 * snap, shake, 0))
	return 1 + (0.6 + 0.3 * h) * rear + 0.25 * strain - 0.2 * snap
end

-- The hold preview (no cast yet): a crouch that deepens and a spine that lengthens with the held time.
local function holdPose(h, t, out)
	addTo(out, "spine", T(0, -0.35 * h, 0.2 * h) * A(-6 * h, 0, math.sin(t * 30) * 1.5 * h))
	wings(out, h, 40, 20)
	addTo(out, "tail", A(-20 * h))
	addTo(out, "head", A(-8 * h))
	return 1 + 0.6 * h
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

local function colours(cast)
	local pal = cast.palette
	return { emissive = pal.saturated, dark = pal.dark, core = pal.core }
end

-- Camera-cone test (law 8): true when p lies between the follow camera and the caster, within `deg` of that line.
local function inCameraCone(cast, p, deg)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local c = cast.casterFloor
	local toCam = unitFlat(camera.CFrame.Position - c, -cast.facing)
	local toP = flat(p - c)
	if toP.Magnitude < 1e-3 then
		return true
	end
	return toP.Unit:Dot(toCam) > math.cos(rad(deg))
end

-- A vertical whip arc that bends in flight: it leaves `origin` along d, its heading turning by `bend` degrees toward
-- `side` as it flies to `reach`; white core, silver rim, deep steel-blue haze behind (farther along its heading).
local function vaneArc(cast, origin, d, reach, t0, t1, tailEnd, height, bend, side, core)
	local pal = cast.palette
	local blade = acquire(cast, "CrescentThick", { material = NEON, color = if core then pal.core else pal.saturated, size = Vector3.new(height, 0.9, 0.4358 * height) })
	local rim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(height * 1.18, 0.8, 0.43152 * height * 1.18) })
	local haze = core and acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(height * 1.75, 1.1, 0.4358 * height * 1.75) })
	element(cast, function(t)
		if t < t0 - 0.03 then
			return true
		end
		local u = outQuad(lin(t, t0, t1))
		local heading = turnY(d, bend * side * u)
		-- the path curves: integrate the turning heading by sampling its midpoint
		local mid = turnY(d, bend * side * u * 0.5)
		local p = origin + mid * (1.5 + (reach - 1.5) * u)
		local alpha = ramp(t, t0 - 0.03, t0 + 0.01) * (1 - ramp(t, t1 + 0.02, tailEnd))
		local cf = crescentFrame(p, heading, height, side) * CFrame.Angles(0, 0, rad(-18 * side * u))
		show(blade, cf, alpha, p)
		show(rim, cf * CFrame.new(0, 0.4, 0), alpha * 0.7, p)
		show(haze, cf * CFrame.new(0, 1.3, 0), alpha * 0.72, p)
		return t < tailEnd
	end)
end

-- The wing's own sweep: a horizontal crescent across the fan from `fromDeg` to `toDeg` off the aim, `lift` up.
local function wingSweep(cast, origin, d, width, ahead, t0, t1, tailEnd, fromDeg, toDeg, lift)
	local pal = cast.palette
	local core = acquire(cast, "CrescentThin", { material = NEON, color = pal.core, size = Vector3.new(width, 0.9, 0.43152 * width) })
	local rim = acquire(cast, "CrescentThick", { material = NEON, color = pal.saturated, size = Vector3.new(width * 1.1, 1.0, 0.4358 * width * 1.1) })
	local haze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 1.2, 1.2, 0.4358 * width * 1.2) })
	element(cast, function(t)
		if t < t0 - 0.03 then
			return true
		end
		local u = outQuad(lin(t, t0, t1))
		local dd = turnY(d, fromDeg + (toDeg - fromDeg) * u)
		local alpha = ramp(t, t0 - 0.03, t0 + 0.01) * (1 - ramp(t, t1 + 0.02, tailEnd))
		local centre = origin + dd * ahead + UP * lift
		local cf = CFrame.lookAt(centre, centre + dd)
		show(core, cf, alpha, centre)
		show(rim, cf * CFrame.new(0, -0.35, 0.5), alpha * 0.7, centre)
		show(haze, cf * CFrame.new(0, -0.8, 1.2), alpha * 0.6, centre)
		return t < tailEnd
	end)
end

-- M1 "Vane cut": three whip cuts (left fan, wider right fan, an overhead cut down the short lane), each an arc 10 tall
-- that bends in flight, then the finisher's 13-tall blade wraps round the target and cuts back through it from behind.
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local beat = cast.beat or 1
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.12
	local d = fp.direction or cast.facing
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = if beat == 4 then 9 else 6, color = colours(cast) })
	end)
	if beat <= 3 then
		local origin = fp.origin
		local side = if beat == 1 then -1 elseif beat == 2 then 1 else 1
		local reach = if fp.kind == "lane" then (fp.length or 42.5) * 0.92 else (fp.radius or 24) * 0.9
		local bend = if beat == 3 then 10 else 26
		vaneArc(cast, origin, d, reach, c - 0.02, c + dur + 0.02, tU, 10, bend, side, true)
		vaneArc(cast, origin, d, reach * 0.8, c + 0.01, c + dur + 0.06, tU - 0.03, 9, bend * 1.3, side, false)
		wingSweep(cast, origin, d, 24, 3.6, r - 0.02, c + dur, tU - 0.05, -side * 34, side * 34, if beat == 3 then 7.5 else 6.0)
		if fp.kind == "fan" and not reduced then
			local half = (fp.angle or 120) / 2
			vaneArc(cast, origin, turnY(d, -(half - 16)), reach * 0.92, c, c + dur + 0.04, tU - 0.04, 8.5, bend * 0.6, side, false)
			vaneArc(cast, origin, turnY(d, half - 16), reach * 0.92, c, c + dur + 0.04, tU - 0.04, 8.5, bend * 0.6, side, false)
		elseif fp.kind == "lane" then
			-- the overhead cut scores the floor along the lane centre (inside the lane)
			local line = acquire(cast, "CutLine", { material = NEON, color = pal.core, size = Vector3.new(2, 0.5, 0.4) })
			element(cast, function(t)
				local u = outQuad(lin(t, c - 0.02, c + dur + 0.02))
				local len = math.max(1, reach * u)
				local p = origin + d * (len * 0.5) + UP * 0.12
				if line then
					line:SetSize(Vector3.new(len, 0.5, 0.45))
				end
				show(line, CFrame.lookAt(p, p + right(d)), (if t >= c - 0.02 then 1 else 0) * (1 - ramp(t, c + dur, tU)), p)
				return t < tU
			end)
		end
		at(cast, c, function()
			burst(cast, "Impact", "SpeedCone", { at = origin + UP * 3, direction = d, size = 20, color = colours(cast) })
		end)
	else
		-- Finisher: the stretched wing becomes an elastic arc that leaves the caster's floor, curls round the target's
		-- side and climbs to 13 studs on its far side (travel), then cuts back toward the camera from behind: a broad
		-- crescent facing the camera on the far side with the hit flash behind the target. The floor ring is the disc.
		local centre, radius = fp.origin, fp.radius or 13.6
		local toward = unitFlat(centre - cast.casterFloor, d)
		local rr = radius * 0.78
		local side = right(toward)
		local n = if reduced then 8 else 14
		local H = 13
		-- the arc: from the caster's floor, past the target's right side, round to its far side (180 deg about the target)
		local function arcPoint(s)
			local a = math.pi * s -- 0 = near side, pi = far side
			local p = centre - toward * (rr * math.cos(a)) + side * (rr * math.sin(a))
			if s < 0.25 then
				p = cast.casterFloor:Lerp(centre - toward * rr, s / 0.25):Lerp(p, s / 0.25)
			end
			return Vector3.new(p.X, centre.Y, p.Z) + UP * (0.3 + (H - 0.3) * smooth(s))
		end
		local segs = {}
		for i = 1, n do
			segs[i] = { body = panel(cast, pal.saturated, SILVER, "pane"), core = panel(cast, pal.core, NEON, "pane"), under = panel(cast, pal.dark, PLASTIC, "pane") }
		end
		local cut = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(15, 1.4, 0.4358 * 15) })
		local cutRim = acquire(cast, "CrescentThin", { material = SILVER, color = pal.saturated, size = Vector3.new(17, 1.0, 0.43152 * 17) })
		local cutHaze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(19, 1.4, 0.4358 * 19) })
		local disc = acquire(cast, "ShockDisc", { material = SILVER, color = pal.saturated, size = Vector3.new(4, 0.5, 4) })
		local t0, t1 = r - 0.02, c
		element(cast, function(t)
			local u = outQuad(lin(t, t0, t1))
			local alpha = (if t >= t0 - 0.02 then 1 else 0) * (1 - ramp(t, c + 0.08, c + 0.3))
			for i, sg in segs do
				local s0 = u * (i - 1) / n
				local s1 = u * i / n
				local pa, pb = arcPoint(s0), arcPoint(s1)
				local cf, len = between(pa, pb, UP)
				cf *= CFrame.Angles(0, 0, rad(70)) -- the flat ribbon stands on edge as it climbs, showing its face
				local w = 1.6 + 1.6 * (i / n)
				setPanel(sg.body, cf, Vector3.new(w, 0.45, len + 0.3), alpha)
				setPanel(sg.core, cf * CFrame.new(0, 0.28, 0), Vector3.new(w * 0.4, 0.25, len + 0.3), alpha)
				setPanel(sg.under, cf * CFrame.new(0, -0.32, 0), Vector3.new(w * 1.35, 0.3, len + 0.35), alpha * 0.55)
			end
			-- the cut from behind: a 14-tall crescent on the far side, face to the camera, moving back through the target
			local ca = ramp(t, c - 0.03, c + 0.01) * (1 - ramp(t, c + 0.12, c + 0.36))
			local cp = centre + toward * (rr * (1 - 0.9 * lin(t, c - 0.03, c + 0.14)))
			local cf = crescentFrame(cp, -toward, 14, 1, 0.1)
			show(cut, cf, ca, cp)
			show(cutRim, cf * CFrame.new(0, 0.5, 0), ca * 0.75, cp)
			show(cutHaze, cf * CFrame.new(0, 1.5, 0), ca * 0.6, cp)
			local g = outQuad(lin(t, c, c + 0.16))
			local size = 4 + (radius * 2 * 0.92 - 4) * g
			if disc then
				disc:SetSize(Vector3.new(size, 0.5, size))
			end
			show(disc, CFrame.new(centre + UP * 0.1), (if t >= c then 0.5 else 0) * (1 - ramp(t, c + 0.1, tU)), centre)
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Impact", "ImpactFlash", { at = centre + toward * (rr * 0.9) + UP * 6, size = 20, color = colours(cast) })
			burst(cast, "Energy", "Starburst", { at = centre + toward * (rr * 0.9) + UP * 7, size = 16, color = { emissive = pal.saturated } })
			burst(cast, "Energy", "RingPulse", { at = centre + UP * 0.3, size = radius * 1.8, flat = true, color = { emissive = pal.saturated } })
			if not reduced then
				burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.6, flat = true, color = colours(cast) })
			end
		end)
	end
end

-- E "Silver slipstream": flattens (wind-up), the body becomes a silver ribbon that rides the dive up to 25 studs and
-- down the lane; after it lands the silver current streams down the lane on the server's sweep, ripples standing and
-- lifting; at the far end the current rears into a breaking crest 14 tall (Tier 2 second set piece).
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local S = cast.S
	local d = fp.direction or cast.facing
	local side = right(d)
	local origin = fp.origin
	local length = fp.length or 81
	local width = fp.width or 22
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.4
	local mv = k.movement
	local mStart = (mv and mv.start) or r
	local mFinish = (mv and mv.finish) or (r + 0.45)
	local from = (mv and mv.from) or origin
	local to = (mv and mv.to) or (origin + d * 70)
	local apex = (mv and mv.height) or 25
	local startP = if cast.casterKind == "pet" and cast.petFloor then cast.petFloor else from
	-- the server's Dive arc (CasterMovement): climb over the first fifth, strafe level, drop over the last fifth
	local function path(u)
		local p = startP:Lerp(to, u)
		local h = if u < 0.2 then apex * math.sin(u / 0.2 * math.pi * 0.5)
			elseif u > 0.8 then apex * math.sin((1 - u) / 0.2 * math.pi * 0.5)
			else apex
		return p + UP * (h + 0.2)
	end
	local petCast = cast.casterKind == "pet"
	at(cast, k.windupAt + 0.05, function()
		burst(cast, "Energy", "EnergyMotes", { at = startP + UP * 1.5, size = 12, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "SkidDust", { at = startP, direction = -d, size = 12, color = colours(cast) })
	end)
	at(cast, r - 0.01, function()
		if petCast then
			setLiveHidden(cast, true)
		end
		burst(cast, "Impact", "ImpactFlash", { at = startP + UP * 1.5, size = 12, color = colours(cast) })
		burst(cast, "Impact", "SpeedCone", { at = startP + UP * 2, direction = (path(0.12) - startP).Unit, size = 24, color = colours(cast) })
	end)
	at(cast, c + 0.05, function()
		if petCast then
			setLiveHidden(cast, false)
		end
	end)
	-- The ribbon: N segments trailing the dive point, white core strip over the silver body, steel-blue underside.
	local n = if reduced then 8 else 14
	local span = 0.6 -- of the path behind the head
	local segs = {}
	for i = 1, n do
		segs[i] = {
			body = panel(cast, pal.saturated, SILVER, "pane"),
			core = panel(cast, pal.core, NEON, "pane"),
			under = (not reduced or i % 2 == 0) and panel(cast, pal.dark, PLASTIC, "pane") or nil,
		}
	end
	local headLamp, headLight = lamp(cast, pal.core, 40)
	element(cast, function(t)
		local uHead = clamp((t - mStart) / math.max(0.05, mFinish - mStart), 0, 1)
		-- after landing the tail keeps coming in, then the ribbon drains into the current
		local over = math.max(0, t - mFinish)
		local tailCatch = clamp(over / 0.35, 0, 1)
		local alpha = ramp(t, r - 0.04, r + 0.02) * (1 - ramp(t, c + 0.25, c + 0.55))
		local wR = 7 * S
		local spanNow = span * (1 - 0.92 * tailCatch)
		for i, seg in segs do
			local ua = uHead - spanNow * (i - 1) / n
			local ub = uHead - spanNow * i / n
			local cf, len
			local visible = alpha
			if ua <= 0.002 then
				-- still coiled at the start: a stack of flat turns that unspools into the ribbon
				local turn = rad(i * 47 + t * 400)
				local cp = startP + UP * (0.6 + 0.42 * i) + Vector3.new(math.cos(turn), 0, math.sin(turn)) * 1.2
				cf, len = CFrame.new(cp) * CFrame.Angles(0, turn, 0), 2.2
			else
				local a, b = path(clamp(ua, 0, 1)), path(clamp(ub, 0, 1))
				cf, len = between(a, b, UP)
				cf *= CFrame.Angles(0, 0, rad(32 * math.sin(i * 0.8 - t * 9))) -- the flat body twists along its length
			end
			local taper = 1 - 0.55 * (i / n)
			setPanel(seg.body, cf, Vector3.new(wR * taper, 0.5, len + 0.35), visible)
			setPanel(seg.core, cf * CFrame.new(0, 0.32, 0), Vector3.new(wR * 0.34 * taper, 0.3, len + 0.35), visible)
			setPanel(seg.under, cf * CFrame.new(0, -0.35, 0), Vector3.new(wR * 1.3 * taper, 0.3, len + 0.4), visible * 0.55)
		end
		if headLamp then
			headLamp.CFrame = CFrame.new(path(uHead) + UP * 1)
			headLight.Brightness = 1.4 * alpha
		end
		return t < c + 0.6
	end)
	-- The silver current: a floor sheet that runs with the server's front, ripples riding behind the front.
	local sheet = panel(cast, pal.saturated, SILVER)
	local coreLine = panel(cast, pal.core, NEON)
	local wash = panel(cast, pal.dark, PLASTIC)
	local accent = (not reduced) and panel(cast, pal.accent, NEON) or nil
	local swells = {}
	for i = 1, (if reduced then 6 else 12) do
		swells[i] = { body = panel(cast, pal.saturated, SILVER, "pane"), crest = panel(cast, pal.core, NEON, "pane") }
	end
	local ripples = {}
	for i = 1, (if reduced then 3 else 5) do
		ripples[i] = {
			wave = acquire(cast, "WaveFront", { material = if i == 1 then NEON else SILVER, color = if i == 1 then pal.core else pal.saturated, size = Vector3.new(width * 0.84, 6 * S, 4.5) }),
			haze = (i <= 2) and acquire(cast, "WaveFront", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 0.88, 7 * S, 5) }) or nil,
			lag = (i - 1) * 9 * S,
		}
	end
	local lastBurst = -1e9
	local curLamp, curLight = lamp(cast, pal.saturated, 50)
	element(cast, function(t)
		if t < c - 0.02 then
			return true
		end
		local u = lin(t, c, c + dur)
		local front = math.max(0.5, length * u)
		local alpha = ramp(t, c - 0.02, c + 0.03) * (1 - ramp(t, c + dur + 0.3, tU))
		local mid = origin + d * (front * 0.5)
		local camera = Workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else cast.casterFloor - d * 24
		local cf = CFrame.lookAt(mid + UP * 0.15, mid + UP * 0.15 + d)
		setPanel(sheet, cf, Vector3.new(width * 0.9, 0.25, front), alpha, 0.15)
		setPanel(coreLine, cf * CFrame.new(0, 0.12, 0), Vector3.new(1.6 * S, 0.2, front), alpha)
		setPanel(wash, cf * CFrame.new(0, -0.06, 0), Vector3.new(width * 0.97, 0.2, front), alpha * 0.55)
		setPanel(accent, cf * CFrame.new(width * 0.3, 0.13, 0), Vector3.new(0.35, 0.2, front), alpha * 0.8)
		-- The current's body rises and falls as it streams (read in perspective, not as a flat strip): raised silver
		-- swells whose height runs a travelling wave from 1 to 4.5 studs, each with a white crest line on top.
		for i, sw in swells do
			local a0 = (i - 1) / #swells * front
			local a1 = i / #swells * front
			local segLen = math.max(0.2, a1 - a0)
			local x = (a0 + a1) * 0.5
			local p = floorAt(cast, origin + d * x)
			local near = ramp(flat(p - camPos).Magnitude, 12, 30) -- low under the camera, full height down the lane
			local hgt = math.max(0.3, (1 + 3.5 * (0.5 + 0.5 * math.sin(x * 0.22 - t * 11))) * S * (1 - 0.5 * ramp(t, c + dur, tU)) * near)
			local scf = CFrame.lookAt(p + UP * (hgt * 0.5), p + UP * (hgt * 0.5) + d)
			setPanel(sw.body, scf, Vector3.new(width * 0.82, hgt, segLen + 0.2), alpha, 0.3)
			setPanel(sw.crest, scf * CFrame.new(0, hgt * 0.5, 0), Vector3.new(width * 0.5, 0.3, segLen + 0.2), alpha)
		end
		for _, rp in ripples do
			local dist = front - rp.lag
			if dist > 1 then
				local p = floorAt(cast, origin + d * dist)
				local stand = ramp(t, c + 0.02, c + 0.12) * (1 - ramp(t, c + dur + 0.05, c + dur + 0.45)) * ramp(flat(p - camPos).Magnitude, 14, 30)
				local wcf = CFrame.lookAt(p, p + d)
				show(rp.wave, wcf, alpha * stand, p)
				show(rp.haze, wcf * CFrame.new(0, 0, 1.5), alpha * stand * 0.5, p)
			else
				show(rp.wave, PARK, 0, origin)
				show(rp.haze, PARK, 0, origin)
			end
		end
		if curLamp then
			curLamp.CFrame = CFrame.new(origin + d * front + UP * 4)
			curLight.Brightness = 1.2 * alpha
		end
		-- Niagara current every 11 studs (22 Reduced) as the front passes
		local step = if reduced then 22 else 11
		if front - lastBurst >= step and t <= c + dur + 0.02 then
			lastBurst = front
			burst(cast, LIB, "SilverCurrent", { at = floorAt(cast, origin + d * math.max(4, front - 6)), direction = d, size = 30 * S, color = colours(cast) })
		end
		return t < tU
	end)
	-- Tier 2 second set piece: the current rears at the lane's end into a breaking crest 14 tall.
	local crest = acquire(cast, "WaveCurl", { material = NEON, color = pal.core, size = Vector3.new(width * 0.88, 14 * S, 0.47711 / 0.4617 * 14 * S) })
	local crestRim = acquire(cast, "WaveCurl", { material = SILVER, color = pal.saturated, size = Vector3.new(width * 0.92, 15 * S, 0.47711 / 0.4617 * 15 * S) })
	local crestHaze = acquire(cast, "WaveCurl", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 0.95, 16 * S, 0.47711 / 0.4617 * 16 * S) })
	local endAt = c + dur
	local endP = floorAt(cast, origin + d * (length - 7 * S))
	element(cast, function(t)
		if t < endAt - 0.08 then
			return true
		end
		local rise = outBack(lin(t, endAt - 0.08, endAt + 0.12))
		local alpha = ramp(t, endAt - 0.08, endAt - 0.02) * (1 - ramp(t, endAt + 0.25, tU))
		local cf = CFrame.lookAt(endP, endP + d) * CFrame.new(0, 0, 0) * CFrame.Angles(rad(-12 * lin(t, endAt + 0.1, endAt + 0.5)), 0, 0)
		local s = math.max(0.05, rise)
		if crest then
			crest:SetSize(Vector3.new(width * 0.88, 14 * S * s, 0.47711 / 0.4617 * 14 * S))
		end
		show(crest, cf, alpha, endP)
		show(crestRim, cf * CFrame.new(0, 0, 0.8), alpha * 0.7, endP)
		show(crestHaze, cf * CFrame.new(0, 0, 2.2), alpha * 0.55, endP)
		return t < tU
	end)
	at(cast, endAt, function()
		burst(cast, "Impact", "ImpactFlash", { at = endP + UP * 8 * S, size = 16, color = colours(cast) })
		burst(cast, "Impact", "DustColumn", { at = endP, size = 20 * S, color = colours(cast) })
		if not reduced then
			burst(cast, "Energy", "SparkShower", { at = endP + UP * 12 * S, size = 16, color = { emissive = pal.saturated } })
		end
	end)
end

-- F "Sling loop": the tail anchors (a silver spike and ring at the caster) and the body is flung round a full loop on
-- the 16-stud tether during travel: a stretched silver ribbon-body whose bright white head leads the sweep and whose
-- length trails 220 deg behind it. The loop is tilted: it rides low (a floor-level kerb) on the camera side and rises to
-- 13 studs on the far side, so the held peak is an arc sweeping round the disc, never a wall round the camera (segments
-- inside the camera cone are dropped). At contact the whole loop shows for a beat, then it snaps back to the anchor.
function M.F(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local S = cast.S
	local p1 = (fp.parts and fp.parts[1]) or fp
	local anchor = p1.origin or cast.casterFloor
	local radius = (p1.radius or 16) * 0.92
	local snapAt = c + ((cast.parts[2] and cast.parts[2].at) or 0.3)
	local d = cast.facing
	local theta0 = math.atan2(d.Z, d.X) -- the loop starts straight ahead (the far side, away from the camera)
	local H = 13 * S
	local n = if reduced then 14 else 24
	local trail = rad(220)
	-- the loop's height: H on the far side (the aim), floor level on the camera side
	local function loopPoint(ang, rr)
		local far = 0.5 + 0.5 * math.cos(ang - theta0)
		return anchor + Vector3.new(math.cos(ang), 0, math.sin(ang)) * rr + UP * (0.4 + (H - 0.4) * far)
	end
	local segs = {}
	for i = 1, n do
		segs[i] = {
			body = panel(cast, pal.saturated, SILVER, "pane"),
			core = panel(cast, pal.core, NEON, "pane"),
			under = (not reduced or i % 2 == 0) and panel(cast, pal.dark, PLASTIC, "pane") or nil,
		}
	end
	local headCore = panel(cast, pal.core, NEON, "pane")
	local headRim = panel(cast, pal.accent, NEON, "pane")
	local spike = acquire(cast, "SpikeSingle", { material = NEON, color = pal.saturated, size = MeshKit.SizeFor("SpikeSingle", 5.5, "Y") })
	local spikeRing = acquire(cast, "ShockDisc", { material = NEON, color = pal.core, size = Vector3.new(5, 0.4, 5) })
	local tether = panel(cast, pal.saturated, SILVER, "beam")
	local tetherCore = panel(cast, pal.core, NEON, "beam")
	local floorRing = acquire(cast, "ShockDisc", { material = SILVER, color = pal.saturated, size = Vector3.new(4, 0.45, 4) })
	local headLamp, headLight = lamp(cast, pal.core, 30)
	element(cast, function(t)
		local u = lin(t, r - 0.02, c)
		local headAng = theta0 + 2 * math.pi * outQuad(u)
		local snapU = lin(t, snapAt - 0.06, snapAt + 0.04)
		local live = 1 - ramp(t, snapAt + 0.02, snapAt + 0.1)
		local rr = radius * (1 - snapU * 0.92)
		-- anchor spike and ring: planted through the wind-up, ripped out after the snap
		local sa = ramp(t, k.windupAt, k.windupAt + 0.1) * (1 - ramp(t, snapAt + 0.1, snapAt + 0.3))
		show(spike, CFrame.new(anchor + UP * 0.1), sa, anchor)
		show(spikeRing, CFrame.new(anchor + UP * 0.08), sa * 0.8, anchor)
		local alpha = ramp(t, r - 0.04, r) * live
		-- the body's length: 220 deg trailing the head in flight, the whole loop at contact until the snap
		local span = trail + (2 * math.pi - trail) * ramp(t, c - 0.04, c + 0.02)
		span = math.min(span, 2 * math.pi * math.max(0.05, outQuad(u)) + 0.15)
		local hp = loopPoint(headAng, rr)
		for i, sg in segs do
			local a0 = headAng - span * (i - 1) / n
			local a1 = headAng - span * i / n
			local pa, pb = loopPoint(a0, rr), loopPoint(a1, rr)
			local mid = (pa + pb) * 0.5
			local visible = alpha * (1 - 0.45 * (i / n))
			if inCameraCone(cast, mid, 28) and mid.Y - anchor.Y > 2.5 then
				visible = 0 -- law 8: nothing standing between the camera and the caster
			end
			local cf, len = between(pa, pb, UP)
			local w = (2.6 - 1.2 * (i / n)) * S
			setPanel(sg.body, cf, Vector3.new(w, 0.5, len + 0.3), visible)
			setPanel(sg.core, cf * CFrame.new(0, 0.3, 0), Vector3.new(w * 0.35, 0.25, len + 0.3), visible)
			setPanel(sg.under, cf * CFrame.new(0, -0.35, 0), Vector3.new(w * 1.4, 0.3, len + 0.4), visible * 0.55)
		end
		-- the bright head: a white-hot leading body with a thin sky-blue rim, pointed along the sweep
		local ahead = loopPoint(headAng + 0.25, rr)
		local hcf, hlen = between(hp, ahead, UP)
		local ha = alpha * (1 - ramp(t, c + 0.04, c + 0.14))
		setPanel(headCore, hcf, Vector3.new(3.4 * S, 1.4, hlen + 1.2), ha)
		setPanel(headRim, hcf * CFrame.new(0, -0.6, 0), Vector3.new(4.2 * S, 0.3, hlen + 1.6), ha * 0.8)
		if headLamp then
			headLamp.CFrame = CFrame.new(hp)
			headLight.Brightness = 1.2 * ha
		end
		-- the tether from the anchor to the head
		local ta = ramp(t, r - 0.04, r) * live
		local tcf, tlen = between(anchor + UP * 1.2, hp, UP)
		setPanel(tether, tcf, Vector3.new(0.7, 0.7, tlen), ta)
		setPanel(tetherCore, tcf, Vector3.new(0.3, 0.3, tlen + 0.2), ta)
		-- floor ring: the damaged disc at contact
		local g = outQuad(lin(t, c, c + 0.12))
		local size = 4 + (radius * 2 - 4) * g
		if floorRing then
			floorRing:SetSize(Vector3.new(size, 0.45, size))
		end
		show(floorRing, CFrame.new(anchor + UP * 0.1), (if t >= c then 0.55 else 0) * (1 - ramp(t, c + 0.15, tU)), anchor)
		return t < tU
	end)
	at(cast, k.windupAt + 0.02, function()
		burst(cast, "Impact", "DustSkirt", { at = anchor, size = 8, flat = true, color = colours(cast) })
	end)
	at(cast, c, function()
		burst(cast, "Energy", "RingPulse", { at = anchor + UP * 0.3, size = radius * 2, flat = true, color = { emissive = pal.saturated } })
		if not reduced then
			burst(cast, "Impact", "ShockRingGround", { at = anchor, size = radius * 2, flat = true, color = colours(cast) })
		end
	end)
	at(cast, snapAt, function()
		burst(cast, "Impact", "ImpactFlash", { at = anchor + UP * 2.5, size = 14, color = colours(cast) })
		burst(cast, "Energy", "Starburst", { at = anchor + UP * 3, size = 12, color = { emissive = pal.saturated } })
		if not reduced then
			burst(cast, "Impact", "DustSkirt", { at = anchor, size = radius * 1.2, flat = true, color = colours(cast) })
		end
	end)
end

-- R "Elastic turn": a band 30 wide and 18 tall stretches across in front, is drawn back into a V like a bowstring
-- (wind-up), snaps straight and sweeps the fan outward on the server's front, stretching wider as it goes; it holds at
-- the rim, frays and fades.
function M.R(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local S = cast.S
	local d = fp.direction or cast.facing
	local side = right(d)
	local origin = fp.origin
	local radius = fp.radius or 32
	local angle = rad((fp.angle or 140) * 0.94)
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.32
	local n = if reduced then 6 else 9
	local W0 = 30 * S
	local Hc = 18 * S
	local ahead0 = 12
	local band = {}
	for i = 1, n do
		band[i] = {
			body = panel(cast, pal.saturated, SILVER, "pane"),
			core = panel(cast, pal.core, NEON, "pane"),
			haze = panel(cast, pal.dark, PLASTIC, "pane"),
			groove = panel(cast, pal.core, NEON),
		}
	end
	local accentLine = (not reduced) and panel(cast, pal.accent, NEON, "beam") or nil
	local ends = { acquire(cast, "SpikeSingle", { material = NEON, color = pal.saturated, size = MeshKit.SizeFor("SpikeSingle", 5, "Y") }), acquire(cast, "SpikeSingle", { material = NEON, color = pal.saturated, size = MeshKit.SizeFor("SpikeSingle", 5, "Y") }) }
	local function heightAt(f)
		return Hc * (0.62 + 0.38 * math.cos(math.pi * (f - 0.5)))
	end
	element(cast, function(t)
		local form = ramp(t, k.windupAt, k.windupAt + 0.15)
		local draw = ramp(t, k.windupAt + 0.12, r - 0.02) * (1 - ramp(t, r - 0.02, r + 0.03))
		local u = lin(t, c, c + dur)
		local swept = t >= c
		local alpha = form * (1 - ramp(t, c + dur + 0.25, tU))
		local fray = ramp(t, c + dur + 0.1, tU)
		local pts = {}
		for i = 0, n do
			local f = i / n
			local p
			if not swept then
				-- straight across at ahead0, its centre drawn back toward the caster by up to 5.5 studs
				local x = (f - 0.5) * W0
				local pull = draw * 5.5 * (1 - math.abs(f - 0.5) * 2)
				p = origin + d * (ahead0 - pull) + side * x
			else
				local rr = ahead0 + (radius * 0.94 - ahead0) * outQuad(u)
				local a = (f - 0.5) * angle * clamp(rr / (radius * 0.94), 0.35, 1)
				p = origin + turnY(d, math.deg(a)) * rr
			end
			pts[i] = floorAt(cast, p)
		end
		for i, seg in band do
			local a, b = pts[i - 1], pts[i]
			local f = (i - 0.5) / n
			local hh = heightAt(f) * (1 - 0.6 * fray)
			local mid = (a + b) * 0.5
			local along = flat(b - a)
			local len = along.Magnitude
			local cf = CFrame.fromMatrix(mid + UP * (hh * 0.5 + 0.1), if len > 1e-3 then along.Unit else side, UP)
			local jitter = 1 - fray * ((i * 37) % 7) / 7
			setPanel(seg.body, cf, Vector3.new(len * 0.86, hh, 0.5), alpha * jitter, 0.05)
			setPanel(seg.core, cf * CFrame.new(0, hh * 0.38, -0.15), Vector3.new(len + 0.3, hh * 0.24, 0.6), alpha * jitter)
			local back = if swept then unitFlat(mid - origin, d) else d
			setPanel(seg.haze, cf + back * 1.3, Vector3.new(len + 0.6, hh + 1.2, 0.3), alpha * 0.5 * jitter)
			setPanel(seg.groove, CFrame.fromMatrix(mid + UP * 0.12, if len > 1e-3 then along.Unit else side, UP), Vector3.new(len + 0.2, 0.2, 0.9), (if swept then 1 else 0) * alpha)
		end
		if accentLine then
			local a, b = pts[0], pts[n]
			local cf, len = between(a + UP * (Hc * 0.4), b + UP * (Hc * 0.4), UP)
			setPanel(accentLine, cf, Vector3.new(0.3, 0.3, len), (if swept then 0 else alpha) * 0.9)
		end
		-- the band's ends: two silver spikes holding it until it lets go
		local ea = form * (1 - ramp(t, r, r + 0.06))
		show(ends[1], CFrame.new(pts[0] + UP * 0.1), ea, pts[0])
		show(ends[2], CFrame.new(pts[n] + UP * 0.1), ea, pts[n])
		return t < tU
	end)
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = 10, color = colours(cast) })
		burst(cast, "Impact", "SpeedCone", { at = origin + UP * 4, direction = d, size = 28, color = colours(cast) })
	end)
	at(cast, c, function()
		burst(cast, LIB, "BladeWake", { at = origin + d * ahead0, direction = d, size = 28 * S, color = colours(cast) })
		if not reduced then
			burst(cast, "Impact", "SkidDust", { at = origin, direction = -d, size = 14, color = colours(cast) })
		end
	end)
	at(cast, c + dur * 0.6, function()
		burst(cast, LIB, "BladeWake", { at = origin + d * (radius * 0.6), direction = d, size = 32 * S, color = colours(cast) })
	end)
	at(cast, c + dur, function()
		burst(cast, "Impact", "DustSkirt", { at = origin + d * (radius * 0.8), size = 22, flat = true, color = colours(cast) })
	end)
end

-- Q "Snap sail": two silver tethers shoot from the socket to anchors 40 apart (18 ahead), the sail rises between them to
-- 45 (faceted silver panels over steel-blue seams, the stretched body as its white top edge) and bellies, straining
-- and rippling, while wind streams into it and a steel-blue cloud line gathers above the lane. At release it snaps:
-- the panels collapse into one air blade 34 wide and 45 tall that rides the server's front down the lane, and the
-- clouds part above it in a line of light. A floor shock carries the front from the lane's start to the sail line.
function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local wA, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local S = cast.S
	local d = fp.direction or cast.facing
	local side = right(d)
	local origin = fp.origin
	local length = fp.length or 130
	local width = fp.width or 34
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.75
	local A_ = 12
	local hw = 24 * S -- lead review 1 Dec: wider than the roster 40 so the sail fills the upper frame (recorded)
	local H = 45 * S
	local B = 8 * S
	local base = floorAt(cast, origin + d * A_)
	local anchorL, anchorR = floorAt(cast, base - side * hw), floorAt(cast, base + side * hw)
	local cols, rows = if reduced then 5 else 8, if reduced then 4 else 6
	local riseAt, strainAt = wA + 0.2, wA + 0.4
	local snapEnd = r + 0.1

	-- Sail surface point: u across (-1..1), v up (0..1 of the column's height); g = rise, s = strain.
	local function top(u)
		return H * math.sqrt(math.max(0, 1 - u * u))
	end
	local function sailPoint(u, v, g, s, t)
		local h = top(u) * g
		local belly = B * (1 - u * u) * math.sin(math.pi * math.min(1, v * 1.08)) * (0.35 + 0.65 * s)
		local ripple = 0.7 * s * math.sin(7 * v - 13 * t + 3 * u) * (1 - u * u)
		return base + side * (u * hw) + UP * (v * h) + d * (belly + ripple)
	end
	local cells = {}
	for i = 1, cols do
		for j = 1, rows do
			local kind = (i * 3 + j) % 6
			local color = if kind == 0 then pal.core elseif kind == 2 or kind == 4 then SAIL else STEEL
			table.insert(cells, { i = i, j = j, part = panel(cast, color, if kind == 0 then NEON else SILVER, "pane") })
		end
	end
	local backing = {}
	for i = 1, cols do
		backing[i] = panel(cast, pal.dark, PLASTIC, "pane")
	end
	local edge = {}
	for i = 1, cols do
		edge[i] = { core = panel(cast, pal.core, NEON, "beam"), body = panel(cast, pal.saturated, SILVER, "beam") }
	end
	local tethers = {}
	for _, anchorP in { anchorL, anchorR } do
		table.insert(tethers, { at = anchorP, body = panel(cast, pal.saturated, SILVER, "beam"), core = panel(cast, pal.core, NEON, "beam") })
	end
	local spikes = {}
	for _, anchorP in { anchorL, anchorR } do
		table.insert(spikes, {
			at = anchorP,
			spike = acquire(cast, "SpikeSingle", { material = NEON, color = pal.core, size = MeshKit.SizeFor("SpikeSingle", 7, "Y") }),
			ring = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated, size = Vector3.new(7, 0.45, 7) }),
		})
	end
	local sailLamp, sailLight = lamp(cast, pal.core, 36)
	-- the wind trough: a steel-blue shade on the floor between the caster and the sail while it strains (gone at release)
	local trough0 = panel(cast, pal.dark, PLASTIC)
	element(cast, function(t)
		local a = ramp(t, wA + 0.4, r - 0.6) * (1 - ramp(t, r - 0.05, r + 0.03))
		local len = math.max(1, A_ - 3)
		local mid = origin + d * (3 + len * 0.5) + UP * 0.1
		setPanel(trough0, CFrame.lookAt(mid, mid + d), Vector3.new(width * 0.85, 0.2, len), a * 0.6)
		return t < r + 0.05
	end)
	local lastSocket = nil
	element(cast, function(t)
		local g = outQuad(lin(t, riseAt, riseAt + 0.45))
		local s = ramp(t, strainAt, r - 0.05)
		local live = 1 - ramp(t, r, snapEnd)
		local collapse = lin(t, r, snapEnd)
		local socket = lastSocket or cast.socket()
		if t < r then
			socket = cast.socket()
			lastSocket = socket
		end
		-- tethers: shoot out over 0.2 s, thrum while straining, whip away at the snap
		local shoot = outQuad(lin(t, wA, wA + 0.2))
		for _, te in tethers do
			local tip = socket:Lerp(te.at + UP * 2.2, shoot)
			local thrum = UP * (math.sin(t * 60) * 0.35 * s)
			local cf, len = between(socket, tip + thrum, UP)
			local ta = ramp(t, wA, wA + 0.04) * live
			setPanel(te.body, cf, Vector3.new(0.9, 0.9, len), ta)
			setPanel(te.core, cf, Vector3.new(0.4, 0.4, len + 0.2), ta)
		end
		for _, sp in spikes do
			local pa = ramp(t, wA + 0.18, wA + 0.24) * (1 - ramp(t, r - 0.02, r + 0.04))
			show(sp.spike, CFrame.new(sp.at + UP * 0.1), pa, sp.at)
			show(sp.ring, CFrame.new(sp.at + UP * 0.08), pa * 0.8, sp.at)
		end
		-- panels: each a facet of the bellied surface; at the snap they collapse toward the blade's arch and vanish
		local alpha = ramp(t, riseAt, riseAt + 0.1) * live
		for _, cell in cells do
			local u0 = -1 + 2 * (cell.i - 1) / cols
			local u1 = -1 + 2 * cell.i / cols
			local uc = (u0 + u1) * 0.5
			local v0, v1 = (cell.j - 1) / rows, cell.j / rows
			local vc = (v0 + v1) * 0.5
			local p = sailPoint(uc, vc, g, s, t)
			local pu = sailPoint(math.min(1, uc + 0.05), vc, g, s, t) - sailPoint(math.max(-1, uc - 0.05), vc, g, s, t)
			local pv = sailPoint(uc, math.min(1, vc + 0.05), g, s, t) - sailPoint(uc, math.max(0, vc - 0.05), g, s, t)
			local cw = (sailPoint(u1, vc, g, s, t) - sailPoint(u0, vc, g, s, t)).Magnitude
			local ch = (sailPoint(uc, v1, g, s, t) - sailPoint(uc, v0, g, s, t)).Magnitude
			if collapse > 0 then
				local arch = base + side * (uc * width * 0.5) + UP * (vc * H * math.sqrt(math.max(0, 1 - uc * uc)))
				p = p:Lerp(arch, collapse)
			end
			if pu.Magnitude > 1e-3 and pv.Magnitude > 1e-3 and cw > 0.05 and ch > 0.05 then
				local ax = pu.Unit
				local az = ax:Cross(pv.Unit)
				local cf = if az.Magnitude > 1e-3 then CFrame.fromMatrix(p, ax, az.Unit:Cross(ax)) else CFrame.new(p)
				setPanel(cell.part, cf, Vector3.new(cw * 0.84, ch * 0.84, 0.4), alpha)
			else
				setPanel(cell.part, PARK, Vector3.one, 0)
			end
		end
		for i, part in backing do
			local uc = -1 + 2 * (i - 0.5) / cols
			local h = top(uc) * g
			local p = sailPoint(uc, 0.5, g, s, t) + d * 1.4
			setPanel(part, CFrame.lookAt(p, p + d), Vector3.new(2 * hw / cols * 1.02, math.max(0.1, h), 0.3), alpha * 0.92)
		end
		-- the top edge: the stretched body, white core over silver
		for i, seg in ipairs(edge) do
			local ua, ub = -1 + 2 * (i - 1) / cols, -1 + 2 * i / cols
			local a = sailPoint(ua, 1, g, s, t)
			local b = sailPoint(ub, 1, g, s, t)
			local cf, len = between(a, b, d)
			setPanel(seg.body, cf, Vector3.new(2.2, 2.2, len + 0.6), alpha)
			setPanel(seg.core, cf, Vector3.new(1.1, 1.1, len + 0.8), alpha)
		end
		if sailLamp then
			sailLamp.CFrame = CFrame.new(base + UP * (H * 0.35) - d * 6)
			sailLight.Brightness = (0.6 + 1.2 * s) * live
		end
		return t < snapEnd + 0.05
	end)
	-- Wind streaming into the sail (1.2 s, the strain), and silver streak sheafs pulled toward it.
	at(cast, r - 1.2, function()
		burst(cast, LIB, "SailWind", { at = floorAt(cast, origin + d * (A_ * 0.35)), direction = d, size = 44 * S, loopFor = 1.2, color = { emissive = pal.saturated, dark = pal.dark } })
		if not reduced then
			burst(cast, LIB, "SailWind", { at = floorAt(cast, origin + d * (A_ * 0.6) + side * 9), direction = d, size = 38 * S, loopFor = 1.15, color = { emissive = pal.accent, dark = pal.dark } })
		end
	end)
	do
		local sheafs = {}
		for i = 1, (if reduced then 2 else 5) do
			sheafs[i] = { h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 2 == 0 then pal.saturated else pal.core, size = Vector3.new(3, 1.6, 16) }), lat = (i - 3) * 6, hgt = 5 + i * 5, phase = i * 0.21 }
		end
		element(cast, function(t)
			local s = ramp(t, r - 1.2, r - 0.9) * (1 - ramp(t, r - 0.04, r + 0.02))
			for _, sh in sheafs do
				local u = ((t - (r - 1.2)) * 1.7 + sh.phase) % 1
				local p = origin + d * (2 + (A_ - 4) * u) + side * sh.lat * (1 - 0.4 * u) + UP * (sh.hgt + 6 * u)
				show(sh.h, CFrame.lookAt(p, p - d), s * (1 - ramp(u, 0.75, 1)), p)
			end
			return t < r + 0.05
		end)
	end
	-- The cloud line: steel-blue cloud bodies gathering above the lane during the wind-up, parting as the blade passes.
	local clouds = {}
	local nClouds = if reduced then 6 else 12
	for i = 1, nClouds do
		local row = if i % 2 == 0 then 1 else -1
		local dist = 30 + (i - 1) / (nClouds - 1) * (length + 30)
		local sz = (16 + (i % 3) * 4) * S
		clouds[i] = {
			dist = dist,
			row = row,
			body = acquire(cast, "DomeScallop", { material = PLASTIC, color = pal.dark, size = Vector3.new(sz, sz * 0.5, sz) }),
			rim = acquire(cast, "ShockDisc", { material = SILVER, color = pal.saturated, size = Vector3.new(sz * 0.9, 0.4, sz * 0.9) }),
			lat = row * (5 + (i % 3) * 2),
			hgt = 46 + dist * 0.04,
		}
	end
	local slit = panel(cast, pal.core, NEON, "pane")
	local slitRim = panel(cast, pal.saturated, SILVER, "pane")
	element(cast, function(t)
		local gather = ramp(t, wA + 0.3, r - 0.2)
		local frontD = A_ + (length - A_) * lin(t, c + dur * (A_ / length), c + dur)
		local fade = 1 - ramp(t, c + dur + 0.6, tU)
		for _, cl in clouds do
			local passedAt = c + dur * (cl.dist / length)
			local part_ = ramp(t, passedAt - 0.02, passedAt + 0.35)
			local p = origin + d * cl.dist + side * (cl.lat + cl.row * 16 * part_) + UP * (cl.hgt + 10 * (1 - gather))
			local a = gather * fade
			show(cl.body, CFrame.new(p), a, p)
			show(cl.rim, CFrame.new(p - UP * 0.6), a * (0.35 + 0.65 * ramp(t, passedAt - 0.02, passedAt + 0.08) * (1 - ramp(t, passedAt + 0.2, passedAt + 0.8))), p)
		end
		local slitLen = math.max(0, frontD - A_)
		local mid = origin + d * (A_ + slitLen * 0.5) + UP * 48
		local sa = (if slitLen > 0.5 then 1 else 0) * fade
		setPanel(slit, CFrame.lookAt(mid, mid + d), Vector3.new(1.6, 0.6, slitLen), sa)
		setPanel(slitRim, CFrame.lookAt(mid, mid + d), Vector3.new(4.2, 0.4, slitLen), sa * 0.45)
		return t < tU
	end)
	-- The air blade: an arch 34 wide and 45 tall (white core, silver rim, steel-blue haze behind) riding the front from
	-- the sail line to the lane's end; before that a white floor shock carries the front from the lane start.
	local blade = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(width, 2.4, H) })
	local bladeRim = acquire(cast, "CrescentThin", { material = SILVER, color = pal.saturated, size = Vector3.new(width * 1.08, 2.0, H * 1.06) })
	local bladeHaze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 1.14, 2.6, H * 1.1) })
	local shock = panel(cast, pal.core, NEON)
	local trough = panel(cast, pal.dark, PLASTIC)
	local cut = panel(cast, pal.core, NEON)
	local bladeLamp, bladeLight = lamp(cast, pal.core, 36)
	local lastWake = A_
	element(cast, function(t)
		if t < c - 0.02 then
			return true
		end
		local u = lin(t, c, c + dur)
		local front = math.max(0.5, length * u)
		local fade = 1 - ramp(t, c + dur + 0.05, c + dur + 0.4)
		-- floor shock from the lane start until the front reaches the sail line
		local sa = (if front <= A_ + 2 then 1 else 0) * ramp(t, c - 0.02, c + 0.01)
		local sp = floorAt(cast, origin + d * front) + UP * 0.15
		setPanel(shock, CFrame.lookAt(sp, sp + d), Vector3.new(width * 0.92, 0.3, 1.6), sa)
		local bp = floorAt(cast, origin + d * math.max(front, A_))
		local ba = ramp(t, r + 0.03, r + 0.08) * fade
		local lean = rad(-6 * u)
		local cf = archFrame(bp, d, H) * CFrame.Angles(lean, 0, 0)
		show(blade, meshAt("CrescentThick", cf, Vector3.new(width, 2.4, H)), ba, bp)
		show(bladeRim, meshAt("CrescentThin", cf * CFrame.new(0, -0.8, 0), Vector3.new(width * 1.08, 2.0, H * 1.06)), ba * 0.75, bp)
		show(bladeHaze, meshAt("CrescentThick", cf * CFrame.new(0, -2.2, 0), Vector3.new(width * 1.14, 2.6, H * 1.1)), ba * 0.5, bp)
		-- the parted floor behind it: a steel-blue trough and a white cut from the sail line to the blade
		local trail = math.max(0, front - A_)
		local tm = origin + d * (A_ + trail * 0.5) + UP * 0.12
		local ta = (if trail > 0.5 then 1 else 0) * (1 - ramp(t, c + dur + 0.2, tU))
		setPanel(trough, CFrame.lookAt(tm, tm + d), Vector3.new(width * 0.9, 0.2, trail), ta * 0.55)
		setPanel(cut, CFrame.lookAt(tm + UP * 0.05, tm + UP * 0.05 + d), Vector3.new(1.4, 0.2, trail), ta)
		if bladeLamp then
			bladeLamp.CFrame = CFrame.new(bp + UP * (H * 0.4) - d * 4)
			bladeLight.Brightness = 1.6 * ba
		end
		local step = if reduced then 32 else 16
		if front - lastWake >= step and t <= c + dur then
			lastWake = front
			burst(cast, LIB, "BladeWake", { at = floorAt(cast, origin + d * (front - 4)), direction = d, size = 64 * S, color = colours(cast) })
		end
		return t < tU
	end)
	at(cast, wA + 0.2, function()
		for _, sp in spikes do
			burst(cast, "Impact", "ImpactFlash", { at = sp.at + UP * 2, size = 10, color = colours(cast) })
			burst(cast, "Impact", "DustSkirt", { at = sp.at, size = 10, flat = true, color = colours(cast) })
		end
	end)
	at(cast, r, function()
		burst(cast, LIB, "SailSnap", { at = base, direction = d, size = 64 * S, color = colours(cast) })
		burst(cast, "Impact", "ImpactFlash", { at = base + UP * (H * 0.45), size = 34, color = colours(cast) })
		if not reduced then
			burst(cast, "Energy", "Starburst", { at = base + UP * (H * 0.55), size = 28, color = { emissive = pal.saturated } })
		end
	end)
	at(cast, c + dur, function()
		local endP = floorAt(cast, origin + d * (length - 4))
		burst(cast, "Impact", "ImpactFlash", { at = endP + UP * (H * 0.4), size = 30, color = colours(cast) })
		burst(cast, "Impact", "DustColumn", { at = endP, size = 30, color = colours(cast) })
	end)
end

-- ── Hold preview (mode A): the pet stretches and a silver tether tightens from the avatar's hand ────────────────
local hold = nil -- { slot, serverStart, cast = pseudo-cast for own parts }

local function holdKit()
	local kitId = localPlayer and localPlayer:GetAttribute("BatKit")
	if IS_STUDIO and localPlayer then
		local fixture = localPlayer:GetAttribute("AbilityFixtureKit")
		if type(fixture) == "string" and fixture ~= "" then
			kitId = fixture
		end
	end
	return kitId == KIT_ID
end

local function endHold()
	if hold then
		for _, h in hold.cast.handles do
			pcall(function()
				h:Release()
			end)
		end
		table.clear(hold.cast.handles)
		freeOwn(hold.cast)
		hold = nil
	end
end

local function readHold()
	local value = localPlayer and localPlayer:GetAttribute("StretchHold")
	if type(value) ~= "string" or not holdKit() then
		endHold()
		return
	end
	local slot, start = string.match(value, "^(%d+):([%d%.]+)$")
	if not slot then
		endHold()
		return
	end
	if hold and hold.serverStart == tonumber(start) then
		return
	end
	endHold()
	local pseudo = { id = "hold", own = {}, ownCount = 0, q = "Full", handles = {} }
	hold = {
		slot = tonumber(slot),
		serverStart = tonumber(start),
		cast = pseudo,
		band = panel(pseudo, Color3.fromRGB(188, 204, 228), NEON, "beam"),
		core = panel(pseudo, Color3.fromRGB(250, 252, 255), NEON, "beam"),
		model = companion(localPlayer.UserId, KIT_ID),
	}
end

local function holdAmount()
	return if hold then clamp((serverNow() - hold.serverStart) / 1.0, 0, 1) else 0
end

local function stepHold()
	if not hold then
		return
	end
	local h = holdAmount()
	local character = localPlayer.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	local model = hold.model
	if not (model and model.Parent) then
		model = companion(localPlayer.UserId, KIT_ID)
		hold.model = model
	end
	local bone = model and model:FindFirstChild("CastOrigin", true)
	if hand and bone and bone:IsA("Bone") then
		local a, b = hand.Position, bone.TransformedWorldCFrame.Position
		local thrum = UP * math.sin(os.clock() * 50) * 0.15 * h
		local cf, len = between(a, b + thrum, UP)
		setPanel(hold.band, cf, Vector3.new(0.25 + 0.5 * h, 0.25 + 0.5 * h, len), 0.4 + 0.6 * h)
		setPanel(hold.core, cf, Vector3.new(0.15 + 0.2 * h, 0.15 + 0.2 * h, len + 0.1), 0.3 + 0.7 * h)
	else
		setPanel(hold.band, PARK, Vector3.one, 0)
		setPanel(hold.core, PARK, Vector3.one, 0)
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
	if cast.liveHidden then
		setLiveHidden(cast, false)
	end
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
	local pal = k.palette or {}
	local hookState = type(k.hook) == "table" and k.hook or {}
	local stretch = type(hookState.stretch) == "table" and hookState.stretch or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = k.parts or {},
		stretch = stretch,
		S = (stretch and tonumber(stretch.scale)) or 1,
		palette = {
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(250, 252, 255),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(188, 204, 228),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(30, 46, 82),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(118, 176, 242),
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
	cast.reduced = qualityOf(cast) == "Reduced"
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.facing = unitFlat((fp.direction or (typeof(payload.aim) == "Vector3" and (payload.aim - origin)) or -Vector3.zAxis), -Vector3.zAxis)
	cast.model = companion(cast.userId, cast.speciesId or KIT_ID)
	if cast.model then
		cast.petFloor = floorAt(cast, cast.model:GetPivot().Position - UP * 2)
	end
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model:FindFirstChild("CastOrigin", true)
			socket = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2)
	end
	if cast.userId == (localPlayer and localPlayer.UserId) and cast.casterKind == "avatar" then
		endHold() -- the hold became this cast
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			warn("[S14] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live pet per frame: the newest active cast of that pet owns its pose; with none, a running hold
-- poses the local player's pet.
local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if not cast.ended and not cast.liveHidden then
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
		local rig = fn and liveRig(model)
		if rig then
			local out = {}
			local kk = fn(cast, clockOf(cast), out)
			if next(out) or kk then
				any = true
				applyPose(rig, out, kk)
			end
		end
	end
	if hold and hold.model and hold.model.Parent and not owner[hold.model] then
		local rig = liveRig(hold.model)
		if rig then
			local out = {}
			local kk = holdPose(holdAmount(), os.clock(), out)
			applyPose(rig, out, kk)
			stats.holdFrames += 1
			any = true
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
					warn("[S14] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S14] element: " .. tostring(alive))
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

local MESHES = {
	"CrescentThin", "CrescentThick", "WaveFront", "WaveCurl", "ShockDisc", "RingTorus", "SpikeSingle", "StreakSheaf",
	"DomeScallop", "CutLine",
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
	if localPlayer then
		localPlayer:GetAttributeChangedSignal("StretchHold"):Connect(function()
			local ok, err = pcall(readHold)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end
	-- The pet performance is written just before render, after PetController's pose (Character + 2).
	RunService:BindToRenderStep("SkyrushCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or hold then
			performPets()
			-- PetController writes the body's LocalTransparencyModifier every frame (its arrival fade), so a pet that is
			-- the E ribbon is hidden again here, after it.
			for _, cast in casts do
				if cast.liveHidden and not cast.ended then
					setLiveHidden(cast, true)
				end
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
		if hold then
			local ok, err = pcall(stepHold)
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
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when
	-- it turns on; no species re-warm).
	local list = {
		{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "SkidDust" }, { "Impact", "DustSkirt" },
		{ "Impact", "DustColumn" }, { "Impact", "ShockRingGround" }, { "Energy", "EnergyMotes" }, { "Energy", "RingPulse" },
		{ "Energy", "Starburst" }, { "Energy", "SparkShower" },
	}
	if SKY then
		for _, effect in { "SilverCurrent", "SailWind", "SailSnap", "BladeWake" } do
			if SKY[effect] then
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
	local out = { stats = table.clone(stats), casts = {}, library = SKY ~= nil, hold = hold and { slot = hold.slot, amount = holdAmount() } or nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, S = cast.S, hold = holdOf(cast) })
	end
	return out
end

-- Cost of one live re-pose (Q strain with the stretch, 17 bones) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S14 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.6, contactAt = 1.65, tailUntil = 4.2 }, stretch = { hold = 1 } }
	local deltas = {}
	local kk = Perform.Q(fake, 1.2, deltas)
	n = n or 200
	local t0 = os.clock()
	for _ = 1, n do
		applyPose(rig, deltas, kk)
	end
	local each = (os.clock() - t0) / n * 1e6
	return { microsPerPet = each, fivePets = each * 5, k = kk }
end

-- Studio: command-bar and MCP code run in a separate VM. The game's copy publishes a BindableFunction on the local
-- player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("SkyrushStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "SkyrushStudioBridge"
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
