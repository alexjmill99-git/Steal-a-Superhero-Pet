--!nonstrict
-- S08 Rivetclaw species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s08-1130).
--
-- Kit: Shared.Pets.AbilityKits.S08 (roster-3 "S08 Rivetclaw": energy absorption and release, Tier 1, Heavy).
-- Templates: S35/S50 plumbing (gating, clocks, pools, constructs, stage log, Studio entry points), S13's skinned
-- body-plan seam for the body, S02's CHARGE tiers over a fixed hold for F. This module draws what is specific to the
-- species on top of the Cast Director's shared spectacle stack: the cast constructs (steel pistons and fist-pistons,
-- force-piston faces, clapping armour plates, peeled floor plates, the boiler shell, rivets: studded steel and lit
-- energy built here per cast), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S08RivetclawNiagara, library "Rivetclaw"), the plate heat
-- glow (the Absorb hook) and the cast performance of the RivetclawRig badger. The avatar's body belongs to the
-- universal cast clip (AvatarCastAnimator); S08 writes no avatar joints and draws hand-side layers at the casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S08". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and a Director freeze pause these layers with the rest of the cast. Casts end
-- on the cast clock (G19). The Absorb hook arrives as abilityKit.hook.absorb ({ heat, hot, part, at, share,
-- footprint }, server op "absorb"); the plates' resting heat is read from the owner's AbilityHook<caster> attribute.
-- Ownership in motion: hand-side layers follow the caster socket every frame (the badger's FrontPawR CastOrigin and its
-- Recoil plate bones for the pet, the right hand for the avatar); pistons, plates and rivets leave it at release and
-- land at their server positions.
-- Law 11: after the layers pose a cast, every construct part and pooled mesh whose column (clamped to the floor) lies
-- inside a live enemy warning keeps at most GroundReaction's warning opacity (lead 00:45, S13 law11Pass pattern).
--
-- Body: performance channels (anatomy) -> RivetclawRig bones with weights (CHANNELS below). Bones BodyPlanPose drives
-- take the delta multiplied on (PetController setBone basis); the others are written absolutely and reset when no
-- cast poses them. A retarget is an edit of CHANNELS only.
--
-- Studio test entry: S08.Debug(), S08.LayerLog(), S08.WaitFreeze(), S08.Bench(), S08.Stats through S08StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local S08 = {}

local KIT_ID = "S08"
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
local Orb = optional(controllers, "AbilitySoftOrb")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S08RivetclawNiagara), registered as AbilityLibrary.Rivetclaw
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S08RivetclawNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Rivetclaw = lib.Rivetclaw or entries
			Species = entries
		end
	end
end
local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(240, 248, 255) -- kit core: white-hot seams and rivet cores
local BLUE = Color3.fromRGB(64, 140, 230) -- kit saturated: steel blue
local PALE = Color3.fromRGB(160, 205, 255) -- hot blue, between the two
local NAVY = Color3.fromRGB(22, 34, 56) -- kit dark: deep steel navy (alpha-blended haze, outlines); not near-black
local GOLD = Color3.fromRGB(236, 178, 60) -- kit complement: rivet gold
local GOLD_LIGHT = Color3.fromRGB(255, 226, 150)
local STEEL = Color3.fromRGB(118, 160, 214) -- steel body of the brick constructs (palette blue, lightened for the yard light)
local STEEL_DARK = Color3.fromRGB(62, 92, 140)
local STEAM = Color3.fromRGB(214, 226, 240) -- the Q steam (pale, alpha blended)
local TINT = { emissive = BLUE, core = CORE, dark = NAVY }
local GOLDTINT = { emissive = GOLD, core = CORE, dark = NAVY }
local STEAMTINT = { emissive = BLUE, core = CORE, dark = STEAM }

local casts = {} -- castId -> state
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

-- ── Audio envelope hooks (no sounds yet; S08/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S08.SetAudioHook(fn)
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
	opts.lifetime = opts.lifetime or 12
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
		beamHolder.Name = "S08BeamAnchors"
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



local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S08Props"
		propFolder.Parent = Workspace
	end
	return propFolder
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

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S08BeamAnchors" } do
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


-- ── Cast performance: the RivetclawRig badger (skinned body-plan rig, cloud v250) ─────────────────────────────────
-- Performance channels are anatomical; each maps to rig bones with weights. A retarget (for example back to the NextTen
-- native groups: Body, Head, Tail, ShoulderShellL/R, ForeplateL/R, HindlegL/R) is an edit of this table only.
-- Deltas are in model space about each bone's pivot: -Z forward, +X right (the creature's right), +Y up. Positive pitch
-- raises the front of a bone (nose up, a hanging foreleg swings forward); positive roll lifts the -X side; positive
-- yaw turns left. Body may also translate (studs at scale 1).
local CHANNELS = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 1 } }, -- upper foreleg and its shoulder plate
	ForeLowerL = { { "FrontLowerL", 1 } },
	PawL = { { "FrontPawL", 1 } },
	ForeR = { { "FrontR", 1 } },
	ForeLowerR = { { "FrontLowerR", 1 } },
	PawR = { { "FrontPawR", 1 } },
	HindL = { { "HindL", 1 } },
	HindLowerL = { { "HindLowerL", 1 } },
	HindR = { { "HindR", 1 } },
	HindLowerR = { { "HindLowerR", 1 } },
	Tail = { { "TailBase", 1 } },
	PlateL = { { "RecoilL", 1 } }, -- the riveted shoulder plates (Recoil bones under the forelegs)
	PlateR = { { "RecoilR", 1 } },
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
	local profile = BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(KIT_ID) and BodyPlanPose.Get(KIT_ID) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local scale = 1
	local okScale, body = pcall(function()
		return require(SharedFolder.Pets.StarterBodyProfile)
	end)
	if okScale and type(body) == "table" and type(body[KIT_ID]) == "table" and type(body[KIT_ID].Scale) == "number" then
		scale = body[KIT_ID].Scale
	end
	local rig = { model = model, map = {}, bones = bones, scale = scale, touched = {} }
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

-- motion = { [channel] = CFrame delta }. Runs at Character + 2, after PetController's setBone (Character + 1).
local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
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

local function resetPose(model)
	local rig = rigs[model]
	if rig then
		for bone in rig.touched do
			bone.Transform = CFrame.identity
		end
		table.clear(rig.touched)
	end
end

-- Pose accumulator: add(channel, cframe, weight) composes weighted deltas per channel.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

local function boneWorld(model, name)
	local rig = model and rigOf(model)
	local bone = rig and rig.bones[name]
	return bone and bone.TransformedWorldCFrame
end

-- ── The Absorb hook: plate heat (blue to white) on every S08 badger ───────────────────────────────────────────────
-- Heat 0..100 lives in the owner's AbilityHook<caster> attribute (Hooks.Snapshot counters.Heat): "avatar" for the
-- avatar carrying the kit, "S08" for the badger. The plates show the hotter of the two. A cast's own heat
-- (abilityKit.hook.absorb.heat) overrides while it runs, so a Studio HeatFixture shows on the plates.
local glows = {} -- model -> glow
local castHeat = {} -- userId -> { heat, untilAt }

local function heatOf(owner)
	local best = 0
	for _, key in { "avatar", KIT_ID } do
		local raw = owner:GetAttribute("AbilityHook" .. key)
		if type(raw) == "string" and raw ~= "" then
			local ok, snap = pcall(HttpService.JSONDecode, HttpService, raw)
			local value = ok and type(snap) == "table" and type(snap.counters) == "table" and snap.counters.Heat
			if type(value) == "number" then
				best = math.max(best, value)
			end
		end
	end
	local override = castHeat[owner.UserId]
	if override and Workspace:GetServerTimeNow() < override.untilAt then
		best = math.max(best, override.heat)
	end
	return math.clamp(best, 0, 100)
end

local function plateParent()
	-- Hook state on the body, not cast art: kept out of the S08-prefixed cast folders.
	local folder = Workspace:FindFirstChild("RivetclawPlateHeat")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "RivetclawPlateHeat"
		folder.Parent = Workspace
	end
	return folder
end

local function newGlowPart(name, size, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.Transparency = 1
	p.Parent = plateParent()
	return p
end

local function glowFor(model)
	local g = glows[model]
	if g then
		return g
	end
	local hl = Instance.new("Highlight")
	hl.Name = "S08PlateHeat"
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillTransparency = 1
	hl.OutlineTransparency = 1
	hl.Adornee = model
	hl.Parent = plateParent()
	g = { model = model, highlight = hl, parts = {}, shown = -1 }
	-- Shoulder plates (on the Recoil bones) and a spine plate (above Body): thin neon shells that light with the heat.
	-- Glowing shells over the riveted shoulder pauldrons (ellipsoids on the Recoil plate bones).
	g.parts.L = newGlowPart("PlateGlowL", Vector3.new(1.05, 1.35, 1.6), BLUE)
	g.parts.R = newGlowPart("PlateGlowR", Vector3.new(1.05, 1.35, 1.6), BLUE)
	g.parts.L.Shape = Enum.PartType.Ball
	g.parts.R.Shape = Enum.PartType.Ball
	glows[model] = g
	return g
end

local function dropGlow(model)
	local g = glows[model]
	if g then
		g.highlight:Destroy()
		for _, p in g.parts do
			p:Destroy()
		end
		glows[model] = nil
	end
end

local function stepGlows(now)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	local live = {}
	for _, model in folder and folder:GetChildren() or {} do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
			local heat = if owner then heatOf(owner) else 0
			local k = heat / 100
			live[model] = true
			if k > 0.02 or glows[model] then
				local g = glowFor(model)
				local color = BLUE:Lerp(CORE, smooth(k))
				local flicker = 0.92 + 0.08 * math.sin(now * 23 + model:GetAttribute("OwnerUserId") % 7)
				local law = 1
				local root = model.PrimaryPart
				local floorY = if root then root.Position.Y - 3 else 0
				if root and Ground and Ground.WarningFactor then
					for _, y in { root.Position.Y, floorY + 1 } do
						local ok, f = pcall(Ground.WarningFactor, Vector3.new(root.Position.X, y, root.Position.Z), true)
						if ok and type(f) == "number" then
							law = math.min(law, f)
						end
					end
				end
				g.highlight.FillColor = color
				g.highlight.OutlineColor = GOLD:Lerp(CORE, k)
				g.highlight.FillTransparency = 1 - 0.28 * k * flicker * law
				g.highlight.OutlineTransparency = 1 - 0.75 * k * law
				local rig = rigOf(model)
				for side, part in g.parts do
					local frame
					local rotation = model:GetPivot().Rotation
					if rig and side == "L" and rig.bones.RecoilL then
						frame = CFrame.new(rig.bones.RecoilL.TransformedWorldCFrame.Position) * rotation * CFrame.new(0.35 * rig.scale, 0, 0)
					elseif rig and side == "R" and rig.bones.RecoilR then
						frame = CFrame.new(rig.bones.RecoilR.TransformedWorldCFrame.Position) * rotation * CFrame.new(-0.35 * rig.scale, 0, 0)
					end
					if frame then
						part.CFrame = frame
						part.Color = color
						part.Transparency = 1 - (0.5 * smooth(math.min(1, k * 1.3)) * flicker) * law
					else
						part.Transparency = 1
					end
				end
				if k <= 0.02 then
					dropGlow(model)
				end
			end
		end
	end
	for model in glows do
		if not live[model] or not model.Parent then
			dropGlow(model)
		end
	end
end

-- ── Cast performance: the avatar ───────────────────────────────────────────────────────────────
-- The universal avatar cast clip (AvatarCastAnimator, via CastDirector -> Pets.Pose) owns the player's body
-- (coordinator decision 29 Nov): S08 writes no avatar joints. Hand-side layers follow the avatar's casting hand while
-- the clip plays; S08 keeps its full pet-body performance.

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
		absorb = kit.hook and kit.hook.absorb, -- server op "absorb": { heat, hot, part, at, share, footprint }
		constructs = {},
		started = clockOf(payload.castId),
	}
	local o = (typeof(kit.footprint) == "table" and (kit.footprint.parts and kit.footprint.parts[1] and kit.footprint.parts[1].origin or kit.footprint.origin)) or payload.origin
	st.floorY = if typeof(o) == "Vector3" then o.Y else 0
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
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
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	for _, c in st.constructs or {} do
		c:Destroy()
	end
	for _, set in st.orbSets or {} do
		Orb.End(set)
	end
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, player ground layers keep 35% opacity.
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true) -- any height: species art stands taller than 4 studs
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or BLUE, outline = true, outlineColor = NAVY,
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


local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end


-- ── Cast constructs: studded steel and lit energy built from parts (pistons, plates, rivets, the boiler) ──────────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (lerps to the white-hot core), alpha? (floor) }.
-- Transparency per part = max(the construct's alpha, spec.alpha); the law 11 pass then fades parts inside live warnings.

local PARK = CFrame.new(0, -4096, 0)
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
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name", Material = "_material" }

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
	if self._pivot then
		return cf, size
	end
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
	elseif self._shape == Enum.PartType.Cylinder then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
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
		_name = spec.name, _kit = name, _thin = spec.thin, _pivot = spec.pivot, _material = spec.material or Enum.Material.SmoothPlastic }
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
	if (not brick and material ~= Enum.Material.Neon) or (brick and material ~= Enum.Material.SmoothPlastic and material ~= Enum.Material.Plastic) then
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

