--!nonstrict
-- S34 Bowhorn species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s34-1130).
--
-- Kit: Shared.Pets.AbilityKits.S34 (roster-1 "S34 Bowhorn": trick archer, Tier 3, Standard). Template: S50 Sevenbell
-- (atlas body; S34 is the same AtlasPetRig gazelle form) with S35 Luckdial's plumbing. This module draws what is
-- specific to the species on top of the Cast Director's shared spectacle stack: the bow (light recurve tips off the
-- horn tips and a bowstring of light drawn back on every wind-up; a light bow in the avatar's casting hand), the trick
-- arrows (light, explosive, net, glove and flare arrows, studded-brick glove, the 46-long last arrow: parts built here
-- per cast), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus
-- the species bakes in Shared.Vfx.S34BowhornNiagara, library "Bowhorn") and the cast performance of the pet, keyed by
-- anatomical channel: CHANNELS -> BowhornRig bones (skinned, cloud since rebuild b05), ATLAS_GROUPS -> the AtlasPetRig
-- gemsbok (fallback for a build without the rig). The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S34 only holds its bow in that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S34". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the bow and the nocked arrow follow the caster every frame (horn tips for the pet, the RightHand
-- for the avatar); loosed arrows leave the nock at release and land on the server's footprint parts; the net, the
-- glove fronts, the rain and the last arrow are planted on the server's parts (each R front on its own part's lane and
-- sweep clock). Law 11: every part and pooled mesh fades through GroundReaction.WarningFactor each frame.
--
-- Studio test entry: S34.Debug(), S34.LayerLog(), S34.WaitFreeze(), S34.Bench() through the S34StudioBridge.


local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S34 = {}

local KIT_ID = "S34"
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
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S34BowhornNiagara), registered as AbilityLibrary.Bowhorn
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S34BowhornNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Bowhorn = lib.Bowhorn or entries
			Species = entries
		end
	end
end


-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 246, 236) -- kit core: white-hot, warm
local RED = Color3.fromRGB(236, 34, 44) -- kit saturated: signal red
local RED_HOT = Color3.fromRGB(255, 92, 82)
local OXBLOOD = Color3.fromRGB(62, 12, 20) -- kit dark: oxblood (alpha-blended haze, smoke, outline shells)
local WINE = OXBLOOD -- (template name used by the shared plumbing)
local STRING = Color3.fromRGB(214, 236, 255) -- kit complement: bowstring white
local AMBER = Color3.fromRGB(255, 170, 60) -- Tier 3 third accent: flare amber
local FIRE = Color3.fromRGB(255, 76, 40) -- the fireball body (signal red toward amber)
local TINT = { emissive = RED, core = CORE, dark = OXBLOOD }
local REDTINT = TINT
local FIRETINT = { emissive = FIRE, core = CORE, dark = OXBLOOD }
local FLARETINT = { emissive = AMBER, core = CORE, dark = OXBLOOD }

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

-- ── Audio envelope hooks (no sounds yet; S34/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S34.SetAudioHook(fn)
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
		beamHolder.Name = "S34BeamAnchors"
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
		propFolder.Name = "S34Props"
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
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S34BeamAnchors" } do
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

-- ── Cast performance: BowhornRig (skinned) or the AtlasPetRig gemsbok ──────────────────────────────────────────
-- The performance is keyed by anatomical channel (model space: -Z forward, +X right; positive pitch raises the front of
-- a part, nose up, leg forward; positive yaw turns it left) plus a root motion about the hind feet. Each body maps it:
-- * BowhornRig (skinned, BodyPlanPose profile S34, quadruped_jointed): CHANNELS -> bones. The S13 / S04 / S21 seam:
--   deltas in model space are turned into each bone's local frame with the model-pivot basis PetController's setBone
--   uses, multiplied onto the bones BodyPlanPose drives (profile.drives) and written absolutely (then reset) on any other.
--   The root motion goes onto Body as a turn about the hind-foot pivot. The horns have no bones (they are skin on Head,
--   so they ride the head channel); ears and jaw have no bones and are dropped. The bow's horn tips are the rig's
--   BlockArt.Head "Horn Tip" anchors carried on the Head bone (rigHorns).
-- * The atlas gemsbok (fallback, a private build without the rig): ATLAS_GROUPS -> rigid groups, re-posed with
--   BulkMoveTo after PetController poses the anchored BlockArt (RenderPriority.Character + 1).
-- Both run at RenderPriority.Character + 2, after PetController and BodyPlanPose have posed the body this frame.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	foreL = "FrontL",
	foreR = "FrontR",
	hindL = "HindL",
	hindR = "HindR",
	tail = "TailBase",
}
local ATLAS_GROUPS = {
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR", tail = "Tail", hornL = "HornL", hornR = "HornR",
}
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
	local channelOf = {}
	for ch, group in ATLAS_GROUPS do
		channelOf[group] = ch
	end
	for _, g in groups do
		g.channel = channelOf[g.name]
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [channel] = CFrame }
local function applyAtlas(model, motion)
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
		local m = g.channel and motion[g.channel]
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

-- The skinned seam (S13 / S04 / S21): bones with the model-pivot basis PetController's setBone uses.
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")
local skinned = setmetatable({}, { __mode = "k" })
local function skinnedRig(model)
	local cached = skinned[model]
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
		skinned[model] = false
		return nil
	end
	local driven = {}
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, profile = pcall(BodyPlanPose.Get, species)
		for _, name in (ok and profile and profile.drives) or {} do
			driven[name] = true
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { model = model, map = {}, bones = bones, scale = model:GetScale(), written = {} }
	for channel, name in CHANNELS do
		local bone = bones[name]
		if bone then
			local rest = pivotInv * restWorld(bone)
			rig.map[channel] = { bone = bone, basis = rest.Rotation, inv = rest.Rotation:Inverse(), origin = rest.Position, driven = driven[name] == true }
		end
	end
	skinned[model] = rig
	return rig
end

local function applySkinned(rig, motion)
	local scale = rig.scale
	local touched = {}
	for channel, entry in rig.map do
		local d = motion[channel]
		if channel == "spine" and motion.root then
			-- root motion about the hind-foot pivot, expressed about the Body bone's origin (model space)
			local p = (motion.rootPivot or Vector3.zero) * scale - entry.origin
			local root = CFrame.new(motion.root.Position * scale) * motion.root.Rotation
			local about = CFrame.new(p) * root * CFrame.new(-p)
			d = if d then about * d else about
		end
		if d then
			local l = entry.inv * d * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * l
			else
				entry.bone.Transform = l
				touched[entry.bone] = true
			end
		end
	end
	-- Bones BodyPlanPose does not drive go back to rest when no cast poses them.
	for bone in rig.written do
		if not touched[bone] then
			bone.Transform = CFrame.identity
		end
	end
	rig.written = touched
end

local function applyPose(model, motion)
	local rig = skinnedRig(model)
	if rig then
		applySkinned(rig, motion)
	else
		applyAtlas(model, motion)
	end
end

-- The bow's horn tips on the skinned rig: the BlockArt.Head "Horn Tip" anchors as offsets from the Head bone's rest
-- frame in the unposed template (BodyPlanPose.RigFor), scaled to the live follower and carried on the live Head bone's
-- TransformedWorldCFrame, so the tips include this frame's cast pose (PetController posed the anchors before it).
-- fwd is the head's forward axis in the Head bone's frame. Without a template the tips sit either side of CastOrigin.
local horns = setmetatable({}, { __mode = "k" })
local function rigHorns(model)
	local cached = horns[model]
	if cached ~= nil then
		return cached or nil
	end
	local rig = skinnedRig(model)
	local head = rig and rig.bones.Head
	if not head then
		horns[model] = false
		return nil
	end
	local h = { head = head, s = 1 }
	local ok, template = false, nil
	if BodyPlanPose and BodyPlanPose.RigFor then
		ok, template = pcall(BodyPlanPose.RigFor, model:GetAttribute("SpeciesId") or KIT_ID)
	end
	local valid = ok and typeof(template) == "Instance"
	local tHead = valid and template:FindFirstChild("Head", true)
	local tArt = valid and template:FindFirstChild("BlockArt")
	local tFolder = tArt and tArt:FindFirstChild("Head")
	if tHead and tHead:IsA("Bone") and tFolder then
		local headRest = restWorld(tHead)
		local pivot = template:GetPivot()
		for _, part in tFolder:GetChildren() do
			if part:IsA("BasePart") and part.Name == "Horn Tip" then
				local side = if pivot:PointToObjectSpace(part.Position).X < 0 then "L" else "R"
				h[side] = headRest:PointToObjectSpace(part.Position)
			end
		end
		h.fwd = headRest:VectorToObjectSpace(pivot.LookVector)
		h.s = model:GetScale() / template:GetScale()
	end
	if not (h.L and h.R and h.fwd) then
		local pivotInv = model:GetPivot():Inverse()
		local headRest = pivotInv * restWorld(head)
		local socket = rig.bones.CastOrigin
		local o = if socket then (pivotInv * restWorld(socket)).Position else headRest.Position + Vector3.new(0, 1.8, 0)
		h.L = headRest:PointToObjectSpace(o + Vector3.new(-0.5, 1.8, 1.3) * rig.scale)
		h.R = headRest:PointToObjectSpace(o + Vector3.new(0.5, 1.8, 1.3) * rig.scale)
		h.fwd = headRest:VectorToObjectSpace(-Vector3.zAxis)
		h.s = 1
	end
	horns[model] = h
	return h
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
-- (coordinator decision 29 Nov): S34 writes no avatar joints. The light bow follows the avatar's casting hand while
-- the clip plays; S34 keeps its full pet-body performance.


local releaseBow -- forward: the bow holders are defined with the props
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
		constructs = {},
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
	releaseBow(st, if st.slot == "M1" then 0.6 else 0.35)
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
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or RED, outline = true, outlineColor = WINE,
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



-- ── Cast constructs: studded brick and lit props built from parts (dice, chips, cards, paw, slot machine) ──────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (Neon accent), core? (white-hot) }.

-- Soft-hero retrofit (G07, 10 Dec): construct and loose parts drawn as pooled MeshKit meshes (G06 kit stand-ins).
local KIT_PARK = CFrame.new(0, -4096, 0)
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
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = KIT_PARK, _size = spec.size, _color = spec.color, _t = 1,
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
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = KIT_PARK, transparency = 1, color = spec.color,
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

local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S34Construct"
	kitSerial += 1
	self.poolId = "S34kit:" .. kitSerial
	for _, spec in specs do
		local kp = kitPart(spec, self.poolId, outline)
		if kp then
			table.insert(self.parts, kp)
			continue
		end
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape or Enum.PartType.Block
		p.Color = spec.color
		p.Material = spec.material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		table.insert(self.parts, p)
	end
	if outline then
		-- Dark palette outline shell on brick (law 5), one Highlight per construct (budget 12 per cast).
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = outline
		hl.OutlineTransparency = 0.15
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = model
		self.highlight = hl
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
	bulkMove(self.parts, frames)
end

function Construct:Point(localPos)
	return self.frame * (localPos * self.scale)
end

function Construct:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	local value = math.max(self.baseAlpha, self.law11 or 0)
	if math.abs(value - self.alpha) < 0.02 and not self.partFloors then
		return
	end
	self.alpha = value
	local floors = self.partFloors
	for i, p in self.parts do
		p.Transparency = math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0)
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.15, value)
	end
end

-- Law 11: inside a live enemy warning a construct keeps at most 35% opacity.
function Construct:SetLaw11(opacity)
	local floor = 1 - clamp01(opacity)
	if math.abs(floor - (self.law11 or 0)) < 0.02 then
		return
	end
	self.law11 = floor
	self.alpha = -1
	self:SetAlpha(self.baseAlpha)
end

-- Glow 0..1 lerps every glow part toward the white-hot core.
function Construct:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - (self.glow or -1)) < 0.03 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(CORE, g)
		end
	end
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

local constructs = setmetatable({}, { __mode = "k" }) -- live constructs (law 11 sweep)
local function construct(st, specs, scale, name, outline)
	local c = Construct.new(specs, scale, name, outline)
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	constructs[c] = st
	return c
end

-- Samples the construct's centre, the given point and four corners of its footprint (at its scale), so a part that
-- reaches into a warning fades even when the centre is outside.
local CORNERS = { Vector3.new(0.6, 0, 0.6), Vector3.new(-0.6, 0, 0.6), Vector3.new(0.6, 0, -0.6), Vector3.new(-0.6, 0, -0.6) }
local function law11Construct(c, position)
	local centre = c.frame.Position
	local k = math.min(warningOpacity(position or centre), warningOpacity(centre))
	local near = k < 1
	if not near then
		for _, o in CORNERS do
			if warningOpacity(centre + o * c.scale) < 1 then
				near = true
				break
			end
		end
	end
	-- Per part (law 11 at part level): any part whose own centre is inside a live warning keeps <= 35% opacity.
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local f = 1 - warningOpacity(p.Position)
		floors[i] = f
		any = any or f > 0
	end
	local had = c.partFloors ~= nil
	c.partFloors = if any then floors else nil
	c:SetLaw11(k)
	if any or had then
		c.alpha = -1
		c:SetAlpha(c.baseAlpha)
	end
end


-- ── Bow geometry helpers ─────────────────────────────────────────────────────────────────────────
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local NEON, PLASTIC, METAL = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Metal
local PARK = CFrame.new(0, -4096, 0)
local Z90 = CFrame.Angles(0, 0, math.pi / 2)

local function vec(x)
	return if typeof(x) == "Vector3" then x else nil
end

-- A frame at p whose +Y runs along v (pooled BeamCylinder, PillarColumn and SpikeSingle grow up +Y from the pivot).
local function alongY(p, v)
	if v.Magnitude < 1e-4 then
		return CFrame.new(p)
	end
	return CFrame.lookAlong(p, v.Unit) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- A thin block from a to b (frame and size).
