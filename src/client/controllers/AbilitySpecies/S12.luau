--!nonstrict
-- S12 Shellsling species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s12-1130).
--
-- Kit: Shared.Pets.AbilityKits.S12 (roster-1 "S12 Shellsling": thrown shield, Tier 1, Standard). Template: S50
-- Sevenbell (rigid-group re-pose, RETURN throw of a cast prop), with the S35 copy of its plumbing (cast-clock endings,
-- G19). This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the
-- shell shield (a studded brick copy of the terrapin's carapace with an amber rim and a star-white cap, built here per
-- cast), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.S12ShellslingNiagara, library "Shellsling") and the cast performance of the NextTen native
-- terrapin body (rigid groups Body, Neck, Head, Tail, ForeL, ForeR, HindL, HindR under Articulation/BlockArt).
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S12 only carries the shield on the casting
-- hand and, for Shell slide, under the rider's feet.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S12". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and a Director freeze pause these layers with the rest of the cast, and every
-- cast ends on the cast clock (G19). The hook (server op "ricochet"): parts tagged `bank` arrive as CastPulses; a bank
-- pulse with targets is one ricochet, and the catch layer scales its flare by 1 + perBank x ricochets.
-- Ownership in motion: a held shield follows the caster socket every frame (the avatar's RightHand; the pet's own
-- carapace, whose native pieces are hidden while the shell is away); a thrown shell leaves it at release, banks at the
-- server's bank points and is caught back on the moving socket; planted pieces stay on the server's footprint parts.
-- Law 11: every construct and pooled mesh fades through GroundReaction.WarningFactor each frame.
--
-- Studio test entry: S12.Debug(), S12.LayerLog(), S12.WaitFreeze(), S12.Bench(), S12.Stats through the S12StudioBridge.


local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S12 = {}

local KIT_ID = "S12"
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
local Species = nil -- the species bakes (S12ShellslingNiagara), registered as AbilityLibrary.Shellsling
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S12ShellslingNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Shellsling = lib.Shellsling or entries
			Species = entries
		end
	end
end


-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(250, 252, 255) -- kit core: star white
local AMBER = Color3.fromRGB(255, 150, 30) -- kit saturated: shell amber (Neon renders lighter; run 1 read lemon at 255, 168, 40)
local AMBER_HOT = Color3.fromRGB(255, 214, 120)
local AMBER_DEEP = Color3.fromRGB(214, 100, 18)
local NAVY = Color3.fromRGB(30, 52, 78) -- kit dark: deep navy (alpha-blended haze, outline shells); not near-black
local HULL = Color3.fromRGB(28, 59, 73) -- the terrapin's hull navy (shell base)
local TEAL = Color3.fromRGB(64, 168, 196) -- kit complement: sea teal (thin secondary lines only)
local SCUTE = Color3.fromRGB(71, 128, 132) -- the carapace scutes
local TINT = { emissive = AMBER, core = CORE, dark = NAVY }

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

-- ── Audio envelope hooks (no sounds yet; S12/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S12.SetAudioHook(fn)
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
		beamHolder.Name = "S12BeamAnchors"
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
		propFolder.Name = "S12Props"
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
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S12BeamAnchors" } do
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

-- ── Cast performance: ShellslingRig (skinned body-plan, cloud v250) ─────────────────────────────────────────────
-- The S13 seam. Performance data is keyed by anatomical channel; CHANNELS maps each channel to ShellslingRig bones with
-- weights, so a retarget is only a map edit. PetController's setBone writes BodyPlanPose's pose at Character + 1; this
-- step runs at Character + 2 and multiplies the cast deltas onto the bones BodyPlanPose drives (profile.drives), with
-- the same model-pivot basis setBone uses, and writes the other bones absolutely (reset when no cast poses them).
-- Deltas are model-space rotations (-Z forward, +X right; positive pitch raises the front) about each bone's origin.
-- motion.root (with motion.rootPivot = "hind" | "centre" | "front") turns and lifts the whole body about an anchor on
-- the body's bounding box; it is composed onto the Body bone. If a body has no bones (the NextTen native terrapin), the
-- same channels re-pose its rigid Articulation groups (GROUPS) the S50 way.
local CHANNELS = {
	Body = { { "Body", 1 } },
	Neck = { { "Head", 0.6 } }, -- no neck bone on ShellslingRig: the head bone carries the neck channel
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 1 }, { "FrontLowerL", 0.25 } },
	ForeR = { { "FrontR", 1 }, { "FrontLowerR", 0.25 } },
	HindL = { { "HindL", 1 } },
	HindR = { { "HindR", 1 } },
	Tail = { { "TailBase", 1 } },
}
local GROUPS = { Body = "Body", Neck = "Neck", Head = "Head", ForeL = "ForeL", ForeR = "ForeR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local NATIVE_HEIGHT = 3.75 -- the NextTen terrapin the performance was first keyed on; root lifts scale by body height

local BodyPlanPose = nil
do
	local pets = SharedFolder:FindFirstChild("Pets")
	local module = pets and pets:FindFirstChild("BodyPlanPose")
	if module then
		local ok, result = pcall(require, module)
		BodyPlanPose = if ok then result else nil
	end
end

local rigs = setmetatable({}, { __mode = "k" })

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function anchorsFrom(pivotInv, bboxCF, size)
	local c = (pivotInv * bboxCF).Position
	local bottom = c.Y - size.Y * 0.5
	return {
		hind = Vector3.new(c.X, bottom + size.Y * 0.15, c.Z + size.Z * 0.38),
		centre = c,
		front = Vector3.new(c.X, bottom + size.Y * 0.15, c.Z - size.Z * 0.38),
	}
end

local function rigOf(model)
	local rig = rigs[model]
	if rig ~= nil then
		return rig or nil
	end
	local pivot = model:GetPivot()
	local pivotInv = pivot:Inverse()
	local bboxCF, size = model:GetBoundingBox()
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if bones.Body then
		local species = model:GetAttribute("SpeciesId") or KIT_ID
		local profile = BodyPlanPose and BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
		local driven = {}
		for _, name in (profile and profile.drives) or {} do
			driven[name] = true
		end
		rig = { kind = "bones", map = {}, touched = {}, anchors = anchorsFrom(pivotInv, bboxCF, size), size = size, k = size.Y / NATIVE_HEIGHT }
		for channel, targets in CHANNELS do
			for _, target in targets do
				local bone = bones[target[1]]
				if bone then
					local rest = pivotInv * restWorld(bone)
					local basis = rest.Rotation
					rig.map[channel] = rig.map[channel] or {}
					table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), origin = rest.Position, driven = driven[target[1]] == true })
				end
			end
		end
		-- The shield copy sits on the carapace: its base just above the middle of the body box, carried by Body.
		local body = bones.Body
		local baseWorld = CFrame.new(bboxCF.Position + pivot.UpVector * (size.Y * 0.12)) * pivot.Rotation
		rig.body = body
		rig.shellLocal = restWorld(body):ToObjectSpace(baseWorld)
		rig.shellSize = math.min(size.X, size.Z) * 0.82
		rigs[model] = rig
		return rig
	end
	-- Rigid groups (NextTen native body, S35/S50 layout).
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation or not art or not model.PrimaryPart then
		rigs[model] = false
		return nil
	end
	local groups, byPivot = {}, {}
	for _, piv in articulation:GetChildren() do
		local motor = piv:IsA("BasePart") and piv:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(piv.Name)
		if motor and pieces then
			local g = { name = piv.Name, pivot = piv, parentPart = motor.Part0, pieces = {} }
			for _, part in pieces:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(g.pieces, part)
				end
			end
			byPivot[piv] = g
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
	rig = { kind = "groups", model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count,
		anchors = anchorsFrom(pivotInv, bboxCF, size), size = size, k = size.Y / NATIVE_HEIGHT }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	local bodyGroup = rig.byName.Body
	local baseWorld = CFrame.new(bboxCF.Position + pivot.UpVector * (size.Y * 0.12)) * pivot.Rotation
	rig.bodyPart = bodyGroup and bodyGroup.pivot or model.PrimaryPart
	rig.shellLocal = rig.bodyPart.CFrame:ToObjectSpace(baseWorld)
	rig.shellSize = math.min(size.X, size.Z) * 0.82
	rigs[model] = rig
	return rig
end

-- The whole-body motion as a model-space transform about its anchor.
local function rootTransform(rig, motion)
	if not motion.root then
		return nil
	end
	local p = rig.anchors[motion.rootPivot or "centre"] or rig.anchors.centre
	local r = motion.root
	-- authored lifts are for the 3.75-stud native terrapin: scale them by this body's height
	r = CFrame.new(r.Position * rig.k) * r.Rotation
	return CFrame.new(p) * r * CFrame.new(-p)
end

local function reposeBones(rig, motion)
	local seen = {}
	local root = rootTransform(rig, motion)
	local function apply(entry, delta)
		local local_ = entry.inv * delta * entry.basis
		if entry.driven then
			entry.bone.Transform = entry.bone.Transform * local_
		else
			entry.bone.Transform = local_
			rig.touched[entry.bone] = true
			seen[entry.bone] = true
		end
	end
	for channel, entries in rig.map do
		local d = motion[channel]
		if channel == "Body" and root then
			-- compose the root (about its anchor) onto the Body bone: re-express it about the bone's origin
			for _, entry in entries do
				local o = entry.origin
				local about = CFrame.new(-o) * root * CFrame.new(o)
				apply(entry, if d then about * d else about)
			end
		elseif d then
			for _, entry in entries do
				apply(entry, if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight))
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

local function reposeGroups(rig, model, motion)
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	local root = rootTransform(rig, motion)
	if root then
		local pivot = model:GetPivot()
		rootDelta = pivot * root * pivot:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m
		for channel, group in GROUPS do
			if group == g.name and motion[channel] then
				m = if m then m * motion[channel] else motion[channel]
			end
		end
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

-- motion = { root = CFrame?, rootPivot = "hind" | "centre" | "front", [channel] = CFrame }
local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		reposeBones(rig, motion)
	else
		reposeGroups(rig, model, motion)
	end
end

-- Where the shield copy rests on the pet's carapace this frame (dome up), and its diameter.
local function petShellFrame(model)
	local rig = model and rigOf(model)
	if not rig then
		return nil
	end
	if rig.kind == "bones" then
		return rig.body.TransformedWorldCFrame * rig.shellLocal, rig.shellSize
	end
	return rig.bodyPart.CFrame * rig.shellLocal, rig.shellSize
end

-- Pose accumulator: add(name, cframe, weight) composes weighted rotations per channel.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- ── Cast performance: the avatar ───────────────────────────────────────────────────────────────
-- The universal avatar cast clip (AvatarCastAnimator, via CastDirector -> Pets.Pose) owns the player's body
-- (coordinator decision 29 Nov): S12 writes no avatar joints. The shield follows the avatar's casting hand while the
-- clip plays; S12 keeps its full pet-body performance.


local restoreShell -- forward: the carapace hide/show is defined with the props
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
		ricochets = 0, -- bank pulses that struck an enemy (server op "ricochet")
		bankPulses = {}, -- part index -> pulse
		constructs = {},
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint
	local first = type(fp) == "table" and (if fp.parts then fp.parts[1] else fp) or nil
	local origin = (first and typeof(first.origin) == "Vector3" and first.origin) or payload.origin
	st.floorY = if typeof(origin) == "Vector3" then floorBelow(origin).Y else nil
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
	restoreShell(st)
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
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or AMBER, outline = true, outlineColor = NAVY,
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

local Construct = {}
Construct.__index = Construct