-- An F4 tiling texture on a plain construct part (GoldLeaf for the control cross's bars), following its colour and fade.
local G08_TEX = { GoldLeaf = { "rbxassetid://113186699228128", 4 }, StudTile = { "rbxassetid://87617840836162", 4 },
	RivetedSteel = { "rbxassetid://126628384904380", 8 } }
local function g08Texture(p, name)
	local spec = G08_TEX[name]
	if not spec then
		return
	end
	for _, face in Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "G08Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = spec[2], spec[2]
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

-- S08 rules (soft-hero retrofit G08): the cast's hard heroes (rams, fist piston, plates, peeled plates, flying rivets,
-- the force-piston frame, the ghost hammer, the hand charge's ring) become pooled kit meshes or textured steel. Neon and
-- translucent pieces take the light defaults (a short cylinder is a RimDisc, a long one a BeamCylinder); solid steel
-- stays a Part under the F4 RivetedSteel texture (gold: GoldLeaf). Floor constructs (dents, marks, beds, smear, the
-- shock plate, the struck track) keep their parts.
local S08_HARD = { S08Rivet = true, S08HandCharge = true, S08ForcePiston = true, S08FistPiston = true, S08Ram = true,
	S08CatchPlate = true, S08RimRivet = true, S08GhostHammer = true, S08PeelPlate = true, S08ShellPlate = true, S08RingRivet = true }
local function s08Kit(specs, name)
	for _, spec in specs do
		if spec.kit ~= nil then
			continue
		end
		if not S08_HARD[name] then
			spec.kit = false
			continue
		end
		local shape = spec.shape or Enum.PartType.Block
		local light = spec.material == Enum.Material.Neon or (spec.alpha or 0) > 0
		local gold = spec.color == GOLD or spec.color == GOLD_LIGHT
		if shape == Enum.PartType.Cylinder then
			if light then
				spec.kit = if spec.size.X < 0.6 * math.max(spec.size.Y, spec.size.Z) then "RimDisc" else "BeamCylinder"
			else
				spec.kit = false
				spec.tex = if gold then "GoldLeaf" else "RivetedSteel"
			end
		elseif light then
			spec.kit = nil -- the defaults
		elseif shape == Enum.PartType.Ball then
			spec.kit = "SphereShell"
		else
			spec.kit = false
			spec.tex = if gold then "GoldLeaf" else "RivetedSteel"
		end
	end
end

local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = 0, glow = -1, written = {} }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S08Construct"
	s08Kit(specs, name)
	kitSerial += 1
	self.kitPool = "S08kit" .. kitSerial
	for i, spec in specs do
		local kp = kitPart(spec, self.kitPool, nil)
		if kp then
			kp.Transparency = 1
			self.parts[i] = kp
			self.written[i] = 1
			continue
		end
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape or Enum.PartType.Block
		p.Color = spec.color
		p.Material = spec.material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Transparency = 1
		p.Parent = model
		if spec.tex then
			g08Texture(p, spec.tex)
		end
		self.parts[i] = p
		self.written[i] = 1
	end
	model.Parent = propParent()
	self.model = model
	self:SetScale(scale or 1)
	return self
end

function Construct:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	for i, spec in self.specs do
		self.parts[i].Size = spec.size * k
	end
	self:PivotTo(self.frame, true)
end

function Construct:PivotTo(frame, force)
	if not force and frame == self.frame then
		return
	end
	self.frame = frame
	local k = self.scale
	local frames = table.create(#self.parts)
	for i, spec in self.specs do
		local cf = spec.cf
		frames[i] = frame * CFrame.new(cf.Position * k) * cf.Rotation
	end
	local plain, plainFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, frames[i])
		else
			p:Put(frames[i], nil)
		end
	end
	if #plain > 0 then
		Workspace:BulkMoveTo(plain, plainFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Construct:Point(localPos)
	return self.frame * (localPos * self.scale)
end

function Construct:SetAlpha(a)
	self.alpha = clamp01(a)
end

-- Glow 0..1 lerps every glow part toward the white-hot core.
function Construct:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - self.glow) < 0.03 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(CORE, g)
		end
	end
end

-- Law 11 (lead 00:45): each part whose column, clamped to the floor, lies inside a live enemy warning and whose bottom
-- is below floor + 4 keeps at most the warning opacity. Writes Transparency only when it changes.
local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
end

-- Tests the part's column: at its own height (clamped to the floor) and one stud over the cast floor, so a part rising
-- from or sinking into the floor, or standing on a warning floor a little off the cast floor, still fades.
local function law11At(p, floorY)
	if not (Ground and Ground.WarningFactor) then
		return 1
	end
	local k = 1
	for _, y in { math.max(p.Y, floorY), floorY + 1 } do
		local ok, f = pcall(Ground.WarningFactor, Vector3.new(p.X, y, p.Z), true)
		if ok and type(f) == "number" and f < k then
			k = f
		end
	end
	return k
end

function Construct:Flush(floorY)
	local hidden = self.frame.Position.Y < -2000
	for i, p in self.parts do
		local base = if hidden then 1 else math.max(self.alpha, self.specs[i].alpha or 0)
		if base < 1 then -- any height: the warning floor can sit above the cast floor, so the whole column fades
			local f = law11At(p.Position, floorY)
			if f < 1 then
				base = 1 - (1 - base) * f
				stats.law11Faded = (stats.law11Faded or 0) + 1
			end
		end
		if math.abs(base - self.written[i]) > 0.005 then
			self.written[i] = base
			p.Transparency = base
		end
	end
end

function Construct:Hide()
	self:PivotTo(CFrame.new(0, -4096, 0))
end

function Construct:Destroy()
	for _, p in self.parts do
		if typeof(p) ~= "Instance" then
			p:Release()
		end
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

local function construct(st, specs, scale, name)
	local c = Construct.new(specs, scale, name)
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	return c
end

-- Pooled meshes, law 11: the layer sets the unfaded value each frame; a handle its layer left alone gets its unfaded
-- value back first (S13 law11Handle, with the column clamped to the floor).
local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	local f = if (h.transparency or 1) < 1 then law11At(part.Position, floorY) else 1
	if f < 1 then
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

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, c in st.constructs or {} do
		c:Flush(floorY)
	end
end

-- ── Construct recipes ─────────────────────────────────────────────────────────────────────────────
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local NEON, PLASTIC, METAL = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.DiamondPlate
local Z90 = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's axis is X; this stands it along Y

