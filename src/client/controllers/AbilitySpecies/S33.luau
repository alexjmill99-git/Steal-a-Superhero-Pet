--!nonstrict
-- S33 Cairnshell species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s33-1201).
--
-- Kit: Shared.Pets.AbilityKits.S33 (roster-2 "S33 Cairnshell": telekinesis, Tier 3, Heavy, weathered stone and moss
-- teal). This module draws what is the species' own on top of the Cast Director's shared spectacle stack: the boulder
-- stack above the shell (the Balance hook, one stack per caster handed from cast to cast), the cast stones (studded
-- sandstone boulders, standing stones, the cairn, the seesaw plank and the house-sized boulder, built from own parts in
-- Workspace.S33CairnFx), the pooled hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Impact
-- and Energy bakes plus the species bakes in Shared.Vfx.S33CairnshellNiagara, library "Cairnshell") and the cast
-- performance of the AtlasPetRig tortoise. The avatar's body belongs to the universal cast clip (AvatarCastAnimator):
-- for the avatar the stack floats over its casting hand and S33 writes no avatar joints.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for casts whose CastAccepted carried
-- abilityKit.kitId == "S33". It listens to EchowingNet.CastFX itself; the Cast Director loads it from
-- controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and the gate tool's holds pause these layers with the rest of the cast, and
-- every cast ends on that clock (batch 1, G19). Ownership in motion: the stack and every stone still on it follow the
-- caster socket each frame (CastOrigin on the shell for the pet, the right hand for the avatar); a thrown stone leaves
-- the socket at release, flies on its own and lands at its server position; a caught stone flies back to the live
-- socket. Law 11: every own part and pooled mesh fades through GroundReaction.WarningFactor each frame (law11Pass, the
-- S13 helper, tested at no lower than the floor, B7).
--
-- Rig seam: the performance is keyed by anatomical channel through CHANNELS (channel -> atlas group). A skinned rig
-- from the rebuild (S0, 1 Dec) is a map edit there plus a bone writer in place of applyPose.
--
-- Studio: S33.Debug(), S33.Stats (poseMicros/poseFrames/poseMaxMicros), S33.Bench(n, frames), S33.LayerLog(castId),
-- reached from another VM through the player's S33StudioBridge BindableFunction.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S33 = {}

local KIT_ID = "S33"
local LIB = "Cairnshell" -- species Niagara library (S33CairnshellNiagara)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local PI = math.pi

local function optional(parent, name)
	local module = parent and parent:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok then result else nil
end

local controllers = script.Parent and script.Parent.Parent
if not (controllers and controllers:FindFirstChild("CastDirector")) and player then
	-- A Studio hot-reload copy lives outside the controllers folder; find the live one.
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local Pane = optional(controllers, "AbilitySoftPane")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = optional(Vfx, "MeshKit")
local Library = optional(Vfx, "AbilityLibrary")
local SpeciesBakes = optional(Vfx, "S33CairnshellNiagara")
if Library and SpeciesBakes and not Library[LIB] then
	Library[LIB] = SpeciesBakes
end

-- ── Palette (kit) and the channel map ────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(246, 240, 214) -- sunlit stone white
local TEAL = Color3.fromRGB(70, 182, 160) -- moss teal: the telekinetic threads only
local UMBER = Color3.fromRGB(66, 46, 30) -- the dark value layer
local SAND = Color3.fromRGB(214, 176, 118) -- warm sandstone (palette)
local SAND_LIGHT = Color3.fromRGB(238, 214, 164) -- the sunlit faces of the boulders
local SAND_DARK = Color3.fromRGB(170, 132, 84)
local STONE = Color3.fromRGB(148, 136, 112) -- weathered stone facets
local UNDER = Color3.fromRGB(112, 82, 52) -- shaded underside facets (umber-warm, not black)
local MOSS = Color3.fromRGB(128, 138, 62) -- olive moss caps
local LICHEN = Color3.fromRGB(104, 116, 46) -- olive lichen patches (the Q identity hue)
local DEEP_UMBER = Color3.fromRGB(78, 56, 36) -- shaded undersides: the Q's real dark layer
local STUD = Color3.fromRGB(232, 208, 152)
local TINT_SAND = { emissive = SAND, core = CORE, dark = UMBER }
local TINT_MOSS = { emissive = MOSS, core = CORE, dark = UMBER }
local TINT_TEAL = { emissive = TEAL, core = CORE, dark = UMBER }

-- Anatomical channel -> rig group (AtlasPetRig "tortoise"). A rebuilt skinned rig maps the same channels to bones.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	foreL = "ForeL",
	foreR = "ForeR",
	hindL = "HindL",
	hindR = "HindR",
	tail = "Tail",
	stack = "Emitter",
}
S33.Channels = CHANNELS

-- ── State ────────────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local holders = {} -- caster key -> boulder stack
local guards = {} -- caster key -> guard construct
local recent = {}
local stats = { casts = 0, active = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownParts = 0, peakOwnParts = 0,
	poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, law11Faded = 0, recent = {} }
S33.Stats = stats

local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end

-- Audio envelope hooks (no sounds yet; S33\deliver\audio-cues.md lists the cues).
local audioHook = nil
local function cue(name, cast, position)
	if audioHook then
		pcall(audioHook, name, { castId = cast and cast.id, slot = cast and cast.slot, beat = cast and cast.beat, position = position })
	end
end
function S33.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	if Director and Director.Clock then
		local ok, t = pcall(Director.Clock, cast.id)
		if ok and type(t) == "number" then
			return t
		end
	end
	return serverNow()
end

local function qualityOf(cast)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, cast.id)
		if ok and (q == "Full" or q == "Reduced") then
			cast.q = q
		end
	end
	return cast.q or "Full"
end

local function clamp01(x)
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function smooth(x)
	local u = clamp01(x)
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
	return clamp01((t - a) / (b - a))
end

local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 2.5)
end

local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end

local function outBack(x)
	local u = clamp01(x)
	local c = 1.7
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

local function envelope(t, a, b, fin, fout)
	if t < a or t > b then
		return 0
	end
	return math.min(clamp01((t - a) / math.max(1e-3, fin)), clamp01((b - t) / math.max(1e-3, fout)))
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

local function rightOf(d)
	return Vector3.new(-d.Z, 0, d.X)
end

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

local function bezier(p0, p1, p2, p3, k)
	local u = 1 - k
	return p0 * (u * u * u) + p1 * (3 * u * u * k) + p2 * (3 * u * k * k) + p3 * (k * k * k)
end

-- A lobbed arc from a to b whose two control points sit `lift` studs above the ends (apex about 0.75 * lift).
local function arcPoint(a, b, lift, k)
	return bezier(a, a + UP * lift, b + UP * lift, b, k)
end