-- G09 retrofit (10 Dec): the shell as F4 kit meshes. ShellCarapace (1 across the hull, pivot at the base centre,
-- dome +Y, prow -Z: the unit shell's own frame) in the amber of the old tiers with a navy hull outline, and the
-- ShellCarapaceGlow inlay (rim band, cap disc, five-ray star; 1.06 across like the old Neon rim) on the same pivot.
-- One pool castId per construct, released in Destroy; if the pool refuses either mesh the old parts are built.
local SHELL_KIT = nil
local SHELL_RECIPES = {} -- SHELL and SHELL_LITE, filled where they are built (below)
local shellSerial = 0
local function shellKit()
	if SHELL_KIT ~= nil then
		return SHELL_KIT or nil
	end
	local ok, Kit = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	local body = ok and Kit.Get("ShellCarapace")
	local glow = ok and Kit.Get("ShellCarapaceGlow")
	if not (body and glow) then
		SHELL_KIT = false
		return nil
	end
	SHELL_KIT = {
		{ name = "ShellBody", kit = "ShellCarapace", size = body.nativeSize, cf = CFrame.new(), color = AMBER_DEEP, outlineColor = HULL },
		{ name = "ShellGlow", kit = "ShellCarapaceGlow", size = glow.nativeSize * glow.anchors.bodyScale.X, cf = CFrame.new(), color = AMBER, material = Enum.Material.Neon, glow = true },
	}
	return SHELL_KIT
end

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S12Construct"
	local kitSpecs = SHELL_RECIPES[specs] and Pool and shellKit()
	if kitSpecs then
		shellSerial += 1
		local poolId = "S12shell#" .. shellSerial
		local handles = {}
		for _, spec in kitSpecs do
			local ok, h = pcall(Pool.Acquire, spec.kit, { castId = poolId, quality = "Full", lifetime = math.huge, color = spec.color,
				outlineColor = spec.outlineColor, size = spec.size * (scale or 1), cframe = CFrame.new(0, -4096, 0) })
			if not (ok and h) then
				handles = nil
				break
			end
			if spec.material then
				h.Part.Material = spec.material
			end
			table.insert(handles, h)
		end
		if handles then
			self.specs, self.handles, self.poolId = kitSpecs, handles, poolId
			for i, h in handles do
				self.parts[i] = h.Part
			end
		else
			pcall(Pool.ReleaseCast, poolId)
		end
	end
	for _, spec in (if self.handles then {} else specs) do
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
		if self.handles then
			local h = self.handles[i]
			if not h.released then
				h:SetSize(spec.size * k)
			end
		else
			self.parts[i].Size = spec.size * k
		end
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
	if self.handles then
		for i, h in self.handles do
			if not h.released then
				h:PivotTo(frames[i])
			end
		end
		return
	end
	Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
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
		local t = math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0)
		local h = self.handles and self.handles[i]
		if h then
			if not h.released then
				h:SetTransparency(t)
			end
		else
			p.Transparency = t
		end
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
	-- legacy-29 p4: the kit inlay is one mesh (rim, cap disc and star together), where the old parts kept the cap and
	-- star white-hot; it never drops below 45% toward the core so the shell keeps its white light (Q three values)
	local k = if self.poolId then 0.45 + 0.55 * g else g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(CORE, k)
		end
	end
end

function Construct:Destroy()
	if self.poolId and Pool then
		pcall(Pool.ReleaseCast, self.poolId)
		self.poolId = nil
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

local constructs = setmetatable({}, { __mode = "k" }) -- live constructs (law 11 sweep)
local function construct(st, specs, scale, name, outline)
	local c = Construct.new(specs, scale, name, outline)
	c.floorY = st.floorY
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	constructs[c] = st
	return c
end

-- Samples the construct's centre, the given point and four corners of its footprint (at its scale), so a part that
-- reaches into a warning fades even when the centre is outside.
local cameraFactorFn = nil -- set by the law 11 pass section (camera-cone clearing, review 1)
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
	local fy = c.floorY
	for i, p in c.parts do
		local pp = p.Position
		if fy and pp.Y < fy then
			pp = Vector3.new(pp.X, fy, pp.Z) -- a part sunk into the floor still shows its top: test its column (lead, 00:45)
		end
		local f = 1 - warningOpacity(pp)
		if cameraFactorFn then
			f = math.max(f, 1 - cameraFactorFn(p)) -- camera-cone clearing (review 1)
		end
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


-- Law 11 pass (lead 00:45, the S13 law11Handle pattern): after the layers pose a cast, every pooled mesh whose bottom is
-- below floor + 4 keeps at most the warning opacity of its column (tested no lower than the floor). Layers fade their
-- own meshes too; this pass only tightens a mesh still too opaque and gives back the unfaded value next frame.
local LAW11_LOW = 4
local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	-- The lower of the true bottom and the gate's own test (centre minus half the unrotated Size.Y), as baseline-A S13.
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

-- Camera-cone clearing (review 1, S13's R precedent): species art within 14 studs of the follow camera, or standing in
-- the line from the camera to the local caster, fades out so nothing opaque sits in front of the caster.
local camFrame = { cam = nil, focus = nil }
local function cameraRefresh()
	local camera = Workspace.CurrentCamera
	camFrame.cam = camera and camera.CFrame.Position
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	camFrame.focus = root and (root.Position + UP * 1.5)
end

local function cameraFactor(part)
	local cam, focus = camFrame.cam, camFrame.focus
	if not cam then
		return 1
	end
	local s = part.Size
	local r = math.max(s.X, s.Y, s.Z) * 0.5
	if r > 13 then
		return 1 -- domes, walls and floor rings around the caster are cleared by their own move
	end
	local p = part.Position
	local near = (p - cam).Magnitude - r
	local k = clamp01((near - 9) / 5)
	if focus then
		local axis = focus - cam
		local len = axis.Magnitude
		if len > 1 then
			local u = axis / len
			local along = (p - cam):Dot(u)
			if along > 0 and along < len - 1 then
				local lateral = ((p - cam) - u * along).Magnitude
				k = math.min(k, clamp01((lateral - r - 1.5) / 2))
			end
		end
	end
	return k
end

cameraFactorFn = cameraFactor

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency -- its layer did not set it this frame
	end
	local f = 1
	if h.transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then
		local p = part.Position
		if p.Y < floorY then
			p = Vector3.new(p.X, floorY, p.Z)
		end
		f = warningOpacity(p)
	end
	if h.transparency < 1 then
		f = math.min(f, cameraFactor(part))
	end
	local base = h.transparency
	local cap = 1 - f
	if f < 1 and base < cap then
		h:SetTransparency(cap)
		h.law11Base, h.law11Applied = base, cap
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif h.law11Applied ~= nil then
		if h.transparency == h.law11Applied then
			h:SetTransparency(h.law11Base or h.transparency)
		end
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Pass(st)
	local floorY = st.floorY
	if not floorY then
		return
	end
	cameraRefresh()
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, c in st.constructs or {} do
		if c.model then
			law11Construct(c)
		end
	end
end


-- ── The shell shield: a studded brick copy of the terrapin's carapace ───────────────────────────────────────────
local BLOCK, CYL = Enum.PartType.Block, Enum.PartType.Cylinder
local NEON = Enum.Material.Neon
local Z90 = CFrame.Angles(0, 0, math.pi / 2)
local HALF_PI = math.pi / 2

-- Unit shell: 1 stud across, lying in the XZ plane, dome up (+Y), base at y = 0, prow toward -Z.
local SHELL = {
	{ name = "ShellRim", shape = CYL, size = Vector3.new(0.07, 1.06, 1.06), cf = CFrame.new(0, 0.03, 0) * Z90, color = AMBER, material = NEON, glow = true },
	{ name = "ShellBase", shape = CYL, size = Vector3.new(0.13, 1, 1), cf = CFrame.new(0, 0.07, 0) * Z90, color = HULL },
	{ name = "ShellTier1", shape = CYL, size = Vector3.new(0.12, 0.84, 0.84), cf = CFrame.new(0, 0.19, 0) * Z90, color = AMBER_DEEP },
	{ name = "ShellTier2", shape = CYL, size = Vector3.new(0.1, 0.62, 0.62), cf = CFrame.new(0, 0.29, 0) * Z90, color = AMBER },
	{ name = "ShellCap", shape = CYL, size = Vector3.new(0.06, 0.36, 0.36), cf = CFrame.new(0, 0.37, 0) * Z90, color = CORE, material = NEON },
}
for k = 0, 4 do -- the star: five rays across the cap
	local a = k * math.pi * 2 / 5
	table.insert(SHELL, { name = "ShellStar", shape = BLOCK, size = Vector3.new(0.06, 0.03, 0.27), cf = CFrame.Angles(0, a, 0) * CFrame.new(0, 0.41, -0.12), color = CORE, material = NEON })
end
for k = 0, 5 do -- scute plates around the first tier
	local a = k * math.pi / 3 + math.pi / 6
	table.insert(SHELL, { name = "ShellScute", shape = BLOCK, size = Vector3.new(0.17, 0.05, 0.13), cf = CFrame.Angles(0, a, 0) * CFrame.new(0, 0.265, -0.355), color = SCUTE })
end
for k = 0, 4 do -- studs on the second tier (brick world)
	local a = k * math.pi * 2 / 5 + 0.3
	table.insert(SHELL, { name = "ShellStud", shape = CYL, size = Vector3.new(0.05, 0.08, 0.08), cf = CFrame.Angles(0, a, 0) * CFrame.new(0, 0.36, -0.24) * Z90, color = AMBER_HOT })
end
local SHELL_LITE = { SHELL[1], SHELL[2], SHELL[3], SHELL[4], SHELL[5] }
SHELL_RECIPES[SHELL], SHELL_RECIPES[SHELL_LITE] = true, true

-- The rig is never edited or hidden (lead, 00:40): on a pet the shield is a glowing copy of the carapace that lifts off
-- its back for the cast and settles back into it.
restoreShell = function(_st) end

-- Where the shell sits on the caster this frame, and its diameter: the pet's own carapace (base of the dome), or a
-- shield on the avatar's casting hand, face forward and angled out so the follow camera sees its rim.
local function holdFrame(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local frame, size = petShellFrame(model)
		if frame then
			return frame * CFrame.new(0, 0.3, 0), size * 1.05
		end
		local root = model and model.PrimaryPart
		if root then
			return root.CFrame * CFrame.new(0, 1.2, 0.5), 4.6
		end
		return nil, 4.6
	end
	local _, hand, root = avatarParts(st.userId)
	if root then
		local look = unitFlat(root.CFrame.LookVector)
		-- review 1: the shield's centre sits on the hand socket every frame (PetController.GetSocket "Hand" point)
		local at = if hand then (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.4, 0)).Position else root.Position + rightOf(look) * 1.3 + look * 0.8
		return CFrame.lookAlong(at, look) * CFrame.Angles(0, rad(-35), 0) * CFrame.Angles(-HALF_PI, 0, 0) * CFrame.new(0, -0.2 * 3.4, 0), 3.4
	end
	return nil, 3.4
end

-- ── Mesh helpers ──────────────────────────────────────────────────────────────────────────────────
local PARK = CFrame.new(0, -4096, 0)

local function neon(st, name, color, size, outline, extra)
	local opts = { material = NEON, color = color, outline = outline or false, outlineColor = NAVY, size = size or Vector3.one, cframe = PARK }
	if extra then
		for k, v in extra do
			opts[k] = v
		end
	end
	return mesh(st, name, opts)
end

local function haze(st, name, size, transparency)
	return mesh(st, name, { material = Enum.Material.SmoothPlastic, color = NAVY, outline = false, transparency = transparency or 0.55, size = size or Vector3.one, cframe = PARK })
end

-- A BeamCylinder (pivot at its base, along +Y) stretched from a to b with width w.
local function stretch(h, a, b, w)
	if not h then
		return false
	end
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then
		h:SetTransparency(1)
		return false
	end
	local up = if math.abs(d.Y / len) > 0.98 then Vector3.xAxis else UP
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(CFrame.lookAt(a, b, up) * CFrame.Angles(-HALF_PI, 0, 0))
	return true
end

-- A Y-axis-symmetric mesh (ring, disc) stood upright with its axis along `axis`.
local function upright(position, axis)
	return CFrame.lookAlong(position, axis) * CFrame.Angles(-HALF_PI, 0, 0)
end

local function track(st, h)
	if h then
		table.insert(st.flips, h)
	end
	return h
end

local LIB = "Shellsling" -- species Niagara library (S12ShellslingNiagara, registered at module start)
local AMBERTINT = { emissive = AMBER, core = CORE, dark = NAVY }
local TEALTINT = { emissive = TEAL, core = CORE, dark = NAVY }

local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

-- Footprint part placed by the server for a kit part.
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

local function partCentre(st, part)
	local fp = part and partFootprint(st, part)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin)
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

local function bezier(p0, p1, p2, p3, u)
	local v = 1 - u
	return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
end

-- A pooled mesh that flashes on at t0, grows over `grow` and fades out by t0 + life. place(h, k, grow) poses it.
local function flashLayer(st, h, t0, life, name, place)
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t0 + life)
		local alpha = place(h, k, t)
		stamp(st, name, 1 - k)
		if k >= 1 then
			free(st, h)
			return false
		end
		h:SetTransparency(alpha)
		return true
	end
end