local function segment(a, b, w)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-3 then
		return CFrame.new(a), Vector3.new(w, w, 0.05)
	end
	return CFrame.lookAt((a + b) * 0.5, b), Vector3.new(w, w, len)
end

local function newPart(st, name, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Color = color
	p.Material = material or NEON
	p.Shape = shape or BLOCK
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.one * 0.2
	p.CFrame = PARK
	p.Transparency = 1
	p.Parent = propParent()
	if st then
		st.extra = st.extra or {}
		table.insert(st.extra, p)
	end
	return p
end

-- A loose part drawn as a kit mesh (kit names the MeshKit mesh; a Ball defaults to SphereShell) on the cast's pool id
-- `pool`, released with the cast; falls back to a Part when the pool refuses.
local function newKit(st, name, color, material, shape, kit, pool)
	local kp = kitPart({ name = name, shape = shape or BLOCK, size = Vector3.one * 0.2, color = color, material = material or NEON, kit = kit },
		tostring(st.castId) .. "#" .. (pool or "kit"))
	if kp then
		st.extra = st.extra or {}
		table.insert(st.extra, kp)
		return kp
	end
	return newPart(st, name, color, material, shape)
end

-- Law 11 sample for a part whose centre may sit low: test the point and 3 studs above it (B7: WarningFactor ignores
-- points more than 3 studs under the warning floor), so a column rising from the floor is never missed.
local function law11At(p)
	return math.min(warningOpacity(p), warningOpacity(p + UP * 3))
end

local function fpDir(st, fp)
	return (fp and typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction)) or st.direction
end

-- ── The bow ──────────────────────────────────────────────────────────────────────────────────────
-- Pet: the long horns are the bow's limbs. Light recurve tips grow off each horn tip and a bowstring of light runs
-- between them through a nock point that is drawn back toward the neck over every wind-up and twangs at release.
-- Avatar: a light bow 5 tall in the casting hand (the universal clip owns the arm), string drawn the same way.
-- One bow per caster, handed from cast to cast (the M1 string keeps it up between beats).
local bows = {} -- casterKey -> bow

local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function bowBeam(a0, a1, width)
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.Color = ColorSequence.new(STRING)
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Width0, b.Width1 = width, width
	b.FaceCamera = true
	b.Segments = 1
	b.Transparency = NumberSequence.new(0)
	b.Parent = a0
	return b
end

local function destroyBow(b)
	for _, p in b.parts do
		p:Destroy()
	end
	for _, a in b.attachments do
		a:Destroy()
	end
	b.parts = {}
	b.attachments = {}
	b.dead = true
end

local function bowFor(st)
	local key = casterKey(st)
	local b = bows[key]
	if b and not b.dead then
		b.owner = st.castId
		b.releasedAt = nil
		return b
	end
	local pet = st.kind == "pet"
	b = { key = key, owner = st.castId, pet = pet, parts = {}, attachments = {}, alpha = 1 }
	local segs = if pet then 6 else 8
	kitSerial += 1
	local poolId = "S34bow:" .. key .. ":" .. kitSerial
	local function limbPart(name, color)
		return kitPart({ name = name, shape = BLOCK, size = Vector3.one * 0.2, color = color, material = NEON, kit = "BeamCylinder" }, poolId)
			or newPart(nil, name, color, NEON)
	end
	for i = 1, segs do
		table.insert(b.parts, limbPart("BowLimb" .. i, STRING))
	end
	if not pet then
		table.insert(b.parts, limbPart("BowGrip", RED))
	end
	local a0, a1, a2 = attachment(), attachment(), attachment()
	b.attachments = { a0, a1, a2 }
	local w = if pet then 0.2 else 0.14
	b.beams = { bowBeam(a0, a1, w), bowBeam(a1, a2, w) }
	bows[key] = b
	return b
end

function releaseBow(st, linger)
	local b = bows[casterKey(st)]
	if b and b.owner == st.castId then
		b.releasedAt = serverNow() + (linger or 0.5)
	end
end

local function hornTip(model, side)
	local h = model and rigHorns(model)
	if h then
		return h.head.TransformedWorldCFrame * (h[side] * h.s)
	end
	local art = model and model:FindFirstChild("BlockArt")
	local group = art and art:FindFirstChild("Horn" .. side)
	local articulation = model and model:FindFirstChild("Articulation")
	local pivot = articulation and articulation:FindFirstChild("Horn" .. side)
	if group and pivot then
		local best, bestD = nil, -1
		for _, part in group:GetChildren() do
			if part:IsA("BasePart") then
				local s = part.Size
				local axis = if s.X >= s.Y and s.X >= s.Z then Vector3.xAxis * s.X elseif s.Y >= s.Z then Vector3.yAxis * s.Y else Vector3.zAxis * s.Z
				for _, sign in { -0.5, 0.5 } do
					local p = part.CFrame * (axis * sign)
					local d = (p - pivot.Position).Magnitude
					if d > bestD then
						best, bestD = p, d
					end
				end
			end
		end
		if best then
			return best
		end
	end
	local socket = findAttachment(model, "CastOrigin" .. side)
	return socket and socket.WorldPosition
end

-- The bow's frame this frame: { nockBase, fwd, up, out, tipL, tipR } in world space.
local function bowFrame(st, elev)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		if not model then
			return nil
		end
		local tl, tr = hornTip(model, "L"), hornTip(model, "R")
		if not tl or not tr then
			return nil
		end
		local articulation = model:FindFirstChild("Articulation")
		local head = articulation and articulation:FindFirstChild("Head")
		local horn = rigHorns(model)
		local look = if horn then horn.head.TransformedWorldCFrame:VectorToWorldSpace(horn.fwd)
			elseif head then head.CFrame.LookVector
			elseif model.PrimaryPart then model.PrimaryPart.CFrame.LookVector
			else st.direction
		local out = (tr - tl)
		out = if out.Magnitude > 1e-3 then out.Unit else rightOf(st.direction)
		local fwd = (look - out * look:Dot(out))
		fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else st.direction
		local up = out:Cross(fwd).Unit
		return { tipL = tl, tipR = tr, out = out, fwd = fwd, up = up, centre = (tl + tr) * 0.5 + up * 0.9 }
	end
	local _, hand = avatarParts(st.userId)
	if not hand then
		return nil
	end
	local e = rad(elev or 0)
	local fwd = (st.direction * math.cos(e) + UP * math.sin(e)).Unit
	local side = rightOf(st.direction)
	local up0 = side:Cross(fwd).Unit
	local cant = rad(14)
	local up = (up0 * math.cos(cant) + side * math.sin(cant)).Unit
	local out = fwd:Cross(up).Unit
	local grip = hand.Position + fwd * 0.35
	return { grip = grip, out = out, fwd = fwd, up = up, centre = grip }
end

local function bowFade(b, law)
	local a = math.max(b.alpha, 1 - law)
	for _, p in b.parts do
		p.Transparency = math.max(a, 0)
	end
	for _, beam in b.beams do
		beam.Transparency = NumberSequence.new(math.clamp(a, 0, 1))
	end
end

-- Pose the bow for draw 0..1 (and a twang offset along fwd); returns the nock point and the aim.
local function poseBow(b, frame, draw, twang)
	local parts, frames = {}, {}
	local function put(p, a, c, w)
		local cf, size = segment(a, c, w)
		p.Size = size
		table.insert(parts, p)
		table.insert(frames, cf)
	end
	local f, u, o = frame.fwd, frame.up, frame.out
	local endL, endR, nock
	if b.pet then
		local function limb(tip, sign, base)
			local oo = o * sign
			local p1 = tip + oo * 0.5 + u * 0.55 + f * 0.1
			local p2 = tip + oo * 0.85 + u * 1.3 + f * 0.15
			local p3 = tip + oo * 0.95 + u * 2.05 - f * 0.2
			put(b.parts[base], tip, p1, 0.32)
			put(b.parts[base + 1], p1, p2, 0.26)
			put(b.parts[base + 2], p2, p3, 0.2)
			return p3
		end
		endL = limb(frame.tipL, -1, 1)
		endR = limb(frame.tipR, 1, 4)
		nock = (endL + endR) * 0.5 - u * 0.6 - f * (0.35 + 2.1 * draw) + f * (twang or 0)
	else
		local g = frame.grip
		local pts = { { 0.45, 0.16 }, { 1.3, 0.22 }, { 2.0, 0.06 }, { 2.55, -0.28 } }
		local function limb(sign, base)
			local prev = g
			for i, q in pts do
				local p = g + u * (q[1] * sign) + f * q[2]
				put(b.parts[base + i - 1], prev, p, if i == 1 then 0.26 else 0.2 - i * 0.02)
				prev = p
			end
			return prev
		end
		endR = limb(1, 1)
		endL = limb(-1, 5)
		put(b.parts[9], g - u * 0.4, g + u * 0.4, 0.3)
		nock = g - f * (0.3 + 1.55 * draw) + f * (twang or 0)
	end
	bulkMove(parts, frames)
	b.attachments[1].WorldPosition = endL
	b.attachments[2].WorldPosition = nock
	b.attachments[3].WorldPosition = endR
	return nock, f
end

-- ── Arrows ─────────────────────────────────────────────────────────────────────────────────────────
-- An arrow 1 stud long at k = 1, pivot at the tail, point toward -Z: white-hot shaft, signal-red head, bowstring
-- fletching. Kind adds a trick head: bomb (a red bulb that blinks), net (a bundled net), flare (an amber cap).
local function arrowSpecs(kind)
	local s = {
		{ name = "Body", shape = BLOCK, size = Vector3.new(0.24, 0.24, 1.12), cf = CFrame.new(0, 0, -0.56), color = RED, material = NEON, glow = true, kit = "Arrow" },
		{ name = "Shaft", shape = BLOCK, size = Vector3.new(0.07, 0.07, 1), cf = CFrame.new(0, 0, -0.5), color = CORE, material = NEON },
	}
	if kind == "bomb" then
		table.insert(s, { name = "Bulb", shape = BALL, size = Vector3.one * 0.3, cf = CFrame.new(0, 0, -1.0), color = RED, material = NEON, glow = true })
	elseif kind == "net" then
		table.insert(s, { name = "Bundle", shape = BLOCK, size = Vector3.new(0.26, 0.26, 0.26), cf = CFrame.new(0, 0, -0.95) * CFrame.Angles(0.6, 0.6, 0), color = STRING, material = NEON, glow = true })
	elseif kind == "flare" then
		table.insert(s, { name = "Cap", shape = CYL, size = Vector3.new(0.22, 0.24, 0.24), cf = CFrame.new(0, 0, -0.98) * CFrame.Angles(0, math.pi / 2, 0), color = AMBER, material = NEON, glow = true })
	end
	return s
end
local ARROW = { light = arrowSpecs("light"), bomb = arrowSpecs("bomb"), net = arrowSpecs("net"), flare = arrowSpecs("flare"), glove = arrowSpecs("light") }

-- A boxing glove 1 stud across at k = 1, knuckles toward -Z: signal-red brick fist, white cuff, white-hot knuckle rim.
local GLOVE = {
	{ name = "Fist", shape = BALL, size = Vector3.new(1.13, 0.9, 1.05), cf = CFrame.new(-0.065, 0, -0.05), color = RED, material = PLASTIC, kit = "FistGiant", hull = true },
	{ name = "Knuckle", shape = BLOCK, size = Vector3.new(0.78, 0.5, 0.12), cf = CFrame.new(0, 0.05, -0.62), color = RED_HOT, material = NEON, glow = true },
	{ name = "Cuff", shape = CYL, size = Vector3.new(0.3, 0.86, 0.86), cf = CFrame.new(0, 0, 0.52) * CFrame.Angles(0, math.pi / 2, 0), color = OXBLOOD, material = PLASTIC, kit = "RimDisc", hull = true },
	{ name = "CuffBand", shape = CYL, size = Vector3.new(0.08, 0.9, 0.9), cf = CFrame.new(0, 0, 0.4) * CFrame.Angles(0, math.pi / 2, 0), color = CORE, material = NEON, kit = "RimDisc" },
	{ name = "Lace", shape = BLOCK, size = Vector3.new(0.08, 0.36, 0.3), cf = CFrame.new(0, 0.36, 0.3), color = OXBLOOD, material = PLASTIC },
	{ name = "Stud1", shape = CYL, size = Vector3.new(0.08, 0.16, 0.16), cf = CFrame.new(-0.18, 0.45, -0.1) * Z90, color = RED_HOT, material = PLASTIC, kit = "RimDisc" },
	{ name = "Stud2", shape = CYL, size = Vector3.new(0.08, 0.16, 0.16), cf = CFrame.new(0.18, 0.45, -0.1) * Z90, color = RED_HOT, material = PLASTIC, kit = "RimDisc" },
}