-- A giant steel piston, k = 1: head 18 wide x 5 tall x 13 deep resting on the floor (pivot at the floor centre of the
-- head), a 23-stud shaft above it (top at 28), gold collars and rivets, a white-hot strike face under the head and a
-- glowing steel-blue seam band. Navy backing slabs give the brick its dark value.
local PISTON = {}
do
	local function add(t)
		table.insert(PISTON, t)
	end
	-- Head 18 x 8 x 13 (a pile-driver block), shaft above it to 31 at rest.
	add({ name = "Head", size = Vector3.new(18, 8, 13), cf = CFrame.new(0, 4, 0), color = STEEL, material = METAL })
	add({ name = "HeadBack", size = Vector3.new(18.6, 1.2, 13.6), cf = CFrame.new(0, 8.2, 0), color = STEEL_DARK, material = PLASTIC })
	add({ name = "Seam", size = Vector3.new(18.3, 0.8, 13.3), cf = CFrame.new(0, 2.6, 0), color = BLUE, material = NEON, glow = true })
	add({ name = "SeamHigh", size = Vector3.new(18.3, 0.6, 13.3), cf = CFrame.new(0, 6.2, 0), color = BLUE, material = NEON, glow = true })
	add({ name = "Face", size = Vector3.new(17.4, 0.5, 12.4), cf = CFrame.new(0, 0.2, 0), color = CORE, material = NEON })
	add({ name = "Shaft", size = Vector3.new(22, 4.2, 4.2), cf = CFrame.new(0, 8.8 + 11, 0) * Z90, color = STEEL, material = METAL, shape = CYL })
	add({ name = "ShaftCore", size = Vector3.new(22.2, 1.6, 1.6), cf = CFrame.new(0, 8.8 + 11.1, -2.0) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true })
	add({ name = "CollarLow", size = Vector3.new(1.4, 6.4, 6.4), cf = CFrame.new(0, 9.6, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	add({ name = "CollarMid", size = Vector3.new(1.0, 5.4, 5.4), cf = CFrame.new(0, 18, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	add({ name = "CollarTop", size = Vector3.new(1.4, 6.4, 6.4), cf = CFrame.new(0, 30.4, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	for _, x in { -7.8, 0, 7.8 } do
		for _, z in { -5.5, 5.5 } do
			add({ name = "Rivet", size = Vector3.new(1.4, 1.4, 1.4), cf = CFrame.new(x, 8.6, z), color = GOLD, material = NEON, glow = true, shape = BALL })
		end
	end
end

-- A fist-piston (M1 finisher), k = 1: a blocky riveted fist 8 wide x 4 tall x 7 deep on a 10-stud shaft (top at 14).
local FIST = {}
do
	local function add(t)
		table.insert(FIST, t)
	end
	add({ name = "Fist", size = Vector3.new(8, 4, 7), cf = CFrame.new(0, 2, 0), color = STEEL, material = METAL, kit = "FistGiantBrick" })
	for i = -1, 2 do
		add({ name = "Knuckle", size = Vector3.new(1.7, 1.3, 1.6), cf = CFrame.new(-3.2 + (i + 1) * 2.13, 0.9, -3.5), color = STEEL_DARK, material = PLASTIC, kit = "none" })
	end
	add({ name = "Seam", size = Vector3.new(8.2, 0.5, 7.2), cf = CFrame.new(0, 2.6, 0), color = BLUE, material = NEON, glow = true })
	add({ name = "Face", size = Vector3.new(7.6, 0.4, 6.6), cf = CFrame.new(0, 0.15, 0), color = CORE, material = NEON })
	add({ name = "Shaft", size = Vector3.new(10, 2.6, 2.6), cf = CFrame.new(0, 4 + 5, 0) * Z90, color = STEEL, material = METAL, shape = CYL, kit = "BeamCylinder" })
	add({ name = "ShaftCore", size = Vector3.new(10.2, 1.0, 1.0), cf = CFrame.new(0, 4 + 5, -1.3) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true })
	add({ name = "Collar", size = Vector3.new(1.0, 4.0, 4.0), cf = CFrame.new(0, 4.6, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	for _, x in { -3, 3 } do
		add({ name = "Rivet", size = Vector3.new(1, 1, 1), cf = CFrame.new(x, 4.1, 2.8), color = GOLD, material = NEON, glow = true, shape = BALL })
	end
end

-- A flat-faced force piston (M1 jabs), k = 1: a translucent steel-blue face 1 wide x 1 tall (scaled per frame through
-- its own SetScale-free sizing below), so it is built as separate parts sized every frame. See forcePiston().

-- A riveted armour plate (F, Q), k = 1: 1 wide x 1 tall slab with a gold rivet row; sized per use by scale.
local PLATE = {}
do
	table.insert(PLATE, { name = "Plate", size = Vector3.new(7, 9, 0.9), cf = CFrame.new(0, 4.5, 0), color = STEEL, material = METAL })
	table.insert(PLATE, { name = "Heat", size = Vector3.new(5.2, 7.2, 1.0), cf = CFrame.new(0, 4.5, 0), color = STEEL, material = NEON, glow = true, alpha = 0.55 })
	table.insert(PLATE, { name = "RimTop", size = Vector3.new(7.4, 0.5, 1.1), cf = CFrame.new(0, 9.0, 0), color = NAVY, material = PLASTIC })
	table.insert(PLATE, { name = "RimBottom", size = Vector3.new(7.4, 0.5, 1.1), cf = CFrame.new(0, 0.1, 0), color = NAVY, material = PLASTIC })
	table.insert(PLATE, { name = "SeamL", size = Vector3.new(0.5, 9.2, 1.1), cf = CFrame.new(-3.6, 4.5, 0), color = BLUE, material = NEON, glow = true })
	table.insert(PLATE, { name = "SeamR", size = Vector3.new(0.5, 9.2, 1.1), cf = CFrame.new(3.6, 4.5, 0), color = BLUE, material = NEON, glow = true })
	for _, z in { -0.5, 0.5 } do
		for i = 0, 3 do
			table.insert(PLATE, { name = "Rivet", size = Vector3.new(0.8, 0.8, 0.8), cf = CFrame.new(-2.4 + i * 1.6, 8.1, z), color = GOLD, material = NEON, glow = true, shape = BALL })
			table.insert(PLATE, { name = "Rivet", size = Vector3.new(0.8, 0.8, 0.8), cf = CFrame.new(-2.4 + i * 1.6, 0.9, z), color = GOLD, material = NEON, glow = true, shape = BALL })
		end
	end
end

-- A peeled floor plate (R), k = 1: a steel sheet 5 wide x 17 tall x 0.8 with a rivet column, base at the pivot.
local PEEL = {}
do
	table.insert(PEEL, { name = "Sheet", size = Vector3.new(5, 17, 0.8), cf = CFrame.new(0, 8.5, 0), color = STEEL, material = METAL })
	table.insert(PEEL, { name = "Back", size = Vector3.new(5.3, 17.2, 0.3), cf = CFrame.new(0, 8.5, 0.5), color = STEEL, material = METAL })
	table.insert(PEEL, { name = "BackGlow", size = Vector3.new(0.5, 16.5, 0.35), cf = CFrame.new(0, 8.3, 0.62), color = BLUE, material = NEON, glow = true })
	table.insert(PEEL, { name = "Edge", size = Vector3.new(5.2, 0.7, 0.9), cf = CFrame.new(0, 16.8, 0), color = CORE, material = NEON })
	table.insert(PEEL, { name = "Glow", size = Vector3.new(0.5, 16.5, 0.9), cf = CFrame.new(0, 8.3, -0.1), color = BLUE, material = NEON, glow = true })
	for i = 0, 1 do
		table.insert(PEEL, { name = "Rivet", size = Vector3.new(0.9, 0.9, 0.9), cf = CFrame.new(-1.8, 4 + i * 8, -0.5), color = GOLD, material = NEON, shape = BALL })
	end
end

-- A rivet, k = 1: a gold shank 0.7 x 1.5 with a domed head and a white-hot core.
local RIVET = {
	{ name = "Shank", size = Vector3.new(1.5, 0.7, 0.7), cf = Z90, color = GOLD, material = METAL, shape = CYL },
	{ name = "Head", size = Vector3.new(1.1, 1.1, 1.1), cf = CFrame.new(0, 0.75, 0), color = GOLD_LIGHT, material = NEON, shape = BALL, glow = true },
	{ name = "Core", size = Vector3.new(0.5, 0.5, 0.5), cf = CFrame.new(0, 0.9, 0), color = CORE, material = NEON, shape = BALL },
}


-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}
local LIB = "Rivetclaw" -- species Niagara library (S08RivetclawNiagara, registered at module start)
local TAU = math.pi * 2

local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

local function full(st)
	return st.quality ~= "Reduced"
end

-- The footprint the server placed for a kit part.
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
	return if part and type(part.at) == "number" then part.at else st.contactAt
end

-- A point inside a placed footprint: u along its reach (0 near, 1 far), v across it (0..1).
local function fpPoint(fp, u, v)
	local o = fp.origin
	local d = unitFlat(fp.direction or -Vector3.zAxis)
	local r = rightOf(d)
	if fp.kind == "lane" then
		return o + d * (fp.length * u) + r * (fp.width * (v - 0.5))
	elseif fp.kind == "fan" then
		local a = rad((fp.angle or 120) * (v - 0.5))
		local dist = fp.radius * math.sqrt(u)
		return o + (d * math.cos(a) + r * math.sin(a)) * dist
	elseif fp.kind == "ring" then
		local a = v * TAU
		local dist = fp.inner + (fp.outer - fp.inner) * u
		return o + (d * math.cos(a) + r * math.sin(a)) * dist
	end
	local a = v * TAU
	return o + (d * math.cos(a) + r * math.sin(a)) * ((fp.radius or 10) * math.sqrt(u))
end

local function pointsIn(fp, n, seed, margin)
	local list = {}
	for i = 1, n do
		local u = math.clamp(0.08 + 0.84 * hash(seed + i * 7.31), 0, 1) * (margin or 0.9)
		local v = (i - 0.5) / n + (hash(seed + i * 3.17) - 0.5) / n * 0.8
		table.insert(list, fpPoint(fp, u, v))
	end
	return list
end

-- The casting socket: the badger's right forepaw (CastOrigin) for the pet, the casting hand for the avatar.
local function socketOf(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		return boneWorld(model, "CastOrigin")
	end
	local _, hand = avatarParts(st.userId)
	return hand and hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.4, 0)
end

-- The two plate sockets (the badger's Recoil plate bones), or either side of the casting hand.
local function plateSockets(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local l, r = boneWorld(model, "RecoilL"), boneWorld(model, "RecoilR")
		if l and r then
			return l.Position, r.Position
		end
	end
	local s = socketOf(st)
	local p = if s then s.Position else (st.origin or Vector3.zero) + UP * 3
	local side = rightOf(st.direction)
	return p - side * 0.8, p + side * 0.8
end

local function casterFloor(st)
	local fp = st.footprint
	local o = (type(fp) == "table" and fp.parts and fp.parts[1] and fp.parts[1].origin) or (type(fp) == "table" and fp.origin) or st.origin
	if st.casterAt then
		return st.casterAt
	end
	local root = casterRoot(st)
	local p = if root then floorBelow(root.Position) else o
	st.casterAt = Vector3.new(p.X, st.floorY or p.Y, p.Z)
	return st.casterAt
end

local function camLook()
	local camera = Workspace.CurrentCamera
	return if camera then unitFlat(camera.CFrame.LookVector) else -Vector3.zAxis
end

-- A floor shock ring (ShockDisc), r0 -> r1 studs over [t0, t1].
local function shockDisc(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = color or BLUE, outline = false,
		size = Vector3.new(2 * r0, thick or 0.5, 2 * r0), cframe = CFrame.new(0, -4096, 0) }, poolId)
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.4)
		stamp(st, "shockDisc", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.5) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.12))
		h:SetTransparency(clamp01(0.1 + k ^ 1.5))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A camera-facing white-hot impact star (StarBurst) at a point.
local function impactStar(st, at, size, t0, life, color)
	local h = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = color or CORE, outline = false,
		size = Vector3.new(size, size * 0.93, size * 0.12), cframe = CFrame.new(0, -4096, 0) })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t0 + life)
		local s = size * (0.6 + 0.6 * easeOut(k, 3))
		h:SetSize(Vector3.new(s, s * 0.93, s * 0.12))
		h:PivotTo(cameraFacing(at) * CFrame.Angles(0, 0, rad(37 * k)))
		h:SetTransparency(clamp01(k ^ 1.3))
		stamp(st, "impactStar", s * (1 - k))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A dent in the floor: a navy recessed slab with a gold-lit rim, `w` x `d` (round when d is nil), lingering to tEnd.
local function dent(st, center, dir, w, d, t0, tEnd, name)
	local specs
	if d then
		specs = {
			{ name = "Dent", size = Vector3.new(w, 0.16, d), cf = CFrame.new(0, 0.06, 0), color = NAVY, material = PLASTIC },
			{ name = "RimF", size = Vector3.new(w + 0.6, 0.3, 0.5), cf = CFrame.new(0, 0.16, -d / 2), color = GOLD, material = NEON, glow = true },
			{ name = "RimB", size = Vector3.new(w + 0.6, 0.3, 0.5), cf = CFrame.new(0, 0.16, d / 2), color = GOLD, material = NEON, glow = true },
			{ name = "RimL", size = Vector3.new(0.5, 0.3, d), cf = CFrame.new(-w / 2, 0.16, 0), color = GOLD, material = NEON, glow = true },
			{ name = "RimR", size = Vector3.new(0.5, 0.3, d), cf = CFrame.new(w / 2, 0.16, 0), color = GOLD, material = NEON, glow = true },
		}
	else
		specs = {
			{ name = "Dent", size = Vector3.new(0.16, w, w), cf = CFrame.new(0, 0.06, 0) * Z90, color = NAVY, material = PLASTIC, shape = CYL },
			{ name = "Rim", size = Vector3.new(0.12, w + 0.9, w + 0.9), cf = CFrame.new(0, 0.03, 0) * Z90, color = GOLD, material = NEON, shape = CYL, glow = true, alpha = 0.25 },
		}
	end
	local c = construct(st, specs, 1, name or "S08Dent")
	local frame = CFrame.lookAt(center, center + dir)
	return function(t)
		if t < t0 then
			c:Hide()
			return true
		end
		c:PivotTo(frame)
		local k = window(t, t0, tEnd)
		c:SetGlow(1 - window(t, t0, t0 + 0.35))
		c:SetAlpha(clamp01((k - 0.7) / 0.3))
		stamp(st, name or "dent", 1 - k)
		if k >= 1 then
			c:Hide()
			return false
		end
		return true
	end
end

-- One giant piston (E) or fist-piston (M1 finisher): hangs cocked from `cockAt`, slams to the floor at `slamAt`, holds,
-- retracts and fades by `outAt`. `lift` = studs of the head bottom above the floor while cocked.
local function pistonLayer(st, specs, k, at, dir, cockAt, slamAt, outAt, lift, name)
	local c = construct(st, specs, k, name)
	local hold = math.max(0.2, (outAt - slamAt) * 0.55) -- planted in its dent for over half the time left
	local frame = CFrame.lookAt(at, at + dir)
	local fired = false
	return function(t)
		if t < cockAt then
			c:Hide()
			return true
		end
		local y
		if t < slamAt - 0.07 then
			local drop = easeOut(window(t, cockAt, cockAt + 0.3), 3)
			y = lift + 60 * (1 - drop) + 0.4 * math.sin(t * 40) * drop
		elseif t < slamAt then
			y = lift * (1 - window(t, slamAt - 0.07, slamAt) ^ 2)
		elseif t < slamAt + hold then
			y = -1 + 0.25 * math.sin((t - slamAt) * 60) * (1 - window(t, slamAt, slamAt + 0.2))
		else
			y = -1 + 18 * easeOut(window(t, slamAt + hold, outAt), 2)
		end
		if not fired and t >= slamAt then
			fired = true
			cue("pistonSlam", st, at)
		end
		c:PivotTo(frame + UP * y)
		c:SetGlow(if t < slamAt then 0.25 + 0.65 * window(t, cockAt, slamAt) else 1 - window(t, slamAt, slamAt + 0.4))
		c:SetAlpha(window(t, slamAt + hold + 0.1, outAt))
		stamp(st, name or "piston", (31 * k + y) * (1 - window(t, slamAt + hold + 0.1, outAt)))
		if t >= outAt then
			c:Hide()
			return false
		end
		return true
	end
end

-- Impact package for one slam: species PistonSlam, shared dust and star, a shock disc.
local function slamImpact(st, at, size, slamAt, ringR)
	addLayer(st, shockDisc(st, at, 1.5, ringR or size * 0.45, slamAt, slamAt + 0.42, BLUE, 0.6))
	addLayer(st, impactStar(st, at + UP * size * 0.12, size * 0.4, slamAt, 0.22))
	local done = false
	addLayer(st, function(t)
		if t < slamAt then
			return true
		end
		if not done then
			done = true
			speciesBurst(st, "PistonSlam", { at = cameraFacing(at), size = size, lifetime = 0.8 })
			if st.slot ~= "E" or st.dustOnce ~= true then
				st.dustOnce = st.slot == "E"
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(at + UP * 0.5), size = size * 0.9, lifetime = 0.9, color = TINT })
			end
			if full(st) and st.slot ~= "E" then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(at + UP * 1.5), size = size * 0.5, lifetime = 0.5, color = GOLDTINT })
			end
		end
		return false
	end)
end

-- ── The Absorb burst: hot plates fire rivets that land across the move's own ground and pop ───────────────────────
local FLYRIVET = {
	{ name = "Shank", size = Vector3.new(0.7, 0.7, 1.6), cf = CFrame.identity, color = GOLD, material = METAL },
	{ name = "Head", size = Vector3.new(1.2, 1.2, 1.2), cf = CFrame.new(0, 0, -0.8), color = GOLD_LIGHT, material = NEON, shape = BALL, glow = true },
	{ name = "Core", size = Vector3.new(0.55, 0.55, 0.55), cf = CFrame.new(0, 0, -1.05), color = CORE, material = NEON, shape = BALL },
	{ name = "Trail", size = Vector3.new(0.2, 0.2, 2.8), cf = CFrame.new(0, 0, 2.2), color = GOLD_LIGHT, material = NEON, alpha = 0.55 },
}

local function absorbBurst(st)
	local info = st.absorb
	if type(info) ~= "table" or not info.hot or type(info.at) ~= "number" or type(info.footprint) ~= "table" then
		return
	end
	castHeat[st.userId] = { heat = info.heat or 0, untilAt = st.tailUntil }
	local landAt = info.at
	local n = if full(st) then 10 else 5
	local points = pointsIn(info.footprint, n, (st.castId and #tostring(st.castId) or 3) * 1.7, 0.85)
	local floorY = st.floorY or 0
	for i, p in points do
		local target = Vector3.new(p.X, floorY, p.Z)
		local launch = landAt - 0.3 + 0.025 * (i % 3)
		local land = landAt + 0.035 * (i % 4)
		local c = construct(st, FLYRIVET, 1.3, "S08Rivet")
		local from
		local popped = false
		addLayer(st, function(t)
			if t < launch then
				c:Hide()
				return true
			end
			if not from then
				local l, r = plateSockets(st)
				from = if i % 2 == 0 then r else l
			end
			if t < land then
				local u = window(t, launch, land)
				local pos = from:Lerp(target, u) + UP * (7 * 4 * u * (1 - u))
				local nxt = from:Lerp(target, math.min(1, u + 0.05)) + UP * (7 * 4 * (u + 0.05) * (1 - u - 0.05))
				c:PivotTo(CFrame.lookAt(pos, nxt + (if (nxt - pos).Magnitude < 1e-3 then st.direction else Vector3.zero)))
				c:SetGlow(0.6)
				c:SetAlpha(0)
				stamp(st, "rivetBurst", 1)
				return true
			end
			if not popped then
				popped = true
				speciesBurst(st, "RivetPop", { at = cameraFacing(target), size = 16, lifetime = 0.6, color = GOLDTINT })
				if not Species then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(target + UP), size = 10, lifetime = 0.45, color = GOLDTINT })
				end
				if i == 1 then
					cue("rivetBurst", st, target)
				end
			end
			-- The rivet stands driven into the floor, head glowing, then cools.
			local k = window(t, land, land + 0.55)
			c:PivotTo(CFrame.lookAt(target + UP * 0.6, target + UP * 0.6 + Vector3.new(0, 1, 0.001)))
			c:SetGlow(1 - k)
			c:SetAlpha(k)
			stamp(st, "rivetPop", 1 - k)
			if k >= 1 then
				c:Hide()
				return false
			end
			return true
		end)
		if i <= 4 then
			addLayer(st, shockDisc(st, target, 0.8, 3.5, land, land + 0.3, GOLD, 0.35))
		end
	end
end

-- ── The caught charge on the casting socket (every move) ─────────────────────────────────────────────────────────
-- A small knot of absorbed energy rides the casting socket from acceptance to release (the avatar's hand on a manual
-- cast, the badger's CastOrigin on its right forepaw on an autonomous one), brightening blue to white, and flares as the
-- move releases. It is the one layer attached to the caster, so the strafing and orbiting checks measure it:
-- stats.handDrift is the largest distance between it and the live socket while attached.
local function handCharge(st)
	local orbSet = if Orb and Orb.Ready() then Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = PALE,
		core = CORE, tint = TINT, onError = noteError }) else nil
	local knot = orbSet and Orb.Add(orbSet, { size = 1.3, core = 0.46, coreOff = 0.1, glow = 2.4, life = 3, hero = true })
	if orbSet then
		st.orbSets = st.orbSets or {}
		table.insert(st.orbSets, orbSet)
	end
	local specs = { { name = "Ring", size = Vector3.new(0.12, 2.4, 2.4), cf = CFrame.identity, color = GOLD, material = NEON, shape = CYL, alpha = 0.3 } }
	if not knot then
		table.insert(specs, 1, { name = "Knot", size = Vector3.new(1.3, 1.3, 1.3), cf = CFrame.identity, color = PALE, material = NEON, shape = BALL, glow = true })
		table.insert(specs, 2, { name = "Core", size = Vector3.new(0.6, 0.6, 0.6), cf = CFrame.identity, color = CORE, material = NEON, shape = BALL })
	end
	local c = construct(st, specs, 1, "S08HandCharge")
	local flared = false
	return function(t)
		local socket = socketOf(st)
		if not socket then
			c:Hide()
			if knot then
				Orb.Hide(knot)
			end
			return t < st.releaseAt + 0.2
		end
		local u = window(t, st.windupAt, st.releaseAt)
		local after = window(t, st.releaseAt, st.releaseAt + 0.18)
		local k = (0.7 + 0.6 * u + 0.8 * after) * (1 + 0.08 * math.sin(t * 40))
		local frame = CFrame.new(socket.Position) * CFrame.Angles(0, t * 6, 0)
		c:SetScale(k)
		c:PivotTo(frame)
		c:SetGlow(u)
		c:SetAlpha(after)
		if knot then
			Orb.Place(knot, socket.Position, 1.3 * k, 1 - after)
			knot.body:SetColor(PALE:Lerp(CORE, u))
		end
		local drift = ((if knot then knot.body.Part.Position else c.parts[1].Position) - socket.Position).Magnitude
		stats.handDrift = math.max(stats.handDrift or 0, drift)
		stats.handSamples = (stats.handSamples or 0) + 1
		if not flared and t >= st.releaseAt then
			flared = true
			-- (E and R spend their 24-emitter budget on the strikes.)
			if st.slot ~= "E" and st.slot ~= "R" then burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(socket.Position), size = 5, lifetime = 0.25, color = TINT }) end
		end
		stamp(st, "handCharge", 1 - after)
		if after >= 1 then
			c:Hide()
			if knot then
				Orb.Hide(knot)
			end
			return false
		end
		return true
	end