local function rngFor(cast, salt)
	local seed = 0
	local s = tostring(cast.id)
	for i = 1, #s do
		seed = (seed * 31 + string.byte(s, i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Per-layer stage log: first visible, peak and last visible, cast-clock seconds after windupAt ───────────────
local layerLogs, layerOrder = {}, {}
local function stamp(cast, name, amount)
	if not cast or not cast.t or not amount or amount <= 0 then
		return
	end
	local log = cast.layerLog
	if not log then
		log = { castId = cast.id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, quality = cast.q,
			clocks = { release = cast.info.releaseAt - cast.info.windupAt, contact = cast.info.contactAt - cast.info.windupAt,
				tail = cast.info.tailUntil - cast.info.windupAt }, layers = {} }
		cast.layerLog = log
		layerLogs[cast.id] = log
		table.insert(layerOrder, cast.id)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local rel = math.floor((cast.t - cast.info.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		log.layers[name] = { first = rel, peak = rel, last = rel, peakAmount = amount }
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Floor and law 11 (S13 helpers; batch 1 B7: test each part's column at no lower than the floor) ───────────
local function floorAt(cast, p)
	if Ground and Ground.Sample then
		local ok, sample = pcall(Ground.Sample, p + UP * 3)
		if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
			return Vector3.new(p.X, sample.y, p.Z), sample.color
		end
	end
	return Vector3.new(p.X, (cast and cast.floorY) or p.Y, p.Z), nil
end

local LAW11_LOW = 4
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
	if Ground and Ground.WarningFactor then
		local ok, f = pcall(Ground.WarningFactor, p, true)
		if ok and type(f) == "number" then
			return f
		end
	end
	return 1
end

local function warnFactor(p)
	if Ground and Ground.WarningFactor then
		local ok, f = pcall(Ground.WarningFactor, p)
		if ok and type(f) == "number" then
			return f
		end
	end
	return 1
end

-- Belt and braces (batch 2 G10, S49): the live tagged warnings are read once per frame with the gate probe's own plan
-- test, so a warning GroundReaction has not registered still fades our low art. Low = bottom under the warning's
-- floor + 6.
local CollectionService = game:GetService("CollectionService")
local liveWarnings, liveWarningsAt = {}, -1
local function refreshWarnings()
	if liveWarningsAt == stats.frames then
		return liveWarnings
	end
	liveWarningsAt = stats.frames
	table.clear(liveWarnings)
	for _, w in CollectionService:GetTagged("EchowingCombatWarning") do
		local o = w:GetAttribute("WarningOrigin")
		if typeof(o) == "Vector3" and w.Parent then
			local d = w:GetAttribute("WarningDirection")
			d = if typeof(d) == "Vector3" and Vector3.new(d.X, 0, d.Z).Magnitude > 1e-3 then Vector3.new(d.X, 0, d.Z).Unit else Vector3.zAxis
			table.insert(liveWarnings, { shape = w:GetAttribute("WarningShape"), o = o, d = d, length = w:GetAttribute("WarningLength") or 0,
				width = w:GetAttribute("WarningWidth") or 0, r = w:GetAttribute("WarningRadius") or 0, inner = w:GetAttribute("WarningInner") or 0 })
		end
	end
	return liveWarnings
end

local function taggedLow(position, bottomY)
	for _, w in refreshWarnings() do
		local f = Vector3.new(position.X - w.o.X, 0, position.Z - w.o.Z)
		local inside
		if w.shape == "Lane" then
			local along = f:Dot(w.d)
			inside = along >= 0 and along <= w.length and math.abs(f:Dot(Vector3.new(-w.d.Z, 0, w.d.X))) <= w.width / 2
		else
			local m = f.Magnitude
			inside = m <= w.r and m >= w.inner
		end
		if inside and bottomY - w.o.Y < 6 then
			return true
		end
	end
	return false
end

local function partFactor(part, floorY)
	local bottom = bottomOf(part)
	if #refreshWarnings() > 0 and taggedLow(part.Position, bottom) then
		return 0.35
	end
	return if bottom < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = partFactor(part, floorY)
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

-- ── Own parts (the stones), parented to Workspace.S33CairnFx ───────────────────────────────────────────────────
local PARK = CFrame.new(0, -4096, 0)
local folder
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S33CairnFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S33CairnFx"
		folder.Parent = Workspace
	end
	return folder
end

local partFree = {}
local function newPart(shape)
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		if shape == "wedge" then
			part = Instance.new("WedgePart")
		else
			part = Instance.new("Part")
			part.Shape = if shape == "cyl" then Enum.PartType.Cylinder else Enum.PartType.Block
		end
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
	part.Material = Enum.Material.SmoothPlastic
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	return part
end

local function freePart(part)
	law11Own[part] = nil
	part.CFrame = PARK
	part.Transparency = 1
	local shape = part:GetAttribute("Shape") or "block"
	partFree[shape] = partFree[shape] or {}
	table.insert(partFree[shape], part)
	stats.ownParts -= 1
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 44 else 96
	if cast.ownCount >= cap then
		return nil
	end
	local part = newPart(shape)
	cast.ownCount += 1
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		freePart(part)
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool, flipbook and beam wrappers ─────────────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	if not Pool then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120 -- leak guard only; casts end on the cast clock (G19)
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	stats.meshDenied += 1
	return nil
end

local function burst(cast, library, effect, opts)
	if not Flip then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT_SAND
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		noteError(h)
		return nil
	end
	if h then
		table.insert(cast.flips, h)
	end
	return h
end

local function hasSpecies(effect)
	return Library ~= nil and Library[LIB] ~= nil and Library[LIB][effect] ~= nil
end

-- A species slam or crater burst; until the species sheets land, the shared Impact pair stands in (logged as a
-- stand-in, never shipped).
local function stoneBurst(cast, effect, at, size, tint)
	if hasSpecies(effect) then
		-- `size` is the move's nominal size (CairnSlam 30, HouseFall 90 = the authored scale); the bake's cell is
		-- `studs` across at the authored scale, so a nominal call plays the simulation at its authored size.
		local entry = Library[LIB][effect]
		local nominal = if effect == "HouseFall" then 90 else 30
		return burst(cast, LIB, effect, { at = at, size = (entry.studs or nominal) * size / nominal, color = tint or TINT_SAND })
	end
	cast.standIns = (cast.standIns or 0) + 1
	burst(cast, "Impact", "BrickBurst", { at = at, size = size * 0.7, color = tint or TINT_SAND })
	return burst(cast, "Impact", "DustColumn", { at = at, size = size * 0.6, color = tint or TINT_SAND })
end

local anchorPart
local function attachment(cast, position)
	if not anchorPart or not anchorPart.Parent then
		anchorPart = Instance.new("Part")
		anchorPart.Name = "S33BeamAnchors"
		anchorPart.Anchored, anchorPart.CanCollide, anchorPart.CanQuery, anchorPart.CanTouch = true, false, false, false
		anchorPart.Transparency, anchorPart.CastShadow = 1, false
		anchorPart.Size = Vector3.one * 0.2
		anchorPart.CFrame = CFrame.identity
		anchorPart.Parent = getFolder()
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = anchorPart
	if cast then
		table.insert(cast.attachments, a)
	end
	return a
end

-- A thin telekinetic thread (moss teal, the shared BeamStrip bake) between two attachments.
local function thread(cast, a0, a1, width, opts)
	if not Flip then
		return nil
	end
	opts = opts or {}
	local o = { width = width or 0.35, textureSpeed = opts.textureSpeed or 2.4, color = TINT_TEAL, castId = cast.id,
		quality = qualityOf(cast), speciesId = KIT_ID, curveSize0 = opts.curveSize0, curveSize1 = opts.curveSize1 }
	local ok, h = pcall(Flip.Beam, "Energy", "BeamStrip", a0, a1, o)
	if not ok then
		noteError(h)
		return nil
	end
	if h then
		table.insert(cast.beams, h)
	end
	return h
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- Point an attachment's Axis (its X) along `axis`, so a Beam bows that way (CurveSize0/1).
local function placeAttachment(a, position, axis)
	local x = if axis then axis.Unit else UP
	local y = if math.abs(x.Y) > 0.9 then Vector3.xAxis else UP
	local z = x:Cross(y).Unit
	y = z:Cross(x).Unit
	a.WorldCFrame = CFrame.fromMatrix(position, x, y, z)
end

-- ── Scheduler: events fire once at their time; elements update until they return false ─────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

-- ── Stones: studded sandstone boulders, standing stones and the house-sized boulder (law 9: summoned brick) ──────
-- Each kind is a few rotated facet blocks, an olive moss cap and studs, in unit size (1 = the stone's diameter, or
-- its height for a standing stone). Reduced Effects drops the studs.
local KINDS = {
	round = {
		{ "block", Vector3.new(0, 0, 0), Vector3.new(1, 0.8, 0.92), Vector3.new(8, 20, 6), SAND_LIGHT },
		{ "block", Vector3.new(0.06, 0.04, -0.05), Vector3.new(0.86, 0.66, 0.84), Vector3.new(-14, -32, 12), SAND_DARK },
		{ "block", Vector3.new(-0.07, -0.12, 0.05), Vector3.new(0.78, 0.5, 0.76), Vector3.new(20, 58, -14), UNDER },
		{ "block", Vector3.new(0.02, 0.38, 0), Vector3.new(0.66, 0.14, 0.6), Vector3.new(5, 14, -3), MOSS },
		{ "cyl", Vector3.new(0.16, 0.47, 0.1), Vector3.new(0.08, 0.15, 0.15), Vector3.new(0, 0, 90), STUD, true },
		{ "cyl", Vector3.new(-0.12, 0.47, -0.12), Vector3.new(0.08, 0.15, 0.15), Vector3.new(0, 0, 90), STUD, true },
		{ "seam", Vector3.new(0, 0.02, 0), Vector3.new(1.05, 0.13, 0.97), Vector3.new(8, 20, 6), CORE },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(0.13, 0.84, 0.97), Vector3.new(8, 20, 6), CORE },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(1.05, 0.84, 0.12), Vector3.new(8, 20, 6), CORE },
	},
	menhir = {
		{ "block", Vector3.new(0, 0, 0), Vector3.new(0.56, 1, 0.42), Vector3.new(0, 0, 2), SAND_LIGHT },
		{ "block", Vector3.new(0.04, -0.08, 0.02), Vector3.new(0.5, 0.8, 0.47), Vector3.new(0, 20, -3), SAND_DARK },
		{ "block", Vector3.new(-0.03, -0.38, -0.02), Vector3.new(0.6, 0.22, 0.48), Vector3.new(0, -12, 4), UNDER },
		{ "block", Vector3.new(0, 0.5, 0), Vector3.new(0.5, 0.09, 0.4), Vector3.new(0, 8, 3), MOSS },
		{ "cyl", Vector3.new(0.12, 0.55, 0.06), Vector3.new(0.045, 0.09, 0.09), Vector3.new(0, 0, 90), STUD, true },
		{ "cyl", Vector3.new(-0.12, 0.55, -0.06), Vector3.new(0.045, 0.09, 0.09), Vector3.new(0, 0, 90), STUD, true },
		{ "seam", Vector3.new(0, 0.12, 0), Vector3.new(0.59, 0.05, 0.45), Vector3.new(0, 0, 2), CORE },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(0.05, 0.96, 0.45), Vector3.new(0, 0, 2), CORE },
	},
	house = {
		{ "block", Vector3.new(0, 0, 0), Vector3.new(1, 0.78, 0.94), Vector3.new(6, 12, 4), SAND_LIGHT },
		{ "block", Vector3.new(0.08, 0.06, -0.06), Vector3.new(0.84, 0.7, 0.86), Vector3.new(-12, -28, 10), SAND_DARK },
		{ "block", Vector3.new(-0.1, -0.14, 0.08), Vector3.new(0.8, 0.48, 0.78), Vector3.new(18, 50, -12), UNDER },
		{ "block", Vector3.new(0.18, 0.1, 0.16), Vector3.new(0.5, 0.5, 0.5), Vector3.new(30, 35, 20), STONE },
		{ "block", Vector3.new(-0.2, 0.05, -0.15), Vector3.new(0.46, 0.46, 0.5), Vector3.new(-25, 70, 15), STONE },
		{ "block", Vector3.new(0.02, 0.37, 0), Vector3.new(0.7, 0.14, 0.64), Vector3.new(4, 10, -2), MOSS },
		{ "cyl", Vector3.new(0.18, 0.46, 0.12), Vector3.new(0.06, 0.12, 0.12), Vector3.new(0, 0, 90), STUD, true },
		{ "cyl", Vector3.new(-0.16, 0.46, -0.1), Vector3.new(0.06, 0.12, 0.12), Vector3.new(0, 0, 90), STUD, true },
		{ "cyl", Vector3.new(0.02, 0.46, 0.2), Vector3.new(0.06, 0.12, 0.12), Vector3.new(0, 0, 90), STUD, true },
		{ "seam", Vector3.new(0, 0.02, 0), Vector3.new(1.04, 0.1, 0.96), Vector3.new(6, 12, 4), CORE },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(0.1, 0.8, 0.96), Vector3.new(6, 12, 4), CORE },
	},
	lichen = {
		{ "block", Vector3.new(0, 0.02, 0), Vector3.new(1, 0.74, 0.92), Vector3.new(8, 20, 6), SAND_LIGHT },
		{ "block", Vector3.new(0.08, 0.1, -0.05), Vector3.new(0.84, 0.62, 0.84), Vector3.new(-14, -32, 12), LICHEN },
		{ "block", Vector3.new(-0.04, -0.2, 0.04), Vector3.new(0.92, 0.46, 0.9), Vector3.new(6, 50, -6), DEEP_UMBER },
		{ "block", Vector3.new(-0.12, 0.08, 0.14), Vector3.new(0.6, 0.5, 0.56), Vector3.new(24, 64, -18), SAND },
		{ "block", Vector3.new(0.02, 0.37, 0), Vector3.new(0.78, 0.16, 0.72), Vector3.new(5, 14, -3), MOSS },
		{ "cyl", Vector3.new(0.18, 0.47, 0.1), Vector3.new(0.07, 0.14, 0.14), Vector3.new(0, 0, 90), STUD, true },
		{ "cyl", Vector3.new(-0.14, 0.47, -0.12), Vector3.new(0.07, 0.14, 0.14), Vector3.new(0, 0, 90), STUD, true },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(1.03, 0.1, 0.95), Vector3.new(8, 20, 6), CORE },
		{ "seam", Vector3.new(0, 0, 0), Vector3.new(0.1, 0.8, 0.95), Vector3.new(8, 20, 6), CORE },
	},
	pebble = {
		{ "block", Vector3.new(0, 0, 0), Vector3.new(1, 0.72, 0.9), Vector3.new(10, 25, 8), STONE },
		{ "block", Vector3.new(0.05, 0.12, 0), Vector3.new(0.7, 0.4, 0.66), Vector3.new(-12, -30, 10), SAND },
	},
}

KINDS.cairn = KINDS.round -- R's stack: the round stone's parts, drawn as a CairnSlab

-- Soft-hero retrofit (G08): each stone's body facets are one F4a rock mesh (MeshKit: BoulderRound, BoulderAngular for
-- the pebbles, Menhir, CairnSlab for the R stack), fitted to the body block's box; its moss cap and Neon seams stay
-- parts and its studs go (no studs on mesh rocks). meshOf(name, opts) -> pool handle or nil; nil keeps the old blocks.
local STONE_MESH = { round = "BoulderRound", house = "BoulderRound", lichen = "BoulderRound", pebble = "BoulderAngular",
	menhir = "Menhir", cairn = "CairnSlab" }
local STONE_FIT = { round = Vector3.new(1.08, 1.08, 1.08), house = Vector3.new(1.1, 1.12, 1.08), lichen = Vector3.new(1.08, 1.1, 1.08),
	pebble = Vector3.new(1.05, 1.1, 1.05), menhir = Vector3.new(1.15, 1, 1.12), cairn = Vector3.new(1.05, 1.0, 1.04) }

local Stone = {}
Stone.__index = Stone

-- make(shape) -> Part or nil; d = diameter (height for "menhir"); squash scales the stone vertically.
function Stone.new(make, d, kind, reduced, squash, yaw, plain, meshOf)
	local self = setmetatable({ d = d, kind = kind, parts = {}, alpha = 0, squash = squash or 1, yaw = yaw or 0, frame = PARK }, Stone)
	local defs = KINDS[kind] or KINDS.round
	local meshName = STONE_MESH[kind]
	if meshOf and meshName and MeshKit then
		local h = meshOf(meshName, { color = defs[1][5], material = Enum.Material.SmoothPlastic, outline = true, transparency = 1,
			size = Vector3.one })
		if h then
			if MeshKit.Get(meshName) and MeshKit.Get(meshName).kind ~= "brick" then
				h.Part.Material = Enum.Material.SmoothPlastic
			end
			self.mesh = { h = h, name = meshName, size = defs[1][3] * (STONE_FIT[kind] or Vector3.one), rot = CFrame.Angles(rad(defs[1][4].X), rad(defs[1][4].Y), rad(defs[1][4].Z)) }
		end
	end
	self.extras = {}
	for _, def in defs do
		local seam = def[1] == "seam"
		local body = self.mesh and ((def[1] == "block" and def[5] ~= MOSS) or def[6])
		local extra = nil
		if self.mesh and not body and not (plain and seam) then
			local name = if seam then "GlassPane" else "BoulderRound"
			local h = meshOf(name, { color = def[5], material = if seam then Enum.Material.Neon else Enum.Material.SmoothPlastic,
				outline = false, transparency = 1, size = Vector3.one })
			if h then
				extra = { h = h, name = name, off = def[2], size = def[3], seam = seam, rot = CFrame.Angles(rad(def[4].X), rad(def[4].Y), rad(def[4].Z)) }
				table.insert(self.extras, extra)
			end
		end
		if not extra and not (reduced and def[6]) and not (plain and seam) and not body then
			local part = make(if seam then "block" else def[1])
			if part then
				part.Color = def[5]
				part.Material = if seam then Enum.Material.Neon else Enum.Material.SmoothPlastic
				table.insert(self.parts, { part = part, off = def[2], size = def[3], rot = CFrame.Angles(rad(def[4].X), rad(def[4].Y), rad(def[4].Z)) })
			end
		end
	end
	self:SetSize(d)
	return self
end

function Stone:SetSize(d)
	self.d = math.max(0.05, d)
	local sq = self.squash
	local m = self.mesh
	if m then
		local s = m.size * self.d
		local size = Vector3.new(math.max(0.05, s.X), math.max(0.05, s.Y * sq), math.max(0.05, s.Z))
		if size ~= m.cur then
			m.cur = size
			m.h:SetSize(size)
			m.pivot = CFrame.new(MeshKit.PivotLocal(m.name, size))
		end
	end
	for _, e in self.extras or {} do
		local s = e.size * self.d
		local box = Vector3.new(math.max(0.05, s.X), math.max(0.05, s.Y * sq), math.max(0.05, s.Z))
		local turn, size = CFrame.identity, box
		if e.seam then -- a pane's thin axis is its Z
			if box.Y <= box.X and box.Y <= box.Z then
				turn, size = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.zAxis), Vector3.new(box.X, box.Z, box.Y)
			elseif box.X <= box.Z then
				turn, size = CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.yAxis), Vector3.new(box.Z, box.Y, box.X)
			end
		end
		if size ~= e.cur then
			e.cur = size
			e.h:SetSize(size)
			e.local_ = turn * CFrame.new(MeshKit.PivotLocal(e.name, size))
		end
	end
	for _, p in self.parts do
		local s = p.size * self.d
		p.part.Size = Vector3.new(math.max(0.05, s.X), math.max(0.05, s.Y * (if p.part.Shape == Enum.PartType.Cylinder then 1 else sq)), math.max(0.05, s.Z))
	end
end

function Stone:Pivot(cf)
	self.frame = cf
	local d, sq = self.d, self.squash
	local base = cf * CFrame.Angles(0, self.yaw, 0)
	local m = self.mesh
	if m and not m.h.released then
		m.h:PivotTo(base * m.rot * m.pivot)
		m.h:SetTransparency(self.alpha)
	end
	for _, e in self.extras or {} do
		if not e.h.released then
			local o = e.off * d
			e.h:PivotTo(base * CFrame.new(o.X, o.Y * sq, o.Z) * e.rot * e.local_)
			e.h:SetTransparency(self.alpha)
		end
	end
	for _, p in self.parts do
		local o = p.off * d
		p.part.CFrame = base * CFrame.new(o.X, o.Y * sq, o.Z) * p.rot
		p.part.Transparency = self.alpha
	end
