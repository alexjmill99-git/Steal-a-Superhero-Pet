--!nonstrict
-- S10 Voltquill species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s10-1130).
--
-- Kit: Shared.Pets.AbilityKits.S10 (roster-3 "S10 Voltquill": quill launcher, Tier 1, Standard, volt yellow and magnet
-- violet). Template: S50 (rigid-group re-pose), plumbing from the baseline-A S35/S50 modules (cast-clock endings, G19)
-- and the native-group re-pose of S13. This module draws what is Voltquill's own on top of the Cast Director's shared
-- spectacle stack: the quills (flying, planted and the hook's lightning rods), the current (star arcs, sheets of
-- current, field lines, spark banks, the Faraday cage), the species Niagara layers (shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.S10VoltquillNiagara, library "Voltquill") and the cast performance of the NextTen native
-- porcupine (rigid groups Root, Body, Head, ForeL/R, HindL/R, QuillBankL/Core/R re-posed at Character+2, after
-- PetController's BulkMoveTo). The avatar's body belongs to the universal cast clip; a manual cast launches its quills
-- from the avatar's right hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S10". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and the gate tool's holds pause the cast. Casts end on the cast clock (G19).
-- Hook "Lightning rods": ground Mark CastVerbs plant rods (plant at="ring"|"lane"); strike targets
-- ({ phase = "strike", rod = id }, op detonate keep=true) arc to each rod, which stays standing for its 6 s. Rods live
-- in their own pool carriers (S10rod:<id>), outlive the cast that planted them and fade through WarningFactor.
-- Law 11: every species part fades to 35% inside a live enemy warning each frame.
--
-- Studio entry points (S10StudioBridge): Debug, LayerLog, WaitFreeze, FreezeAt, Thaw, Bench, Probe, Rods, Stop, Reload.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S10 = {}

local KIT_ID = "S10"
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
local Flip = optional(controllers, "AbilityFlipbookPlayer")
-- Soft-hero retrofit G03 (claude-retrofit-g03-1209, 9 Dec): the sheets of current are kit light panes (AbilitySoftPane)
-- and the deep-violet hazes behind the E fans and R banks are Niagara smoke riding with them (AbilitySoftVolume). The
-- old flat parts stay as the fallback when either helper is missing.
local Soft = optional(controllers, "AbilitySoftVolume")
local Pane = optional(controllers, "AbilitySoftPane")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S10VoltquillNiagara), registered as AbilityLibrary.Voltquill
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S10VoltquillNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Voltquill = lib.Voltquill or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 252, 228) -- kit core: warm white-hot
local VOLT = Color3.fromRGB(255, 210, 36) -- kit saturated: volt yellow
local VOLT_HOT = Color3.fromRGB(255, 238, 140)
local VIOLET = Color3.fromRGB(136, 70, 232) -- kit complement: magnet violet (the second hue)
local VIOLET_LIGHT = Color3.fromRGB(184, 132, 255)
local DUSK = Color3.fromRGB(38, 16, 66) -- kit dark: deep magnet violet (alpha haze, outline shells)
local EMBER = Color3.fromRGB(70, 36, 52) -- a burnt-out quill
local VOLTTINT = { emissive = VOLT, core = CORE, dark = DUSK }
local VIOLETTINT = { emissive = VIOLET, core = CORE, dark = DUSK }
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)
local LIB = "Voltquill"

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, rods = 0, strikes = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S10/audio-cues.md in scratch lists the cues) ──────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S10.SetAudioHook(fn)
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
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows.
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
	local relT = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		log.layers[name] = { first = relT, peak = relT, last = relT, peakAmount = amount }
	else
		row.last = relT
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, relT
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
	opts.lifetime = opts.lifetime or 12
	opts.cframe = opts.cframe or PARK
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
local function burst(st, library, effect, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or VOLTTINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h then
		table.insert(st.flips, h)
	end
	return h
end

local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S10Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

-- Own flat parts (sheets of current, spark banks and their haze): anchored, non-colliding, in S10Props (a species
-- folder the gate finds), destroyed at the cast's End.
local function ownPart(st, color, material, transparency)
	local p = Instance.new("Part")
	p.Name = "S10Sheet"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = material or NEON
	p.Color = color or VOLT
	p.Transparency = 1
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(1, 1, 0.2)
	p.CFrame = PARK
	p.Parent = propParent()
	st.own = st.own or {}
	table.insert(st.own, p)
	return p
end

-- A flat sheet with the pool handle's API (SetSize, PivotTo about its bottom edge, SetTransparency, SetColor,
-- Release), registered with the cast's meshes so End and the law 11 pass treat it like a pooled mesh.
local Sheet = {}
Sheet.__index = Sheet
function Sheet:SetSize(size)
	self.Size = size
	self.Part.Size = size
	self:PivotTo(self.Pivot)
end
function Sheet:PivotTo(cf)
	self.Pivot = cf
	self.Part.CFrame = cf * CFrame.new(0, self.Size.Y * 0.5, 0)
end
function Sheet:SetTransparency(t)
	self.transparency = t
	self.Part.Transparency = t
end
function Sheet:SetColor(c)
	self.Part.Color = c
end
function Sheet:Release()
	self.released = true
	self.Part:Destroy()
end
local function plainSheet(st, color, material, transparency, size)
	local p = ownPart(st, color, material, transparency)
	local h = setmetatable({ Part = p, Size = size or Vector3.new(1, 1, 0.2), Pivot = PARK, transparency = 1, released = false }, Sheet)
	p.Size = h.Size
	st.meshes[h] = true
	return h
end

-- A sheet of current as a kit light pane (retrofit G03): one GlassPane mesh in the sheet's colour, no rim ribbons (the
-- move's white arcs already edge it). Same API as Sheet, so every call site and the law 11 pass are unchanged.
local PaneSheet = {}
PaneSheet.__index = PaneSheet
function PaneSheet:SetSize(size)
	self.Size = size
end
function PaneSheet:PivotTo(cf)
	self.Pivot = cf
end
function PaneSheet:SetTransparency(t)
	self.transparency = t
	if t >= 0.995 or self.Pivot == PARK then
		Pane.Hide(self.pane)
		return
	end
	local cf = self.Pivot
	Pane.Place(self.pane, cf.Position, cf.LookVector, self.Size.X, self.Size.Y, 1 - t)
end
function PaneSheet:SetColor(c)
	self.Part.Color = c
end
function PaneSheet:Release()
	if self.released then
		return
	end
	self.released = true
	pcall(Pane.Hide, self.pane)
	pcall(function()
		self.pane.fill:Release()
	end)
end

local function paneSet(st)
	if st.panes == nil then
		st.panes = false
		if Pane and Pane.Ready and Pane.Ready() then
			local ok, set = pcall(Pane.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, rim = false, edge = false, base = false,
				onError = function(err)
					stats.errors += 1
					stats.lastError = "pane: " .. tostring(err)
				end })
			st.panes = ok and set or false
		end
	end
	return st.panes or nil
end

local function sheet(st, color, material, transparency, size)
	if material == NEON and size and size.Y > 1 then
		local set = paneSet(st)
		local ok, pane = false, nil
		if set then
			ok, pane = pcall(Pane.Add, set, { colour = color, shell = 0 })
		end
		if ok and pane then
			local h = setmetatable({ pane = pane, Part = pane.fill.Part, Size = size, Pivot = PARK, transparency = 1, released = false }, PaneSheet)
			st.meshes[h] = true
			return h
		end
	end
	return plainSheet(st, color, material, transparency, size)
end

-- The cast's soft field (the shared smoke helper), or nil when the helper is missing.
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = st.floorY
			local ok, field = pcall(Soft.New, {
				castId = st.castId,
				quality = st.quality,
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					local p = if floorY and pos.Y < floorY then Vector3.new(pos.X, floorY, pos.Z) else pos
					if Ground and Ground.WarningFactor then
						local ok2, k = pcall(Ground.WarningFactor, p, true)
						if ok2 and type(k) == "number" then
							return k
						end
					end
					return 1
				end,
				onError = function(err)
					stats.errors += 1
					stats.lastError = "soft: " .. tostring(err)
				end,
			})
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

-- A deep-violet haze sheet as travelling smoke (retrofit G03). The fans and banks sweep the lane at 140-160 studs/s,
-- so each is one locked body (notes: fast bodies): the sheet's lobes, two rows up its height and one column per
-- 8 studs across, only measure it, and the body's volume fills those bounds and rides along. Each body has its own
-- colour (a hair apart), because ride volumes are keyed by colour. Same API as Sheet; hide = no lobes this frame.
local HAZE_TONES = { DUSK, Color3.fromRGB(39, 17, 68), Color3.fromRGB(37, 15, 64) }
local HazeSheet = {}
HazeSheet.__index = HazeSheet
function HazeSheet:SetSize(size)
	self.Size = size
end
function HazeSheet:PivotTo(cf)
	self.Pivot = cf
end
function HazeSheet:SetColor() end
function HazeSheet:Release()
	self.released = true
end
function HazeSheet:SetTransparency(t)
	self.transparency = t
	if self.released or t >= 0.995 or self.Pivot == PARK then
		return
	end
	local field = softField(self.st)
	if not field then
		return
	end
	if not self.lobes then
		self.lobes = {}
	end
	local w, h = self.Size.X, self.Size.Y
	local cols = math.max(1, math.floor(w / 8 + 0.5))
	local r = math.max(w / cols, h * 0.5) * 0.5 -- cell ~9 r: one sprite spans the sheet's half height, so puffs merge
	-- the old sheet was at least 50% clear: its opacity 0..0.5 maps to the lobe alpha 0..1 (birth line 0.45)
	local alpha = clamp01(2 * (1 - t))
	local cf = self.Pivot
	local n = 0
	local rows = self.rows or 2
	for row = 1, rows do
		for c = 1, cols do
			n += 1
			local tok = self.lobes[n]
			if not tok then
				tok = Soft.Lobe(field, self.colour, false, self.body)
				self.lobes[n] = tok
			end
			local x = ((c - 0.5) / cols - 0.5) * w
			local y = if rows == 1 then h * 0.5 else h * (if row == 1 then 0.27 else 0.73)
			Soft.Place(tok, (cf * CFrame.new(x, y, 0)).Position, r, alpha)
		end
	end
end
local function hazeSheet(st, which, size, look, rows)
	if Soft and Soft.Ready and Soft.Ready() then
		st.hazeBodies = st.hazeBodies or {}
		local body = st.hazeBodies[which]
		if not body then
			body = Soft.Body(look)
			st.hazeBodies[which] = body
		end
		return setmetatable({ st = st, body = body, colour = HAZE_TONES[(which - 1) % #HAZE_TONES + 1], Size = size, Pivot = PARK,
			transparency = 1, rows = rows }, HazeSheet)
	end
	return plainSheet(st, DUSK, PLASTIC, 0.5, size)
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

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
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

-- The point the quills leave from: the pet's quill bank (CastOrigin, or the left/right banks) or the casting hand.
local function launchPoint(st, which)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local name = if which == "L" then "CastOriginL" elseif which == "R" then "CastOriginR" else "CastOrigin"
		local a = findAttachment(model, name) or findAttachment(model, "CastOrigin")
		if a then
			return a.WorldPosition
		end
		if model then
			return model:GetPivot().Position + UP * 3
		end
	else
		local _, hand, root = avatarParts(st.userId)
		if hand then
			return hand.Position + UP * 0.8
		end
		if root then
			return root.Position + UP * 2
		end
	end
	return (st.origin or Vector3.zero) + UP * 3
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorBelow(position)
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal" } do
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
	rayParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, rayParams)
	return if hit then hit.Position else position
end

