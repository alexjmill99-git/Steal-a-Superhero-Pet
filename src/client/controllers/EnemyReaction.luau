--!nonstrict
-- Enemy reaction for the pet ability overhaul (package 5): the hit flash, squash, displacement and
-- larger numbers by juice tier, a visible picture for each of the eight mechanics verbs, and the
-- boss rules (heavy flinch, plate shake, larger hit burst, Stagger at most once per 8 s, never any
-- displacement, Freeze or Stun).
--
-- Design: reference-analysis/build/production/pet-ability-overhaul.md ("Mechanics" visual column
-- and boss rule; "The spectacle stack" enemy-reaction row; Reduced Effects keeps the reaction).
-- Seams: pet-ability-overhaul/foundation-interfaces.md, "Package 5 publishes".
--
--   EnemyReaction.React({ enemyId, verb, from, to, height, duration, boss, damage, big,
--                         tier, crit, castId, origin, at, palette, residue, detonate, threat }) -> boolean
--   EnemyReaction.Hit({ enemyId, tier, damage, crit, defeated, from, castId, palette, big }) -> boolean
--   EnemyReaction.Start() · DebugState() · Test(...)
--
-- EnemyReaction listens to `CastVerb` on EchowingNet.CastFX itself, so mechanics read with no Cast
-- Director present. It also reads `CastAccepted` (migrated casts carry `abilityKit`, version 1; `kit`
-- stays the species string) for the cast's tier and palette, and migrated `CastResolved` payloads
-- (`migrated = true`, `hits`) for the per-hit tier reaction. CastVerb fields relied on: castId, verb,
-- at, origin, targets[i] = { enemyId, boss, from, to, height, duration } plus package 2's extras:
-- Mark `phase` ("apply" | "detonate"), `ground`, `radius`; Guard targets `ally`, `userId`; Burn
-- `field = { footprint, duration, expiresAt }`. Every path is gated: nothing runs unless
-- ReplicatedStorage.AbilityOverhaul == true, and un-migrated casts are ignored.
--
-- Bodies move through EnemyAnimator.SetReaction (an additive root and pose overlay on the
-- procedural rig). The displaced body is drawn at `rootAtStart + (path - from)`, so it reads the
-- same whether the server already moved the actor, moves it in step, or not at all (the overlay
-- then settles back over 0.35 s).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GroundReaction = require(script.Parent.GroundReaction)
local EnemyAnimator = require(script.Parent.EnemyAnimator)
local VfxPlayer = require(script.Parent.VfxPlayer)
local feedback = script.Parent.Parent:WaitForChild("feedback")
local Settings = require(feedback:WaitForChild("Settings"))
local World = require(feedback:WaitForChild("World"))

local EnemyReaction = {}

local isStudio = RunService:IsStudio()
local player = Players.LocalPlayer
local TAG = "BatEnemy"

-- ── Tunables ─────────────────────────────────────────────────────────────────────────────────────
local HIGHLIGHT_CAP = 12 -- design: Highlights budget 12 per cast
local NUMBER_POOL = 16
local NUMBER_SCALE = { Light = 1, Medium = 1, Heavy = 1.5, Ultimate = 2 } -- over the 3 x 1.25 stud number
local NUMBER_CUTOFF = { mob = 52, guardian = 70 }
local STAGGER_GAP = 8 -- seconds between Staggers on one boss
local STAGGER_DELAY = 0.3 -- the server delays the wind-up by this much
local SETTLE = 0.35
local BOSS_BLOCKED = { Launch = true, Pull = true, Push = true, Freeze = true, Stun = true }
local VERBS = {
	Launch = true, Pull = true, Push = true, Slow = true, Freeze = true, Stun = true,
	Mark = true, Burn = true, Guard = true, Stagger = true, Flinch = true,
}
local INK = Color3.fromHex("152239")
local ICE = Color3.fromHex("B6E7E4")
local CRIT = Color3.fromRGB(255, 236, 170)
local GOLD = Color3.fromHex("F5C451")
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0.05, 0.045, 0.05)
local FONT = Enum.Font.GothamBlack

local function enabled()
	return true
end

-- Shares GroundReaction's clock, including the Studio-only ReactionFrozenAt review hold.
local now = GroundReaction.Now

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function flat(v)
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else nil
end

local function toColor(value, fallback)
	if typeof(value) == "Color3" then
		return value
	elseif type(value) == "string" then
		local ok, c = pcall(Color3.fromHex, value)
		if ok then
			return c
		end
	end
	return fallback
end

local counters = {
	received = { CastVerb = 0, CastAccepted = 0, CastResolved = 0 },
	gatedOff = 0,
	unmigrated = 0,
	reacted = {},
	hits = 0,
	bossFiltered = 0,
	staggerSuppressed = 0,
	missingEnemy = 0,
}

-- ── Enemy lookup ─────────────────────────────────────────────────────────────────────────────────
local byId = {} -- [enemyId] = Model
local function index(model)
	local id = model:GetAttribute("EnemyId")
	if type(id) == "string" then
		byId[id] = model
	end
end

local function findModel(enemyId)
	local model = byId[enemyId]
	if model and model.Parent and model:GetAttribute("EnemyId") == enemyId then
		return model
	end
	for _, m in CollectionService:GetTagged(TAG) do
		index(m)
	end
	model = byId[enemyId]
	return if model and model.Parent then model else nil
end

-- ── Rig and state ────────────────────────────────────────────────────────────────────────────────
local states = {} -- [Model] = state

local function rigOf(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local ground = root:FindFirstChild("GroundFX")
	local head = model:FindFirstChild("Head")
	local anchor = head and (head:FindFirstChild("NameplateAnchor") or head:FindFirstChild("NameplateAnchorLocal"))
	local rigScale = model:GetAttribute("EnemyRigScale")
	local scale = if type(rigScale) == "number" and rigScale > 0 then rigScale else model:GetScale()
	local height = tonumber(model:GetAttribute("EnemyHeight")) or 5 * scale
	local hull = model:FindFirstChild("EnemyQueryHull", true)
	return {
		root = root,
		ground = if ground and ground:IsA("Attachment") then ground else nil,
		head = head,
		anchor = if anchor and anchor:IsA("Attachment") then anchor else nil,
		torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso"),
		legs = {
			model:FindFirstChild("LeftLowerLeg") or model:FindFirstChild("Left Leg"),
			model:FindFirstChild("RightLowerLeg") or model:FindFirstChild("Right Leg"),
		},
		hull = if hull and hull:IsA("BasePart") then hull else nil,
		scale = scale,
		height = height,
		guardian = model:GetAttribute("EnemyGuardian") == true,
		plateW = tonumber(model:GetAttribute("EnemyPlateWidth")) or (if model:GetAttribute("EnemyGuardian") then 6.3 else 4.6),
		plateH = tonumber(model:GetAttribute("EnemyPlateHeight")) or 0.7,
		cutoff = tonumber(model:GetAttribute("EnemyPlateCutoff")) or (if model:GetAttribute("EnemyGuardian") then 95 else 52),
	}
end

local function stateFor(model)
	local s = states[model]
	if s then
		return s
	end
	local rig = rigOf(model)
	if not rig then
		return nil
	end
	s = {
		model = model,
		id = model:GetAttribute("EnemyId"),
		generation = model:GetAttribute("EnemyGeneration"),
		rig = rig,
		pieces = {},
	}
	states[model] = s
	return s
end

local function feet(s)
	local rig = s.rig
	if rig.ground then
		return rig.ground.WorldPosition
	end
	return rig.root.Position - Vector3.new(0, rig.height * 0.5, 0)
end

local function visualFeet(s)
	return feet(s) + (s.offset or Vector3.zero)
end

local function active(s)
	return s.disp or s.flinch or s.squash or s.stagger or s.freeze or s.slow or s.knock
end

-- ── Highlights (flash and rim flash) ─────────────────────────────────────────────────────────────
local flashFolder
local function fxFolder()
	if flashFolder and flashFolder.Parent then
		return flashFolder
	end
	flashFolder = Instance.new("Folder")
	flashFolder.Name = "EnemyReactionLocal"
	flashFolder.Parent = Workspace
	return flashFolder
end

local highlights = {} -- { highlight, model, start, dur, fill, outline, color, outlineColor, flicker }
local function flash(model, opts)
	local entry
	for _, e in highlights do
		if e.model == model then
			entry = e
			break
		end
	end
	if not entry then
		for _, e in highlights do
			if not e.model then
				entry = e
				break
			end
		end
	end
	if not entry then
		if #highlights < HIGHLIGHT_CAP then
			local h = Instance.new("Highlight")
			h.Name = "ReactionFlash"
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Enabled = false
			h.Parent = fxFolder()
			entry = { highlight = h }
			table.insert(highlights, entry)
		else
			-- Steal the oldest flash so the newest hit always reads.
			entry = highlights[1]
			for _, e in highlights do
				if (e.start or 0) < (entry.start or 0) then
					entry = e
				end
			end
		end
	end
	entry.model = model
	entry.start = now()
	entry.dur = opts.dur or 0.14
	entry.fill = opts.fill or 0.15
	entry.outline = opts.outline or 0
	entry.flicker = opts.flicker
	entry.highlight.FillColor = opts.color or WHITE
	entry.highlight.OutlineColor = opts.outlineColor or WHITE
	entry.highlight.Adornee = model
	entry.highlight.Enabled = true
	return entry
end

local function updateFlashes()
	local clock = now()
	for _, e in highlights do
		if e.model then
			local u = (clock - e.start) / e.dur
			if u >= 1 or not e.model.Parent then
				e.highlight.Enabled = false
				e.highlight.Adornee = nil
				e.model = nil
			else
				local k = 1 - u
				if e.flicker then
					k = (0.72 + 0.28 * math.sin(clock * e.flicker)) * (if u > 0.8 then (1 - u) / 0.2 else 1)
				end
				e.highlight.FillTransparency = 1 - (1 - e.fill) * k
				e.highlight.OutlineTransparency = 1 - (1 - e.outline) * k
			end
		end
	end
end

-- ── Numbers and world text (stud-sized roots, explicit MaxDistance, no distance enlargement) ─────
local numbers = {}
local function numberEntry()
	for _, e in numbers do
		if not e.busy then
			return e
		end
	end
	if #numbers >= NUMBER_POOL then
		local oldest = numbers[1]
		for _, e in numbers do
			if e.start < oldest.start then
				oldest = e
			end
		end
		return oldest
	end
	local part = Instance.new("Part")
	part.Name = "ReactionNumber"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.05, 0.05, 0.05)
	part.Parent = fxFolder()
	local gui = Instance.new("BillboardGui")
	gui.Name = "ReactionNumber"
	gui.Size = UDim2.fromScale(3, 1.25)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.MaxDistance = NUMBER_CUTOFF.mob
	gui.Adornee = part
	gui.Enabled = false
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = FONT
	label.TextWrapped = false
	label.TextScaled = true
	label.TextStrokeColor3 = INK
	label.TextStrokeTransparency = 0
	label.Parent = gui
	local e = { part = part, gui = gui, label = label, start = 0, busy = false }
	table.insert(numbers, e)
	return e