end

function Stone:SetAlpha(a)
	self.alpha = clamp01(a)
	if self.mesh and not self.mesh.h.released then
		self.mesh.h:SetTransparency(self.alpha)
	end
	for _, e in self.extras or {} do
		if not e.h.released then
			e.h:SetTransparency(self.alpha)
		end
	end
	for _, p in self.parts do
		p.part.Transparency = self.alpha
	end
end

function Stone:Hide()
	if self.mesh and not self.mesh.h.released then
		self.mesh.h:PivotTo(PARK)
	end
	for _, e in self.extras or {} do
		if not e.h.released then
			e.h:PivotTo(PARK)
		end
	end
	for _, p in self.parts do
		p.part.CFrame = PARK
	end
end

-- Half its height (centre to bottom), for resting a stone on the floor.
function Stone:Half()
	local k = KINDS[self.kind] or KINDS.round
	return self.d * k[1][3].Y * 0.5 * self.squash
end

function Stone:Top()
	return self.frame.Position.Y + self:Half()
end

local function castStone(cast, d, kind, squash, yaw)
	return Stone.new(function(shape)
		return ownPart(cast, shape)
	end, d, kind, qualityOf(cast) == "Reduced", squash, yaw, nil, function(name, opts)
		return acquire(cast, name, opts)
	end)
end

-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────────────────
local function companion(userId)
	local f = Workspace:FindFirstChild("EchowingCompanions")
	if not f then
		return nil
	end
	for _, model in f:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == KIT_ID then
			return model
		end
	end
	return nil
end

local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
	if found and found:IsA("Attachment") then
		return found
	elseif found and found:IsA("Bone") then
		local cf = found.TransformedWorldCFrame
		return { WorldPosition = cf.Position, WorldCFrame = cf, Parent = found.Parent }
	end
	return nil
end

-- The model's root frame: the atlas body's PrimaryPart, else the rig's pivot.
local function pivotOf(model)
	if not model then
		return nil
	end
	return if model.PrimaryPart then model.PrimaryPart.CFrame else model:GetPivot()
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

local function modelFor(cast)
	if cast.casterKind ~= "pet" then
		return nil
	end
	local model = cast.model
	if not model or not model.Parent then
		model = companion(cast.userId)
		cast.model = model
	end
	return model
end

-- Caster root frame (pet PrimaryPart or avatar HumanoidRootPart).
local function casterFrame(cast)
	if cast.casterKind == "pet" then
		local model = modelFor(cast)
		return pivotOf(model)
	end
	local _, _, root = avatarParts(cast.userId)
	return root and root.CFrame
end

-- The head (pet: PortraitAim on the head; avatar: the casting hand), the point a thrust starts from.
local function headPoint(cast)
	if cast.casterKind == "pet" then
		local a = findAttachment(modelFor(cast), "PortraitAim")
		if a then
			return a.WorldPosition
		end
	else
		local _, hand = avatarParts(cast.userId)
		if hand then
			return hand.Position
		end
	end
	local root = casterFrame(cast)
	return (root and root.Position or cast.casterFloor + UP * 3) + cast.dir * 2
end

-- ── The boulder stack (hook: Balance). One per caster, handed from cast to cast so a string never blinks ────────
local PET_STACK = { 2.4, 2.1, 1.85, 1.6, 1.4 }
local holdSerial = 0
local Holder = {}
Holder.__index = Holder

local function holderKey(cast)
	return tostring(cast.userId) .. ":" .. cast.casterKind
end

function Holder.new(cast)
	local self = setmetatable({ key = holderKey(cast), kind = cast.casterKind, userId = cast.userId, parts = {}, stones = {},
		shown = 5, scale = if cast.casterKind == "pet" then 1 else 0.48, glow = 0, alpha = 1 }, Holder)
	local make = function(shape)
		local part = newPart(shape)
		table.insert(self.parts, part)
		return part
	end
	holdSerial += 1
	self.poolId = "S33hold" .. holdSerial
	self.handles = {}
	local meshOf = function(name, opts)
		if not Pool then
			return nil
		end
		opts.castId, opts.quality, opts.lifetime, opts.cframe = self.poolId, "Full", math.huge, PARK
		local ok, h = pcall(Pool.Acquire, name, opts)
		if ok and h then
			table.insert(self.handles, h)
			return h
		end
		return nil
	end
	for i = 1, 5 do
		self.stones[i] = Stone.new(make, PET_STACK[i] * self.scale, "round", false, 0.8, i * 1.7, true, meshOf)
	end
	return self
end

-- Base frame of the stack: just above the shell's CastOrigin (pet) or over the casting hand (avatar).
function Holder:Base()
	if self.kind == "pet" then
		local model = companion(self.userId)
		local a = findAttachment(model, "CastOrigin")
		if a then
			local yaw = pivotOf(model).Rotation
			return CFrame.new(a.WorldPosition + UP * 0.55) * yaw
		end
		return nil
	end
	local _, hand, root = avatarParts(self.userId)
	if hand and root then
		return CFrame.new(hand.Position + UP * 1.3) * root.CFrame.Rotation
	end
	return nil
end

-- Frame of stack stone i (1 = bottom) at time `now`: a gentle balancing sway that grows with height.
function Holder:StoneFrame(i, now, base)
	base = base or self:Base()
	if not base then
		return nil
	end
	local y = 0
	for j = 1, i - 1 do
		y += self.stones[j]:Half() * 2 * 0.92
	end
	y += self.stones[i]:Half()
	local sway = math.sin(now * 1.7 + i * 0.9) * (1.5 + i * 1.1)
	local lean = math.cos(now * 1.3 + i * 1.4) * (0.6 + i * 0.5)
	return base * rot(lean, 0, sway) * CFrame.new(0, y, 0)
end

-- Take the top n shown stones off the stack: returns { { frame, size } } (top first) for the cast's own stones.
function Holder:Take(n, now)
	local out = {}
	local base = self:Base()
	for _ = 1, n do
		if self.shown <= 0 then
			break
		end
		local stone = self.stones[self.shown]
		local frame = self:StoneFrame(self.shown, now, base) or CFrame.new(0, -4096, 0)
		table.insert(out, { frame = frame, size = stone.d })
		self.shown -= 1
	end
	return out
end

function Holder:Give(n)
	self.shown = math.min(5, self.shown + n)
end

-- World point where the next caught stone lands (the current top of the stack).
function Holder:CatchPoint(now)
	local i = math.min(5, self.shown + 1)
	local frame = self:StoneFrame(i, now)
	return frame and frame.Position or nil
end

function Holder:Step(now)
	local base = self:Base()
	for i, stone in self.stones do
		if base and i <= self.shown and self.alpha > 0 then
			stone.alpha = 1 - self.alpha
			stone:Pivot(self:StoneFrame(i, now, base))
		else
			stone:Hide()
		end
	end
	local floorY = if base then base.Position.Y - 6 else 0
	for _, part in self.parts do
		law11Part(part, floorY)
	end
	for _, h in self.handles do
		law11Handle(h, floorY)
	end
end

function Holder:Destroy()
	for _, part in self.parts do
		freePart(part)
	end
	table.clear(self.parts)
	for _, h in self.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(self.handles)
	holders[self.key] = nil
end

local function holderFor(cast)
	local key = holderKey(cast)
	local h = holders[key]
	if not h then
		h = Holder.new(cast)
		holders[key] = h
	end
	h.owner = cast.id
	h.releasedAt = nil
	h.alpha = 1
	local hook = cast.k.hook and cast.k.hook.balance
	if type(hook) == "table" and type(hook.before) == "number" then
		h.shown = clamp(math.floor(hook.before + 0.5), 0, 5) -- the server's stack before this cast's throw
	end
	cast.holder = h
	return h
end

-- ── Cast performance: the AtlasPetRig body (S50 seam), keyed by channel ──────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This runs after it
-- (Character + 2) only while an S33 cast is active: every group turns about its own pivot, children follow, and a
-- root motion can lift or rear the whole body. Model axes: -Z forward, +X right; positive pitch raises the front.
local rigs = setmetatable({}, { __mode = "k" })