-- ── Cast performance: VoltquillRig (skinned body-plan, cloud v250) or the NextTen native body ─────────────────
-- Performance data is keyed by anatomical CHANNEL (Body, Head, ForeL/R, HindL/R, QuillBankL/Core/R), each a model-space
-- delta about the joint: -Z forward (the snout), +X right, +Y up. Positive pitch raises the front of a joint (nose up,
-- foreleg forward; on a quill bank it flares the quills up and back). Body may also translate (studs at scale 1).
-- A later retarget is a CHANNEL_BONES edit (S13's HaildrumCast -> HaildrumRig precedent).
--   Skinned rig (the S13 seam): each channel maps to bones with weights, composed in the same model-pivot basis as
--   PetController's setBone. Bones BodyPlanPose drives (profile.drives) are multiplied onto this frame's pose; the
--   rest are written absolutely and reset when no cast poses them. Runs at Character+2, after PetController.
--   Native body (fallback): channels are the rigid group names, re-posed about each group pivot (S13 native path).
local CHANNEL_BONES = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 0.75 }, { "FrontLowerL", 0.25 } },
	ForeR = { { "FrontR", 0.75 }, { "FrontLowerR", 0.25 } },
	HindL = { { "HindL", 0.8 }, { "HindLowerL", 0.2 } },
	HindR = { { "HindR", 0.8 }, { "HindLowerR", 0.2 } },
	QuillBankL = { { "QuillBankL", 1 } },
	QuillBankCore = { { "QuillBankCore", 1 } },
	QuillBankR = { { "QuillBankR", 1 } },
}
local GROUP_ORDER = { "Root", "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "QuillBankL", "QuillBankCore", "QuillBankR" }
local rigCache = setmetatable({}, { __mode = "k" })
local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function boneRigFor(model)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, got = pcall(BodyPlanPose.Get, species)
		profile = ok and got or nil
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
	for channel, targets in CHANNEL_BONES do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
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

local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		local boneRig = boneRigFor(model)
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
			local folder = art:FindFirstChild(pivot.Name)
			for _, part in folder and folder:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces }
		end
	end
	-- Parent-first order with each group's own parts (pivot + pieces).
	local ordered, seen = {}, {}
	local function visit(g)
		if seen[g] then
			return
		end
		seen[g] = true
		for _, other in groups do
			if other.pivot == g.parentPivot then
				visit(other)
				g.parent = other
			end
		end
		local own = { g.pivot }
		for _, part in g.pieces do
			table.insert(own, part)
		end
		g.own = own
		table.insert(ordered, g)
	end
	for _, name in GROUP_ORDER do
		if groups[name] then
			visit(groups[name])
		end
	end
	for _, g in groups do
		visit(g)
	end
	local rig = { kind = "groups", groups = groups, ordered = ordered, root = model.PrimaryPart }
	rigCache[model] = rig
	return rig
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
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in rig.ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = deltas[g.name]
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
	for i = #scratchParts, n + 1, -1 do
		scratchParts[i] = nil
		scratchFrames[i] = nil
	end
	if n > 0 then
		Workspace:BulkMoveTo(scratchParts, scratchFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Pose accumulator: composes weighted deltas per group.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Load (wind-up), strike (release) and recover weights for one cast.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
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
		parts = kit.parts or {},
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		strikeBursts = 0,
		rodsPlanted = {},
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	st.t = clockOf(st.castId)
	local fp0 = type(kit.footprint) == "table" and (if kit.footprint.parts then kit.footprint.parts[1] else kit.footprint) or nil
	local o = (fp0 and typeof(fp0.origin) == "Vector3" and fp0.origin) or st.origin
	st.floorY = if typeof(o) == "Vector3" then o.Y else 0
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local function finishState(st)
	if st.done then
		return
	end
	st.done = true
	for h in st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(st.meshes)
	for _, h in st.flips do
		stopFlip(h)
	end
	for _, p in st.own or {} do
		p:Destroy()
	end
	st.own = nil
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
	end
	if st.panes and Pane then
		pcall(Pane.End, st.panes)
		st.panes = nil
	end
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, every species part keeps at most 35% opacity (any height).
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- Law 8: the line from the follow camera to the caster stays clear of opaque geometry. Each frame the step stores the
-- camera position and its focus; a species part standing within CONE_R of that segment (in plan) or within 6 studs of
-- the focus is held at least CONE_T transparent (S13's R cone rule).
local CONE_R, CONE_T = 5, 0.78
local coneA, coneB = nil, nil
local NEAR_CAMERA = 18
local function inCone(p)
	if not coneA or typeof(p) ~= "Vector3" then
		return false
	end
	if (p - coneA).Magnitude < NEAR_CAMERA then
		return true -- a standing part right at the lens would wall off the screen edge
	end
	local a, b = flat(coneA), flat(coneB)
	local q = flat(p)
	if (q - b).Magnitude < 6 then
		return true
	end
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-3 then
		return false
	end
	local u = math.clamp((q - a):Dot(ab) / len2, 0, 1)
	return (a + ab * u - q).Magnitude < CONE_R
end

-- Sets a handle's transparency through law 11 sampled at its own position (and an extra point, e.g. its foot), and
-- through the camera cone (law 8).
local function show(h, transparency, at, at2)
	if not h then
		return
	end
	local k = warningOpacity(at)
	if at2 then
		k = math.min(k, warningOpacity(at2))
	end
	local tr = clamp01(transparency)
	if tr < CONE_T and (inCone(at) or (at2 and inCone(at2))) then
		tr = CONE_T
	end
	h:SetTransparency(fadeTo(tr, k))
end

-- Law 11 pass (lead's batch-1 finding, S13 pattern): after the layers pose a cast, every pooled mesh whose bottom is
-- below floor + 4 and whose column (clamped to no lower than the floor) lies inside a live warning keeps at most the
-- warning opacity. A layer sets the unfaded value each frame; a handle its layer left alone gets its value back first.
local LAW11_LOW = 4
local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	return warningOpacity(p)
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	local f = if (h.transparency or 0) < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = h.transparency or 0
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local law11Own = setmetatable({}, { __mode = "k" })
local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its layer did not set it this frame
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
	elseif rec then
		law11Own[part] = nil
	end
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or VOLT, outline = true, outlineColor = DUSK, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.35))
		show(h, k ^ 1.6, center)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── Electric primitives ──────────────────────────────────────────────────────────────────────────
-- A BoltStrip mesh (zigzag in its XY plane, strike point at the pivot, sky along +Y) stretched from `b` (pivot) to `a`
-- and turned to face the camera. Width jitter makes it flicker.
local function placeBolt(h, a, b, width, transparency, seed)
	if not h then
		return
	end
	local v = a - b
	local L = v.Magnitude
	if L < 0.1 then
		h:SetTransparency(1)
		return
	end
	local up = v / L
	local camera = Workspace.CurrentCamera
	local toCam = if camera then camera.CFrame.Position - b else Vector3.zAxis
	local right = up:Cross(toCam)
	if right.Magnitude < 1e-3 then
		right = up:Cross(Vector3.xAxis)
		if right.Magnitude < 1e-3 then
			right = up:Cross(Vector3.zAxis)
		end
	end
	right = right.Unit
	local back = right:Cross(up)
	-- The zigzag fills the mesh width: keep it at least ~12% of the length or the bolt reads as a straight bar.
	local w = math.max(width or 0, L * 0.12, 1.2) * (0.8 + 0.4 * hash(seed or 1))
	h:SetSize(Vector3.new(w, L, 0.3))
	h:PivotTo(CFrame.fromMatrix(b, right, up, back))
	show(h, transparency or 0, b, a)
end

local function bolt(st, color, poolId)
	return mesh(st, "BoltStrip", { material = NEON, color = color or CORE, outline = false, size = Vector3.new(1, 4, 0.3) }, poolId)
end

-- A quill: a hexagonal spike (base at the pivot) in volt yellow with a deep violet outline shell and a white-hot tip.
-- light = "notip" drops the tip, "nooutline" the outline shell, true both (pool budget: 120 parts per cast at Full,
-- 50 at Reduced; an outline shell is a second part).
local function quillPair(st, height, poolId, light)
	local outline = light == nil or light == "notip"
	local withTip = light == nil or light == "nooutline"
	local body = mesh(st, "SpikeSingle", { material = NEON, color = VOLT, outline = outline, outlineColor = DUSK, size = Vector3.new(0.15, 1, 0.15) * height }, poolId)
	local tip = if withTip then mesh(st, "SpikeSingle", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.09, 0.3, 0.09) * height }, poolId) else nil
	return { body = body, tip = tip, height = height }
end

-- Poses a quill with its base at `base` and its axis along `axis` (unit), scaled by `k` (0..1 of full height).
local function poseQuill(q, base, axis, k, transparency)
	if not q then
		return
	end
	local h = q.height * math.max(0.05, k)
	axis = if axis.Magnitude > 1e-3 then axis.Unit else UP
	local cf = CFrame.lookAt(base, base + axis) * CFrame.Angles(-math.pi / 2, 0, 0)
	if q.body then
		q.body:SetSize(Vector3.new(0.15 * (q.fat or 1) * h, h, 0.15 * (q.fat or 1) * h))
		q.body:PivotTo(cf)
		show(q.body, transparency or 0, base, base + axis * h)
	end
	if q.tip then
		q.tip:SetSize(Vector3.new(0.09 * h, 0.3 * h, 0.09 * h))
		q.tip:PivotTo(cf * CFrame.new(0, h * 0.72, 0))
		show(q.tip, transparency or 0, base + axis * h, base)
	end
end

local function hideQuill(q)
	if q then
		hide(q.body)
		hide(q.tip)
	end
end

local function freeQuill(st, q)
	if q then
		free(st, q.body)
		free(st, q.tip)
	end
end

-- The kit's plant at="ring" points (same maths as AbilityMechanics plantPoints), so flying quills land on the rods.
local function ringPoints(fp, count, ringRadius)
	local points = {}
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" then
		return points
	end
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local centre = fp.origin
	if fp.kind == "fan" then
		centre = fp.origin + dir * ((fp.radius or 24) * 0.55)
	elseif fp.kind == "lane" or fp.kind == "path" then
		centre = fp.origin + dir * ((fp.length or 0) * 0.5)
	end
	for i = 0, count - 1 do
		local a = i * 2 * math.pi / count
		table.insert(points, centre + (dir * math.cos(a) + side * math.sin(a)) * ringRadius)
	end
	return points, centre
end

local function partFootprint(st, index)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[index]
	end
	return fp
end

local function partAt(st, index)
	local part = st.parts[index]
	return if part and part.at then part.at else st.contactAt
end

-- ── The hook: lightning rods ─────────────────────────────────────────────────────────────────────
-- Rods are drawn from the server's ground Mark CastVerbs (plant), keyed by the planted object id, and live in their own
-- pool carrier for their lifetime. A strike target flashes the rod and draws an arc to it from the casting move.
local rods = {} -- id -> rod
local ROD_LIFE = 6

local function dropRod(rod)
	if rods[rod.id] == rod then
		rods[rod.id] = nil
	end
	if Pool and Pool.ReleaseCast then
		pcall(Pool.ReleaseCast, rod.key)
	end
	rod.dead = true
end

local function heightFor(st)
	if not st then
		return 10
	end
	if st.slot == "Q" then
		return 20
	elseif st.slot == "E" then
		return 9
	elseif st.slot == "M1" then
		return if st.finisher then 13 else 10
	end
	return 10
end

local function placeRod(st, id, position, at, lifetime)
	if not Pool or id == nil then
		return nil
	end
	local old = rods[id]
	if old then
		dropRod(old)
	end
	local key = "S10rod:" .. tostring(id)
	local height = heightFor(st)
	local carrier = { castId = key, quality = "Reduced", meshes = {} }
	local rod = { id = id, key = key, position = position, at = at, expires = at + (lifetime or ROD_LIFE), height = height, slot = st and st.slot }
	rod.quill = quillPair(carrier, height, key)
	rod.halo = mesh(carrier, "RingTorus", { material = NEON, color = VIOLET, outline = false, size = Vector3.new(2.6, 0.3, 2.6) }, key)
	rods[id] = rod
	stats.rods += 1
	if st then
		table.insert(st.rodsPlanted, rod)
	end
	return rod