-- The held shield / carapace prop that every throw starts from. Returns the construct and a function giving its
-- frame and diameter this frame.
local function heldShell(st, specs, name)
	local shell = construct(st, specs or SHELL, 3.4, name or "S12Shell", NAVY)
	shell:SetAlpha(1)
	return shell
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Shell bash. Beat 1: a backhand; a broad amber crescent slashes diagonally across the fan, 13 tall, white
-- leading edge, navy haze behind. Beat 2: the rim strike; an upright blade of light 10 tall cleaves straight down the
-- short lane. Beat 3 (finisher): the overhead slam rings like a gong (an upright ripple gong 15 tall at the slam) and
-- throws a shock disc 10 tall that rolls out with a standing shock front across the wider fan.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local floor = floorBelow(origin)
	local dir = st.direction
	local right = rightOf(dir)
	local releaseT, contactT = st.releaseAt, st.contactAt
	local shell = heldShell(st, SHELL_LITE, "S12BashShell")
	local swingSide = if beat == 1 then -1 else 1
	-- The shield rides the hand (or sits on the pet's back) and swings with the beat.
	addLayer(st, function(t)
		local frame, size = holdFrame(st)
		if not frame then
			shell:SetAlpha(1)
			return t < st.tailUntil
		end
		local load, strike = swingWeights(t, st.windupAt, releaseT, 0.08, 0.18)
		local swing
		if st.kind == "pet" then
			swing = CFrame.new(0, 0.4 * load, 0)
		elseif beat == 3 then
			swing = CFrame.new(0, 2.2 * load - 1.2 * strike, -0.8 * strike) * CFrame.Angles(rad(40 * load - 70 * strike), 0, 0)
		else
			swing = CFrame.new(swingSide * 1.2 * load, 0, -0.6 * strike) * CFrame.Angles(0, 0, rad(swingSide * (30 * load - 50 * strike)))
		end
		shell:SetScale(size)
		shell:PivotTo(frame * swing)
		shell:SetGlow(0.3 + 0.7 * envelope(t, releaseT - 0.06, releaseT + 0.16, 0.05, 0.12))
		shell:SetAlpha(if st.kind == "pet" then 1 else smooth(window(t, st.tailUntil - 0.15, st.tailUntil)))
		law11Construct(shell, frame.Position)
		return t < st.tailUntil
	end)
	if st.kind == "pet" then
		shell:SetAlpha(1)
	end

	if beat == 1 or beat == 2 then
		local crescentName = if beat == 1 then "CrescentThick" else "CrescentThin"
		local body = neon(st, crescentName, AMBER, Vector3.one, true)
		local edge = neon(st, crescentName, CORE, Vector3.one, false)
		local back = haze(st, crescentName, Vector3.one, 0.5)
		local reach = (fp.radius or fp.length or 24)
		local flashed = false
		addLayer(st, function(t)
			if t < releaseT then
				hide(body)
				hide(edge)
				hide(back)
				return true
			end
			if not flashed then
				flashed = true
				cue("ShellBash" .. beat, st, floor)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(floor + dir * 4 + UP * 4), size = 10, lifetime = 0.45, color = AMBERTINT })
			end
			local k = window(t, releaseT, contactT + 0.18)
			local fade = window(t, contactT + 0.05, st.tailUntil)
			local law = warningOpacity(floor + dir * reach * 0.5)
			local frame, size
			if beat == 1 then
				-- Backhand: a diagonal crescent 13 tall, rising to the caster's left, travelling out across the fan.
				local dist = 4 + (reach * 0.5) * easeOut(k, 2.4)
				local w = 22 + 10 * easeOut(k, 2) -- run 2: face-on (edge-on it read as a line at 5% cover)
				frame = CFrame.lookAlong(floor + dir * dist + UP * 1.5, dir) * CFrame.Angles(0, 0, rad(35)) * CFrame.Angles(HALF_PI, 0, 0)
				size = Vector3.new(w, 1.6, w * 0.46)
			else
				-- Rim strike: a vertical blade of light 10 tall cleaving down the lane.
				local dist = 2 + (reach * 0.8) * easeOut(k, 2.2)
				frame = CFrame.lookAlong(floor + dir * dist + UP * 5, dir) * CFrame.Angles(0, 0, HALF_PI)
				size = Vector3.new(10, 1, 4.2)
			end
			if body then
				body:SetSize(size)
				body:PivotTo(frame)
				body:SetTransparency(fadeTo(clamp01(fade ^ 1.3), law))
			end
			if edge then
				edge:SetSize(size * Vector3.new(0.92, 0.7, 0.92))
				edge:PivotTo(frame * CFrame.new(0, 0.3, -0.35))
				edge:SetTransparency(fadeTo(clamp01(fade * 1.5), law))
			end
			if back then
				back:SetSize(size * Vector3.new(1.12, 1.5, 1.12))
				back:PivotTo(frame * CFrame.new(0, -1.0, 0.8))
				back:SetTransparency(fadeTo(0.5 + 0.5 * fade, law))
			end
			stamp(st, if beat == 1 then "backhandCrescent" else "rimCleave", (1 - fade) * size.X)
			if fade >= 1 then
				free(st, body)
				free(st, edge)
				free(st, back)
				return false
			end
			return true
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, releaseT, 0.1, 0.2)
			if beat == 1 then
				-- backhand: the body coils right, then whips left with the right foreleg sweeping across
				poseAdd(motion, "Body", rot(0, -18, 4), load)
				poseAdd(motion, "Body", rot(0, 26, -6), strike)
				poseAdd(motion, "ForeR", rot(10, 30, 20), load)
				poseAdd(motion, "ForeR", rot(-14, -40, -10), strike)
				poseAdd(motion, "Head", rot(6, -20, 0), load)
				poseAdd(motion, "Head", rot(-8, 30, 0), strike)
			else
				-- rim strike: the shell drives forward, neck shoots out, forelegs brace
				motion.rootPivot = "centre"
				motion.root = CFrame.new(0, 0, 0.5 * load - 0.9 * strike)
				poseAdd(motion, "Neck", rot(18, 0, 0), load)
				poseAdd(motion, "Neck", rot(-20, 0, 0), strike)
				poseAdd(motion, "Head", rot(-14, 0, 0), strike)
				for _, s in { "L", "R" } do
					poseAdd(motion, "Fore" .. s, rot(-26, 0, 0), strike)
				end
			end
			poseAdd(motion, "Tail", rot(10, swingSide * 25, 0), strike)
		end
		return
	end

	-- Finisher: the gong and the shock disc.
	local gongAt = floorBelow(origin + dir * 5)
	local gong = neon(st, "DiscRipple", AMBER, Vector3.new(15, 15 * 0.03, 15), true)
	local gongCore = neon(st, "RingTorus", CORE, Vector3.new(9, 0.9, 9), false)
	local gongHaze = haze(st, "DiscRipple", Vector3.new(17, 0.6, 17), 0.5)
	local disc = neon(st, "RingTorus", AMBER_HOT, Vector3.new(10, 1.6, 10), true)
	local discCore = neon(st, "RingTorus", CORE, Vector3.new(7, 0.8, 7), false)
	local front = neon(st, "WaveFront", AMBER, Vector3.one, true)
	local frontCore = neon(st, "WaveFront", CORE, Vector3.one, false)
	local frontHaze = haze(st, "WaveFront", Vector3.one, 0.55)
	local reach = (fp.radius or 28.8)
	local rollEnd = contactT + 0.25
	local rang = false
	addLayer(st, function(t)
		if t < releaseT then
			for _, h in { gong, gongCore, gongHaze, disc, discCore, front, frontCore, frontHaze } do
				hide(h)
			end
			return true
		end
		if not rang then
			rang = true
			cue("GongSlam", st, gongAt)
			burst(st, "Energy", "RingPulse", { at = upright(gongAt + UP * 7.5, dir), size = 18, lifetime = 0.5, color = AMBERTINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(gongAt + UP * 2), size = 12, lifetime = 0.45, color = AMBERTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(gongAt), size = 14, lifetime = 0.8, color = AMBERTINT })
		end
		local law = warningOpacity(gongAt)
		-- The gong: stands 15 tall, rings (scale shimmer) and fades through the tail.
		local g = window(t, releaseT, st.tailUntil)
		local grow = easeOut(window(t, releaseT, releaseT + 0.06), 2)
		local ringing = 1 + 0.06 * math.sin((t - releaseT) * 60) * (1 - g)
		local gs = 18 * (0.5 + 0.5 * grow) * ringing
		local gongFrame = upright(gongAt + UP * (gs * 0.5), dir)
		if gong then
			gong:SetSize(Vector3.new(gs, gs * 0.03, gs))
			gong:PivotTo(gongFrame)
			gong:SetTransparency(fadeTo(clamp01(g ^ 1.6), law))
		end
		if gongCore then
			gongCore:SetSize(Vector3.new(gs * 0.6, 0.9, gs * 0.6))
			gongCore:PivotTo(gongFrame * CFrame.new(0, -0.3, 0))
			gongCore:SetTransparency(fadeTo(clamp01(g * 2), law))
		end
		if gongHaze then
			gongHaze:SetSize(Vector3.new(gs * 1.15, 0.6, gs * 1.15))
			gongHaze:PivotTo(gongFrame * CFrame.new(0, 0.8, 0))
			gongHaze:SetTransparency(fadeTo(0.5 + 0.5 * g, law))
		end
		stamp(st, "gong", gs * (1 - g))
		-- The shock disc: rolls from the gong to the fan edge on the sweep clock, 10 tall.
		local r = window(t, contactT, rollEnd)
		local rf = window(t, rollEnd, st.tailUntil)
		local dist = 5 + (reach - 6) * r
		local rollAt = floorBelow(origin + dir * dist)
		local rollFrame = upright(rollAt + UP * 5, right) * CFrame.Angles(0, -(t - releaseT) * 18, 0)
		local dlaw = warningOpacity(rollAt)
		if disc then
			disc:PivotTo(rollFrame)
			disc:SetTransparency(fadeTo(clamp01(rf ^ 1.2), dlaw))
		end
		if discCore then
			discCore:PivotTo(rollFrame)
			discCore:SetTransparency(fadeTo(clamp01(rf * 1.6), dlaw))
		end
		-- The standing shock front: a curved wave 10 tall whose curvature centre is the caster, out to the fan edge.
		local fr = math.max(4, dist)
		local fsize = Vector3.new(2.15 * fr, 12 * (0.6 + 0.4 * easeOut(r, 2)), 0.77 * fr)
		local frontFrame = CFrame.lookAlong(floorBelow(origin), dir)
		if front then
			front:SetSize(fsize)
			front:PivotTo(frontFrame)
			front:SetTransparency(fadeTo(clamp01(0.15 + rf ^ 1.1), dlaw))
		end
		if frontCore then
			frontCore:SetSize(fsize * Vector3.new(0.96, 0.7, 0.98))
			frontCore:PivotTo(frontFrame * CFrame.new(0, 0, -0.4))
			frontCore:SetTransparency(fadeTo(clamp01(0.3 + rf * 1.4), dlaw))
		end
		if frontHaze then
			frontHaze:SetSize(fsize * Vector3.new(1.04, 1.2, 0.95))
			frontHaze:PivotTo(frontFrame * CFrame.new(0, 0, 0.8))
			frontHaze:SetTransparency(fadeTo(0.55 + 0.45 * rf, dlaw))
		end
		stamp(st, "shockDisc", 10 * (1 - rf))
		if t > st.tailUntil then
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, releaseT, 0.12, 0.25)
		-- overhead slam: the terrapin rears onto its hind legs, forelegs high, then slams the front down
		motion.rootPivot = "hind"
		motion.root = CFrame.new(0, 0.7 * load, 0) * rot(26 * load - 8 * strike, 0, 0)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(55, 0, 0), load)
			poseAdd(motion, "Fore" .. s, rot(-20, 0, 0), strike)
		end
		poseAdd(motion, "Neck", rot(20, 0, 0), load)
		poseAdd(motion, "Head", rot(-26, 0, 0), strike)
		poseAdd(motion, "Tail", rot(-20, 0, 0), load)
		poseAdd(motion, "Tail", rot(24, 0, 0), strike)
	end
end