end

local function shortNumber(n)
	n = math.floor((tonumber(n) or 0) + 0.5)
	local units = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
	for _, u in units do
		if n >= u[1] then
			local v = n / u[1]
			return (if v >= 100 then string.format("%d", v) else string.format("%.1f", v):gsub("%.0$", "")) .. u[2]
		end
	end
	return tostring(n)
end

local function worldText(position, text, w, h, color, cutoff, life, rise)
	local e = numberEntry()
	e.busy = true
	e.start = now()
	e.life, e.rise, e.w, e.h = life, rise, w, h
	e.part.Position = position
	e.gui.Size = UDim2.fromScale(w, h)
	e.gui.SizeOffset = Vector2.zero
	e.gui.StudsOffset = Vector3.zero
	e.gui.StudsOffsetWorldSpace = Vector3.zero
	e.gui.MaxDistance = cutoff
	e.label.Text = text
	e.label.TextColor3 = color
	e.label.TextTransparency = 0
	e.label.TextStrokeTransparency = 0
	e.gui.Enabled = true
	return e
end

local function updateNumbers()
	local clock = now()
	for _, e in numbers do
		if e.busy then
			local t = (clock - e.start) / e.life
			if t >= 1 then
				e.busy = false
				e.gui.Enabled = false
			else
				local pop = if t < 0.07 then 0.55 + 0.75 * (t / 0.07) elseif t < 0.16 then 1.3 - 0.3 * ((t - 0.07) / 0.09) else 1
				e.gui.Size = UDim2.fromScale(e.w * pop, e.h * pop)
				e.gui.StudsOffsetWorldSpace = Vector3.new(0, e.rise * (1 - (1 - t) ^ 2), 0)
				local fade = math.clamp((t - 0.62) / 0.38, 0, 1)
				e.label.TextTransparency = fade
				e.label.TextStrokeTransparency = fade
			end
		end
	end
end

local function numberCutoff(s)
	local base = if s.rig.guardian then NUMBER_CUTOFF.guardian else NUMBER_CUTOFF.mob
	return math.min(base, s.rig.cutoff)
end

local stackFrame, stackCount = -1, 0
local function bigNumber(s, damage, crit, tier, big)
	local scale = NUMBER_SCALE[tier] or 1
	if big and scale < 1.5 then
		scale = 1.5
	end
	if crit then
		scale *= 1.2
	end
	local rig = s.rig
	local base = if rig.anchor then rig.anchor.WorldPosition else rig.root.Position + Vector3.new(0, rig.height * 0.5, 0)
	local camera = Workspace.CurrentCamera
	local right = if camera then camera.CFrame.RightVector else Vector3.xAxis
	-- Numbers spawned in the same frame stack upward so a pack of hits stays legible.
	local frameId = math.floor(os.clock() * 60)
	if frameId ~= stackFrame then
		stackFrame, stackCount = frameId, 0
	end
	stackCount += 1
	local jitter = right * ((math.random() - 0.5) * rig.plateW * 0.5)
	local lift = rig.plateH + rig.plateW * 0.15 + (stackCount - 1) % 4 * 1.25 * scale * 0.7
	local position = base + Vector3.new(0, lift, 0) + jitter + (s.offset or Vector3.zero)
	return worldText(position, shortNumber(damage), 3 * scale, 1.25 * scale, if crit then CRIT else ICE, numberCutoff(s), 0.95, 1.2 * scale)
end

-- ── Plate shake (EnemyPlates hook, loaded lazily to avoid a require cycle) ───────────────────────
local Plates
local function shakePlate(s, amplitude, duration)
	if not Plates then
		local ok, module = pcall(require, script.Parent.EnemyPlates)
		Plates = if ok then module else false
	end
	if Plates and type(Plates.Shake) == "function" and s.id then
		Plates.Shake(s.id, amplitude, duration)
	end
end

-- ── Pieces attached to a reacting body (shells, clumps, streaks, glyphs, constructs) ─────────────
local Pool = GroundReaction.Pool
local floating = {} -- loose effects not owned by one model: { update(t, dt) -> alive, parts }

-- ── Law 11: enemy warnings win ───────────────────────────────────────────────────────────────────
-- Every piece drawn from the pool is registered here. After the effects have written their own transparency each
-- frame (and again the moment a warning arrives or a piece is made), a piece inside a live enemy warning drops to the
-- warning fade at once and stays there for that warning's whole life, then eases back. Package 5's
-- GroundReaction.WarningFactor is the warning query; the effects themselves draw at full strength.
local WARNING_TAG = "EchowingCombatWarning"
local WARNING_FADE = 0.35
local lawPieces = {} -- [BasePart] = { base, written, f, latch = { [warning] = true }? }
local lawQueued = false

local function verticalHalf(part)
	local cf, size = part.CFrame, part.Size
	return 0.5 * (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z)
end

local function insideAnyWarning(part)
	local pos = part.Position
	if GroundReaction.WarningFactor(pos, false) < 1 then
		return true
	end
	-- Lower half too: a tall or tumbling piece whose centre clears 4 studs can still stand in the warning.
	local half = verticalHalf(part)
	return GroundReaction.WarningFactor(pos - Vector3.new(0, half * 0.5, 0), false) < 1
		or GroundReaction.WarningFactor(pos - Vector3.new(0, half, 0), false) < 1
end

local function latchLive(latch)
	for warning in latch do
		if warning.Parent and CollectionService:HasTag(warning, WARNING_TAG) then
			return true
		end
	end
	return false
end

local function applyLaw(dt)
	lawQueued = false
	if next(lawPieces) == nil then
		return
	end
	local live = CollectionService:GetTagged(WARNING_TAG)
	local anyWarning = #live > 0
	for part, w in lawPieces do
		if not part.Parent then
			lawPieces[part] = nil
			continue
		end
		local current = part.Transparency
		if current ~= w.written then
			w.base = current -- the effect wrote a new value since the last pass
		end
		if anyWarning and w.base < 0.999 and insideAnyWarning(part) then
			local latch = {}
			for _, warning in live do
				latch[warning] = true
			end
			w.latch = latch
		elseif w.latch and not latchLive(w.latch) then
			w.latch = nil
		end
		local target = if w.latch then WARNING_FADE else 1
		if target < w.f then
			w.f = target
		else
			w.f += (target - w.f) * math.min(1, (dt or 0) * 14)
		end
		local t = if w.f >= 0.999 then w.base else 1 - (1 - w.base) * w.f
		if t ~= current then
			part.Transparency = t
		end
		w.written = part.Transparency
	end
end

local function queueLaw()
	if not lawQueued then
		lawQueued = true
		task.defer(applyLaw, 0)
	end
end

local function releasePiece(part)
	if part then
		lawPieces[part] = nil
	end
	Pool.Release(part)
end

local function quality(spec)
	local q = spec and spec.quality
	if q == "Reduced" or q == 1 then
		return "Reduced"
	elseif q == "Full" or q == 2 or q == 3 then
		return "Full"
	end
	return if Settings.Reduced() then "Reduced" else "Full"
end

local function paletteFor(spec)
	local palette = type(spec.palette) == "table" and spec.palette or {}
	local saturated = toColor(palette.saturated or spec.color, Color3.fromRGB(255, 176, 64))
	return {
		core = toColor(palette.core, saturated:Lerp(WHITE, 0.75)),
		saturated = saturated,
		dark = toColor(palette.dark, saturated:Lerp(BLACK, 0.8)),
	}
end

local function releaseParts(list)
	for _, part in list do
		releasePiece(part)
	end
	table.clear(list)
end

local function newPiece(kind, color, material, transparency)
	local part = Pool.Acquire(kind)
	if part then
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		lawPieces[part] = { base = part.Transparency, written = part.Transparency, f = 1 }
		queueLaw()
	end
	return part
end

-- ── The animator overlay ─────────────────────────────────────────────────────────────────────────
local I = EnemyAnimator.PoseIndex or {}
local function add(target, field, value)
	local i = I[field]
	if i then
		target[i] += value
	end
end

local Provider = {}

-- Explicit casts keep control of their own launch/hold. A preceding hit's small
-- squash or knock does not replace a field enemy's fatal tumble.
function Provider.OwnsFieldMotion(model, defeated)
	local s = states[model]
	return s ~= nil and (s.disp ~= nil or s.freeze ~= nil
		or (not defeated and (s.knock ~= nil or s.stagger ~= nil or s.squash ~= nil)))
end