end

-- ── Pet performances (one per move; the avatar's body belongs to the universal clip) ──────────────────────────────
local function perform(st, fn)
	if st.kind == "pet" then
		st.perform = fn
	end
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- Jab envelope: draw back over the wind-up, strike through release, recover.
local function jab(t, w0, r, ext, rec)
	local load, strike, recover = swingWeights(t, w0, r, ext, rec)
	return load, strike, recover
end

-- ── M1 · Rivet jab ────────────────────────────────────────────────────────────────────────────────
-- Beats 1-3: a plated foreleg punches; a flat-faced piston of force 10 tall drives across the footprint on the server
-- front while a steel-blue floor crescent marks the front. Beat 4 (finisher): both fists come down as two fist-pistons
-- 14 tall on a riveted shock plate 16 wide, which dents and rings.
local FACE_W = { 15, 11.5, 19 }

local function forcePiston(st, origin, dir, reach, width, t0, t1)
	local specs = {
		{ name = "Haze", size = Vector3.new(width + 2.4, 11.4, 0.2), cf = CFrame.new(0, 5.4, 0.9), color = NAVY, material = PLASTIC, alpha = 0.45 },
		{ name = "Face", size = Vector3.new(width, 10, 0.6), cf = CFrame.new(0, 5, 0), color = BLUE, material = NEON, alpha = 0.28, glow = true },
		{ name = "Core", size = Vector3.new(width - 2.2, 7.6, 0.3), cf = CFrame.new(0, 5, -0.4), color = CORE, material = NEON, alpha = 0.12 },
		{ name = "Top", size = Vector3.new(width + 0.6, 0.6, 0.8), cf = CFrame.new(0, 10, 0), color = GOLD, material = NEON },
		{ name = "Bottom", size = Vector3.new(width + 0.6, 0.6, 0.8), cf = CFrame.new(0, 0.3, 0), color = GOLD, material = NEON },
		{ name = "SideL", size = Vector3.new(0.6, 10, 0.8), cf = CFrame.new(-width / 2, 5, 0), color = GOLD, material = NEON },
		{ name = "SideR", size = Vector3.new(0.6, 10, 0.8), cf = CFrame.new(width / 2, 5, 0), color = GOLD, material = NEON },
		{ name = "Rod", size = Vector3.new(7, 2.4, 2.4), cf = CFrame.new(0, 5, 3.6) * CFrame.Angles(0, math.pi / 2, 0), color = BLUE, material = NEON, shape = CYL, alpha = 0.3 },
	}
	for _, x in { -width / 2 + 0.6, width / 2 - 0.6 } do
		for _, y in { 0.9, 9.4 } do
			table.insert(specs, { name = "Rivet", size = Vector3.new(1, 1, 1), cf = CFrame.new(x, y, -0.5), color = GOLD_LIGHT, material = NEON, shape = BALL })
		end
	end
	local c = construct(st, specs, 0.5, "S08ForcePiston")
	local fired, ended = false, false
	return function(t)
		if t < t0 - 0.03 then
			c:Hide()
			return true
		end
		if not fired then
			fired = true
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.lookAt(origin + dir * 2 + UP * 5, origin + dir * 10 + UP * 5), size = 9, lifetime = 0.3, color = TINT })
			cue("jabRelease", st, origin)
		end
		local u = easeOut(window(t, t0 - 0.03, t1), 1.6)
		local dist = 2 + (reach - 2) * u
		local pos = origin + dir * dist
		c:SetScale(0.55 + 0.55 * easeOut(window(t, t0 - 0.03, t0 + 0.07), 2))
		c:PivotTo(CFrame.lookAt(pos, pos + dir))
		local fade = window(t, t1, t1 + 0.3)
		c:SetAlpha(fade)
		c:SetGlow(0.6 * (1 - u) + 0.4)
		stamp(st, "forcePiston", 10 * c.scale * (1 - fade))
		if not ended and t >= t1 then
			ended = true
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(pos + UP * 5), size = width, lifetime = 0.4, color = TINT })
			if full(st) then
				burst(st, "Impact", "SkidDust", { at = CFrame.new(pos + UP * 0.5), size = width, lifetime = 0.6, color = TINT, velocity = dir * 6 })
			end
		end
		if fade >= 1 then
			c:Hide()
			return false
		end
		return true
	end
end

-- The front of a fan or lane on the floor: a flat crescent of light riding the server sweep.
local function floorFront(st, fp, t0, t1)
	local h = mesh(st, if fp.kind == "lane" then "CutLine" else "CrescentThick", { material = Enum.Material.Neon, color = PALE, outline = false,
		size = Vector3.new(4, 0.3, 1.7), cframe = CFrame.new(0, -4096, 0) })
	local dir = unitFlat(fp.direction)
	local origin = fp.origin
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local u = window(t, t0, t1)
		local fade = window(t, t1, t1 + 0.22)
		if fp.kind == "lane" then
			local dist = (fp.length or 40) * u
			h:SetSize(Vector3.new(fp.width * 0.95, 0.5, 0.6))
			h:PivotTo(CFrame.lookAt(origin + dir * dist + UP * 0.3, origin + dir * (dist + 1) + UP * 0.3))
		else
			local radius = (fp.radius or 20) * math.max(0.12, u)
			local chord = radius / 0.72 -- CrescentThick: the front lies 0.70 x chord from its pivot
			h:SetSize(Vector3.new(chord, 0.35, chord * 0.436))
			h:PivotTo(CFrame.lookAt(origin + UP * 0.25, origin + dir + UP * 0.25))
		end
		h:SetTransparency(clamp01(0.2 + 0.8 * fade))
		stamp(st, "floorFront", 1 - fade)
		if fade >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The riveted shock plate the finisher slams: 16 wide, it dents (sinks and its centre darkens) and its rim rings white.
local function shockPlate(st, at, dir, t0, slamAt, tEnd)
	local specs = {
		{ name = "Plate", size = Vector3.new(0.6, 16, 16), cf = CFrame.new(0, 0.3, 0) * Z90, color = STEEL, material = METAL, shape = CYL },
		{ name = "Rim", size = Vector3.new(0.4, 16.8, 16.8), cf = CFrame.new(0, 0.2, 0) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true },
		{ name = "Dent", size = Vector3.new(0.2, 9, 9), cf = CFrame.new(0, 0.62, 0) * Z90, color = NAVY, material = PLASTIC, shape = CYL, alpha = 1 },
	}
	for i = 0, 11 do
		local a = i / 12 * TAU
		table.insert(specs, { name = "Rivet", size = Vector3.new(1, 1, 1), cf = CFrame.new(math.cos(a) * 7, 0.7, math.sin(a) * 7), color = GOLD, material = NEON, shape = BALL, glow = true })
	end
	local c = construct(st, specs, 1, "S08ShockPlate")
	local frame = CFrame.lookAt(at, at + dir)
	return function(t)
		if t < t0 then
			c:Hide()
			return true
		end
		local rise = easeOut(window(t, t0, t0 + 0.12), 2)
		local sink = if t >= slamAt then 0.45 else 0
		local tilt = if t >= slamAt then 4 * (1 - window(t, slamAt, slamAt + 0.25)) * math.sin((t - slamAt) * 50) else 0
		c:PivotTo(frame * CFrame.new(0, -0.6 * (1 - rise) - sink, 0) * CFrame.Angles(rad(tilt), 0, 0))
		c.specs[3].alpha = if t >= slamAt then 0.1 else 1
		c:SetGlow(if t >= slamAt then 1 - window(t, slamAt, slamAt + 0.5) else 0.3 * rise)
		c:SetAlpha(window(t, tEnd - 0.25, tEnd))
		stamp(st, "shockPlate", rise)
		if t >= tEnd then
			c:Hide()
			return false
		end
		return true
	end
end

function Moves.M1(st)
	addLayer(st, handCharge(st))
	local beat = st.beat or 1
	local fp = partFootprint(st, 1) or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or casterFloor(st)
	local dir = st.direction
	local w0, r, c, tu = st.windupAt, st.releaseAt, st.contactAt, st.tailUntil
	if not st.finisher then
		local reach = if fp.kind == "lane" then (fp.length or 40) * 0.95 elseif fp.radius then fp.radius * 0.92 else 24
		local sweepEnd = c + ((fp.sweep and fp.sweep.duration) or 0.18)
		addLayer(st, forcePiston(st, origin, dir, reach, FACE_W[beat] or 14, r, sweepEnd))
		addLayer(st, floorFront(st, fp, c, sweepEnd))
		local lead = if beat == 2 then "R" else "L"
		perform(st, function(t, motion)
			local load, strike, recover = jab(t, w0, r, 0.08, 0.3)
			local s = if lead == "L" then -1 else 1
			poseAdd(motion, "Fore" .. lead, rot(-35 * load + 95 * strike, 0, s * 8 * strike), 1)
			poseAdd(motion, "ForeLower" .. lead, rot(30 * load - 20 * strike, 0, 0), 1)
			poseAdd(motion, "Paw" .. lead, rot(-10 * load + 25 * strike, 0, 0), 1)
			poseAdd(motion, "Plate" .. lead, CFrame.new(s * 0.15 * strike, 0, -0.25 * strike) * rot(10 * strike, 0, 0), 1)
			poseAdd(motion, "Body", CFrame.new(0, -0.08 * load, 0.15 * load - 0.35 * strike) * rot(-6 * load + 4 * strike, s * (10 * load - 14 * strike), 0), 1)
			poseAdd(motion, "Head", rot(-8 * load - 6 * strike, s * -6 * strike, 0), 1)
			poseAdd(motion, "Hind" .. (if lead == "L" then "R" else "L"), rot(-14 * strike, 0, 0), 1)
			poseAdd(motion, "Tail", rot(10 * strike, s * 12 * load, 0), 1)
			return recover
		end)
	else
		local at = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or origin)
		local right = rightOf(dir)
		addLayer(st, shockPlate(st, at, dir, r - 0.1, c, tu))
		for _, side in { -1, 1 } do
			addLayer(st, pistonLayer(st, FIST, 1.4, at + right * side * 5.8, dir, w0 + 0.04, c, tu - 0.05, 9, "S08FistPiston"))
		end
		slamImpact(st, at, 32, c, 15)
		addLayer(st, dent(st, at, dir, 10, nil, c, tu, "S08FinisherDent"))
		perform(st, function(t, motion)
			local rear = smooth(window(t, w0, r - 0.04)) * (1 - smooth(window(t, r - 0.04, c)))
			local slam = smooth(window(t, r - 0.04, c)) * (1 - smooth(window(t, c + 0.15, tu)))
			poseAdd(motion, "Body", CFrame.new(0, 0.7 * rear - 0.2 * slam, 0.2 * rear - 0.3 * slam) * rot(28 * rear - 12 * slam, 0, 0), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "Fore" .. sd, rot(110 * rear + 30 * slam, 0, (if sd == "L" then -1 else 1) * 10 * rear), 1)
				poseAdd(motion, "ForeLower" .. sd, rot(-40 * rear - 10 * slam, 0, 0), 1)
				poseAdd(motion, "Plate" .. sd, CFrame.new(0, 0.2 * rear, 0) * rot(20 * rear, 0, 0), 1)
				poseAdd(motion, "Hind" .. sd, rot(-25 * rear + 8 * slam, 0, 0), 1)
			end
			poseAdd(motion, "Head", rot(20 * rear - 24 * slam, 0, 0), 1)
			poseAdd(motion, "Tail", rot(-20 * rear + 25 * slam, 0, 0), 1)
		end)
	end
	absorbBurst(st)