-- E · Ricochet throw. The shell spins up on the hand (or lifts off the pet's back) through the wind-up, flies as a
-- spinning disc 7 across with a light trail, banks off the server's five bank points (each an upright ring burst 28
-- across standing on the floor, white core ring, navy haze, star flash and the species RicochetBank bake), curves home
-- along the far side of the lane and is caught; the whole return trail flares at the catch, brighter per ricochet.
function Moves.E(st)
	local dir, right = st.direction, rightOf(st.direction)
	local banks, out, catch = {}, nil, nil
	for _, part in st.parts do
		if part.bank then
			table.insert(banks, part)
		elseif part.catch then
			catch = part
		elseif not out then
			out = part
		end
	end
	table.sort(banks, function(a, b)
		return a.at < b.at
	end)
	local laneStart = (out and partCentre(st, out)) or st.origin
	local catchT = if catch then catch.at else st.contactAt + 0.9
	local pts = {}
	for i, part in banks do
		local c = floorBelow(partCentre(st, part))
		-- review 1: the shell ricochets high and low as well as side to side, so the trail ribbon zigzags up to 22
		pts[i] = { pos = c + UP * (if i % 2 == 1 then 8 else 24), floor = c, t = part.at, part = part } -- review 2: legs climb across the sky
	end
	local disc = heldShell(st, SHELL, "S12Disc")
	local halo = neon(st, "RingTorus", AMBER, Vector3.new(9, 0.9, 9), false)
	local rim = neon(st, "RingTorus", CORE, Vector3.new(9, 0.9, 9), false) -- the white-hot rim of the flying disc
	local head = neon(st, "StarBurst", CORE, Vector3.new(1, 0.935, 0.125), false) -- the trail head flash
	local throwFrom
	local lastBank = pts[#pts]
	local returnFrom = lastBank and lastBank.pos or (laneStart + dir * 60 + UP * 8)
	local returnT0 = lastBank and lastBank.t or (st.contactAt + 0.43)
	local farEnd = laneStart + dir * 104 - right * 5 + UP * 10
	local nearSide = laneStart + dir * 34 - right * 10 + UP * 8

	local function homePoint()
		local frame = holdFrame(st)
		return if frame then frame.Position else (laneStart + UP * 3)
	end

	-- Disc position on the throw's clock.
	local function discAt(t)
		if t < st.releaseAt or not throwFrom then
			return nil
		end
		if #pts == 0 then
			return throwFrom:Lerp(laneStart + dir * 60, window(t, st.releaseAt, catchT))
		end
		if t < pts[1].t then
			local k = window(t, st.releaseAt, pts[1].t)
			return throwFrom:Lerp(pts[1].pos, k) + UP * (2 * 4 * k * (1 - k))
		end
		for i = 1, #pts - 1 do
			if t < pts[i + 1].t then
				local k = window(t, pts[i].t, pts[i + 1].t)
				return pts[i].pos:Lerp(pts[i + 1].pos, smooth(k * 0.6 + k * k * 0.4))
			end
		end
		local u = window(t, returnT0, catchT)
		return bezier(returnFrom, farEnd, nearSide, homePoint(), easeOut(u, 1.25) * 0.4 + u * 0.6)
	end

	-- The trail legs: hand -> bank 1 -> ... -> bank 5, then the return curve in six pieces.
	local legs = {}
	local quality = st.quality
	local function addLeg(a, b, t0, t1, isReturn)
		local leg = { a = a, b = b, t0 = t0, t1 = t1, isReturn = isReturn }
		leg.glow = neon(st, "BeamCylinder", AMBER, Vector3.one, false)
		leg.core = neon(st, "BeamCylinder", CORE, Vector3.one, false) -- run 7: the white core carries the brightest 5% at Reduced too
		if quality == "Full" then
			leg.haze = haze(st, "BeamCylinder", Vector3.one, 0.5)
		end
		table.insert(legs, leg)
		return leg
	end
	local firstLeg = addLeg(nil, pts[1] and pts[1].pos, st.releaseAt, pts[1] and pts[1].t or catchT, false)
	for i = 1, #pts - 1 do
		addLeg(pts[i].pos, pts[i + 1].pos, pts[i].t, pts[i + 1].t, false)
	end
	local RETURN_PIECES = 6
	for i = 1, RETURN_PIECES do
		local u0, u1 = (i - 1) / RETURN_PIECES, i / RETURN_PIECES
		addLeg(nil, nil, returnT0 + (catchT - returnT0) * u0, returnT0 + (catchT - returnT0) * u1, true).u = { u0, u1 }
	end
	local trailBeam
	local released, caught = false, false
	local ricochetsAtCatch = 0
	addLayer(st, function(t)
		local frame, size = holdFrame(st)
		local hold = frame or CFrame.new(laneStart + UP * 3)
		-- Wind-up: the shell spins up where it rests (the pet's lifts off its back) and its rim heats.
		if t < st.releaseAt then
			local w = window(t, st.windupAt, st.releaseAt)
			local lift = if st.kind == "pet" then 1.6 * easeOut(w, 2) else 0
			disc:SetScale(size or 3.4)
			disc:PivotTo(hold * CFrame.new(0, lift, 0) * CFrame.Angles(0, (t - st.windupAt) * (6 + 30 * w * w), 0))
			disc:SetGlow(w)
			disc:SetAlpha(0)
			law11Construct(disc, hold.Position)
			if st.kind ~= "pet" then
				-- strafe check: the shield's centre against the hand socket this frame
				local _, hand = avatarParts(st.userId)
				if hand then
					local grip = (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.4, 0)).Position
					stats.socketDrift = (disc:Point(Vector3.new(0, 0.2, 0)) - grip).Magnitude
					stats.socketDriftMax = math.max(stats.socketDriftMax or 0, stats.socketDrift)
				end
			end
			if halo then
				halo:SetSize(Vector3.new(1, 0.104, 1) * (size or 3.4) * (1.2 + 0.4 * w))
				halo:PivotTo(hold * CFrame.new(0, lift + 0.1, 0))
				halo:SetTransparency(fadeTo(1 - 0.85 * w, warningOpacity(hold.Position)))
			end
			stamp(st, "windupShell", w)
			throwFrom = hold.Position
			return true
		end
		if not released then
			released = true
			throwFrom = hold.Position
			firstLeg.a = throwFrom
			cue("ShellThrow", st, throwFrom)
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(throwFrom, dir), size = 10, lifetime = 0.35, color = AMBERTINT, direction = dir })
			local a0 = attachment(throwFrom)
			local a1 = attachment(throwFrom)
			st.attachments = st.attachments or {}
			table.insert(st.attachments, a0)
			table.insert(st.attachments, a1)
			trailBeam = { a0 = a0, a1 = a1, h = track(st, beam(st, "Energy", "BeamStrip", a0, a1, { width = 2.4, textureSpeed = 3, color = AMBERTINT })) }
			-- The release burst at the hand: a star flash, a shock ring and speed lines (run 1: burst 0.12 s).
			local from = throwFrom
			local relT = st.releaseAt
			local f1 = neon(st, "StarBurst", CORE, Vector3.new(1, 0.935, 0.125), false)
			local f2 = neon(st, "StarBurst", AMBER, Vector3.new(1, 0.935, 0.125), true)
			local sring = neon(st, "RingTorus", AMBER_HOT, Vector3.new(1, 0.104, 1), false)
			addLayer(st, flashLayer(st, f1, relT, 0.16, "releaseFlash", function(h, k)
				local sz = 7 * (0.6 + 0.4 * easeOut(k * 4, 2))
				h:SetSize(Vector3.new(sz, sz * 0.935, sz * 0.125))
				h:PivotTo(cameraFacing(from))
				return clamp01(k ^ 1.5)
			end))
			addLayer(st, flashLayer(st, f2, relT, 0.24, "releaseStar", function(h, k)
				local sz = 11 * (0.6 + 0.4 * easeOut(k * 4, 2))
				h:SetSize(Vector3.new(sz, sz * 0.935, sz * 0.125))
				h:PivotTo(cameraFacing(from) * CFrame.new(0, 0, 0.3) * CFrame.Angles(0, 0, k))
				return clamp01(k ^ 1.2)
			end))
			addLayer(st, flashLayer(st, sring, relT, 0.32, "releaseRing", function(h, k)
				local sz = 4 + 14 * easeOut(k, 2.2)
				h:SetSize(Vector3.new(sz, 0.104 * sz, sz))
				h:PivotTo(upright(from, dir))
				return clamp01(k ^ 1.3)
			end))
			for i = -1, 1 do
				local streak = neon(st, "StreakSheaf", if i == 0 then CORE else AMBER, Vector3.new(3.4, 1.8, 10), false)
				addLayer(st, flashLayer(st, streak, relT, 0.3, "releaseStreaks", function(h, k)
					local len = 8 + 10 * easeOut(k, 2)
					h:SetSize(Vector3.new(3.4, 1.8, len))
					h:PivotTo(CFrame.lookAlong(from + dir * (len * 0.5 + 2 + 10 * k) + right * i * 1.6 + UP * i * 0.8, dir))
					return clamp01(k ^ 1.2)
				end))
			end
		end
		local pos = discAt(t)
		local inFlight = pos ~= nil and t < catchT
		if inFlight then
			local grow = easeOut(window(t, st.releaseAt, st.releaseAt + 0.08), 2)
			local scale = (size or 3.4) + (18 - (size or 3.4)) * grow -- review 2: 18 across
			local tilt = CFrame.Angles(rad(58), 0, rad(-12)) -- tipped toward the follow camera so it reads round
			disc:SetScale(scale)
			disc:PivotTo(CFrame.lookAlong(pos, dir) * tilt * CFrame.Angles(0, (t - st.releaseAt) * 34, 0) * CFrame.new(0, -scale * 0.2, 0))
			disc:SetGlow(1)
			disc:SetAlpha(0)
			law11Construct(disc, pos)
			if halo then
				halo:SetSize(Vector3.new(1, 0.104 * 0.8, 1) * scale * 1.32)
				halo:PivotTo(CFrame.lookAlong(pos, dir) * tilt)
				halo:SetTransparency(fadeTo(0.15, warningOpacity(pos)))
			end
			if rim then
				local d = scale * 1.1
				rim:SetSize(Vector3.new(d, 0.104 * d * 1.4, d))
				rim:PivotTo(CFrame.lookAlong(pos, dir) * tilt)
				rim:SetTransparency(fadeTo(0, warningOpacity(pos)))
			end
			if head then
				local hs = 6.5 + 1.5 * math.sin(t * 40)
				head:SetSize(Vector3.new(hs, hs * 0.935, hs * 0.125))
				head:PivotTo(cameraFacing(pos) * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, 0, t * 6))
				head:SetTransparency(fadeTo(0, warningOpacity(pos)))
			end
			if trailBeam then
				trailBeam.a1.WorldPosition = pos
				local back = discAt(math.max(st.releaseAt, t - 0.12)) or pos
				trailBeam.a0.WorldPosition = back
			end
			stamp(st, "disc", scale)
		elseif t >= catchT then
			-- Caught: the shell snaps back onto the hand (or the pet's back) and settles.
			if not caught then
				caught = true
				ricochetsAtCatch = st.ricochets
				local home = hold.Position
				local power = 1 + 0.2 * ricochetsAtCatch
				cue("ShellCatch", st, home)
				burst(st, "Energy", "Starburst", { at = cameraFacing(home), size = 9 + 3 * ricochetsAtCatch, lifetime = 0.5, color = AMBERTINT })
				burst(st, "Energy", "RingPulse", { at = cameraFacing(home), size = 10 * power, lifetime = 0.45, color = AMBERTINT })
				if trailBeam and trailBeam.h then
					stopFlip(trailBeam.h)
				end
				local flash = neon(st, "StarBurst", CORE, Vector3.new(1, 0.935, 0.125), false)
				local flashAmber = neon(st, "StarBurst", AMBER, Vector3.new(1, 0.935, 0.125), true)
				local ring = neon(st, "RingTorus", AMBER_HOT, Vector3.new(1, 0.104, 1), false)
				addLayer(st, flashLayer(st, flash, catchT, 0.22, "catchFlash", function(h, k)
					local s = (5 + 2 * ricochetsAtCatch) * (0.5 + 0.5 * easeOut(k * 3, 2))
					h:SetSize(Vector3.new(s, s * 0.935, s * 0.125))
					h:PivotTo(cameraFacing(home) * CFrame.Angles(0, 0, k * 2))
					return clamp01(k ^ 0.8)
				end))
				addLayer(st, flashLayer(st, flashAmber, catchT, 0.32, "catchStar", function(h, k)
					local s = (8 + 3 * ricochetsAtCatch) * (0.5 + 0.5 * easeOut(k * 3, 2))
					h:SetSize(Vector3.new(s, s * 0.935, s * 0.125))
					h:PivotTo(cameraFacing(home) * CFrame.new(0, 0, 0.3) * CFrame.Angles(0, 0, -k))
					return clamp01(k ^ 1.2)
				end))
				addLayer(st, flashLayer(st, ring, catchT, 0.4, "catchRing", function(h, k)
					local s = 3 + 13 * power * easeOut(k, 2.2)
					h:SetSize(Vector3.new(s, 0.104 * s * 0.5, s))
					h:PivotTo(upright(home, dir))
					return clamp01(k ^ 1.4)
				end))
			end
			local settle = window(t, catchT, catchT + 0.12)
			disc:SetScale(18 + ((size or 3.4) - 18) * settle)
			hide(rim)
			hide(head)
			disc:PivotTo(hold * CFrame.Angles(0, (t - catchT) * 12 * (1 - settle), 0))
			disc:SetGlow(1 - settle * 0.7)
			law11Construct(disc, hold.Position)
			if halo then
				halo:SetTransparency(1)
			end
			-- settled back on the hand (or into the carapace), the copy fades out
			disc:SetAlpha(if st.kind == "pet" then smooth(window(t, catchT + 0.12, catchT + 0.4)) else smooth(window(t, st.tailUntil - 0.3, st.tailUntil)))
		end
		-- Trail legs: each grows from its start to the disc while the disc runs it, then lingers and fades; the
		-- return legs flare white at the catch.
		local catchFlare = envelope(t, catchT, catchT + 0.4, 0.03, 0.3)
		local power = 1 + 0.2 * (if caught then ricochetsAtCatch else st.ricochets)
		local alive = t < st.tailUntil
		for _, leg in legs do
			local a, b = leg.a, leg.b
			if leg.isReturn then
				a = bezier(returnFrom, farEnd, nearSide, homePoint(), leg.u[1])
				b = bezier(returnFrom, farEnd, nearSide, homePoint(), leg.u[2])
			end
			if not a or not b or t < leg.t0 then
				hide(leg.glow)
				hide(leg.core)
				hide(leg.haze)
				continue
			end
			local k = window(t, leg.t0, leg.t1)
			local tip = a:Lerp(b, k)
			local fade = window(t, catchT - 0.05, catchT + 0.6) -- review 1: the zigzag stands until the catch
			if leg.isReturn then
				fade = window(t, catchT + 0.2, st.tailUntil)
			end
			local law = warningOpacity((a + tip) * 0.5)
			local flare = if leg.isReturn then catchFlare else 0
			local w = (8 + 2.0 * flare * power) * (1 - 0.5 * fade)
			if stretch(leg.glow, a, tip, w) then
				leg.glow:SetColor(AMBER:Lerp(CORE, flare * 0.6))
				leg.glow:SetTransparency(fadeTo(clamp01(0.1 + fade), law))
			end
			if leg.core and stretch(leg.core, a, tip, w * 0.42) then
				leg.core:SetTransparency(fadeTo(clamp01(fade * 1.3), law))
			end
			if leg.haze and stretch(leg.haze, a, tip, w * 1.75) then
				leg.haze:SetTransparency(fadeTo(0.5 + 0.5 * fade, law))
			end
			stamp(st, if leg.isReturn then "returnTrail" else "trail", (1 - fade) * (1 + flare))
		end
		return alive
	end)

	-- The lane wake (run 4): the floor under the throw darkens navy with an amber centre line, reaching as far as the
	-- disc has flown; it flares at the catch with the return trail. Flat floor art, 18 wide inside the 26-wide lane.
	do
		local band = haze(st, "CutLine", Vector3.new(1, 0.6, 1), 0.45)
		local line = neon(st, "CutLine", AMBER, Vector3.new(1, 0.6, 1), false)
		local laneFloor = floorBelow(laneStart)
		local reach = 0
		addLayer(st, function(t)
			if t < st.releaseAt then
				hide(band)
				hide(line)
				return true
			end
			local pos = discAt(math.min(t, catchT - 0.01))
			if pos then
				reach = math.clamp(math.max(reach, (pos - laneStart):Dot(dir)), 0.5, 95)
			end
			local fade = window(t, catchT + 0.25, st.tailUntil)
			local flare = envelope(t, catchT, catchT + 0.4, 0.03, 0.3)
			local law = warningOpacity(laneFloor + dir * reach * 0.5)
			local frame = CFrame.lookAlong(laneFloor + dir * (reach * 0.5) + UP * 0.1, rightOf(dir))
			if band then
				band:SetSize(Vector3.new(reach, 0.5, 22))
				band:PivotTo(frame)
				band:SetTransparency(fadeTo(clamp01(0.42 - 0.12 * flare + 0.58 * fade), law))
			end
			if line then
				line:SetSize(Vector3.new(reach, 0.5, 6 + 3 * flare))
				line:PivotTo(frame * CFrame.new(0, 0.05, 0))
				line:SetColor(AMBER:Lerp(CORE, flare))
				line:SetTransparency(fadeTo(clamp01(0.15 + fade), law))
			end
			stamp(st, "laneWake", reach * (1 - fade))
			return t < st.tailUntil
		end)
	end

	-- The bank bursts.
	for i, p in pts do
		local ring = neon(st, "RingTorus", AMBER, Vector3.new(1, 0.104, 1), true)
		local core = if st.quality == "Full" then neon(st, "RingTorus", CORE, Vector3.new(1, 0.104, 1), false) else nil
		local star = neon(st, "StarBurst", CORE, Vector3.new(1, 0.935, 0.125), false)
		local legDir = if i < #pts then unitFlat(pts[i + 1].pos - p.pos, dir) else dir
		local axis = unitFlat(legDir + dir, dir)
		local fired = false
		addLayer(st, function(t)
			if t < p.t then
				hide(ring)
				hide(core)
				hide(star)
				return true
			end
			if not fired then
				fired = true
				cue("ShellBank", st, p.pos)
				speciesBurst(st, "RicochetBank", { at = cameraFacing(p.floor), size = 28, lifetime = 0.8, color = AMBERTINT })
				if st.quality == "Full" and i % 2 == 1 then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(p.pos), size = 12, lifetime = 0.45, color = AMBERTINT })
				end
			end
			local hold = p.t + 0.8 -- review 1: the rings are secondary bursts now
			local k = window(t, p.t, hold)
			local grow = easeOut(window(t, p.t, p.t + 0.1), 2.4)
			local law = warningOpacity(p.floor)
			local d = 6 + 24 * grow + 4 * k
			local frame = upright(p.pos, axis)
			if ring then
				ring:SetSize(Vector3.new(d, 0.104 * d * 0.7, d))
				ring:PivotTo(frame)
				ring:SetTransparency(fadeTo(clamp01(window(t, hold - 0.45, hold) ^ 1.2), law))
			end
			if core then
				local dc = d * 0.8
				core:SetSize(Vector3.new(dc, 0.104 * dc * 0.75, dc))
				core:PivotTo(frame)
				core:SetTransparency(fadeTo(clamp01(window(t, p.t + 0.08, p.t + 0.4)), law))
			end
			if star then
				local s = 9 * easeOut(window(t, p.t, p.t + 0.05), 2) * (1 - window(t, p.t + 0.05, p.t + 0.16))
				star:SetSize(Vector3.new(math.max(0.1, s), math.max(0.1, s) * 0.935, 0.6))
				star:PivotTo(cameraFacing(p.pos))
				star:SetTransparency(if s > 0.2 then fadeTo(0, law) else 1)
			end
			stamp(st, "bankRing", d * (1 - k))
			if k >= 1 then
				free(st, ring)
				free(st, core)
				free(st, star)
				return false
			end
			return true
		end)
	end

	if st.kind == "pet" then
		st.perform = function(t, motion)
			local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.3)
			-- coil: the body winds to the right, neck draws in, the left foreleg braces; whip: the body snaps left,
			-- neck out, the right foreleg follows through; catch: rear up and brace as the shell lands back on.
			poseAdd(motion, "Body", rot(4, -30, 6), load)
			poseAdd(motion, "Body", rot(-4, 34, -8), strike)
			poseAdd(motion, "Neck", rot(24, 10, 0), load)
			poseAdd(motion, "Neck", rot(-22, -14, 0), strike)
			poseAdd(motion, "Head", rot(10, 0, 0), load)
			poseAdd(motion, "Head", rot(-12, -18, 0), strike)
			poseAdd(motion, "ForeL", rot(-18, 0, 14), load)
			poseAdd(motion, "ForeR", rot(20, -40, -12), strike)
			poseAdd(motion, "Tail", rot(0, 30, 0), load)
			poseAdd(motion, "Tail", rot(0, -30, 0), strike)
			local watch = envelope(t, st.contactAt, catchT, 0.2, 0.15) * (1 - recover * 0)
			poseAdd(motion, "Head", rot(-8, 0, 0), watch)
			local catchPose = envelope(t, catchT - 0.12, catchT + 0.35, 0.1, 0.25)
			motion.rootPivot = "hind"
			motion.root = rot(12 * catchPose, 0, 0)
			for _, s in { "L", "R" } do
				poseAdd(motion, "Fore" .. s, rot(30, 0, 0), catchPose)
			end
		end
	end
