--!nonstrict
-- S50 Sevenbell species layers for the pet ability overhaul (Phase 2 pilot, claude-ability-s50-1129).
--
-- Kit: Shared.Pets.AbilityKits.S50 (roster-3 "S50 Sevenbell": thunder weapon, Tier 4, Heavy). This module draws
-- what is specific to the species on top of the Cast Director's shared spectacle stack: the bell-headed bronze
-- hammer (cast geometry, built here and pooled per caster), the hero meshes (VfxMeshPool), the Niagara layers
-- (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in Shared.Vfx.SevenbellNiagara) and
-- the cast performance of the AtlasPetRig body. The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S50 only carries its hammer in that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S50". Every other cast is ignored. It listens to EchowingNet.CastFX
-- itself (as EnemyReaction does); the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil,
-- Burn field ticks) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast.
-- Ownership in motion: the hammer and antler/hand layers follow the caster socket every frame (CastOrigin
-- between the antler bases for the pet, the right hand for the avatar); thrown and planted pieces leave it at
-- release and land at their server positions.
--
-- Studio test entry: S50.Test(slot, opts) (client) and S50.Debug().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S50 = {}

local KIT_ID = "S50"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad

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
local MeshKit = optional(ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("Vfx"), "MeshKit")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Sound = require(controllers.Parent.feedback.Sound)
local CastAudio = require(SharedFolder.Pets.CastSoundPalettes)
CastAudio.Register(Sound)
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = optional(Vfx, "SevenbellNiagara") -- registers the species bakes (Species/S50) when present

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(236, 246, 255)
local BLUE = Color3.fromRGB(58, 138, 255)
local PALE = Color3.fromRGB(150, 200, 255)
local DARK = Color3.fromRGB(20, 24, 46)
local BRONZE = Color3.fromRGB(214, 152, 74)
local BRONZE_DARK = Color3.fromRGB(118, 74, 36)
local BRONZE_LIGHT = Color3.fromRGB(246, 204, 130)
local INK = Color3.fromRGB(12, 14, 26)
local TINT = { emissive = BLUE, core = CORE, dark = DARK }

local casts = {} -- castId -> state
local holders = {} -- casterKey -> hammer holder
local fields = {} -- field id -> lying hammer
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {} }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
local routed = false

-- ── Audio envelope hooks (no sounds yet; S50/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S50.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(castId)
	if Director and Director.Clock then
		local ok, value = pcall(Director.Clock, castId)
		if ok and type(value) == "number" then
			return value
		end
	end
	return serverNow()
end

local function clamp01(x)
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 2.5)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

-- 1 inside [a, b], ramping in over `fin` and out over `fout`.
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
	if f.Magnitude > 1e-3 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function rightOf(direction)
	return Vector3.new(-direction.Z, 0, direction.X)
end

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

local function qualityOf(st)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return "Reduced"
	end
	return st.quality or "Full"