-- The last arrow of the storm, in studs (k = 1): 46 long from the tail to the point, toward -Z.
local GIANT = {
	{ name = "Body", shape = BLOCK, size = Vector3.new(4.6, 4.6, 46.4), cf = CFrame.new(0, 0, -23.2), color = RED, material = NEON, glow = true, kit = "Arrow", hull = true },
	{ name = "Shaft", shape = BLOCK, size = Vector3.new(2.2, 2.2, 40), cf = CFrame.new(0, 0, -20), color = RED, material = NEON, glow = true, kit = "BeamCylinder" },
	{ name = "ShaftCore", shape = BLOCK, size = Vector3.new(1.0, 1.0, 40.4), cf = CFrame.new(0, 0, -20), color = CORE, material = NEON },
	{ name = "Point", shape = BLOCK, size = Vector3.new(1.6, 1.6, 3), cf = CFrame.new(0, 0, -45), color = CORE, material = NEON, kit = "Shard" },
	{ name = "FinA", shape = BLOCK, size = Vector3.new(0.3, 4.4, 7), cf = CFrame.new(0, 2.4, -3.5), color = STRING, material = NEON },
	{ name = "FinB", shape = BLOCK, size = Vector3.new(0.3, 4.4, 7), cf = CFrame.new(-2.1, -1.2, -3.5) * CFrame.Angles(0, 0, rad(120)), color = STRING, material = NEON },
	{ name = "FinC", shape = BLOCK, size = Vector3.new(0.3, 4.4, 7), cf = CFrame.new(2.1, -1.2, -3.5) * CFrame.Angles(0, 0, rad(-120)), color = STRING, material = NEON },
	{ name = "Nock", shape = BLOCK, size = Vector3.new(1.8, 1.8, 1), cf = CFrame.new(0, 0, -0.4), color = OXBLOOD, material = PLASTIC },
}

-- ── The bow layer: draw over the wind-up, nock the move's trick arrow, release it on the server's releaseAt ─────
-- st.arrow is the nocked arrow; after release the move's script flies it (st.loosed = { from, aim }).
local ARROW_LEN = { pet = 3.4, avatar = 2.6 }

local function bowLayer(st, kind, elev, arrowScale)
	local b = bowFor(st)
	st.bow = b
	local k = (arrowScale or 1) * (ARROW_LEN[st.kind] or 3)
	local arrow = construct(st, ARROW[kind] or ARROW.light, k, "Arrow")
	arrow:SetAlpha(1)
	st.arrow = arrow
	st.arrowLen = k
	local flared = false
	addLayer(st, function(t)
		if b.owner ~= st.castId or b.dead then
			return t < st.releaseAt
		end
		local frame = bowFrame(st, elev)
		if not frame then
			return t < st.tailUntil
		end
		local draw = if t < st.releaseAt then smooth(window(t, st.windupAt + 0.02, st.releaseAt - 0.02)) else 0
		local since = t - st.releaseAt
		local twang = if since > 0 then 0.55 * math.sin(since * 70) * math.exp(-since * 9) else 0
		local nock, aim = poseBow(b, frame, draw, twang)
		local pop = envelope(t, st.windupAt, st.tailUntil, 0.08, 0.2)
		b.alpha = 1 - pop
		bowFade(b, law11At(nock))
		if t < st.releaseAt then
			arrow:PivotTo(CFrame.lookAlong(nock, aim))
			arrow:SetAlpha(if t < st.windupAt + 0.03 then 1 else 0)
			arrow:SetGlow(draw * 0.6)
			law11Construct(arrow, nock)
			st.nock, st.aim3 = nock, aim
		elseif not st.loosed then
			st.loosed = { from = st.nock or nock, aim = st.aim3 or aim, at = st.releaseAt }
		end
		if since >= 0 and not flared then
			flared = true
			cue("Loose", st, nock)
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(nock, aim), size = if st.slot == "M1" then 6 else 7, lifetime = 0.25, color = REDTINT })
		end
		stamp(st, "bow", pop)
		return t < st.tailUntil
	end)
end

-- Where a loosed arrow starts (the nock at release, or the caster's chest if the bow had no frame).
local function looseFrom(st)
	if st.loosed then
		return st.loosed.from, st.loosed.aim
	end
	if st.nock then
		return st.nock, st.aim3 or st.direction
	end
	local root = casterRoot(st)
	return (if root then root.Position + UP * 2 else (st.origin or Vector3.zero) + UP * 3), st.direction
end

-- A pooled trail behind a flying point: a red light streak up to `len` long, pivot at the arrow's tail.
local function trailMesh(st, color, width, poolId)
	return mesh(st, "BeamCylinder", { material = NEON, color = color or RED_HOT, outline = false, size = Vector3.new(width, 1, width), cframe = PARK }, poolId)
end

local function poseTrail(h, tail, back, len, width, transparency, law)
	if not h then
		return
	end
	h:SetSize(Vector3.new(width, math.max(0.2, len), width))
	h:PivotTo(alongY(tail, back))
	h:SetTransparency(fadeTo(transparency, law))
end

-- A flare spike standing on the floor: a red neon spike with an oxblood outline and a white-hot core spike.
local function flareSpike(st, at, height, t0, life, lean, poolId)
	local outer = mesh(st, "SpikeSingle", { material = NEON, color = RED, outline = true, outlineColor = OXBLOOD, size = Vector3.new(height * 0.26, height, height * 0.28), cframe = PARK }, poolId)
	local core = mesh(st, "SpikeSingle", { material = NEON, color = CORE, outline = false, size = Vector3.new(height * 0.09, height * 0.8, height * 0.1), cframe = PARK }, poolId)
	local tilt = lean or Vector3.zero
	return function(t)
		if t < t0 then
			hide(outer)
			hide(core)
			return true
		end
		local k = window(t, t0, t0 + life)
		local rise = easeOut(window(t, t0, t0 + 0.06), 2)
		local h = math.max(0.2, height * rise * (1 - 0.25 * k))
		-- law 11 down the whole leaning column (base, middle, tip), not only at the base (re-gate run2: streak 3)
		local axis = (UP + tilt).Unit
		local law = math.min(law11At(at), law11At(at + axis * (h * 0.5)), law11At(at + axis * h))
		local frame = alongY(at, UP + tilt)
		if outer then
			outer:SetSize(Vector3.new(h * 0.26, h, h * 0.28))
			outer:PivotTo(frame)
			outer:SetTransparency(fadeTo(clamp01(k ^ 1.5), law))
		end
		if core then
			core:SetSize(Vector3.new(h * 0.09, h * 0.8, h * 0.1))
			core:PivotTo(frame * CFrame.new(0, 0.1, 0))
			core:SetTransparency(fadeTo(clamp01(k * 1.3), law))
		end
		stamp(st, "flareSpike", h * (1 - k))
		if k >= 1 then
			free(st, outer)
			free(st, core)
			return false
		end
		return true
	end
end

local function partByIndex(st, index)
	for _, part in st.parts do
		if part.index == index and not part.source then
			return part
		end
	end
	return { index = index, at = st.contactAt }
end

-- ── Pet performance: keyed by anatomical channel (CHANNELS -> BowhornRig bones, ATLAS_GROUPS -> atlas groups) ─────
-- Every move's performance is keyed by channel; a rebuilt rig is a map edit. A channel the body lacks is ignored.
local function pose(motion, channel, cf, w)
	poseAdd(motion, channel, cf, w)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}
local LIB = "Bowhorn" -- species Niagara library (S34BowhornNiagara, registered at module start)

local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[part.source or part.index]
	end
	return fp
end

local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- A flat crescent wake (CrescentThick, lying in the floor plane, bulging along dir) that sweeps from the fan vertex to
-- `radius` (front edge) between t0 and t1, then fades.
local function crescentWake(st, origin, dir, radius, t0, t1, fadeFor, color)
	local front = 0.70 -- front edge distance from the pivot per unit scale (MeshKit CrescentThick)
	local h = mesh(st, "CrescentThick", { material = NEON, color = color or RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(1, 0.07, 0.4358), cframe = PARK })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = easeOut(window(t, t0, t1), 1.8)
		local r = radius * (0.3 + 0.7 * k)
		local scale = r / front
		local out = window(t, t1, t1 + fadeFor)
		h:SetSize(Vector3.new(1, 0.04 / scale + 0.012, 0.4358) * scale)
		h:PivotTo(CFrame.lookAlong(origin + UP * 0.45, dir))
		h:SetTransparency(fadeTo(clamp01(0.1 + out), law11At(origin + dir * r)))
		stamp(st, "wake", r * (1 - out))
		if out >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- M1 · Quick draw. Four shots in about a second, each a light arrow with a 12-stud trail. Beat 1 sticks in the far fan
-- and flings a red draw-wake across it; beat 2 pierces down a lane and leaves its trail lying along it; beat 3 lobs and
-- drops point-first on the target with a ring of sparks; the finisher splits into five in flight, and each sticks and
-- erupts a 13-tall flare spike. Every landing stands a flare spike (the hero, 9-13 tall).
function Moves.M1(st)
	local beat = st.beat or 1
	local fin = st.finisher
	bowLayer(st, "light", if beat == 3 then 30 else 4)
	local fp = st.footprint or {}
	local origin = vec(fp.origin) or st.origin or Vector3.zero
	local dir = fpDir(st, fp)
	local right = rightOf(dir)
	local landT = st.contactAt
	local targets, spikeH = {}, 12.5
	if fin then
		local half = rad((fp.angle or 140) * 0.5) * 0.74
		local r = (fp.radius or 27.2) * 0.76
		for i = 1, 5 do
			local a = -half + (i - 1) / 4 * half * 2
			table.insert(targets, origin + (dir * math.cos(a) + right * math.sin(a)) * r * (if i == 3 then 1.06 else 1))
		end
		spikeH = 15.5
	elseif fp.kind == "lane" then
		targets[1] = origin + dir * math.max(4, (fp.length or 45) - 3)
	elseif fp.kind == "disc" then
		targets[1] = origin
		spikeH = 10.5
	else
		-- Beat 1 sticks off-axis in the fan (left of the aim), so the shot crosses the view instead of reading end-on.
		local a = -0.38
		targets[1] = origin + (dir * math.cos(a) + right * math.sin(a)) * (fp.radius or 24) * 0.74
	end
	for i, p in targets do
		targets[i] = floorBelow(p)
	end
	-- Flight: the nocked arrow (and, for the finisher, five split arrows) with 12-stud trails.
	local flyers = {}
	local splitT = st.releaseAt + (landT - st.releaseAt) * 0.35
	if fin then
		for i = 1, 5 do
			local a = construct(st, ARROW.light, st.arrowLen, "SplitArrow")
			a:SetAlpha(1)
			flyers[i] = { arrow = a, to = targets[i], trail = trailMesh(st, RED_HOT, 0.8), t0 = splitT }
		end
	else
		flyers[1] = { arrow = st.arrow, to = targets[1], trail = trailMesh(st, RED_HOT, 0.85), t0 = st.releaseAt, own = true }
	end
	local mainTrail = if fin then trailMesh(st, RED_HOT, 0.9) else nil
	local apex = if beat == 3 and not fin then 9 elseif fin then 4.5 else 3.5
	local split = false
	addLayer(st, function(t)
		if t < st.releaseAt then
			return true
		end
		local from = looseFrom(st)
		local splitAt = from:Lerp(targets[3] or targets[1], 0.35) + UP * 1.2
		if fin then
			-- The nocked arrow flies to the split point, then becomes five.
			local k = window(t, st.releaseAt, splitT)
			local pos = from:Lerp(splitAt, k)
			local aim = (splitAt - from)
			if t < splitT then
				st.arrow:PivotTo(CFrame.lookAlong(pos, if aim.Magnitude > 0.01 then aim.Unit else dir))
				st.arrow:SetAlpha(0)
				poseTrail(mainTrail, pos, -(if aim.Magnitude > 0.01 then aim.Unit else dir), math.min(12, (pos - from).Magnitude), 0.9, 0.1, law11At(pos))
			else
				st.arrow:SetAlpha(1)
				if mainTrail then
					mainTrail:SetTransparency(1)
				end
				if not split then
					split = true
					cue("Split", st, splitAt)
					burst(st, "Energy", "Starburst", { at = cameraFacing(splitAt), size = 6, lifetime = 0.25, color = REDTINT })
				end
			end
		end
		local alive = false
		for _, f in flyers do
			local start = if f.own then from else splitAt
			local k = window(t, f.t0, landT)
			local span = f.to + UP * 0.2 - start
			local pos = start + span * k + UP * (apex * 4 * k * (1 - k))
			local vel = span + UP * (apex * 4 * (1 - 2 * k))
			local v = if vel.Magnitude > 0.01 then vel.Unit else dir
			if t >= f.t0 then
				if k < 1 then
					f.arrow:PivotTo(CFrame.lookAlong(pos - v * st.arrowLen, v))
					f.arrow:SetAlpha(0)
					f.v = v
					poseTrail(f.trail, pos - v * st.arrowLen, -v, math.min(12, (pos - start).Magnitude), 0.85, 0.05, law11At(pos))
				else
					-- Stuck: point buried, shaft along the flight line; the trail snaps off.
					local sv = f.v or v
					local tail = f.to - sv * (st.arrowLen - 0.6)
					local out = window(t, landT + 0.12, st.tailUntil)
					f.arrow:PivotTo(CFrame.lookAlong(tail, sv))
					f.arrow:SetAlpha(out)
					f.arrow:SetGlow(1 - window(t, landT, landT + 0.2))
					law11Construct(f.arrow, f.to)
					if f.trail then
						local tk = window(t, landT, landT + 0.16)
						poseTrail(f.trail, tail, -sv, 12 * (1 - tk), 0.85 * (1 - tk) + 0.1, tk, law11At(f.to))
						if tk >= 1 then
							free(st, f.trail)
							f.trail = nil
						end
					end
				end
			else
				f.arrow:SetAlpha(1)
				if f.trail then
					f.trail:SetTransparency(1)
				end
			end
			stamp(st, "arrow", if t >= f.t0 and k < 1 then 1 else 0)
			alive = alive or t < st.tailUntil
		end
		return alive
	end)
	-- Landings: a flare spike at every point, sparks, and the beat's own floor art.
	local lean = (dir * 0.12)
	for i, p in targets do
		addLayer(st, flareSpike(st, p, spikeH, landT, if fin then 0.45 else 0.32, lean))
		-- The white-hot contact: a comic star flash at the stick point, facing the camera.
		local star = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = true, outlineColor = RED, size = Vector3.new(7, 6.5, 1), cframe = PARK })
		addLayer(st, function(t)
			if not star then
				return false
			end
			if t < landT then
				hide(star)
				return true
			end
			local k = window(t, landT, landT + 0.24)
			local g = easeOut(window(t, landT, landT + 0.04), 2)
			local s0 = (if fin then 8 else 20) * (0.5 + 0.5 * g) * (1 + 0.3 * k)
			local camera = Workspace.CurrentCamera
			local toCam = if camera then unitFlat(camera.CFrame.Position - p, -dir) else -dir
			star:SetSize(Vector3.new(s0, s0 * 0.93, 1))
			star:PivotTo(CFrame.lookAlong(p + UP * (spikeH * 0.35) + toCam * 1.5, -toCam) * CFrame.Angles(0, 0, t * 3))
			star:SetTransparency(fadeTo(clamp01(k ^ 1.2), law11At(p)))
			if k >= 1 then
				free(st, star)
				star = nil
				return false
			end
			return true
		end)
		local fired = false
		addLayer(st, function(t)
			if t >= landT and not fired then
				fired = true
				if i == 1 or st.quality == "Full" then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(p + UP * 0.8), size = spikeH * 0.9, lifetime = 0.4, color = REDTINT })
				end
				if fin and (i == 3 or (st.quality == "Full" and (i == 1 or i == 5))) then
					burst(st, "Impact", "ShockRingGround", { at = CFrame.new(p), size = 10, lifetime = 0.45, color = REDTINT })
				end
				if i == 1 then
					cue(if fin then "SplitLand" else "Thunk", st, p)
				end
				return false
			end
			return t < landT + 0.05
		end)
	end
	if fin or (fp.kind == "fan" and beat == 1) then
		addLayer(st, crescentWake(st, origin, dir, (fp.radius or 24) * 0.8, st.releaseAt, landT + 0.05, 0.28))
	end
	if fp.kind == "lane" and not fin then
		-- The piercing shot's trail stays lying along the lane, with small spikes where it pierced.
		local width = fp.width or 14.4
		local length = fp.length or 45
		local streak = newKit(st, "LaneStreak", RED_HOT, NEON, BLOCK, "BeamCylinder")
		local glow = newPart(st, "LaneGlow", RED, NEON)
		for _, f in { 0.33, 0.66 } do
			addLayer(st, flareSpike(st, floorBelow(origin + dir * length * f), 6.5, st.releaseAt + (landT - st.releaseAt) * f, 0.3, lean))
		end
		addLayer(st, function(t)
			if t < st.releaseAt then
				return true
			end
			local k = window(t, st.releaseAt, landT)
			local out = window(t, landT + 0.08, st.tailUntil)
			local len = math.max(0.2, length * k)
			local law = law11At(origin + dir * len * 0.5)
			local base = floorBelow(origin + dir * len * 0.5)
			streak.Size = Vector3.new(0.7, 0.7, len)
			streak.CFrame = CFrame.lookAlong(base + UP * 1.6, dir)
			streak.Transparency = fadeTo(clamp01(0.05 + out), law)
			glow.Size = Vector3.new(width * 0.42, 0.12, len)
			glow.CFrame = CFrame.lookAlong(base + UP * 0.12, dir)
			glow.Transparency = fadeTo(clamp01(0.45 + 0.55 * out), law)
			stamp(st, "laneStreak", len * (1 - out))
			return t < st.tailUntil
		end)
	end
	if fp.kind == "disc" and not fin then
		local centre = targets[1]
		local r = fp.radius or 13.6
		for i = 1, 6 do
			local a = i * math.pi / 3 + 0.3
			local q = floorBelow(centre + (dir * math.cos(a) + right * math.sin(a)) * r * 0.6)
			addLayer(st, flareSpike(st, q, 5.5, landT + 0.03, 0.3))
		end
		addLayer(st, groundRing(st, centre, 2, r * 0.93, landT, landT + 0.32, RED_HOT, 0.8))
	end
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.08, 0.2)
		local side = if beat == 2 then -1 elseif beat == 1 then 1 else 0
		motion.rootPivot = Vector3.new(0, 0, 2.2)
		if fin then
			motion.root = CFrame.new(0, 0.7 * load, 0.5 * load) * rot(16 * load - 5 * strike, 0, 0)
			pose(motion, "head", rot(26, 0, 0), load)
			pose(motion, "head", rot(-22, 0, 0), strike)
			pose(motion, "foreL", rot(50, 0, 0), load)
			pose(motion, "foreR", rot(50, 0, 0), load)
			pose(motion, "foreL", rot(-12, 0, 0), strike)
			pose(motion, "foreR", rot(-12, 0, 0), strike)
			pose(motion, "tail", rot(34, 0, 0), strike)
		elseif beat == 3 then
			motion.root = CFrame.new(0, 0.3 * load, 0.4 * load) * rot(8 * load, 0, 0)
			pose(motion, "head", rot(34, 0, 0), load)
			pose(motion, "head", rot(14, 0, 0), strike)
			pose(motion, "hindL", rot(-14, 0, 0), load)
			pose(motion, "hindR", rot(-14, 0, 0), load)
			pose(motion, "tail", rot(24, 0, 0), strike)
		else
			motion.root = CFrame.new(0, 0, 0.45 * load - 0.35 * strike) * rot(0, side * 6 * strike, 0)
			pose(motion, "head", rot(16, side * 8, side * 12), load)
			pose(motion, "head", rot(-14, -side * 6, -side * 4), strike)
			pose(motion, "spine", rot(0, side * 6, 0), load)
			pose(motion, if side >= 0 then "foreR" else "foreL", rot(20, 0, 0), load)
			pose(motion, "tail", rot(18, side * 18, 0), strike)
		end
		pose(motion, "earL", rot(-26, 0, 16), load + strike)
		pose(motion, "earR", rot(-26, 0, -16), load + strike)
	end