end


-- A flat bed of light on the floor that grows along a lane behind a moving front (E's compressed floor, R's struck
-- track). from/to = distances along the lane, as functions of the cast clock; it fades over [fadeAt, endAt].
local function laneBed(st, origin, dir, width, color, alpha, extent, t0, fadeAt, endAt, name)
	local c = construct(st, { { name = "Bed", size = Vector3.new(width, 0.16, 1), cf = CFrame.identity, color = color, material = NEON, glow = color ~= BLUE } }, 1, name)
	local bed = c.parts[1]
	return function(t)
		if t < t0 then
			c:Hide()
			return true
		end
		local a, b = extent(t)
		local len = math.max(0.2, math.abs(b - a))
		local mid = origin + dir * ((a + b) * 0.5) + UP * 0.1
		bed.Size = Vector3.new(width, 0.16, len)
		c:PivotTo(CFrame.lookAt(mid, mid + dir), true)
		c:SetGlow(if color == BLUE then 0 else 1 - window(t, t0, t0 + 0.5)) -- a BLUE bed is a dim marker, never white
		c:SetAlpha(clamp01(alpha + (1 - alpha) * window(t, fadeAt, endAt)))
		stamp(st, name, len)
		if t >= endAt then
			c:Hide()
			return false
		end
		return true
	end
end

-- ── E · Pile-driver wave ──────────────────────────────────────────────────────────────────────────
-- Five round steel rams zigzag down the lane. Each one drops out of the sky on its own beat, accelerating, and slams on the
-- server front: a white-hot impact rim, a dented floor ring, sparks and a short smear of light; it shudders in its dent,
-- then rises and fades while the farther rams are still falling. The lane floor lights behind the front.
local RAM = {}
do
	local function add(t)
		table.insert(RAM, t)
	end
	-- k = 1: a ram 13 across and 22 tall (pivot at the floor centre of its face), a shaft to 38.6, gold collars and rivets.
	add({ name = "Ram", size = Vector3.new(22, 13, 13), cf = CFrame.new(0, 11, 0) * Z90, color = STEEL, material = METAL, shape = CYL })
	add({ name = "BandLow", size = Vector3.new(0.7, 13.4, 13.4), cf = CFrame.new(0, 3.4, 0) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true })
	add({ name = "BandHigh", size = Vector3.new(0.6, 13.4, 13.4), cf = CFrame.new(0, 17.6, 0) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true })
	add({ name = "Cap", size = Vector3.new(0.8, 12.2, 12.2), cf = CFrame.new(0, 22.2, 0) * Z90, color = STEEL_DARK, material = PLASTIC, shape = CYL })
	add({ name = "Face", size = Vector3.new(0.5, 12.4, 12.4), cf = CFrame.new(0, 0.2, 0) * Z90, color = CORE, material = NEON, shape = CYL })
	add({ name = "Shaft", size = Vector3.new(16, 4.4, 4.4), cf = CFrame.new(0, 22.6 + 8, 0) * Z90, color = STEEL, material = METAL, shape = CYL })
	add({ name = "ShaftCore", size = Vector3.new(16.2, 1.6, 1.6), cf = CFrame.new(0, 22.6 + 8.1, -2.1) * Z90, color = BLUE, material = NEON, shape = CYL, glow = true })
	add({ name = "Collar", size = Vector3.new(1.4, 6.6, 6.6), cf = CFrame.new(0, 23.4, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	add({ name = "CollarTop", size = Vector3.new(1.4, 6.6, 6.6), cf = CFrame.new(0, 38.6, 0) * Z90, color = GOLD, material = METAL, shape = CYL })
	for j = 0, 7 do
		local a = j / 8 * math.pi * 2
		add({ name = "Rivet", size = Vector3.new(1.3, 1.3, 1.3), cf = CFrame.new(math.cos(a) * 6.4, 11, math.sin(a) * 6.4), color = GOLD, material = NEON, glow = true, shape = BALL })
	end
end

local function ramLayer(st, k, at, dir, dropAt, slamAt, outAt)
	local c = construct(st, RAM, k, "S08Ram")
	local frame = CFrame.lookAt(at, at + dir)
	local hold = math.min(0.4, math.max(0.2, (outAt - slamAt) * 0.35))
	local fired = false
	return function(t)
		if t < dropAt then
			c:Hide()
			return true
		end
		local y
		if t < slamAt then
			local u = window(t, dropAt, slamAt)
			y = 24 * (1 - u * u) -- falls out of the sky, accelerating
		elseif t < slamAt + hold then
			y = -1 + 0.3 * math.sin((t - slamAt) * 60) * (1 - window(t, slamAt, slamAt + 0.2))
		else
			y = -1 + 20 * easeOut(window(t, slamAt + hold, outAt), 1.6) -- rises back out
		end
		if not fired and t >= slamAt then
			fired = true
			cue("pistonSlam", st, at)
		end
		c:PivotTo(frame * CFrame.Angles(0, (t - dropAt) * 2.5, 0) + UP * y)
		c:SetGlow(if t < slamAt then 0.2 + 0.5 * window(t, dropAt, slamAt) else 1 - window(t, slamAt, slamAt + 0.45))
		local fade = window(t, slamAt + hold + 0.15, outAt)
		c:SetAlpha(fade)
		stamp(st, "ram", (38.6 * k + y) * (1 - fade))
		if t >= outAt then
			c:Hide()
			return false
		end
		return true
	end
end

function Moves.E(st)
	addLayer(st, handCharge(st))
	local fp = partFootprint(st, 1) or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or casterFloor(st)
	local dir = unitFlat(fp.direction or st.direction)
	local length = fp.length or 95
	local width = fp.width or 26
	local w0, r, c, tu = st.windupAt, st.releaseAt, st.contactAt, st.tailUntil
	local sweep = (fp.sweep and fp.sweep.duration) or 0.75
	-- A 26-wide lane: rams 15 across (k 1.15), zigzag 4.9 off the centre line, all inside the lane.
	local k = math.clamp((width / 2 - 5.5) / 6.7 * 1.1, 0.9, 1.25) -- rams ~16.5 across in a 26 lane (lead review: +10%)
	local radius = 6.7 * k
	local zig = math.max(0, width / 2 - radius - 0.6)
	local right = rightOf(dir)
	local slams = {}
	for i = 1, 5 do
		local at = origin + dir * (length * (i - 0.5) / 5) + right * (if i % 2 == 0 then zig else -zig)
		local slamAt = c + sweep * (i - 1) / 5 + 0.02
		slams[i] = slamAt
		-- The strike mark: a white ring on the floor from release until its ram lands.
		local mark = construct(st, {
			{ name = "Ring", size = Vector3.new(0.14, radius * 2, radius * 2), cf = Z90, color = CORE, material = NEON, shape = CYL, alpha = 0.55 },
			{ name = "Hole", size = Vector3.new(0.16, radius * 1.6, radius * 1.6), cf = CFrame.new(0, 0.02, 0) * Z90, color = NAVY, material = PLASTIC, shape = CYL, alpha = 0.6 },
		}, 1, "S08RamMark")
		addLayer(st, function(t)
			if t < r or t >= slamAt then
				mark:Hide()
				return t < slamAt
			end
			mark:PivotTo(CFrame.new(at + UP * 0.1))
			mark:SetAlpha(0.35 * (1 - window(t, r, slamAt)))
			stamp(st, "ramMark", 1)
			return true
		end)
		addLayer(st, ramLayer(st, k, at, dir, slamAt - 0.55, slamAt, math.min(tu - 0.05, slamAt + 1.1)))
		-- Impact: white-hot rim, a dented floor ring, sparks, a short smear of light over the ram.
		addLayer(st, shockDisc(st, at, radius * 0.8, radius + 0.4, slamAt, slamAt + 0.3, CORE, 0.7))
		addLayer(st, shockDisc(st, at, 1.5, math.min(12, width / 2 - zig - 0.3), slamAt, slamAt + 0.45, BLUE, 0.5)) -- inside the lane
		addLayer(st, impactStar(st, at + UP * 4, if full(st) then 13 else 16, slamAt, 0.22))
		addLayer(st, dent(st, at, dir, radius * 2 - 0.6, nil, slamAt, tu, "S08RamDent"))
		-- A palette-dark dust ring rolls out low around each slam (a mesh, so Reduced Effects keeps it when the emitter cap
		-- drops the slam particles); it stays inside the lane.
		local dust = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = NAVY, outline = false, size = Vector3.new(radius * 1.6, 2, radius * 1.6), cframe = CFrame.new(0, -4096, 0) })
		local dustMax = math.max(radius, width / 2 - zig - 0.3)
		addLayer(st, function(t)
			if not dust then
				return false
			end
			if t < slamAt then
				dust:SetTransparency(1)
				return true
			end
			local q = window(t, slamAt, slamAt + 0.7)
			local rr = radius * 0.8 + (dustMax - radius * 0.8) * easeOut(q, 2)
			dust:SetSize(Vector3.new(2 * rr, 4.5 * (1 - 0.5 * q), 2 * rr))
			dust:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * 1.5, 0))
			dust:SetTransparency(clamp01(0.25 + 0.75 * q))
			stamp(st, "dustRing", rr * (1 - q))
			if q >= 1 then
				free(st, dust)
				return false
			end
			return true
		end)
		local dome = mesh(st, "DomeSmooth", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(8, 3.8, 8), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not dome then
				return false
			end
			if t < slamAt then
				dome:SetTransparency(1)
				return true
			end
			local q = window(t, slamAt, slamAt + 0.5)
			local rr = radius * (0.6 + 0.4 * easeOut(q, 2.4)) + 0.3
			dome:SetSize(Vector3.new(2 * rr, 2 * rr * 0.47, 2 * rr))
			dome:PivotTo(CFrame.new(at))
			dome:SetTransparency(clamp01(0.3 + 0.7 * q))
			stamp(st, "slamDome", rr * (1 - q))
			if q >= 1 then
				free(st, dome)
				return false
			end
			return true
		end)
		local smear = construct(st, { { name = "Smear", size = Vector3.new(1, radius * 1.9, radius * 1.9), cf = Z90, color = PALE, material = NEON, shape = CYL } }, 1, "S08SlamSmear")
		local smearPart = smear.parts[1]
		addLayer(st, function(t)
			if t < slamAt - 0.08 then
				smear:Hide()
				return true
			end
			local q = window(t, slamAt, slamAt + 0.3)
			local h = 30 * k * (1 - 0.6 * q)
			smearPart.Size = Vector3.new(h, radius * 1.9, radius * 1.9)
			smear:PivotTo(CFrame.new(at + UP * (h * 0.5)), true)
			smear:SetAlpha(0.55 + 0.45 * q)
			stamp(st, "slamSmear", h * (1 - q))
			if q >= 1 then
				smear:Hide()
				return false
			end
			return true
		end)
		addLayer(st, function(t)
			if t < slamAt then
				return true
			end
			speciesBurst(st, "PistonSlam", { at = cameraFacing(at), size = 30, lifetime = 0.8 })
			if i % 2 == 1 then
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(at + UP * 5), size = 34, lifetime = 1.1, color = STEAMTINT })
			end
			if i == 3 then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(at + UP * 0.5), size = 30, lifetime = 0.9, color = TINT })
			end
			return false
		end)
	end
	-- The lane floor brightens where the front has compressed it. (A lane-sized Neon marker bloomed and graded the whole frame.)
	addLayer(st, laneBed(st, origin, dir, width * 0.9, PALE, 0.35, function(t)
		return 0, length * math.min(1, window(t, c, c + sweep)) * 0.98
	end, c, slams[5] + 0.3, tu, "S08ForceBed"))
	-- A wall of compressed force rides the server front.
	local wave = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(width * 0.92, 16, 6), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if not wave then
			return false
		end
		if t < c then
			wave:SetTransparency(1)
			return true
		end
		local u = window(t, c, c + sweep)
		local fade = window(t, c + sweep, c + sweep + 0.3)
		local pos = origin + dir * math.max(0, length * math.min(1, u) * 0.97 - 8) -- the pivot is the curve centre, ~8 behind the crest
		wave:SetSize(Vector3.new(width * 0.92, 16 * (1 - 0.6 * fade), 6))
		wave:PivotTo(CFrame.lookAt(pos, pos + dir))
		wave:SetTransparency(clamp01(0.25 + 0.75 * fade))
		stamp(st, "forceFront", 16 * (1 - fade))
		if fade >= 1 then
			free(st, wave)
			return false
		end
		return true
	end)
	addLayer(st, function(t)
		if t >= r then
			cue("pistonsCocked", st, origin)
			return false
		end
		return true
	end)
	perform(st, function(t, motion)
		local rear = smooth(window(t, w0, r))
		local hold = 1 - smooth(window(t, slams[5] + 0.1, tu))
		local pound = 0
		for i, at in slams do
			local dp = t - at
			if dp > -0.08 and dp < 0.15 then
				pound = math.max(pound, if dp < 0 then 1 + dp / 0.08 else 1 - dp / 0.15)
			end
		end
		local up = rear * hold
		poseAdd(motion, "Body", CFrame.new(0, 0.9 * up - 0.15 * pound, 0.35 * up) * rot(34 * up - 10 * pound, 0, 0), 1)
		poseAdd(motion, "Head", rot(18 * up - 16 * pound, 0, 0), 1)
		for idx, sd in { "L", "R" } do
			local mine = 0
			for i, at in slams do
				if (i % 2 == 1) == (idx == 1) then
					local dp = t - at
					if dp > -0.08 and dp < 0.15 then
						mine = math.max(mine, if dp < 0 then 1 + dp / 0.08 else 1 - dp / 0.15)
					end
				end
			end
			poseAdd(motion, "Fore" .. sd, rot(130 * up - 70 * mine, 0, (if sd == "L" then -1 else 1) * 12 * up), 1)
			poseAdd(motion, "ForeLower" .. sd, rot(-30 * up + 20 * mine, 0, 0), 1)
			poseAdd(motion, "Plate" .. sd, CFrame.new(0, 0.25 * up, -0.1 * mine) * rot(25 * up, 0, 0), 1)
			poseAdd(motion, "Hind" .. sd, rot(-32 * up, 0, 0), 1)
			poseAdd(motion, "HindLower" .. sd, rot(24 * up, 0, 0), 1)
		end
		poseAdd(motion, "Tail", rot(-28 * up + 10 * pound, 0, 0), 1)
	end)
	absorbBurst(st)