end

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows; the peak is the
-- largest amount (size x opacity, or 1 for a flash).
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality,
			clocks = { release = st.releaseAt - st.windupAt, contact = st.contactAt - st.windupAt, tail = st.tailUntil - st.windupAt }, layers = {} }
		st.layerLog = log
		layerLogs[st.castId] = log
		table.insert(layerOrder, st.castId)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local rel = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		row = { first = rel, peak = rel, last = rel, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	-- The pool's real-time expiry is only a leak guard (120 s, past any gate hold sequence); casts end on the cast clock.
	opts.lifetime = opts.lifetime or 120
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	st.meshes[h] = true
	return h
end

local function free(st, h)
	if h and st.meshes[h] then
		st.meshes[h] = nil
		pcall(function()
			h:Release()
		end)
	end
end

local function hide(h)
	if h then
		h:SetTransparency(1)
	end
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	-- A loop bake holds only as long as its particle lives: the player sets Lifetime from opts.lifetime (default:
	-- one loop), and loopFor only ends the handle. So a held loop needs lifetime = loopFor.
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	return h
end

local beamHolder
local function attachment(position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S50BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	return a
end

local function beam(st, library, effect, a0, a1, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Beam, library, effect, a0, a1, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	return h
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- ── The hammer (cast geometry: studded bronze brick with two bell heads) ──────────────────────────
-- Local frame: the grip point at the origin, the handle along +Y, the bells along ±X. 1 unit = 1 stud at k = 1.
local HAMMER_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(HAMMER_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	local Z90 = CFrame.Angles(0, 0, math.pi / 2)
	add("Handle", Enum.PartType.Cylinder, Vector3.new(3.5, 0.42, 0.42), CFrame.new(0, 0.95, 0) * Z90, BRONZE_DARK, Enum.Material.Metal)
	add("Pommel", Enum.PartType.Ball, Vector3.one * 0.62, CFrame.new(0, -0.85, 0), BRONZE, Enum.Material.Metal)
	add("WrapA", Enum.PartType.Cylinder, Vector3.new(0.16, 0.52, 0.52), CFrame.new(0, -0.32, 0) * Z90, INK, Enum.Material.SmoothPlastic)
	add("WrapB", Enum.PartType.Cylinder, Vector3.new(0.16, 0.52, 0.52), CFrame.new(0, 0.22, 0) * Z90, INK, Enum.Material.SmoothPlastic)
	add("Hub", Enum.PartType.Block, Vector3.new(1.35, 1.35, 1.35), CFrame.new(0, 3.05, 0), BRONZE, Enum.Material.Metal)
	for i, o in { Vector2.new(-0.34, -0.34), Vector2.new(0.34, -0.34), Vector2.new(-0.34, 0.34), Vector2.new(0.34, 0.34) } do
		add("Stud" .. i, Enum.PartType.Cylinder, Vector3.new(0.14, 0.36, 0.36), CFrame.new(o.X, 3.79, o.Y) * Z90, BRONZE_LIGHT, Enum.Material.Metal)
	end
	for _, s in { -1, 1 } do
		local tag = if s < 0 then "L" else "R"
		add("Waist" .. tag, Enum.PartType.Cylinder, Vector3.new(0.85, 1.25, 1.25), CFrame.new(s * 1.08, 3.05, 0), BRONZE, Enum.Material.Metal)
		add("Band" .. tag, Enum.PartType.Cylinder, Vector3.new(0.14, 1.36, 1.36), CFrame.new(s * 0.78, 3.05, 0), BLUE, Enum.Material.Neon, true)
		add("Flare" .. tag, Enum.PartType.Cylinder, Vector3.new(0.48, 1.8, 1.8), CFrame.new(s * 1.62, 3.05, 0), BRONZE, Enum.Material.Metal)
		add("Lip" .. tag, Enum.PartType.Cylinder, Vector3.new(0.2, 2.06, 2.06), CFrame.new(s * 1.94, 3.05, 0), BRONZE_LIGHT, Enum.Material.Metal)
		add("Mouth" .. tag, Enum.PartType.Cylinder, Vector3.new(0.06, 1.62, 1.62), CFrame.new(s * 2.05, 3.05, 0), INK, Enum.Material.SmoothPlastic)
	end
end
local HAMMER_HEAD = Vector3.new(0, 3.05, 0) -- local centre of the bell head
local HAMMER_TOP = 4.1

-- G09 retrofit (10 Dec): the same hammer from F4 kit meshes. Each bell is one Bell mesh (pivot at the mouth, crown
-- toward the hub), standing in for the old waist, flare, lip and mouth-rim cylinders; the handle is a Metal
-- BeamCylinder a third wider (it draws about 1/1.33 of its box); the pommel a SphereShell; wraps, glow bands and the
-- dark mouths are RimDiscs. The hub stays a Part with the RivetedSteel texture tinted bronze (the smear trail rides
-- it); its modelled studs are dropped. `cf` here is the kit mesh's pivot frame at k = 1.
local HAMMER_KIT = {}
do
	local function add(name, kit, size, centre, color, material, glow, outline)
		local cf = centre
		if kit and MeshKit and MeshKit.Get(kit) then
			cf = centre * CFrame.new(MeshKit.PivotLocal(kit, size))
		end
		table.insert(HAMMER_KIT, { name = name, kit = kit, size = size, cf = cf, color = color, material = material, glow = glow, outline = outline })
	end
	local AX = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, Vector3.xAxis) -- disc axis (mesh Y) along hammer X
	add("Handle", "BeamCylinder", Vector3.new(0.42 * 1.33, 3.5, 0.42 * 1.33), CFrame.new(0, 0.95, 0), BRONZE_DARK, Enum.Material.Metal, nil, true)
	add("Pommel", "SphereShell", Vector3.one * 0.62, CFrame.new(0, -0.85, 0), BRONZE, Enum.Material.Metal, nil, true)
	add("WrapA", "RimDisc", Vector3.new(0.52, 0.16, 0.52), CFrame.new(0, -0.32, 0), INK, Enum.Material.SmoothPlastic, nil, false)
	add("WrapB", "RimDisc", Vector3.new(0.52, 0.16, 0.52), CFrame.new(0, 0.22, 0), INK, Enum.Material.SmoothPlastic, nil, false)
	add("Hub", nil, Vector3.new(1.35, 1.35, 1.35), CFrame.new(0, 3.05, 0), BRONZE, Enum.Material.Metal)
	for _, sgn in { -1, 1 } do
		local tag = if sgn < 0 then "L" else "R"
		-- Bell: mouth at x = 2.05, crown reaching the hub face (x = 0.675); mouth 2.06 across like the old lip.
		local bellUp = Vector3.new(-sgn, 0, 0)
		local bellFrame = CFrame.fromMatrix(Vector3.new(sgn * 2.05, 3.05, 0), Vector3.zAxis, bellUp)
		local bellSize = Vector3.new(2.06, 1.45, 2.06 * 0.98268 / 0.98989)
		local box = bellFrame * CFrame.new(0, 1.45 / 2, 0) -- the mesh's box centre (pivot is at the mouth)
		add("Bell" .. tag, "Bell", bellSize, box, BRONZE, Enum.Material.Metal, nil, true)
		add("Band" .. tag, "RimDisc", Vector3.new(1.36, 0.14, 1.36), CFrame.new(sgn * 0.78, 3.05, 0) * AX, BLUE, Enum.Material.Neon, true, false)
		add("Mouth" .. tag, "RimDisc", Vector3.new(1.62, 0.08, 1.62), CFrame.new(sgn * 1.98, 3.05, 0) * AX, INK, Enum.Material.SmoothPlastic, nil, false)
	end
end

-- An F4 tiling texture on every face of a plain part, tinted with its colour and following its fade.
local KIT_TEX = { RivetedSteel = { "rbxassetid://126628384904380", 8 } }
local function kitTexture(p, name, perTile)
	local spec = KIT_TEX[name]
	for _, face in Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "G09Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = perTile or spec[2], perTile or spec[2]
		tx.Color3 = p.Color
		tx.Parent = p
	end
	local function sync()
		local want = 1 - (1 - p.Transparency) ^ 2
		for _, tx in p:GetChildren() do
			if tx:IsA("Texture") then
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(sync)
	sync()
end

local hammerFolder
local function hammerParent()
	if not hammerFolder or not hammerFolder.Parent then
		hammerFolder = Instance.new("Folder")
		hammerFolder.Name = "S50Hammers"
		hammerFolder.Parent = Workspace
	end
	return hammerFolder
end

local Hammer = {}
Hammer.__index = Hammer
local hammerSerial = 0

-- Each element is a Part (`p`) or a pooled kit mesh (`h`). The kit build is all or nothing: if the pool refuses any
-- piece (overhaul off, budget, template), the old part hammer is built instead.
local function newPart(spec, parent)
	local p = Instance.new("Part")
	p.Name = spec.name
	p.Shape = spec.shape or Enum.PartType.Block
	p.Color = spec.color
	p.Material = spec.material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function Hammer.new(scale)
	local self = setmetatable({ parts = {}, els = {}, points = {}, specs = HAMMER_PARTS, scale = 0, frame = CFrame.new(0, -4096, 0), glow = -1, alpha = -1 }, Hammer)
	local model = Instance.new("Model")
	model.Name = "SevenbellHammer"
	hammerSerial += 1
	self.poolId = "S50hammer#" .. hammerSerial
	local kitOk = Pool ~= nil and MeshKit ~= nil
	if kitOk then
		for _, spec in HAMMER_KIT do
			if spec.kit then
				local h = Pool.Acquire(spec.kit, { castId = self.poolId, quality = "Full", lifetime = math.huge, color = spec.color,
					outline = spec.outline, size = spec.size, cframe = CFrame.new(0, -4096, 0) })
				if not h then
					kitOk = false
					break
				end
				h.Part.Material = spec.material
				table.insert(self.els, { h = h })
			else
				local p = newPart(spec, model)
				kitTexture(p, "RivetedSteel", 1.35 * (scale or 1))
				table.insert(self.els, { p = p })
				self.hub = p
			end
		end
		if not kitOk then
			pcall(Pool.ReleaseCast, self.poolId)
			for _, el in self.els do
				if el.p then
					el.p:Destroy()
				end
			end
			table.clear(self.els)
			self.hub = nil
		else
			self.specs = HAMMER_KIT
		end
	end
	if not kitOk then
		for _, spec in HAMMER_PARTS do
			local p = newPart(spec, model)
			table.insert(self.els, { p = p })
			if spec.name == "Hub" then
				self.hub = p
			end
		end
	end
	for _, el in self.els do
		if el.p then
			table.insert(self.parts, el.p)
		end
	end
	model.Parent = hammerParent()
	self.model = model
	self:SetScale(scale or 1)
	return self
end

local function elColor(el, c)
	if el.p then
		el.p.Color = c
	elseif not el.h.released then
		el.h.Part.Color = c
	end
end

local function elAlpha(el, a)
	if el.p then
		el.p.Transparency = a
	elseif not el.h.released then
		el.h:SetTransparency(a)
	end
end

function Hammer:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	for i, spec in self.specs do
		local el = self.els[i]
		if el.p then
			el.p.Size = spec.size * k
			if el.p == self.hub and self.specs == HAMMER_KIT then
				for _, tx in el.p:GetChildren() do
					if tx:IsA("Texture") then
						tx.StudsPerTileU, tx.StudsPerTileV = 1.35 * k, 1.35 * k
					end
				end
			end
		elseif not el.h.released then
			el.h:SetSize(spec.size * k)
		end
	end
	self:PivotTo(self.frame, true)
end

function Hammer:PivotTo(frame, force)
	if not force and frame == self.frame then
		return
	end
	self.frame = frame
	local k = self.scale
	local parts, frames = {}, {}
	for i, spec in self.specs do
		local cf = spec.cf
		local world = frame * CFrame.new(cf.Position * k) * cf.Rotation
		self.points[i] = world.Position
		local el = self.els[i]
		if el.p then
			table.insert(parts, el.p)
			table.insert(frames, world)
		elseif not el.h.released then
			el.h:PivotTo(world)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Head centre in world space.
function Hammer:Head()
	return self.frame * (HAMMER_HEAD * self.scale)
end

function Hammer:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - self.glow) < 0.02 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			elColor(self.els[i], BLUE:Lerp(CORE, g))
			elAlpha(self.els[i], math.max(self.alpha, 0))
		end
	end
end

function Hammer:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	a = math.max(clamp01(a), self.law11 or 0)
	if math.abs(a - self.alpha) < 0.02 then
		return
	end
	self.alpha = a
	for _, el in self.els do
		elAlpha(el, a)
	end
end

-- Law 11: inside a live enemy warning the hammer keeps at most 35% opacity (held, thrown, planted or lying).
function Hammer:SetLaw11(alpha)
	alpha = clamp01(alpha)
	if math.abs(alpha - (self.law11 or 0)) < 0.02 then
		return
	end
	local base = self.baseAlpha or math.max(self.alpha, 0)
	self.law11 = alpha
	self.alpha = -1
	self:SetAlpha(base)
end

-- Thrown hammer reads as a hero prop: the bronze heats to glowing Neon and a motion-smear Trail streams off the
-- bell lips. hot = 0..1.
function Hammer:SetHot(hot)
	hot = clamp01(hot)
	if math.abs(hot - (self.hot or 0)) < 0.03 then
		return
	end
	self.hot = hot
	for i, spec in self.specs do
		if not spec.glow and spec.material == Enum.Material.Metal then
			local el = self.els[i]
			local mat = if hot > 0.5 then Enum.Material.Neon else Enum.Material.Metal
			if el.p then
				el.p.Material = mat
			elseif not el.h.released then
				el.h.Part.Material = mat
			end
			elColor(el, spec.color:Lerp(BRONZE_LIGHT, hot * 0.75))
			if el.p and el.p == self.hub and self.specs == HAMMER_KIT then
				-- A texture on a part that runs hot darkens the glow (S24): hide the plating while it is Neon.
				for _, tx in el.p:GetChildren() do
					if tx:IsA("Texture") then
						tx.Transparency = if hot > 0.5 then 1 else 1 - (1 - el.p.Transparency) ^ 2
					end
				end
			end
		end
	end
	if hot > 0.05 and not self.trail then
		local hub = self.hub
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "SmearL", "SmearR"
		a0.Parent, a1.Parent = hub, hub
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.2
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = false
		trail.Color = ColorSequence.new(BRONZE_LIGHT, BLUE)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		trail.WidthScale = NumberSequence.new(1)
		trail.Parent = hub
		self.trail, self.smear = trail, { a0, a1 }
	end
	if self.trail then
		self.trail.Enabled = hot > 0.05
		local half = 2.05 * self.scale
		self.smear[1].Position = Vector3.new(-half, 0, 0)
		self.smear[2].Position = Vector3.new(half, 0, 0)
	end
end

function Hammer:Destroy()
	if self.poolId and Pool then
		pcall(Pool.ReleaseCast, self.poolId)
		self.poolId = nil
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────
local function companionModel(userId)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == KIT_ID then
			return model
		end
	end
	return nil
end

local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
	return if found and found:IsA("Attachment") then found else nil
end

-- A skinned rig's socket is a Bone: its posed frame is TransformedWorldCFrame (WorldCFrame is its rest frame).
local function socketFrame(socket)
	return if socket:IsA("Bone") then socket.TransformedWorldCFrame else socket.WorldCFrame
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

-- Hammer frame at the caster's grip: between the antler bases (pet, handle forward-up out of the brow) or in the
-- right fist (avatar, handle forward out of the hand).
local function gripFrame(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			return socketFrame(socket) * rot(-48, 0, 0) * CFrame.new(0, -0.6, 0)
		end
		return nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		-- Same point as PetController.GetSocket(userId, "Hand"), so the hammer rides the universal clip's casting hand.
		return hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0) * rot(-90, 0, 0)
	end
	return nil
end

local function casterRoot(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local function hoofPoints(st)
	local model = st.model
	local art = model and model:FindFirstChild("BlockArt")
	if not art then
		local root = casterRoot(st)
		if root then
			return root.Position - UP * 2.6, root.Position - UP * 2.6
		end
		return nil
	end
	local function paw(side)
		local folder = art:FindFirstChild("Fore" .. side) or art:FindFirstChild("FrontPaw" .. side)
		local part = folder and folder:FindFirstChild("Paw")
		return part and part.Position
	end
	return paw("L"), paw("R")
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { hammerParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S50BeamAnchors" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
	return if hit then hit.Position else position
end

-- ── Hammer holders: one hammer per caster, handed from cast to cast so an M1 string never blinks ──
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function holderFor(st, scale)
	local key = casterKey(st)
	local h = holders[key]
	if h and h.hammer.model then
		h.owner = st.castId
		h.releasedAt = nil
		return h, false
	end
	h = { key = key, hammer = Hammer.new(scale or (if st.kind == "pet" then 1 else 0.85)), owner = st.castId, summonedAt = clockOf(st.castId), st = st }
	holders[key] = h
	return h, true
end

local function releaseHolder(st, linger)
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		h.releasedAt = serverNow() + (linger or 0.6)
	end
end

-- ── Cast performance: the AtlasPetRig body ───────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs
-- after it (Character + 2) and adds the species performance on top: every articulation group turns about its
-- own pivot, children follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X
-- right. Positive pitch raises the front of a group (nose up, foreleg forward); positive yaw turns it left.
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
		local d = 0
		local p = g.parent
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame }
local function applyPose(model, motion)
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

local function blend(a, b, w)
	return a:Lerp(b, w)
end

-- Pose accumulator: add(name, cframe, weight) composes weighted rotations per group.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- ── Cast performance: the avatar ───────────────────────────────────────────────────────────────
-- The universal avatar cast clip (AvatarCastAnimator, via CastDirector -> Pets.Pose) owns the player's body
-- (coordinator decision 29 Nov): S50 writes no avatar joints. The hammer and the hand-held layers follow the
-- avatar's Hand socket while the clip plays; S50 keeps its full pet-body performance.

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function partTimes(kit)
	local list = {}
	for i, part in kit.parts or {} do
		list[i] = part
	end
	return list
end

local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local st = {
		castId = payload.castId,
		kit = kit,
		slot = kit.slot,
		beat = kit.beat,
		finisher = kit.finisher == true,
		kind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		species = caster.species or kit.speciesId,
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = partTimes(kit),
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

-- One-shots use the same cast clock and world positions as the visible hammer and bolts.
local audioCues = {
	Swing = "PaletteMetalCharge", Finish = "PaletteMetalImpactTail", Whirl = "PaletteElecCharge",
	Latch = "PaletteMetalRelease", Bolt = "EnemyStrikeZone7", Stamp = "PaletteMetalImpactTail",
	Spark = "EnemyStrikeZone7", Cloud = "PaletteMetalCharge", Thunderhead = "PaletteEarthImpactTail",
}
local function soundAt(st, name, position, volume, pitch)
	local camera = Workspace.CurrentCamera
	if not camera or (position - camera.CFrame.Position).Magnitude > 145 then return end
	local audioKey = audioCues[name]
	local moving = name == "Whirl" or name == "Cloud"
	local point
	if moving then
		point = Instance.new("Attachment")
		point.Parent = Workspace.Terrain
		point.WorldPosition = position
	end
	local _, speed = CastAudio.Timing("S50", st.slot)
	local voice = CastAudio.StartVoice(Sound, audioKey, {
		parent = point, origin = position,
		duration = if name == "Cloud" then st.releaseAt - Workspace:GetServerTimeNow() else 5,
		alignEnd = name == "Cloud", pitch = (pitch or 1) * (speed or 1),
		volume = volume * (if st.userId == player.UserId then 1 else 0.6),
		rollOffMin = 24, rollOffMax = 145,
	})
	if voice and not st.done then
		st.audioVoices = st.audioVoices or {}
		table.insert(st.audioVoices, voice)
	end
	if point then
		if not voice then
			point:Destroy()
			return nil
		end
		point.Destroying:Once(voice.Stop)
		game:GetService("Debris"):AddItem(point, 5)
	end
	return point
end

local function finishState(st)
	if st.done then
		return
	end
	st.done = true
	if st.audioVoices then
		CastAudio.Stop(st.audioVoices)
	end
	if st.whirlPoint then st.whirlPoint:Destroy() end
	if st.cloudPoint then st.cloudPoint:Destroy() end
	for h in st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(st.meshes)
	for _, h in st.flips do
		stopFlip(h)
	end
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	releaseHolder(st, if st.slot == "M1" then 0.7 else 0.35)
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, player ground layers keep 35% opacity.
local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A lightning bolt from `top` down to `strike`: two crossed blue bolt planes with a white core plane and a dark
-- hull, re-shaped 20 times a second (BoltStrip / BoltFork swap and a new yaw), alive between t0 and t1.
local function boltPiece(st, strike, height, width, t0, t1, opts, poolId)
	opts = opts or {}
	local piece = { strike = strike, height = height, width = width, t0 = t0, t1 = t1, handles = {}, seed = hash(strike.X + strike.Z * 3.1 + t0) * 100 }
	cue(if height >= 40 then "ThunderBig" else "ThunderCrack", st, strike)
	local names = { "BoltStrip", "BoltFork" }
	for i = 1, if st.quality == "Reduced" then 2 else 3 do
		local name = names[(i % 2) + 1]
		local h = mesh(st, name, {
			material = Enum.Material.Neon,
			color = if i == 3 then CORE else (opts.color or BLUE),
			outline = i ~= 3,
			outlineColor = INK,
			size = Vector3.new(0.256 * (width / (0.256 * height)) * height * (if i == 3 then 0.45 else 1), height, 0.03 * height),
			cframe = CFrame.new(0, -4096, 0),
		}, poolId)
		piece.handles[i] = h
	end
	function piece.step(t)
		local visible = t >= piece.t0 and t <= piece.t1
		-- law 11: inside a live enemy warning the bolt keeps 35% opacity. Batch 1: also test the bolt's own centre at any
		-- height (the gate found its hull opaque for 3 samples when only the strike point was tested).
		piece.law11 = math.min(warningOpacity(piece.strike), warningOpacity(piece.strike + UP * (piece.height * 0.5), true))
		if visible then
			stamp(st, opts.layer or "bolt", piece.height * piece.width * clamp01((piece.t1 - t) / 0.12))
		end
		local slot = math.floor(t * 20)
		for i, h in piece.handles do
			if h then
				if not visible then
					h:SetTransparency(1)
				else
					local fade = clamp01((piece.t1 - t) / 0.12)
					local flick = hash(piece.seed + slot * 1.37 + i) < 0.18 and 0.6 or 0
					-- A bolt planted right beside the camera thins out so it never walls off the view.
					local camera = Workspace.CurrentCamera
					local near = 0
					if camera then
						local d = flat(camera.CFrame.Position - piece.strike).Magnitude
						near = clamp01((14 - d) / 10) * 0.75
					end
					h:SetTransparency(fadeTo(math.clamp(1 - fade + flick + near, 0, 1), piece.law11))
					local yaw = (i - 1) * 90 + hash(piece.seed + slot) * 50
					h:PivotTo(CFrame.new(piece.strike) * rot(0, yaw, (hash(piece.seed + slot * 2.1) - 0.5) * 6))
				end
			end
		end
		return t <= piece.t1 + 0.05
	end
	function piece.free()
		for _, h in piece.handles do
			free(st, h)
		end
	end
	return piece
end

-- A flat ring on the floor that expands from r0 to r1 between t0 and t1 and fades.
local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or BLUE, outline = true, outlineColor = INK,
		size = Vector3.new(1, 0.104, 1) * 2 * r0, cframe = CFrame.new(0, -4096, 0) }, poolId)
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.35))
		h:SetTransparency(fadeTo(math.clamp(k ^ 1.6, 0, 1), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- Bell toll: a vertical ring that bursts from the hammer head plus the shared RingPulse bake (the bell sound
-- made visible), and a white star at the head.
local function bellToll(st, at, size, poolId)
	stamp(st, "bellToll", size)
	cue("BellToll", st, typeof(at) == "CFrame" and at.Position or nil)
	burst(st, "Energy", "RingPulse", { at = at, size = size, lifetime = 0.6, brightness = 1.8 }, poolId)
	if st.quality == "Full" then
		burst(st, "Energy", "MuzzleFlare", { at = at, size = size * 0.45, lifetime = 0.3 }, poolId)
	end
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- M1 · Hammer swing. Beats 1 and 2: forehand and backhand sweeps throwing a curved blue wave front 12 tall across
-- the fan, lightning crawling on its crest. Beat 3: an overhead chop throwing a taller, narrower front 15 tall
-- down the short lane. Each swing rings the bell heads.
function Moves.M1(st)
	local holder = holderFor(st)
	st.holder = holder
	local beat = st.beat or 1
	local side = if beat == 2 then -1 else 1 -- 1: forehand right-to-left, -1: backhand
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local finisher = st.finisher
	local frontHeight = if finisher then 16 else 12
	local reach, width
	if fp.kind == "lane" then
		reach, width = fp.length or 45, fp.width or 14.4
	else
		reach = fp.radius or 28
		local half = rad((fp.angle or 120) * 0.5)
		width = 2 * reach * math.sin(half)
	end
	local travelEnd = if finisher and st.parts[1] and st.parts[1].sweep then st.parts[1].at + st.parts[1].sweep.duration else st.contactAt + 0.16
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.28)

	-- The thrown front: outer storm blue, inner white core, both WaveFront (curved, crest up), dark hull.
	local outer = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = BLUE, outline = true, outlineColor = INK, size = Vector3.new(8, 4, 3) })
	local inner = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(6, 3, 2) })
	-- Finisher: a broad translucent glow shell around the front (art stays within 10% of the lane edge).
	local glow = if finisher then mesh(st, "WaveFront", { material = Enum.Material.Neon, color = PALE, outline = false, transparency = 0.5, size = Vector3.new(8, 4, 3) }) else nil
	local crawl = nil
	local tolled = false
	addLayer(st, function(t)
		local grip = gripFrame(st)
		if grip and holder.owner == st.castId then
			holder.hammer:PivotTo(grip)
			holder.hammer:SetGlow(envelope(t, st.releaseAt - 0.1, st.releaseAt + 0.25, 0.08, 0.2))
		end
		if t >= st.releaseAt - 0.02 and not tolled then
			tolled = true
			local head = holder.hammer:Head()
			soundAt(st, if finisher then "Finish" else "Swing", head, if finisher then 0.53 else 0.34, if st.beat == 2 then 1.12 else 1)
			bellToll(st, cameraFacing(head), if finisher then 14 else 10)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(head), size = 12, lifetime = 0.6 })
		end
		if t < st.releaseAt then
			hide(outer)
			hide(inner)
			return true
		end
		local k = easeOut(window(t, st.releaseAt, travelEnd), if finisher then 1.4 else 2.0)
		local fade = clamp01((t - travelEnd) / math.max(0.05, fadeEnd - travelEnd))
		-- Fans: the front grows from the caster to the fan edge. Lane: a narrow front rushes down the lane.
		local dist = if finisher then 2 + (reach - 4) * k else 3 + (reach - 3) * k
		local chord = if finisher then width * 1.05 else math.max(6, width * (0.3 + 0.7 * k) * (dist / reach) ^ 0.35)
		local h = frontHeight * (0.55 + 0.45 * smooth(k * 2)) * (1 - 0.35 * fade)
		local depth = if finisher then 4.5 else math.max(3, dist * 0.32)
		local tilt = if finisher then 0 else side * 14 * (1 - k)
		local base = CFrame.lookAlong(origin + dir * dist + UP * 0.1, dir) * rot(0, 0, tilt)
		-- WaveFront faces -Z with its pivot behind the crest: place the pivot `depth` behind the front.
		local pivot = base * CFrame.new(0, 0, depth * 0.9)
		local law11 = warningOpacity(base.Position)
		if outer then
			outer:SetSize(Vector3.new(chord, h, depth))
			outer:PivotTo(pivot)
			outer:SetTransparency(fadeTo(math.clamp(fade * 1.1, 0, 1), law11))
		end
		if inner then
			inner:SetSize(Vector3.new(chord * 0.86, h * 0.72, depth * 0.7))
			inner:PivotTo(pivot * CFrame.new(0, 0, -depth * 0.12))
			inner:SetTransparency(fadeTo(math.clamp((if finisher then 0 else 0.1) + fade * 1.2, 0, 1), law11))
		end
		if glow then
			glow:SetSize(Vector3.new(chord * 1.04 + 0.6, h * 1.12, depth * 1.4))
			glow:PivotTo(pivot * CFrame.new(0, 0, depth * 0.2))
			glow:SetTransparency(fadeTo(math.clamp(0.45 + fade * 0.8, 0, 1), law11))
		end
		stamp(st, "front", chord * h * (1 - fade))
		-- Lightning crawls on the crest: a flickering bolt beam across the top edge.
		if not crawl and st.quality == "Full" then
			local a0, a1 = attachment(), attachment()
			st.attachments = st.attachments or {}
			table.insert(st.attachments, a0)
			table.insert(st.attachments, a1)
			crawl = { a0 = a0, a1 = a1, beam = beam(st, "Energy", "BoltStrip", a0, a1, { width = 3.2, flicker = 20, curveSize0 = 3, curveSize1 = -3, duration = fadeEnd - t + 0.05 }) }
			if crawl.beam then
				table.insert(st.flips, crawl.beam)
			end
		end
		-- Lightning crawls on the front itself (the shared ArcCrawl bake, Full and Reduced).
		if not st.frontCrawl then
			st.frontCrawl = burst(st, "Energy", "ArcCrawl", { at = function()
				return st.frontFrame or CFrame.new(origin)
			end, size = math.max(10, width * 0.6), loopFor = fadeEnd - t, brightness = 2 })
			if st.frontCrawl then
				table.insert(st.flips, st.frontCrawl)
			end
		end
		do
			local camera = Workspace.CurrentCamera
			local crestPoint = (base * CFrame.new(0, h * 0.62, depth * 0.2)).Position
			st.frontFrame = if camera then CFrame.lookAt(crestPoint, camera.CFrame.Position) else CFrame.new(crestPoint)
		end
		if crawl then
			local top = base * CFrame.new(0, h * 0.95, 0)
			crawl.a0.WorldPosition = (top * CFrame.new(-chord * 0.45, 0, depth * 0.3)).Position
			crawl.a1.WorldPosition = (top * CFrame.new(chord * 0.45, 0, depth * 0.3)).Position
		end
		if finisher and t >= travelEnd and not st.finisherBurst then
			st.finisherBurst = true
			local endPoint = origin + dir * reach
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(endPoint + UP * 2), size = 16, lifetime = 0.5 })
		end
		return t < fadeEnd + 0.05
	end)
	-- Performance.
	st.perform = function(t, motion)
		local load, reach2 = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		if finisher then
			poseAdd(motion, "Head", rot(36, 0, 0), load)
			poseAdd(motion, "Head", rot(-42, 0, 0), reach2)
			poseAdd(motion, "Body", rot(8, 0, 0), load)
			poseAdd(motion, "Body", rot(-7, 0, 0), reach2)
			for _, s in { "L", "R" } do
				poseAdd(motion, "Fore" .. s, rot(28, 0, 0), load)
				poseAdd(motion, "Fore" .. s, rot(-6, 0, 0), reach2)
			end
			motion.root = (motion.root or CFrame.identity) * CFrame.new(0, -0.35 * reach2, 0)
		else
			poseAdd(motion, "Head", rot(-6, -side * 42, side * 12), load)
			poseAdd(motion, "Head", rot(-10, side * 48, -side * 14), reach2)
			poseAdd(motion, "Body", rot(0, -side * 14, 0), load)
			poseAdd(motion, "Body", rot(0, side * 16, 0), reach2)
			poseAdd(motion, "Fore" .. (if side > 0 then "R" else "L"), rot(18, 0, 0), load)
		end
		poseAdd(motion, "Tail", rot(20, side * 25, 0), reach2)
	end