end

-- Provisional rods: the client knows where the kit's ring plants land (same maths as the server), so it stands the
-- rods at contact and the plant event adopts them by position (no gap between the flying quill and its rod). A rod no
-- event adopts within 0.8 s (a plant the server skipped) is dropped.
local function provisionalRods(st, points)
	for i, p in points do
		local rod = placeRod(st, "pending:" .. tostring(st.castId) .. ":" .. i, p, serverNow(), ROD_LIFE)
		if rod then
			rod.pending = serverNow() + 0.8
			rod.castId = st.castId
		end
	end
end

local function adoptRod(st, id, position, at, lifetime)
	for oldId, rod in rods do
		if rod.pending and rod.castId == st.castId and flat(rod.position - position).Magnitude < 1.5 then
			rods[oldId] = nil
			rods[id] = rod
			rod.id = id
			rod.pending = nil
			rod.position = position
			rod.expires = at + (lifetime or ROD_LIFE)
			return rod
		end
	end
	return nil
end

local function stepRods(now)
	for id, rod in rods do
		if now >= rod.expires or (rod.pending and now > rod.pending) then
			dropRod(rod)
			continue
		end
		local age = now - rod.at
		local grow = easeOut(window(age, 0, 0.08), 2)
		local out = window(now, rod.expires - 0.4, rod.expires)
		local flash = if rod.flashAt then envelope(now, rod.flashAt, rod.flashAt + 0.3, 0.02, 0.26) else 0
		local burnt = if rod.burnAt then window(now, rod.burnAt, rod.burnAt + 0.25) else 0
		local q = rod.quill
		local h = rod.height * (1 - 0.1 * burnt)
		local cf = CFrame.new(rod.position) * CFrame.Angles(0, (hash(#tostring(id)) - 0.5) * 0.5, (hash(age > 0 and #tostring(id) + 3 or 1) - 0.5) * 0.08)
		local law = warningOpacity(rod.position)
		local cone = if inCone(rod.position) or (coneA and (rod.position + UP * rod.height * 0.5 - coneA).Magnitude < 27) then CONE_T else 0
		out = math.max(out, cone)
		if q.body then
			local w = (if rod.slot == "Q" then 0.08 else 0.15) * h
			q.body:SetSize(Vector3.new(w, h * grow, w))
			q.body:PivotTo(cf)
			local base = if flash > 0 then VOLT:Lerp(CORE, flash) else VOLT
			q.body:SetColor(base:Lerp(EMBER, burnt))
			-- the Q ring: glassy volt shafts under white tips, so forty rods read as a cage of current, not a fence
			q.body:SetTransparency(fadeTo(math.max(out, if rod.slot == "Q" then 0.42 else 0), law))
		end
		if q.tip then
			q.tip:SetSize(Vector3.new(0.09 * h, 0.3 * h * grow, 0.09 * h))
			q.tip:PivotTo(cf * CFrame.new(0, h * 0.72 * grow, 0))
			q.tip:SetColor(CORE:Lerp(DUSK, burnt * (1 - flash)))
			q.tip:SetTransparency(fadeTo(math.max(out, 0.0), law))
		end
		if rod.halo then
			local cycle = (age * 1.6) % 1
			local r = 2.6 + 3 * cycle + 4 * flash
			rod.halo:SetSize(Vector3.new(r, 0.3, r))
			rod.halo:PivotTo(CFrame.new(rod.position + UP * (0.3 + h * 0.85 * cycle)))
			rod.halo:SetColor(VIOLET:Lerp(CORE, flash))
			rod.halo:SetTransparency(fadeTo(math.min(1, 0.25 + 0.75 * cycle + out + burnt * 0.6 - flash), law))
		end
	end
end

local function rodTip(rod)
	return rod.position + UP * rod.height * 0.95
end

-- One strike: the rod flashes white, an arc runs to its tip from the move's source (or a bolt drops from the sky for
-- E), and a RodStrike bake plants at its foot (a few per cast, the rest are mesh-only).
local function strikeRod(st, rod)
	stats.strikes += 1
	rod.flashAt = serverNow()
	-- E draws the sky bolts onto its own six quills itself (its hero element, independent of event latency).
	if st.slot == "E" and table.find(st.rodsPlanted, rod) then
		return
	end
	-- Every rod is struck on the server; the drawn arcs are budgeted per cast (the rest flash only).
	st.strikeArcs = (st.strikeArcs or 0) + 1
	if st.strikeArcs > (if st.quality == "Full" then 12 else 4) then
		return
	end
	local t0 = st.t or clockOf(st.castId)
	local tip = rodTip(rod)
	local from
	if st.slot == "E" then
		from = rod.position + UP * 28
	elseif st.arcFrom then
		local ok, p = pcall(st.arcFrom, rod)
		from = if ok and typeof(p) == "Vector3" then p else nil
	end
	from = from or (launchPoint(st) + UP * 1)
	local width = if st.slot == "E" then 4.5 else nil
	local outer = bolt(st, if st.slot == "E" then VOLT_HOT else VIOLET_LIGHT)
	local inner = bolt(st, CORE)
	local limit = if st.quality == "Full" then (if st.slot == "E" then 6 else 4) else 2
	if st.strikeBursts < limit then
		st.strikeBursts += 1
		speciesBurst(st, "RodStrike", { at = cameraFacing(rod.position), size = if st.slot == "E" then 44 else math.max(18, rod.height * 2), lifetime = 0.5,
			color = if st.slot == "E" then VOLTTINT else VIOLETTINT })
	end
	cue("RodStrike", st, rod.position)
	addLayer(st, function(t)
		local k = window(t, t0, t0 + 0.32)
		local slot = math.floor(t * 30)
		if st.slot == "E" then
			local drop = easeOut(window(t, t0, t0 + 0.05), 2)
			local top = tip:Lerp(from, drop)
			placeBolt(outer, top, tip, width, k ^ 1.5, slot)
			placeBolt(inner, top, tip, (width or 3) * 0.45, clamp01(k * 1.4), slot + 7)
		else
			placeBolt(outer, from, tip, nil, k ^ 1.5, slot)
			placeBolt(inner, from, tip, 1.2, clamp01(k * 1.4), slot + 7)
		end
		stamp(st, "rodArc", 1 - k)
		if k >= 1 then
			free(st, outer)
			free(st, inner)
			return false
		end
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Quills fly from `from` to `to` over [t0, t1] on an arc of `apex` studs, point first, turning upright as they land.
local function flyQuill(q, from, to, t, t0, t1, apex, standK)
	local k = window(t, t0, t1)
	local pos = from:Lerp(to, k) + UP * (apex * 4 * k * (1 - k))
	local vel = (to - from) + UP * (apex * 4 * (1 - 2 * k))
	local turn = smooth(window(k, 0.7, 1))
	local axis = (if vel.Magnitude > 1e-3 then vel.Unit else UP):Lerp(UP, turn)
	poseQuill(q, pos - axis * q.height * (if k < 1 then 0.45 else 0), axis, (standK or 0.55) + (1 - (standK or 0.55)) * turn, 0)
	return k
end

-- M1 · Static quill. Each beat: a back-arch fires five quills that plant in a star and arc tip to tip (a pentagram
-- of current at quill-top height) with a bolt down the middle; the finisher is a wider star 13 tall with a 15-tall bolt.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = partFootprint(st, 1) or {}
	local ringR = if st.finisher then 8 elseif beat == 2 then 5.5 else 6.5
	local points, centre = ringPoints(fp, 5, ringR)
	if #points == 0 then
		return
	end
	centre = floorBelow(centre)
	local height = if st.finisher then 13 else 10
	local landT = st.contactAt
	local full = st.quality == "Full"
	local quills = {}
	for i, p in points do
		quills[i] = { q = quillPair(st, height), to = floorBelow(p), delay = (i - 1) * 0.012 }
	end
	local arcs, cores = {}, {}
	for i = 1, 5 do
		arcs[i] = bolt(st, VOLT_HOT)
		cores[i] = if full or i <= 3 then bolt(st, CORE) else nil
	end
	local spine = bolt(st, CORE)
	local spineGlow = bolt(st, VIOLET_LIGHT)
	local domeR = ringR + (if st.finisher then 6 else 4)
	local dome = mesh(st, "DomeSmooth", { material = NEON, color = VOLT_HOT, outline = false, transparency = 0.6, size = Vector3.new(2, 1, 2) * domeR })
	local haze = mesh(st, "ShockDisc", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.5, size = Vector3.new(2, 0.2, 2) * (ringR + 2) })
	local fanArcs = {}
	if beat == 2 and fp.kind == "fan" then
		for i = 1, (if full then 4 else 2) do
			fanArcs[i] = bolt(st, VIOLET_LIGHT)
		end
	end
	local spineH = if st.finisher then 15 else 11
	if st.finisher then
		-- the dark value: a deep violet skirt of haze round the foot of the star (alpha blended)
		local skirt = mesh(st, "RingWall", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.4, size = Vector3.new(2 * (ringR + 7), 5, 2 * (ringR + 7)) })
		addLayer(st, function(t)
			local k = window(t, landT, landT + 0.45)
			if t < landT or k >= 1 then
				hide(skirt)
				return t < landT
			end
			skirt:PivotTo(CFrame.new(centre))
			skirt:SetSize(Vector3.new(2 * (ringR + 7), 5 * (1 - 0.5 * k), 2 * (ringR + 7)))
			show(skirt, 0.35 + 0.65 * k, centre)
			return true
		end)
		local discR = (fp.radius or 18.7) * 0.94
		local disc = mesh(st, "ShockDisc", { material = NEON, color = VOLT, outline = false, transparency = 0.35, size = Vector3.new(2 * discR, 0.3, 2 * discR) })
		addLayer(st, function(t)
			local k = window(t, landT, landT + 0.4)
			if t < landT or k >= 1 then
				hide(disc)
				return t < landT
			end
			local grow = easeOut(window(t, landT, landT + 0.07), 2)
			disc:SetSize(Vector3.new(2 * discR * grow, 0.3, 2 * discR * grow))
			disc:PivotTo(CFrame.new(centre + UP * 0.08) * CFrame.Angles(0, t * 3, 0))
			show(disc, 0.25 + 0.75 * k ^ 1.2, centre)
			stamp(st, "finisherDisc", discR * (1 - k))
			return true
		end)
	end
	local fired = false
	addLayer(st, groundRing(st, centre, 2, ringR + 2, landT, landT + 0.4, VIOLET, 0.8))
	st.arcFrom = function()
		return centre + UP * spineH
	end
	addLayer(st, function(t)
		local from = launchPoint(st, if beat == 2 then "L" elseif beat == 1 then "R" else nil)
		if t < st.releaseAt then
			-- Anticipation: the five quills bristle up out of the arched back (or the hand) and crackle.
			local k = easeOut(window(t, st.windupAt, st.releaseAt), 2)
			local back = -unitFlat(st.direction)
			for i, item in quills do
				local a = (i - 3) * 0.45
				local axis = (UP * 1.4 + back * 0.5 + rightOf(st.direction) * math.sin(a)).Unit
				local q = item.q
				local full = q.height
				q.height = 3.2
				poseQuill(q, from + axis * 0.4, axis, k, 0)
				q.height = full
			end
			stamp(st, "bristle", k)
		else
			for _, item in quills do
				local rod = nil
				for _, r in st.rodsPlanted do
					if flat(r.position - item.to).Magnitude < 1.5 then
						rod = r
						break
					end
				end
				if rod then
					hideQuill(item.q)
				else
					item.from = item.from or from
					flyQuill(item.q, item.from, item.to, t, st.releaseAt + item.delay, landT + item.delay, if st.finisher then 7 else 4)
				end
				stamp(st, "quills", 1)
			end
		end
		-- The star: arcs tip to tip (pentagram, i -> i + 2) and a bolt down the middle, from contact.
		local k = window(t, landT, landT + (if st.finisher then 0.45 else 0.32))
		local on = t >= landT and k < 1
		if on and not fired then
			fired = true
			local pts = {}
			for i, item in quills do
				pts[i] = item.to
			end
			provisionalRods(st, pts)
			cue("Star", st, centre)
			speciesBurst(st, "RodStrike", { at = cameraFacing(centre), size = if st.finisher then 30 else 22, lifetime = 0.45, color = VOLTTINT })
			burst(st, "Impact", "ImpactFlash", { at = CFrame.new(centre + UP * spineH * 0.6), size = if st.finisher then 12 else 8, lifetime = 0.3, color = VOLTTINT })
			if full then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * 1), size = 12, lifetime = 0.5, color = VOLTTINT })
			end
		end
		local slot = math.floor(t * 30)
		for i = 1, 5 do
			local a = quills[i].to + UP * height * 0.92
			local b = quills[(i + 1) % 5 + 1].to + UP * height * 0.92
			if on then
				placeBolt(arcs[i], a, b, 2.2, k ^ 1.4, slot + i)
				placeBolt(cores[i], a, b, 1.5, clamp01(k * 1.3), slot + i + 11)
			else
				hide(arcs[i])
				hide(cores[i])
			end
		end
		if on then
			local top = centre + UP * spineH
			placeBolt(spineGlow, top, centre, 4.5, k ^ 1.3, slot + 3)
			placeBolt(spine, top, centre, 3.0, clamp01(k * 1.2), slot + 5)
			stamp(st, "star", spineH * (1 - k))
			if dome then
				dome:SetSize(Vector3.new(2 * domeR, height * (if st.finisher then 1.3 else 1.15) * easeOut(window(t, landT, landT + 0.06), 2), 2 * domeR))
				dome:PivotTo(CFrame.new(centre))
				show(dome, (if st.finisher then 0.45 else 0.5) + 0.5 * k, centre)
			end
			if haze then
				haze:PivotTo(CFrame.new(centre + UP * 0.12))
				show(haze, 0.45 + 0.55 * k, centre)
			end
			if beat == 2 and fp.kind == "fan" then
				local dir = unitFlat(fp.direction or st.direction)
				for i, h in fanArcs do
					local a = math.rad(-48 + (i - 1) * (96 / math.max(1, #fanArcs - 1)))
					local rim = fp.origin + (dir * math.cos(a) + rightOf(dir) * math.sin(a)) * (fp.radius or 24) * 0.92
					placeBolt(h, centre + UP * 0.6, rim + UP * 0.6, 1.6, k ^ 1.2, slot + i * 3)
				end
			end
		else
			hide(spine)
			hide(spineGlow)
			hide(dome)
			hide(haze)
			for _, h in fanArcs do
				hide(h)
			end
		end
		return t < st.tailUntil
	end)
	-- Pet: a back-arch (spine humps, head tucks, the quill banks flare up), then the banks whip forward as they fire.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.22)
		local big = if st.finisher then 1.4 else 1
		local side = if beat == 2 then -1 elseif beat == 1 then 1 else 0
		poseAdd(motion, "Body", CFrame.new(0, 0.35 * big * load, 0) * rot(-8 * big, side * 6, 0), load)
		poseAdd(motion, "Body", rot(5 * big, -side * 8, 0), strike)
		poseAdd(motion, "Head", rot(-22 * big, side * 10, 0), load)
		poseAdd(motion, "Head", rot(12, -side * 6, 0), strike)
		poseAdd(motion, "QuillBankCore", rot(32 * big, 0, 0), load)
		poseAdd(motion, "QuillBankCore", rot(-26 * big, 0, 0), strike)
		poseAdd(motion, "QuillBankL", rot(26 * big, 0, 18 * big), load)
		poseAdd(motion, "QuillBankL", rot(-20 * big, 0, -10), strike)
		poseAdd(motion, "QuillBankR", rot(26 * big, 0, -18 * big), load)
		poseAdd(motion, "QuillBankR", rot(-20 * big, 0, 10), strike)
		poseAdd(motion, "HindL", rot(-14, 0, 0), load)
		poseAdd(motion, "HindR", rot(-14, 0, 0), load)
		poseAdd(motion, "ForeL", rot(10 * big, 0, 0), strike)
		poseAdd(motion, "ForeR", rot(10 * big, 0, 0), strike)
	end
end

-- E · Arc volley (lead review 1). The quills are the hero: three staggered fans of seven big quills (volt shafts with
-- a deep violet outline, white-hot tips) fly the lane point first, each fan a shallow crown (the centre quill higher and
-- leading) at its own height. Between neighbouring quills hang translucent sheets of current 20 tall (volt yellow,
-- light magnet violet, volt yellow) edged by white arcs along the quill line and the sheet top, over a faint deep-violet
-- haze per sheet. The third fan drops six quills along the spine as it passes; when it lands a bolt 28 tall drops onto
-- every rod.
function Moves.E(st)
	local full = st.quality == "Full"
	local fans = {}
	local laneFp = partFootprint(st, 1) or st.footprint or {}
	local origin = typeof(laneFp.origin) == "Vector3" and laneFp.origin or (st.origin or Vector3.zero)
	local dir = unitFlat(laneFp.direction or st.direction)
	local right = rightOf(dir)
	local length = laneFp.length or 95
	local width = laneFp.width or 26
	local count = if full then 6 else 5
	local sheetH = 20
	for k = 1, 3 do
		local part = st.parts[k]
		local fan = { t0 = partAt(st, k), duration = (part and part.sweep and part.sweep.duration) or 0.6, quills = {}, sheets = {}, cores = {},
			color = if k == 2 then VIOLET_LIGHT else VOLT, tops = {}, mids = {}, lift = ({ 0, 7, 3.5 })[k] }
		for i = 1, count do
			fan.quills[i] = quillPair(st, if full then 19 else 18, nil, if full then nil else true)
			if not full then
			fan.quills[i].fat = 1.6
			end
		end
		fan.hazes = {}
		for i = 1, count - 1 do
			do -- every sheet at both qualities (lead review 3); Reduced saves parts on quills instead
			fan.sheets[i] = sheet(st, fan.color, NEON, 0.6, Vector3.new(3, sheetH, 0.2))
				fan.cores[i] = bolt(st, CORE)
				fan.tops[i] = bolt(st, CORE)
				fan.mids[i] = if full then bolt(st, VOLT_HOT) else nil
				fan.hazes[i] = hazeSheet(st, k, Vector3.new(3, sheetH, 0.2), dir)
			end
		end
		fans[k] = fan
	end
	-- The six spine drops of the third fan (the kit's plant at="lane" count=6 points).
	local drops = {}
	for i = 1, 6 do
		local at = floorBelow(origin + dir * (length * i / 7))
		drops[i] = { at = at, q = if full then quillPair(st, 9, nil, true) else nil, along = length * i / 7, sky = bolt(st, VOLT_HOT), skyCore = if full then bolt(st, CORE) else nil }
	end
	local charge = nil
	-- The current carpet: the lane floor lights behind the first fan and fades after the third (inside the lane).
	-- magnet violet edges with a white-hot spine: yellow on a lime floor barely separates, violet and white do
	local carpet = sheet(st, VIOLET_LIGHT, NEON, 0.45, Vector3.new(width * 0.94, 0.2, 1))
	addLayer(st, function(t)
		local f1 = fans[1]
		local f3 = fans[3]
		local front = length * window(t, f1.t0, f1.t0 + f1.duration)
		local out = window(t, f3.t0 + f3.duration, f3.t0 + f3.duration + 0.6)
		if t < f1.t0 or out >= 1 or front < 0.5 then
			hide(carpet)
			return t < f3.t0 + f3.duration + 0.6
		end
		local mid = origin + dir * (front * 0.5) + UP * 0.06
		local cf = CFrame.lookAt(mid, mid + dir)
		carpet:SetSize(Vector3.new(width * 0.94, 0.2, front))
		carpet:PivotTo(cf)
		local flick = 0.3 + 0.1 * hash(math.floor(t * 20))
		show(carpet, math.max(flick, 0.3 + 0.7 * out), mid)
		stamp(st, "carpet", front * (1 - out))
		return true
	end)
	addLayer(st, function(t)
		-- Wind-up: the three fans form in a hovering V over the caster and crackle (ArcCrawl on the quill bank).
		if not charge and t >= st.windupAt then
			charge = burst(st, "Energy", "ArcCrawl", { at = function()
				return CFrame.new(launchPoint(st))
			end, size = 10, loopFor = math.max(0.2, st.releaseAt - st.windupAt), color = VOLTTINT })
		end
		local home = launchPoint(st)
		local alive = false
		for k, fan in fans do
			local launch = fan.t0
			local front = length * window(t, launch, launch + fan.duration)
			local formed = easeOut(window(t, st.windupAt + 0.08 * k, st.releaseAt - 0.05), 2)
			local endK = window(t, launch + fan.duration, launch + fan.duration + 0.25)
			local transparency = endK
			if t < launch then
				-- Hover formation behind and above the caster, quills pointing down the lane.
				local hover = {}
				for i, q in fan.quills do
					local lat = (i - (count + 1) / 2) * 1.6 * formed
					local p = home + UP * (2 + k * 1.4) - dir * (1.5 * k) + right * lat
					hover[i] = p
					poseQuill(q, p, dir, 0.6 * formed, 1 - formed)
				end
				-- From release the waiting fans already carry their current: small sheets between the hovering quills.
				for i, h in fan.sheets do
					if t >= st.releaseAt and hover[i + 1] then
						local a, b = hover[i], hover[i + 1]
						local mid = (a + b) * 0.5
						h:SetSize(Vector3.new(math.max(0.3, (b - a).Magnitude), 3, 0.2))
						h:PivotTo(CFrame.lookAt(mid - UP * 1.5, mid - UP * 1.5 + dir))
						show(h, 0.2, mid)
						placeBolt(fan.cores[i], a, b, 0.8, 0, math.floor(t * 30) + i)
					else
						hide(h)
						hide(fan.cores[i])
					end
					hide(fan.tops[i])
					hide(fan.mids[i])
					hide(fan.hazes[i])
				end
				alive = true
				stamp(st, "fanForm", formed)
			elseif endK < 1 then
				alive = true
				local pts = {}
				for i, q in fan.quills do
					local u = (i - 1) / (count - 1) - 0.5
					local lat = u * (width - 1) -- the fan spans the whole lane
					local lead = 5 * (1 - math.abs(u) * 2) -- the centre leads (V)
					local crown = 3 * (1 - (2 * u) ^ 2) -- and flies higher (a fan, not a row)
					local launchK = smooth(window(t, launch, launch + 0.12))
					local h = 7 + fan.lift + crown
					local base = (home:Lerp(origin + right * lat + UP * h, launchK))
					local p = base + dir * (front + lead)
					pts[i] = Vector3.new(p.X, origin.Y + h, p.Z)
					-- point first, fanned: each quill turns out by its place in the fan and pitches up, so its length (not its
					-- butt) faces the follow camera; the white tip leads
					local axis = (dir * math.cos(u * 1.3) + right * math.sin(u * 1.3) + UP * 0.28).Unit
					poseQuill(q, pts[i] - axis * q.height * 0.55, axis, 1, transparency)
				end
				for i, h in fan.sheets do
					-- a translucent sheet of current hangs between two neighbouring quills (behind their tips), edged
					-- by a white arc along the quill line and another along its top, over a faint violet haze
					local a, b = pts[i] - dir * 3, pts[i + 1] - dir * 3
					local mid = (a + b) * 0.5
					local gap = (b - a).Magnitude
					local foot = Vector3.new(mid.X, math.max(origin.Y + 0.4, mid.Y - sheetH * 0.5), mid.Z)
					local look = CFrame.lookAt(foot, foot + dir)
					h:SetSize(Vector3.new(math.max(0.5, gap), sheetH, 0.2))
					h:PivotTo(look)
					local flick = 0.66 + 0.12 * hash(math.floor(t * 24) + i * 7 + k)
					show(h, math.max(flick, transparency), foot, mid + UP * 8)
					local hz = fan.hazes[i]
					if hz then
						hz:SetSize(Vector3.new(math.max(0.5, gap * 1.18), sheetH * 1.05, 0.2))
						hz:PivotTo(look * CFrame.new(0, 0, 1.2))
						show(hz, math.max(0.5, transparency), foot, mid + UP * 8)
					end
					placeBolt(fan.cores[i], a, b, 1.8, transparency, math.floor(t * 30) + i)
					local topA = Vector3.new(a.X, foot.Y + sheetH, a.Z)
					local topB = Vector3.new(b.X, foot.Y + sheetH, b.Z)
					placeBolt(fan.tops[i], topA, topB, 1.8, transparency, math.floor(t * 30) + i + 9)
					placeBolt(fan.mids[i], (a + topA) * 0.5, (b + topB) * 0.5, 1.6, transparency, math.floor(t * 30) + i + 17)
				end
				if not fan.fired then
					fan.fired = true
					cue("Fan" .. k, st, home)
					burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(home), size = 10, lifetime = 0.35, color = if k == 2 then VIOLETTINT else VOLTTINT })
					-- a small launch flare at the quill bank (no full-screen flash: the quills are the hero)
					burst(st, "Energy", "SparkShower", { at = CFrame.new(home + dir * 3), size = 10, lifetime = 0.35, color = if k == 2 then VIOLETTINT else VOLTTINT })
					if full or k == 1 then
						fan.flip = speciesBurst(st, "CurrentSheet", { at = function()
							local f = length * window(clockOf(st.castId), launch, launch + fan.duration)
							return CFrame.lookAt(origin + dir * f + UP * 10, origin + dir * f + UP * 10 - dir)
						end, size = width, direction = right, loopFor = fan.duration + 0.15, color = if k == 2 then VIOLETTINT else VOLTTINT })
					end
				end
				stamp(st, "sheets" .. k, sheetH * (1 - endK))
			else
				for _, q in fan.quills do
					freeQuill(st, q)
				end
				for i, h in fan.sheets do
					free(st, h)
					free(st, fan.cores[i])
					free(st, fan.tops[i])
					free(st, fan.mids[i])
					free(st, fan.hazes[i])
				end
				if not fan.ended then
					fan.ended = true
					burst(st, "Energy", "SparkShower", { at = CFrame.new(origin + dir * length + UP * 8), size = 14, lifetime = 0.5, color = VOLTTINT })
				end
			end
		end
		-- Fan 3 drops a quill into the spine as its front passes each point (the rods take over at the plant event); when
		-- its sweep ends (the server's plant and strike) a bolt 28 tall drops from the sky onto every one of them.
		local f3 = fans[3]
		local boltT = f3.t0 + f3.duration
		local bk = window(t, boltT, boltT + 0.32)
		if t >= boltT and not st.skyFired then
			st.skyFired = true
			cue("SkyBolts", st, origin + dir * length * 0.5)
			for i, d in drops do
				if i % 2 == 1 or full then
					speciesBurst(st, "RodStrike", { at = cameraFacing(d.at), size = 44, lifetime = 0.5, color = VOLTTINT })
				end
			end
		end
		for i, d in drops do
			if t >= boltT and bk < 1 then
				local drop = easeOut(window(t, boltT, boltT + 0.05), 2)
				local tip = d.at + UP * 8.6
				local top = tip:Lerp(d.at + UP * 28, drop)
				placeBolt(d.sky, top, d.at, 5, bk ^ 1.5, math.floor(t * 30) + i)
				placeBolt(d.skyCore, top, d.at, 2.2, clamp01(bk * 1.4), math.floor(t * 30) + i + 5)
				stamp(st, "skyBolts", 28 * (1 - bk))
				alive = true
			else
				hide(d.sky)
				hide(d.skyCore)
			end
		end
		for _, d in drops do
			local passT = f3.t0 + f3.duration * (d.along / length)
			local rod = nil
			for _, r in st.rodsPlanted do
				if flat(r.position - d.at).Magnitude < 1.5 then
					rod = r
					break
				end
			end
			if rod or t < passT then
				hideQuill(d.q)
			else
				local k = window(t, passT, passT + 0.12)
				poseQuill(d.q, d.at + UP * (10 * (1 - k)), UP, 1, 0)
				alive = true
			end
		end
		return alive or t < st.tailUntil
	end)
	st.arcFrom = function(rod)
		return rod.position + UP * 28
	end
	-- Pet: rears, the quill banks flare high, then three thrusts (one per fan) with the banks snapping forward.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.05))
		local hold = 1 - smooth(window(t, partAt(st, 3) + 0.4, partAt(st, 3) + 0.9))
		local rear = load * hold
		poseAdd(motion, "Body", CFrame.new(0, 0.8 * rear, 0.3 * rear) * rot(16, 0, 0), rear)
		poseAdd(motion, "Head", rot(18, 0, 0), rear)
		poseAdd(motion, "ForeL", rot(34, 0, 0), rear)
		poseAdd(motion, "ForeR", rot(34, 0, 0), rear)
		poseAdd(motion, "HindL", rot(-10, 0, 0), rear)
		poseAdd(motion, "HindR", rot(-10, 0, 0), rear)
		local thrust = 0
		for k = 1, 3 do
			local a = partAt(st, k)
			thrust = math.max(thrust, envelope(t, a - 0.06, a + 0.18, 0.05, 0.13))
		end
		local flare = rear * (1 - 0.7 * thrust)
		poseAdd(motion, "QuillBankCore", rot(40, 0, 0), flare)
		poseAdd(motion, "QuillBankL", rot(30, 0, 22), flare)
		poseAdd(motion, "QuillBankR", rot(30, 0, -22), flare)
		poseAdd(motion, "QuillBankCore", rot(-24, 0, 0), thrust)
		poseAdd(motion, "Body", CFrame.new(0, 0, -0.4) * rot(-6, 0, 0), thrust)
		poseAdd(motion, "Head", rot(-14, 0, 0), thrust)
	end