end

-- F · Shell slide. The avatar rides the shield like a sled (the pet flips onto its own back and rides its carapace)
-- down the dash; sparks pour off the rim, a rooster tail of spark streaks stands behind, three sled afterimages hang,
-- then the spark wake detonates along the lane: seven spark pillars 14 tall erupt on the sweep clock over a scorched
-- cut line.
function Moves.F(st)
	local fp = partFootprint(st, st.parts[1] or { index = 1 }) or st.footprint or {}
	local laneStart = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or st.origin)
	local dir, right = st.direction, rightOf(st.direction)
	local length = fp.length or 70
	local mv = st.kit.movement
	local moveStart = (mv and mv.start) or st.releaseAt
	local moveEnd = (mv and mv.finish) or (st.releaseAt + 0.25)
	local isPet = st.kind == "pet"
	local sled = if isPet then nil else heldShell(st, SHELL, "S12Sled")
	local tailL = neon(st, "StreakSheaf", AMBER_HOT, Vector3.new(4, 2, 12), false)
	local tailR = neon(st, "StreakSheaf", AMBER, Vector3.new(4, 2, 12), false)
	local rooster = neon(st, "StreakSheaf", CORE, Vector3.new(3, 1.6, 13), false)
	local scorch = neon(st, "CutLine", AMBER, Vector3.new(1, 0.6, 0.6), false)
	local scorchHaze = haze(st, "CutLine", Vector3.new(1, 1.2, 1.2), 0.6)
	local ghosts = {}
	local sparked = {}
	local function riderFloor()
		local root = casterRoot(st)
		if not root then
			return nil
		end
		return floorBelow(root.Position), root
	end
	local riderStart
	addLayer(st, function(t)
		local floorAt = riderFloor()
		if not floorAt then
			return t < st.tailUntil
		end
		riderStart = riderStart or floorAt
		local law = warningOpacity(floorAt)
		-- The sled (avatar): the shield drops from the hand, flips dome-down under the feet during the wind-up.
		if sled then
			local frame, size = holdFrame(st)
			local w = window(t, st.windupAt, st.windupAt + 0.3)
			local onFeet = CFrame.lookAlong(floorAt + UP * 0.45, dir) * CFrame.Angles(rad(8), 0, math.pi) * CFrame.new(0, -0.45, 0)
			local s = (size or 3.4) + (6 - (size or 3.4)) * smooth(w)
			sled:SetScale(s)
			if frame and w < 1 then
				sled:PivotTo(frame:Lerp(onFeet, smooth(w)))
			else
				local rock = math.sin((t - st.windupAt) * 22) * 4 * window(t, moveStart, moveEnd)
				sled:PivotTo(onFeet * CFrame.Angles(0, 0, rad(rock)))
			end
			sled:SetGlow(envelope(t, st.windupAt + 0.2, st.contactAt + 0.3, 0.1, 0.3))
			local out = smooth(window(t, st.tailUntil - 0.35, st.tailUntil))
			sled:SetAlpha(out)
			law11Construct(sled, floorAt)
		end
		-- Sparks off the rim while riding: rear streaks, a rooster tail and Niagara spark bursts.
		local riding = envelope(t, moveStart - 0.05, moveEnd + 0.2, 0.04, 0.2)
		local rear = floorAt - dir * 3 + UP * 0.8
		for i, h in { tailL, tailR } do
			if h then
				local side = if i == 1 then -1 else 1
				h:SetSize(Vector3.new(3.4, 1.8, 10 + 6 * riding))
				h:PivotTo(CFrame.lookAlong(rear + right * side * 1.8 + dir * -5, dir) * CFrame.Angles(rad(6), rad(side * 10), 0))
				h:SetTransparency(fadeTo(1 - 0.9 * riding, law))
			end
		end
		if rooster then
			rooster:SetSize(Vector3.new(3, 1.6, 14))
			rooster:PivotTo(CFrame.lookAlong(rear + UP * 5 - dir * 4, (dir - UP * 1.4).Unit))
			rooster:SetTransparency(fadeTo(1 - 0.85 * riding, law))
		end
		stamp(st, "sledSparks", riding)
		for k = 1, 3 do
			local at = moveStart + (moveEnd - moveStart) * (k - 1) / 2
			if t >= at and not sparked[k] and (st.quality == "Full" or k == 2) then
				sparked[k] = true
				burst(st, "Energy", "SparkShower", { at = CFrame.new(rear), size = 11, lifetime = 0.55, color = AMBERTINT, velocity = -dir * 26 + UP * 6 })
				if k == 2 then
					burst(st, "Impact", "SkidDust", { at = CFrame.new(floorAt), size = 14, lifetime = 0.7, color = AMBERTINT, direction = -dir })
				end
			end
		end
		-- Afterimages: three ghost sleds hang where the rider passed, then fade as the wake detonates.
		for k = 1, 3 do
			local at = moveStart + (moveEnd - moveStart) * (0.25 + 0.3 * (k - 1))
			if t >= at and not ghosts[k] then
				local g = construct(st, SHELL_LITE, if isPet then 5 else 6, "S12SledGhost")
				g:PivotTo(CFrame.lookAlong(floorAt + UP * 0.6, dir) * CFrame.Angles(rad(8), 0, math.pi) * CFrame.new(0, -0.4, 0))
				ghosts[k] = { c = g, at = at, pos = floorAt }
			end
		end
		for _, g in ghosts do
			local k = window(t, g.at, st.contactAt + 0.35)
			g.c:SetAlpha(0.35 + 0.65 * k)
			g.c:SetGlow(1 - k)
			law11Construct(g.c, g.pos)
		end
		-- The scorched cut line along the path (flat, inside the lane).
		local reachNow = math.clamp(((floorAt - laneStart):Dot(dir)), 0, length)
		local lineLen = math.max(0.5, reachNow)
		local lineFade = window(t, st.contactAt + 0.3, st.tailUntil)
		if scorch then
			scorch:SetSize(Vector3.new(lineLen, 0.5, 2.4))
			scorch:PivotTo(CFrame.lookAlong(laneStart + dir * (lineLen * 0.5) + UP * 0.12, right))
			scorch:SetTransparency(fadeTo(if t < moveStart then 1 else clamp01(0.1 + lineFade), law))
		end
		if scorchHaze then
			scorchHaze:SetSize(Vector3.new(lineLen, 0.4, 5))
			scorchHaze:PivotTo(CFrame.lookAlong(laneStart + dir * (lineLen * 0.5) + UP * 0.08, right))
			scorchHaze:SetTransparency(fadeTo(if t < moveStart then 1 else 0.55 + 0.45 * lineFade, law))
		end
		return t < st.tailUntil
	end)

	-- The launch at release (run 1: burst 0.15 s): a star flash at the rider's feet, an upright kick ring and a fan of
	-- speed streaks thrown forward down the lane, all standing (no floor art behind the lane start).
	do
		local relT = moveStart
		local kick = neon(st, "RingTorus", AMBER_HOT, Vector3.new(1, 0.104, 1), true)
		local flashA = neon(st, "StarBurst", AMBER, Vector3.new(1, 0.935, 0.125), true)
		local flashC = neon(st, "StarBurst", CORE, Vector3.new(1, 0.935, 0.125), false)
		local startAt
		local function feet()
			if not startAt then
				local root = casterRoot(st)
				startAt = if root then floorBelow(root.Position) else laneStart
			end
			return startAt
		end
		addLayer(st, flashLayer(st, kick, relT, 0.35, "launchRing", function(h, k)
			local sz = 5 + 9 * easeOut(k, 2)
			h:SetSize(Vector3.new(sz, 0.104 * sz * 1.2, sz))
			h:PivotTo(upright(feet() + UP * (sz * 0.5) + dir * 2, dir))
			return clamp01(k ^ 1.3)
		end))
		addLayer(st, flashLayer(st, flashA, relT, 0.25, "launchStar", function(h, k)
			local sz = 9 * (0.6 + 0.4 * easeOut(k * 4, 2))
			h:SetSize(Vector3.new(sz, sz * 0.935, sz * 0.125))
			h:PivotTo(cameraFacing(feet() + UP * 3))
			return clamp01(k ^ 1.2)
		end))
		addLayer(st, flashLayer(st, flashC, relT, 0.16, "launchFlash", function(h, k)
			local sz = 6 * (0.6 + 0.4 * easeOut(k * 4, 2))
			h:SetSize(Vector3.new(sz, sz * 0.935, sz * 0.125))
			h:PivotTo(cameraFacing(feet() + UP * 3) * CFrame.new(0, 0, 0.3))
			return clamp01(k ^ 1.5)
		end))
		for i = -2, 2 do
			local streak = neon(st, "StreakSheaf", if i == 0 then CORE else AMBER, Vector3.new(3.4, 1.8, 12), false)
			addLayer(st, flashLayer(st, streak, relT, 0.35, "launchStreaks", function(h, k)
				local len = 10 + 12 * easeOut(k, 2)
				h:SetSize(Vector3.new(3.4, 1.8, len))
				h:PivotTo(CFrame.lookAlong(feet() + dir * (len * 0.5 + 3 + 16 * k) + right * i * 2.6 + UP * (1.5 + math.abs(i)), dir))
				return clamp01(k ^ 1.2)
			end))
		end
	end

	-- The wake detonates: seven spark pillars on the sweep clock.
	local sweepDur = (fp.sweep and fp.sweep.duration) or 0.2
	local stations = { 6, 15, 25, 35, 45, 55, 65 }
	for i, s in stations do
		local pos = floorBelow(laneStart + dir * (s * length / 70) + right * (if i % 2 == 1 then 3.5 else -3.5))
		local t0 = st.contactAt + sweepDur * (s / 70)
		local col = neon(st, "PillarColumn", AMBER, Vector3.new(3.6, 14, 3.6), true)
		local coreCol = neon(st, "PillarColumn", CORE, Vector3.new(1.6, 14, 1.6), false)
		local base = neon(st, "ShockDisc", AMBER_HOT, Vector3.new(7, 0.45, 7), false)
		local fired = false
		addLayer(st, function(t)
			if t < t0 then
				hide(col)
				hide(coreCol)
				hide(base)
				return true
			end
			if not fired then
				fired = true
				if i == 1 then
					cue("WakeDetonate", st, pos)
				end
				if (st.quality == "Full" and i % 2 == 1) or i == 4 then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(pos + UP * 3), size = 14, lifetime = 0.5, color = AMBERTINT })
				end
			end
			local k = window(t, t0, t0 + 0.75)
			local rise = easeOut(window(t, t0, t0 + 0.07), 2)
			local h = 14 * rise * (1 + 0.1 * k)
			local law = warningOpacity(pos)
			for j, m in { col, coreCol } do
				if m then
					local w = (if j == 1 then 3.6 else 1.6) * (1 - 0.55 * k)
					m:SetSize(Vector3.new(w, math.max(0.2, h), w))
					m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 3, 0))
					m:SetTransparency(fadeTo(clamp01(k ^ 1.3 + (if j == 1 then 0.05 else 0)), law))
				end
			end
			if base then
				local r = 3 + 4 * easeOut(k * 2, 2)
				base:SetSize(Vector3.new(r * 2, 0.45, r * 2))
				base:PivotTo(CFrame.new(pos + UP * 0.1))
				base:SetTransparency(fadeTo(clamp01(k * 1.4), law))
			end
			stamp(st, "sparkPillar", h * (1 - k))
			if k >= 1 then
				free(st, col)
				free(st, coreCol)
				free(st, base)
				return false
			end
			return true
		end)
	end

	if isPet then
		st.perform = function(t, motion)
			-- flip onto its back with a hop, ride the carapace with the legs paddling in the air, flip back
			local flip = smooth(window(t, st.windupAt, st.windupAt + 0.3)) * (1 - smooth(window(t, st.tailUntil - 0.45, st.tailUntil - 0.1)))
			local hop = math.sin(math.pi * clamp01(window(t, st.windupAt, st.windupAt + 0.3))) + math.sin(math.pi * clamp01(window(t, st.tailUntil - 0.45, st.tailUntil - 0.1)))
			local riding = envelope(t, moveStart, moveEnd + 0.2, 0.05, 0.2)
			motion.rootPivot = "centre"
			motion.root = CFrame.new(0, 1.4 * hop - 0.15 * flip, 0) * CFrame.Angles(rad(-8 * riding * flip), 0, math.pi * flip) * CFrame.Angles(0, rad(math.sin(t * 20) * 6 * riding), 0)
			local paddle = math.sin(t * 26)
			poseAdd(motion, "ForeL", rot(30 * paddle, 0, 20), flip)
			poseAdd(motion, "ForeR", rot(-30 * paddle, 0, -20), flip)
			poseAdd(motion, "HindL", rot(-26 * paddle, 0, 18), flip)
			poseAdd(motion, "HindR", rot(26 * paddle, 0, -18), flip)
			poseAdd(motion, "Neck", rot(-20, 0, 0), flip)
			poseAdd(motion, "Tail", rot(-25, 0, 0), flip)
		end
	end