-- Adds this frame's reaction pose to the animator's target pose. Returns (rate, hold).
function Provider.Pose(model, target, _clock)
	local s = states[model]
	if not s or not enabled() then
		return nil, false
	end
	local t = now()
	local rate
	local hold = false
	local d = s.disp
	if d then
		local u = math.clamp((t - d.start) / d.dur, 0, 1)
		if d.kind == "Launch" or d.kind == "KO" then
			local air = if d.kind == "KO" and u >= 1 then 0 else 1
			local w = math.sin(math.pi * math.min(u, 1)) * air
			add(target, "rO", 0.9 * w)
			add(target, "lO", 0.9 * w)
			add(target, "rP", (1.3 + 0.5 * math.sin(t * 14)) * w)
			add(target, "lP", (1.1 + 0.5 * math.cos(t * 14)) * w)
			add(target, "rhP", 0.55 * math.sin(t * 11) * w)
			add(target, "lhP", -0.55 * math.sin(t * 11) * w)
			add(target, "nP", -0.3 * w)
			rate = 30
		elseif d.kind == "Pull" then
			local w = 1 - smooth((t - d.start - d.dur) / SETTLE)
			add(target, "rP", -0.8 * w)
			add(target, "lP", -0.7 * w)
			add(target, "rO", 0.55 * w)
			add(target, "lO", 0.55 * w)
			add(target, "nP", 0.25 * w)
			add(target, "rhP", -0.35 * w)
			add(target, "lhP", -0.35 * w)
			rate = 30
		elseif d.kind == "Push" then
			local w = 1 - smooth((t - d.start - d.dur) / SETTLE)
			add(target, "rP", 1.5 * w)
			add(target, "lP", 1.5 * w)
			add(target, "rO", -0.6 * w)
			add(target, "lO", -0.6 * w)
			add(target, "nP", 0.25 * w)
			add(target, "y", -0.28 * w)
			add(target, "rhP", 0.3 * w)
			add(target, "lhP", -0.3 * w)
			rate = 30
		end
	end
	local sq = s.squash
	if sq then
		local a = t - sq.start
		if a < 0.06 then
			local k = a / 0.06
			add(target, "y", -0.45 * k)
			add(target, "rO", 0.6 * k)
			add(target, "lO", 0.6 * k)
			add(target, "rhO", 0.3 * k)
			add(target, "lhO", 0.3 * k)
			add(target, "nP", 0.2 * k)
		elseif a < 0.16 then
			local k = 1 - (a - 0.06) / 0.1
			add(target, "y", -0.45 * k + 0.25 * (1 - k))
			add(target, "rO", 0.6 * k - 0.2 * (1 - k))
			add(target, "lO", 0.6 * k - 0.2 * (1 - k))
			add(target, "rhO", 0.3 * k)
			add(target, "lhO", 0.3 * k)
			add(target, "nP", -0.15 * (1 - k))
		elseif a < 0.32 then
			local k = 1 - (a - 0.16) / 0.16
			add(target, "y", 0.25 * k)
		else
			s.squash = nil
		end
		rate = math.max(rate or 0, 45)
	end
	local fl = s.flinch
	if fl then
		local a = (t - fl.start) / fl.dur
		if a >= 1 then
			s.flinch = nil
		else
			local w = math.sin(math.pi * a)
			local k = if fl.heavy then 1.7 else 1
			add(target, "lean", -0.26 * k * w)
			add(target, "nP", -0.3 * k * w)
			add(target, "rO", 0.32 * k * w)
			add(target, "lO", 0.32 * k * w)
			add(target, "rP", 0.25 * (k - 1) * 2 * w)
			add(target, "lP", 0.25 * (k - 1) * 2 * w)
			add(target, "y", -0.08 * k * w)
			rate = math.max(rate or 0, 35)
		end
	end
	local st = s.stagger
	if st then
		local a = t - st.start
		if a > 0.85 then
			s.stagger = nil
		else
			local hit = math.clamp(a / 0.08, 0, 1) * (1 - smooth((a - 0.12) / 0.5))
			local wob = math.clamp(a / 0.12, 0, 1) * (1 - smooth((a - 0.3) / 0.55))
			add(target, "lean", -0.62 * hit)
			add(target, "nP", -0.5 * hit + 0.25 * wob * math.sin(a * 10))
			add(target, "rO", 0.9 * hit)
			add(target, "lO", 0.9 * hit)
			add(target, "rP", 0.8 * hit - 0.35 * wob)
			add(target, "lP", 0.8 * hit - 0.35 * wob)
			add(target, "roll", 0.14 * wob * math.sin(a * 12))
			add(target, "nY", 0.35 * wob * math.sin(a * 9))
			add(target, "y", -0.2 * hit)
			rate = math.max(rate or 0, 38)
		end
	end
	if s.slow then
		add(target, "y", -0.14)
		add(target, "nP", 0.08)
	end
	if s.freeze and t < s.freeze.untilAt then
		hold = true
	end
	return rate, hold
end