end

-- E · Explosive tip. One arrow lobbed high (40 up) with a blinking red point, a red reticle on the landing; it lands
-- and a fireball 28 tall goes up (stem and opaque neon ball with a white-hot star core, an oxblood smoke mass behind
-- it, the ExplosiveFireball bake); six cluster bomblets spit from the ball pop in a ring (the Tier 2/3 second set piece).
function Moves.E(st)
	bowLayer(st, "bomb", 40, 1.2)
	local main = partByIndex(st, 1)
	local p2 = partByIndex(st, 2)
	local fp1 = partFootprint(st, main) or st.footprint or {}
	local fp2 = partFootprint(st, p2) or fp1
	local L = floorBelow(vec(fp1.origin) or st.aim or st.origin)
	local R1 = fp1.radius or 22
	local R2 = fp2.radius or 24.2
	local dir, right = fpDir(st, fp1), rightOf(fpDir(st, fp1))
	local landT, clusterT = main.at, p2.at
	if clusterT <= landT then
		clusterT = landT + 0.35
	end
	local trail = trailMesh(st, RED_HOT, 1.1)
	local reticle = mesh(st, "RingTorus", { material = NEON, color = RED_HOT, outline = false, size = Vector3.new(R1, 0.5, R1), cframe = PARK })
	-- Fireball pieces.
	local stem = mesh(st, "PillarColumn", { material = NEON, color = FIRE, outline = true, outlineColor = OXBLOOD, size = Vector3.new(8, 1, 8), cframe = PARK })
	local ball = mesh(st, "SphereShell", { material = NEON, color = FIRE, outline = true, outlineColor = OXBLOOD, size = Vector3.one * 18, cframe = PARK })
	local star = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.new(15, 14, 2), cframe = PARK })
	local smoke = mesh(st, "SphereShell", { material = PLASTIC, color = OXBLOOD, outline = false, transparency = 0.3, size = Vector3.one * 22, cframe = PARK })
	local flame = mesh(st, "StarBurst", { material = NEON, color = RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(30, 28, 2), cframe = PARK })
	local shock = mesh(st, "RingTorus", { material = NEON, color = RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(4, 0.6, 4), cframe = PARK })
	-- The ground mark (kept at Reduced): an oxblood scorch over the whole footprint and a burnt red target rim at its edge.
	local scorch = mesh(st, "ShockDisc", { material = PLASTIC, color = OXBLOOD, outline = false, transparency = 0.4, size = Vector3.new(2 * R1 * 1.02, 0.2, 2 * R1 * 1.02), cframe = PARK })
	local rim = mesh(st, "RingTorus", { material = NEON, color = RED, outline = false, size = Vector3.new(2 * R1 * 0.97, 0.6, 2 * R1 * 0.97), cframe = PARK })
	local exploded = false
	addLayer(st, function(t)
		local from = looseFrom(st)
		-- Flight: a high parabola, the point blinking faster as it falls.
		if t >= st.releaseAt and t < landT then
			local k = window(t, st.releaseAt, landT)
			local top = math.max(from.Y, L.Y) + 40
			local span = L - from
			local function at(x)
				local base = from + span * x
				local yLine = from.Y + span.Y * x
				local y = yLine + (top - math.max(from.Y, L.Y)) * 4 * x * (1 - x)
				return Vector3.new(base.X, y, base.Z)
			end
			local pos, ahead = at(k), at(math.min(1, k + 0.02))
			local v = ahead - pos
			v = if v.Magnitude > 1e-3 then v.Unit else -UP
			st.arrow:PivotTo(CFrame.lookAlong(pos - v * st.arrowLen, v))
			st.arrow:SetAlpha(0)
			local rate = 5 + 20 * k
			st.arrow:SetGlow(if math.floor((t - st.releaseAt) * rate) % 2 == 0 then 1 else 0)
			law11Construct(st.arrow, pos)
			poseTrail(trail, pos - v * st.arrowLen, -v, math.min(10, (pos - from).Magnitude), 1.1, 0.1, law11At(pos))
			stamp(st, "lob", 1)
		elseif t >= landT then
			st.arrow:SetAlpha(1)
			if trail then
				free(st, trail)
				trail = nil
			end
		end
		-- Reticle: blinks on the landing through the flight.
		if reticle then
			if t >= st.releaseAt and t < landT + 0.2 then
				local blink = if math.floor((t - st.releaseAt) * (6 + 14 * window(t, st.releaseAt, landT))) % 2 == 0 then 0.35 else 0.8
				reticle:SetSize(Vector3.new(R1 * (1.2 - 0.3 * window(t, st.releaseAt, landT)), 0.5, R1 * (1.2 - 0.3 * window(t, st.releaseAt, landT))))
				reticle:PivotTo(CFrame.new(L + UP * 0.35))
				reticle:SetTransparency(fadeTo(clamp01(blink + window(t, landT, landT + 0.2)), warningOpacity(L)))
			else
				hide(reticle)
			end
		end
		if t < landT then
			hide(stem)
			hide(ball)
			hide(star)
			hide(smoke)
			hide(flame)
			hide(shock)
			-- The landing is marked from release: a faint target disc and rim under the reticle (the ground mark to come).
			if t >= st.releaseAt and scorch and rim then
				local mk = window(t, st.releaseAt, landT)
				scorch:SetSize(Vector3.new(2 * R1 * 0.6, 0.2, 2 * R1 * 0.6))
				scorch:PivotTo(CFrame.new(L + UP * 0.12))
				scorch:SetTransparency(fadeTo(0.88 - 0.2 * mk, warningOpacity(L)))
				rim:SetSize(Vector3.new(2 * R1 * 0.6, 0.5, 2 * R1 * 0.6))
				rim:PivotTo(CFrame.new(L + UP * 0.2))
				rim:SetTransparency(fadeTo(0.8 - 0.2 * mk, warningOpacity(L)))
			else
				hide(scorch)
				hide(rim)
			end
			return true
		end
		if not exploded then
			exploded = true
			cue("Fireball", st, L)
			local cam0 = Workspace.CurrentCamera
			local away0 = if cam0 then unitFlat(L - cam0.CFrame.Position, dir) else dir
			-- The hero bake first, so it always gets the cast's emitters. Reduced Effects (8 emitters) keeps the fireball
			-- bake whole and drops only the secondary rings and dust; the hero meshes (stem, ball, star core, flame crown,
			-- oxblood smoke) are the same size at both qualities.
			speciesBurst(st, "ExplosiveFireball", { at = CFrame.new(L + away0 * 8), size = 46, lifetime = 1.3, color = FIRETINT })
			if st.quality == "Full" then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(L), size = 2 * R1, lifetime = 0.7, color = REDTINT })
				burst(st, "Impact", "CraterRim", { at = CFrame.new(L), size = 18, lifetime = 1.2, color = REDTINT })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(L), size = 2 * R1, lifetime = 1.0, color = REDTINT })
			end
		end
		local k = window(t, landT, st.tailUntil)
		local grow = easeOut(window(t, landT, landT + 0.16), 2.2)
		local rise = easeOut(window(t, landT, landT + 0.35), 2)
		local fade = smooth(window(t, landT + 0.55, st.tailUntil - 0.05))
		local radius = 12 * grow * (1 + 0.08 * window(t, landT + 0.16, landT + 0.5)) * (1 - 0.25 * fade)
		local centreY = 6 + 9 * rise + 2 * fade
		-- The column leans away from the follow camera (up to 7 studs at the ball), so a close landing keeps the ball in frame.
		local camNow = Workspace.CurrentCamera
		local away = if camNow then unitFlat(L - camNow.CFrame.Position, dir) else dir
		local centre = L + UP * centreY + away * (14 * rise)
		local law = law11At(L)
		local camera = Workspace.CurrentCamera
		local toCam = if camera then unitFlat(camera.CFrame.Position - centre, -dir) else -dir
		if stem then
			local reach = (centre - L)
			local h = math.max(0.3, reach.Magnitude - radius * 0.4)
			local w = 11 * (1 - 0.4 * k) * grow
			stem:SetSize(Vector3.new(math.max(0.3, w), h, math.max(0.3, w)))
			stem:PivotTo(alongY(L, reach))
			stem:SetTransparency(fadeTo(clamp01(fade ^ 0.8), law))
		end
		if ball then
			ball:SetSize(Vector3.one * math.max(0.3, 2 * radius))
			ball:PivotTo(CFrame.new(centre) * CFrame.Angles(0, -t * 2, 0))
			ball:SetColor(CORE:Lerp(FIRE, smooth(window(t, landT, landT + 0.2))))
			ball:SetTransparency(fadeTo(clamp01(fade), law))
		end
		if star then
			local s = 15 * grow * (1 - 0.5 * fade)
			star:SetSize(Vector3.new(s, s * 0.93, 2))
			star:PivotTo(CFrame.lookAlong(centre + toCam * (radius + 0.6), -toCam) * CFrame.Angles(0, 0, t * 2))
			star:SetTransparency(fadeTo(clamp01(window(t, landT + 0.3, landT + 0.9)), law))
		end
		if flame then
			-- The explosion's red flame crown behind the ball (the silhouette that reads as a blast).
			local fs = 40 * grow * (1 - 0.4 * fade)
			flame:SetSize(Vector3.new(fs, fs * 0.93, 2))
			flame:PivotTo(CFrame.lookAlong(centre - toCam * 1.5, -toCam) * CFrame.Angles(0, 0, -t * 1.5))
			flame:SetTransparency(fadeTo(clamp01(fade ^ 0.7), law))
		end
		if smoke then
			smoke:SetSize(Vector3.one * math.max(0.3, 2 * radius * 1.3 + 6 * k))
			smoke:PivotTo(CFrame.new(centre - toCam * (radius * 0.55) + UP * (2 + 4 * k)))
			smoke:SetTransparency(fadeTo(clamp01(0.3 + 0.7 * window(t, landT + 0.7, st.tailUntil)), law))
		end
		if shock then
			local s = window(t, landT, landT + 0.38)
			local rr = 4 + (R1 * 0.95 - 4) * easeOut(s, 2.2)
			shock:SetSize(Vector3.new(2 * rr, 1.4 * (1 - s) + 0.3, 2 * rr))
			shock:PivotTo(CFrame.new(L + UP * 0.5))
			shock:SetTransparency(fadeTo(clamp01(s ^ 1.6), law))
		end
		if scorch then
			scorch:SetSize(Vector3.new(2 * R1 * 1.02 * (0.5 + 0.5 * grow), 0.2, 2 * R1 * 1.02 * (0.5 + 0.5 * grow)))
			scorch:PivotTo(CFrame.new(L + UP * 0.12))
			scorch:SetTransparency(fadeTo(clamp01(0.35 + 0.65 * k ^ 2), law))
		end
		if rim then
			local rk = easeOut(window(t, landT, landT + 0.12), 2)
			rim:SetSize(Vector3.new(2 * R1 * 0.97 * (0.6 + 0.4 * rk), 0.6, 2 * R1 * 0.97 * (0.6 + 0.4 * rk)))
			rim:PivotTo(CFrame.new(L + UP * 0.2))
			rim:SetTransparency(fadeTo(clamp01(0.15 + 0.85 * k ^ 1.5), law))
		end
		stamp(st, "fireball", (centreY + radius) * (1 - fade))
		return t < st.tailUntil
	end)
	-- Cluster bomblets: spat from the ball at landT + 0.08, they land on a ring and pop at the second part.
	for i = 1, 6 do
		local a = (i - 1) * math.pi / 3 + math.pi / 6
		local q = floorBelow(L + (dir * math.cos(a) + right * math.sin(a)) * math.min(15, R2 - 8))
		local bomb = newKit(st, "Bomblet", RED_HOT, NEON, BALL)
		bomb.Size = Vector3.one * 2.2
		local pop = mesh(st, "StarBurst", { material = NEON, color = RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(9, 8.4, 1.2), cframe = PARK })
		local col = mesh(st, "PillarColumn", { material = NEON, color = AMBER, outline = false, size = Vector3.new(2.5, 1, 2.5), cframe = PARK })
		local popped = false
		addLayer(st, function(t)
			local t0 = landT + 0.08
			if t < t0 then
				bomb.Transparency = 1
				hide(pop)
				hide(col)
				return true
			end
			local law = law11At(q)
			if t < clusterT then
				local k = window(t, t0, clusterT)
				local start = L + UP * 18
				local pos = start:Lerp(q + UP * 1, k) + UP * (8 * 4 * k * (1 - k))
				bomb.CFrame = CFrame.new(pos)
				bomb.Transparency = fadeTo(0, law)
				bomb.Color = if math.floor(t * 20 + i) % 2 == 0 then RED_HOT else CORE
				return true
			end
			bomb.Transparency = 1
			if not popped then
				popped = true
				if i == 1 then
					cue("Cluster", st, q)
				end
				if st.quality == "Full" and i % 2 == 1 then
					burst(st, "Energy", "EnergyImpact", { at = CFrame.new(q + UP * 2), size = 10, lifetime = 0.45, color = FIRETINT })
				end
			end
			local k = window(t, clusterT, clusterT + 0.4)
			local g = easeOut(window(t, clusterT, clusterT + 0.06), 2)
			local camera = Workspace.CurrentCamera
			local toCam = if camera then unitFlat(camera.CFrame.Position - q, -dir) else -dir
			if pop then
				pop:SetSize(Vector3.new(9, 8.4, 1.2) * (0.4 + 0.6 * g))
				pop:PivotTo(CFrame.lookAlong(q + UP * 4, -toCam))
				pop:SetTransparency(fadeTo(clamp01(k ^ 1.3), law))
			end
			if col then
				col:SetSize(Vector3.new(2.5 * (1 - 0.6 * k), math.max(0.2, 9 * g), 2.5 * (1 - 0.6 * k)))
				col:PivotTo(CFrame.new(q))
				col:SetTransparency(fadeTo(clamp01(k * 1.2), law))
			end
			stamp(st, "cluster", 9 * g * (1 - k))
			if k >= 1 then
				free(st, pop)
				free(st, col)
				return false
			end
			return true
		end)
	end
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.05))
		local recoil = envelope(t, st.releaseAt - 0.03, st.releaseAt + 0.45, 0.05, 0.35)
		local watch = envelope(t, st.releaseAt + 0.2, st.tailUntil, 0.25, 0.4)
		local flinch = envelope(t, landT, landT + 0.5, 0.05, 0.4)
		local rear = load * (1 - smooth(window(t, st.releaseAt + 0.15, st.releaseAt + 0.6)))
		motion.rootPivot = Vector3.new(0, 0, 2.6)
		motion.root = CFrame.new(0, 1.0 * rear, 0.4 * recoil) * rot(30 * rear - 6 * flinch, 0, 0)
		pose(motion, "head", rot(34, 0, 0), rear)
		pose(motion, "head", rot(-10, 0, 0), recoil)
		pose(motion, "head", rot(14, 0, 0), watch)
		pose(motion, "foreL", rot(70, 0, 0), rear)
		pose(motion, "foreR", rot(62, 0, 0), rear)
		pose(motion, "hindL", rot(-16, 0, 0), rear)
		pose(motion, "hindR", rot(-16, 0, 0), rear)
		pose(motion, "tail", rot(38, 0, 0), rear + flinch)
		pose(motion, "earL", rot(-40, 0, 24), flinch)
		pose(motion, "earR", rot(-40, 0, -24), flinch)
	end