end

-- ── F · Catch and set ─────────────────────────────────────────────────────────────────────────────
-- Two riveted armour plates swing open beside the caster through the wind-up and clap shut on nothing at release: a
-- white caught shock trembles between them and charges in three tiers through the 0.6 s guard (the plates are the guard
-- construct between the caster and the threat). At contact the plates spring apart and the stored hit erupts under the
-- disc: a 16-tall burst column with a white core and a rim of rivets popping out of the floor.
function Moves.F(st)
	addLayer(st, handCharge(st))
	local fp = partFootprint(st, 1) or {}
	local base = typeof(fp.origin) == "Vector3" and fp.origin or casterFloor(st)
	local radius = fp.radius or 16
	local dir = st.direction
	local right = rightOf(dir)
	local w0, r, c, tu = st.windupAt, st.releaseAt, st.contactAt, st.tailUntil
	local plates = {}
	for _, side in { -1, 1 } do
		local p = construct(st, PLATE, 1, "S08CatchPlate")
		plates[side] = p
		local hinge = base + dir * 3.2 + right * side * 8.6 -- closed, the inner edges leave a 2.8-stud slit for the caught shock
		addLayer(st, function(t)
			if t < w0 + 0.03 then
				p:Hide()
				return true
			end
			local open
			if t < r - 0.05 then
				open = easeOut(window(t, w0 + 0.03, w0 + 0.3), 2)
			elseif t < r then
				open = 1 - window(t, r - 0.05, r) ^ 2
			elseif t < c then
				open = 0.02 * math.sin(t * 70)
			else
				open = 1.4 * easeOut(window(t, c, c + 0.25), 2)
			end
			local frame = CFrame.lookAt(hinge, hinge + dir) * CFrame.Angles(0, -side * rad(80) * open, 0) * CFrame.new(-side * 3.7, 0, 0)
			p:PivotTo(frame)
			local tier = if t < r then 0.15 elseif t < c then 0.35 + 0.65 * math.floor(window(t, r, c) * 3 + 0.001) / 3 else 1 - window(t, c, c + 0.4)
			p:SetGlow(tier)
			p:SetAlpha(window(t, c + 0.2, c + 0.55))
			stamp(st, "catchPlates", 1)
			if t >= c + 0.55 then
				p:Hide()
				return false
			end
			return true
		end)
	end
	local shockAt = base + dir * 3.2 + UP * 4.6
	-- The caught shock: a white star trembling between the closed plates, charging in three tiers.
	local star = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(5, 4.7, 0.6), cframe = CFrame.new(0, -4096, 0) })
	local tiers = 0
	addLayer(st, function(t)
		if not star then
			return false
		end
		if t < r then
			star:SetTransparency(1)
			return true
		end
		if t >= c then
			free(st, star)
			return false
		end
		local u = window(t, r, c)
		local n = math.floor(u * 3 + 0.001)
		if n > tiers then
			tiers = n
			burst(st, "Energy", "RingPulse", { at = CFrame.new(shockAt), size = 6 + 3 * n, lifetime = 0.3, color = TINT })
			cue("chargeTier" .. n, st, shockAt)
		end
		local s = 6.5 + 2.2 * n + 0.8 * math.sin(t * 90)
		star:SetSize(Vector3.new(s, s * 0.93, 0.6))
		star:PivotTo(cameraFacing(shockAt) * CFrame.Angles(0, 0, rad(t * 400 % 360)))
		star:SetTransparency(0.05)
		stamp(st, "caughtShock", s)
		return true
	end)
	addLayer(st, function(t)
		if t < r then
			return true
		end
		burst(st, "Energy", "Starburst", { at = CFrame.new(shockAt), size = 12, lifetime = 0.25, color = TINT })
		burst(st, "Energy", "ChargeOrb", { at = CFrame.new(shockAt), size = 9, loopFor = c - r, color = TINT })
		cue("plateClap", st, shockAt)
		return false
	end)
	-- The stored hit: burst column under the disc, rivets out of the rim.
	local col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = BLUE, outline = false, size = Vector3.new(9, 1, 9), cframe = CFrame.new(0, -4096, 0) })
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.8, 1, 1.8), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if t < c then
			if col then
				col:SetTransparency(1)
			end
			if core then
				core:SetTransparency(1)
			end
			return true
		end
		local rise = easeOut(window(t, c, c + 0.1), 2)
		local k = window(t, c + 0.15, c + 0.75)
		local h = 16.5 * rise
		if col then
			col:SetSize(Vector3.new(9 * (1 - 0.5 * k), math.max(0.2, h), 9 * (1 - 0.5 * k)))
			col:PivotTo(CFrame.new(base) * CFrame.Angles(0, t * 6, 0))
			col:SetTransparency(clamp01(0.42 + 0.58 * k))
		end
		if core then
			core:SetSize(Vector3.new(1.8 * (1 - 0.6 * k), math.max(0.2, h + 1), 1.8 * (1 - 0.6 * k)))
			core:PivotTo(CFrame.new(base + dir * 0.3))
			core:SetTransparency(clamp01(0.08 + 0.92 * k))
		end
		stamp(st, "burstColumn", h * (1 - k))
		if k >= 1 then
			free(st, col)
			free(st, core)
			return false
		end
		return true
	end)
	slamImpact(st, base, 34, c, radius * 0.6)
	addLayer(st, shockDisc(st, base, 2, radius * 0.97, c, c + 0.5, PALE, 0.6))
	local count = if full(st) then 16 else 8
	for i = 1, count do
		local a = (i - 0.5) / count * TAU
		local outward = dir * math.cos(a) + right * math.sin(a)
		local at = base + outward * (radius * 0.86)
		local rv = construct(st, RIVET, 1.6, "S08RimRivet")
		addLayer(st, function(t)
			if t < r then
				rv:Hide()
				return true
			end
			if t < c then
				-- Set at the clap: the rivet rim marks the disc and rises a tier with each charge step.
				local tier = math.floor(window(t, r, c) * 3 + 0.001)
				rv:PivotTo(CFrame.new(at + UP * (-1.2 + 0.3 * tier + 0.08 * math.sin(t * 50 + i))) * CFrame.Angles(0, a, 0))
				rv:SetGlow(0.3 + 0.2 * tier)
				rv:SetAlpha(0)
				stamp(st, "rimRivetsSet", 1)
				return true
			end
			local u = t - c
			local pop = easeOut(window(t, c, c + 0.08), 2)
			local fly = math.max(0, u - 0.15)
			local pos = at + outward * (fly * 10) + UP * (-0.3 + 1.4 * pop + 9 * fly - 16 * fly * fly)
			rv:PivotTo(CFrame.new(pos) * CFrame.Angles(fly * 9, a, 0))
			rv:SetGlow(1 - window(t, c, c + 0.6))
			local k = window(t, c + 0.45, c + 0.8)
			rv:SetAlpha(k)
			stamp(st, "rimRivets", 1 - k)
			if k >= 1 then
				rv:Hide()
				return false
			end
			return true
		end)
	end
	addLayer(st, dent(st, base + dir * 0.01, dir, radius * 1.15, nil, c, tu, "S08CatchPrint"))
	perform(st, function(t, motion)
		local open = smooth(window(t, w0, r - 0.05)) * (1 - smooth(window(t, r - 0.05, r)))
		local guard = smooth(window(t, r - 0.05, r)) * (1 - smooth(window(t, c - 0.02, c + 0.05)))
		local set = smooth(window(t, c - 0.02, c + 0.08)) * (1 - smooth(window(t, c + 0.3, tu)))
		local shake = math.sin(t * 80) * guard
		poseAdd(motion, "Body", CFrame.new(0, -0.3 * guard + 0.6 * set, 0.1 * guard) * rot(-6 * guard + 12 * set, 0, 1.5 * shake), 1)
		poseAdd(motion, "Head", rot(-18 * guard + 22 * set, 0, 0), 1)
		for _, sd in { "L", "R" } do
			local s = if sd == "L" then -1 else 1
			poseAdd(motion, "Fore" .. sd, rot(40 * open + 70 * guard + 20 * set, s * -10 * guard, s * (45 * open - 25 * guard + 40 * set)), 1)
			poseAdd(motion, "ForeLower" .. sd, rot(-20 * guard, 0, 0), 1)
			poseAdd(motion, "Plate" .. sd, CFrame.new(s * 0.3 * open, 0, -0.2 * guard) * rot(0, s * (25 * open - 20 * guard), 0), 1)
			poseAdd(motion, "Hind" .. sd, rot(10 * guard - 15 * set, 0, 0), 1)
		end
		poseAdd(motion, "Tail", rot(-10 * guard + 30 * set, 0, 0), 1)
	end)
	absorbBurst(st)
end