end

-- E · Hammer throw. The hammer leaves the grip glowing bronze and spinning end over end (a hero prop about 12 tall
-- in flight, with a motion smear), a lightning helix 25 across trails it down the lane: a white-hot coil core inside
-- a storm-blue helix, a deep storm-blue haze behind, and crawling, branching lightning (the HammerHelix bake replayed
-- along the trail plus flickering bolt beams). A bolt from the sky strikes it at the turn and it tears back home.
function Moves.E(st)
	local holder = holderFor(st)
	st.holder = holder
	local hammer = holder.hammer
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin or Vector3.zero
	local dir = st.direction
	local length = fp.length or 95
	local part = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.5, passes = 2 } }
	local pass = (part.sweep and part.sweep.duration) or 0.5
	local outStart, turnAt = part.at, part.at + pass
	local backEnd = turnAt + pass
	local axisHeight = 12.5
	local radius = 12.5
	local scaleThrown = 2.4 -- about 12 studs from pommel to bell top
	local scaleHeld = hammer.scale
	local reduced = st.quality == "Reduced"
	local laneFrame = CFrame.lookAlong(origin, dir)
	local haze = mesh(st, "HelixRibbon", { material = Enum.Material.Glass, color = Color3.fromRGB(22, 40, 120), outline = false, transparency = 0.45, size = Vector3.new(2, 2, 2) })
	local helix = mesh(st, "HelixRibbon", { material = Enum.Material.Neon, color = BLUE, outline = false, size = Vector3.new(2, 2, 2) })
	local helixCore = mesh(st, "HelixCoil", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2, 2, 2) })
	local arcs = {}
	local headLoop = nil
	local turnBolt = nil
	local caught = false
	local front = 0
	local nextCrawl = 0
	local function frontAt(t)
		if t < outStart then
			return 0
		elseif t < turnAt then
			return length * smooth(window(t, outStart, turnAt) * 0.9 + 0.1 * window(t, outStart, turnAt) ^ 2)
		elseif t < backEnd then
			return length * (1 - easeOut(window(t, turnAt, backEnd), 1.6))
		end
		return 0
	end
	-- A point on the helix strands `along` studs down the lane at phase `ang` (radians).
	local function helixPoint(along, ang)
		return (laneFrame * CFrame.new(math.cos(ang) * radius, axisHeight + math.sin(ang) * radius, -along)).Position
	end
	addLayer(st, function(t)
		local grip = gripFrame(st)
		local thrown = t >= st.releaseAt and t < backEnd
		if not thrown then
			if grip and holder.owner == st.castId then
				hammer:SetScale(scaleHeld)
				hammer:PivotTo(grip)
				hammer:SetGlow(smooth(window(t, st.windupAt, st.releaseAt)))
				hammer:SetHot(if t < st.releaseAt then 0.6 * smooth(window(t, st.windupAt, st.releaseAt)) else math.max(0, 1 - (t - backEnd) / 0.4))
				stamp(st, "hammerCharge", window(t, st.windupAt, st.releaseAt))
			end
			if t >= backEnd and not caught then
				caught = true
				if grip then
					local head = hammer:Head()
					soundAt(st, "Latch", head, 0.50)
					bellToll(st, cameraFacing(head), 16)
					burst(st, "Energy", "SparkShower", { at = CFrame.new(head), size = 20, lifetime = 0.8, brightness = 2 })
					burst(st, "Energy", "Starburst", { at = cameraFacing(head), size = 16, lifetime = 0.45 })
					stamp(st, "catch", 1)
				end
			end
			for _, h in { haze, helix, helixCore } do
				hide(h)
			end
			if headLoop then
				stopFlip(headLoop)
				headLoop = nil
			end
			return t < st.tailUntil
		end
		-- Release accents: a launch star at the grip and speed lines down the lane.
		if not st.launched then
			st.launched = true
			local g = grip or hammer.frame
			st.whirlPoint = soundAt(st, "Whirl", g.Position, 0.50)
			burst(st, "Energy", "Starburst", { at = cameraFacing(g.Position), size = 22, lifetime = 0.5 })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 6, dir), size = 34, lifetime = 0.55, direction = dir })
			if not reduced then
				burst(st, "Energy", "EnergyMotes", { at = CFrame.new(origin + dir * 20 + UP * axisHeight), size = 30, lifetime = 1.6 })
			end
		end
		front = frontAt(t)
		if st.whirlPoint and st.whirlPoint.Parent then
			st.whirlPoint.WorldPosition = origin + dir * front + UP * axisHeight
		end
		local lift = smooth(window(t, st.releaseAt, outStart + 0.08))
		local onAxis = laneFrame * CFrame.new(0, axisHeight, -math.max(front, 1.5))
		local spin = (t - st.releaseAt) * 22 * (if t < turnAt then 1 else -1)
		local scale = scaleHeld + (scaleThrown - scaleHeld) * lift
		local frame = onAxis * CFrame.Angles(spin, 0, 0) * CFrame.new(-HAMMER_HEAD * scale * 0.55)
		if grip and lift < 1 then
			frame = grip:Lerp(frame, lift)
		end
		hammer:SetScale(scale)
		hammer:PivotTo(frame)
		hammer:SetGlow(1)
		hammer:SetHot(1)
		stamp(st, "hammerThrown", scale)
		-- The trail covers where the hammer was over the last 0.4 s (at least 10 studs), so it stays long at the turn.
		local outbound = t < turnAt
		local other = math.max(2, frontAt(math.max(outStart, t - 0.4)))
		local tailAt = math.min(front, other)
		local headAt = math.max(front, other)
		if headAt - tailAt < 10 then
			if outbound then
				tailAt = math.max(2, headAt - 10)
			else
				headAt = math.min(length, tailAt + 10)
			end
		end
		local span = math.max(1, headAt - tailAt)
		local crackle = (hash(math.floor(t * 20)) - 0.5) * 0.35
		local base = laneFrame * CFrame.new(0, axisHeight, -tailAt)
		local d = 2 * radius
		-- The helix skims the floor: fade it when either end of the trail is inside a live warning.
		-- Batch 1: sample the whole trail (ends, middle and the pivot) at any height; the gate found the coil opaque for
		-- three samples when only its two ends were tested.
		local law11 = 1
		for _, z in { front, tailAt, headAt, (tailAt + headAt) * 0.5, tailAt + span * 0.25, tailAt + span * 0.75 } do
			law11 = math.min(law11, warningOpacity((laneFrame * CFrame.new(0, axisHeight, -z)).Position, true))
		end
		if haze then
			haze:SetSize(Vector3.new(d * 1.16, span, d * 1.16))
			haze:PivotTo(base * CFrame.Angles(-math.pi / 2, (t * 6) % (2 * math.pi), 0))
			haze:SetTransparency(fadeTo(0.45, law11))
		end
		if helix then
			helix:SetSize(Vector3.new(d, span, d))
			helix:PivotTo(base * CFrame.Angles(-math.pi / 2, (t * 9 + crackle) % (2 * math.pi), 0))
			helix:SetTransparency(fadeTo(0.2, law11))
		end
		if helixCore then
			helixCore:SetSize(Vector3.new(d * 0.62, span, d * 0.62))
			helixCore:PivotTo(base * CFrame.Angles(-math.pi / 2, (-t * 11 - crackle) % (2 * math.pi), 0))
			helixCore:SetTransparency(fadeTo(0, law11))
		end
		stamp(st, "helix", span)
		-- Crawling, branching lightning: the HammerHelix bake replayed at points along the trail.
		if t >= nextCrawl then
			nextCrawl = t + (if reduced then 0.16 else 0.07)
			local along = tailAt + hash(t * 31.7) * span
			local ang = hash(t * 13.3) * math.pi * 2
			burst(st, "Species/S50", "HammerHelix", {
				at = cameraFacing(helixPoint(along, ang)),
				size = if reduced then 13 else 16,
				lifetime = 0.32,
				brightness = 2.2,
				passes = if reduced then { "emissive", "core" } else nil,
			})
			stamp(st, "helixCrawl", 1)
		end
		-- Flickering bolt beams between strand points along the trail (Full only).
		if not reduced and #arcs == 0 then
			st.attachments = st.attachments or {}
			for i = 1, 3 do
				local a0, a1 = attachment(), attachment()
				table.insert(st.attachments, a0)
				table.insert(st.attachments, a1)
				local b = beam(st, "Energy", "BoltStrip", a0, a1, { width = 2.2, flicker = 20, curveSize0 = 4, curveSize1 = -4, duration = backEnd - t + 0.05 })
				if b then
					table.insert(st.flips, b)
				end
				arcs[i] = { a0 = a0, a1 = a1 }
			end
		end
		local slot = math.floor(t * 20)
		for i, arc in arcs do
			local a = tailAt + hash(slot * 3.1 + i) * span
			local b = math.clamp(a + (hash(slot * 5.7 + i) - 0.5) * 18, tailAt, headAt)
			local ang = hash(slot * 7.9 + i) * math.pi * 2
			arc.a0.WorldPosition = if i == 1 then hammer:Head() else helixPoint(a, ang)
			arc.a1.WorldPosition = helixPoint(b, ang + 1.4 + hash(slot + i))
		end
		-- The species bake rides the hammer head as a loop: disc of light, helix strands, crackle.
		if not headLoop then
			headLoop = burst(st, "Species/S50", "HammerHelix", {
				at = function()
					return cameraFacing(hammer:Head())
				end,
				size = 22,
				loopFor = backEnd - t,
				brightness = 2,
			})
			if headLoop then
				table.insert(st.flips, headLoop)
			end
		end
		-- Second set piece: a bolt from the sky strikes the hammer at the turn.
		if t >= turnAt - 0.06 and not turnBolt then
			local head = hammer:Head()
			local floor = floorBelow(head)
			soundAt(st, "Spark", floor, 0.43)
			turnBolt = boltPiece(st, floor, 34, 9, turnAt - 0.06, turnAt + 0.28, { layer = "turnBolt" })
			burst(st, "Energy", "BoltStrike", { at = CFrame.new(floor), size = 40, lifetime = 0.55 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(head), size = 26, lifetime = 0.5 })
			table.insert(st.layers, groundRing(st, floor, 2, 14, turnAt, turnAt + 0.5, PALE, 0.8))
		end
		if turnBolt then
			turnBolt.step(t)
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, reach2 = swingWeights(t, st.windupAt, st.releaseAt, 0.16, 0.3)
		local catch = envelope(t, backEnd - 0.12, backEnd + 0.35, 0.1, 0.25)
		poseAdd(motion, "Head", rot(30, -28, 10), load)
		poseAdd(motion, "Head", rot(-34, 18, -6), reach2)
		poseAdd(motion, "Head", rot(22, 0, 0), catch)
		poseAdd(motion, "Body", rot(6, -20, 0), load)
		poseAdd(motion, "Body", rot(-6, 14, 0), reach2)
		poseAdd(motion, "HindL", rot(-14, 0, 0), load)
		poseAdd(motion, "HindR", rot(-14, 0, 0), load)
		poseAdd(motion, "ForeL", rot(-10, 0, 0), reach2)
		poseAdd(motion, "ForeR", rot(16, 0, 0), reach2)
		poseAdd(motion, "Tail", rot(30, 0, 0), reach2)
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, -0.3 * load, 0)
	end