end

-- F · Net arrow. The arrow arcs over the pack and bursts 20 up into a net of light: bowstring-white radial ropes and
-- signal-red rings that drop over the disc and drape into a tent 14 tall, pinned at the rim by twelve glowing stakes.
-- An oxblood haze cone hangs under the ropes (secondary). Stun.
function Moves.F(st)
	bowLayer(st, "net", 26)
	local part = partByIndex(st, 1)
	local fp = partFootprint(st, part) or st.footprint or {}
	local C = floorBelow(vec(fp.origin) or st.aim or st.origin)
	local R = (fp.radius or 16) * 0.96
	local dir = fpDir(st, fp)
	local landT = part.at
	local burstT = landT - math.min(0.14, (landT - st.releaseAt) * 0.45)
	local N = 12
	local ringF = { 0.36, 0.7, 1.0 }
	local radial, rings, knots, stakes = {}, {}, {}, {}
	for i = 1, N do
		local function rope(name, color)
			return newKit(st, name, color, NEON, BLOCK, "BeamCylinder", "net")
		end
		radial[i] = { rope("Rope", STRING), rope("Rope", STRING), rope("Rope", STRING) }
		rings[i] = { rope("Ring", RED_HOT), rope("Ring", RED_HOT), rope("Ring", RED) }
		knots[i] = newKit(st, "Knot", CORE, NEON, BALL, nil, "net")
		knots[i].Size = Vector3.one * 0.9
		stakes[i] = rope("Stake", RED_HOT)
	end
	local apexGem = newKit(st, "NetApex", CORE, NEON, BALL, nil, "net")
	local haze = mesh(st, "ConeShock", { material = PLASTIC, color = OXBLOOD, outline = false, transparency = 0.6, size = Vector3.new(2 * R, 14, 2 * R), cframe = PARK })
	local trail = trailMesh(st, STRING, 0.7)
	local burstDone, landed = false, false
	local bundleAt = nil
	addLayer(st, function(t)
		if t < st.releaseAt then
			return true
		end
		local from = looseFrom(st)
		local B = C + UP * 20
		if t < burstT then
			local k = window(t, st.releaseAt, burstT)
			local span = B - from
			local pos = from + span * k + UP * (4 * 4 * k * (1 - k))
			local v = span + UP * (16 * (1 - 2 * k))
			v = if v.Magnitude > 1e-3 then v.Unit else UP
			st.arrow:PivotTo(CFrame.lookAlong(pos - v * st.arrowLen, v))
			st.arrow:SetAlpha(0)
			law11Construct(st.arrow, pos)
			poseTrail(trail, pos - v * st.arrowLen, -v, math.min(12, (pos - from).Magnitude), 0.7, 0.15, law11At(pos))
			stamp(st, "netArrow", 1)
			-- The net rides the arrow head as a bundle of light (every rope already drawn) until it bursts.
			bundleAt = pos + v * 0.6
		else
			bundleAt = nil
		end
		if not bundleAt then
			st.arrow:SetAlpha(1)
			if trail then
				free(st, trail)
				trail = nil
			end
		end
		if not bundleAt and not burstDone then
			burstDone = true
			cue("NetBurst", st, B)
			burst(st, "Energy", "Starburst", { at = cameraFacing(B), size = 16, lifetime = 0.35, color = { emissive = STRING, core = CORE, dark = OXBLOOD } })
		end
		if not bundleAt and t >= landT and not landed then
			landed = true
			cue("NetPin", st, C)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 2 * R, lifetime = 0.6, color = REDTINT })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(C + UP * 6), size = 14, lifetime = 0.5, color = { emissive = STRING, core = CORE, dark = OXBLOOD } })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 2 * R, lifetime = 0.8, color = REDTINT })
			end
		end
		-- Shape: opens flat at 20 up, drops, drapes; a settle bounce after the pin.
		local k = easeOut(window(t, burstT, landT), 1.7)
		local settle = if t > landT then 0.9 * math.sin((t - landT) * 18) * math.exp(-(t - landT) * 7) else 0
		local rr = R * (0.22 + 0.78 * k)
		local rimH = 20 * (1 - k) + 0.35 * k
		local apexH = 20 * (1 - k) + 14 * k + 1.2 * (1 - k) + settle
		local Cn = C
		if bundleAt then
			Cn, rr, rimH, apexH = bundleAt - UP * 0.7, 0.9, 0, 1.5
		end
		local out = smooth(window(t, st.tailUntil - 0.4, st.tailUntil - 0.02))
		local pulse = 0.5 + 0.5 * math.sin(t * 16)
		local A = Cn + UP * apexH
		local parts, frames = {}, {}
		local function put(p, a, b, w, base)
			local cf, size = segment(a, b, w)
			p.Size = size
			table.insert(parts, p)
			table.insert(frames, cf)
			p.Transparency = fadeTo(clamp01(base + out), law11At((a + b) * 0.5))
		end
		local points = {}
		for i = 1, N do
			local a = (i - 1) / N * math.pi * 2 + math.pi / N
			local rim = Cn + Vector3.new(math.cos(a), 0, math.sin(a)) * rr + UP * rimH
			local row = {}
			for j, f in ringF do
				local p = A:Lerp(rim, f)
				local sag = 1.1 * math.sin(math.pi * f) * (0.4 + 0.6 * k)
				row[j] = p - UP * sag * (if j < #ringF then 1 else 0)
			end
			points[i] = row
		end
		for i = 1, N do
			local row = points[i]
			put(radial[i][1], A, row[1], 0.5, 0)
			put(radial[i][2], row[1], row[2], 0.5, 0)
			put(radial[i][3], row[2], row[3], 0.5, 0)
			local nextRow = points[i % N + 1]
			for j = 1, 3 do
				put(rings[i][j], row[j], nextRow[j], if j == 3 then 0.6 else 0.42, 0)
			end
			knots[i].CFrame = CFrame.new(row[2])
			knots[i].Color = CORE:Lerp(RED_HOT, pulse)
			knots[i].Transparency = fadeTo(clamp01(out), law11At(row[2]))
			-- Stakes: driven in at the rim as it lands, leaning out.
			local rimP = row[3]
			local driven = easeOut(window(t, landT - 0.03, landT + 0.08), 2)
			local base = Vector3.new(rimP.X, C.Y, rimP.Z)
			local outward = flat(rimP - C)
			outward = if outward.Magnitude > 1e-3 then outward.Unit else dir
			put(stakes[i], base - UP * 0.4, base + UP * (3.2 * driven + 0.05) + outward * 0.8 * driven, 0.55, if driven > 0 then 0 else 1)
		end
		apexGem.Size = Vector3.one * (1.6 + 0.4 * pulse)
		table.insert(parts, apexGem)
		table.insert(frames, CFrame.new(A))
		apexGem.Transparency = fadeTo(clamp01(out), law11At(A))
		bulkMove(parts, frames)
		if haze and bundleAt then
			hide(haze)
		elseif haze then
			haze:SetSize(Vector3.new(2 * rr, math.max(0.3, apexH - rimH), 2 * rr))
			haze:PivotTo(CFrame.new(A) * CFrame.Angles(math.pi, 0, 0))
			haze:SetTransparency(fadeTo(clamp01(0.6 + 0.4 * out), law11At(C)))
		end
		stamp(st, "net", apexH * (1 - out))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.3)
		local hop = envelope(t, st.releaseAt - 0.02, st.releaseAt + 0.3, 0.06, 0.24)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.5 * load + 0.9 * hop, 0.3 * load) * rot(-6 * load + 10 * hop, 0, 0)
		pose(motion, "head", rot(22, 0, 0), load)
		pose(motion, "head", rot(-6, 0, 0), strike)
		pose(motion, "foreL", rot(-18, 0, 0), load)
		pose(motion, "foreR", rot(-18, 0, 0), load)
		pose(motion, "foreL", rot(30, 0, 0), hop)
		pose(motion, "foreR", rot(30, 0, 0), hop)
		pose(motion, "hindL", rot(-24, 0, 0), hop)
		pose(motion, "hindR", rot(-24, 0, 0), hop)
		pose(motion, "tail", rot(30, 0, 0), strike)
		pose(motion, "earL", rot(-20, 0, 30), load)
		pose(motion, "earR", rot(-20, 0, -30), load)
		local _ = recover
	end