-- ── R · Reverse peen ──────────────────────────────────────────────────────────────────────────────
-- A ball-peen head of light strikes six times, walking from the far end of the lane back to the caster on the server's
-- reversed front: each strike punches a crater and peels its riveted floor plates up 17 tall with sparks. When the last
-- dent lands, the whole lane is yanked toward the caster: drag streaks race in and the standing plates slam flat.
function Moves.R(st)
	addLayer(st, handCharge(st))
	local fpRev = partFootprint(st, 1) or {}
	local fpPull = partFootprint(st, 2) or fpRev
	local dir = st.direction
	local right = rightOf(dir)
	local origin = typeof(fpPull.origin) == "Vector3" and fpPull.origin or casterFloor(st)
	local length = fpPull.length or 70
	local w0, r, c, tu = st.windupAt, st.releaseAt, st.contactAt, st.tailUntil
	local sweep = (fpRev.sweep and fpRev.sweep.duration) or 0.7
	local pullAt = partAt(st, 2)
	local cam = camLook()
	local n = 6
	for i = 1, n do
		local d = length * (1 - (i - 0.5) / n)
		local at = origin + dir * d + right * (if i % 2 == 0 then 1.5 else -1.5)
		local hitAt = c + sweep * (i - 0.5) / n
		-- A ghost ball-peen hammer: raised over its mark from release (head beyond the mark, away from the caster), it swings
		-- down onto the spot at its strike, then fades. Translucent energy, so it never blocks the caster.
		local hammer = construct(st, {
			{ name = "Head", size = Vector3.new(4.9, 16.5, 9.7), cf = CFrame.new(0, 2.6, 0), color = PALE, material = NEON, alpha = 0.4, glow = true, kit = "Hammer", pivot = true },
			{ name = "HeadCore", size = Vector3.new(2.2, 2.2, 8.4), cf = CFrame.new(0, 2.6, 0), color = CORE, material = NEON, alpha = 0.2, kit = "BeamCylinder" },
			{ name = "BandA", size = Vector3.new(4.9, 4.9, 0.6), cf = CFrame.new(0, 2.6, -2.2), color = GOLD, material = NEON },
			{ name = "BandB", size = Vector3.new(4.9, 4.9, 0.6), cf = CFrame.new(0, 2.6, 2.2), color = GOLD, material = NEON },
			{ name = "Grip", size = Vector3.new(4, 1.9, 1.9), cf = CFrame.new(0, 2.6 + 12, 0) * Z90, color = GOLD, material = NEON, shape = CYL, alpha = 0.3 },
			{ name = "RivetA", size = Vector3.new(0.9, 0.9, 0.9), cf = CFrame.new(2.3, 2.6, -1.2), color = GOLD_LIGHT, material = NEON, shape = BALL },
			{ name = "RivetB", size = Vector3.new(0.9, 0.9, 0.9), cf = CFrame.new(-2.3, 2.6, -1.2), color = GOLD_LIGHT, material = NEON, shape = BALL },
			{ name = "RivetC", size = Vector3.new(0.9, 0.9, 0.9), cf = CFrame.new(2.3, 2.6, 1.2), color = GOLD_LIGHT, material = NEON, shape = BALL },
			{ name = "RivetD", size = Vector3.new(0.9, 0.9, 0.9), cf = CFrame.new(-2.3, 2.6, 1.2), color = GOLD_LIGHT, material = NEON, shape = BALL },
			{ name = "Wedge", size = Vector3.new(1.6, 1.6, 1.6), cf = CFrame.new(0, 5, 0), color = GOLD, material = NEON, shape = BALL },
		}, 2.0, "S08GhostHammer")
		-- The strike mark, lit on the floor from release until its dent lands.
		local mark = construct(st, {
			{ name = "Ring", size = Vector3.new(0.14, 7.5, 7.5), cf = Z90, color = GOLD, material = NEON, shape = CYL, alpha = 0.3 },
			{ name = "BarA", size = Vector3.new(7, 0.16, 0.6), cf = CFrame.new(0, 0.05, 0), color = CORE, material = NEON },
			{ name = "BarB", size = Vector3.new(0.6, 0.16, 7), cf = CFrame.new(0, 0.05, 0), color = CORE, material = NEON },
			{ name = "Dot", size = Vector3.new(1.4, 0.4, 1.4), cf = CFrame.new(0, 0.1, 0), color = GOLD_LIGHT, material = NEON },
			{ name = "Inner", size = Vector3.new(0.12, 4, 4), cf = Z90, color = PALE, material = NEON, shape = CYL, alpha = 0.4 },
		}, 1, "S08PeenMark")
		addLayer(st, function(t)
			if t < r or t >= hitAt then
				mark:Hide()
				return t < hitAt
			end
			mark:PivotTo(CFrame.lookAt(at + UP * 0.12, at + UP * 0.12 + dir) * CFrame.Angles(0, t * 4, 0))
			mark:SetAlpha(0.2 * (1 - window(t, r, hitAt)))
			stamp(st, "peenMark", 1)
			return true
		end)
		addLayer(st, function(t)
			if t < r then
				hammer:Hide()
				return true
			end
			-- Raised 80 deg (head beyond the mark) from release, swung down onto the mark at its strike, then gone.
			local swing = window(t, hitAt - 0.2, hitAt)
			local angle = 80 * (1 - swing * swing) + 2 * math.sin(t * 7 + i) * (1 - swing)
			local k = window(t, hitAt + 0.04, hitAt + 0.26)
			local grip = CFrame.new(0, (2.6 + 14) * 2.0, 0)
			local base = CFrame.lookAt(at, at + dir) -- local -Z points away from the caster: the raised head hangs beyond its mark
			hammer:PivotTo(base * grip * CFrame.Angles(rad(angle), 0, 0) * grip:Inverse())
			hammer:SetGlow(if t < hitAt then 0.3 * swing else 1 - k)
			hammer:SetAlpha(k)
			stamp(st, "ghostHammer", 1 - k)
			if k >= 1 then
				hammer:Hide()
				return false
			end
			return true
		end)
		-- Crater rim and dent.
		local rim = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = STEEL, outline = false, size = Vector3.new(15, 3.4, 14.5), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not rim then
				return false
			end
			if t < hitAt then
				rim:SetTransparency(1)
				return true
			end
			local k = window(t, hitAt, tu)
			rim:PivotTo(CFrame.new(at + UP * (-0.6 + 0.6 * easeOut(window(t, hitAt, hitAt + 0.08), 2))))
			rim:SetTransparency(clamp01((k - 0.7) / 0.3))
			stamp(st, "craterRim", 1 - k)
			return k < 1
		end)
		addLayer(st, dent(st, at, dir, 11.5, nil, hitAt, tu, "S08PeenDent"))
		-- Peeled floor plates around the crater (skipping any that would stand in the camera-to-caster cone).
		for q = 0, 3 do
			local a = rad(45 + 90 * q)
			local outward = dir * math.cos(a) + right * math.sin(a)
			local foot = at + outward * 4.0
			local toCaster = flat(foot - origin)
			local inCone = d < 20 and outward:Dot(-cam) > 0.3 or (toCaster.Magnitude < 7)
			-- Plates in the camera-to-caster cone are drawn as translucent ghosts (never opaque there).
			if full(st) or q % 2 == 0 then
				local pl = construct(st, PEEL, 1.6, "S08PeelPlate")
				local frame = CFrame.lookAt(foot, foot + outward)
				addLayer(st, function(t)
					if t < hitAt then
						pl:Hide()
						return true
					end
					local rise = easeOut(window(t, hitAt, hitAt + 0.09), 2.5)
					-- Lean outward 22 deg as it peels; the pull drags it toward the caster as it folds outward and sinks
					-- (it never tips toward the camera).
					local slamFlat = smooth(window(t, pullAt, pullAt + 0.2))
					local sink = window(t, pullAt + 0.05, math.min(tu, pullAt + 0.45))
					local lean = -22 * rise - 38 * slamFlat
					local drag = frame:VectorToObjectSpace(-dir * 3 * slamFlat)
					pl:PivotTo(frame * CFrame.new(drag.X, -27.2 * (1 - rise) - 27.2 * sink, drag.Z) * CFrame.Angles(rad(lean), 0, 0))
					pl:SetGlow(1 - window(t, hitAt, hitAt + 0.4))
					pl:SetAlpha(math.max(if inCone then 0.62 else 0, window(t, tu - 0.3, tu)))
					stamp(st, "peelPlates", 27.2 * rise * (1 - sink))
					if t >= tu or sink >= 1 then
						pl:Hide()
						return false
					end
					return true
				end)
			end
		end
		addLayer(st, function(t)
			if t < hitAt then
				return true
			end
			-- Emitter budget (24 per cast): the species spark pop on every strike, dust on every other one.
			speciesBurst(st, "RivetPop", { at = cameraFacing(at), size = 22, lifetime = 0.6, color = GOLDTINT })
			if i % 2 == 1 then
				burst(st, "Impact", "DustColumn", { at = CFrame.new(at + UP * 2), size = 16, lifetime = 0.8, color = TINT })
			end
			cue("peenStrike", st, at)
			return false
		end)
		addLayer(st, shockDisc(st, at, 1, 8, hitAt, hitAt + 0.3, PALE, 0.4))
		addLayer(st, impactStar(st, at + UP * 5, 17, hitAt, 0.24)) -- the newest strike carries the brightest flash
		-- The swing's arc: a pale crescent traced by the hammer head through its last 0.2 s, fading after the hit.
		local arc = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(24, 0.8, 10.5), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not arc then
				return false
			end
			if t < hitAt - 0.12 then
				arc:SetTransparency(1)
				return true
			end
			local q = window(t, hitAt, hitAt + 0.3)
			arc:PivotTo(CFrame.lookAt(at + UP * 16, at + UP * 16 + dir) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(0, math.pi, 0))
			arc:SetTransparency(clamp01(0.35 + 0.65 * q))
			stamp(st, "swingArc", 1 - q)
			if q >= 1 then
				free(st, arc)
				return false
			end
			return true
		end)
		-- A dome of struck air pops over the fresh crater and thins (inside the lane: 7 + 1.5 < 10).
		local dome = mesh(st, "DomeSmooth", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(6, 2.8, 6), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not dome then
				return false
			end
			if t < hitAt then
				dome:SetTransparency(1)
				return true
			end
			local q = window(t, hitAt, hitAt + 0.45)
			local rr = 3 + 5 * easeOut(q, 2.4)
			dome:SetSize(Vector3.new(2 * rr, 2 * rr * 0.47, 2 * rr))
			dome:PivotTo(CFrame.new(at))
			dome:SetTransparency(clamp01(0.3 + 0.7 * q))
			stamp(st, "strikeDome", rr * (1 - q))
			if q >= 1 then
				free(st, dome)
				return false
			end
			return true
		end)
	end
	-- The struck front: a wall of shocked air rolls back toward the caster with the strikes (12 tall, lane wide), and
	-- thins out before it reaches the caster so the camera-to-caster line stays clear.
	local front = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new((fpPull.width or 20) * 0.9, 12, 5), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if not front then
			return false
		end
		if t < c then
			front:SetTransparency(1)
			return true
		end
		local u = window(t, c, c + sweep)
		local d = length * (1 - u)
		local fade = math.max(window(t, c + sweep * 0.8, c + sweep), 1 - clamp01((d - 6) / 10))
		local pos = origin + dir * math.max(0, d + 7) -- the pivot is the curve centre, behind the crest (which faces the caster)
		front:SetSize(Vector3.new((fpPull.width or 20) * 0.9, 12 * (1 - 0.5 * fade), 5))
		front:PivotTo(CFrame.lookAt(pos, pos - dir))
		front:SetTransparency(clamp01(0.25 + 0.75 * fade))
		stamp(st, "struckFront", 12 * (1 - fade))
		if t >= c + sweep then
			free(st, front)
			return false
		end
		return true
	end)
	-- The struck track: a seam of light that follows the peen from the far end back toward the caster.
	addLayer(st, laneBed(st, origin, dir, 10, PALE, 0.35, function(t)
		local front = length * (1 - math.min(1, window(t, c, c + sweep)))
		return front, length * 0.97
	end, c, pullAt, pullAt + 0.5, "S08StruckTrack"))
	-- The pull: drag streaks race along the lane toward the caster.
	for j = 1, (if full(st) then 5 else 3) do
		local lane = (j - 0.5) / (if full(st) then 5 else 3) - 0.5
		local h = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(5, 2.6, 15), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not h then
				return false
			end
			if t < pullAt then
				h:SetTransparency(1)
				return true
			end
			local u = window(t, pullAt, pullAt + 0.4)
			local d = length * (0.85 - 0.7 * easeOut(u, 1.6))
			local pos = origin + dir * d + right * (lane * (fpPull.width or 20) * 0.8) + UP * 1
			h:PivotTo(CFrame.lookAt(pos, pos - dir))
			h:SetTransparency(clamp01(0.15 + 0.85 * u ^ 2))
			stamp(st, "pullStreaks", 1 - u)
			if u >= 1 then
				free(st, h)
				return false
			end
			return true
		end)
	end
	addLayer(st, function(t)
		if t < pullAt then
			return true
		end
		for j = 1, 3 do
			burst(st, "Impact", "SkidDust", { at = CFrame.new(origin + dir * (length * j / 4) + UP * 0.5), size = 16, lifetime = 0.6, color = TINT, velocity = -dir * 18 })
		end
		cue("peenPull", st, origin)
		return false
	end)
	perform(st, function(t, motion)
		local reach = smooth(window(t, w0, r))
		local rake = smooth(window(t, c, pullAt))
		local yank = smooth(window(t, pullAt - 0.05, pullAt + 0.12)) * (1 - smooth(window(t, pullAt + 0.3, tu)))
		local strike = 0
		for i = 1, n do
			local hitAt = c + sweep * (i - 0.5) / n
			local dp = t - hitAt
			if dp > -0.05 and dp < 0.1 then
				strike = math.max(strike, if dp < 0 then 1 + dp / 0.05 else 1 - dp / 0.1)
			end
		end
		local out = reach * (1 - rake) * (1 - yank)
		poseAdd(motion, "ForeR", rot(100 * out + 40 * rake * (1 - yank) - 30 * yank - 12 * strike, 0, 6 * out), 1)
		poseAdd(motion, "ForeLowerR", rot(-30 * out + 10 * strike, 0, 0), 1)
		poseAdd(motion, "PawR", rot(-25 * reach * (1 - yank) + 15 * strike, 0, 0), 1)
		poseAdd(motion, "PlateR", CFrame.new(0.2 * out, 0, -0.3 * out) * rot(15 * out, 0, 0), 1)
		poseAdd(motion, "ForeL", rot(-15 * reach + 20 * yank, 0, -8 * reach), 1)
		poseAdd(motion, "Body", CFrame.new(0, -0.15 * reach, -0.3 * out + 0.35 * yank) * rot(-8 * out + 10 * yank, -10 * out, -4 * reach), 1)
		poseAdd(motion, "Head", rot(-10 * out + 12 * yank, -8 * out, 0), 1)
		poseAdd(motion, "HindL", rot(18 * yank, 0, 0), 1)
		poseAdd(motion, "HindR", rot(18 * yank, 0, 0), 1)
		poseAdd(motion, "Tail", rot(15 * yank - 8 * strike, 10 * out, 0), 1)
	end)
	absorbBurst(st)
end

-- ── Q · Pressure vessel ───────────────────────────────────────────────────────────────────────────
-- The badger hunches; its armour swells into a riveted boiler shell around it, seams going blue to white, steam hissing
-- from the rivets. At contact the plates blow off outward as spinning slabs, a ring of 40 rivets fires flat across the
-- field on the server front, and the pressure column blows 52 tall into the sky under a steam cap. Steam fills the disc
-- 30 tall with the second part and clears to show the hammered floor.
local SHELL_N = 8