end

-- F · Call it down. The caster rears and lifts the hammer, flings it up over the target, and one bolt 40 tall
-- comes straight down through it into the floor, driving the hammer in. Stun. The hammer then lies (hook).
function Moves.F(st)
	local holder = holderFor(st)
	st.holder = holder
	local hammer = holder.hammer
	local fp = st.footprint or {}
	local target = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero)
	local radius = fp.radius or 16
	local hover = target + UP * 17
	local thrownAt = st.releaseAt - math.min(0.18, (st.releaseAt - st.windupAt) * 0.45)
	local strikeAt = st.contactAt
	local scaleBig = 1.6
	local bolt = nil
	local fromFrame = nil
	local fromScale = nil
	local pillar = nil
	addLayer(st, function(t)
		local grip = gripFrame(st)
		if t < thrownAt then
			if grip and holder.owner == st.castId then
				hammer:PivotTo(grip)
				hammer:SetGlow(smooth(window(t, st.windupAt, thrownAt)))
			end
			return true
		end
		fromFrame = fromFrame or (grip or hammer.frame)
		fromScale = fromScale or hammer.scale
		-- Fling up and over to hang head-down above the target, then the bolt drives it into the floor.
		local hangFrame = CFrame.new(hover) * rot(180, 0, 0) * CFrame.new(0, -HAMMER_TOP * scaleBig * 0.5, 0)
		local plantFrame = CFrame.new(target + UP * (HAMMER_TOP * scaleBig - 0.6)) * rot(180, 25, 0)
		if t < strikeAt then
			local k = smooth(window(t, thrownAt, strikeAt - 0.02))
			local arc = UP * math.sin(k * math.pi) * 6
			local f = fromFrame:Lerp(hangFrame, k)
			hammer:SetScale(fromScale + (scaleBig - fromScale) * k)
			hammer:PivotTo(f + arc)
			hammer:SetGlow(1)
		else
			local k = easeOut(window(t, strikeAt, strikeAt + 0.08), 3)
			hammer:PivotTo(hangFrame:Lerp(plantFrame, k))
		end
		if t >= strikeAt - 0.03 and not bolt then
			local floor = floorBelow(target)
			soundAt(st, "Bolt", floor, 0.75)
			bolt = boltPiece(st, floor, 40, 14, strikeAt - 0.03, strikeAt + 0.32)
			burst(st, "Energy", "BoltStrike", { at = CFrame.new(floor), size = 46, lifetime = 0.55, brightness = 2 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(hover - UP * 4), size = 26, lifetime = 0.5 })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(floor), size = radius * 1.6, lifetime = 1.0 })
			bellToll(st, cameraFacing(hover), 18)
			table.insert(st.layers, groundRing(st, floor, 2, radius, strikeAt, strikeAt + 0.45, PALE, 1.1))
			-- A brief white column through the hammer: the bolt's glow body, 40 tall, 6 across.
			pillar = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = "highlight", outlineColor = BLUE,
				size = Vector3.new(9, 40, 9), cframe = CFrame.new(floor), transparency = 0.35 })
		end
		if bolt then
			bolt.step(t)
		end
		if pillar then
			local k = window(t, strikeAt, strikeAt + 0.35)
			pillar:SetSize(Vector3.new(9 * (1 - 0.6 * k), 40, 9 * (1 - 0.6 * k)))
			pillar:SetTransparency(fadeTo(math.clamp(0.35 + 0.65 * k, 0, 1), warningOpacity(target)))
			if k >= 1 then
				free(st, pillar)
				pillar = nil
			end
		end
		return t < st.tailUntil
	end)
	st.handOff = function()
		-- The hammer now lies in the floor: the Burn field (CastVerb) takes it over.
		return hammer, target
	end
	st.perform = function(t, motion)
		local lift = smooth(window(t, st.windupAt, thrownAt))
		local drop = smooth(window(t, strikeAt, strikeAt + 0.12))
		local recover = smooth(window(t, strikeAt + 0.25, strikeAt + 0.6))
		local rear = lift * (1 - drop)
		-- Rear up on the hind legs, antlers high; drop and slam the forehooves at the strike.
		motion.rootPivot = Vector3.new(0, 0, 2.2)
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, 0.9 * rear, 0) * rot(26 * rear - 4 * drop * (1 - recover), 0, 0)
		poseAdd(motion, "Head", rot(-28, 0, 0), rear)
		poseAdd(motion, "Head", rot(18, 0, 0), drop * (1 - recover))
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(48, 0, 0), rear)
			poseAdd(motion, "Hind" .. s, rot(-18, 0, 0), rear)
		end
		poseAdd(motion, "Tail", rot(-25, 0, 0), rear)
	end