end

-- R · Boxing glove. An arrow with a red glove 8 across on its tip punches the whole lane: the glove rides a red punch
-- front 17 tall that spans the lane (the hero), leaving three afterimage gloves hanging along it; three more fronts
-- follow 0.3 s apart (each re-punch carries the pack another 18 studs; Push clamps at 18) and pop the afterimages as
-- they pass. Each front ends in an impact column 17 tall at the lane end. Every front is drawn on its own part's lane
-- and sweep clock (law 10).
function Moves.R(st)
	bowLayer(st, "glove", 4)
	local fronts = {}
	for _, part in st.parts do
		if not part.source then
			table.insert(fronts, part)
		end
	end
	table.sort(fronts, function(a, b)
		return a.at < b.at
	end)
	local fp0 = partFootprint(st, fronts[1] or { index = 1 }) or st.footprint or {}
	local dir = fpDir(st, fp0)
	-- The glove on the nocked arrow, growing to 8 across at release.
	local gloves = {}
	for i, part in fronts do
		local g = construct(st, GLOVE, 8, if i == 1 then "Glove" else "GloveEcho", OXBLOOD)
		g:SetAlpha(1)
		local fp = partFootprint(st, part) or fp0
		gloves[i] = {
			glove = g, part = part, fp = fp,
			origin = vec(fp.origin) or st.origin, length = fp.length or 95, width = fp.width or 26,
			dur = (part.sweep and part.sweep.duration) or 0.45,
			wall = mesh(st, "WaveFront", { material = NEON, color = RED, outline = true, outlineColor = OXBLOOD, size = Vector3.new(24, 17, 6), cframe = PARK }),
			core = mesh(st, "WaveFront", { material = NEON, color = CORE, outline = false, size = Vector3.new(16, 11.5, 4), cframe = PARK }),
			column = mesh(st, "PillarColumn", { material = NEON, color = RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(8, 1, 8), cframe = PARK }),
			columnCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(3.4, 1, 3.4), cframe = PARK }),
		}
	end
	local echoes = {}
	for i, f in { 0.3, 0.55, 0.8 } do
		local e = construct(st, GLOVE, 7.5, "GloveAfterimage")
		e:SetAlpha(1)
		echoes[i] = { glove = e, f = f, shown = false, popAt = nil }
	end
	local floorStrip = newPart(st, "PunchStrip", RED, NEON)
	local shaft = trailMesh(st, CORE, 0.9)
	local speedFired = false
	local WALL_Z = 1.799 -- WaveFront: pivot-to-front distance per unit of Size.Z (MeshKit pivot and box)
	addLayer(st, function(t)
		local from, aim = looseFrom(st)
		local main = gloves[1]
		if not main then
			return false
		end
		local alive = t < st.tailUntil
		-- Before release: the glove sits on the nocked arrow, growing from 2.4 to 8 across over the draw.
		if t < st.releaseAt then
			local k = smooth(window(t, st.windupAt, st.releaseAt))
			if st.nock then
				main.glove:SetScale(2.4 + 3.6 * k)
				main.glove:PivotTo(CFrame.lookAlong(st.nock + (st.aim3 or dir) * (st.arrowLen + 1.2 + 2 * k), st.aim3 or dir))
				main.glove:SetAlpha(if t < st.windupAt + 0.03 then 1 else 0)
				law11Construct(main.glove, st.nock)
			end
			for i = 2, #gloves do
				gloves[i].glove:SetAlpha(1)
			end
			return true
		end
		if not speedFired then
			speedFired = true
			cue("GloveLoose", st, from)
			if st.quality == "Full" then
				burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(from, dir), size = 12, lifetime = 0.35, direction = dir, color = REDTINT })
			end
		end
		st.arrow:SetAlpha(1)
		for i, g in gloves do
			local part = g.part
			local laneStart = floorBelow(g.origin)
			local d, gpos
			local live = false
			if i == 1 and t < part.at then
				-- Release to the first damaging frame: from the nock to the lane start.
				local k = window(t, st.releaseAt, part.at)
				gpos = from:Lerp(laneStart + UP * 6, k)
				d = 0
				g.glove:SetScale(8)
				live = true
			elseif t >= part.at then
				local k = window(t, part.at, part.at + g.dur)
				d = g.length * k
				-- Down from height across the lane (an arc, not an end-on dot): high and off to the side at the
				-- start, punching level at mid-lane.
				local side = if i % 2 == 0 then -1 else 1
				local lift = 7 * (1 - smooth(math.min(1, k * 2.2)))
				gpos = laneStart + dir * math.max(0, d - 2.5) + UP * (6 + lift) + rightOf(dir) * side * (g.width * 0.22) * (1 - smooth(math.min(1, k * 2.2)))
				live = k < 1
			end
			local wallOut = if t >= part.at then window(t, part.at + g.dur, part.at + g.dur + 0.18) else 1
			if gpos then
				local recoil = if i > 1 then 0.75 else 1
				g.glove:SetScale(8 * recoil)
				-- Three-quarter turn so the glove shows its side and cuff to the follow camera.
				local yaw = if i % 2 == 0 then -68 else 68
				g.glove:PivotTo(CFrame.lookAlong(gpos, dir) * rot(-8, yaw, (t - part.at) * (if i % 2 == 0 then 40 else -40)))
				local gone = if live then 0 else window(t, part.at + g.dur, part.at + g.dur + 0.12)
				g.glove:SetAlpha(if i == 1 then gone else math.max(0.35, gone))
				g.glove:SetGlow(if t >= part.at then 0.35 + 0.4 * (1 - wallOut) else 0.1)
				law11Construct(g.glove, gpos)
				stamp(st, if i == 1 then "glove" else "gloveEcho", 8 * (1 - gone))
			else
				g.glove:SetAlpha(1)
			end
			-- The punch front: a red wall 17 tall across the lane, its front edge at the glove.
			if t >= part.at and wallOut < 1 then
				local front = laneStart + dir * d
				local w = math.min(24, g.width * 0.94)
				local law = law11At(front)
				-- The front rises from 7 to 17 over the first third of the lane, so the mass near the camera stays low
				-- (no arch filling the view behind the caster) and the 17-tall front reads out on the field.
				local grow = 0.41 + 0.59 * smooth(math.min(1, d / (g.length * 0.33)))
				local near = 1 - smooth(window(d, 10, 22)) -- 1 while the front is still close to the caster
				if g.wall then
					local sz = Vector3.new(w, 17 * grow, 6)
					g.wall:SetSize(sz)
					g.wall:PivotTo(CFrame.lookAlong(front - dir * (WALL_Z * sz.Z), dir))
					g.wall:SetTransparency(fadeTo(clamp01(0.08 + 0.3 * (1 - grow) / 0.59 + near + wallOut), law))
				end
				if g.core then
					local sz = Vector3.new(w * 0.66, 11.5 * grow, 4)
					g.core:SetSize(sz)
					g.core:PivotTo(CFrame.lookAlong(front + dir * 0.4 - dir * (WALL_Z * sz.Z), dir))
					g.core:SetTransparency(fadeTo(clamp01(0.2 + near + wallOut), law))
				end
				stamp(st, "punchFront", 17 * grow * (1 - wallOut))
			else
				hide(g.wall)
				hide(g.core)
			end
			-- Impact column where the front stops.
			local stopT = part.at + g.dur
			if t >= stopT then
				local endP = floorBelow(laneStart + dir * g.length)
				local k = window(t, stopT, stopT + 0.42)
				local gk = easeOut(window(t, stopT, stopT + 0.06), 2)
				local law = law11At(endP)
				if not g.popped then
					g.popped = true
					cue("PunchStop", st, endP)
					burst(st, "Energy", "Starburst", { at = cameraFacing(endP + UP * 7), size = 14, lifetime = 0.35, color = REDTINT })
				end
				if g.column then
					g.column:SetSize(Vector3.new(8 * (1 - 0.5 * k), math.max(0.2, 17 * gk), 8 * (1 - 0.5 * k)))
					g.column:PivotTo(CFrame.new(endP))
					g.column:SetTransparency(fadeTo(clamp01(k ^ 1.3), law))
				end
				if g.columnCore then
					g.columnCore:SetSize(Vector3.new(3.4 * (1 - 0.6 * k), math.max(0.2, 17.6 * gk), 3.4 * (1 - 0.6 * k)))
					g.columnCore:PivotTo(CFrame.new(endP))
					g.columnCore:SetTransparency(fadeTo(clamp01(k * 1.4), law))
				end
				stamp(st, "punchColumn", 17 * gk * (1 - k))
				if k >= 1 then
					free(st, g.column)
					free(st, g.columnCore)
					g.column, g.columnCore = nil, nil
				end
			else
				hide(g.column)
				hide(g.columnCore)
			end
		end
		-- The shaft behind the first glove while it flies.
		if shaft then
			local g = main
			local k = window(t, main.part.at, main.part.at + main.dur)
			if t < main.part.at + main.dur then
				local gp = g.glove.frame.Position
				-- The arrow shaft behind the glove, 16 long, climbing back toward the bow so it reads in perspective.
				poseTrail(shaft, gp - dir * 3, (-dir * 0.92 + UP * 0.38).Unit, 16, 0.9, 0.05, law11At(gp))
			else
				free(st, shaft)
				shaft = nil
			end
			local _ = k
		end
		-- Afterimages: hung where the first glove passes, flash as each later front passes, burst on the last.
		local laneStart = floorBelow(main.origin)
		for _, e in echoes do
			local at = laneStart + dir * (main.length * e.f) + UP * 6
			local passT = main.part.at + main.dur * e.f
			if t >= passT then
				local lastPass = gloves[#gloves].part.at + gloves[#gloves].dur * e.f
				local flash = 0
				for i = 2, #gloves do
					local pt = gloves[i].part.at + gloves[i].dur * e.f
					flash = math.max(flash, envelope(t, pt - 0.02, pt + 0.12, 0.02, 0.1))
				end
				local burstK = window(t, lastPass, lastPass + 0.2)
				e.glove:SetScale(7.5 * (1 + 0.6 * burstK))
				e.glove:PivotTo(CFrame.lookAlong(at, dir))
				e.glove:SetAlpha(clamp01(0.5 - 0.3 * flash + burstK))
				e.glove:SetGlow(0.5 + 0.5 * flash)
				law11Construct(e.glove, at)
				if t >= lastPass and not e.popped then
					e.popped = true
					if st.quality == "Full" then
						burst(st, "Energy", "SparkShower", { at = CFrame.new(at), size = 10, lifetime = 0.4, color = REDTINT })
					end
				end
				stamp(st, "afterimage", 1 - burstK)
			else
				-- Before its station the afterimage trails the flying glove (a stacked echo of the punch).
				local gp = main.glove.frame.Position
				local back = gp - dir * (5 + 4.5 * e.f * 3) + UP * (1.2 * e.f)
				e.glove:SetScale(7.5 * (0.85 - 0.15 * e.f))
				e.glove:PivotTo(CFrame.lookAlong(back, dir) * rot(0, 60, 0))
				e.glove:SetAlpha(0.45 + 0.35 * e.f)
				e.glove:SetGlow(0.6)
				law11Construct(e.glove, back)
				stamp(st, "afterimage", 0.5)
			end
		end
		-- Floor strip along the lane: lit as the first front passes, fading through the tail.
		do
			local k = window(t, main.part.at, main.part.at + main.dur)
			local out = window(t, gloves[#gloves].part.at + gloves[#gloves].dur, st.tailUntil)
			local len = math.max(0.2, main.length * k)
			local base = laneStart + dir * (len * 0.5)
			floorStrip.Size = Vector3.new(main.width * 0.7, 0.12, len)
			floorStrip.CFrame = CFrame.lookAlong(base + UP * 0.1, dir)
			floorStrip.Transparency = fadeTo(clamp01(0.5 + 0.5 * out), law11At(base))
		end
		return alive
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.04))
		local punch = envelope(t, st.releaseAt - 0.04, st.releaseAt + 0.35, 0.05, 0.3)
		local nods = 0
		for i = 2, #fronts do
			nods = math.max(nods, envelope(t, fronts[i].at - 0.05, fronts[i].at + 0.2, 0.05, 0.15))
		end
		motion.rootPivot = Vector3.new(0, 0, 2.4)
		motion.root = CFrame.new(0, -0.5 * load * (1 - punch), 1.4 * load * (1 - punch) - 1.5 * punch) * rot(-10 * load * (1 - punch) - 6 * punch, 0, 0)
		pose(motion, "head", rot(-14, 0, 0), load)
		pose(motion, "head", rot(-26, 0, 0), punch)
		pose(motion, "head", rot(-12, 0, 0), nods)
		pose(motion, "foreL", rot(-30, 0, 0), punch)
		pose(motion, "foreR", rot(-30, 0, 0), punch)
		pose(motion, "hindL", rot(26, 0, 0), load)
		pose(motion, "hindR", rot(26, 0, 0), load)
		pose(motion, "hindL", rot(-24, 0, 0), punch)
		pose(motion, "hindR", rot(-24, 0, 0), punch)
		pose(motion, "tail", rot(-26, 0, 0), load)
		pose(motion, "tail", rot(36, 0, 0), punch)
		pose(motion, "earL", rot(-36, 0, 10), load)
		pose(motion, "earR", rot(-36, 0, -10), load)
	end
end

-- ── Q set piece: the signal grade (one per client; a second Q extends it) ───────────────────────────────
local signalSky = nil

local function acquireSky(st)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if signalSky and not signalSky.done then
		if st.tailUntil > signalSky.untilAt then
			signalSky.untilAt = st.tailUntil
			signalSky.castId = st.castId
		end
		signalSky.reused = (signalSky.reused or 0) + 1
		return signalSky
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S34SignalGrade"
	grade.Enabled = true
	grade.TintColor = Color3.new(1, 1, 1)
	grade.Parent = game:GetService("Lighting")
	-- Timed on the owning cast's clock (hit-stop and the gate's frozen holds keep the grade with the cast).
	signalSky = { grade = grade, startAt = st.windupAt, untilAt = st.tailUntil, darkAt = st.releaseAt, castId = st.castId }
	return signalSky