end

-- F · Induction bed. Field lines of a dipole cross the target disc; iron filings rise off the floor into standing
-- spikes 14 tall along them (magnet violet, white tips), the whole bed sweeps round once, and the second pulse launches
-- every spike upward. Field lines are curved Beams of the shared BoltStrip, a ring wall of current spins at the rim.
function Moves.F(st)
	local full = st.quality == "Full"
	local fp1 = partFootprint(st, 1) or {}
	local centre = floorBelow(typeof(fp1.origin) == "Vector3" and fp1.origin or (st.aim or st.origin or Vector3.zero))
	local radius = fp1.radius or 22
	local dir = unitFlat(fp1.direction or st.direction)
	local right = rightOf(dir)
	local riseT = partAt(st, 1)
	local launchT = partAt(st, 2)
	local lines = if full then 6 else 4
	local perLine = if full then 6 else 4
	local spikes = {}
	for l = 1, lines do
		-- Field line l: an ellipse arc between the poles (+-0.62 R along `right`), bowed by +-b on the `dir` axis.
		local bow = (l - (lines + 1) / 2) / ((lines - 1) / 2) -- -1..1
		for s = 1, perLine do
			local u = (s - 0.5) / perLine -- 0..1 along the line
			local a = math.pi * u
			local x = -math.cos(a) * radius * 0.62
			local y = math.sin(a) * radius * 0.72 * bow
			local local_ = Vector3.new(x, 0, y)
			local h = 14 * (0.62 + 0.38 * math.sin(a)) * (1 - 0.25 * math.abs(bow))
			table.insert(spikes, { offset = local_, h = h, q = quillPair(st, h, nil, if full then "nooutline" else true), delay = 0.012 * (s + l), lead = u })
		end
	end
	local poleA = mesh(st, "SpikeSingle", { material = NEON, color = VOLT, outline = true, outlineColor = DUSK, size = Vector3.new(2.6, 16, 2.6) })
	local poleB = mesh(st, "SpikeSingle", { material = NEON, color = VIOLET, outline = true, outlineColor = DUSK, size = Vector3.new(2.6, 16, 2.6) })
	local rim = mesh(st, "RingWall", { material = NEON, color = VIOLET, outline = false, transparency = 0.55, size = Vector3.new(2 * radius * 0.95, 4, 2 * radius * 0.95) })
	local haze = mesh(st, "ShockDisc", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.5, size = Vector3.new(2 * radius * 0.98, 0.2, 2 * radius * 0.98) })
	local fieldBolts = {}
	for l = 1, (if full then 3 else 2) do
		fieldBolts[l] = bolt(st, CORE)
	end
	local launched = false
	addLayer(st, groundRing(st, centre, radius * 0.3, radius * 0.95, riseT, riseT + 0.5, VOLT, 0.9))
	addLayer(st, function(t)
		local appear = easeOut(window(t, st.windupAt + 0.05, riseT), 2)
		-- the sweep round once: the bed turns 360 degrees between rise and launch
		local spin = 2 * math.pi * smooth(window(t, riseT, launchT))
		local function world(off)
			local c, s = math.cos(spin), math.sin(spin)
			local x = off.X * c - off.Z * s
			local z = off.X * s + off.Z * c
			return centre + right * x + dir * z
		end
		local lift = window(t, launchT, launchT + 0.45)
		local gone = window(t, launchT + 0.3, launchT + 0.6)
		for _, sp in spikes do
			local p = world(sp.offset)
			local rise = easeOut(window(t, riseT + sp.delay, riseT + sp.delay + 0.1), 2)
			if t < riseT then
				-- filings: low dark slivers aligning on the floor during the wind-up
				poseQuill(sp.q, p, UP, 0.08 * appear, 1 - 0.8 * appear)
				if sp.q.body then
					sp.q.body:SetColor(DUSK:Lerp(VIOLET, appear))
				end
			else
				local leading = math.abs(((spin / (2 * math.pi)) % 1) - sp.lead) < 0.12
				poseQuill(sp.q, p + UP * (14 * lift * lift), UP, math.max(0.08, rise), gone)
				if sp.q.body then
					sp.q.body:SetColor(if leading then VOLT_HOT else VIOLET)
				end
			end
		end
		stamp(st, "spikes", 14 * window(t, riseT, riseT + 0.1) * (1 - gone))
		local pa = world(Vector3.new(-radius * 0.62, 0, 0))
		local pb = world(Vector3.new(radius * 0.62, 0, 0))
		if poleA then
			poleA:PivotTo(CFrame.new(pa))
			poleA:SetSize(Vector3.new(2.6, 16 * appear, 2.6))
			show(poleA, gone, pa)
		end
		if poleB then
			poleB:PivotTo(CFrame.new(pb))
			poleB:SetSize(Vector3.new(2.6, 16 * appear, 2.6))
			show(poleB, gone, pb)
		end
		local slot = math.floor(t * 30)
		for l, h in fieldBolts do
			if t >= riseT and gone < 1 then
				local bowP = world(Vector3.new(0, 0, radius * 0.5 * (l - 2)))
				local mid = bowP + UP * (10 + 2 * l)
				placeBolt(h, pa + UP * 15, mid, 2, gone, slot + l)
			else
				hide(h)
			end
		end
		if rim then
			rim:SetSize(Vector3.new(2 * radius * 0.95, 4 + 4 * window(t, riseT, launchT), 2 * radius * 0.95))
			rim:PivotTo(CFrame.new(centre) * CFrame.Angles(0, spin, 0))
			show(rim, if t < riseT then 1 - 0.3 * appear else math.max(0.5, gone), centre)
		end
		if haze then
			haze:PivotTo(CFrame.new(centre + UP * 0.1))
			show(haze, if t < riseT then 1 - 0.5 * appear else math.max(0.5, gone), centre)
		end
		if t >= riseT and not st.risen then
			st.risen = true
			cue("FilingsRise", st, centre)
			speciesBurst(st, "RodStrike", { at = cameraFacing(centre), size = 30, lifetime = 0.45, color = VIOLETTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = radius * 1.6, lifetime = 0.6, color = VIOLETTINT })
		end
		if t >= launchT and not launched then
			launched = true
			cue("Launch", st, centre)
			burst(st, "Energy", "Starburst", { at = CFrame.new(centre + UP * 8), size = 26, lifetime = 0.5, color = VOLTTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = radius * 1.4, lifetime = 0.9, color = VIOLETTINT })
			if full then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * 2), size = 18, lifetime = 0.6, color = VOLTTINT })
			end
		end
		return t < st.tailUntil
	end)
	st.arcFrom = function()
		return centre + UP * 14
	end
	-- Pet: rears and stamps both forefeet (the bed rises), the quill banks bristle and turn with the sweep.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, riseT, 0.1, 0.3)
		local sweep = envelope(t, riseT, launchT + 0.2, 0.05, 0.2)
		local yaw = 20 * math.sin(2 * math.pi * window(t, riseT, launchT))
		poseAdd(motion, "Body", CFrame.new(0, 0.6 * load, 0.2 * load) * rot(14, 0, 0), load)
		poseAdd(motion, "Body", rot(-6, 0, 0), strike)
		poseAdd(motion, "ForeL", rot(48, 0, 0), load)
		poseAdd(motion, "ForeR", rot(48, 0, 0), load)
		poseAdd(motion, "ForeL", rot(-16, 0, 0), strike)
		poseAdd(motion, "ForeR", rot(-16, 0, 0), strike)
		poseAdd(motion, "Head", rot(-16, 0, 0), strike)
		poseAdd(motion, "QuillBankCore", rot(22, yaw, 0), sweep)
		poseAdd(motion, "QuillBankL", rot(18, yaw, 24), sweep)
		poseAdd(motion, "QuillBankR", rot(18, yaw, -24), sweep)
		poseAdd(motion, "Body", rot(0, yaw * 0.4, 0), sweep)
	end