function Moves.Q(st)
	addLayer(st, handCharge(st))
	local fp = partFootprint(st, 1) or {}
	local base = typeof(fp.origin) == "Vector3" and fp.origin or casterFloor(st)
	local radius = fp.radius or 30
	local dir = st.direction
	local right = rightOf(dir)
	local w0, r, c, tu = st.windupAt, st.releaseAt, st.contactAt, st.tailUntil
	local steamAt = partAt(st, 2)
	local sweep = (fp.sweep and fp.sweep.duration) or 0.35
	local cam = camLook()
	local vent = base + dir * 5 -- the pressure column blows just ahead of the caster, so the camera keeps the caster in front of it
	-- The boiler shell: eight plates leaning in over the caster; the ones in the camera's cone appear only to blow off.
	for i = 1, SHELL_N do
		local a = (i - 0.5) / SHELL_N * TAU
		local outward = dir * math.cos(a) + right * math.sin(a)
		local camSide = outward:Dot(-cam) > 0.3
		local p = construct(st, PLATE, 1.0, "S08ShellPlate")
		local spin = (hash(i * 3.3) - 0.5) * 14
		local vUp = 30 + 12 * hash(i * 1.9)
		local vOut = 20 + 8 * hash(i * 2.7)
		addLayer(st, function(t)
			if camSide then
				-- The plates on the camera side are never drawn: the camera-to-caster line stays clear and nothing blows
				-- into the lens.
				p:Hide()
				return false
			end
			if t < w0 + 0.05 then
				p:Hide()
				return true
			end
			if t < c then
				local swell = easeOut(window(t, w0 + 0.05, r), 1.8)
				local trem = math.sin(t * (40 + 30 * swell)) * 0.25 * swell
				local radiusNow = 4.2 + 2.4 * swell + trem
				local pos = base + outward * radiusNow
				local frame = CFrame.lookAt(pos, pos + outward) * CFrame.Angles(rad(18 + 6 * swell), 0, 0)
				p:SetScale(1.0 + 0.2 * swell)
				p:PivotTo(frame)
				p:SetGlow(0.1 + 0.9 * window(t, w0 + 0.3, c))
				p:SetAlpha(0)
				stamp(st, "boilerShell", swell)
				return true
			end
			local u = t - c
			local pos = base + outward * (6.6 + vOut * u) + UP * (vUp * u - 30 * u * u)
			p:PivotTo(CFrame.lookAt(pos, pos + outward) * CFrame.Angles(rad(-24) + spin * u, spin * 0.3 * u, 0))
			p:SetGlow(0.55 * (1 - window(t, c, c + 0.5)))
			local k = window(t, c + 0.9, c + 1.4)
			p:SetAlpha(k)
			stamp(st, "plateSlabs", 1 - k)
			if k >= 1 then
				p:Hide()
				return false
			end
			return true
		end)
	end
	-- Steam jets hiss from the rivets late in the wind-up (the SteamBlast bake's jets), and the blow lands at contact.
	addLayer(st, function(t)
		if t < c - 0.3 then
			return true
		end
		speciesBurst(st, "SteamBlast", { at = cameraFacing(base), size = 56, lifetime = 1.8, color = STEAMTINT }) -- the t03 cell is 56 studs
		cue("steamHiss", st, base)
		return false
	end)
	addLayer(st, function(t)
		if t < r then
			return true
		end
		burst(st, "Energy", "ChargeOrb", { at = CFrame.new(base + UP * 5), size = 12, loopFor = math.max(0.1, c - r), color = TINT })
		return false
	end)
	-- The ring of 40 rivets, flat across the field on the front.
	local count = if full(st) then 40 else 30
	for i = 1, count do
		local a = (i - 0.5) / count * TAU
		local outward = dir * math.cos(a) + right * math.sin(a)
		local rv = construct(st, FLYRIVET, 1.35, "S08RingRivet")
		local popped = false
		addLayer(st, function(t)
			if t < r then
				rv:Hide()
				return true
			end
			if t < c then
				-- Loaded in the vessel's seams at the blow-off, glowing, a beat before they fire.
				local pos0 = base + outward * 3 + UP * 2.6
				rv:PivotTo(CFrame.lookAt(pos0, pos0 + outward))
				rv:SetGlow(1)
				rv:SetAlpha(0)
				return true
			end
			local u = window(t, c, c + sweep)
			local d = 3 + (radius * 0.95 - 3) * u
			local pos = base + outward * d + UP * 2.6
			if u < 1 then
				rv:PivotTo(CFrame.lookAt(pos, pos + outward))
				rv:SetGlow(0.8)
				rv:SetAlpha(0)
				stamp(st, "rivetRing", 1)
				return true
			end
			if not popped then
				popped = true
				if i % 4 == 1 then
					speciesBurst(st, "RivetPop", { at = cameraFacing(base + outward * radius * 0.95), size = 16, lifetime = 0.6, color = GOLDTINT })
				end
			end
			local k = window(t, c + sweep, c + sweep + 0.4)
			rv:PivotTo(CFrame.lookAt(pos - UP * 1.5 * k, pos - UP * 1.5 * k + outward))
			rv:SetGlow(1 - k)
			rv:SetAlpha(k)
			if k >= 1 then
				rv:Hide()
				return false
			end
			return true
		end)
	end
	addLayer(st, shockDisc(st, base, 3, radius, c, c + sweep + 0.15, PALE, 0.8))
	addLayer(st, shockDisc(st, base, 2, radius * 0.8, steamAt, steamAt + 0.5, BLUE, 0.6))
	-- The pressure column, 52 tall, with a white core and a steam cap.
	local col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = BLUE, outline = false, size = Vector3.new(10, 1, 10), cframe = CFrame.new(0, -4096, 0) })
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.4, 1, 2.4), cframe = CFrame.new(0, -4096, 0) })
	local cap = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = STEAM, outline = false, size = Vector3.new(24, 12.2, 24), cframe = CFrame.new(0, -4096, 0) })
	local capDark = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = STEEL_DARK, outline = false, size = Vector3.new(22, 11.2, 22), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if t < c then
			for _, m in { col, core, cap, capDark } do
				if m then
					m:SetTransparency(1)
				end
			end
			return true
		end
		local rise = easeOut(window(t, c, c + 0.14), 2.2)
		local thin = window(t, c + 1.1, c + 2.1)
		local h = 52 * rise
		if col then
			local w = 10 * (1 - 0.75 * thin)
			col:SetSize(Vector3.new(w, math.max(0.2, h), w))
			col:PivotTo(CFrame.new(vent) * CFrame.Angles(0, t * 4, 0))
			col:SetTransparency(clamp01(0.45 + 0.55 * thin))
		end
		if core then
			local w = 2.4 * (1 - 0.6 * thin)
			core:SetSize(Vector3.new(w, math.max(0.2, h + 1.5), w))
			core:PivotTo(CFrame.new(vent))
			core:SetTransparency(clamp01(0.1 + 0.9 * thin))
		end
		local capK = easeOut(window(t, c + 0.05, c + 0.5), 2)
		for idx, m in { cap, capDark } do
			if m then
				local s = (if idx == 1 then 24 else 21.5) * (0.4 + 0.75 * capK) * (1 + 0.25 * thin)
				m:SetSize(Vector3.new(s, s * 0.508, s))
				m:PivotTo(CFrame.new(vent + UP * (h - 2 + (if idx == 1 then 0 else -0.8) + 10 * thin)) * CFrame.Angles(0, -t * 0.6, 0))
				m:SetTransparency(clamp01((if idx == 1 then 0.25 else 0.5) + (0.75 * thin) + (1 - capK) * 0.5))
			end
		end
		stamp(st, "pressureColumn", h * (1 - thin))
		if thin >= 1 then
			free(st, col)
			free(st, core)
			free(st, cap)
			free(st, capDark)
			return false
		end
		return true
	end)
	addLayer(st, impactStar(st, vent + UP * 8, 18, c, 0.3))
	-- Steam fills the disc 30 tall with the second part (the blow of each bake lands on steamAt).
	addLayer(st, function(t)
		if t < steamAt - 0.3 then
			return true
		end
		local spots = if full(st) then 4 else 3
		for j = 1, spots do
			local a = rad(45 + 90 * (j - 1) * (4 / spots))
			local at = base + (dir * math.cos(a) + right * math.sin(a)) * (radius * 0.55)
			speciesBurst(st, "SteamBlast", { at = cameraFacing(at), size = 50, lifetime = 1.8, color = STEAMTINT })
		end
		burst(st, "Impact", "SmokeLinger", { at = CFrame.new(base + UP * 10), size = 60, lifetime = 2.0, color = STEAMTINT })
		burst(st, "Impact", "DustSkirt", { at = CFrame.new(base + UP), size = radius * 2, lifetime = 1.2, color = TINT })
		cue("steamFill", st, base)
		return false
	end)
	addLayer(st, function(t)
		if t < c then
			return true
		end
		burst(st, "Energy", "Starburst", { at = CFrame.new(base + UP * 10), size = 30, lifetime = 0.35, color = TINT })
		burst(st, "Impact", "ShockRingGround", { at = CFrame.new(base + UP * 0.3), size = radius * 2, lifetime = 0.8, color = TINT })
		cue("vesselBlow", st, base)
		return false
	end)
	-- The hammered floor: dents and a glowing crack web, revealed as the steam clears.
	local nd = if full(st) then 14 else 7
	for j = 1, nd do
		local a = j * 2.39996
		local dist = 5 + (radius - 7) * math.sqrt(hash(j * 5.1))
		local at = base + (dir * math.cos(a) + right * math.sin(a)) * dist
		addLayer(st, dent(st, at, dir, 3 + 2.5 * hash(j * 2.2), nil, c + sweep * dist / radius, tu, "S08HammeredDent"))
	end
	local web = mesh(st, "CrackPlane", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(radius * 1.45, radius * 1.4, 0.4), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if not web then
			return false
		end
		if t < c then
			web:SetTransparency(1)
			return true
		end
		local q = window(t, c, tu)
		web:PivotTo(CFrame.lookAt(base + UP * 0.15, base + UP * 0.15 + dir) * CFrame.Angles(-math.pi / 2, 0, 0))
		web:SetTransparency(clamp01(0.25 + 0.75 * q))
		stamp(st, "hammeredFloor", 1 - q)
		return q < 1
	end)
	perform(st, function(t, motion)
		local hunch = smooth(window(t, w0, r)) * (1 - smooth(window(t, c - 0.03, c + 0.05)))
		local blow = smooth(window(t, c - 0.03, c + 0.1)) * (1 - smooth(window(t, c + 0.6, tu)))
		local trem = math.sin(t * 60) * hunch * window(t, w0 + 0.4, c)
		poseAdd(motion, "Body", CFrame.new(0, -0.35 * hunch + 0.6 * blow, 0) * rot(-10 * hunch + 16 * blow, 0, 2.5 * trem), 1)
		poseAdd(motion, "Head", rot(-26 * hunch + 38 * blow, 0, 0), 1)
		for _, sd in { "L", "R" } do
			local s = if sd == "L" then -1 else 1
			poseAdd(motion, "Fore" .. sd, rot(-20 * hunch + 30 * blow, 0, s * (-12 * hunch + 50 * blow)), 1)
			poseAdd(motion, "ForeLower" .. sd, rot(35 * hunch - 15 * blow, 0, 0), 1)
			poseAdd(motion, "Plate" .. sd, CFrame.new(s * (0.35 * hunch + 0.5 * blow), 0.2 * hunch, 0) * rot(0, 0, s * (14 * hunch + 30 * blow)), 1)
			poseAdd(motion, "Hind" .. sd, rot(20 * hunch - 20 * blow, 0, s * 10 * blow), 1)
			poseAdd(motion, "HindLower" .. sd, rot(-25 * hunch, 0, 0), 1)
		end
		poseAdd(motion, "Tail", rot(-20 * hunch + 40 * blow, 0, 0), 1)
	end)
	absorbBurst(st)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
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
			warn("[S08] " .. tostring(err))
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
		return
	end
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
local recent = {}
local petMotionsLast = {}
S08.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S08.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for model in glows do
			dropGlow(model)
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
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S08.Stats.poseMicros += us
		S08.Stats.poseFrames += 1
		S08.Stats.poseMaxMicros = math.max(S08.Stats.poseMaxMicros, us)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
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
		law11Pass(st)
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 or (st.t > st.tailUntil + 3 and not S08.frozen) then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	-- Bodies no cast poses any more go back to BodyPlanPose alone.
	for model in petMotionsLast do
		if not petMotions[model] then
			resetPose(model)
		end
	end
	petMotionsLast = petMotions
	-- The Absorb hook: plate heat on every S08 badger in view.
	local okGlow, errGlow = pcall(stepGlows, now)
	if not okGlow then
		noteError(errGlow)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S08.Start()
	if started then
		return
	end
	started = true
	S08.connections = {}
	RunService:BindToRenderStep("S08SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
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
		if S08.stopped then
			return
		end
		S08.connections[#S08.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S08.Event, only CastVerb comes from here.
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
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" },
			{ "Energy", "RingPulse" }, { "Energy", "ChargeOrb" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" },
			{ "Impact", "ShockRingGround" }, { "Impact", "SmokeLinger" }, { "Impact", "RubbleSpray" } }
		if Species then
			for _, effect in { "PistonSlam", "SteamBlast", "RivetPop" } do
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

function S08.Debug()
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
		local partsN = 0
		for _, c in st.constructs or {} do
			partsN += #c.parts
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, flipInfo = flipInfo, constructs = #(st.constructs or {}), constructParts = partsN, absorb = st.absorb })
	end
	local glowCount = 0
	for _ in glows do
		glowCount += 1
	end
	return { stats = stats, live = live, glows = glowCount, species = Species ~= nil, stats2 = S08.Stats }
end

-- Studio capture helper: wait for the next S08 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S08.WaitFreeze(slot, field, offset, kind, timeout)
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
		S08.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S08.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S08.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S08.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S08.Thaw()
	S08.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S08.Stop()
	S08.stopped = true
	RunService:UnbindFromRenderStep("S08SpeciesLayers")
	for _, c in S08.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for model in glows do
		dropGlow(model)
	end
end

function S08.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S08.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S08StudioBridge")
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
function S08.LayerLog(castId)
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
function S08.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "PistonSlam", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s08probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s08probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S08.ProbeBurst(library, effect, opts)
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
	opts.castId = opts.castId or "s08probe2"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n RivetclawRig badgers with a full cast pose (clones of the rig, posed by this module).
function S08.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("RivetclawRig")
	if not template then
		return { error = "no RivetclawRig" }
	end
	local models = {}
	for i = 1, n or 5 do
		local m = template:Clone()
		m:PivotTo(CFrame.new(40 + i * 12, 4, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			poseAdd(motion, "Body", CFrame.new(0, 0.5, 0.2) * rot(20, 5, 2), 1)
			poseAdd(motion, "Head", rot(-20, 15, 5), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "Fore" .. sd, rot(80, 0, 10), 1)
				poseAdd(motion, "ForeLower" .. sd, rot(-30, 0, 0), 1)
				poseAdd(motion, "Plate" .. sd, CFrame.new(0.2, 0, 0) * rot(10, 0, 0), 1)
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
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

S08.Moves = Moves
S08.Construct = Construct
S08.Channels = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S08StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S08StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S08[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S08.Start()

return S08