end

-- R · Thunder ring. The caster rears and stamps both forehooves; a ring of seven bolts walks outward over the
-- server's expanding front, re-striking three times, with a crest ring and a floor shock band under it.
function Moves.R(st)
	local holder = holderFor(st)
	st.holder = holder
	local hammer = holder.hammer
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or st.origin or Vector3.zero
	local radius = fp.radius or 22
	local part = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.6 } }
	local sweep = (part.sweep and part.sweep.duration) or 0.6
	local s0, s1 = part.at, part.at + sweep
	local bolts = {}
	local hops = if st.quality == "Reduced" then 2 else 3
	local crest = mesh(st, "RingWall", { material = Enum.Material.Neon, color = BLUE, outline = true, outlineColor = INK, size = Vector3.new(4, 2, 4) })
	local band = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = PALE, outline = "highlight", outlineColor = BLUE, size = Vector3.new(4, 0.12, 4), transparency = 0.7 })
	local stamped = false
	local nextSoundHop = 1
	addLayer(st, function(t)
		local grip = gripFrame(st)
		if grip and holder.owner == st.castId then
			hammer:PivotTo(grip)
			hammer:SetGlow(envelope(t, st.windupAt, s1, 0.3, 0.2))
		end
		if nextSoundHop <= 3 and t >= s0 + (nextSoundHop - 1) * sweep / 3 then
			soundAt(st, "Spark", center + st.direction * radius * nextSoundHop / 3, 0.32, 0.9 + 0.1 * nextSoundHop)
			nextSoundHop += 1
		end
		if t >= st.releaseAt and not stamped then
			stamped = true
			soundAt(st, "Stamp", center, 0.70)
			local l, r = hoofPoints(st)
			for _, p in { l, r } do
				if p then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(p), size = 10, lifetime = 0.6 })
				end
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = radius * 1.2, lifetime = 0.85 })
			bellToll(st, cameraFacing(hammer:Head()), 14)
			-- The seven bolts: each re-strikes at three radii as the front walks out.
			for k = 1, 7 do
				local a = rad((k - 1) * 360 / 7 + 13)
				local dirK = (st.direction * math.cos(a) + rightOf(st.direction) * math.sin(a))
				for hop = 1, hops do
					local frac = hop / hops
					local at = s0 + sweep * frac - 0.05
					local strike = floorBelow(center + dirK * radius * frac * 0.96)
					table.insert(bolts, boltPiece(st, strike, 18, 5.2, at, at + 0.2 + (if hop == hops then 0.2 else 0)))
					if hop == hops then
						burst(st, "Energy", "EnergyImpact", { at = CFrame.new(strike + UP * 1.5), size = 10, lifetime = 0.5 })
					end
				end
			end
			if st.quality == "Full" then
				for k = 1, 7, 2 do
					local a = rad((k - 1) * 360 / 7 + 13)
					local dirK = (st.direction * math.cos(a) + rightOf(st.direction) * math.sin(a))
					burst(st, "Energy", "BoltStrike", { at = CFrame.new(floorBelow(center + dirK * radius * 0.96)), size = 21, lifetime = 0.55 })
				end
			end
		end
		for i = #bolts, 1, -1 do
			if not bolts[i].step(t) then
				bolts[i].free()
				table.remove(bolts, i)
			end
		end
		local k = window(t, s0, s1)
		local front = radius * easeOut(k, 1.4)
		if crest then
			if t < s0 or t > s1 + 0.35 then
				hide(crest)
			else
				local fade = clamp01((t - s1) / 0.35)
				crest:SetSize(Vector3.new(2 * front + 1, 3.2 * (1 - fade), 2 * front + 1))
				crest:PivotTo(CFrame.new(center + UP * 0.1))
				crest:SetTransparency(fadeTo(math.clamp(0.1 + fade, 0, 1), warningOpacity(center)))
			end
		end
		if band then
			if t < s0 or t > s1 + 0.5 then
				hide(band)
			else
				local fade = clamp01((t - s1) / 0.5)
				band:SetSize(Vector3.new(2 * front + 2, 0.12, 2 * front + 2))
				band:PivotTo(CFrame.new(center + UP * 0.12))
				band:SetTransparency(fadeTo(math.clamp(0.68 + 0.32 * fade, 0, 1), warningOpacity(center)))
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, reach2 = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.35)
		motion.rootPivot = Vector3.new(0, 0, 2.2)
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, 0.6 * load - 0.25 * reach2, 0) * rot(16 * load - 5 * reach2, 0, 0)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(55, 0, 0), load)
			poseAdd(motion, "Fore" .. s, rot(-12, 0, 0), reach2)
		end
		poseAdd(motion, "Head", rot(-14, 0, 0), load)
		poseAdd(motion, "Head", rot(24, 0, 0), reach2)
		poseAdd(motion, "Tail", rot(28, 0, 0), reach2)
	end