local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation or not art or not model.PrimaryPart then
		return nil
	end
	local groups, byPivot = {}, {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(pivot.Name)
		if motor and pieces then
			local g = { name = pivot.Name, pivot = pivot, parentPart = motor.Part0, pieces = {} }
			for _, part in pieces:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(g.pieces, part)
				end
			end
			byPivot[pivot] = g
			table.insert(groups, g)
		end
	end
	for _, g in groups do
		g.parent = byPivot[g.parentPart]
	end
	local function depth(g)
		local d, p = 0, g.parent
		while p do
			d += 1
			p = p.parent
		end
		return d
	end
	table.sort(groups, function(a, b)
		return depth(a) < depth(b)
	end)
	local parts, count = {}, 0
	for _, g in groups do
		count += 1 + #g.pieces
	end
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	rigs[model] = rig
	return rig
end

-- ── The skinned seam: CairnshellRig (rebuild b05) through BodyPlanPose, the S13 method ─────────────────────────
-- Rig group (the channel map's targets) -> { bone, weight }. A later rig change is an edit here.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	FaceJaw = { { "Head", 0.3 } },
	ForeL = { { "FrontL", 1 } },
	ForeR = { { "FrontR", 1 } },
	HindL = { { "HindL", 1 } },
	HindR = { { "HindR", 1 } },
	Tail = { { "TailBase", 1 } },
}
S33.BoneMap = BONE_MAP
local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local boneRigs = setmetatable({}, { __mode = "k" })
local function boneRigFor(model)
	local cached = boneRigs[model]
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
		boneRigs[model] = false
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(KIT_ID) then
		local ok, got = pcall(BodyPlanPose.Get, KIT_ID)
		profile = ok and got or nil
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
	for group, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[group] = rig.map[group] or {}
				table.insert(rig.map[group], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	boneRigs[model] = rig
	return rig
end

local function reposeBones(rig, motion)
	local deltas = {}
	for group, d in motion do
		if typeof(d) == "CFrame" and group ~= "root" then
			deltas[group] = d
		end
	end
	if motion.root then
		deltas.Body = motion.root * (deltas.Body or CFrame.identity) -- root motion rides the Body bone
	end
	local seen = {}
	for group, d in deltas do
		for _, entry in rig.map[group] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local local_ = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * local_
			else
				entry.bone.Transform = if seen[entry.bone] then entry.bone.Transform * local_ else local_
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3, [group] = CFrame }
local function applyPose(model, motion)
	if not model:FindFirstChild("Articulation") then
		local boneRig = boneRigFor(model)
		if boneRig then
			reposeBones(boneRig, motion)
		end
		return
	end
	local rig = rigOf(model)
	if not rig then
		return
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	if motion.root then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * motion.root * p:Inverse() * modelFrame:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m = motion[g.name]
		local d = parentDelta
		if m then
			local pv = g.pivot.CFrame
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * g.pivot.CFrame
		for _, piece in g.pieces do
			n += 1
			frames[n] = d * piece.CFrame
		end
	end
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- pose(motion, channel, cframe, weight): weighted composition per channel, mapped to the rig's group.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNELS[channel] or channel
	local piece = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * piece else piece
end

local function lift(motion, cf, w)
	if w <= 0.001 then
		return
	end
	motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(cf, math.min(w, 1.5))
end

-- Phase weights for a thrust: load over the wind-up, strike through release, recover after.
local function thrustWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(lin(t, w0, r - lead))
	local strike = smooth(lin(t, r - lead, r + ext))
	local recover = smooth(lin(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover)
end

-- ── Camera helpers (no opaque stone between the follow camera and the caster; no stone through the lens) ─────────
local function cameraClear(position, casterPos, radius)
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	local cam = camera.CFrame.Position
	local v = position - cam
	local dist = v.Magnitude
	local near = clamp01((dist - (radius or 3) - 2) / 8) -- through the lens
	local c = casterPos - cam
	if c.Magnitude > 1e-3 and dist < c.Magnitude + (radius or 3) then
		local cos = v.Unit:Dot(c.Unit)
		local cone = math.cos(rad(16)) -- inside the camera -> caster cone
		near = math.min(near, clamp01((cone - cos) / 0.05 + 0.15))
	end
	return near
end

-- ── Cast state and lifecycle ──────────────────────────────────────────────────────────────────────────────────
local M = {}

local function partAt(cast, index)
	for _, part in cast.parts do
		if part.index == index then
			return part
		end
	end
	return nil
end

local function partOrigin(cast, index)
	local fp = cast.fp
	if fp.parts and fp.parts[index] and typeof(fp.parts[index].origin) == "Vector3" then
		return fp.parts[index].origin
	end
	return fp.origin
end

-- ── Guard: the construct a full stack grants (a ring of small standing stones round the caster's feet) ──────────
local function guardFor(payload)
	local ownerId = payload.ownerId
	local cast = payload.castId and casts[payload.castId]
	local kind = if cast then cast.casterKind else "pet"
	local key = tostring(ownerId) .. ":" .. kind
	local duration = 2
	for _, target in payload.targets or {} do
		if type(target) == "table" and type(target.duration) == "number" then
			duration = math.max(0.5, target.duration)
		end
	end
	local g = guards[key]
	if g then
		g.untilAt = serverNow() + duration
		return
	end
	g = { key = key, ownerId = ownerId, kind = kind, untilAt = serverNow() + duration, started = serverNow(), parts = {}, stones = {} }
	local make = function(shape)
		local part = newPart(shape)
		table.insert(g.parts, part)
		return part
	end
	for i = 1, 6 do
		g.stones[i] = Stone.new(make, if kind == "pet" then 1.7 else 1.2, "round", false, 0.8, i * 1.1, true)
	end
	guards[key] = g
end

local function stepGuard(g, now)
	local frame
	if g.kind == "pet" then
		local model = companion(g.ownerId)
		frame = pivotOf(model)
	else
		local _, _, root = avatarParts(g.ownerId)
		frame = root and root.CFrame
	end
	local k = math.min(lin(now, g.started, g.started + 0.25), 1 - lin(now, g.untilAt - 0.3, g.untilAt))
	local floorY = 0
	for i, stone in g.stones do
		if frame and k > 0 then
			-- The real floor under the caster (a rig's pivot can sit at the floor, an avatar's root 3 above it): the
			-- shield stones float clear of the floor layer (bottom > floor + 3), so they are never drawn as floor art.
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip = { getFolder() }
			for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "EnemyActors" } do
				local f = Workspace:FindFirstChild(name)
				if f then
					table.insert(skip, f)
				end
			end
			for _, plr in Players:GetPlayers() do
				if plr.Character then
					table.insert(skip, plr.Character)
				end
			end
			params.FilterDescendantsInstances = skip
			-- Skip anything with a Humanoid (enemies, NPCs) and non-collidable art: re-cast past it, up to four times.
			local hit = Workspace:Raycast(frame.Position + UP * 3, -UP * 30, params)
			for _ = 1, 4 do
				local model = hit and hit.Instance:FindFirstAncestorWhichIsA("Model")
				if not hit or (hit.Instance.CanCollide and not (model and model:FindFirstChildWhichIsA("Humanoid"))) then
					break
				end
				table.insert(skip, if model and model:FindFirstChildWhichIsA("Humanoid") then model else hit.Instance)
				params.FilterDescendantsInstances = skip
				hit = Workspace:Raycast(frame.Position + UP * 3, -UP * 30, params)
			end
			local ground = if hit then hit.Position else frame.Position - UP * 3
			floorY = ground.Y
			local a = (i - 1) / 6 * 2 * PI + (now - g.started) * 0.9
			local r = if g.kind == "pet" then 5.2 else 3.4
			local h = (if g.kind == "pet" then 5.8 else 5.0) + math.sin((now - g.started) * 3 + i) * 0.3
			local p = Vector3.new(frame.Position.X + math.cos(a) * r, ground.Y + h * outBack(k), frame.Position.Z + math.sin(a) * r)
			stone.alpha = 0.05
			stone:Pivot(CFrame.new(p) * CFrame.Angles(0, -a, 0))
		else
			stone:Hide()
		end
	end
	for _, part in g.parts do
		law11Part(part, floorY)
	end
	if now > g.untilAt then
		for _, part in g.parts do
			freePart(part)
		end
		guards[g.key] = nil
	end
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────────────────
-- A flat ring on the floor from r0 to r1 between t0 and t1 (RingTorus, sandstone with an umber hull).
local function floorRing(cast, center, r0, r1, t0, t1, color, thick, layer)
	color = if color == nil or color == SAND then DEEP_UMBER else color
	local h = acquire(cast, "RingTorus", { material = Enum.Material.SmoothPlastic, color = color, outline = true, outlineColor = UMBER,
		size = Vector3.new(1, 0.104, 1) * 2 * math.max(0.5, r0) })
	if not h then
		return
	end
	element(cast, function(t)
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = lin(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(cast, layer or "floorRing", math.abs(r) * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 1.0) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(clamp01(k ^ 1.6))
		if k >= 1 then
			h:SetTransparency(1)
			return false
		end
		return true
	end)
end

-- A crater rim (pool CraterRim, studded slabs leaning out) that rises at t0 and holds until it sinks by t1.
local function craterRim(cast, center, diameter, t0, t1)
	local h = acquire(cast, "CraterRim", { material = Enum.Material.SmoothPlastic, color = SAND_DARK, outline = true, outlineColor = UMBER,
		size = Vector3.new(1, 0.22951, 0.96825) * diameter })
	if not h then
		return
	end
	local yaw = rot(0, hash(center.X + center.Z) * 360, 0)
	element(cast, function(t)
		if t < t0 then
			h:PivotTo(PARK)
			return true
		end
		local up = outBack(lin(t, t0, t0 + 0.14))
		local sink = ramp(t, t1 - 0.4, t1)
		local s = diameter * (0.6 + 0.4 * up)
		h:SetSize(Vector3.new(1, 0.22951, 0.96825) * s)
		h:PivotTo(CFrame.new(center + UP * (-0.3 - 2.2 * sink)) * yaw)
		local root = casterFrame(cast)
		local clear = if root then cameraClear(center + UP * 2, root.Position, s * 0.5) else 1
		h:SetTransparency(if sink >= 1 or clear < 0.6 then 1 else 0)
		stamp(cast, "crater", s * (1 - sink))
		return t < t1
	end)
end

-- A cast stone that flies home along a teal arc into the stack (the catch). Starts at `from` (a CFrame) at t0.
local function flyHome(cast, stone, from, t0, t1, layer)
	local holder = cast.holder
	local a0 = attachment(cast, from.Position)
	local a1 = attachment(cast, from.Position)
	local beam = nil
	local given = false
	local d0 = stone.d
	element(cast, function(t)
		if t < t0 then
			return true
		end
		local k = lin(t, t0, t1)
		local target = (holder and holder:CatchPoint(serverNow())) or (cast.casterFloor + UP * 6)
		local p0 = from.Position
		local liftH = math.max(4, (target.Y - p0.Y) * 0.5 + 5)
		local p = arcPoint(p0, target, liftH, easeOut(k, 1.6))
		stone:SetSize(d0 + (((holder and PET_STACK[math.min(5, holder.shown + 1)] * holder.scale) or 2) - d0) * smooth(k))
		stone:Pivot(CFrame.new(p) * from.Rotation * rot(k * 220, k * 90, 0))
		placeAttachment(a0, p0, UP)
		placeAttachment(a1, target, -UP)
		if not beam and k < 0.9 then
			beam = thread(cast, a0, a1, 0.3, { curveSize0 = liftH, curveSize1 = liftH })
		end
		stamp(cast, layer or "home", stone.d * (1 - k))
		if k >= 1 then
			if not given and holder then
				holder:Give(1)
				given = true
			end
			stone:Hide()
			if beam then
				stopFlip(beam)
				beam = nil
			end
			return false
		end
		return true
	end)
end

-- ── M1 · Scute drive: three slow head thrusts, each flinging a boulder from the stack ───────────────────────────
function M.M1(cast)
	local holder = holderFor(cast)
	local info = cast.info
	local W, Rl, C, T = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local beat = cast.beat or 1
	local fp = cast.fp
	local dir = cast.dir
	local origin = fp.origin or cast.casterFloor
	local rnd = rngFor(cast, beat)
	local reduced = qualityOf(cast) == "Reduced"
	local stone = castStone(cast, 2.2, "round", 0.86, rnd:NextNumber(0, 6))
	local took = nil
	local start = nil

	-- Wind-up (all beats): the top stone leaves the stack, swells and hovers ahead of the head.
	local function windup(t, size, hoverLift)
		if not took then
			took = holder:Take(1, serverNow())[1]
			start = if took then took.frame else CFrame.new(headPoint(cast) + UP * 2)
		end
		local k = smooth(lin(t, W, Rl))
		local hover = headPoint(cast) + dir * 2.4 + UP * (hoverLift or 1.2)
		stone:SetSize(2.2 + (size - 2.2) * k)
		stone:Pivot(CFrame.new(start.Position:Lerp(hover, k) + UP * math.sin(k * PI) * 1.5) * rot(0, k * 40, 0))
		stamp(cast, "stone", stone.d * k)
		return hover
	end

	if beat == 1 then
		-- 1 · RETURN: the stone skims straight down the lane, bouncing, then is hauled home high on a teal arc.
		local part = cast.parts[1]
		local sweep = (part and part.sweep) or { duration = 0.25, passes = 2 }
		local outEnd = C + sweep.duration
		local backEnd = C + sweep.duration * 2
		local length = fp.length or 45
		local laneEnd = origin + dir * (length - 2.5)
		local hover = nil
		local launched, turned = false, false
		local a0, a1 = attachment(cast, laneEnd), attachment(cast, laneEnd)
		local arcBeam = nil
		element(cast, function(t)
			if t < W then
				return true
			end
			if t < Rl then
				hover = windup(t, 6.2, 1.0)
				return true
			end
			hover = hover or headPoint(cast) + dir * 2.4
			if t < C then
				local k = lin(t, Rl, C)
				stone:Pivot(CFrame.new(hover:Lerp(origin + dir * 4 + UP * 2.6, k)))
				return true
			end
			if not launched then
				launched = true
				cue("ScuteThrust", cast, hover)
				burst(cast, "Impact", "SpeedCone", { at = CFrame.lookAlong(hover, dir), direction = dir, size = 14, color = TINT_SAND })
				burst(cast, "Impact", "ImpactFlash", { at = hover, size = 8, color = TINT_SAND })
			end
			if t < outEnd then
				local k = lin(t, C, outEnd)
				local d = 4 + (length - 6.5) * k
				local hop = math.abs(math.sin(k * PI * 3)) * 1.6
				local p = origin + dir * d + UP * (2.4 + hop)
				stone:Pivot(CFrame.new(p) * CFrame.fromAxisAngle(rightOf(dir), -k * 14))
				stamp(cast, "skim", stone.d)
				-- Skid dust where each bounce touches down.
				local touch = math.floor(k * 3)
				if touch ~= cast.lastTouch then
					cast.lastTouch = touch
					burst(cast, "Impact", "SkidDust", { at = floorAt(cast, p), direction = dir, size = 10, color = TINT_SAND })
				end
				return true
			end
			if not turned then
				turned = true
				burst(cast, "Impact", "ImpactFlash", { at = laneEnd + UP * 2.4, size = 10, color = TINT_SAND })
				burst(cast, "Impact", "RubbleSpray", { at = floorAt(cast, laneEnd), direction = dir, size = 16, color = TINT_SAND })
			end
			-- The return: a teal arc from the lane end to the shell, the stone riding it (apex about 9 over the lane).
			local target = holder:CatchPoint(serverNow()) or (cast.casterFloor + UP * 6)
			local p0 = laneEnd + UP * 2.4
			local liftH = 12
			placeAttachment(a0, p0, UP)
			placeAttachment(a1, target, -UP)
			if not arcBeam then
				arcBeam = thread(cast, a0, a1, 0.45, { curveSize0 = liftH, curveSize1 = liftH })
				if not reduced then
					burst(cast, "Energy", "EnergyMotes", { at = function()
						return stone.frame
					end, size = 8, color = TINT_TEAL, loopFor = math.max(0.1, backEnd - t) })
				end
			end
			local k = lin(t, outEnd, backEnd)
			local p = bezier(p0, p0 + UP * liftH, target + UP * liftH, target, k)
			stone:SetSize(6.2 + (PET_STACK[math.min(5, holder.shown + 1)] * holder.scale - 6.2) * smooth(lin(k, 0.6, 1)))
			stone:Pivot(CFrame.new(p) * rot(k * 300, 0, 0))
			stamp(cast, "returnArc", stone.d * (1 - k * 0.5))
			if k >= 1 then
				holder:Give(1)
				stone:Hide()
				if arcBeam then
					stopFlip(arcBeam)
					arcBeam = nil
				end
				return false
			end
			return true
		end)
	elseif beat == 2 then
		-- 2 · BARRAGE: the stone bursts in the air into a volley of chunks across the fan; they re-gather and fly home.
		local radius = fp.radius or 24
		local half = rad((fp.angle or 120) * 0.5)
		local burstAt = Rl + math.max(0.02, (C - Rl) * 0.3)
		local burstPoint = origin + dir * 6 + UP * 8.5
		local count = if reduced then 8 else 14
		local chunks = {}
		for i = 1, count do
			local a = -half + (2 * half) * ((i - 0.5) / count) + rnd:NextNumber(-0.06, 0.06)
			local d = (dir * math.cos(a) + rightOf(dir) * math.sin(a)).Unit
			local reach = radius * rnd:NextNumber(0.72, 0.98)
			chunks[i] = { stone = castStone(cast, rnd:NextNumber(1.0, 1.8), if i % 3 == 0 then "pebble" else "round", 0.8, rnd:NextNumber(0, 6)),
				dir = d, reach = reach, spin = rnd:NextNumber(200, 520), land = floorAt(cast, origin + d * reach) }
		end
		local gatherAt = C + 0.12
		local homeFrom = gatherAt + 0.12
		local burstDone = false
		local hover = nil
		element(cast, function(t)
			if t < W then
				return true
			end
			if t < Rl then
				hover = windup(t, 5.2, 1.6)
				return true
			end
			hover = hover or headPoint(cast) + dir * 2.4
			if t < burstAt then
				stone:Pivot(CFrame.new(hover:Lerp(burstPoint, smooth(lin(t, Rl, burstAt)))) * rot(t * 300, 0, 0))
				stamp(cast, "stone", stone.d)
				return true
			end
			if not burstDone then
				burstDone = true
				stone:Hide()
				cue("VolleyBurst", cast, burstPoint)
				burst(cast, "Energy", "Starburst", { at = burstPoint, size = 16, color = TINT_SAND, brightness = 2 })
				burst(cast, "Impact", "BrickBurst", { at = burstPoint, size = 16, color = TINT_SAND })
				burst(cast, "Impact", "RubbleSpray", { at = burstPoint - UP * 4, direction = dir, size = 22, color = TINT_SAND })
			end
			local alive = false
			for i, ch in chunks do
				local s = ch.stone
				if t < gatherAt then
					-- Out: from the burst point to the fan edge by the first damaging frame, then a short skid.
					local k = lin(t, burstAt, C)
					local p
					if k < 1 then
						p = burstPoint:Lerp(ch.land + UP * 0.8, easeOut(k, 1.4)) + UP * math.sin(k * PI) * 1.5
					else
						local s2 = lin(t, C, gatherAt)
						p = ch.land + ch.dir * (1.5 * easeOut(s2)) + UP * 0.8
					end
					s:Pivot(CFrame.new(p) * rot(t * ch.spin, i * 40, 0))
					stamp(cast, "volley", s.d)
					alive = true
				elseif t < homeFrom then
					-- The chunks lift and race back together over the fan's centre.
					local k = smooth(lin(t, gatherAt, homeFrom))
					local meet = origin + dir * 8 + UP * 5
					s:Pivot(CFrame.new((ch.land + ch.dir * 1.5 + UP * 0.8):Lerp(meet, k)) * rot(t * ch.spin, 0, 0))
					s:SetSize(s.d * (1 - 0.02))
					alive = true
				else
					s:Hide()
				end
			end
			if t >= homeFrom and not cast.reformed then
				cast.reformed = true
				local reformed = castStone(cast, 3.4, "round", 0.86, 1)
				burst(cast, "Energy", "EnergyMotes", { at = origin + dir * 8 + UP * 5, size = 8, color = TINT_TEAL })
				flyHome(cast, reformed, CFrame.new(origin + dir * 8 + UP * 5), homeFrom, math.max(homeFrom + 0.15, T - 0.04), "home")
			end
			return alive or t < homeFrom
		end)
	else
		-- 3 · METEOR (finisher): hurled up, swelling to 9 across, it slams the target from 16 and bounces home.
		local target = fp.origin or (cast.casterFloor + dir * 18)
		local radius = fp.radius or 13.6
		local D = 12.5
		local above = target + UP * 16
		local slammed = false
		local riseFrom = nil
		element(cast, function(t)
			if t < W then
				return true
			end
			local half = stone:Half()
			if t < Rl then
				-- Rise and arc over to above the target through the wind-up (the head rears up).
				if not took then
					took = holder:Take(1, serverNow())[1]
					riseFrom = if took then took.frame.Position else headPoint(cast) + UP * 2
				end
				local k = smooth(lin(t, W, Rl))
				stone:SetSize(2.2 + (D - 2.2) * k)
				stone:Pivot(CFrame.new(arcPoint(riseFrom, above, 10, k)) * rot(k * 140, k * 60, 0))
				stamp(cast, "finisherStone", stone.d)
				return true
			end
			if t < C then
				local k = easeIn(lin(t, Rl, C), 2.2)
				local floorY = floorAt(cast, target).Y
				stone:Pivot(CFrame.new(above:Lerp(Vector3.new(target.X, floorY + half - 0.6, target.Z), k)) * rot(140 + k * 30, 60, 0))
				stamp(cast, "finisherStone", stone.d)
				return true
			end
			if not slammed then
				slammed = true
				cue("FinisherSlam", cast, target)
				stoneBurst(cast, "CairnSlam", target, 30, TINT_SAND)
				burst(cast, "Impact", "ShockRingGround", { at = target, size = radius * 2.1, color = TINT_SAND })
				burst(cast, "Impact", "ImpactFlash", { at = target + UP * 3, size = 14, color = TINT_SAND })
				craterRim(cast, floorAt(cast, target), radius * 1.15, C, T)
				floorRing(cast, floorAt(cast, target), 2, radius, C, C + 0.3, SAND, 1.2, "slamRing")
			end
			-- Bounce up and settle, then fly home.
			local floorY = floorAt(cast, target).Y
			local bounce = math.sin(PI * lin(t, C, C + 0.2)) * 3
			local homeAt = C + 0.2
			if t < homeAt then
				stone:Pivot(CFrame.new(Vector3.new(target.X, floorY + half - 0.6 + bounce, target.Z)) * rot(170, 60, 0))
				stamp(cast, "finisherStone", stone.d)
				return true
			end
			flyHome(cast, stone, stone.frame, homeAt, math.max(homeAt + 0.15, T - 0.04), "home")
			return false
		end)
	end

	-- The white-hot core: the stone's leading face flares through contact (beat 2: the burst point).
	local paneSet = if Pane and Pane.Ready() then Pane.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID,
		colour = CORE, rim = CORE, edge = CORE, base = false, onError = noteError }) else nil
	local hotPane = paneSet and Pane.Add(paneSet, { colour = CORE, shell = 0, rimWidth = 0.5, edgeWidth = 0.4 })
	if hotPane then
		table.insert(cast.handles, hotPane.fill)
		table.insert(cast.handles, { Release = function()
			Pane.End(paneSet)
		end })
	end
	local hot = if hotPane then nil else ownPart(cast, "block")
	if hotPane then
		element(cast, function(t)
			local from = if beat == 2 then Rl else C - 0.06
			local k = envelope(t, from, C + 0.3, 0.04, 0.2)
			local at = stone.frame.Position
			if beat == 2 then
				at = (fp.origin or cast.casterFloor) + dir * 6 + UP * 8.5
			end
			if k <= 0 or at.Y < -1000 then
				Pane.Hide(hotPane)
				return t < C + 0.35
			end
			local d = if beat == 2 then 5 else stone.d
			local size = d * (0.5 + 0.3 * k)
			local centre = at + dir * (d * 0.42 + size * 0.15) + (if beat == 3 then -UP * (d * 0.3) else Vector3.zero)
			Pane.Place(hotPane, centre - UP * (size * 0.4), dir, size, size * 0.8, k)
			return t < C + 0.35
		end)
	end
	if hot then
		hot.Material = Enum.Material.Neon
		hot.Color = CORE
		element(cast, function(t)
			local from = if beat == 2 then Rl else C - 0.06
			local k = envelope(t, from, C + 0.3, 0.04, 0.2)
			local at = stone.frame.Position
			if beat == 2 then
				at = (fp.origin or cast.casterFloor) + dir * 6 + UP * 8.5
			end
			if k <= 0 or at.Y < -1000 then
				hot.CFrame = PARK
				return t < C + 0.35
			end
			local d = if beat == 2 then 5 else stone.d
			local size = d * (0.5 + 0.3 * k)
			hot.Size = Vector3.new(size, size * 0.8, size * 0.3)
			hot.CFrame = CFrame.lookAlong(at + dir * (d * 0.42) + (if beat == 3 then -UP * (d * 0.3) else Vector3.zero), dir)
			hot.Transparency = 1 - k
			return t < C + 0.35
		end)
	end

	-- Performance: a slow head thrust (the neck drives the stone), forelegs braced; the finisher rears and slams.
	cast.perform = function(t, motion)
		local load, strike = thrustWeights(t, W, Rl, 0.12, 0.3)
		if beat == 3 then
			lift(motion, rot(12, 0, 0), load)
			lift(motion, rot(-5, 0, 0) * CFrame.new(0, -0.3, 0), strike)
			pose(motion, "head", rot(34, 0, 0), load)
			pose(motion, "head", rot(-30, 0, 0) * CFrame.new(0, 0, -0.6), strike)
			pose(motion, "foreL", rot(30, 0, 0), load)
			pose(motion, "foreR", rot(30, 0, 0), load)
			pose(motion, "foreL", rot(-12, 0, 0), strike)
			pose(motion, "foreR", rot(-12, 0, 0), strike)
		else
			local side = if beat == 2 then -1 else 1
			pose(motion, "head", rot(14, side * 10, 0) * CFrame.new(0, 0, 0.5), load)
			pose(motion, "head", rot(-8, -side * 6, 0) * CFrame.new(0, 0, -0.9), strike)
			pose(motion, "spine", rot(-3, side * 5, 0), load)
			pose(motion, "spine", rot(3, -side * 4, 0), strike)
			pose(motion, if side > 0 then "foreR" else "foreL", rot(-14, 0, 0), strike)
		end
		pose(motion, "jaw", rot(-12, 0, 0), strike)
		pose(motion, "tail", rot(10, 0, 0), strike)
	end
end

-- ── E · Cairn circle: five standing stones orbit at 22 and crush on three low passes ──────────────────────────
function M.E(cast)
	local holder = holderFor(cast)
	local info = cast.info
	local W, Rl, C, T = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local dir = cast.dir
	local centre = partOrigin(cast, 1) or cast.casterFloor
	local floorY = floorAt(cast, centre).Y
	local reduced = qualityOf(cast) == "Reduced"
	local passes = {}
	for i = 1, 3 do
		local part = partAt(cast, i)
		passes[i] = if part then part.at else C + (i - 1) * 0.45
	end
	local lastPass = passes[3]
	local RING = 19 -- stone centres; the 5-wide stones reach the D-M edge (22)
	local HEIGHT = 9 -- standing stones 9 tall
	local LIFT = 20 -- they rise 20 studs between passes
	local omega = 2 * PI / 3.2
	local theta0 = math.atan2(dir.Z, dir.X) + PI / 5
	local stones, beams, anchors = {}, {}, {}
	local took = nil
	local cols = {}
	for i = 1, 5 do
		stones[i] = castStone(cast, 2, "menhir", 1, 0)
		-- Each stone rides a heaving column of rock out of the floor (the circle is grounded, law 1) that drops back
		-- into the ground on every low pass.
		local a = acquire(cast, "HexColumns", { color = SAND_DARK, material = Enum.Material.SmoothPlastic, outline = true, transparency = 1, size = Vector3.one })
		local b = acquire(cast, "HexColumns", { color = STONE, material = Enum.Material.SmoothPlastic, outline = true, transparency = 1, size = Vector3.one })
		a = a or ownPart(cast, "block")
		b = b or ownPart(cast, "block")
		if a and typeof(a) == "Instance" then
			a.Color = SAND_DARK
		end
		if b and typeof(b) == "Instance" then
			b.Color = STONE
		end
		cols[i] = { a, b }
	end
	local shellA = attachment(cast, centre)
	local homeAt = lastPass + 0.16
	local slammed = {}

	-- Bottom clearance over the floor at time t: rise in the wind-up, slam at each pass, bob up 20 between.
	local function height(t)
		if t < W + 0.3 then
			return 5
		elseif t < Rl then
			return 5 + (LIFT - 5) * smooth(lin(t, W + 0.3, Rl))
		elseif t < passes[1] then
			return LIFT * (1 - easeIn(lin(t, Rl, passes[1]), 2))
		elseif t < lastPass then
			local i = if t < passes[2] then 1 else 2
			local u = lin(t, passes[i], passes[i + 1])
			return LIFT * math.sin(PI * u) ^ 0.7
		end
		return -0.4 * smooth(lin(t, lastPass, homeAt))
	end

	element(cast, function(t)
		if t < W then
			return true
		end
		if not took then
			took = holder:Take(5, serverNow())
			for i = 1, 5 do
				local a = attachment(cast, centre)
				anchors[i] = a
				if i == 1 or not reduced or i % 2 == 1 then
					beams[i] = thread(cast, shellA, a, 0.32)
				end
			end
		end
		local casterPos = (casterFrame(cast) or CFrame.new(centre)).Position
		local socket = findAttachment(modelFor(cast), "CastOrigin")
		shellA.WorldPosition = if socket then socket.WorldPosition else casterPos + UP * 4
		local h = height(t)
		local theta = theta0 + omega * (t - W)
		local alive = t < homeAt + 0.02
		local tallest = 0
		for i, s in stones do
			local a = theta + (i - 1) * 2 * PI / 5
			local slot = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * RING
			local p
			if t < W + 0.3 then
				-- Fly out from the stack to the slot, swelling into a standing stone.
				local from = (took[i] and took[i].frame.Position) or (casterPos + UP * 5)
				local k = smooth(lin(t, W, W + 0.3))
				s:SetSize(2 + (HEIGHT - 2) * k)
				p = arcPoint(from, Vector3.new(slot.X, floorY + h + s:Half(), slot.Z), 6, k)
			else
				s:SetSize(HEIGHT)
				p = Vector3.new(slot.X, floorY + h + s:Half(), slot.Z)
			end
			-- Stones face the centre (a stone circle), lean into the fall.
			local face = CFrame.lookAt(p, Vector3.new(centre.X, p.Y, centre.Z))
			local lean = if t > Rl and t < lastPass then -8 * math.cos(PI * 2 * lin(t, passes[1], passes[2])) else 0
			local clear = cameraClear(p, casterPos, 4)
			-- Cull the near arc (the follow camera sits on the ring, G5): stones on the camera's side of the circle fade out.
			local camera = Workspace.CurrentCamera
			local back = if camera then unitFlat(slot - centre):Dot(unitFlat(camera.CFrame.Position - centre)) else 0
			clear = math.min(clear, 1 - clamp01((back - 0.2) / 0.3))
			s.culled = clear < 0.5
			s.alpha = clamp01((1 - clear) * 0.95)
			s:Pivot(face * rot(lean, 0, 0))
			tallest = math.max(tallest, h + HEIGHT)
			-- The rock column under the stone, from the floor to its foot.
			local colH = math.max(0, p.Y - s:Half() - floorY + 0.6)
			for j = 1, 2 do
				local part = cols[i][j]
				if part then
					local w = if j == 1 then 4.4 else 3.4
					local size = Vector3.new(w, if j == 1 then colH else colH * 0.98, w * 0.8)
					local cf = CFrame.new(Vector3.new(p.X, floorY + size.Y * 0.5 - 0.3, p.Z)) * face.Rotation * rot(0, j * 17, 0)
					if typeof(part) ~= "Instance" then
						if part.released then
							continue
						elseif colH > 0.4 and t >= W + 0.24 then
							local hs = Vector3.new(w * 1.1, size.Y, w * 0.9) -- the hex columns fill a little less of their box
							part:SetSize(hs)
							part:PivotTo(cf * CFrame.new(MeshKit.PivotLocal("HexColumns", hs)))
							part:SetTransparency(s.alpha)
						else
							part:PivotTo(PARK)
						end
					elseif colH > 0.4 and t >= W + 0.24 then
						part.Size = size
						part.CFrame = cf
						part.Transparency = s.alpha
					else
						part.CFrame = PARK
					end
				end
			end
			if anchors[i] then
				anchors[i].WorldPosition = p + UP * (HEIGHT * 0.3)
			end
		end
		stamp(cast, "stones", tallest)
		-- The three low passes: every stone crushes its spot; a ring sweeps inward across the disc.
		for n = 1, 3 do
			if t >= passes[n] and not slammed[n] then
				slammed[n] = true
				cue("CairnCrush", cast, centre)
				for i, s in stones do
					local pos = s.frame.Position
					if not s.culled and (not reduced or i % 2 == 1) then
						stoneBurst(cast, "CairnSlam", Vector3.new(pos.X, floorY, pos.Z), if n == 3 then 34 else 26, TINT_SAND)
					end
				end
				floorRing(cast, Vector3.new(centre.X, floorY, centre.Z), 22, 3, passes[n], passes[n] + 0.3, SAND, 1.4, "crushRing")
				if n == 3 then
					burst(cast, "Impact", "ShockRingGround", { at = Vector3.new(centre.X, floorY, centre.Z), size = 46, color = TINT_SAND })
				end
			end
		end
		if t >= homeAt and not cast.homeBound then
			cast.homeBound = true
			for _, pair in cols do
				for j = 1, 2 do
					if pair[j] then
						pair[j].CFrame = PARK
					end
				end
			end
			for i, s in stones do
				if beams[i] then
					stopFlip(beams[i])
					beams[i] = nil
				end
				flyHome(cast, s, s.frame, homeAt + (i - 1) * 0.06, math.min(T - 0.05, homeAt + 0.5 + (i - 1) * 0.06), "home")
			end
			return false
		end
		return alive
	end)

	-- Performance: the tortoise rears and conducts the circle, stamping its forelegs on every low pass.
	cast.perform = function(t, motion)
		local rear = smooth(lin(t, W, Rl)) * (1 - smooth(lin(t, lastPass, lastPass + 0.3)))
		local stomp = 0
		for n = 1, 3 do
			stomp = math.max(stomp, envelope(t, passes[n] - 0.08, passes[n] + 0.18, 0.08, 0.18))
		end
		motion.rootPivot = Vector3.new(0, 0, 2.6)
		lift(motion, rot(18, 0, 0) * CFrame.new(0, 0.6, 0), rear * (1 - stomp))
		lift(motion, rot(-4, 0, 0) * CFrame.new(0, -0.3, 0), stomp)
		lift(motion, rot(0, 22 * math.sin((t - W) * 2.2), 0), rear)
		pose(motion, "foreL", rot(48, 0, -10), rear * (1 - stomp))
		pose(motion, "foreR", rot(48, 0, 10), rear * (1 - stomp))
		pose(motion, "foreL", rot(-10, 0, 0), stomp)
		pose(motion, "foreR", rot(-10, 0, 0), stomp)
		pose(motion, "head", rot(22, 0, 0), rear)
		pose(motion, "head", rot(-18, 0, 0), stomp)
		pose(motion, "jaw", rot(-14, 0, 0), stomp)
		pose(motion, "tail", rot(-12, 0, 0), rear)
	end
end

-- ── F · Counterweight: a huge boulder drops on the near end of a stone plank; the far end flips up ──────────────
function M.F(cast)
	local holder = holderFor(cast)
	local info = cast.info
	local W, Rl, C, T = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local fp = cast.fp
	local dir = cast.dir
	local origin = fp.origin or cast.casterFloor
	local length = fp.length or 70
	local width = fp.width or 20
	local sweepDur = (fp.sweep and fp.sweep.duration) or 0.3
	local reduced = qualityOf(cast) == "Reduced"
	local floorY = floorAt(cast, origin).Y
	local FULCRUM, FULCRUM_H = 15, 2.6
	local NEAR = 7
	local SEG = 8
	local nSeg = math.floor((length - 3 - FULCRUM) / SEG + 0.5) -- far arm segments (57 studs)
	local segs = {}
	local plankW = math.min(width * 0.8, 16)
	for i = 1, nSeg + 1 do
		segs[i] = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = if i % 2 == 0 then SAND else SAND_DARK,
			outline = false, size = Vector3.new(plankW, 1.4, SEG) })
	end
	local wedge = ownPart(cast, "wedge")
	if wedge then
		wedge.Color = UNDER
		wedge.Size = Vector3.new(plankW * 0.6, FULCRUM_H, 4)
	end
	local boulder = castStone(cast, 2.2, "round", 0.9, 0.7)
	local D = 7
	local took = nil
	local strips = {}
	for i = 2, nSeg + 1 do
		local strip = ownPart(cast, "block")
		if strip then
			strip.Material = Enum.Material.Neon
			strip.Color = CORE
		end
		strips[i] = strip
	end
	local tipGlow = ownPart(cast, "block")
	if tipGlow then
		tipGlow.Material = Enum.Material.Neon
		tipGlow.Color = CORE
	end
	local fulcrum = Vector3.new(origin.X, floorY, origin.Z) + dir * FULCRUM + UP * FULCRUM_H
	local nearEnd = fulcrum - dir * (FULCRUM - NEAR)
	local above = nearEnd + UP * 22
	local landed, tipped = false, false
	local FLIP = 38

	-- The far arm's angle (degrees, up positive) at lane distance `along`: the flip races out along the plank in step
	-- with the server sweep, overshoots, settles and lies down in the tail.
	local function farAngle(t, along)
		local rest = -math.deg(math.atan(FULCRUM_H / (length - 3 - FULCRUM)))
		if t < C then
			return rest
		end
		local delay = sweepDur * clamp01((along - FULCRUM) / (length - FULCRUM))
		local k = lin(t, C + delay * 0.6, C + delay * 0.6 + 0.14)
		local up = FLIP * outBack(k)
		local settle = smooth(lin(t, C + 0.55, T - 0.15))
		return rest + (up - rest) * (1 - settle) + 0 * settle
	end

	element(cast, function(t)
		if t < W then
			return true
		end
		local rise = outBack(lin(t, W, W + 0.25))
		local sink = smooth(lin(t, T - 0.25, T))
		local lower = (1 - rise) * 2 + sink * 2.5
		-- Plank: near arm (one segment) and the far arm chain.
		local nearAng = rad(-farAngle(t, FULCRUM + 1))
		local p = fulcrum - UP * lower
		local nearDir = (-dir * math.cos(nearAng) + UP * math.sin(nearAng)).Unit
		local nearMid = p + nearDir * ((FULCRUM - NEAR) * 0.5)
		if segs[1] then
			segs[1]:SetSize(Vector3.new(plankW, 1.4, FULCRUM - NEAR))
			segs[1]:PivotTo(CFrame.lookAlong(nearMid, -nearDir))
		end
		local cursor = p
		local along = FULCRUM
		local tipTop = 0
		for i = 2, nSeg + 1 do
			local a = rad(farAngle(t, along + SEG * 0.5))
			local d = (dir * math.cos(a) + UP * math.sin(a)).Unit
			local mid = cursor + d * (SEG * 0.5)
			local thick = if i >= nSeg then 2.6 else 1.6
			local frame = CFrame.lookAlong(mid, d)
			if segs[i] then
				segs[i]:SetSize(Vector3.new(plankW + (if i >= nSeg then 3 else 0), thick, SEG))
				segs[i]:PivotTo(frame)
			end
			local strip = strips[i]
			if strip then
				-- A white-hot telekinetic seam races out along the arm with the flip.
				local lit = t >= C + sweepDur * clamp01((along - FULCRUM) / (length - FULCRUM)) * 0.6 and t < T - 0.3
				strip.Size = Vector3.new(2.6, 0.4, SEG * 0.92)
				strip.CFrame = frame * CFrame.new(0, thick * 0.5 + 0.12, 0)
				strip.Transparency = if lit then 0 else 1
			end
			cursor = cursor + d * SEG
			along += SEG
			tipTop = math.max(tipTop, cursor.Y - floorY)
			if i == nSeg + 1 and tipGlow then
				-- The flipping far edge carries a white-hot telekinetic rim (the leading edge of the launch).
				tipGlow.Size = Vector3.new(plankW + 4, 4.2, 2.6)
				tipGlow.CFrame = CFrame.lookAlong(cursor - d * 0.35, d)
				tipGlow.Transparency = if t >= C - 0.05 then 0 else 0.6
			end
		end
		if wedge then
			wedge.CFrame = CFrame.lookAlong(fulcrum - UP * (FULCRUM_H * 0.5 + lower), -dir)
			wedge.Transparency = 0
		end
		stamp(cast, "plank", tipTop)
		if t >= C and not tipped and tipTop > 18 then
			tipped = true
			burst(cast, "Impact", "RubbleSpray", { at = floorAt(cast, cursor), direction = UP, size = 22, color = TINT_SAND })
			burst(cast, "Impact", "ImpactFlash", { at = cursor + UP * 1.5, size = 16, color = TINT_SAND })
			burst(cast, "Energy", "Starburst", { at = cursor, size = 16, color = TINT_SAND, brightness = 2.4 })
		end
		-- The boulder: off the stack, swelling over the near end, then the drop.
		local half = boulder:Half()
		if t < Rl then
			if not took then
				took = holder:Take(1, serverNow())[1]
			end
			local from = if took then took.frame.Position else headPoint(cast) + UP * 2
			local k = smooth(lin(t, W, Rl))
			boulder:SetSize(2.2 + (D - 2.2) * k)
			boulder:Pivot(CFrame.new(arcPoint(from, above, 6, k)) * rot(k * 90, k * 30, 0))
			stamp(cast, "boulder", boulder.d)
		elseif t < C then
			local k = easeIn(lin(t, Rl, C), 2.4)
			boulder:Pivot(CFrame.new(above:Lerp(nearEnd + UP * (half + 0.7), k)) * rot(90 + k * 20, 30, 0))
			stamp(cast, "boulder", boulder.d)
		elseif t < C + 0.5 then
			if not landed then
				landed = true
				cue("Counterweight", cast, nearEnd)
				stoneBurst(cast, "CairnSlam", Vector3.new(nearEnd.X, floorY, nearEnd.Z), 30, TINT_SAND)
				burst(cast, "Impact", "ImpactFlash", { at = nearEnd + UP * 2, size = 14, color = TINT_SAND })
				burst(cast, "Impact", "SpeedCone", { at = CFrame.lookAlong(fulcrum + dir * 6 + UP * 3, dir), direction = dir, size = 26, color = TINT_SAND })
				if not reduced then
					burst(cast, "Impact", "SkidDust", { at = fulcrum + dir * 20, direction = dir, size = 24, color = TINT_SAND })
				end
			end
			local nearTip = fulcrum + nearDir * (FULCRUM - NEAR) - UP * lower
			boulder:Pivot(CFrame.new(nearTip + UP * (half + 0.4) - dir * 1.2 * lin(t, C, C + 0.5)) * rot(110, 30, 0))
			stamp(cast, "boulder", boulder.d)
		elseif not cast.boulderHome then
			cast.boulderHome = true
			flyHome(cast, boulder, boulder.frame, C + 0.5, math.max(C + 0.65, T - 0.05), "home")
		end
		if sink >= 1 then
			for _, s in segs do
				s:SetTransparency(1)
			end
			if wedge then
				wedge.Transparency = 1
			end
			if tipGlow then
				tipGlow.CFrame = PARK
			end
			for _, strip in strips do
				strip.CFrame = PARK
			end
			return false
		end
		return true
	end)

	-- Performance: rears to lift the boulder with its gaze, then drives the head and forelegs down at the drop.
	cast.perform = function(t, motion)
		local load, strike = thrustWeights(t, W, C, 0.14, 0.35)
		motion.rootPivot = Vector3.new(0, 0, 2.6)
		lift(motion, rot(14, 0, 0) * CFrame.new(0, 0.4, 0), load)
		lift(motion, rot(-6, 0, 0) * CFrame.new(0, -0.35, 0), strike)
		pose(motion, "head", rot(30, 0, 0), load)
		pose(motion, "head", rot(-34, 0, 0) * CFrame.new(0, -0.2, -0.6), strike)
		pose(motion, "foreL", rot(36, 0, 0), load)
		pose(motion, "foreR", rot(36, 0, 0), load)
		pose(motion, "foreL", rot(-14, 0, 0), strike)
		pose(motion, "foreR", rot(-14, 0, 0), strike)
		pose(motion, "jaw", rot(-16, 0, 0), strike)
		pose(motion, "tail", rot(14, 0, 0), strike)
	end