-- World-space delta for the whole body this frame (torso' = W * torso), or nil.
function Provider.Root(model, root, _clock)
	local s = states[model]
	if not s or not enabled() then
		return nil
	end
	local t = now()
	local rootPos = root.Position
	local offset = Vector3.zero
	local tumble
	local tilt
	local d = s.disp
	if d then
		local u = math.clamp((t - d.start) / d.dur, 0, 1)
		local along, lift
		if d.kind == "Launch" or d.kind == "KO" then
			along = u
			lift = 4 * d.height * u * (1 - u)
			local spin = smooth(u) * d.turns * math.pi * 2
			if d.kind == "KO" and u >= 1 then
				-- Lying where it landed; if the server never defeats it (a rejected kill or a fixture),
				-- it gets back up over 0.5 s.
				local rise = if d.recoverAt then smooth((t - d.recoverAt) / 0.5) else 0
				spin = ((d.turns * math.pi * 2) % (math.pi * 2)) * (1 - rise)
				d.rise = rise
			end
			tumble = CFrame.fromAxisAngle(d.axis, spin)
		else
			along = 1 - (1 - u) ^ 2
			lift = 0
			local lean = math.sin(math.pi * math.min(1, u * 1.2)) * (1 - smooth((t - d.start - d.dur) / SETTLE))
			tilt = { axis = d.axis, angle = (if d.kind == "Push" then -0.26 else 0.3) * lean }
		end
		local visual = d.rootStart + d.travel * along + Vector3.new(0, lift, 0)
		offset = visual - rootPos
		if u >= 1 then
			if d.kind == "KO" then
				-- Lie where the body landed until the actor hides: the hips drop to the floor.
				local hip = math.max(0, rootPos.Y - feet(s).Y - 0.7)
				offset = d.rootStart + d.travel - rootPos
				offset = Vector3.new(offset.X, math.min(offset.Y, 0.2) - hip, offset.Z) * (1 - (d.rise or 0))
				if (d.rise or 0) >= 1 then
					s.disp = nil
				end
			else
				local settle = smooth((t - d.start - d.dur) / SETTLE)
				offset *= 1 - settle
				if not d.landed then
					d.landed = true
					if d.onLand then
						task.spawn(d.onLand)
					end
				end
				if settle >= 1 then
					s.disp = nil
				end
			end
		end
	end
	local k = s.knock
	if k then
		local u = (t - k.start) / k.dur
		if u >= 1 then
			s.knock = nil
		else
			offset += k.dir * (k.dist * math.sin(math.pi * u) * (1 - u * 0.3))
		end
	end
	local fl = s.flinch
	if fl and fl.dir then
		local a = math.clamp((t - fl.start) / fl.dur, 0, 1)
		tilt = tilt or { axis = Vector3.yAxis:Cross(fl.dir), angle = 0 }
		tilt.angle += math.rad(if fl.heavy then 8 else 5) * math.sin(math.pi * a)
	end
	local st = s.stagger
	if st and st.dir then
		local a = t - st.start
		local hit = math.clamp(a / 0.08, 0, 1) * (1 - smooth((a - 0.12) / 0.55))
		tilt = tilt or { axis = Vector3.yAxis:Cross(st.dir), angle = 0 }
		tilt.angle += math.rad(13) * hit
	end
	local fz = s.freeze
	if fz then
		local a = t - fz.start
		if a < 0.18 then
			offset += Vector3.new(math.sin(a * 90), 0, math.cos(a * 77)) * 0.06 * (1 - a / 0.18)
		end
	end
	s.offset = offset
	if offset.Magnitude < 1e-4 and not tumble and not tilt then
		return nil
	end
	local w = CFrame.new(offset)
	if tumble then
		w = w * CFrame.new(rootPos) * tumble * CFrame.new(-rootPos)
	end
	if tilt and tilt.axis.Magnitude > 1e-3 then
		local f = feet(s)
		w = w * CFrame.new(f) * CFrame.fromAxisAngle(tilt.axis.Unit, tilt.angle) * CFrame.new(-f)
	end
	return w
end

Provider.States = states

-- ── Verb visuals ─────────────────────────────────────────────────────────────────────────────────
local function startAt(spec)
	local t = now()
	local at = tonumber(spec.at)
	if at and t - at < 0.25 and at - t < 1 then
		return at
	end
	return t
end

local function horizontal(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function displacement(s, spec, kind)
	local rig = s.rig
	local root = rig.root.Position
	local from = if typeof(spec.from) == "Vector3" then spec.from else root
	local to = if typeof(spec.to) == "Vector3" then spec.to else from
	local travel = horizontal(to - from)
	local dir = flat(travel) or flat(root - (if typeof(spec.origin) == "Vector3" then spec.origin else root - Vector3.zAxis)) or Vector3.zAxis
	local axis = Vector3.yAxis:Cross(dir)
	s.disp = {
		kind = kind,
		start = startAt(spec),
		dur = math.max(0.15, tonumber(spec.duration) or (if kind == "Pull" then 0.4 elseif kind == "Push" then 0.45 else 0.8)),
		height = tonumber(spec.height) or 0,
		travel = travel,
		rootStart = root,
		axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.xAxis,
		dir = dir,
		turns = if kind == "KO" then 1.25 else 1, -- a K.O. lands a quarter turn over, lying on the floor
	}
	return s.disp
end

-- A loose effect updated every frame until it returns false.
local function addFloating(effect)
	effect.parts = effect.parts or {}
	table.insert(floating, effect)
	return effect
end


-- Streak lines that fly with the body (speed streaks) or converge on a point (wind lines).
local function streakLines(spec)
	local parts = {}
	local q = spec.quality
	local n = if q == "Reduced" then math.max(1, math.floor(spec.count / 2)) else spec.count
	for i = 1, n do
		local part = newPiece("block", spec.color, Enum.Material.Neon, 1)
		if not part then
			break
		end
		part.Size = Vector3.new(spec.thickness, spec.thickness, spec.length)
		table.insert(parts, { part = part, seed = i * 1.37 })
	end
	return parts
end

local function playLaunch(s, spec, pal, q)
	local d = displacement(s, spec, "Launch")
	if d.height <= 0 then
		d.height = 12 * math.clamp(s.rig.scale, 0.8, 1.4)
	end
	local footPoint = feet(s)
	local sample = GroundReaction.Sample(footPoint)
	-- Takeoff: a floor-tinted dust ring and puff.
	World.RingShell(Vector3.new(footPoint.X, sample.y + 0.1, footPoint.Z), {
		r0 = 1,
		r1 = 4.5 * s.rig.scale,
		life = 0.38,
		color = sample.color:Lerp(WHITE, 0.35),
		alpha0 = 0.25,
		thickness = 0.35,
	})
	GroundReaction.Puff(footPoint, { size = 2.2 * s.rig.scale, count = 3, quality = q })
	-- Bricks follow it up: debris launched under the body's own gravity at 70-85% of its speed.
	local g = 8 * d.height / (d.dur * d.dur)
	GroundReaction.Debris({
		position = footPoint,
		radius = 3 * s.rig.scale,
		count = 6,
		spread = 0.45,
		upSpeed = 4 * d.height / d.dur * 0.85,
		gravity = g,
		lifetime = d.dur + 0.9,
		tier = "Medium",
		quality = q,
		castId = spec.castId,
	})
	-- White rim flash that flickers through the flight.
	flash(s.model, { dur = d.dur + 0.1, fill = 0.5, outline = 0, color = WHITE, outlineColor = WHITE, flicker = 26 })
	d.onLand = function()
		local p = visualFeet(s)
		GroundReaction.Puff(p, { size = 2 * s.rig.scale, count = 3, quality = q })
		local ls = GroundReaction.Sample(p)
		World.RingShell(Vector3.new(p.X, ls.y + 0.1, p.Z), { r0 = 1, r1 = 3.5 * s.rig.scale, life = 0.3, color = ls.color:Lerp(WHITE, 0.35), alpha0 = 0.3, thickness = 0.3 })
	end
	local _ = pal
end

local function playSlide(s, spec, pal, q, kind)
	local d = displacement(s, spec, kind)
	local scale = s.rig.scale
	local startFeet = feet(s)
	local ground = GroundReaction.Sample(startFeet)
	local function tip()
		return visualFeet(s)
	end
	local life = d.dur + 1.3
	if kind == "Pull" then
		-- Ground drag streak under the mob.
		GroundReaction.Streak({ from = startFeet, follow = tip, width = 1.3 * scale, lifetime = life, grow = d.dur })
	else
		-- Dust skid: two parallel skid lines under the feet.
		local right = Vector3.new(-d.dir.Z, 0, d.dir.X)
		for _, side in { -1, 1 } do
			local lateral = right * (0.6 * scale * side)
			GroundReaction.Streak({
				from = startFeet + lateral,
				follow = function()
					return visualFeet(s) + lateral
				end,
				width = 0.55 * scale,
				lifetime = life,
				grow = d.dur,
			})
		end
	end
	-- Lines: inward wind lines (Pull) or a speed streak behind the body (Push).
	local color = if kind == "Pull" then WHITE:Lerp(pal.saturated, 0.25) else WHITE
	local lines = streakLines({ count = if kind == "Pull" then 4 else 5, color = color, thickness = 0.24 * scale, length = 4 * scale, quality = q })
	local puffAt = 0
	addFloating({
		start = d.start,
		dur = d.dur,
		update = function(self, t)
			local a = t - self.start
			if a > self.dur + 0.3 or not s.model.Parent then
				for _, l in lines do
					releasePiece(l.part)
				end
				return false
			end
			local body = visualFeet(s)
			local fade = math.clamp((a - self.dur) / 0.3, 0, 1)
			local parts, frames = {}, {}
			for i, l in ipairs(lines) do
				local h = (0.7 + 0.75 * i) * scale
				local behind = -d.dir
				local len = (3.8 + 1.6 * math.sin(a * 20 + l.seed)) * scale
				local lateral = Vector3.new(-d.dir.Z, 0, d.dir.X) * ((i - (#lines + 1) / 2) * 0.7 * scale)
				local center
				if kind == "Pull" then
					-- Converge on the body from beyond it, sliding along the pull.
					center = body + behind * (2.4 * scale + len * 0.5 + 1.5 * math.sin(a * 9 + l.seed) ^ 2) + Vector3.new(0, h, 0) + lateral
				else
					center = body + behind * (1.6 * scale + len * 0.5) + Vector3.new(0, h, 0) + lateral
				end
				l.part.Size = Vector3.new(l.part.Size.X, l.part.Size.Y, len)
				table.insert(parts, l.part)
				table.insert(frames, CFrame.lookAlong(center, d.dir))
				l.part.Transparency = 0.12 + 0.88 * fade
			end
			if #parts > 0 then
				Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			end
			if a < self.dur and t >= puffAt then
				puffAt = t + (if kind == "Push" then 0.06 else 0.09)
				GroundReaction.Puff(body, { size = 2.1 * scale, count = 2, quality = q, color = ground.color:Lerp(WHITE, 0.3), life = 0.6 })
			end
			return true
		end,
	})
end

-- Pull: wind lines converge on the pull point from a ring around the pack (once per payload).
local function pullWind(origin, radius, pal, q)
	local n = if q == "Reduced" then 5 else 10
	local lines = streakLines({ count = n, color = WHITE:Lerp(pal.saturated, 0.2), thickness = 0.26, length = 7, quality = "Full" })
	local start = now()
	local rng = Random.new(math.floor(os.clock() * 997) % 10000)
	for _, l in lines do
		l.angle = rng:NextNumber(0, math.pi * 2)
		l.h = rng:NextNumber(1, 4.5)
		l.r = radius * rng:NextNumber(0.9, 1.15)
	end
	addFloating({
		update = function(_, t)
			local u = (t - start) / 0.5
			if u >= 1 then
				for _, l in lines do
					releasePiece(l.part)
				end
				return false
			end
			local parts, frames = {}, {}
			for _, l in lines do
				local dir = Vector3.new(math.sin(l.angle), 0, math.cos(l.angle))
				local r = l.r * (1 - 0.85 * (1 - (1 - u) ^ 2))
				local len = 7 * (1 - 0.6 * u)
				l.part.Size = Vector3.new(0.26, 0.26, len)
				table.insert(parts, l.part)
				table.insert(frames, CFrame.lookAlong(origin + dir * r + Vector3.new(0, l.h, 0), -dir))
				l.part.Transparency = 0.12 + 0.88 * u
			end
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			return true
		end,
	})
end

local SHELL = {
	ice = { material = Enum.Material.Ice, alpha = 0.22, tint = 0.3 },
	energy = { material = Enum.Material.Glass, alpha = 0.25, tint = 0.15 },
	electric = { material = Enum.Material.Glass, alpha = 0.25, tint = 0.1 },
	fire = { material = Enum.Material.Glass, alpha = 0.25, tint = 0.1 },
	ink = { material = Enum.Material.SmoothPlastic, alpha = 0.05, dark = true },
	sand = { material = Enum.Material.Sand, alpha = 0, tint = 0.3, floor = true },
}

-- Freeze / Stun: a shell of the power's material encases the body, then shatters.
local function playShell(s, spec, pal, q, verb)
	local rig = s.rig
	local dur = math.clamp(tonumber(spec.duration) or 1.5, 0.3, 4)
	local style = SHELL[spec.residue or "ice"] or SHELL.energy
	local color = if style.dark then pal.dark elseif style.tint then pal.saturated:Lerp(WHITE, style.tint) else pal.saturated
	if style.floor then
		color = GroundReaction.Sample(feet(s)).color:Lerp(pal.saturated, 0.3)
	end
	local hull = rig.hull
	local size = if hull then hull.Size else Vector3.new(2.2, rig.height, 1.4) * 1
	local w, h, dpt = size.X + 0.6, size.Y + 0.5, size.Z + 0.6
	local layout = {}
	if verb == "Stun" then
		-- A shell of the power's energy (four translucent panes) held by a cage of bars, so Stun reads
		-- as its own picture beside Freeze's solid slabs.
		for _, pane in {
			{ Vector3.new(w, h, 0.18), CFrame.new(0, 0, -dpt * 0.52) },
			{ Vector3.new(w, h, 0.18), CFrame.new(0, 0, dpt * 0.52) },
			{ Vector3.new(0.18, h, dpt), CFrame.new(-w * 0.52, 0, 0) },
			{ Vector3.new(0.18, h, dpt), CFrame.new(w * 0.52, 0, 0) },
		} do
			table.insert(layout, {
				kind = "block",
				size = pane[1],
				offset = pane[2],
				material = Enum.Material.Glass,
				alpha = 0.62,
				color = pal.saturated:Lerp(WHITE, 0.2),
			})
		end
		for k = 1, 8 do
			local a = (k / 8) * math.pi * 2
			table.insert(layout, {
				kind = "block",
				size = Vector3.new(0.28, h * 1.02, 0.28),
				offset = CFrame.new(math.sin(a) * w * 0.55, 0, math.cos(a) * dpt * 0.55),
				material = Enum.Material.Neon,
				alpha = 0.15,
				color = pal.saturated,
			})
		end
		for _, y in { -0.5, 0.5 } do
			table.insert(layout, {
				kind = "cyl",
				size = Vector3.new(0.2, math.max(w, dpt) * 1.15, math.max(w, dpt) * 1.15),
				offset = CFrame.new(0, y * h, 0) * CFrame.Angles(0, 0, math.pi / 2),
				material = style.material,
				alpha = 0.55,
				color = color,
			})
		end
	else
		local rng = Random.new(math.floor(os.clock() * 17) % 1000)
		local function slab(sz, cf)
			table.insert(layout, {
				kind = "block",
				size = sz,
				offset = cf * CFrame.Angles(rng:NextNumber(-0.12, 0.12), rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.12, 0.12)),
				material = style.material,
				alpha = style.alpha,
				color = color,
			})
		end
		slab(Vector3.new(w, h, 0.45), CFrame.new(0, 0, -dpt * 0.5))
		slab(Vector3.new(w, h * 0.92, 0.45), CFrame.new(0, -h * 0.03, dpt * 0.5))
		slab(Vector3.new(0.45, h * 0.96, dpt), CFrame.new(-w * 0.5, 0, 0))
		slab(Vector3.new(0.45, h * 0.9, dpt), CFrame.new(w * 0.5, -h * 0.04, 0))
		slab(Vector3.new(w * 1.05, 0.5, dpt * 1.05), CFrame.new(0, h * 0.5, 0))
		for k = 1, 3 do
			local a = (k / 3) * math.pi * 2 + 0.4
			table.insert(layout, {
				kind = "wedge",
				size = Vector3.new(0.8, 1.6, 1.1) * math.clamp(rig.scale, 0.8, 2),
				offset = CFrame.new(math.sin(a) * w * 0.45, h * 0.55, math.cos(a) * dpt * 0.45) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), a, 0),
				material = style.material,
				alpha = style.alpha * 0.7,
				color = color:Lerp(WHITE, 0.25),
			})
		end
	end
	local pieces = {}
	for _, l in layout do
		local part = newPiece(l.kind, l.color, l.material, 1)
		if part then
			part.Size = l.size
			table.insert(pieces, { part = part, l = l })
		end
	end
	local start = startAt(spec)
	s.freeze = { start = start, untilAt = start + dur, verb = verb }
	counters.freezeLast = { verb = verb, pieces = #pieces, dur = dur }
	addFloating({
		update = function(_, t)
			local a = t - start
			local alive = s.model.Parent ~= nil
			local center = if hull and hull.Parent then hull.CFrame else rig.root.CFrame
			if a >= dur or not alive then
				-- Shatter: shards burst from the shell, then the body acts again.
				local points = {}
				for _, p in pieces do
					table.insert(points, p.part.Position)
					table.insert(points, p.part.Position + Vector3.new(0, 0.6, 0))
				end
				releaseParts((function()
					local list = {}
					for _, p in pieces do
						table.insert(list, p.part)
					end
					return list
				end)())
				if alive then
					GroundReaction.Burst({
						points = points,
						center = center.Position,
						color = color,
						material = style.material,
						transparency = style.alpha,
						size = 0.9 * math.clamp(rig.scale, 0.8, 2),
						speed = 16,
						up = 9,
						life = 0.75,
						quality = q,
					})
					VfxPlayer.Play("FB_Combat_HitSpark", CFrame.new(center.Position), { quality = if q == "Reduced" then 1 else 3, scale = 1.4 * rig.scale })
				end
				if s.freeze and s.freeze.start == start then
					s.freeze = nil
				end
				return false
			end
			local grow = smooth(a / 0.12)
			local crack = if a > dur * 0.8 then 0.5 + 0.5 * math.sin(a * 60) else 0
			local parts, frames = {}, {}
			for _, p in pieces do
				local l = p.l
				local k = 0.82 + 0.18 * grow
				p.part.Size = l.size * k
				table.insert(parts, p.part)
				table.insert(frames, center * l.offset)
				local alpha = 1 - (1 - l.alpha) * grow
				p.part.Transparency = 1 - (1 - alpha)
				if crack > 0 then
					p.part.Color = l.color:Lerp(WHITE, 0.6 * crack)
				end
			end
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			return true
		end,
	})
end

-- Slow: the power's residue clings to the feet for the duration.
local RESIDUE_LOOK = {
	ice = { material = Enum.Material.Glass, alpha = 0.25 },
	ink = { material = Enum.Material.SmoothPlastic, alpha = 0, dark = true, reflect = 0.3 },
	sand = { material = Enum.Material.Sand, alpha = 0 },
	fire = { material = Enum.Material.Neon, alpha = 0.1 },
	electric = { material = Enum.Material.Neon, alpha = 0.2 },
	energy = { material = Enum.Material.Neon, alpha = 0.2 },
}

local function playSlow(s, spec, pal, q)
	local rig = s.rig
	local dur = math.clamp(tonumber(spec.duration) or 3, 0.3, 8)
	local look = RESIDUE_LOOK[spec.residue or "energy"] or RESIDUE_LOOK.energy
	local floor = GroundReaction.Sample(feet(s))
	local color = (if look.dark then pal.dark else pal.saturated):Lerp(floor.color, 0.1)
	local scale = rig.scale
	local lit = look.material == Enum.Material.Neon
	-- A pool of the residue under the feet, ringed by the dark accent so it reads on any floor (law 5).
	local puddle = newPiece("cyl", color, look.material, 1)
	local rim = newPiece("cyl", pal.dark:Lerp(floor.color, 0.25), Enum.Material.SmoothPlastic, 1)
	local clumps = {}
	local n = if q == "Reduced" then 3 else 8
	for k = 1, n do
		local part = newPiece(if k % 2 == 0 then "ball" else "block", if k % 3 == 0 then pal.core:Lerp(color, 0.4) else color, look.material, 1)
		if part then
			part.Size = Vector3.new(1.05, 0.8, 1.05) * scale * (0.8 + 0.12 * (k % 3))
			part.Reflectance = look.reflect or 0
			-- Clumps climb from the shoe toward the knee: the residue clings rather than lying flat.
			table.insert(clumps, { part = part, leg = rig.legs[(k % 2) + 1], y = -0.48 + 0.16 * ((k - 1) // 2), a = k * 2.1 })
		end
	end
	-- Strands from the pool up the shins, swaying: the pool holding on.
	local strands = {}
	local m = if q == "Reduced" then 2 else 4
	for k = 1, m do
		local part = newPiece("block", color:Lerp(pal.core, 0.25), look.material, 1)
		if part then
			table.insert(strands, { part = part, leg = rig.legs[(k % 2) + 1], a = k * 1.7 + 0.4 })
		end
	end
	if puddle then
		puddle.Size = Vector3.new(0.1, 4.4 * scale, 4.4 * scale)
		puddle.Reflectance = look.reflect or 0.1
	end
	if rim then
		rim.Size = Vector3.new(0.06, 5.2 * scale, 5.2 * scale)
	end
	local start = startAt(spec)
	s.slow = { start = start, untilAt = start + dur }
	addFloating({
		update = function(_, t)
			local a = t - start
			if a >= dur + 0.3 or not s.model.Parent then
				if puddle then
					releasePiece(puddle)
				end
				if rim then
					releasePiece(rim)
				end
				for _, c in clumps do
					releasePiece(c.part)
				end
				for _, st in strands do
					releasePiece(st.part)
				end
				if s.slow and s.slow.start == start then
					s.slow = nil
				end
				return false
			end
			local appear = smooth(a / 0.15)
			local fade = math.clamp((a - dur) / 0.3, 0, 1)
			local opacity = appear * (1 - fade)
			local parts, frames = {}, {}
			local f = visualFeet(s)
			local grow = 0.6 + 0.4 * appear
			local wob = 1 + 0.05 * math.sin(a * 5)
			if puddle then
				puddle.Size = Vector3.new(0.1, 4.4 * scale * wob * grow, 4.4 * scale * wob * grow)
				table.insert(parts, puddle)
				table.insert(frames, CFrame.new(f.X, floor.y + 0.08, f.Z) * CFrame.Angles(0, 0, math.pi / 2))
				local pulse = if lit then 0.12 * math.sin(a * 7) else 0
				puddle.Transparency = 1 - (1 - (if lit then 0.35 + pulse else 0.1)) * opacity
			end
			if rim then
				rim.Size = Vector3.new(0.06, 5.2 * scale * wob * grow, 5.2 * scale * wob * grow)
				table.insert(parts, rim)
				table.insert(frames, CFrame.new(f.X, floor.y + 0.05, f.Z) * CFrame.Angles(0, 0, math.pi / 2))
				rim.Transparency = 1 - 0.55 * opacity
			end
			for _, st in strands do
				local leg = st.leg
				if leg and leg:IsA("BasePart") then
					local knee = leg.CFrame * CFrame.new(math.sin(st.a) * leg.Size.X * 0.55, -leg.Size.Y * 0.05, math.cos(st.a) * leg.Size.Z * 0.55)
					local sway = Vector3.new(math.sin(a * 3 + st.a), 0, math.cos(a * 2.6 + st.a)) * 0.35 * scale
					local base = Vector3.new(knee.X, floor.y + 0.1, knee.Z) + sway + (knee.Position - leg.Position) * Vector3.new(0.8, 0, 0.8)
					local top = knee.Position
					local len = (top - base).Magnitude
					if len > 0.05 then
						st.part.Size = Vector3.new(0.3 * scale, 0.3 * scale, len)
						table.insert(parts, st.part)
						table.insert(frames, CFrame.lookAt(base:Lerp(top, 0.5), top))
						st.part.Transparency = 1 - (1 - look.alpha) * opacity
					end
				end
			end
			for _, c in clumps do
				local leg = c.leg
				if leg and leg:IsA("BasePart") then
					local cf = leg.CFrame * CFrame.new(math.sin(c.a) * leg.Size.X * 0.45, leg.Size.Y * c.y, math.cos(c.a) * leg.Size.Z * 0.45)
					table.insert(parts, c.part)
					table.insert(frames, cf) -- the leg's rendered CFrame already carries the overlay
					c.part.Transparency = 1 - (1 - look.alpha) * opacity
				end
			end
			if #parts > 0 then
				Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			end
			return true
		end,
	})
end

-- Mark: a floating glyph in the species' colours beside the plate, at most one per target.
local glyphs = {} -- [Model] = glyph
local function glyphFrame(parent, name, size, color, rotation, z, transparency)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromScale(size, size)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Rotation = rotation or 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

local popping = {} -- detonated glyphs swelling out: { gui, size, start }
local function removeGlyph(model, burst)
	local g = glyphs[model]
	if not g then
		return
	end
	glyphs[model] = nil
	if burst and g.gui.Parent then
		local s = states[model]
		local adornee = g.gui.Adornee
		local p = (if adornee and adornee:IsA("Attachment") then adornee.WorldPosition elseif adornee and adornee:IsA("BasePart") then adornee.Position else g.part.Position)
			+ Vector3.new(0, (s and s.rig.plateH or 0.7) * 0.5, 0)
		local points = {}
		for k = 1, 12 do
			local a = (k / 12) * math.pi * 2
			table.insert(points, p + Vector3.new(math.sin(a), 0.25 * (k % 3 - 1), math.cos(a)) * g.size * 0.45)
		end
		GroundReaction.Burst({ points = points, center = p, color = g.colors.saturated, material = Enum.Material.Neon, size = 0.85 * g.size, speed = 14, up = 7, life = 0.55, floor = false })
		VfxPlayer.Play("FB_Combat_HitSpark", CFrame.new(p), { quality = 3, scale = 1.3 * g.size })
		-- The glyph itself swells to 2.6x and fades over 0.22 s before it goes.
		table.insert(popping, { gui = g.gui, size = g.size, start = now(), frames = { g.outer, g.mid, g.core }, ring = g.ring })
		return
	end
	g.gui:Destroy()
end

local function updatePopping()
	local t = now()
	local i = 1
	while i <= #popping do
		local pop = popping[i]
		local u = (t - pop.start) / 0.22
		if u >= 1 or not pop.gui.Parent then
			pop.gui:Destroy()
			table.remove(popping, i)
		else
			local k = 1 + 1.6 * (1 - (1 - u) ^ 2)
			pop.gui.Size = UDim2.fromScale(pop.size * k, pop.size * k)
			for _, f in pop.frames do
				f.BackgroundTransparency = u
				f.BackgroundColor3 = f.BackgroundColor3:Lerp(WHITE, 0.25)
			end
			pop.ring.Transparency = 0.15 + 0.85 * u
			i += 1
		end
	end
end

local function playMark(s, spec, pal)
	local model = s.model
	if spec.detonate then
		removeGlyph(model, true)
		return
	end
	local rig = s.rig
	local existing = glyphs[model]
	local untilAt = startAt(spec) + math.clamp(tonumber(spec.duration) or 6, 0.5, 30)
	if existing then
		existing.untilAt = untilAt
		existing.colors = pal
		existing.outer.BackgroundColor3 = pal.dark
		existing.mid.BackgroundColor3 = pal.saturated
		existing.core.BackgroundColor3 = pal.core
		existing.ring.Color = pal.saturated
		existing.born = os.clock()
		return
	end
	local size = if rig.guardian then 2.5 else 1.7
	local adornee = rig.anchor or rig.head or rig.root
	local gui = Instance.new("BillboardGui")
	gui.Name = "ReactionMarkGlyph"
	gui.Size = UDim2.fromScale(size, size)
	gui.MaxDistance = rig.cutoff
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- Beside the plate's left end, centred on the plate board (title + track), so HP stays readable.
	local boardH = rig.plateH + rig.plateW * 0.152
	gui.StudsOffset = Vector3.new(-(rig.plateW * 1.2 * 0.5 + size * 0.6), boardH * 0.5 + size * 0.1, 0)
	gui.Adornee = adornee
	local ringHost = glyphFrame(gui, "Ring", 0.98, WHITE, 0, 1, 1)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ringHost
	local ring = Instance.new("UIStroke")
	ring.Color = pal.saturated
	ring.Thickness = 2
	ring.Transparency = 0.15
	ring.Parent = ringHost
	local outer = glyphFrame(gui, "Outer", 0.7, pal.dark, 45, 2)
	local mid = glyphFrame(gui, "Mid", 0.52, pal.saturated, 45, 3)
	local core = glyphFrame(gui, "Core", 0.22, pal.core, 45, 4)
	for _, f in { outer, mid, core } do
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = 1
		aspect.Parent = f
	end
	-- Notches: four ticks on the ring read as a rune rather than a dot.
	for k = 1, 4 do
		local tick = glyphFrame(ringHost, "Tick" .. k, 0.16, pal.core, 45, 5)
		tick.Position = UDim2.fromScale(0.5 + 0.5 * math.sin(k * math.pi / 2), 0.5 + 0.5 * math.cos(k * math.pi / 2))
	end
	gui.Parent = adornee
	glyphs[model] = {
		gui = gui,
		part = rig.root,
		ring = ring,
		ringHost = ringHost,
		outer = outer,
		mid = mid,
		core = core,
		size = size,
		untilAt = untilAt,
		colors = pal,
		born = os.clock(),
	}
end

local function updateGlyphs()
	local t, clock = now(), os.clock()
	for model, g in glyphs do
		if not model.Parent or not g.gui.Parent or t >= g.untilAt or model:GetAttribute("EnemyDefeated") == true then
			removeGlyph(model, false)
		else
			local age = clock - g.born
			local pop = if age < 0.08 then 0.4 + 0.9 * (age / 0.08) elseif age < 0.18 then 1.3 - 0.3 * ((age - 0.08) / 0.1) else 1 + 0.06 * math.sin(clock * 5)
			g.gui.Size = UDim2.fromScale(g.size * pop, g.size * pop)
			g.ringHost.Rotation = (clock * 60) % 360
			g.mid.Rotation = 45 - (clock * 40) % 360
		end
	end
end

-- Guard: a studded hard-light construct between the caster and the threat.
local function playGuard(spec, pal, q)
	local duration = math.clamp(tonumber(spec.duration) or 2, 0.3, 8)
	local followRoot
	local owner = if type(spec.userId) == "number" then Players:GetPlayerByUserId(spec.userId) else nil
	-- Package 2 names each guarded ally: "avatar" (follow the character) or a species ID (follow the
	-- server's PetFrame<species> attribute on the owner). No ally means the caster (avatar).
	local petKey = if type(spec.ally) == "string" and spec.ally ~= "avatar" then "PetFrame" .. spec.ally else nil
	if owner and not petKey then
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		followRoot = root
	end
	local origin = if typeof(spec.from) == "Vector3" then spec.from elseif typeof(spec.origin) == "Vector3" then spec.origin else nil
	if not origin and not followRoot then
		return false
	end
	local function center()
		if followRoot and followRoot.Parent then
			return followRoot.Position
		end
		if petKey and owner then
			local frame = owner:GetAttribute(petKey)
			if typeof(frame) == "CFrame" then
				return frame.Position
			end
		end
		return origin
	end
	local function threatDir()
		local c = center()
		local threat = if typeof(spec.threat) == "Vector3" then spec.threat elseif typeof(spec.to) == "Vector3" then spec.to else nil
		if not threat then
			local best, bestD = nil, 80
			for _, m in CollectionService:GetTagged(TAG) do
				local r = m:FindFirstChild("HumanoidRootPart")
				if r and m:GetAttribute("EnemyDefeated") ~= true then
					local d = (r.Position - c).Magnitude
					if d < bestD then
						best, bestD = r.Position, d
					end
				end
			end
			threat = best
		end
		return flat(if threat then threat - c else Vector3.new(0, 0, -1)) or Vector3.new(0, 0, -1)
	end
	local panels = {}
	local count = if q == "Reduced" then 3 else 5
	local panelScale = math.clamp(tonumber(spec.scale) or 1, 0.4, 2)
	local radius, height, width = 4 * panelScale, 6 * panelScale, 2.7 * panelScale
	for k = 1, count do
		local part = newPiece("block", pal.saturated, Enum.Material.Plastic, 1)
		if part then
			part.Size = Vector3.new(width, height, 0.55)
			part.FrontSurface = Enum.SurfaceType.Studs
			table.insert(panels, { part = part, k = k, kind = "panel" })
		end
	end
	for k = 1, count - 1 do
		local part = newPiece("block", pal.core, Enum.Material.Neon, 1)
		if part then
			part.Size = Vector3.new(0.22, height * 1.02, 0.62)
			table.insert(panels, { part = part, k = k + 0.5, kind = "seam" })
		end
	end
	local cap = newPiece("block", pal.core, Enum.Material.Neon, 1)
	if cap then
		table.insert(panels, { part = cap, k = (count + 1) / 2, kind = "cap" })
	end
	local floorY = GroundReaction.Sample(center()).y
	local start = startAt(spec)
	local dirNow = threatDir()
	local nextAim = 0
	counters.guardLast = { panels = #panels, duration = duration }
	addFloating({
		update = function(_, t)
			local a = t - start
			if a >= duration then
				local points = {}
				for _, p in panels do
					if p.kind == "panel" then
						table.insert(points, p.part.Position + Vector3.new(0, height * 0.25, 0))
						table.insert(points, p.part.Position - Vector3.new(0, height * 0.15, 0))
					end
					releasePiece(p.part)
				end
				GroundReaction.Burst({ points = points, center = center(), color = pal.saturated, material = Enum.Material.Plastic, size = 1.1, speed = 8, up = 6, life = 0.7, shape = "block", quality = q })
				return false
			end
			if t >= nextAim then
				nextAim = t + 0.1
				dirNow = dirNow:Lerp(threatDir(), 0.5)
				dirNow = flat(dirNow) or dirNow
			end
			local rise = smooth(a / 0.16)
			local c = center()
			local base = Vector3.new(c.X, floorY, c.Z)
			local span = math.rad(22)
			local parts, frames = {}, {}
			for _, p in panels do
				local offsetAngle = (p.k - (count + 1) / 2) * span
				local dir = CFrame.fromAxisAngle(Vector3.yAxis, offsetAngle):VectorToWorldSpace(dirNow)
				local h = height * rise
				local cf
				if p.kind == "cap" then
					p.part.Size = Vector3.new(radius * span * count * 1.05, 0.3, 0.7)
					cf = CFrame.lookAlong(base + dirNow * radius + Vector3.new(0, h + 0.1, 0), dirNow)
				else
					cf = CFrame.lookAlong(base + dir * radius + Vector3.new(0, h * 0.5, 0), dir)
				end
				table.insert(parts, p.part)
				table.insert(frames, cf)
				local alpha = if p.kind == "panel" then 0.2 else 0.1
				local pulse = if p.kind == "panel" then 0 else 0.15 * math.sin(a * 8 + p.k)
				p.part.Transparency = 1 - (1 - alpha - pulse) * rise
			end
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			return true
		end,
	})
	return true
end

-- Boss: larger hit burst at the torso.
local function bossBurst(s, q)
	local rig = s.rig
	local p = (if rig.torso then rig.torso.Position else rig.root.Position) + (s.offset or Vector3.zero)
	local camera = Workspace.CurrentCamera
	local toward = if camera then (camera.CFrame.Position - p) else Vector3.zAxis
	toward = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
	VfxPlayer.Play("FB_Combat_HitSpark", CFrame.lookAlong(p, toward), { quality = if q == "Reduced" then 1 else 3, scale = 1.6 * math.clamp(rig.scale, 1, 2) })
end

local function flinch(s, spec, heavy)
	local root = s.rig.root.Position
	local source = if typeof(spec.origin) == "Vector3" then spec.origin elseif typeof(spec.from) == "Vector3" and spec.verb ~= "Launch" then spec.from else nil
	local dir = if source then flat(root - source) else nil
	s.flinch = { start = now(), dur = if heavy then 0.42 else 0.3, heavy = heavy, dir = dir }
end

local lastStagger = setmetatable({}, { __mode = "k" }) -- [Model] = server time; outlives the reaction state
local function playStagger(s, spec, pal, q)
	local t = now()
	local last = lastStagger[s.model]
	if last and last.generation == s.generation and t - last.at < STAGGER_GAP then
		-- At most one Stagger per 8 s: a second one inside the window reads as a heavy flinch.
		counters.staggerSuppressed += 1
		flinch(s, spec, true)
		shakePlate(s, 0.28, 0.4)
		bossBurst(s, q)
		return false
	end
	lastStagger[s.model] = { at = t, generation = s.generation }
	local root = s.rig.root.Position
	local source = if typeof(spec.origin) == "Vector3" then spec.origin else nil
	s.stagger = { start = startAt(spec), dir = if source then flat(root - source) else nil, delay = tonumber(spec.duration) or STAGGER_DELAY }
	shakePlate(s, 0.45, 0.6)
	flash(s.model, { dur = 0.22, fill = 0.25, outline = 0, color = pal.core, outlineColor = WHITE })
	bossBurst(s, q)
	-- Guard-break shards burst around the head.
	local rig = s.rig
	local head = (if rig.head then rig.head.Position else root + Vector3.new(0, rig.height * 0.4, 0))
	local points = {}
	for k = 1, 10 do
		local a = (k / 10) * math.pi * 2
		table.insert(points, head + Vector3.new(math.sin(a), 0.2, math.cos(a)) * (rig.plateW * 0.3))
	end
	GroundReaction.Burst({ points = points, center = head, color = GOLD:Lerp(WHITE, 0.35), material = Enum.Material.Neon, size = 0.7 * math.clamp(rig.scale, 1, 2.2), speed = 14, up = 8, life = 0.7, floor = false, quality = q })
	local base = if rig.anchor then rig.anchor.WorldPosition else head
	worldText(base + Vector3.new(0, rig.plateH + rig.plateW * 0.45, 0), "STAGGER", 4.2 * math.clamp(rig.plateW / 6.3, 0.8, 1.6), 1.05 * math.clamp(rig.plateW / 6.3, 0.8, 1.6), GOLD, numberCutoff(s), 0.95, 1.2)
	return true
end

-- ── Public API ───────────────────────────────────────────────────────────────────────────────────
local function bump(verb)
	counters.reacted[verb] = (counters.reacted[verb] or 0) + 1
end

-- One verb on one enemy (interfaces page shape). Burn and Guard draw world layers and need no enemy.
function EnemyReaction.React(spec)
	if not enabled() then
		counters.gatedOff += 1
		return false
	end
	if type(spec) ~= "table" or not VERBS[spec.verb] then
		return false
	end
	local verb = spec.verb
	local pal = paletteFor(spec)
	local q = quality(spec)
	if verb == "Guard" then
		bump(verb)
		return playGuard(spec, pal, q)
	end
	local model = spec.enemyId and findModel(spec.enemyId)
	if not model then
		if verb == "Burn" then
			bump(verb)
			return true
		end
		counters.missingEnemy += 1
		return false
	end
	if spec.generation ~= nil and model:GetAttribute("EnemyGeneration") ~= spec.generation then
		return false
	end
	local s = stateFor(model)
	if not s then
		return false
	end
	local boss = spec.boss == true or s.rig.guardian
	if boss and BOSS_BLOCKED[verb] then
		-- Bosses never show displacement, Freeze or Stun; read it as a heavy flinch.
		counters.bossFiltered += 1
		verb = "Flinch"
	end
	if boss and verb == "Flinch" then
		flinch(s, spec, true)
		shakePlate(s, 0.28, 0.4)
		flash(s.model, { dur = 0.16, fill = 0.2, outline = 0, color = WHITE })
		bossBurst(s, q)
	elseif verb == "Stagger" then
		if boss then
			playStagger(s, spec, pal, q)
		else
			flinch(s, spec, false)
		end
	elseif verb == "Flinch" then
		flinch(s, spec, false)
		flash(s.model, { dur = 0.14, fill = 0.2, outline = 0, color = WHITE })
	elseif verb == "Launch" then
		playLaunch(s, spec, pal, q)
	elseif verb == "Pull" or verb == "Push" then
		flash(s.model, { dur = 0.14, fill = 0.25, outline = 0, color = WHITE })
		playSlide(s, spec, pal, q, verb)
	elseif verb == "Freeze" or verb == "Stun" then
		flash(s.model, { dur = 0.12, fill = 0.3, outline = 0, color = pal.core })
		playShell(s, spec, pal, q, verb)
	elseif verb == "Slow" then
		playSlow(s, spec, pal, q)
	elseif verb == "Mark" then
		playMark(s, spec, pal)
	elseif verb == "Burn" then
		flash(s.model, { dur = 0.2, fill = 0.45, outline = 0.3, color = pal.saturated, outlineColor = pal.core })
	end
	if tonumber(spec.damage) and tonumber(spec.damage) > 0 then
		bigNumber(s, spec.damage, spec.crit, GroundReaction.TierName(spec.tier), spec.big)
	end
	bump(verb)
	return true
end

-- The per-hit reaction by juice tier: Light flash; Medium flash (its verb arrives on CastVerb);
-- Heavy flash, squash, displacement and larger numbers; Ultimate all of that plus a K.O. launch.
-- Bosses replace squash and displacement with a heavy flinch, a plate shake and a larger burst.
local hitSeen = {}
function EnemyReaction.Hit(spec)
	if not enabled() then
		counters.gatedOff += 1
		return false
	end
	if type(spec) ~= "table" or not spec.enemyId then
		return false
	end
	local key = tostring(spec.castId) .. ":" .. tostring(spec.enemyId) .. ":" .. tostring(spec.beat or 0)
	local clock = os.clock()
	if spec.castId and hitSeen[key] and clock - hitSeen[key] < 0.25 then
		return false
	end
	hitSeen[key] = clock
	local model = findModel(spec.enemyId)
	if not model then
		counters.missingEnemy += 1
		return false
	end
	local s = stateFor(model)
	if not s then
		return false
	end
	local tier = GroundReaction.TierName(spec.tier)
	local pal = paletteFor(spec)
	local q = quality(spec)
	local boss = spec.boss == true or s.rig.guardian
	local heavy = tier == "Heavy" or tier == "Ultimate"
	counters.hits += 1
	flash(model, { dur = if heavy then 0.18 else 0.12, fill = if heavy then 0.1 else 0.2, outline = if heavy then 0 else 0.5, color = if heavy then pal.core else WHITE })
	if boss then
		if heavy then
			flinch(s, spec, true)
			shakePlate(s, if tier == "Ultimate" then 0.4 else 0.28, 0.4)
			bossBurst(s, q)
		end
	elseif heavy then
		s.squash = { start = now() }
		local root = s.rig.root.Position
		local source = if typeof(spec.from) == "Vector3" then spec.from elseif typeof(spec.origin) == "Vector3" then spec.origin else nil
		local camera = Workspace.CurrentCamera
		local dir = (source and flat(root - source)) or (camera and flat(camera.CFrame.LookVector)) or Vector3.zAxis
		if spec.defeated and tier == "Ultimate" then
			-- K.O. launch: up and away from the cast, one tumble, then lie where it lands.
			displacement(s, {
				from = root,
				to = root + dir * (10 * s.rig.scale),
				height = 14 * s.rig.scale,
				duration = 0.9,
				origin = source,
			}, "KO")
			flash(model, { dur = 0.95, fill = 0.75, outline = 0, color = WHITE, flicker = 24 })
		elseif not s.disp then
			s.knock = { start = now(), dur = 0.34, dir = dir, dist = 1.3 * s.rig.scale }
		end
	end
	if heavy or spec.big then
		bigNumber(s, spec.damage or 0, spec.crit, tier, spec.big)
	end
	return true
end

-- ── Network: CastAccepted (tier and palette), CastVerb, migrated CastResolved ────────────────────
local AbilityKits
local casts = {} -- [castId] = { tier, palette, residue, speciesId, origin, expires }

local function kitPalette(speciesId)
	if AbilityKits == nil then
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local pets = shared and shared:FindFirstChild("Pets")
		local module = pets and pets:FindFirstChild("AbilityKits")
		local ok, result = false, nil
		if module then
			ok, result = pcall(require, module)
		end
		AbilityKits = if ok then result else false
	end
	if AbilityKits and type(AbilityKits.Get) == "function" and speciesId then
		local ok, kit = pcall(AbilityKits.Get, speciesId)
		if ok and type(kit) == "table" then
			return kit.palette, kit.residue
		end
	end
	return nil
end

-- Migrated casts carry `abilityKit` (version 1) on CastAccepted; `kit` stays the species ID string on
-- every cast (interfaces page, changed 29 November). Migrated CastResolved adds `migrated = true` and
-- `hits`. A string `kit` with neither is an un-migrated cast and is ignored.
local function migratedKit(payload)
	local kit = payload.abilityKit
	if type(kit) == "table" and kit.version == 1 then
		return kit
	end
	return nil
end

local function onCastAccepted(payload)
	local kit = migratedKit(payload)
	if not kit then
		counters.unmigrated += 1
		return
	end
	local palette, residue = kitPalette(kit.speciesId)
	casts[payload.castId] = {
		tier = kit.tier,
		palette = kit.palette or palette,
		residue = kit.residue or residue,
		speciesId = kit.speciesId,
		origin = payload.origin,
		expires = now() + 30,
	}
	for id, c in casts do
		if c.expires < now() then
			casts[id] = nil
		end
	end
end

local function onCastVerb(payload)
	if type(payload) ~= "table" or type(payload.targets) ~= "table" or not VERBS[payload.verb] then
		return
	end
	local ctx = casts[payload.castId] or {}
	local palette = payload.palette or ctx.palette
	local residue = payload.residue or ctx.residue
	local tier = payload.tier or ctx.tier
	local q = payload.quality
	local verb = payload.verb
	if verb == "Burn" and typeof(payload.origin) == "Vector3" then
		-- Package 2 plants the field with `field = { footprint, duration, tick, expiresAt }` and no
		-- enemy targets; the residue stays lit until exactly `expiresAt`.
		local field = type(payload.field) == "table" and payload.field or {}
		local at = tonumber(payload.at) or now()
		local burnUntil = tonumber(field.expiresAt)
		if not burnUntil then
			local lifetime = tonumber(field.duration) or tonumber(payload.duration)
			if not lifetime then
				lifetime = 0
				for _, target in payload.targets do
					lifetime = math.max(lifetime, tonumber(target.duration) or 0)
				end
				lifetime = if lifetime > 0 then lifetime else 4
			end
			burnUntil = at + lifetime
		end
		local footprint = field.footprint or payload.footprint or payload.radius or 12
		GroundReaction.Mark({
			position = if type(footprint) == "table" and typeof(footprint.origin) == "Vector3" then footprint.origin else payload.origin,
			footprint = footprint,
			direction = payload.direction or (type(footprint) == "table" and footprint.direction) or nil,
			kind = { "scorch", "residue" },
			residue = residue or "fire",
			palette = palette,
			tier = tier or "Medium",
			burnUntil = burnUntil,
			quality = q,
			seed = field.id,
		})
		counters.burnLast = { burnUntil = burnUntil, at = at, lifetime = burnUntil - at }
	elseif verb == "Pull" and typeof(payload.origin) == "Vector3" then
		local radius = 6
		for _, target in payload.targets do
			if typeof(target.from) == "Vector3" then
				radius = math.max(radius, horizontal(target.from - payload.origin).Magnitude + 4)
			end
		end
		pullWind(payload.origin, radius, paletteFor({ palette = palette }), quality({ quality = q }))
	elseif verb == "Guard" then
		-- Package 2's Guard targets are the guarded allies (`ally` = "avatar" or a species ID, with
		-- `userId`); each gets a construct facing its nearest threat. Pets' constructs are smaller.
		local allies = 0
		for _, target in payload.targets do
			if target.ally ~= nil or target.enemyId == nil then
				allies += 1
				EnemyReaction.React({
					verb = "Guard",
					ally = target.ally,
					userId = target.userId or payload.ownerId,
					from = target.from,
					origin = payload.origin,
					duration = target.duration or payload.duration,
					threat = payload.threat,
					scale = if target.ally ~= nil and target.ally ~= "avatar" then 0.7 else 1,
					palette = palette,
					castId = payload.castId,
					quality = q,
				})
			end
		end
		if allies == 0 then
			EnemyReaction.React({
				verb = "Guard",
				origin = payload.origin,
				duration = payload.duration,
				threat = payload.threat,
				userId = (payload.caster and payload.caster.userId) or payload.ownerId,
				palette = palette,
				castId = payload.castId,
				quality = q,
			})
		end
		return
	elseif verb == "Mark" then
		-- Ground marks (no enemy) draw a floor sigil; detonating one bursts it.
		for _, target in payload.targets do
			if target.enemyId == nil and target.ground then
				local at = typeof(target.from) == "Vector3" and target.from or payload.origin
				if target.phase == "detonate" then
					GroundReaction.DetonateSigil(at, q)
				elseif typeof(at) == "Vector3" then
					GroundReaction.Sigil({ position = at, radius = target.radius, lifetime = target.duration, palette = palette, quality = q })
				end
				bump("MarkGround")
			end
		end
		-- Enemies hit by a ground mark's detonation carry `ground = true` and the mark's position.
		for _, target in payload.targets do
			if target.enemyId ~= nil and target.phase == "detonate" and target.ground and typeof(target.from) == "Vector3" then
				if GroundReaction.DetonateSigil(target.from, q) then
					break
				end
			end
		end
	end
	for _, target in payload.targets do
		if target.enemyId == nil then
			continue
		end
		EnemyReaction.React({
			enemyId = target.enemyId,
			generation = target.generation,
			verb = verb,
			from = target.from,
			to = target.to,
			height = target.height,
			duration = target.duration,
			boss = target.boss,
			damage = target.damage,
			crit = target.crit,
			big = target.big,
			detonate = target.phase == "detonate" or target.detonate or payload.detonate,
			castId = payload.castId,
			origin = payload.origin,
			at = payload.at,
			tier = tier,
			palette = palette,
			residue = residue,
			quality = q,
		})
	end
end

local function onCastResolved(payload)
	if type(payload) ~= "table" then
		return
	end
	local ctx = casts[payload.castId]
	local kit = migratedKit(payload)
	if not (payload.migrated == true or kit or ctx) or type(payload.hits) ~= "table" then
		counters.unmigrated += 1
		return
	end
	local tier = (kit and kit.tier) or (ctx and ctx.tier)
	local defeated = {}
	for _, target in payload.targets or {} do
		if target.defeated then
			defeated[target.enemyId] = true
		end
	end
	for _, hit in payload.hits do
		EnemyReaction.Hit({
			enemyId = hit.enemyId,
			damage = hit.damage,
			crit = hit.crit,
			defeated = hit.defeated or defeated[hit.enemyId],
			from = payload.origin,
			castId = payload.castId,
			beat = payload.beat,
			tier = tier,
			palette = (ctx and ctx.palette) or (kit and kit.palette),
		})
	end
end

-- ── Frame loop ───────────────────────────────────────────────────────────────────────────────────
local function step(dt)
	if #popping > 0 then
		updatePopping()
	end
	if next(states) == nil and next(floating) == nil and next(glyphs) == nil then
		updateFlashes()
		updateNumbers()
		applyLaw(dt)
		return
	end
	local t = now()
	local i = 1
	while i <= #floating do
		local effect = floating[i]
		local ok, alive = pcall(effect.update, effect, t, dt)
		if not ok then
			if isStudio then
				warn("EnemyReaction effect failed:", alive)
			end
			alive = false
		end
		if alive == false then
			table.remove(floating, i)
		else
			i += 1
		end
	end
	for model, s in states do
		-- Channels expire on the clock too, so a rig the animator skips (far away) still clears.
		if s.squash and t - s.squash.start > 0.5 then
			s.squash = nil
		end
		if s.flinch and t - s.flinch.start > s.flinch.dur + 0.1 then
			s.flinch = nil
		end
		if s.stagger and t - s.stagger.start > 1 then
			s.stagger = nil
		end
		if s.knock and t - s.knock.start > s.knock.dur + 0.1 then
			s.knock = nil
		end
		if s.disp and s.disp.kind ~= "KO" and t > s.disp.start + s.disp.dur + SETTLE + 0.5 then
			s.disp = nil
		end
		if s.disp and s.disp.kind == "KO" and not s.disp.recoverAt and t > s.disp.start + s.disp.dur + 3 then
			local state = model:GetAttribute("EnemyState")
			if model:GetAttribute("EnemyDefeated") ~= true and state ~= "Dead" and state ~= "KO" then
				s.disp.recoverAt = t
			end
		end
		if not model.Parent or (s.disp and s.disp.kind == "KO" and (model:GetAttribute("EnemyState") == "Dead" or model:GetAttribute("EnemyGeneration") ~= s.generation)) then
			states[model] = nil
		elseif not active(s) and not glyphs[model] then
			s.offset = nil
			states[model] = nil
		end
	end
	updateFlashes()
	updateNumbers()
	updateGlyphs()
	applyLaw(dt)
end

local started = false
function EnemyReaction.Init() end

function EnemyReaction.Start()
	if started then
		return
	end
	started = true
	if type(EnemyAnimator.SetReaction) == "function" then
		EnemyAnimator.SetReaction(Provider)
	end
	for _, model in CollectionService:GetTagged(TAG) do
		index(model)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(model)
		index(model)
		model:GetAttributeChangedSignal("EnemyId"):Connect(function()
			index(model)
		end)
	end)
	RunService.RenderStepped:Connect(step)
	-- A warning can replicate after this frame's step: fade the pieces under it on arrival (deferred, so package 5
	-- has registered it).
	CollectionService:GetInstanceAddedSignal(WARNING_TAG):Connect(function()
		if next(lawPieces) ~= nil then
			queueLaw()
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote then
			return
		end
		remote.OnClientEvent:Connect(function(kind, payload)
			if kind ~= "CastVerb" and kind ~= "CastAccepted" and kind ~= "CastResolved" then
				return
			end
			counters.received[kind] += 1
			if not enabled() then
				counters.gatedOff += 1
				return
			end
			if type(payload) ~= "table" then
				return
			end
			if kind == "CastVerb" then
				onCastVerb(payload)
			elseif kind == "CastAccepted" then
				onCastAccepted(payload)
			else
				onCastResolved(payload)
			end
		end)
	end)
	if isStudio then
		-- Command-bar code gets a fresh copy of every ModuleScript; this reaches the running copies.
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "AbilityReactionStudio"
		bridge.OnInvoke = function(area, name, ...)
			if area == "enemy" then
				return EnemyReaction.Test(name, ...)
			elseif area == "ground" then
				return GroundReaction.Test(name, ...)
			elseif area == "state" then
				return { enemy = EnemyReaction.DebugState(), ground = GroundReaction.DebugState() }
			end
			return nil
		end
		bridge.Parent = player:WaitForChild("PlayerScripts")
	end
end

-- ── Studio seams ─────────────────────────────────────────────────────────────────────────────────
function EnemyReaction.DebugState()
	if not isStudio then
		return {}
	end
	local list = {}
	for model, s in states do
		table.insert(list, {
			id = s.id,
			disp = s.disp and s.disp.kind,
			freeze = s.freeze and s.freeze.verb,
			slow = s.slow ~= nil,
			stagger = s.stagger ~= nil,
			flinch = s.flinch and (if s.flinch.heavy then "heavy" else "light"),
			offset = s.offset and math.floor(s.offset.Magnitude * 100) / 100,
			glyph = glyphs[model] ~= nil,
		})
	end
	local inUse = 0
	for _, e in highlights do
		if e.model then
			inUse += 1
		end
	end
	local liveNumbers = {}
	for _, e in numbers do
		if e.busy then
			table.insert(liveNumbers, { text = e.label.Text, studs = { e.w, e.h }, maxDistance = e.gui.MaxDistance, offsetPx = { e.gui.Size.X.Offset, e.gui.Size.Y.Offset } })
		end
	end
	local glyphList = {}
	for model, g in glyphs do
		table.insert(glyphList, {
			id = model:GetAttribute("EnemyId"),
			studs = g.size,
			maxDistance = g.gui.MaxDistance,
			offsetPx = { g.gui.Size.X.Offset, g.gui.Size.Y.Offset },
			alwaysOnTop = g.gui.AlwaysOnTop,
		})
	end
	local c = table.clone(counters)
	c.reacted = table.clone(counters.reacted)
	c.received = table.clone(counters.received)
	return {
		enabled = enabled(),
		counters = c,
		states = list,
		floating = #floating,
		highlights = { pool = #highlights, inUse = inUse, cap = HIGHLIGHT_CAP },
		numbers = liveNumbers,
		glyphs = glyphList,
		animatorHooked = type(EnemyAnimator.SetReaction) == "function",
	}
end

-- Studio-only test entry: ("verb", payload) runs a CastVerb payload through the real handler;
-- ("react", spec), ("hit", spec), ("resolved", payload), ("accepted", payload), ("state").
function EnemyReaction.Test(name, arg)
	if not isStudio then
		return nil
	end
	if name == "verb" then
		onCastVerb(arg)
		return EnemyReaction.DebugState()
	elseif name == "react" then
		return EnemyReaction.React(arg)
	elseif name == "hit" then
		return EnemyReaction.Hit(arg)
	elseif name == "resolved" then
		onCastResolved(arg)
		return EnemyReaction.DebugState()
	elseif name == "accepted" then
		onCastAccepted(arg)
		return true
	elseif name == "state" then
		return EnemyReaction.DebugState()
	end
	return nil
end

EnemyReaction.Provider = Provider
return EnemyReaction