end

local function stepSky(now)
	local sk = signalSky
	if not sk or sk.done then
		return
	end
	if casts[sk.castId] then
		now = clockOf(sk.castId)
	end
	if now > sk.untilAt + 0.05 then
		sk.done = true
		sk.grade:Destroy()
		signalSky = nil
		return
	end
	local k = smooth(window(now, sk.startAt + 0.3, sk.darkAt + 0.3)) * (1 - smooth(window(now, sk.untilAt - 0.8, sk.untilAt)))
	sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 220, 216), k)
	sk.grade.Brightness = -0.12 * k
	sk.grade.Contrast = 0.18 * k
	sk.grade.Saturation = 0.1 * k
end

-- Q · Arrow storm. It rears and fires one arrow into the sky; at the top it bursts into a signal flare that hangs and
-- lights the field red while the grade darkens toward oxblood. A thousand arrows answer it: a slanted sheet of falling
-- arrow streaks (sky to floor, leaning across the field) sweeps the whole disc for 2 s over the ArrowRain bake, and
-- every arrow sticks and glows where it lands. The last arrow, 40 long, plunges into the centre; every arrow on the
-- field detonates in a ripple outward and a red pillar 55 tall erupts at the centre (Tier 3 second phase).
function Moves.Q(st)
	bowLayer(st, "flare", 72)
	local parts = {}
	for _, part in st.parts do
		if not part.source then
			table.insert(parts, part)
		end
	end
	table.sort(parts, function(a, b)
		return a.at < b.at
	end)
	local first = parts[1] or { index = 1, at = st.contactAt }
	local final = parts[#parts] or first
	local fp = partFootprint(st, first) or st.footprint or {}
	local C = floorBelow(vec(fp.origin) or st.aim or st.origin)
	local R = (fp.radius or 40) * 0.95
	local dir = fpDir(st, fp)
	local right = rightOf(dir)
	local rainStart = first.at
	local rainEnd = rainStart + 2.0
	local finalT = final.at
	local full = st.quality == "Full"
	local sky = acquireSky(st)
	local poolSky = tostring(st.castId)
	local _ = sky
	-- Fall direction: steep, leaning across the field toward the caster's right (the slanted sheet).
	local FALL = (-UP * 0.9 + right * 0.42 + dir * 0.08).Unit
	local FALL_H = 58
	local STREAK_LEN = 56
	local nStreaks = if full then 40 else 18
	local streaks = {}
	for i = 1, nStreaks do
		streaks[i] = {
			bar = mesh(st, "BeamCylinder", { material = NEON, color = if i % 2 == 0 then CORE else RED, outline = false, size = Vector3.new(0.8, STREAK_LEN, 0.8), cframe = PARK }),
			head = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(1.3, 7, 1.3), cframe = PARK }),
			period = 0.4 + 0.12 * hash(i * 1.7),
			seed = hash(i * 3.3),
			lastCycle = nil,
			band = i % 2 == 0, -- band streaks ride the sweeping sheet; the rest fall anywhere on the field
		}
	end
	-- Stuck arrows (legacy29 p3, 11 Dec: the "pool cap 120/50" item). Each stuck arrow's glowing shaft is a Beam (no part;
	-- Full 150 / Reduced 60 as before), and its detonation ball is a SphereShell taken from the cast's own pool as the
	-- arrow detonates and handed back when the ball has faded (0.3 s), so only the balls alive at once count against the
	-- per-cast cap. When the pool refuses, the oldest live ball is recycled (it is the most faded). No second pool id.
	local maxStuck = if full then 150 else 60
	local stuck = {}
	local stuckFree = {}
	st.attachments = st.attachments or {}
	for i = 1, maxStuck do
		local a0, a1 = attachment(PARK.Position), attachment(PARK.Position)
		table.insert(st.attachments, a0)
		table.insert(st.attachments, a1)
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = a0, a1
		b.LightEmission, b.LightInfluence = 1, 0
		b.Width0, b.Width1 = 0.55, 0.4
		b.FaceCamera = true
		b.Segments = 1
		b.Color = ColorSequence.new(CORE)
		b.Transparency = NumberSequence.new(1)
		b.Enabled = false
		b.Parent = a0
		stuckFree[i] = { a0 = a0, a1 = a1, beam = b }
	end
	local balls = {} -- live detonation balls, oldest first
	local function takeBall(a)
		local h = mesh(st, "SphereShell", { material = NEON, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
		if not h and #balls > 0 then
			local old = table.remove(balls, 1)
			h, old.ball, old.ballDone = old.ball, nil, true
		end
		if h then
			a.ball = h
			table.insert(balls, a)
		end
	end
	local function dropBall(a)
		local h = a.ball
		a.ball, a.ballDone = nil, true
		local i = table.find(balls, a)
		if i then
			table.remove(balls, i)
		end
		free(st, h)
	end
	local function band(t)
		return -R * 0.92 + 1.84 * R * clamp01((t - rainStart) / 2.0)
	end
	local function landingFor(s, cycle, landT)
		local h1 = hash(cycle * 7.13 + s.seed * 91)
		local h2 = hash(cycle * 3.71 + s.seed * 57)
		local lat = if s.band then band(landT) + (h1 - 0.5) * 14 else (h1 - 0.5) * 2 * R
		local fwd = (h2 - 0.5) * 2 * R
		local d = math.sqrt(lat * lat + fwd * fwd)
		if d > R then
			lat, fwd = lat * R / d, fwd * R / d
		end
		return C + right * lat + dir * fwd
	end
	local function stick(p, at)
		local slot = table.remove(stuckFree)
		if not slot then
			return
		end
		slot.pos = p
		slot.at = at
		slot.det = finalT + 0.04 + 0.32 * clamp01(flat(p - C).Magnitude / R)
		slot.frame = CFrame.lookAlong(p - FALL * 2.6, FALL)
		slot.a0.WorldPosition = slot.frame.Position - FALL * 1.8
		slot.a1.WorldPosition = slot.frame.Position + FALL * 1.8
		table.insert(stuck, slot)
	end
	-- The flare: an arrow streaks up from the nock; at the top a signal flare bursts and hangs, drifting down.
	local flareTop = C + UP * 62
	local flareBall = newKit(st, "Flare", RED_HOT, NEON, BALL)
	local flareCore = newKit(st, "FlareCore", CORE, NEON, BALL)
	local flareTrail = trailMesh(st, AMBER, 0.9)
	local light
	if full and st.kind == "avatar" and player and st.userId == player.UserId then
		light = Instance.new("PointLight")
		light.Color = RED
		light.Range = 60
		light.Brightness = 0
		light.Shadows = false
		light.Parent = if typeof(flareBall) == "Instance" then flareBall else flareBall._h.Part
	end
	local burstDone = false
	addLayer(st, function(t)
		if t < st.releaseAt then
			return true
		end
		local from = looseFrom(st)
		local upT = st.releaseAt + math.max(0.18, (rainStart - st.releaseAt) * 0.8)
		if t < upT then
			local k = easeOut(window(t, st.releaseAt, upT), 1.4)
			local pos = from:Lerp(flareTop, k)
			local v = flareTop - from
			v = if v.Magnitude > 1e-3 then v.Unit else UP
			st.arrow:PivotTo(CFrame.lookAlong(pos - v * st.arrowLen, v))
			st.arrow:SetAlpha(0)
			st.arrow:SetGlow(1)
			poseTrail(flareTrail, pos - v * st.arrowLen, -v, math.min(40, (pos - from).Magnitude), 0.9, 0.15, law11At(from))
			flareBall.Transparency, flareCore.Transparency = 1, 1
			stamp(st, "skyShot", 1)
			return true
		end
		st.arrow:SetAlpha(1)
		if not burstDone then
			burstDone = true
			cue("SignalFlare", st, flareTop)
			speciesBurst(st, "SignalFlare", { at = CFrame.new(flareTop), size = 34, lifetime = 1.2, color = FLARETINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(flareTop), size = 22, lifetime = 0.4, color = FLARETINT })
		end
		local tk = window(t, upT, upT + 0.6)
		if flareTrail then
			poseTrail(flareTrail, flareTop, -(flareTop - from).Unit, 40 * (1 - tk), 0.9 + 1.5 * tk, 0.2 + 0.8 * tk, 1)
			if tk >= 1 then
				free(st, flareTrail)
				flareTrail = nil
			end
		end
		local hang = window(t, upT, finalT)
		local out = window(t, finalT, finalT + 0.3)
		local pos = flareTop - UP * (10 * hang) + right * math.sin(t * 1.3) * 1.5
		local pulse = 0.5 + 0.5 * math.sin(t * 22)
		local g = easeOut(window(t, upT, upT + 0.12), 2)
		flareBall.Size = Vector3.one * (5 + 1.2 * pulse) * g
		flareCore.Size = Vector3.one * (2.8 + 0.6 * pulse) * g
		flareBall.CFrame = CFrame.new(pos)
		flareCore.CFrame = CFrame.new(pos)
		flareBall.Transparency = clamp01(0.05 + out)
		flareCore.Transparency = clamp01(out)
		if light then
			light.Brightness = 3.5 * g * (1 - out) * (0.8 + 0.2 * pulse)
		end
		stamp(st, "flare", g * (1 - out))
		return t < finalT + 0.35
	end)
	-- The rain: streak bars (arrow + trail) falling along FALL, landing on and around the sweeping band.
	local rainFlips = {}
	local rainStarted = false
	addLayer(st, function(t)
		if t < rainStart - 0.6 then
			for _, s in streaks do
				hide(s.bar)
				hide(s.head)
			end
			return true
		end
		if not rainStarted and t >= rainStart - 0.1 then
			rainStarted = true
			cue("ArrowStorm", st, C)
			local count = if full then 3 else 1
			for k = 1, count do
				local off = (k - (count + 1) / 2) * 18
				local h = speciesBurst(st, "ArrowRain", {
					at = function()
						local now = clockOf(st.castId)
						return CFrame.new(C + right * (band(now) + 4) + dir * off + UP * 0)
					end,
					size = 46, loopFor = rainEnd - rainStart + 0.2, color = REDTINT,
				})
				if h then
					table.insert(rainFlips, h)
				end
			end
			if full then
				for k = -1, 1, 2 do
					burst(st, "Impact", "SmokeLinger", { at = CFrame.new(C + dir * (k * R * 0.4)), size = R * 1.4, lifetime = 2.6, color = REDTINT })
				end
			end
		end
		local law = law11At(C)
		for i, s in streaks do
			local phase = (t - (rainStart - s.period)) / s.period + s.seed
			local cycle = math.floor(phase)
			local f = phase - cycle
			local landT = rainStart - s.period + (cycle + 1 - s.seed) * s.period
			if s.lastCycle and cycle > s.lastCycle then
				-- The previous arrow landed.
				local prevLand = landT - s.period
				if prevLand >= rainStart - 0.02 and prevLand <= rainEnd then
					stick(s.lastP, prevLand)
				end
			end
			s.lastCycle = cycle
			local p = landingFor(s, cycle, landT)
			s.lastP = p
			-- Arrows already falling at release are drawn (the sheet answers the flare at once); damage starts at the first part.
			local active = landT >= st.releaseAt + 0.1 and landT <= rainEnd + 0.05
			if active and s.bar then
				local headPos = p - FALL * (FALL_H / 0.9) * (1 - f)
				local len = math.min(STREAK_LEN, (FALL_H / 0.9) * (1 - f) + STREAK_LEN * 0.35)
				-- The bar runs from the arrow's head up its trail toward the sky.
				s.bar:SetSize(Vector3.new(0.8, math.max(0.3, STREAK_LEN), 0.8))
				s.bar:PivotTo(alongY(headPos, -FALL))
				s.bar:SetTransparency(fadeTo(0.05, law))
				if s.head then
					s.head:PivotTo(alongY(headPos, -FALL))
					s.head:SetTransparency(fadeTo(0, law))
				end
				local _ = len
			else
				hide(s.bar)
				hide(s.head)
			end
			stamp(st, "rain", if active then 1 else 0)
			local _ = i
		end
		if t > rainEnd + 0.1 then
			for _, s in streaks do
				free(st, s.bar)
				free(st, s.head)
				s.bar, s.head = nil, nil
			end
			return false
		end
		return true
	end)
	-- Stuck arrows: glow where they land; at the end each one detonates in a ripple outward from the centre.
	addLayer(st, function(t)
		local pulse = 0.5 + 0.5 * math.sin(t * 14)
		for _, a in stuck do
			local law = math.min(law11At(a.pos), law11At(a.frame.Position))
			local det = window(t, a.det, a.det + 0.3)
			if t < a.det then
				local land = easeOut(window(t, a.at, a.at + 0.08), 2)
				a.beam.Color = ColorSequence.new(CORE:Lerp(RED_HOT, land * (0.6 + 0.4 * pulse)))
				a.beam.Transparency = NumberSequence.new(fadeTo(0.02, law))
				a.beam.Enabled = true
			else
				if a.beam.Enabled then
					a.beam.Enabled = false
				end
				if not a.ball and not a.ballDone then
					takeBall(a)
				end
				if a.ball then
					if det >= 1 then
						dropBall(a)
					else
						local g = easeOut(window(t, a.det, a.det + 0.07), 2)
						a.ball:SetSize(Vector3.one * (1 + 4.5 * g) * (1 - 0.4 * det))
						a.ball:SetColor(CORE:Lerp(RED, det))
						a.ball:SetTransparency(fadeTo(clamp01(det ^ 1.2), law))
						a.ball:PivotTo(CFrame.new(a.pos + UP * 0.6))
					end
				end
			end
		end
		stamp(st, "stuck", #stuck)
		return t < st.tailUntil
	end)
	-- Field floor art: the target ring and an oxblood ground haze across the disc from the first strike.
	-- An oxblood haze across the disc (no rim or sigil: the rain, not the floor, is the hero).
	local fieldHaze = mesh(st, "ShockDisc", { material = PLASTIC, color = OXBLOOD, outline = false, transparency = 0.55, size = Vector3.new(2 * R, 0.2, 2 * R), cframe = PARK })
	addLayer(st, function(t)
		local law = law11At(C)
		local on = window(t, st.releaseAt, st.releaseAt + 0.12)
		local out = window(t, finalT + 0.4, st.tailUntil)
		if on <= 0 then
			hide(fieldHaze)
			return true
		end
		if fieldHaze then
			fieldHaze:PivotTo(CFrame.new(C + UP * 0.1))
			fieldHaze:SetTransparency(fadeTo(clamp01(1 - 0.55 * on + 0.55 * out), law))
		end
		stamp(st, "field", R * on * (1 - out))
		return t < st.tailUntil
	end)
	-- The last arrow: 46 long, plunging steeply from high behind into the centre, then the pillar and the ripple.
	local giant = construct(st, GIANT, 1, "LastArrow", OXBLOOD)
	giant:SetAlpha(1)
	local gTrail = trailMesh(st, RED_HOT, 3)
	local pillar = mesh(st, "PillarColumn", { material = NEON, color = RED, outline = true, outlineColor = OXBLOOD, size = Vector3.new(18, 1, 18), cframe = PARK })
	local pcore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(7.5, 1, 7.5), cframe = PARK })
	local star = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.new(28, 26, 3), cframe = PARK })
	local shock = mesh(st, "RingTorus", { material = NEON, color = RED_HOT, outline = true, outlineColor = OXBLOOD, size = Vector3.new(6, 1, 6), cframe = PARK })
	local S0 = C - dir * 24 + UP * 80 + right * 6
	local V = (C - S0).Unit
	local hit = false
	addLayer(st, function(t)
		local fallStart = finalT - 0.42
		local law = law11At(C)
		if t < fallStart then
			giant:SetAlpha(1)
			hide(pillar)
			hide(pcore)
			hide(star)
			hide(shock)
			return true
		end
		local k = window(t, fallStart, finalT)
		local e = k * k
		local headTo = C + V * 6
		local head = S0:Lerp(headTo, e)
		local tail = head - V * 46
		giant:PivotTo(CFrame.lookAlong(tail, V))
		local out = smooth(window(t, st.tailUntil - 0.7, st.tailUntil - 0.05))
		giant:SetAlpha(out)
		giant:SetGlow(envelope(t, finalT - 0.05, finalT + 0.6, 0.05, 0.5))
		law11Construct(giant, C)
		stamp(st, "lastArrow", 40 * (1 - out))
		if gTrail then
			if t < finalT then
				poseTrail(gTrail, tail, -V, 30, 3, 0.1, law)
			else
				free(st, gTrail)
				gTrail = nil
			end
		end
		if t < finalT then
			hide(pillar)
			hide(pcore)
			hide(star)
			hide(shock)
			return true
		end
		if not hit then
			hit = true
			cue("LastArrow", st, C)
			burst(st, "Energy", "Starburst", { at = cameraFacing(C + UP * 12), size = 42, lifetime = 0.5, color = REDTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 2 * R, lifetime = 0.8, color = REDTINT })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(C), size = 24, lifetime = 1.4, color = REDTINT })
			if full then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 1.6 * R, lifetime = 1.2, color = REDTINT })
			end
			for _, h in rainFlips do
				stopFlip(h)
			end
		end
		local pk = window(t, finalT, finalT + 0.9)
		local g = easeOut(window(t, finalT, finalT + 0.1), 2)
		if pillar then
			pillar:SetSize(Vector3.new(18 * (1 - 0.5 * pk), math.max(0.3, 56 * g), 18 * (1 - 0.5 * pk)))
			pillar:PivotTo(CFrame.new(C) * CFrame.Angles(0, t * 3, 0))
			pillar:SetTransparency(fadeTo(clamp01(pk ^ 1.4), law))
		end
		if pcore then
			pcore:SetSize(Vector3.new(7.5 * (1 - 0.6 * pk), math.max(0.3, 57 * g), 7.5 * (1 - 0.6 * pk)))
			pcore:PivotTo(CFrame.new(C))
			pcore:SetTransparency(fadeTo(clamp01(pk * 1.3), law))
		end
		if star then
			local camera = Workspace.CurrentCamera
			local toCam = if camera then unitFlat(camera.CFrame.Position - C, -dir) else -dir
			star:SetSize(Vector3.new(28, 26, 3) * (0.4 + 0.6 * g))
			star:PivotTo(CFrame.lookAlong(C + UP * 9 + toCam * 7, -toCam) * CFrame.Angles(0, 0, t))
			star:SetTransparency(fadeTo(clamp01(window(t, finalT + 0.1, finalT + 0.55)), law))
		end
		if shock then
			local s = window(t, finalT, finalT + 0.5)
			local rr = 6 + (R - 6) * easeOut(s, 2.2)
			shock:SetSize(Vector3.new(2 * rr, 2 * (1 - s) + 0.4, 2 * rr))
			shock:PivotTo(CFrame.new(C + UP * 0.6))
			shock:SetTransparency(fadeTo(clamp01(s ^ 1.6), law))
		end
		stamp(st, "pillar", 56 * g * (1 - pk))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rear = smooth(window(t, st.windupAt, st.releaseAt - 0.1)) * (1 - smooth(window(t, st.releaseAt + 0.25, rainStart + 0.5)))
		local recoil = envelope(t, st.releaseAt - 0.02, st.releaseAt + 0.3, 0.04, 0.25)
		local stand = envelope(t, rainStart, finalT - 0.1, 0.3, 0.2)
		local stomp = envelope(t, finalT - 0.25, finalT + 0.5, 0.2, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 2.6)
		motion.root = CFrame.new(0, 1.5 * rear + 0.3 * stand, 0.5 * recoil) * rot(50 * rear + 8 * stand - 6 * stomp, 0, 0)
		pose(motion, "head", rot(36, 0, 0), rear)
		pose(motion, "head", rot(-12, 0, 0), recoil)
		pose(motion, "head", rot(28, math.sin(t * 2) * 10, 0), stand)
		pose(motion, "head", rot(-18, 0, 0), stomp)
		pose(motion, "foreL", rot(80, 0, 0), rear)
		pose(motion, "foreR", rot(72, 0, 0), rear)
		pose(motion, "foreL", rot(50, 0, 0), stomp * (1 - smooth(window(t, finalT - 0.05, finalT))))
		pose(motion, "foreR", rot(-14, 0, 0), stomp)
		pose(motion, "hindL", rot(-20, 0, 0), rear)
		pose(motion, "hindR", rot(-20, 0, 0), rear)
		pose(motion, "tail", rot(45, 0, 0), rear + stomp)
		pose(motion, "earL", rot(-30, 0, 30), stand + rear)
		pose(motion, "earR", rot(-30, 0, -30), stand + rear)
	end