end

-- ── R · Stack collapse: a five-stone cairn 30 tall builds itself on the target and topples across the field ─────
function M.R(cast)
	local holder = holderFor(cast)
	local info = cast.info
	local W, Rl, C, T = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local fp = cast.fp
	local dir = cast.dir
	local target = fp.origin or (cast.casterFloor + dir * 24)
	local radius = fp.radius or 22
	local reduced = qualityOf(cast) == "Reduced"
	local floorY = floorAt(cast, target).Y
	local side = if hash(#tostring(cast.id) + (cast.userId or 0)) < 0.5 then 1 else -1
	local topDir = rightOf(dir) * side -- topples across the view, never at the camera
	local SIZES = { 10, 9, 8, 7, 6 }
	local SQUASH = 0.8
	local stones = {}
	for i = 1, 5 do
		stones[i] = castStone(cast, 2, "cairn", SQUASH, i * 1.3)
	end
	local base = Vector3.new(target.X, floorY, target.Z) - topDir * 14
	-- Stack offsets (centre heights) at full size.
	local heights, y = {}, 0
	for i, d in SIZES do
		local h = d * 0.8 * SQUASH
		heights[i] = y + h * 0.5
		y += h * 0.94
	end
	local landAt = {}
	for i = 1, 5 do
		landAt[i] = W + 0.06 + (Rl - W - 0.12) * (i / 5)
	end
	local took = nil
	local pivot = base + topDir * (SIZES[1] * 0.5)
	local axis = topDir:Cross(UP).Unit -- rotation about this tips the stack toward topDir
	local threadA, threadB, threadBeam = attachment(cast, base), attachment(cast, base), nil
	local snapped, crashed = false, false
	local landed = {}

	local function lean(t)
		local sway = math.sin((t - W) * 9) * (1.5 + 4 * lin(t, W, Rl))
		if t < Rl then
			return sway * lin(t, landAt[3], Rl)
		end
		return 4 + 86 * easeIn(lin(t, Rl, C), 2.2)
	end

	element(cast, function(t)
		if t < W then
			return true
		end
		if not took then
			took = holder:Take(5, serverNow())
			threadBeam = thread(cast, threadA, threadB, 0.4)
		end
		local casterPos = (casterFrame(cast) or CFrame.new(cast.casterFloor)).Position
		local ang = rad(lean(t))
		local tilt = CFrame.fromAxisAngle(axis, -ang)
		local topY = 0
		for i, s in stones do
			local rest = base + UP * heights[i]
			local spread = (i - 1) * 0.6 * lin(t, Rl + 0.1, C)
			local stacked = pivot + tilt * (rest - pivot) + topDir * spread
			local p
			if t < landAt[i] - 0.22 then
				p = nil
			elseif t < landAt[i] then
				-- Flying in from the stack to its course, swelling.
				local from = (took[6 - i] and took[6 - i].frame.Position) or (casterPos + UP * 5)
				local k = smooth(lin(t, landAt[i] - 0.22, landAt[i]))
				s:SetSize(2 + (SIZES[i] - 2) * k)
				p = arcPoint(from, stacked, 10, k)
			elseif t < C then
				s:SetSize(SIZES[i])
				p = stacked
				if not landed[i] then
					landed[i] = true
					cue("CairnStone", cast, p)
					if not reduced or i == 5 then
						burst(cast, "Impact", "DustSkirt", { at = Vector3.new(p.X, floorY, p.Z), size = 10 + i, color = TINT_SAND })
					end
				end
			else
				-- Down: each stone lies where it fell, rolls a little on and crumbles into the floor in the tail.
				local fallen = pivot + tilt * (rest - pivot) + topDir * ((i - 1) * 0.6)
				local roll = easeOut(lin(t, C, C + 0.5)) * (0.4 * i)
				local sink = smooth(lin(t, T - 0.45, T))
				p = Vector3.new(fallen.X, floorY + s:Half() * (1 - sink * 1.4), fallen.Z) + topDir * roll
			end
			if p then
				s.alpha = clamp01(1 - cameraClear(p, casterPos, SIZES[i] * 0.5))
				s:Pivot(CFrame.new(p) * tilt * rot(0, i * 23, 0) * (if t >= C then rot(0, 0, -lin(t, C, C + 0.5) * 70 * side) else CFrame.identity))
				topY = math.max(topY, s:Top() - floorY)
			else
				s:Hide()
			end
		end
		stamp(cast, "cairn", topY)
		-- The teal plumb thread through the cairn snaps as it tips.
		if threadBeam and not snapped then
			placeAttachment(threadA, stones[1].frame.Position, UP)
			placeAttachment(threadB, stones[5].frame.Position, UP)
			if t >= Rl then
				snapped = true
				stopFlip(threadBeam)
				threadBeam = nil
				burst(cast, "Energy", "Starburst", { at = stones[3].frame.Position, size = 12, color = TINT_TEAL })
			end
		end
		if t >= C and not crashed then
			crashed = true
			cue("CairnTopple", cast, target)
			for i, s in stones do
				if not reduced or i % 2 == 1 then
					stoneBurst(cast, if i >= 4 then "HouseFall" else "CairnSlam", Vector3.new(s.frame.Position.X, floorY, s.frame.Position.Z), if i >= 4 then 36 else 28, TINT_SAND)
				end
			end
			burst(cast, "Impact", "ShockRingGround", { at = Vector3.new(target.X, floorY, target.Z), size = radius * 2.1, color = TINT_SAND })
			burst(cast, "Impact", "RubbleSpray", { at = Vector3.new(target.X, floorY, target.Z), direction = topDir, size = 30, color = TINT_SAND })
			floorRing(cast, Vector3.new(target.X, floorY, target.Z), 4, radius, C, C + 0.35, SAND, 1.4, "toppleRing")
		end
		return t < T
	end)

	-- Performance: the tortoise places each stone with a nod, then shoves the cairn over with a sideways head sweep.
	cast.perform = function(t, motion)
		local nod = 0
		for i = 1, 5 do
			nod = math.max(nod, envelope(t, landAt[i] - 0.12, landAt[i] + 0.06, 0.08, 0.06))
		end
		local building = lin(t, W, W + 0.15) * (1 - lin(t, Rl, Rl + 0.1))
		local shove = envelope(t, Rl - 0.05, C + 0.3, 0.12, 0.3)
		pose(motion, "head", rot(26, 0, 0), building)
		pose(motion, "head", rot(-14, 0, 0), nod)
		pose(motion, "head", rot(-6, -side * 40, side * 10), shove)
		pose(motion, "spine", rot(0, -side * 10, side * 4), shove)
		pose(motion, "foreL", rot(14, 0, 0), building)
		pose(motion, "foreR", rot(14, 0, 0), building)
		pose(motion, if side > 0 then "foreR" else "foreL", rot(-12, 0, -side * 8), shove)
		pose(motion, "tail", rot(0, side * 18, 0), shove)
	end
end

-- ── Q · Unbalanced orbit: a ring of boulders 40 up wobbles, tilts and fails in a spiral of craters ─────────────
function M.Q(cast)
	local holder = holderFor(cast)
	local info = cast.info
	local W, Rl, C, T = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local dir = cast.dir
	local right = rightOf(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local target = partOrigin(cast, 6) or cast.fp.origin or (cast.casterFloor + dir * 40)
	local floorY = floorAt(cast, target).Y
	local RING_R, RING_H, BIG = 20, 43, 14
	local HOUSE = 20
	local falls = {}
	for k = 1, 5 do
		local part = partAt(cast, k)
		falls[k] = { at = if part then part.at else C + (k - 1) * 0.32, to = partOrigin(cast, k) or target }
	end
	local last = partAt(cast, 6)
	local houseAt = if last then last.at else C + 1.87
	local tiltStart, tiltFull = W + 1.15, Rl
	local omega = 2 * PI / 7
	local boulders = {}
	for k = 1, 5 do
		boulders[k] = castStone(cast, 2, "lichen", 0.9, k * 1.9)
	end
	-- Every stone on the field rises: a spout of stones spirals up off the floor at the target into the ring's centre,
	-- where they pack into the house-sized boulder (a grounded column, law 1).
	local pebbleCount = if reduced then 12 else 24
	local pebbles = {}
	local rnd = rngFor(cast, 33)
	for i = 1, pebbleCount do
		pebbles[i] = { stone = castStone(cast, rnd:NextNumber(2.4, 3.4), "pebble", 1, rnd:NextNumber(0, 6)), phase = (i - 1) / pebbleCount,
			spin = rnd:NextNumber(60, 200) }
	end
	local spoutBase = Vector3.new(target.X, floorY, target.Z)
	local house = castStone(cast, 0.5, "house", 0.9, 0.4)
	local took = nil
	local threads, threadA = {}, {}
	local lid = nil
	local crashed = {}
	local fallOf = {} -- boulder index -> spiral fall index
	local houseCrashed = false
	local darkened = false

	-- Ring centre, tilt and radius at time t: a perfect ring, a wobble after the blink, then the tilt and the sag.
	local centreBase = target + dir * 20
	local function ringState(t)
		local wobble = math.sin((t - W) * 16) * 7 * envelope(t, tiltStart, C + 0.6, 0.15, 0.4)
		local tilt = 46 * smooth(lin(t, tiltStart + 0.15, tiltFull)) + 8 * smooth(lin(t, C, houseAt))
		local sag = 20 * smooth(lin(t, tiltStart + 0.15, tiltFull)) + 3 * smooth(lin(t, Rl, houseAt))
		local spin = omega * (t - W) + 1.2 * easeIn(lin(t, Rl, houseAt), 2)
		return centreBase + UP * (floorY - centreBase.Y + RING_H - sag), rad(tilt + wobble), spin
	end

	local function slotPoint(t, k)
		local centre, tilt, spin = ringState(t)
		local a = spin + (k - 1) * 2 * PI / 5
		local u, v = math.cos(a) * RING_R, math.sin(a) * RING_R
		-- Tilt about the right axis: the near side (toward the caster) drops, the far side climbs.
		return centre + dir * (u * math.cos(tilt)) + right * v + UP * (u * math.sin(tilt))
	end

	element(cast, function(t)
		if t < W then
			return true
		end
		local casterPos = (casterFrame(cast) or CFrame.new(cast.casterFloor)).Position
		if not took then
			took = holder:Take(5, serverNow())
			for k = 1, 5 do
				threadA[k] = attachment(cast, target)
			end
			for k = 1, 5 do
				if not reduced or k % 2 == 1 then
					threads[k] = thread(cast, threadA[k], threadA[(k % 5) + 1], 0.7)
				end
			end
		end
		if not darkened and t >= W + 0.4 then
			darkened = true
			-- The dark value layer: umber dust hanging round the ring and over the field (alpha blended, world space).
			for j = 1, (if reduced then 2 else 4) do
				local a = (j - 0.5) / 4 * 2 * PI
				local p = centreBase + UP * (floorY - centreBase.Y + RING_H - 6) + (dir * math.cos(a) + right * math.sin(a)) * (RING_R + 4)
				burst(cast, "Impact", "SmokeLinger", { at = p, size = 58, color = TINT_SAND, passes = { "dark" }, loopFor = math.max(0.5, houseAt - t) })
			end
			burst(cast, "Impact", "DustColumn", { at = Vector3.new(target.X, floorY, target.Z), size = 40, color = TINT_SAND, passes = { "dark" } })
			-- Umber dust lifting off the field under the ring as its stones rise (the frame's dark value layer).
			for j = 1, (if reduced then 1 else 3) do
				local at = Vector3.new(target.X, floorY, target.Z) + dir * (6 + 8 * j) + right * ((j - 2) * 13) + UP * 3
				burst(cast, "Impact", "SmokeLinger", { at = at, size = 42, color = TINT_SAND, passes = { "dark" }, loopFor = math.max(0.5, houseAt - t) })
			end
		end
		local top = 0
		-- Each spiral fall takes the ring boulder hanging nearest its crater at that moment, so every fall is a short
		-- drop out of the ring (no boulder swings across the field toward the camera).
		for f, fall in falls do
			if not fall.boulder and t >= fall.at - 0.42 then
				local best, bestD = nil, math.huge
				for idx = 1, 5 do
					if not fallOf[idx] then
						local d = flat(slotPoint(fall.at - 0.42, idx) - fall.to).Magnitude
						if d < bestD then
							best, bestD = idx, d
						end
					end
				end
				if best then
					fall.boulder = best
					fallOf[best] = f
				end
			end
		end
		for k, s in boulders do
			local fall = if fallOf[k] then falls[fallOf[k]] else { at = math.huge, to = target }
			local leave = fall.at - 0.42
			local p
			if t < W + 0.6 then
				-- Up from the stack (or the shell) into the ring, swelling to 14 across.
				local from = (took[k] and took[k].frame.Position) or (casterPos + UP * 5)
				local kk = smooth(lin(t, W + (k - 1) * 0.05, W + 0.6))
				s:SetSize(2 + (BIG - 2) * kk)
				p = arcPoint(from, slotPoint(t, k), 14, kk)
			elseif t < leave then
				s:SetSize(BIG)
				p = slotPoint(t, k)
			elseif t < fall.at then
				-- Breaks out of the ring and falls on a curving path into its crater.
				local kk = lin(t, leave, fall.at)
				local from = slotPoint(leave, k)
				local land = Vector3.new(fall.to.X, floorY + s:Half() - 1.5, fall.to.Z)
				p = bezier(from, from - UP * 3, land + UP * 14, land, easeIn(kk, 1.7))
				if threads[k] then
					stopFlip(threads[k])
					threads[k] = nil
				end
				local prev = ((k + 3) % 5) + 1
				if threads[prev] then
					stopFlip(threads[prev])
					threads[prev] = nil
				end
			else
				-- It breaks into its crater and sinks out of sight in half a second: the craters, not the fallen
				-- boulders, are the payoff, and the ring stays the move's largest read.
				local sink = smooth(lin(t, fall.at + 0.12, fall.at + 0.6))
				p = Vector3.new(fall.to.X, floorY + s:Half() - 1.5 - sink * s:Half() * 2.4, fall.to.Z)
				if not crashed[k] then
					crashed[k] = true
					cue("SpiralCrater", cast, fall.to)
					local c0 = Vector3.new(fall.to.X, floorY, fall.to.Z)
					stoneBurst(cast, "HouseFall", c0, 30, if k % 2 == 0 then TINT_MOSS else TINT_SAND)
					craterRim(cast, c0, 22, fall.at, T)
					floorRing(cast, c0, 3, 16, fall.at, fall.at + 0.3, SAND, 1.3, "craterRing")
					if not reduced then
						burst(cast, "Impact", "ImpactFlash", { at = c0 + UP * 4, size = 16, color = TINT_SAND })
					end
				end
			end
			s.alpha = if cameraClear(p, casterPos, s.d * 0.5) < 0.6 then 1 else 0
			s:Pivot(CFrame.new(p) * rot((t - W) * 40 + k * 70, k * 50, 0))
			top = math.max(top, s:Top() - floorY)
			if threadA[k] then
				threadA[k].WorldPosition = p
			end
		end
		-- The spout: each stone climbs a slanting helix from the floor to the centre, over and over, while it runs.
		local centre = ringState(t)
		local spoutFrom, spoutTo = W + 0.25, houseAt - 0.45
		local fill = lin(t, spoutFrom, spoutFrom + 0.45) -- the column climbs from the floor in its first 0.45 s
		local drain = lin(t, spoutTo - 0.35, spoutTo) -- and drains up into the house at the end
		for _, pb in pebbles do
			local s = pb.stone
			local u = (pb.phase + (t - W) * 0.55) % 1
			if t >= spoutFrom and t < spoutTo and u <= fill and u >= drain then
				local a = 2 * PI * (u * 2.2 + pb.phase * 3)
				local radius = 3.4 * (1 - u * 0.5)
				local axis = spoutBase:Lerp(centre, u)
				local p = axis + Vector3.new(math.cos(a), 0, math.sin(a)) * radius + UP * (s:Half() * (1 - u))
				s:Pivot(CFrame.new(p) * rot((t - W) * pb.spin, pb.spin, 0))
			else
				s:Hide()
			end
		end
		-- The house: it packs together at the ring's centre as the spout feeds it, hangs, then drops in the middle.
		local gatherFrom, gatherTo = W + 0.45, spoutTo
		if t >= gatherFrom then
			-- 11 across while the ring holds (it tops the spout above 45), the full house only once the ring has failed.
			local grow = 13.5 * easeOut(lin(t, gatherFrom, Rl), 1.4)
			house:SetSize(math.max(0.5, grow))
			local hp
			local dropFrom = houseAt - 0.4
			if t < dropFrom then
				hp = centre
			elseif t < houseAt then
				hp = centre:Lerp(Vector3.new(target.X, floorY + house:Half() - 2, target.Z), easeIn(lin(t, dropFrom, houseAt), 2.2))
			else
				local sink = smooth(lin(t, houseAt + 0.25, houseAt + 0.9))
				hp = Vector3.new(target.X, floorY + house:Half() - 2 - sink * house:Half() * 2.4, target.Z)
				if not houseCrashed then
					houseCrashed = true
					cue("HouseFall", cast, target)
					local c0 = Vector3.new(target.X, floorY, target.Z)
					stoneBurst(cast, "HouseFall", c0, 45, TINT_SAND)
					craterRim(cast, c0, 22, houseAt, T)
					floorRing(cast, c0, 6, 36, houseAt, houseAt + 0.25, SAND, 1.2, "houseRing")
					burst(cast, "Impact", "ShockRingGround", { at = c0, size = 84, color = TINT_SAND })
					burst(cast, "Impact", "ImpactFlash", { at = c0 + UP * 8, size = 30, color = TINT_SAND })
				end
			end
			house.alpha = if cameraClear(hp, casterPos, house.d * 0.5) < 0.6 then 1 else 0
			house:Pivot(CFrame.new(hp) * rot((t - W) * 12, 20, 0))
			top = math.max(top, house:Top() - floorY)
		else
			house:Hide()
		end
		stamp(cast, "ring", top)
		-- The tortoise blinks (a lid of shell colour slides over the painted eyes) just before the ring wobbles.
		if cast.casterKind == "pet" then
			local aim = findAttachment(modelFor(cast), "PortraitAim")
			local headPart = aim and aim.Parent
			if aim and headPart and headPart:IsA("BasePart") then
				local art = modelFor(cast):FindFirstChild("BlockArt")
				local group = art and art:FindFirstChild("Head")
				local head = group and group:FindFirstChild("Head")
				if not lid then
					lid = ownPart(cast, "block")
					if lid then
						lid.Color = (head and head:IsA("BasePart") and head.Color) or Color3.fromRGB(137, 145, 115)
					end
				end
				if lid then
					local blink = envelope(t, W + 1.0, W + 1.2, 0.06, 0.08)
					local w = 1.3
					if head and head:IsA("BasePart") then
						w = head.Size.X * 0.98
					end
					lid.Size = Vector3.new(w, 0.55 * blink + 0.05, 0.12)
					lid.CFrame = aim.WorldCFrame * CFrame.new(0, 0.25 - 0.25 * blink, -0.08)
					lid.Transparency = if blink > 0.02 then 0 else 1
				end
			end
		end
		return t < T
	end)

	-- Performance: it rises on its own telekinesis, gazes up, blinks, sways as the ring loses balance, and lands hard.
	cast.perform = function(t, motion)
		local float = smooth(lin(t, W, W + 0.6)) * (1 - smooth(lin(t, houseAt - 0.1, houseAt + 0.15)))
		local sway = math.sin((t - W) * 8) * envelope(t, tiltStart, houseAt, 0.2, 0.3)
		local land = envelope(t, houseAt, houseAt + 0.5, 0.05, 0.4)
		local blink = envelope(t, W + 1.0, W + 1.2, 0.06, 0.08)
		motion.rootPivot = Vector3.new(0, 0, 0)
		lift(motion, CFrame.new(0, 2.4, 0) * rot(10, 0, 0), float)
		lift(motion, rot(0, 0, 9), sway)
		lift(motion, CFrame.new(0, -0.4, 0) * rot(-4, 0, 0), land)
		pose(motion, "head", rot(30, 0, 0), float)
		pose(motion, "head", rot(-10, 0, 0), blink)
		pose(motion, "head", rot(0, 18, 0), sway)
		pose(motion, "foreL", rot(20, 0, -24), float)
		pose(motion, "foreR", rot(20, 0, 24), float)
		pose(motion, "hindL", rot(-14, 0, -16), float)
		pose(motion, "hindR", rot(-14, 0, 16), float)
		pose(motion, "tail", rot(-16, 0, 0), float)
		pose(motion, "jaw", rot(-12, 0, 0), land)
	end
end

-- ── Lifecycle ────────────────────────────────────────────────────────────────────────────────────────────────
local function law11Pass(cast)
	local floorY = cast.floorY or 0
	for _, h in cast.handles do
		law11Handle(h, floorY)
	end
	for _, part in cast.own do
		law11Part(part, floorY)
	end
end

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
	for _, h in cast.flips do
		stopFlip(h)
	end
	for _, h in cast.beams do
		stopFlip(h)
	end
	for _, a in cast.attachments do
		a:Destroy()
	end
	freeOwn(cast)
	stats.active -= 1
	local h = cast.holder
	if h and h.owner == cast.id then
		h.releasedAt = serverNow() + 2.5
		h.shown = math.max(h.shown, 0)
	end
	casts[cast.id] = nil
	recent[cast.id] = cast
	task.delay(8, function()
		recent[cast.id] = nil
	end)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = type(k.footprint) == "table" and k.footprint or {}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	local cast = {
		id = payload.castId,
		k = k,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher == true,
		fp = fp,
		parts = k.parts or {},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		info = { windupAt = k.windupAt or payload.acceptedAt, releaseAt = k.releaseAt or payload.releaseAt,
			contactAt = k.contactAt or k.releaseAt, tailUntil = k.tailUntil or ((k.releaseAt or payload.releaseAt) + 1) },
		dir = unitFlat((typeof(fp.direction) == "Vector3" and fp.direction) or payload.direction or -Vector3.zAxis),
		events = {},
		elements = {},
		handles = {},
		flips = {},
		beams = {},
		attachments = {},
		own = {},
		ownCount = 0,
		q = "Full",
	}
	cast.floorY = (typeof(fp.origin) == "Vector3" and fp.origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	qualityOf(cast)
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			noteError(err)
			warn("[S33] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function performPets()
	local motions = {}
	for _, cast in casts do
		if cast.perform and cast.casterKind == "pet" and not cast.ended then
			local model = modelFor(cast)
			if model and model.Parent then
				local motion = motions[model] or {}
				motions[model] = motion
				local ok, err = pcall(cast.perform, cast.t or clockOf(cast), motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	for model, motion in motions do
		local t0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - t0) * 1e6
		stats.poseMicros += us
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, us)
		if not ok then
			noteError(err)
		end
	end
end

local function step()
	if not enabled() then
		for _, cast in casts do
			endCast(cast)
		end
		for _, h in holders do
			h:Destroy()
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	for _, cast in casts do
		cast.t = clockOf(cast)
		qualityOf(cast)
	end
	-- Performances first, so the sockets the layers read are this frame's pose.
	performPets()
	for _, h in holders do
		local ok, err = pcall(h.Step, h, now)
		if not ok then
			noteError(err)
		end
		if h.releasedAt and now > h.releasedAt then
			h.alpha = 1 - lin(now, h.releasedAt, h.releasedAt + 0.4)
			if h.alpha <= 0 then
				h:Destroy()
			end
		elseif not h.releasedAt and h.owner and not casts[h.owner] then
			h.releasedAt = now + 2.5
		end
	end
	for _, cast in casts do
		if not cast.ended then
			local t = cast.t
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					noteError(err)
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					noteError(alive)
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
			-- Ends on the cast clock only (G19): a Director hold pauses t, so a frozen gate hold keeps every layer.
			if t > cast.info.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
	for _, g in guards do
		local ok, err = pcall(stepGuard, g, now)
		if not ok then
			noteError(err)
			guards[g.key] = nil
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		local k = payload.abilityKit
		if type(k) == "table" and (k.kitId or k.speciesId) == KIT_ID and not payload.replay then
			begin(payload)
		end
		return
	end
	if kind == "CastVerb" then
		-- A full stack's Guard (op balance): the construct round the caster's feet.
		if payload.verb == "Guard" and payload.balance and (casts[payload.castId] or recent[payload.castId]) then
			pcall(guardFor, payload)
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

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────────────────
local started = false
function S33.Start()
	if started then
		return
	end
	started = true
	S33.connections = {}
	RunService:BindToRenderStep("S33SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(holders) or next(guards) then
			local ok, err = pcall(step)
			if not ok then
				noteError(err)
			end
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S33.stopped then
			return
		end
		table.insert(S33.connections, remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end))
	end)
	-- Load the kit's meshes and sheets once the overhaul is on, so the first cast has them.
	local function warm()
		if Pool and Pool.Prewarm then
			task.spawn(function()
				pcall(Pool.Prewarm, { "RingTorus", "CraterRim", "BrickStudSlab" }, 2)
			end)
		end
		if Flip and Flip.Preload then
			local list = { { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "RubbleSpray" }, { "Impact", "BrickBurst" },
				{ "Impact", "DustColumn" }, { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "SkidDust" },
				{ "Impact", "SmokeLinger" }, { "Energy", "Starburst" }, { "Energy", "EnergyMotes" }, { "Energy", "BeamStrip" } }
			if hasSpecies("CairnSlam") then
				table.insert(list, { LIB, "CairnSlam" })
			end
			if hasSpecies("HouseFall") then
				table.insert(list, { LIB, "HouseFall" })
			end
			task.spawn(function()
				pcall(Flip.Preload, list)
			end)
		end
	end
	warm()
end

function S33.Debug()
	local out = { stats = table.clone(stats), casts = {}, holders = {}, guards = 0, species = hasSpecies("CairnSlam") and hasSpecies("HouseFall") }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, elements = #cast.elements,
			handles = #cast.handles, own = cast.ownCount, flips = #cast.flips, beams = #cast.beams, quality = cast.q, standIns = cast.standIns })
	end
	for key, h in holders do
		table.insert(out.holders, { key = key, shown = h.shown, owner = h.owner, releasedAt = h.releasedAt })
	end
	for _ in guards do
		out.guards += 1
	end
	return out
end

function S33.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S33.Stop()
	S33.stopped = true
	RunService:UnbindFromRenderStep("S33SpeciesLayers")
	for _, c in S33.connections or {} do
		c:Disconnect()
	end
	for _, cast in casts do
		endCast(cast)
	end
	for _, h in holders do
		h:Destroy()
	end
	for key, g in guards do
		for _, part in g.parts do
			freePart(part)
		end
		guards[key] = nil
	end
end

-- Studio bench: re-pose cost of n S33 atlas bodies with a full cast pose (one re-pose per S33 body per frame).
function S33.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("CairnshellRig")
	local Rig = if template then nil else require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = if template then template:Clone() else Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = getFolder()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = Vector3.new(0, 0, 2.6) }
			lift(motion, rot(18, 0, 0) * CFrame.new(0, 0.6, 0), 1)
			pose(motion, "head", rot(22, 10, 0), 1)
			pose(motion, "spine", rot(3, -6, 0), 1)
			for _, s in { "L", "R" } do
				pose(motion, "fore" .. s, rot(40, 0, 0), 1)
				pose(motion, "hind" .. s, rot(-12, 0, 0), 1)
			end
			pose(motion, "tail", rot(-12, 0, 0), 1)
			pose(motion, "jaw", rot(-10, 0, 0), 1)
			applyPose(m, motion)
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

S33.Moves = M

-- Command-bar code runs in another VM; Studio checks reach this module through a BindableFunction. A second copy
-- required from another VM sees the bridge and stays inert (no double drawing).
local studioOwner = IS_STUDIO and player and player:FindFirstChild("S33StudioBridge")
if not studioOwner then
	S33.Start()
	if IS_STUDIO and player then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S33StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S33[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end
end

return S33