end

-- R · Opposed poles (lead review 1). A volt-yellow pole at the near end and a violet pole at the far end; at release
-- each throws a bank of sparks that rushes at the other: a sheaf of jagged bolts 12-18 tall leaning into the rush in its
-- pole's colour, three white-hot bolts on its leading front, sparks shed off the front and dark violet smoke trailing
-- behind it. Where they meet the poles slam: a white column 20 tall and a white star flash (the brightest point), a ring
-- and the stun burst. Each bank then carries on, thinner, to the far end (the server fronts run the full lane).
function Moves.R(st)
	local full = st.quality == "Full"
	local fpA = partFootprint(st, 1) or {}
	local origin = typeof(fpA.origin) == "Vector3" and fpA.origin or (st.origin or Vector3.zero)
	local dir = unitFlat(fpA.direction or st.direction)
	local right = rightOf(dir)
	local length = fpA.length or 70
	local width = fpA.width or 20
	local t0 = partAt(st, 1)
	local sweepD = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.5
	local meetT = partAt(st, 3)
	local meet = floorBelow(origin + dir * (length * 0.5))
	local banks = {}
	for k = 1, 2 do
		local b = { color = if k == 1 then VOLT else VIOLET_LIGHT, tint = if k == 1 then VOLTTINT else VIOLETTINT, bolts = {}, fronts = {}, smokeAt = {} }
		local perRow = if full then 7 else 4
		for row = 1, 2 do
		for i = 1, perRow do
		local u = (i - 0.5 + (row - 1) * 0.5) / perRow - 0.5
		table.insert(b.bolts, { h = bolt(st, b.color), x = u * width * 0.9, tall = 20 + 4 * hash(i * 3.1 + k + row), lag = (row - 1) * 4.5 + 1 + 3 * hash(i * 7.7 + k + row) })
		end
		end
		for i = 1, (if full then 3 else 2) do
			local u = (i - 0.5) / (if full then 3 else 2) - 0.5
			table.insert(b.fronts, { h = bolt(st, CORE), x = u * width * 0.7 })
		end
		b.haze = hazeSheet(st, k, Vector3.new(width * 0.9, 14, 0.2), if k == 1 then dir else -dir, 1) -- one row: the bank's haze was half clear and must not bury its bolts
		b.smoke = mesh(st, "SphereShell", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.5, size = Vector3.new(18, 10, 14) })
		b.pole = mesh(st, "PillarColumn", { material = NEON, color = b.color, outline = true, outlineColor = DUSK, size = Vector3.new(4, 14, 4) })
		banks[k] = b
	end
	local column = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(6, 20, 6) })
	local columnGlow = mesh(st, "PillarColumn", { material = NEON, color = VOLT_HOT, outline = true, outlineColor = DUSK, size = Vector3.new(10, 18, 10) })
	local slam = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.one * 14 })
	addLayer(st, groundRing(st, meet, 2, width * 0.62, meetT, meetT + 0.45, VOLT, 0.9))
	-- Each bank lights the lane floor behind it in its own colour (inside the lane), fading after the meeting.
	for k = 1, 2 do
		local trail = sheet(st, if k == 1 then VOLT_HOT else VIOLET_LIGHT, NEON, 0.4, Vector3.new(width * 0.94, 0.2, 1))
		addLayer(st, function(t)
			local start = if k == 1 then origin else origin + dir * length
			local d = if k == 1 then dir else -dir
			local front = length * window(t, t0, t0 + sweepD)
			local out = window(t, meetT + 0.1, t0 + sweepD + 0.5)
			if t < t0 or out >= 1 or front < 0.5 then
				hide(trail)
				return t < t0 + sweepD + 0.5
			end
			local shown = math.min(front, length * 0.5 + 2)
			local mid = start + d * (shown * 0.5) + UP * (0.05 + 0.02 * k)
			trail:SetSize(Vector3.new(width * 0.94, 0.2, shown))
			trail:PivotTo(CFrame.lookAt(mid, mid + d))
			show(trail, math.max(0.4, 0.4 + 0.6 * out), mid)
			stamp(st, "trail" .. k, shown * (1 - out))
			return true
		end)
	end
	local slammed = false
	addLayer(st, function(t)
		local poleK = easeOut(window(t, st.windupAt + 0.05, st.releaseAt), 2)
		local slot = math.floor(t * 30)
		for k, b in banks do
			-- k = 1 runs from the near end outward, k = 2 from the far end back toward the caster
			local start = if k == 1 then origin else origin + dir * length
			local d = if k == 1 then dir else -dir
			local poleAt = floorBelow(start + d * 2)
			if b.pole then
				b.pole:SetSize(Vector3.new(4, 14 * poleK, 4))
				b.pole:PivotTo(CFrame.new(poleAt) * CFrame.Angles(0, t * 3, 0))
				show(b.pole, window(t, t0 + 0.2, t0 + 0.5), poleAt)
			end
			local run = window(t, t0, t0 + sweepD)
			local front = length * run
			local past = run > 0.5
			local endK = window(t, t0 + sweepD, t0 + sweepD + 0.2)
			if t < t0 or endK >= 1 then
				hide(b.haze)
				hide(b.smoke)
				for _, e in b.bolts do
					hide(e.h)
				end
				for _, e in b.fronts do
					hide(e.h)
				end
			else
				local p = start + d * front
				local foot = Vector3.new(p.X, origin.Y + 0.3, p.Z)
				-- fade near the caster (camera-to-caster cone stays clear): bank 1 fades in, bank 2 fades out
				local cone = clamp01((8 - flat(p - origin).Magnitude) / 6)
				local grow = easeOut(window(t, t0, t0 + 0.08), 2)
				local tr = math.max(if past then 0.45 else 0, endK, cone)
				-- the sheaf: jagged bolts leaning into the rush (base trailing, top at the front)
				for i, e in b.bolts do
					local jitter = (hash(slot + i * 13 + k) - 0.5) * 1.5
					local base = foot - d * (e.lag + 3) + right * (e.x + jitter)
					local top = foot - d * e.lag * 0.3 + right * (e.x - jitter) + UP * e.tall * grow * (if past then 0.75 else 1)
					placeBolt(e.h, top, base, 4, tr, slot + i * 5 + k)
				end
				-- the leading white front
				for i, e in b.fronts do
					local base = foot + d * 0.5 + right * e.x
					placeBolt(e.h, base + UP * 22 * grow * (if past then 0.7 else 1) + d * 1.5, base, 2.6, math.max(tr, if past then 0.3 else 0), slot + i * 11 + k)
				end
				if b.haze then
					local hp = foot - d * 7
					b.haze:SetSize(Vector3.new(width * 0.9, 14 * grow, 0.2))
					b.haze:PivotTo(CFrame.lookAt(hp, hp + d))
					show(b.haze, math.max(0.5, tr), hp, hp + UP * 6)
					end
					-- the dark smoke volume the bank drags behind it (palette dark, alpha blended): the two trails frame the star
					if b.smoke then
					local sp = foot - d * 12 + UP * 4
					b.smoke:SetSize(Vector3.new(width * 0.9, 10 * grow, 14) * (if past then 0.85 else 1))
					b.smoke:PivotTo(CFrame.lookAt(sp, sp + d))
					show(b.smoke, math.max(0.5, tr), sp, sp - UP * 4)
					end
				stamp(st, "bank" .. k, 18 * grow * (1 - tr))
				if not b.flipped then
					b.flipped = true
					if full or k == 1 then
						speciesBurst(st, "CurrentSheet", { at = function()
							local f = length * window(clockOf(st.castId), t0, t0 + sweepD)
							local q = start + d * f + UP * 9
							return CFrame.lookAt(q, q - d)
						end, size = width, direction = right, loopFor = sweepD, color = b.tint })
					end
				end
				-- sparks shed off the front and dark smoke left behind it, every quarter of the run
				local stepN = math.floor(run * 4)
				if stepN < 4 and not b.smokeAt[stepN] then
					b.smokeAt[stepN] = true
					burst(st, "Energy", "SparkShower", { at = CFrame.new(foot + UP * 6), size = 12, lifetime = 0.4, color = b.tint, passes = { "emissive", "core" } })
					if full then
						burst(st, "Impact", "SmokeLinger", { at = CFrame.new(foot - d * 4 + UP * 2), size = 16, lifetime = 0.9, color = b.tint, passes = { "dark" } })
					end
				end
			end
		end
		-- The meeting: the brightest moment of the move.
		local m = window(t, meetT, meetT + 0.5)
		if t >= meetT and m < 1 then
			if not slammed then
				slammed = true
				cue("PolesMeet", st, meet)
				speciesBurst(st, "RodStrike", { at = cameraFacing(meet), size = 50, lifetime = 0.5, color = VOLTTINT })
				burst(st, "Energy", "Starburst", { at = CFrame.new(meet + UP * 9), size = 30, lifetime = 0.45, color = VOLTTINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(meet), size = 26, lifetime = 0.6, color = VIOLETTINT })
				if full then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(meet), size = 22, lifetime = 0.8, color = VIOLETTINT })
				end
			end
			local grow = easeOut(window(t, meetT, meetT + 0.06), 2)
			if column then
				column:SetSize(Vector3.new(6 * (1 - 0.6 * m), 20 * grow, 6 * (1 - 0.6 * m)))
				column:PivotTo(CFrame.new(meet) * CFrame.Angles(0, t * 5, 0))
				show(column, m ^ 1.4, meet)
			end
			if columnGlow then
				columnGlow:SetSize(Vector3.new(10 * (1 + 0.2 * m), 18 * grow, 10 * (1 + 0.2 * m)))
				columnGlow:PivotTo(CFrame.new(meet) * CFrame.Angles(0, -t * 3, 0))
				show(columnGlow, clamp01(m * 1.2 + 0.1), meet)
			end
			if slam then
				slam:SetSize(Vector3.one * (14 + 12 * m) * grow)
				slam:PivotTo(CFrame.new(meet + UP * 10))
				show(slam, clamp01(m * 1.4), meet)
			end
			stamp(st, "meet", 20 * grow * (1 - m))
		else
			hide(column)
			hide(columnGlow)
			hide(slam)
		end
		return t < st.tailUntil
	end)
	st.arcFrom = function()
		return meet + UP * 14
	end
	-- Pet: braces low, the left and right quill banks splay apart like two poles, then snap together at the meeting.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local snap = envelope(t, meetT - 0.08, meetT + 0.35, 0.06, 0.28)
		local out = 1 - smooth(window(t, meetT + 0.3, st.tailUntil - 0.2))
		local brace = load * out
		poseAdd(motion, "Body", CFrame.new(0, -0.3, 0) * rot(-6, 0, 0), brace)
		poseAdd(motion, "Head", rot(-10, 0, 0), brace)
		poseAdd(motion, "ForeL", rot(-14, 0, 12), brace)
		poseAdd(motion, "ForeR", rot(-14, 0, -12), brace)
		poseAdd(motion, "QuillBankL", rot(10, 0, 36), brace * (1 - snap))
		poseAdd(motion, "QuillBankR", rot(10, 0, -36), brace * (1 - snap))
		poseAdd(motion, "QuillBankCore", rot(28, 0, 0), brace)
		poseAdd(motion, "QuillBankL", rot(-6, 0, -14), snap)
		poseAdd(motion, "QuillBankR", rot(-6, 0, 14), snap)
		poseAdd(motion, "Body", CFrame.new(0, 0.25, 0), snap)
	end