end

-- Q · God of thunder. Thunderheads pile in from every horizon until the sky is black; the caster rises, antlers
-- crackling and eyes white, and spins the hammer into a disc of light overhead. Seven bolts 15 across strike a ring,
-- one per toll, each lighting the cloud from inside; the hammer comes down in the middle with the eighth and the cloud
-- tears open in a circle above it, the brightest thing on screen at the end.
-- The storm has three values: dark indigo cloud bodies (the Thunderhead bake's alpha-blended dark pass), lit storm-blue
-- rims (its emissive pass), and white flashes inside the cloud on every toll.
local SKY_BODY = Color3.fromRGB(46, 36, 104) -- dark indigo
local SKY_RIM = Color3.fromRGB(96, 160, 255)

-- One storm sky per client. The first God of thunder on screen raises it; a second Q while it is up re-uses it and
-- extends its life instead of spawning another 24 emitters (coordinator, 29 Nov). The sky keeps its own pool id so the
-- strikes keep the cast's budget, and it is timed on the server clock.
local stormSky = nil

local function skyClumpPos(sk, clump, now, pile, tear)
	local center, cloudY = sk.center, sk.cloudY
	local r = if clump.horizon then 112 - 22 * pile else 130 - 90 * pile + 16 * tear
	local y = if clump.horizon then center.Y + 6 + 24 * pile else cloudY - 30 + 30 * pile
	y += 3 * math.sin(now * 1.2 + clump.seed * 6)
	return Vector3.new(center.X + math.cos(clump.angle) * r, y, center.Z + math.sin(clump.angle) * r)
end

local function attachStormGrade(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S50StormGrade"
	grade.Enabled = true
	grade.Parent = game:GetService("Lighting")
	sk.grade = grade
end

local function acquireSky(st, center, cloudY)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if stormSky and not stormSky.done then
		if st.tailUntil > stormSky.untilAt then
			stormSky.untilAt = st.tailUntil
			stormSky.refresh = true
		end
		if ownerManual then
			attachStormGrade(stormSky)
		end
		stormSky.reused = (stormSky.reused or 0) + 1
		return stormSky
	end
	local reduced = st.quality == "Reduced"
	local sk = {
		center = center, cloudY = cloudY, startAt = st.windupAt, pileEnd = st.releaseAt + 0.2, untilAt = st.tailUntil,
		tearAt = nil, quality = st.quality, poolId = tostring(st.castId) .. "#sky", clumps = {}, bakes = {}, reduced = reduced,
	}
	sk.ghost = { castId = sk.poolId, quality = sk.quality, meshes = {} }
	-- Emitter budget (24 Full / 8 Reduced per pool id): 7 clouds x 3 passes Full, 4 clouds x 2 passes Reduced.
	local count = if reduced then 4 else 7
	for i = 1, count do
		sk.clumps[i] = { angle = (i - 1) / count * 2 * math.pi + hash(i) * 0.3, seed = hash(i * 11), horizon = i % 2 == 1, pos = center }
	end
	if ownerManual then
		attachStormGrade(sk)
	end
	stormSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	for _, h in sk.bakes do
		stopFlip(h)
	end
	if sk.grade then
		sk.grade:Destroy()
	end
	for h in sk.ghost.meshes do
		pcall(function()
			h:Release()
		end)
	end
	if Pool then
		pcall(Pool.ReleaseCast, sk.poolId)
	end
	if stormSky == sk then
		stormSky = nil
	end
end

local function stepSky(now)
	local sk = stormSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local pile = easeOut(window(now, sk.startAt, sk.pileEnd), 1.8)
	local tear = if sk.tearAt then easeOut(window(now, sk.tearAt, sk.tearAt + 0.6), 2.2) else 0
	local fadeOut = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	sk.pile, sk.tear, sk.fadeOut = pile, tear, fadeOut
	for _, clump in sk.clumps do
		clump.pos = skyClumpPos(sk, clump, now, pile, tear)
	end
	if sk.refresh then
		-- Extended by a second Q: re-emit the loops so they live to the new end (same emitters, no new budget).
		sk.refresh = false
		for _, h in sk.bakes do
			stopFlip(h)
		end
		table.clear(sk.bakes)
	end
	if #sk.bakes == 0 and now >= sk.startAt then
		for _, clump in sk.clumps do
			local h = burst(sk.ghost, "Species/S50", "Thunderhead", {
				at = function()
					return cameraFacing(clump.pos)
				end,
				size = if clump.horizon then 96 else 78,
				loopFor = math.max(0.2, sk.untilAt - now),
				brightness = 1.6,
				color = { dark = SKY_BODY, emissive = SKY_RIM, core = CORE },
				passes = if sk.reduced then { "dark", "emissive" } else { "dark", "emissive", "core" },
			}, sk.poolId)
			if h then
				table.insert(sk.bakes, h)
			end
		end
		if #sk.bakes == 0 then
			sk.bakes[1] = false
		end
	end
	-- The storm grade: the scene darkens with the sky (eased, never a flash), scaled with camera distance.
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 70) / 60)
	local storm = math.min(pile, 1 - fadeOut) * near
	sk.storm = storm
	if sk.grade then
		sk.grade.Brightness = -0.2 * storm + 0.06 * tear * (1 - fadeOut) * near
		sk.grade.Contrast = 0.15 * storm
		sk.grade.Saturation = -0.3 * storm
		sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(160, 170, 235), storm)
	end
end