end

-- R · Hold the line. The shell flies from the hand (or off the pet's back) and slams edge-down into the floor in front
-- of the caster; a faceted amber hemisphere of force 24 tall blooms from it over the caster (Guard), shimmers while it
-- stands, then bursts outward: the dome swells and shatters, a standing ring wall races out to the footprint edge, a
-- floor shock ring and the ShockDome bake follow. The shell pops free and flies home in the tail.
function Moves.R(st)
	local fp = partFootprint(st, st.parts[1] or { index = 1 }) or st.footprint or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or st.origin)
	local radius = fp.radius or 22
	local dir, right = st.direction, rightOf(st.direction)
	local plantAt = floorBelow(centre + dir * 6) -- run 7: further ahead so the follow camera stays clear of the dome
	local plantT = st.windupAt + (st.releaseAt - st.windupAt) * 0.7
	local burstT, burstEnd = st.contactAt, st.contactAt + ((fp.sweep and fp.sweep.duration) or 0.3)
	local shell = heldShell(st, SHELL, "S12PlantedShell")
	local dome = neon(st, "DomeHex", AMBER, Vector3.new(44, 24, 44), false, { transparency = 0.6 })
	local domeInner = neon(st, "DomeSmooth", CORE, Vector3.new(40, 21, 40), false, { transparency = 0.85 })
	local domeHaze = mesh(st, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = NAVY, outline = false, transparency = 0.82, size = Vector3.new(46, 25, 46), cframe = PARK })
	local rim = neon(st, "RingTorus", AMBER_HOT, Vector3.new(44, 1.2, 44), false)
	local wall = neon(st, "RingWall", AMBER, Vector3.one, true)
	local wallCore = neon(st, "RingWall", CORE, Vector3.one, false)
	local floorRing = neon(st, "ShockDisc", AMBER, Vector3.new(1, 0.065, 1), false)
	local shards = {}
	if st.quality == "Full" then
		for k = 1, 6 do
			shards[k] = neon(st, "Shard", if k % 2 == 0 then CORE else AMBER, Vector3.new(1.4, 0.8, 3.2), false)
		end
	end
	local planted, bloomed, burstFired = false, false, false
	local flyFrom
	addLayer(st, function(t)
		local frame, size = holdFrame(st)
		local law = warningOpacity(plantAt)
		-- The shell: carried, flung to the plant point and driven edge-down; home again in the tail.
		local returnT0 = st.tailUntil - 0.55
		local plantedFrame = upright(plantAt + UP * 2.6, dir) * CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, 0)
		plantedFrame = CFrame.lookAlong(plantAt + UP * 2.4, dir) * CFrame.Angles(HALF_PI, 0, 0) * CFrame.new(0, -0.6, 0)
		if t < plantT then
			local w = window(t, st.windupAt, plantT)
			local start = frame or plantedFrame
			flyFrom = start
			local arc = start:Lerp(plantedFrame, easeOut(w, 1.6))
			shell:SetScale((size or 3.4) + (7 - (size or 3.4)) * w)
			shell:PivotTo(arc * CFrame.new(0, 3 * 4 * w * (1 - w), 0) * CFrame.Angles(0, w * 9, 0))
			shell:SetGlow(w)
		elseif t < returnT0 then
			if not planted then
				planted = true
				cue("ShellPlant", st, plantAt)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(plantAt), size = 12, lifetime = 0.7, color = AMBERTINT })
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(plantAt + UP * 2), size = 9, lifetime = 0.4, color = AMBERTINT })
			end
			shell:SetScale(7)
			shell:PivotTo(plantedFrame)
			shell:SetGlow(0.6 + 0.4 * math.abs(math.sin(t * 9)))
		else
			local w = window(t, returnT0, st.tailUntil - 0.1)
			local home = frame or plantedFrame
			shell:SetScale(7 + ((size or 3.4) - 7) * w)
			shell:PivotTo(plantedFrame:Lerp(home, easeOut(w, 1.8)) * CFrame.new(0, 3 * 4 * w * (1 - w), 0))
			shell:SetGlow(1 - w)
		end
		shell:SetAlpha(smooth(window(t, st.tailUntil - 0.15, st.tailUntil - 0.02)))
		law11Construct(shell, plantAt)
		stamp(st, "plantedShell", 1)
		return t < st.tailUntil
	end)
	addLayer(st, function(t)
		if t < st.releaseAt then
			for _, h in { dome, domeInner, domeHaze, rim, wall, wallCore, floorRing } do
				hide(h)
			end
			for _, s in shards do
				hide(s)
			end
			return true
		end
		if not bloomed then
			bloomed = true
			cue("DomeBloom", st, centre)
			track(st, burst(st, "Energy", "PlasmaShell", { at = CFrame.new(plantAt + UP * 3), size = 14, color = AMBERTINT, loopFor = math.max(0.3, burstT - st.releaseAt + 0.1) }))
		end
		local law = warningOpacity(centre)
		local bloom = easeOut(window(t, st.releaseAt, st.releaseAt + 0.12), 2.2)
		local swell = easeOut(window(t, burstT, burstEnd), 1.8)
		local gone = window(t, burstT + 0.05, burstEnd + 0.15)
		local shimmer = 0.06 * math.sin(t * 14)
		local domeR = 12 -- review 1: the camera sat inside a 44-wide dome; this one stands well off the camera
		local sx = domeR * 2 * (0.15 + 0.85 * bloom) * (1 + 0.12 * swell) -- run 8: no big swell toward the camera
		local sy = 22 * (0.15 + 0.85 * bloom) * (1 + 0.15 * swell)
		if dome then
			dome:SetSize(Vector3.new(sx, sy, sx))
			dome:PivotTo(CFrame.new(plantAt) * CFrame.Angles(0, t * 0.4, 0))
			dome:SetTransparency(fadeTo(clamp01(0.45 + shimmer + 0.55 * gone), law))
		end
		if domeInner then
			domeInner:SetSize(Vector3.new(sx * 0.9, sy * 0.88, sx * 0.9))
			domeInner:PivotTo(CFrame.new(plantAt) * CFrame.Angles(0, -t * 0.7, 0))
			domeInner:SetTransparency(fadeTo(clamp01(0.68 - 0.4 * envelope(t, burstT - 0.08, burstT + 0.1, 0.06, 0.08) + 0.18 * gone), law))
		end
		if domeHaze then
			domeHaze:SetSize(Vector3.new(sx * 1.05, sy * 1.04, sx * 1.05))
			domeHaze:PivotTo(CFrame.new(plantAt))
			domeHaze:SetTransparency(fadeTo(clamp01(0.62 + 0.38 * gone), law))
		end
		if rim then
			rim:SetSize(Vector3.new(sx, 1.4, sx))
			rim:PivotTo(CFrame.new(plantAt + UP * 0.3))
			rim:SetTransparency(fadeTo(clamp01(0.05 + gone), law))
		end
		stamp(st, "forceDome", sy * (1 - gone))
		-- The burst: a standing ring wall and a floor shock ring race out to the edge on the sweep clock.
		if t >= burstT then
			if not burstFired then
				burstFired = true
				cue("DomeBurst", st, centre)
				burst(st, "Impact", "ShockDome", { at = CFrame.new(centre), size = radius * 2.2, lifetime = 0.8, color = AMBERTINT })
				burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * 1), size = radius * 2, lifetime = 0.6, color = AMBERTINT, flat = true })
			end
			local r = window(t, burstT, burstEnd)
			local f = window(t, burstEnd, burstEnd + 0.6)
			local wr = math.max(2, radius * easeOut(r, 1.6))
			local wh = 16 * (1 - 0.7 * easeOut(r, 1.6)) -- run 7: the wall lowers as it nears the camera at the edge
			local wsize = Vector3.new(wr * 2, wh, wr * 2)
			if wall then
				wall:SetSize(wsize)
				wall:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 2, 0))
				wall:SetTransparency(fadeTo(clamp01(math.max(f ^ 1.2, 0.85 * r)), law)) -- run 8: thins as it nears the camera
			end
			if wallCore then
				wallCore:SetSize(wsize * Vector3.new(0.97, 0.6, 0.97))
				wallCore:PivotTo(CFrame.new(centre) * CFrame.Angles(0, -t * 2, 0))
				wallCore:SetTransparency(fadeTo(clamp01(math.max(0.2 + f * 1.4, 0.9 * r)), law))
			end
			if floorRing then
				floorRing:SetSize(Vector3.new(wr * 2, 0.6, wr * 2))
				floorRing:PivotTo(CFrame.new(centre + UP * 0.08))
				floorRing:SetTransparency(fadeTo(clamp01(0.05 + f), law))
			end
			for k, s in shards do
				local a = k * math.pi / 3 + 0.4
				local out = (unitFlat(dir) * math.cos(a) + right * math.sin(a))
				local d = (radius * 0.9) * easeOut(r, 1.4) + 6 * f
				local p = centre + out * d + UP * (12 + 6 * math.sin(k) - 10 * f * f)
				s:PivotTo(CFrame.lookAlong(p, out) * CFrame.Angles(t * 6, 0, t * 4))
				s:SetTransparency(fadeTo(clamp01(f ^ 1.5), warningOpacity(p)))
			end
			stamp(st, "burstWall", wh * (1 - f))
			if f >= 1 then
				return false
			end
		else
			hide(wall)
			hide(wallCore)
			hide(floorRing)
			for _, s in shards do
				hide(s)
			end
		end
		return t < st.tailUntil
	end)
	if st.kind == "pet" then
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, plantT, 0.12, 0.3)
			-- rear up high, forelegs raised, then stamp down and brace wide behind the planted shell; head low,
			-- staring through the dome; a shove forward on the burst
			local brace = envelope(t, plantT, burstEnd + 0.3, 0.08, 0.3)
			local shove = envelope(t, burstT - 0.05, burstT + 0.3, 0.05, 0.2)
			motion.rootPivot = "hind"
			motion.root = CFrame.new(0, 0.9 * load - 0.25 * brace, -0.6 * shove) * rot(30 * load - 6 * brace, 0, 0)
			for _, s in { "L", "R" } do
				local side = if s == "L" then -1 else 1
				poseAdd(motion, "Fore" .. s, rot(60, 0, 0), load)
				poseAdd(motion, "Fore" .. s, rot(-12, side * -16, side * 22), brace)
				poseAdd(motion, "Hind" .. s, rot(10, 0, side * 16), brace)
			end
			poseAdd(motion, "Neck", rot(26, 0, 0), load)
			poseAdd(motion, "Neck", rot(-16, 0, 0), brace)
			poseAdd(motion, "Head", rot(-10, 0, 0), brace + strike * 0.3)
			poseAdd(motion, "Tail", rot(-30, 0, 0), brace)
		end
	end