end

-- Q · Faraday fan. It curls and fires every quill straight up; they turn over high above the field and fall as a ring of
-- forty spikes 20 tall at radius 23. One bolt drops onto the first quill and runs the whole ring (arcs light tip to tip),
-- bars of lightning close overhead into a cage 45 tall (with a violet shell and a deep violet haze inside), current
-- washes across the inside twice floor to roof (a rising disc of current, the species CurrentWash bake), and the quills
-- burn out one by one.
function Moves.Q(st)
	local full = st.quality == "Full"
	local fp1 = partFootprint(st, 1) or {}
	local points, centre = ringPoints(fp1, 40, 23)
	if #points == 0 then
		return
	end
	centre = floorBelow(centre)
	local landT = st.contactAt
	local runT = partAt(st, 2)
	local wash1, wash2 = partAt(st, 3), partAt(st, 4)
	local cageT0, cageT1 = runT + 0.55, runT + 0.95
	local apex = centre + UP * 46
	-- the ring run: 10 chords of 4 quills each, lit in order from the first quill
	local chords = {}
	local chordCount = if full then 10 else 5
	local chordStep = 40 // chordCount
	for c = 1, chordCount do
	chords[c] = { glow = bolt(st, VOLT_HOT), core = if full then bolt(st, CORE) else nil, a = (c - 1) * chordStep + 1, b = (c % chordCount) * chordStep + 1 }
	end
	local skyBolt = bolt(st, CORE)
	local skyGlow = bolt(st, VOLT)
	local runHead = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.one * 5 })
	-- cage bars (lead review 1): each climbs a rod, then leans hard inward from the rod tip to a crown ring 30 up (the
	-- closing that reads inside the default frame) and on to the apex 46 up (G17: the top may leave the frame)
	local bars = {}
	local barCount = 10 -- Reduced keeps every bar (lead ruling): it drops chord cores, bar cores and flyers
	for c = 1, barCount do
		bars[c] = { lower = bolt(st, VIOLET_LIGHT), mid = bolt(st, CORE), upper = if full then bolt(st, VIOLET_LIGHT) else nil, -- above the default frame: Full only
			core = if full then bolt(st, CORE) else nil, i = (c - 1) * (40 // barCount) + 1 }
	end
	local crown = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = false, size = Vector3.new(22, 2.4, 22) })
	local washWall = mesh(st, "RingWall", { material = NEON, color = VOLT_HOT, outline = false, transparency = 0.55, size = Vector3.new(45, 4, 45) })
	local shell = mesh(st, "DomeHex", { material = NEON, color = VIOLET, outline = false, transparency = 0.75, size = Vector3.new(50, 26, 50) })
	local inner = mesh(st, "DomeSmooth", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.78, size = Vector3.new(47, 25, 47) })
	local wall = mesh(st, "RingWall", { material = PLASTIC, color = DUSK, outline = false, transparency = 0.8, size = Vector3.new(47, 20, 47) })
	local washDisc = mesh(st, "ShockDisc", { material = NEON, color = VOLT, outline = false, transparency = 0.5, size = Vector3.new(46, 0.6, 46) })
	local washRim = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = false, size = Vector3.new(46, 0.8, 46) })
	-- The volley (acquired last so the cage and ring keep their pool budget): every other quill at Full, every fourth at
	-- Reduced; the rest of the forty rise inside the bake's streaks and land as rods.
	local flyers = {}
	for i, p in points do
		if i % (if full then 2 else 4) == 1 then -- the falling ring carries the Q peak: Reduced keeps every fourth
			table.insert(flyers, { i = i, to = floorBelow(p), q = quillPair(st, 6, nil, true), delay = hash(i * 3.3) * 0.2 })
		end
	end
	local function tipOf(i)
		return points[(i - 1) % 40 + 1] + UP * 19.5
	end
	local function floorOf(i)
		return Vector3.new(points[(i - 1) % 40 + 1].X, centre.Y, points[(i - 1) % 40 + 1].Z)
	end
	-- Cage profile: radius at height y above the floor (straight to 20, then curving in to the apex at 46).
	local function cageRadius(y)
		if y <= 20 then
			return 23
		end
		local u = clamp01((y - 20) / 26)
		return 23 * math.sqrt(math.max(0, 1 - u * u))
	end
	local fired, runFired, cageFired, w1Fired, w2Fired = false, false, false, false, false
	addLayer(st, function(t)
		local home = launchPoint(st)
		-- Wind-up: every quill streams straight up out of the curled pet, turns over above the field and falls.
		for _, f in flyers do
			local up0 = st.windupAt + 0.25 + f.delay
			local fall0 = landT - 0.35 + f.delay * 0.4
			local rod = nil
			if t >= landT then
				for _, r in st.rodsPlanted do
					if flat(r.position - f.to).Magnitude < 1.2 then
						rod = r
						break
					end
				end
			end
			if t < up0 or rod then
				hideQuill(f.q)
			elseif t < fall0 then
				local k = easeOut(window(t, up0, up0 + 0.45), 1.6)
				local spread = flat(f.to - centre).Unit * 3 * k
				poseQuill(f.q, home + spread + UP * (70 * k), UP, 1, 0)
			else
				local k = window(t, fall0, landT)
				local high = f.to + UP * 70
				local p = high:Lerp(f.to, k * k)
				-- the falling quill grows to the full 20-stud spike as it lands
				f.q.height = 6 + 14 * smooth(window(k, 0.5, 1))
				poseQuill(f.q, p, UP, 1, 0)
			end
		end
		stamp(st, "quillVolley", if t > st.windupAt + 0.25 and t < landT then 1 else 0)
		if t >= landT and not fired then
			fired = true
			local pts = {}
			for i, p in points do
				pts[i] = floorBelow(p)
			end
			provisionalRods(st, pts)
			cue("RingLands", st, centre)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = 56, lifetime = 0.7, color = VOLTTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 52, lifetime = 1.0, color = VIOLETTINT })
		end
		-- The ring run: one bolt from the sky onto the first quill, then the arcs run tip to tip round the ring.
		local slot = math.floor(t * 30)
		local runK = window(t, runT, runT + 0.6)
		if t >= runT and not runFired then
			runFired = true
			cue("RingRun", st, tipOf(1))
			speciesBurst(st, "RodStrike", { at = cameraFacing(floorOf(1)), size = 60, lifetime = 0.5, color = VOLTTINT })
			for i, r in st.rodsPlanted do
				r.flashAt = serverNow() + (i - 1) / 40 * 0.6
			end
		end
		local skyK = window(t, runT, runT + 0.3)
		if t >= runT and skyK < 1 then
			local top = floorOf(1) + UP * 70
			placeBolt(skyGlow, top, tipOf(1), 14, skyK ^ 1.3, slot)
			placeBolt(skyBolt, top, tipOf(1), 9, clamp01(skyK * 1.3), slot + 9)
			stamp(st, "skyBolt", 70 * (1 - skyK))
		else
			hide(skyBolt)
			hide(skyGlow)
		end
		local cageOut = window(t, wash2 + 0.55, st.tailUntil - 0.3)
		for c, ch in chords do
			local litAt = runT + (c - 1) / #chords * 0.6
			if t >= litAt and cageOut < 1 then
				local a, b = tipOf(ch.a), tipOf(ch.b)
				local fresh = 1 - window(t, litAt, litAt + 0.25)
				placeBolt(ch.glow, a, b, 2.6, math.max(0.15 * (1 - fresh), cageOut), slot + c)
				placeBolt(ch.core, a, b, 1.1, math.max(0.35 - 0.35 * fresh, cageOut), slot + c + 13)
			else
				hide(ch.glow)
				hide(ch.core)
			end
		end
		if runHead then
			if t >= runT and runK < 1 then
				local f = runK * 40
				local i0 = math.floor(f) + 1
				local p = tipOf(i0):Lerp(tipOf(i0 + 1), f - math.floor(f))
				runHead:PivotTo(CFrame.new(p) * CFrame.Angles(t * 7, t * 5, 0))
				runHead:SetSize(Vector3.one * (5 + 2 * math.sin(t * 40)))
				show(runHead, 0, p)
				stamp(st, "runHead", 1)
			else
				hide(runHead)
			end
		end
		-- The cage: bars rise from every fourth tip, bend at a knee and meet at the apex 46 above the floor.
		local cageK = window(t, cageT0, cageT1)
		if t >= cageT0 and not cageFired then
			cageFired = true
			cue("CageCloses", st, apex)
			burst(st, "Energy", "Starburst", { at = CFrame.new(apex), size = 30, lifetime = 0.5, color = VIOLETTINT })
		end
		local crownC = centre + UP * 23.5
		for c, b in bars do
			if t >= cageT0 and cageOut < 1 then
				local base = tipOf(b.i)
				local outward = flat(base - centre).Unit
				local knee = crownC + outward * 10
				local climbK = clamp01(cageK * 3)
				local leanK = clamp01(cageK * 3 - 1)
				local upK = clamp01(cageK * 3 - 2)
				-- each bar climbs its rod from the floor (so the cage stands on the ring), leans hard in to the crown and
				-- runs on to the apex
				local foot = floorOf(b.i)
				local climbEnd = foot:Lerp(base, climbK)
				placeBolt(b.lower, climbEnd, foot, 4.6, cageOut, slot + c)
				placeBolt(b.core, climbEnd, foot, 1.8, math.max(cageOut, 0.05), slot + c + 7)
				if leanK > 0 then
					placeBolt(b.mid, base:Lerp(knee, leanK), base, 6, cageOut, slot + c + 3)
				else
					hide(b.mid)
				end
				if upK > 0 then
					placeBolt(b.upper, knee:Lerp(apex, upK), knee, 3.6, cageOut, slot + c + 5)
				else
					hide(b.upper)
				end
			else
				hide(b.lower)
				hide(b.mid)
				hide(b.upper)
				hide(b.core)
			end
		end
		if crown then
			local ck = clamp01(cageK * 3 - 1)
			if t >= cageT0 and ck > 0 and cageOut < 1 then
				crown:SetSize(Vector3.new(22, 2.4, 22) * (0.6 + 0.4 * ck))
				crown:PivotTo(CFrame.new(crownC) * CFrame.Angles(0, t * 2, 0))
				show(crown, math.max(0.05, cageOut), crownC)
			else
				hide(crown)
			end
		end
		stamp(st, "cage", 46 * cageK * (1 - cageOut))
		if shell then
			if t >= cageT0 and cageOut < 1 then
				shell:SetSize(Vector3.new(50, 26 * cageK, 50))
				shell:PivotTo(CFrame.new(centre + UP * 20) * CFrame.Angles(0, t * 0.6, 0))
				show(shell, math.max(0.6, cageOut), centre)
			else
				hide(shell)
			end
		end
		if inner and wall then
			if t >= landT and cageOut < 1 then
				local inK = window(t, landT, cageT1)
				inner:SetSize(Vector3.new(47, 25 * cageK, 47))
				inner:PivotTo(CFrame.new(centre + UP * 20))
				show(inner, math.max(1 - 0.24 * inK * cageK, cageOut), centre)
				wall:SetSize(Vector3.new(47, 20, 47))
				wall:PivotTo(CFrame.new(centre))
				show(wall, math.max(1 - 0.35 * inK, cageOut), centre)
			else
				hide(inner)
				hide(wall)
			end
		end
		-- The washes: a disc of current rising floor to roof, twice; the second is brighter and ends the cage.
		local function wash(at0, strong)
			local k = window(t, at0, at0 + 0.6)
			if t < at0 or k >= 1 then
				return false
			end
			local y = 46 * (k ^ 1.25) -- linger low, where the default camera sees the wash
			local r = cageRadius(y) * 0.98
			local p = centre + UP * (0.3 + y)
			if washDisc then
				washDisc:SetSize(Vector3.new(2 * r, 0.6, 2 * r))
				washDisc:PivotTo(CFrame.new(p) * CFrame.Angles(0, t * 2, 0))
				washDisc:SetColor(if strong then CORE else VOLT_HOT)
				show(washDisc, (if strong then 0.12 else 0.25) + 0.5 * k * k, p)
			end
			if washRim then
				washRim:SetSize(Vector3.new(2 * r, 1.8, 2 * r))
				washRim:PivotTo(CFrame.new(p))
				show(washRim, 0.6 * k * k, p)
			end
			-- the wash fills the cage behind its front: a glowing wall of current from the floor up to it
			if washWall then
				local wy = math.min(y, 20)
				washWall:SetSize(Vector3.new(45, math.max(0.5, wy), 45))
				washWall:PivotTo(CFrame.new(centre))
				washWall:SetColor(if strong then VOLT_HOT else VOLT)
				show(washWall, (if strong then 0.45 else 0.55) + 0.45 * k * k, centre)
			end
			stamp(st, if strong then "wash2" else "wash1", y)
			return true
		end
		if t >= wash1 and not w1Fired then
			w1Fired = true
			cue("Wash1", st, centre)
			speciesBurst(st, "CurrentWash", { at = cameraFacing(centre), size = 64, lifetime = 1.0, color = VOLTTINT })
		end
		if t >= wash2 and not w2Fired then
			w2Fired = true
			cue("Wash2", st, centre)
			speciesBurst(st, "CurrentWash", { at = cameraFacing(centre), size = 70, lifetime = 1.0, color = VIOLETTINT })
			burst(st, "Energy", "Starburst", { at = CFrame.new(centre + UP * 14), size = 34, lifetime = 0.5, color = VOLTTINT })
			-- the quills burn out one by one, round the ring from the first
			for i, r in st.rodsPlanted do
				if r.slot == "Q" then
					r.burnAt = serverNow() + 0.6 + (i - 1) / 40 * 0.9
				end
			end
		end
		if not wash(wash2, true) and not wash(wash1, false) then
			hide(washDisc)
			hide(washRim)
			hide(washWall)
		end
		return t < st.tailUntil
	end)
	st.arcFrom = function()
		return tipOf(1)
	end
	-- Pet: it curls into a ball (head under, legs tucked, every bank flared round it), fires the quills up as it snaps
	-- the banks skyward, holds the curl through the cage, and uncurls in the tail.
	st.perform = function(t, motion)
		local curl = smooth(window(t, st.windupAt, st.windupAt + 0.35)) * (1 - smooth(window(t, wash2 + 0.4, st.tailUntil - 0.2)))
		local fire = envelope(t, st.windupAt + 0.25, landT, 0.08, 0.4)
		poseAdd(motion, "Body", CFrame.new(0, 0.9, 0) * rot(-24, 0, 0), curl)
		poseAdd(motion, "Head", rot(-55, 0, 0), curl)
		poseAdd(motion, "ForeL", rot(-50, 0, 10), curl)
		poseAdd(motion, "ForeR", rot(-50, 0, -10), curl)
		poseAdd(motion, "HindL", rot(55, 0, 8), curl)
		poseAdd(motion, "HindR", rot(55, 0, -8), curl)
		poseAdd(motion, "QuillBankCore", rot(36, 0, 0), curl)
		poseAdd(motion, "QuillBankL", rot(20, 0, 40), curl)
		poseAdd(motion, "QuillBankR", rot(20, 0, -40), curl)
		poseAdd(motion, "QuillBankCore", rot(-20, 0, 0), fire * math.abs(math.sin(t * 22)))
		poseAdd(motion, "Body", CFrame.new(0, 0.3 * fire, 0), fire)
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S10.Recent = recent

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
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S10] " .. tostring(err))
		end
	end