function Moves.Q(st)
	local holder = holderFor(st)
	st.holder = holder
	local hammer = holder.hammer
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local center = (parts[8] and parts[8].origin) or st.origin or Vector3.zero
	center = floorBelow(center)
	local cloudY = center.Y + 50
	local reduced = st.quality == "Reduced"
	local eighth = (st.parts[8] and st.parts[8].at) or (st.contactAt + 2.25)
	local tolls = {}
	for k = 1, 7 do
		tolls[k] = (st.parts[k] and st.parts[k].at) or (st.contactAt + (k - 1) * 0.3)
	end
	st.extra = st.extra or {}
	local folder = Instance.new("Folder")
	folder.Name = "S50Storm"
	folder.Parent = hammerParent()
	table.insert(st.extra, folder)

	-- The storm sky (clouds, rims, grade) is shared: one per client, extended by a second Q.
	local sky = acquireSky(st, center, cloudY)
	sky.tearAt = math.max(sky.tearAt or 0, eighth)
	st.cloudPoint = soundAt(st, "Cloud", center + UP * 12, 0.52)
	local discH = mesh(st, "SpiralDisc", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(6, 0.25, 6), transparency = 1 })
	local discRim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(6, 0.4, 6), transparency = 1 })
	local tearRing = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(4, 0.4, 4) })
	local tearGlow = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(4, 0.1, 4), transparency = 1 })
	local godRay = nil
	local eyes = {}
	if st.kind == "pet" then
		for _, s in { -1, 1 } do
			local e = Instance.new("Part")
			e.Name = "S50WhiteEye"
			e.Shape = Enum.PartType.Ball
			e.Material = Enum.Material.Neon
			e.Color = CORE
			e.Size = Vector3.new(0.55, 0.42, 0.2)
			e.Anchored, e.CanCollide, e.CanQuery, e.CanTouch, e.CastShadow = true, false, false, false, false
			e.Transparency = 1
			e.Parent = folder
			table.insert(eyes, { part = e, side = s })
		end
	end
	local antlerLoops = nil
	local bolts = {}
	local columns = {}
	local flashes = {}
	local struck = {}
	local eighthDone = false
	local dropScale = nil
	local startT = st.windupAt
	-- A bolt read as 15 across: the jagged bolt planes, a blue glow column 15 across and a white-hot core column.
	local function strikeColumn(strike, height, width, t0, t1)
		local glow = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = BLUE, outline = false, transparency = 0.55,
			size = Vector3.new(width, height, width), cframe = CFrame.new(strike) })
		local core = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.05,
			size = Vector3.new(width * 0.24, height, width * 0.24), cframe = CFrame.new(strike) })
		table.insert(columns, { glow = glow, core = core, strike = strike, height = height, width = width, t0 = t0, t1 = t1 })
	end
	-- An internal flash: the cloud nearest the strike lights from inside for 0.2 s.
	local function cloudFlash(strike, t0)
		local best, bestD = nil, math.huge
		for _, clump in sky.clumps do
			if not clump.horizon then
				local d = (Vector3.new(clump.pos.X, 0, clump.pos.Z) - Vector3.new(strike.X, 0, strike.Z)).Magnitude
				if d < bestD then
					best, bestD = clump, d
				end
			end
		end
		local at = if best then best.pos else Vector3.new(strike.X, cloudY, strike.Z)
		local h = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = Color3.fromRGB(205, 228, 255), outline = false, transparency = 0.35,
			size = Vector3.one * 26, cframe = CFrame.new(at) }, sky.poolId)
		table.insert(flashes, { h = h, t0 = t0, at = at })
	end
	addLayer(st, function(t)
		-- 1. The shared sky steps itself (stepSky); this cast reads it for its stage log.
		local fadeOut = smooth(window(t, st.tailUntil - 0.8, st.tailUntil))
		stamp(st, "clouds", (sky.pile or 0) * (1 - (sky.fadeOut or 0)))
		stamp(st, "stormGrade", sky.storm or 0)
		st.cloudDebug = sky.clumps
		-- 2. The caster's grip: antlers crackle, eyes go white, the hammer spins into a disc of light overhead.
		local grip = gripFrame(st)
		local spinUp = smooth(window(t, startT + 0.2, st.releaseAt))
		local spinning = t < eighth - 0.12
		if grip and holder.owner == st.castId and spinning then
			local overhead = grip * CFrame.new(0, 1.6 * spinUp, 0)
			local angle = (t - startT) * (4 + 34 * spinUp)
			hammer:PivotTo(overhead * CFrame.Angles(0, angle, 0) * rot(-70 * spinUp, 0, 0))
			hammer:SetGlow(spinUp)
			hammer:SetHot(spinUp)
			local discFrame = overhead * CFrame.new(0, 3.2, 0)
			if discH then
				discH:SetSize(Vector3.new(1, 0.04, 1) * (12 * spinUp + 0.5))
				discH:PivotTo(discFrame * CFrame.Angles(0, -angle * 0.5, 0))
				discH:SetTransparency(fadeTo(math.clamp(1 - spinUp * 0.92, 0, 1), warningOpacity(discFrame.Position)))
			end
			if discRim then
				discRim:SetSize(Vector3.new(13 * spinUp + 0.5, 0.6, 13 * spinUp + 0.5))
				discRim:PivotTo(discFrame)
				discRim:SetTransparency(fadeTo(math.clamp(1 - spinUp * 0.9, 0, 1), warningOpacity(discFrame.Position)))
			end
			stamp(st, "hammerDisc", spinUp)
		else
			hide(discH)
			hide(discRim)
		end
		if st.kind == "pet" and not antlerLoops and t >= startT + 0.15 then
			antlerLoops = {}
			for _, name in { "CastOriginL", "CastOriginR" } do
				local socket = findAttachment(st.model, name)
				if socket then
					local h = burst(st, "Energy", "ArcCrawl", { at = function()
						return cameraFacing(socketFrame(socket).Position)
					end, size = 7, loopFor = eighth - t + 0.3 })
					if h then
						table.insert(antlerLoops, h)
						table.insert(st.flips, h)
					end
				end
			end
		end
		local headGroup = st.model and st.model:FindFirstChild("Articulation") and st.model.Articulation:FindFirstChild("Head")
		for _, eye in eyes do
			local on = envelope(t, startT + 0.3, eighth + 0.8, 0.3, 0.4)
			if headGroup then
				eye.part.CFrame = headGroup.CFrame * CFrame.new(eye.side * 0.62, 0.3, -0.97)
			end
			eye.part.Transparency = 1 - on
		end
		-- 3. Seven bolts, one per toll, each 15 across, from the cloud to the ring; each lights the cloud inside.
		for k = 1, 7 do
			if t >= tolls[k] - 0.04 and not struck[k] then
				struck[k] = true
				local pfp = parts[k]
				local strike = floorBelow((pfp and pfp.origin) or center)
				soundAt(st, "Spark", strike, 0.46, 0.91 + 0.035 * k)
				local height = math.max(30, cloudY - strike.Y - 4)
				table.insert(bolts, boltPiece(st, strike, height, 15, tolls[k] - 0.04, tolls[k] + 0.3, { layer = "tollBolt" }))
				strikeColumn(strike, height, 15, tolls[k] - 0.04, tolls[k] + 0.32)
				cloudFlash(strike, tolls[k] - 0.02)
				burst(st, "Energy", "BoltStrike", { at = CFrame.new(strike), size = height * 1.15, lifetime = 0.55, brightness = 2 })
				-- The great bell: a toll ring rolls out under the cloud at every strike.
				burst(st, "Energy", "RingPulse", { at = CFrame.new(Vector3.new(center.X, cloudY - 8, center.Z)) * rot(90, 0, 0), size = 70, flat = true, lifetime = 0.8 })
				table.insert(st.layers, groundRing(st, strike, 2, 13.6, tolls[k], tolls[k] + 0.4, PALE, 1.0))
			end
		end
		for i = #bolts, 1, -1 do
			if not bolts[i].step(t) then
				bolts[i].free()
				table.remove(bolts, i)
			end
		end
		for i = #columns, 1, -1 do
			local c = columns[i]
			local k = window(t, c.t0, c.t1)
			local on = t >= c.t0 and t <= c.t1
			for _, pair in { { c.glow, 0.55, 1 }, { c.core, 0.05, 0.24 } } do
				local h = pair[1]
				if h then
					if not on then
						h:SetTransparency(1)
					else
						local w = c.width * pair[3] * (1 - 0.45 * k)
						h:SetSize(Vector3.new(w, c.height, w))
						h:PivotTo(CFrame.new(c.strike))
						h:SetTransparency(fadeTo(math.clamp(pair[2] + (1 - pair[2]) * k ^ 2, 0, 1), warningOpacity(c.strike)))
					end
				end
			end
			if t > c.t1 + 0.05 then
				free(st, c.glow)
				free(st, c.core)
				table.remove(columns, i)
			end
		end
		for i = #flashes, 1, -1 do
			local f = flashes[i]
			local k = window(t, f.t0, f.t0 + 0.22)
			if f.h then
				f.h:SetSize(Vector3.one * (26 + 14 * k))
				f.h:PivotTo(CFrame.new(f.at))
				f.h:SetTransparency(if t < f.t0 then 1 else math.clamp(0.35 + 0.65 * k, 0, 1))
				stamp(st, "cloudFlash", if t >= f.t0 and k < 1 then 1 - k else 0)
			end
			if k >= 1 then
				if f.h then
					free(st, f.h)
				end
				table.remove(flashes, i)
			end
		end
		-- 4. The eighth: the hammer, grown huge, comes down in the middle; the cloud tears open in a circle.
		local dropStart = eighth - 0.16
		if t >= dropStart then
			local k = smooth(window(t, dropStart, eighth))
			local big = 3.2
			local top = CFrame.new(Vector3.new(center.X, cloudY - 6, center.Z)) * rot(180, 0, 0)
			local landed = CFrame.new(center + UP * (HAMMER_TOP * big - 1.2)) * rot(180, 30, 0)
			dropScale = dropScale or hammer.scale
			hammer:SetScale(dropScale + (big - dropScale) * k)
			hammer:PivotTo(top:Lerp(landed, k))
			hammer:SetGlow(1)
			hammer:SetHot(1 - smooth(window(t, eighth + 0.4, eighth + 1.4)) * 0.6)
			stamp(st, "hammerDrop", k)
		end
		if t >= eighth - 0.03 and not eighthDone then
			eighthDone = true
			soundAt(st, "Thunderhead", center, 0.90)
			local slamHeight = math.max(40, cloudY - center.Y - 2)
			table.insert(bolts, boltPiece(st, center, slamHeight, 22, eighth - 0.03, eighth + 0.45, { layer = "eighthBolt" }))
			strikeColumn(center, slamHeight, 22, eighth - 0.03, eighth + 0.5)
			burst(st, "Energy", "BoltStrike", { at = CFrame.new(center), size = 70, lifetime = 0.55, brightness = 2.2 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(center + UP * 10), size = 46, lifetime = 0.6 })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(center), size = 40, lifetime = 2.0 })
			burst(st, "Impact", "ShockDome", { at = CFrame.new(center), size = 52, lifetime = 0.75 })
			bellToll(st, cameraFacing(center + UP * 12), 40)
			table.insert(st.layers, groundRing(st, center, 4, 40, eighth, eighth + 0.7, CORE, 1.4))
			godRay = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false,
				size = Vector3.new(14, cloudY - center.Y, 14), cframe = CFrame.new(center), transparency = 0.3 })
		end
		-- The tear: a widening white ring and a blazing disc of open sky above the hammer, brightest at the end.
		local tearTop = Vector3.new(center.X, cloudY - 4, center.Z)
		if tearRing then
			if t < eighth then
				hide(tearRing)
			else
				local k = window(t, eighth, eighth + 0.9)
				local r = 6 + 32 * easeOut(k, 2)
				tearRing:SetSize(Vector3.new(2 * r, 2.6 * (1 - k * 0.4), 2 * r))
				tearRing:PivotTo(CFrame.new(tearTop))
				tearRing:SetTransparency(math.clamp(fadeOut, 0, 1))
			end
		end
		if tearGlow then
			if t < eighth then
				hide(tearGlow)
			else
				local k = window(t, eighth, eighth + 0.9)
				local r = 5 + 30 * easeOut(k, 2)
				tearGlow:SetSize(Vector3.new(2 * r, 0.4, 2 * r))
				tearGlow:PivotTo(CFrame.new(tearTop + UP * 0.5))
				tearGlow:SetTransparency(math.clamp(0.05 + 0.95 * fadeOut, 0, 1))
				stamp(st, "cloudTear", r * (1 - fadeOut))
			end
		end
		if godRay then
			local k = window(t, eighth, st.tailUntil - 0.2)
			godRay:SetSize(Vector3.new(14 * (1 - 0.4 * k), cloudY - center.Y, 14 * (1 - 0.4 * k)))
			godRay:SetTransparency(fadeTo(math.clamp(0.3 + 0.7 * k, 0, 1), warningOpacity(center)))
			stamp(st, "godRay", 1 - k)
		end
		return t < st.tailUntil
	end)
	st.handOff = function()
		return hammer, center
	end
	st.perform = function(t, motion)
		local rise = smooth(window(t, startT, st.releaseAt))
		local hold = 1 - smooth(window(t, eighth - 0.18, eighth))
		local recover = smooth(window(t, eighth + 0.3, eighth + 1.0))
		local up = rise * hold
		local slamW = (1 - hold) * (1 - recover)
		-- Rise off the ground (4 studs) with the legs tucked, head raised to the storm, then dive and slam.
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, 4 * up - 0.3 * slamW, 0) * rot(-6 * up + 8 * slamW, 0, 0)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(46, 0, 0), up)
			poseAdd(motion, "Hind" .. s, rot(-38, 0, 0), up)
			poseAdd(motion, "Fore" .. s, rot(-14, 0, 0), slamW)
		end
		poseAdd(motion, "Head", rot(-26, 0, 0), up)
		poseAdd(motion, "Head", rot(30, 0, 0), slamW)
		poseAdd(motion, "Tail", rot(-30, 0, 0), up)
	end
end

-- ── Hook: the lying hammer (Burn field after F and Q) ─────────────────────────────────────────────
-- The field ticks at plantedAt + k * tick until expiresAt (AbilityMechanics/Hooks). Each tick is a bolt from the
-- sky onto the lying hammer; a CastPulse with hits adds contact sparks. Drawn on the field's own schedule so the
-- picture matches every damage tick, hit or miss.
local function plantField(st, payload)
	local field = payload.field
	if type(field) ~= "table" or fields[field.id] then
		return
	end
	local origin = payload.origin or (field.footprint and field.footprint.origin)
	if typeof(origin) ~= "Vector3" then
		return
	end
	local hammer, holderKey = nil, nil
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		hammer = h.hammer
		holderKey = h.key
	end
	local plantedAt = payload.at or serverNow()
	local f = {
		id = field.id,
		st = st,
		poolId = tostring(st.castId) .. "#hook",
		origin = floorBelow(origin),
		plantedAt = plantedAt,
		tick = field.tick or 1,
		expiresAt = field.expiresAt or (plantedAt + (field.duration or 4)),
		hammer = hammer,
		holderKey = holderKey,
		nextTick = 1,
		bolts = {},
		crawl = nil,
	}
	-- Detach the hammer from the caster: it now belongs to the field until it flies home.
	if holderKey then
		holders[holderKey] = nil
	end
	fields[field.id] = f
end