end

-- Q · Shell game. The shell is flung up over the field and splits into seven at the apex; the seven dive and strike
-- the server's ring of bank points, rebound off each other and off the field's edge in a storm of spinning discs with
-- weaving light trails (the species ShellStorm bake) inside a cage of light bars 48 tall standing on the rim, then
-- converge high over the centre into one shell 30 across that falls flat on the centre (MergeSlam bake, floor shock
-- ring, standing ring wall). Stun. The great shell then flies home, shrinking, in the tail.
function Moves.Q(st)
	local dir, right = st.direction, rightOf(st.direction)
	local strikes, rebounds, catch = {}, {}, nil
	for _, part in st.parts do
		if part.bank then
			table.insert(if #strikes < 7 then strikes else rebounds, part)
		elseif part.catch then
			catch = part
		end
	end
	table.sort(strikes, function(a, b)
		return a.at < b.at
	end)
	-- Parts arrive time-ordered, so the first seven banks are the strikes; re-split by time to be sure.
	local allBanks = {}
	for _, p in strikes do
		table.insert(allBanks, p)
	end
	for _, p in rebounds do
		table.insert(allBanks, p)
	end
	table.sort(allBanks, function(a, b)
		return a.at < b.at
	end)
	strikes, rebounds = {}, {}
	for i, p in allBanks do
		table.insert(if i <= 7 then strikes else rebounds, p)
	end
	local centreFp = catch and partFootprint(st, catch)
	local centre = floorBelow((centreFp and centreFp.origin) or partCentre(st, strikes[1]))
	local fieldR = (centreFp and centreFp.radius) or 30
	local mergeT = if catch then catch.at else st.contactAt + 1.6
	local apex = centre + UP * 24
	local splitT = st.windupAt + (st.releaseAt - st.windupAt) * 0.62
	local stormEnd = mergeT - 0.3
	local shells = {}
	for k = 1, 7 do
		local sh = construct(st, SHELL_LITE, 6.2, "S12StormShell")
		sh:SetAlpha(1)
		local s = strikes[k]
		local r = rebounds[k]
		local a = (k - 1) * math.pi * 2 / 7 + 0.4
		local edgeDir = unitFlat(dir * math.cos(a) + right * math.sin(a))
		shells[k] = {
			c = sh,
			hover = apex + edgeDir * 9 + UP * (2 * math.sin(k * 1.7)),
			strike = s and (floorBelow(partCentre(st, s)) + UP * 1.2),
			strikeT = s and s.at or st.contactAt,
			edge = centre + edgeDir * (fieldR - 2) + UP * (16 + 8 * hash(k)),
			edgeT = s and (s.at + 0.28) or st.contactAt + 0.3,
			rebound = r and (floorBelow(partCentre(st, r)) + UP * 6),
			reboundT = r and r.at or (st.contactAt + 0.7),
			orbitA = a,
			trail = {},
		}
	end
	local main = heldShell(st, SHELL, "S12GameShell")
	local great = construct(st, SHELL, 30, "S12GreatShell", NAVY)
	great:SetAlpha(1)
	-- The cage: light bars standing on the rim, crossing in pairs, skipping the camera side within 12 studs of the
	-- caster (law 8 camera cone).
	local bars = {}
	local casterPos = floorBelow(st.origin or centre)
	local barCount = if st.quality == "Full" then 14 else 8
	for k = 1, barCount do
		local a = (k - 1) * math.pi * 2 / barCount
		local base = centre + unitFlat(dir * math.cos(a) + right * math.sin(a)) * (fieldR - 0.5)
		if flat(base - casterPos).Magnitude > 12 then
			local b = { a = a, glow = neon(st, "BeamCylinder", AMBER, Vector3.one, false), lean = if k % 2 == 0 then 1 else -1 }
			if st.quality == "Full" then
				b.core = neon(st, "BeamCylinder", CORE, Vector3.one, false)
			end
			table.insert(bars, b)
		end
	end
	local trailMeshes = {}
	for k = 1, 7 do
		trailMeshes[k] = { neon(st, "BeamCylinder", AMBER_HOT, Vector3.one, false), if st.quality == "Full" then neon(st, "BeamCylinder", AMBER, Vector3.one, false) else nil }
	end
	-- A deep navy storm haze fills the cage (the dark value under the bright discs and bars).
	local stormHaze = mesh(st, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = NAVY, outline = false, transparency = 0.7, size = Vector3.new(1, 0.4717, 1), cframe = PARK })
	addLayer(st, function(t)
		if not stormHaze then
			return false
		end
		local on = envelope(t, st.releaseAt, mergeT + 0.2, 0.2, 0.3)
		if on <= 0 then
			stormHaze:SetTransparency(1)
			return t < mergeT + 0.3
		end
		local d = (fieldR - 1) * 2
		stormHaze:SetSize(Vector3.new(d, 34, d))
		stormHaze:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 0.3, 0))
		stormHaze:SetTransparency(fadeTo(1 - 0.32 * on, warningOpacity(centre)))
		stamp(st, "stormHaze", on)
		return t < mergeT + 0.3
	end)
	local floorRing = neon(st, "ShockDisc", AMBER, Vector3.new(1, 0.065, 1), true)
	local slamWall = neon(st, "RingWall", AMBER_HOT, Vector3.one, true)
	local slamHaze = haze(st, "ShockDisc", Vector3.new(1, 0.065, 1), 0.5)
	local splitFired, stormFired, mergeFired = false, false, false
	local struck = {}

	local function shellPos(s, t)
		if t < splitT then
			return nil
		elseif t < st.releaseAt then
			local w = easeOut(window(t, splitT, splitT + 0.25), 2)
			return apex:Lerp(s.hover, w) + UP * math.sin(t * 6 + s.orbitA) * 0.6
		elseif t < s.strikeT then
			local k = window(t, st.releaseAt, s.strikeT)
			return s.hover:Lerp(s.strike, k * k)
		elseif t < s.edgeT then
			local k = window(t, s.strikeT, s.edgeT)
			return s.strike:Lerp(s.edge, easeOut(k, 1.6))
		elseif t < s.reboundT then
			local k = window(t, s.edgeT, s.reboundT)
			return s.edge:Lerp(s.rebound, smooth(k))
		elseif t < stormEnd then
			-- the storm: orbit the field high and low, weaving
			local k = window(t, s.reboundT, stormEnd)
			local a = s.orbitA + (t - s.reboundT) * 5
			local r = (fieldR - 6) * (0.55 + 0.35 * math.sin(t * 3 + s.orbitA * 2))
			local h = 10 + 26 * (0.5 + 0.5 * math.sin(t * 4.2 + s.orbitA * 3))
			local orbit = centre + unitFlat(dir * math.cos(a) + right * math.sin(a)) * r + UP * h
			return s.rebound:Lerp(orbit, smooth(math.min(1, k * 3)))
		elseif t < mergeT - 0.15 then
			local k = window(t, stormEnd, mergeT - 0.15)
			local a = s.orbitA + (stormEnd - s.reboundT) * 5
			local from = centre + unitFlat(dir * math.cos(a) + right * math.sin(a)) * ((fieldR - 6) * 0.6) + UP * 22
			return from:Lerp(centre + UP * 30, easeOut(k, 2))
		end
		return nil
	end

	addLayer(st, function(t)
		local frame, size = holdFrame(st)
		local law = warningOpacity(centre)
		-- The single shell: flung up and forward from the caster to the apex over the field.
		if t < splitT then
			local w = window(t, st.windupAt + 0.1, splitT)
			local from = frame or CFrame.new(casterPos + UP * 3)
			local pos = from.Position:Lerp(apex, easeOut(w, 1.7)) + UP * (14 * 4 * w * (1 - w))
			main:SetScale((size or 3.4) + (6 - (size or 3.4)) * w)
			main:PivotTo(CFrame.new(pos) * CFrame.Angles(rad(70) * w, t * 18, 0))
			main:SetGlow(w)
			main:SetAlpha(if t < st.windupAt + 0.1 and st.kind == "pet" then 1 else 0)
			law11Construct(main, pos)
		else
			main:SetAlpha(1)
			if not splitFired then
				splitFired = true
				cue("ShellSplit", st, apex)
				burst(st, "Energy", "Starburst", { at = cameraFacing(apex), size = 16, lifetime = 0.5, color = AMBERTINT })
			end
		end
		-- The seven.
		for k, s in shells do
			local pos = shellPos(s, t)
			if pos then
				s.c:SetAlpha(0)
				s.c:PivotTo(CFrame.new(pos) * CFrame.Angles(rad(25 + 15 * math.sin(k)), t * (22 + k), rad(10)))
				s.c:SetGlow(0.5 + 0.5 * math.abs(math.sin(t * 7 + k)))
				law11Construct(s.c, pos)
				table.insert(s.trail, 1, pos)
				if #s.trail > 8 then
					table.remove(s.trail)
				end
			else
				s.c:SetAlpha(1)
				table.clear(s.trail)
			end
			if s.strike and t >= s.strikeT and not struck[k] then
				struck[k] = true
				if k == 1 then
					cue("StormStrikes", st, s.strike)
				end
				if st.quality == "Full" and k % 2 == 1 then
					speciesBurst(st, "RicochetBank", { at = cameraFacing(floorBelow(s.strike)), size = 22, lifetime = 0.7, color = AMBERTINT })
				end
			end
			-- trails: the last eight positions as two light segments (newest bright)
			local tm = trailMeshes[k]
			if #s.trail >= 3 and t < mergeT then
				local a, m, b = s.trail[1], s.trail[math.min(4, #s.trail)], s.trail[#s.trail]
				local tl = warningOpacity(a)
				if stretch(tm[1], m, a, 1.0) then
					tm[1]:SetTransparency(fadeTo(0.05, tl))
				end
				if tm[2] and stretch(tm[2], b, m, 1.6) then
					tm[2]:SetTransparency(fadeTo(0.45, tl))
				end
			else
				hide(tm[1])
				hide(tm[2])
			end
		end
		stamp(st, "stormShells", if t >= st.releaseAt and t < mergeT then 7 else 0)
		-- The cage of light: bars rise at release, weave round through the storm, shatter at the merge.
		local rise = easeOut(window(t, st.releaseAt, st.releaseAt + 0.18), 2)
		local cageOut = window(t, mergeT, mergeT + 0.35)
		for _, b in bars do
			if t < st.releaseAt or cageOut >= 1 then
				hide(b.glow)
				hide(b.core)
			else
				local a = b.a + (t - st.releaseAt) * 0.5
				local base = centre + unitFlat(dir * math.cos(a) + right * math.sin(a)) * (fieldR - 0.5)
				local a2 = a + b.lean * 0.7
				local topR = fieldR - 7
				local top = centre + unitFlat(dir * math.cos(a2) + right * math.sin(a2)) * topR + UP * (48 * rise)
				local bl = warningOpacity(base)
				-- law 8: a bar whose base or top swings within 16 studs of the caster (the camera side) is hidden
				local near = flat(base - casterPos).Magnitude < 16 or flat(top - casterPos).Magnitude < 16
					or (base - casterPos):Dot(dir) < 4
				if near then
					hide(b.glow)
					hide(b.core)
				elseif stretch(b.glow, base, top, 2.4) then
					b.glow:SetTransparency(fadeTo(clamp01(0.1 + cageOut), bl))
				end
				if b.core and not near and stretch(b.core, base, top, 0.9) then
					b.core:SetTransparency(fadeTo(clamp01(cageOut * 1.2), bl))
				end
			end
		end
		stamp(st, "cage", 48 * rise * (1 - cageOut))
		if t >= st.releaseAt and not stormFired then
			stormFired = true
			track(st, speciesBurst(st, "ShellStorm", { at = cameraFacing(centre), size = 60, color = AMBERTINT, loopFor = math.max(0.4, mergeT - st.releaseAt) }))
		end
		-- The merge: the great shell forms high over the centre and falls flat on it.
		local formT = mergeT - 0.32
		if t < formT then
			great:SetAlpha(1)
		elseif t < st.tailUntil then
			local fall = window(t, formT, mergeT)
			local y = 30 * (1 - fall * fall)
			local homeT = st.tailUntil - 0.75
			if t < homeT then
				local form = easeOut(window(t, formT, formT + 0.12), 2)
				great:SetScale(30 * (0.4 + 0.6 * form))
				great:PivotTo(CFrame.new(centre + UP * y) * CFrame.Angles(0, t * (if t < mergeT then 4 else 0.5), 0))
				great:SetGlow(1 - 0.6 * window(t, mergeT, mergeT + 0.6))
				great:SetAlpha(0)
			else
				local w = window(t, homeT, st.tailUntil - 0.05)
				local home = (frame and frame.Position) or (casterPos + UP * 3)
				local pos = centre:Lerp(home, easeOut(w, 1.6)) + UP * (16 * 4 * w * (1 - w))
				great:SetScale(30 + ((size or 3.4) - 30) * easeOut(w, 1.4))
				great:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 10, 0))
				great:SetGlow(0.4 + 0.6 * w)
				great:SetAlpha(smooth(window(t, st.tailUntil - 0.2, st.tailUntil - 0.05)))
			end
			law11Construct(great, centre)
			stamp(st, "greatShell", 30 * (1 - window(t, homeT, st.tailUntil)))
		end
		if t >= mergeT then
			if not mergeFired then
				mergeFired = true
				cue("ShellMerge", st, centre)
				speciesBurst(st, "MergeSlam", { at = cameraFacing(centre), size = fieldR * 2.1, lifetime = 1.0, color = AMBERTINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = fieldR * 2, lifetime = 0.8, color = AMBERTINT })
			end
			local r = window(t, mergeT, mergeT + 0.3)
			local f = window(t, mergeT + 0.3, mergeT + 1.0)
			local rr = math.max(2, fieldR * easeOut(r, 1.7))
			if floorRing then
				floorRing:SetSize(Vector3.new(rr * 2, 0.7, rr * 2))
				floorRing:PivotTo(CFrame.new(centre + UP * 0.08))
				floorRing:SetTransparency(fadeTo(clamp01(0.05 + f), law))
			end
			if slamHaze then
				slamHaze:SetSize(Vector3.new(rr * 1.9, 0.5, rr * 1.9))
				slamHaze:PivotTo(CFrame.new(centre + UP * 0.05))
				slamHaze:SetTransparency(fadeTo(clamp01(0.45 + 0.55 * f), law))
			end
			if slamWall then
				local wh = math.min(14, 0.383 * 2 * rr)
				slamWall:SetSize(Vector3.new(rr * 2, wh, rr * 2))
				slamWall:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 1.5, 0))
				slamWall:SetTransparency(fadeTo(clamp01(f ^ 1.2), law))
			end
			stamp(st, "mergeSlam", rr * (1 - f))
		else
			hide(floorRing)
			hide(slamWall)
			hide(slamHaze)
		end
		return t < st.tailUntil
	end)
	if st.kind == "pet" then
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, splitT, 0.15, 0.4)
			-- rear and fling the shell skyward, head tracking it up; then the body sways with the storm, and on the
			-- merge it plants all four feet and lifts its head, proud
			local watch = envelope(t, st.releaseAt, mergeT, 0.2, 0.15)
			local land = envelope(t, mergeT - 0.05, mergeT + 0.6, 0.05, 0.4)
			motion.rootPivot = "hind"
			motion.root = CFrame.new(0, 0.8 * load, 0) * rot(34 * load + 10 * strike - 4 * land, rad(0) + math.sin(t * 4) * 8 * watch, 0)
			for _, s in { "L", "R" } do
				poseAdd(motion, "Fore" .. s, rot(64, 0, 0), load)
				poseAdd(motion, "Fore" .. s, rot(-30, 0, 0), strike)
				poseAdd(motion, "Fore" .. s, rot(-8, 0, if s == "L" then -14 else 14), land)
			end
			poseAdd(motion, "Neck", rot(40, 0, 0), load + strike)
			poseAdd(motion, "Head", rot(30, 0, 0), load + strike)
			poseAdd(motion, "Head", rot(-6, math.sin(t * 4) * 24, 0), watch)
			poseAdd(motion, "Head", rot(18, 0, 0), land)
			poseAdd(motion, "Tail", rot(-28, math.sin(t * 6) * 20 * watch, 0), load + watch)
		end
	end