end

-- Bows not reclaimed by the next cast fade away (called each frame from step).
local function stepBows(now)
	stepSky(now)
	for key, b in bows do
		if S34.frozen then
			break
		end
		if b.dead then
			bows[key] = nil
		elseif b.releasedAt and now > b.releasedAt then
			local k = window(now, b.releasedAt, b.releasedAt + 0.25)
			b.alpha = math.max(b.alpha, k)
			bowFade(b, 1)
			if k >= 1 then
				destroyBow(b)
				bows[key] = nil
			end
		elseif not b.releasedAt and not casts[b.owner] then
			b.releasedAt = now + 0.3
		end
	end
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
			warn("[S34] " .. tostring(err))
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
S34.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S34.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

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
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S34.Stats.poseMicros += us
		S34.Stats.poseFrames += 1
		S34.Stats.poseMaxMicros = math.max(S34.Stats.poseMaxMicros, us)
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
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 or (st.t > st.tailUntil + 3 and not S34.frozen) then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	-- Bows: a bow not reclaimed by the next cast fades away.
	stepBows(now)
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S34.Start()
	if started then
		return
	end
	started = true
	S34.connections = {}
	RunService:BindToRenderStep("S34SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if S34.stopped then
			return
		end
		S34.connections[#S34.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S34.Event, only CastVerb comes from here.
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
			{ "Energy", "RingPulse" }, { "Energy", "BoltStrip" }, { "Energy", "BeamStrip" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" } }
		if Species then
			for _, effect in { "ExplosiveFireball", "ArrowRain", "SignalFlare" } do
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

function S34.Debug()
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
			flips = #st.flips, flipInfo = flipInfo, constructs = #(st.constructs or {}), constructParts = partsN })
	end
	local bowCount = 0
	for _ in bows do
		bowCount += 1
	end
	local bodies = {}
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	for _, model in (folder and folder:GetChildren()) or {} do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			local rig = skinnedRig(model)
			local mapped = {}
			if rig then
				for ch, e in rig.map do
					mapped[ch] = e.bone.Name .. (if e.driven then "*" else "")
				end
			end
			local h = rig and rigHorns(model)
			table.insert(bodies, { name = model.Name, skinned = rig ~= nil, mapped = mapped, scale = model:GetScale(),
				hornTips = h and { L = hornTip(model, "L"), R = hornTip(model, "R") } or nil })
		end
	end
	return { stats = stats, live = live, bows = bowCount, species = Species ~= nil, channels = CHANNELS, bodies = bodies }
end

-- Studio capture helper: wait for the next S34 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S34.WaitFreeze(slot, field, offset, kind, timeout)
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
		S34.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S34.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S34.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S34.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S34.Thaw()
	S34.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S34.Stop()
	S34.stopped = true
	RunService:UnbindFromRenderStep("S34SpeciesLayers")
	for _, c in S34.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, b in bows do
		destroyBow(b)
		bows[key] = nil
	end
end

function S34.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S34.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S34StudioBridge")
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
function S34.LayerLog(castId)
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
function S34.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "ExplosiveFireball", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s34probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s34probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S34.ProbeBurst(library, effect, opts)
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
	opts.castId = opts.castId or "s34probe2"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of one full cast pose. On the skinned rig (the live companion) it times applySkinned n
-- times; otherwise n atlas bodies are built and re-posed for `frames` frames.
function S34.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local live = player and companionModel(player.UserId)
	local liveRig = live and skinnedRig(live)
	if liveRig then
		local motion = { rootPivot = Vector3.new(0, 0, 2.2), root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
		pose(motion, "head", rot(-20, 15, 5), 1)
		pose(motion, "spine", rot(5, -10, 0), 1)
		for _, ch in { "foreL", "foreR" } do
			pose(motion, ch, rot(40, 0, 0), 1)
		end
		for _, ch in { "hindL", "hindR" } do
			pose(motion, ch, rot(-15, 0, 0), 1)
		end
		pose(motion, "tail", rot(20, 10, 0), 1)
		n = n or 200
		local t0 = os.clock()
		for _ = 1, n do
			applySkinned(liveRig, motion)
		end
		local each = (os.clock() - t0) / n * 1e6
		return { skinned = true, microsPerPet = each, fivePets = each * 5 }
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = Vector3.new(0, 0, 2.2), root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			for _, sd in { "L", "R" } do
				pose(motion, "fore" .. sd, rot(40, 0, 0), 1)
				pose(motion, "hind" .. sd, rot(-15, 0, 0), 1)
			end
			pose(motion, "tail", rot(20, 10, 0), 1)
			applyAtlas(m, motion)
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

S34.Moves = Moves
S34.Channels = CHANNELS
S34.Construct = Construct

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S34StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S34StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S34[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S34.Start()

return S34