local function stepField(f, now)
	local st = f.st
	local quality = st.quality
	local ghost = { castId = f.poolId, quality = quality, meshes = f.meshes or {} }
	f.meshes = ghost.meshes
	if not f.crawl and now >= f.plantedAt + 0.3 and Flip then
		f.crawl = burst(ghost, "Energy", "ArcCrawl", { at = function()
			return cameraFacing(f.origin + UP * 3)
		end, size = 9, loopFor = f.expiresAt - now }, f.poolId)
	end
	while f.plantedAt + f.nextTick * f.tick <= now + 0.04 and f.plantedAt + f.nextTick * f.tick <= f.expiresAt + 1e-3 do
		local at = f.plantedAt + f.nextTick * f.tick
		f.nextTick += 1
		local top = f.hammer and f.hammer:Head() or (f.origin + UP * 4)
		local strike = Vector3.new(top.X, f.origin.Y, top.Z)
		if now - at < 0.18 then soundAt(st, "Spark", strike, 0.19, 1.16) end
		table.insert(f.bolts, boltPiece(ghost, strike, 30, 6, at - 0.02, at + 0.22, nil, f.poolId))
		burst(ghost, "Energy", "BoltStrike", { at = CFrame.new(strike), size = 34, lifetime = 0.55 }, f.poolId)
		burst(ghost, "Energy", "SparkShower", { at = CFrame.new(top), size = 12, lifetime = 0.6 }, f.poolId)
	end
	for i = #f.bolts, 1, -1 do
		if not f.bolts[i].step(now) then
			f.bolts[i].free()
			table.remove(f.bolts, i)
		end
	end
	if f.hammer then
		f.hammer:SetGlow(0.5 + 0.5 * math.sin(now * 14))
	end
	if now > f.expiresAt then
		-- The hammer lifts and flies home to the sky (it answers again on the next cast).
		local k = window(now, f.expiresAt, f.expiresAt + 0.45)
		if f.hammer then
			local frame = f.hammer.frame
			f.hammer:PivotTo(frame + UP * (k * 2.5))
			f.hammer:SetAlpha(k)
		end
		if k >= 1 then
			for _, b in f.bolts do
				b.free()
			end
			if f.hammer then
				f.hammer:Destroy()
			end
			if Pool then
				pcall(Pool.ReleaseCast, f.poolId)
			end
			stopFlip(f.crawl)
			fields[f.id] = nil
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
-- Skinned companion pose (near5-1210): with AbilityOverhaul on, CastDirector poses only the avatar for a migrated
-- kit, and the Articulation performance in this module needs the legacy block rig, so a pet cast asks PetController
-- for this species' BodyPlanProfiles casts[action] pose on the server cast clock (the legacy path's pose).
local petPoser
local function posePetCaster(payload, st)
	if petPoser == nil then
		petPoser = optional(controllers, "PetController") or false -- required lazily: no load-order cycle
	end
	if petPoser and petPoser.Pose then
		pcall(petPoser.Pose, st.userId, payload.action, st.windupAt, st.releaseAt, "Pet", payload.aim, payload.solo,
			payload.targetId, st.slot, st.species or KIT_ID)
	end
end

local function onAccepted(payload)
	local kit = payload.abilityKit
	if type(kit) ~= "table" or (kit.kitId or kit.speciesId) ~= KIT_ID or payload.replay then
		stats.ignored += 1
		return
	end
	if casts[payload.castId] then
		return
	end
	stats.accepted += 1
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	if st.kind == "pet" then
		posePetCaster(payload, st)
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S50] " .. tostring(err))
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		onAccepted(payload)
		return
	end
	local st = casts[payload.castId]
	if kind == "CastVerb" then
		if payload.verb == "Burn" and type(payload.field) == "table" then
			st = st or (S50.Recent and S50.Recent[payload.castId])
			if st then
				plantField(st, payload)
			end
		end
		return
	end
	if not st then
		return
	end
	if kind == "CastPulse" then
		if payload.beat == "burn" then
			return
		end
		table.insert(st.pulses, payload)
	elseif kind == "CastResolved" then
		st.resolved = true
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S50.Recent = recent

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			do
				local model = st.model or companionModel(st.userId)
				st.model = model
				if model and model.PrimaryPart then
					local motion = petMotions[model] or {}
					petMotions[model] = motion
					local ok, err = pcall(st.perform, t, motion)
					if not ok then
						stats.errors += 1
						stats.lastError = tostring(err)
					end
				end
			end
		end
	end
	for model, motion in petMotions do
		local ok, err = pcall(applyPose, model, motion)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end
	for id, st in casts do
		qualityOf(st)
		local alive = false
		for i = #st.layers, 1, -1 do
			local ok, keep = pcall(st.layers[i], st.t)
			if not ok then
				noteError(keep)
				keep = false
			end
			if keep then
				alive = true
			else
				table.remove(st.layers, i)
			end
		end
		-- Ends on the cast clock only (batch 1, G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer.
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	if not S50.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
	for _, f in fields do
		if S50.frozen then
			break
		end
		local ok, err = pcall(stepField, f, now)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			fields[f.id] = nil
		end
	end
	-- Law 11 for every live hammer (held, thrown, planted or lying): fade inside a live enemy warning.
	-- Batch 1: every hammer part is tested at any height (the gate found the held hammer's flares, lips and studs
	-- opaque for up to 11 samples: a hand-held head sits above the floor-band test the warning used by default).
	local function hammerOpacity(hammer)
		local o = math.min(warningOpacity(hammer:Head(), true), warningOpacity(hammer.frame.Position, true))
		for _, pos in hammer.points do
			if o < 1 then
				break
			end
			o = math.min(o, warningOpacity(pos, true))
		end
		return o
	end
	for _, h in holders do
		if h.hammer.model then
			h.hammer:SetLaw11(1 - hammerOpacity(h.hammer))
		end
	end
	for _, f in fields do
		if f.hammer and f.hammer.model then
			f.hammer:SetLaw11(1 - hammerOpacity(f.hammer))
		end
	end
	-- Holders: a hammer not reclaimed by the next cast flies up and away.
	for key, h in holders do
		if S50.frozen then
			break
		elseif h.releasedAt and now > h.releasedAt then
			local k = window(now, h.releasedAt, h.releasedAt + 0.3)
			h.hammer:PivotTo(h.hammer.frame + UP * (k * 3))
			h.hammer:SetAlpha(k)
			if k >= 1 then
				h.hammer:Destroy()
				holders[key] = nil
			end
		elseif not h.releasedAt and not casts[h.owner] then
			h.releasedAt = now + 0.3
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S50.Start()
	if started then
		return
	end
	started = true
	S50.connections = {}
	RunService:BindToRenderStep("S50SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) or next(fields) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote then
			return
		end
		if S50.stopped then
			return
		end
		S50.connections[#S50.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S50.Event, only CastVerb comes from here.
			if (routed and kind ~= "CastVerb") then
				return
			end
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays so the first cast shows them (package 4: first use of a cold sheet is blank).
	-- The player's Preload is gated on AbilityOverhaul, so warm again when the switch turns on.
	local warmed = false
	local function warm()
		if warmed or not (Flip and Flip.Preload) then
			return
		end
		warmed = true
		task.spawn(Sound.Preload, audioCues)
		local list = { { "Energy", "BoltStrike" }, { "Energy", "RingPulse" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" },
			{ "Energy", "EnergyImpact" }, { "Energy", "ArcCrawl" }, { "Energy", "MuzzleFlare" }, { "Energy", "BoltStrip" },
			{ "Energy", "EnergyMotes" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" },
			{ "Impact", "ShockDome" }, { "Impact", "SpeedCone" } }
		if Species and Species.Registered and Species.Registered() then
			table.insert(list, { "Species/S50", "HammerHelix" })
			table.insert(list, { "Species/S50", "Thunderhead" })
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
	warm()
end

function S50.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local flipInfo = {}
		for i, h in st.flips do
			if type(h) == "table" and i <= 10 then
				table.insert(flipInfo, string.format("%s/%s e=%d drop=%s stop=%s", tostring(h.library), tostring(h.effect), h.emitters and #h.emitters or -1,
					h.dropped and table.concat(h.dropped, ",") or "", tostring(h.stopped)))
			end
		end
		local clouds = {}
		for i, c in st.cloudDebug or {} do
			if i <= 7 then
				table.insert(clouds, tostring(Vector3.new(math.floor(c.pos.X), math.floor(c.pos.Y), math.floor(c.pos.Z))))
			end
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget, flips = #st.flips, flipInfo = flipInfo, clouds = clouds })
	end
	local lying = 0
	for _ in fields do
		lying += 1
	end
	local hammers = 0
	for _ in holders do
		hammers += 1
	end
	return { stats = stats, live = live, fields = lying, holders = hammers, species = Species ~= nil and Species.Registered and Species.Registered() or false }
end

-- Studio capture helper: wait for the next S50 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S50.WaitFreeze(slot, field, offset, kind, timeout)
	if not IS_STUDIO then
		return nil
	end
	local deadline = os.clock() + (timeout or 10)
	local st
	while os.clock() < deadline do
		for _, candidate in casts do
			if candidate.slot == slot and (kind == nil or candidate.kind == kind) and not candidate.frozenSeen then
				st = candidate
				break
			end
		end
		if st then
			break
		end
		task.wait()
	end
	if not st then
		return { error = "no cast" }
	end
	st.frozenSeen = true
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	while clockOf(st.castId) < target and os.clock() < deadline + 10 do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S50.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S50.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S50.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S50.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S50.Thaw()
	S50.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S50.Stop()
	S50.stopped = true
	RunService:UnbindFromRenderStep("S50SpeciesLayers")
	for _, c in S50.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, h in holders do
		h.hammer:Destroy()
		holders[key] = nil
	end
	for id, f in fields do
		if f.hammer then
			f.hammer:Destroy()
		end
		fields[id] = nil
	end
end

function S50.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S50.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S50StudioBridge")
	if bridge then
		bridge.OnInvoke = function(command, ...)
			local fn = fresh[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
	end
	return true
end

-- Per-layer stage logs of the last 24 casts (seconds after windupAt), or one cast's log.
function S50.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe: play one species bake at a point and report the handle (game VM).
function S50.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, "Species/S50", effect or "Thunderhead", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s50probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s50probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S50.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	if opts.follow then
		local fixed = at
		opts.at = function()
			return fixed
		end
	else
		opts.at = at
	end
	opts.follow = nil
	opts.castId = opts.castId or "s50probe2"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S50 atlas bodies with a full cast pose (the re-pose is per S50 body only).
function S50.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = hammerParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = Vector3.new(0, 0, 2.2), root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
			poseAdd(motion, "Head", rot(-20, 15, 5), 1)
			poseAdd(motion, "Body", rot(5, -10, 0), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "Fore" .. sd, rot(40, 0, 0), 1)
				poseAdd(motion, "Hind" .. sd, rot(-15, 0, 0), 1)
			end
			poseAdd(motion, "Tail", rot(20, 10, 0), 1)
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
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak, partsPerBody = rigs and nil }
end

S50.Moves = Moves
S50.Hammer = Hammer

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S50StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S50StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S50[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S50.Start()

return S50