end

-- Bank pulses: a bank part that struck an enemy is one ricochet (server op "ricochet"); the catch layers read it.
local function notePulse(st, payload)
	local index = payload.beat
	if type(index) ~= "number" or st.bankPulses[index] then
		return
	end
	for _, part in st.parts do
		if part.index == index then
			if part.bank then
				st.bankPulses[index] = payload
				if type(payload.targets) == "table" and #payload.targets > 0 then
					st.ricochets += 1
				end
			end
			break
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
			warn("[S12] " .. tostring(err))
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
		return -- package 5 draws every verb (Push, Pull, Stun, Guard)
	end
	if not st then
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
		notePulse(st, payload)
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
S12.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S12.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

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
		S12.Stats.poseMicros += us
		S12.Stats.poseFrames += 1
		S12.Stats.poseMaxMicros = math.max(S12.Stats.poseMaxMicros, us)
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
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S12.Start()
	if started then
		return
	end
	started = true
	S12.connections = {}
	RunService:BindToRenderStep("S12SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if S12.stopped then
			return
		end
		S12.connections[#S12.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S12.Event, only CastVerb comes from here.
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
			{ "Energy", "RingPulse" }, { "Energy", "BeamStrip" }, { "Energy", "PlasmaShell" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockRingGround" }, { "Impact", "ShockDome" }, { "Impact", "SkidDust" } }
		if Species then
			for _, effect in { "RicochetBank", "ShellStorm", "MergeSlam" } do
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

function S12.Debug()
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
			flips = #st.flips, flipInfo = flipInfo, constructs = #(st.constructs or {}), constructParts = partsN, ricochets = st.ricochets })
	end
	return { stats = stats, live = live, species = Species ~= nil, poseStats = S12.Stats }
end

-- Studio capture helper: wait for the next S12 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S12.WaitFreeze(slot, field, offset, kind, timeout)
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
		S12.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S12.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S12.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S12.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S12.Thaw()
	S12.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S12.Stop()
	S12.stopped = true
	RunService:UnbindFromRenderStep("S12SpeciesLayers")
	for _, c in S12.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
end

function S12.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S12.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S12StudioBridge")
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
function S12.LayerLog(castId)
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
function S12.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "RicochetBank", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s12probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s12probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S12.ProbeBurst(library, effect, opts)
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
	opts.castId = opts.castId or "s12probe2"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S12 bodies (clones of the live companion model, or of ReplicatedStorage.ShellslingRig)
-- with a full cast pose. Read by tools/ability_gate beside S12.Stats.
function S12.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local source = companionModel(player and player.UserId) or ReplicatedStorage:FindFirstChild("ShellslingRig")
	if not source then
		return { error = "no S12 body" }
	end
	local models = {}
	for i = 1, n or 5 do
		local m = source:Clone()
		m:SetAttribute("OwnerUserId", nil)
		m:SetAttribute("SpeciesId", KIT_ID) -- rigOf reads the profile by species; the copy is not in EchowingCompanions
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = "hind", root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
			poseAdd(motion, "Head", rot(-20, 15, 5), 1)
			poseAdd(motion, "Neck", rot(10, 0, 0), 1)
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
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

S12.Moves = Moves
S12.Construct = Construct

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S12StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S12StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S12[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S12.Start()

return S12