end

-- Ground Mark plant = a lightning rod; strike target = an arc to that rod (it stays standing); ground detonate drops it.
local function onMark(payload)
	local st = casts[payload.castId] or recent[payload.castId]
	if not st then
		return
	end
	local at = payload.at or serverNow()
	for _, target in payload.targets or {} do
		if target.enemyId ~= nil then
			continue
		end
		local pos = target.from or target.to
		if target.phase == "strike" and target.rod ~= nil then
			local rod = rods[target.rod]
			if rod and not st.done then
				strikeRod(st, rod)
			elseif rod then
				rod.flashAt = serverNow()
			end
		elseif target.ground and typeof(pos) == "Vector3" then
			if target.phase == "detonate" then
				local rod = target.echo and rods[target.echo]
				if rod then
					dropRod(rod)
				end
			elseif target.echo ~= nil then
				if not adoptRod(st, target.echo, pos, at, target.duration) then
					placeRod(st, target.echo, pos, at, target.duration)
				end
			end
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
	if kind == "CastVerb" then
		if payload.verb == "Mark" then
			local ok, err = pcall(onMark, payload)
			if not ok then
				noteError(err)
			end
		end
		return
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	if kind == "CastPulse" then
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
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S10.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for _, rod in rods do
			dropRod(rod)
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	local camera = Workspace.CurrentCamera
	if camera then
		coneA, coneB = camera.CFrame.Position, camera.Focus.Position
	end
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		st.t = clockOf(st.castId)
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, st.t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	-- A body posed last frame and not this frame gets one empty re-pose, which resets bones the casts wrote absolutely.
	for model in S10.posed or {} do
		if not petMotions[model] and model.Parent then
			pcall(repose, model, {})
		end
	end
	S10.posed = petMotions
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(repose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S10.Stats.poseMicros += us
		S10.Stats.poseFrames += 1
		S10.Stats.poseMaxMicros = math.max(S10.Stats.poseMaxMicros, us)
		if not ok then
			noteError(err)
		end
	end
	-- Casts end on the cast clock: a Director.Freeze hold (gate tool) keeps them alive.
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
		for h in st.meshes do
			law11Handle(h, st.floorY)
		end
		for _, part in st.own or {} do
			law11Part(part, st.floorY)
		end
		if st.soft then
			local ok, err = pcall(Soft.Flush, st.soft, st.t)
			if not ok then
				noteError(err)
			end
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	if not S10.frozen then
		local ok, err = pcall(function()
			stepRods(now)
			for _, rod in rods do
				local q = rod.quill
				law11Handle(q and q.body, rod.position.Y)
				law11Handle(q and q.tip, rod.position.Y)
				law11Handle(rod.halo, rod.position.Y)
			end
		end)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S10.Start()
	if started then
		return
	end
	started = true
	S10.connections = {}
	RunService:BindToRenderStep("S10SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			noteError(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S10.stopped then
			return
		end
		S10.connections[#S10.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Energy", "MuzzleFlare" },
			{ "Energy", "ArcCrawl" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "SmokeLinger" },
			{ "Impact", "ImpactFlash" } }
		if Species then
			for _, effect in { "RodStrike", "CurrentSheet", "CurrentWash" } do
				if Species[effect] then
					table.insert(list, { LIB, effect })
				end
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S10.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			flipBudget = budget, flips = #st.flips, meshes = meshN, rodsPlanted = #st.rodsPlanted, strikeBursts = st.strikeBursts })
	end
	local rodN = 0
	for _ in rods do
		rodN += 1
	end
	return { stats = stats, live = live, rods = rodN, species = Species ~= nil, pose = S10.Stats }
end

function S10.Rods()
	local out = {}
	for id, rod in rods do
		table.insert(out, { id = id, position = rod.position, height = rod.height, slot = rod.slot, left = rod.expires - serverNow() })
	end
	return out
end

-- Studio capture helper: wait for the next S10 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- (which also holds these layers) at st[field] + offset.
function S10.WaitFreeze(slot, field, offset, kind, timeout)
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
		S10.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S10.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S10.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S10.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S10.Thaw()
	S10.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy and require a fresh clone whose Source the command bar has set.
function S10.Stop()
	S10.stopped = true
	RunService:UnbindFromRenderStep("S10SpeciesLayers")
	for _, c in S10.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for _, rod in rods do
		dropRod(rod)
	end
end

function S10.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S10.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S10StudioBridge")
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

function S10.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe: play one species bake at a point (game VM).
function S10.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "RodStrike", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s10probe", quality = "Full", speciesId = KIT_ID, color = VOLTTINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s10probe") }
end

-- Studio bench: re-pose cost of n S10 native bodies with a full cast pose (the re-pose is per S10 body only).
function S10.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local natives = ReplicatedStorage:FindFirstChild("NextTenPets")
	local template = ReplicatedStorage:FindFirstChild("VoltquillRig") or (natives and natives:FindFirstChild("S10 Voltquill Porcupine"))
	if not template then
		return { error = "no native template" }
	end
	local models = {}
	for i = 1, n or 5 do
		local m = template:Clone()
		m:SetAttribute("SpeciesId", KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 4, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			poseAdd(motion, "Body", CFrame.new(0, 0.5, 0) * rot(-10, 5, 0), 1)
			poseAdd(motion, "Head", rot(-20, 10, 0), 1)
			poseAdd(motion, "QuillBankCore", rot(30, 0, 0), 1)
			poseAdd(motion, "QuillBankL", rot(20, 0, 20), 1)
			poseAdd(motion, "QuillBankR", rot(20, 0, -20), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "Fore" .. sd, rot(30, 0, 0), 1)
				poseAdd(motion, "Hind" .. sd, rot(-15, 0, 0), 1)
			end
			repose(m, motion)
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

S10.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S10StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S10StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S10[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S10.Start()

return S10
