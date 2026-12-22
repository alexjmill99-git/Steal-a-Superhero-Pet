-- Client-side overhead UI for every streamed-in `BatEnemy` actor: the nameplate (title, HP track and
-- reading), the notice alert, the local player's hit tally, rising hit / crit / K.O. numbers, the
-- local avatar's damage feedback and the guardian court respawn plate.
--
-- Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md
-- Plate anatomy and measurements: phases/10-enemy-ui-measurements.md · hierarchy: phases/09 §4
-- WorldUI converts layout units to fixed pixels and measures range from the actor body.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Roster = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Enemies"):WaitForChild("Roster"))
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local VfxPlayer = require(script.Parent.VfxPlayer)
local feedback = script.Parent.Parent:WaitForChild("feedback")
local Settings = require(feedback:WaitForChild("Settings"))
local Sound = require(feedback:WaitForChild("Sound"))
local World = require(feedback:WaitForChild("World")) -- ring shells and ground probe for the guardian K.O.

local player = Players.LocalPlayer
local isStudio = RunService:IsStudio()

local TAG = "BatEnemy"

-- ── Palette: HudKit ink plus the build/03 working tokens ─────────────────────────────────────────
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local INK = hex("152239") -- HudKit.ink: every outline and rim
local TRACK_EMPTY = hex("223B51") -- build/03 deep blue, recessed
local NAME_PINK = hex("FF9DB0") -- ordinary name: warm pink, distinct from the HUD health red
local LEVEL_GOLD = hex("F5C451") -- HudKit Cash gold
local GUARDIAN_NAME = hex("F5AB37") -- HudKit Shop warm orange
local BRASS = hex("DDA944") -- build/03 brass: crest, tally total
local ICE = hex("B6E7E4") -- build/03 pale ice: tally count
local RUST = hex("A34236") -- build/03 rust: avatar damage
local SHOW_OWN_HIT_NUMBERS = false
local RUST_TEXT = RUST:Lerp(WHITE, 0.28) -- rust lifted for legibility over dark scenes
local FILL_GREEN = hex("55D578")
local FILL_YELLOW = hex("F5C451")
local FILL_RED = hex("EA596F")
local CRIT_ORANGE = hex("FF9A2E")
local HIT_GOLD = hex("FFDA82")
-- Alternate sides before reusing the centre so consecutive hits remain legible.
local HIT_LANES = { 0, -1, 1 }
local KO_RED_ORANGE = hex("FF5C33") -- catalog F3: red-orange italic "K.O.!"
local PARCHMENT = hex("F3E5C9") -- build/03 parchment (guardian K.O. shock ring)
local BOSS_KO_SCALE_HEIGHT = 8.5 -- guardian height the BossKOFlash template is tuned to
local HIT_SPARK_GAP = 0.12 -- seconds between sparks on one enemy (lane moves pulse rapidly)
local FONT = Enum.Font.GothamBlack

-- ── Layout constants (fractions of the plate's track width W unless noted) ───────────────────────
local TITLE_H = 0.14 -- title row height (handoff §4)
local TITLE_GAP = 0.012 -- gap between title row and track
local BOARD_W = 1.2 -- title box width
local ORDINARY_TEXT = 1 -- title text box height as a fraction of the row (≈0.10–0.12 W glyph)
local GUARDIAN_TEXT = 0.86 -- guardian text box (≈0.08–0.10 W glyph)
local RIM = 0.09 -- rim thickness as a fraction of track height (phases/10: 6–10%)
local READING_H = 0.64 -- digits box as a fraction of track height (55–70%)
local NOTICE_W, NOTICE_H, NOTICE_GAP = 0.33, 0.65, 0.03
local TALLY_GAP, TALLY_W, TALLY_H = 0.04, 0.5, 0.34
local GUARDIAN_NOTICE_WINDUP = 0.6 -- seconds of Windup that re-show a guardian's alert

-- ── Cutoffs (studs) ──────────────────────────────────────────────────────────────────────────────
local TRANSIENT_MOB = 52 -- hit tally, hit/crit numbers and K.O. on a mob (phases/03)
local TRANSIENT_GUARDIAN = 70
local AVATAR_DAMAGE_CUTOFF = 36
local TALLY_EXPIRE = 4
local POOL_LIMIT = 48

local EnemyPlates = {}

local records = {} -- [Model] = record
local byId = {} -- [enemyId] = record (latest streamed-in model for that id)
local respawns = {} -- [enemyId] = respawn plate
local markCache = {} -- [enemyId] = Vector3 court mark
local koShown = {} -- ["id:generation"] = true
local pool = {} -- transient number entries
local flashes = {} -- [character] = { highlight, start }
local localFolder

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function now()
	return Workspace:GetServerTimeNow()
end

local function lifeKey(id, generation)
	return tostring(id) .. ":" .. tostring(generation)
end

local function escape(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function toHex(color)
	return "#" .. color:ToHex()
end

local function short(n)
	n = tonumber(n) or 0
	if n > 0 and n < 1 then
		n = 1 -- a live enemy never reads 0
	end
	return Roster.Short(n)
end

local function readingText(hp, maxHp)
	return ("%s / %s"):format(short(hp), short(maxHp))
end

local function fillColor(ratio)
	if ratio > 0.6 then
		return FILL_GREEN
	elseif ratio >= 0.25 then
		return FILL_YELLOW
	end
	return FILL_RED
end

local function getFolder()
	if localFolder and localFolder.Parent then
		return localFolder
	end
	local camera = Workspace.CurrentCamera
	localFolder = Instance.new("Folder")
	localFolder.Name = "EnemyPlatesLocal"
	localFolder.Parent = camera or Workspace
	return localFolder
end

local function anchorPart(name, position)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.05, 0.05, 0.05)
	part.Position = position
	part.Parent = getFolder()
	return part
end

-- A stud-sized world billboard. `w`/`h` are studs; pixel offsets stay zero.
local function billboard(name, w, h, maxDistance, adornee, parent)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(w, h)
	gui.MaxDistance = maxDistance
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Adornee = adornee
	gui.Parent = parent
	return gui
end

local function frame(name, parent, props)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	for key, value in props or {} do
		f[key] = value
	end
	f.Parent = parent
	return f
end

local function capsule(parent)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
	return corner
end

local function label(name, parent, props)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Font = FONT
	-- Order matters: setting TextWrapped = false after TextScaled switches scaling back off.
	l.TextWrapped = false
	l.TextScaled = true
	l.TextColor3 = WHITE
	l.TextStrokeColor3 = INK
	l.TextStrokeTransparency = 0
	for key, value in props or {} do
		l[key] = value
	end
	l.Parent = parent
	return l
end

-- Left-origin mask over a full-size capsule: opaque up to `ratio`, clear after it. The capsule
-- itself never changes size, so empty, near-empty and full bars keep correct rounded ends.
local function maskSequence(ratio, inside)
	if ratio <= 0 then
		return NumberSequence.new(1)
	elseif ratio >= 1 then
		return NumberSequence.new(inside)
	end
	if ratio > 0.996 then
		return NumberSequence.new({
			NumberSequenceKeypoint.new(0, inside),
			NumberSequenceKeypoint.new(ratio, inside),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
	local edge = ratio + 0.002
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, inside),
		NumberSequenceKeypoint.new(ratio, inside),
		NumberSequenceKeypoint.new(edge, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Capsule track built from nested proportional shapes: ink rim → dark empty track → masked fill
-- with a brighter upper band. `w`/`h` are the track's physical studs (for proportional insets).
local function buildTrack(parent, w, h, props)
	local rim = frame("HealthTrack", parent, props)
	rim.BackgroundColor3 = INK
	rim.BackgroundTransparency = 0
	capsule(rim)

	local inset = RIM * h
	local innerW, innerH = w - 2 * inset, h - 2 * inset
	local inner = frame("Inner", rim, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(innerW / w, innerH / h),
		BackgroundColor3 = TRACK_EMPTY,
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	capsule(inner)

	local fill = frame("Fill", inner, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = FILL_GREEN,
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	capsule(fill)
	local fillMask = Instance.new("UIGradient")
	fillMask.Name = "Mask"
	fillMask.Parent = fill

	-- Upper band: a thin pill inset from the capsule ends so it stays inside the fill's curve.
	local shineInset = 0.3 * innerH / innerW
	local shine = frame("Shine", inner, {
		Position = UDim2.fromScale(shineInset, 0.1),
		Size = UDim2.fromScale(1 - 2 * shineInset, 0.34),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
	capsule(shine)
	local shineMask = Instance.new("UIGradient")
	shineMask.Name = "Mask"
	shineMask.Parent = shine

	local track = { frame = rim, inner = inner, ratio = -1 }
	function track.set(ratio, color)
		ratio = math.clamp(ratio, 0, 1)
		fill.BackgroundColor3 = color
		if ratio == track.ratio then
			return
		end
		track.ratio = ratio
		fillMask.Transparency = maskSequence(ratio, 0)
		local local01 = (ratio - shineInset) / (1 - 2 * shineInset)
		shineMask.Transparency = if ratio <= shineInset then NumberSequence.new(1) else maskSequence(local01, 0.62)
	end
	return track
end

-- Inline crest: a brass three-point crown on an ink silhouette, all proportional pieces.
local function buildCrest(parent, props)
	local crest = frame("Crest", parent, props)
	local function piece(name, x, y, w, h, color, z, rotation, square)
		local p = frame(name, crest, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(w, h),
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
			Rotation = rotation or 0,
			ZIndex = z,
		})
		if square then
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.AspectRatio = 1
			aspect.Parent = p
		end
		return p
	end
	-- Silhouette (ink) behind, brass on top.
	for i, x in { 0.2, 0.5, 0.8 } do
		local y = if i == 2 then 0.36 else 0.44
		piece("PointEdge" .. i, x, y, 0.4, 0.4, INK, 1, 45, true)
		piece("Point" .. i, x, y, 0.27, 0.27, BRASS, 3, 45, true)
	end
	local bandEdge = piece("BandEdge", 0.5, 0.72, 1, 0.42, INK, 2)
	local band = piece("Band", 0.5, 0.72, 0.84, 0.26, BRASS, 4)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.25, 0)
	round.Parent = bandEdge
	round:Clone().Parent = band
	piece("Jewel", 0.5, 0.72, 0.14, 0.14, ICE, 5, 45, true)
	return crest
end

-- Title text aspect (width / line height) for exact centering of crest + name + level.
local aspectCache = {}
local function textAspect(text)
	local cached = aspectCache[text]
	if cached then
		return cached
	end
	local bounds = TextService:GetTextSize(text, 100, FONT, Vector2.new(1e5, 1e5))
	local aspect = if bounds.Y > 0 then bounds.X / bounds.Y else #text * 0.6
	aspectCache[text] = aspect
	return aspect
end

-- Lays out [crest] + rich title inside a row whose physical size is rowW × rowH studs.
local function layoutTitle(row, rowW, rowH, plain, rich, guardian)
	row:ClearAllChildren()
	local textH = rowH * (if guardian then GUARDIAN_TEXT else ORDINARY_TEXT)
	local textW = textAspect(plain) * textH * 1.04
	local crestW = if guardian then rowH * 1.05 else 0
	local spacing = if guardian then rowH * 0.18 else 0
	local total = crestW + spacing + textW
	local k = if total > rowW then rowW / total else 1
	textH, textW, crestW, spacing, total = textH * k, textW * k, crestW * k, spacing * k, total * k
	local left = (rowW - total) / 2
	if guardian then
		buildCrest(row, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(left / rowW, 0.5),
			Size = UDim2.fromScale(crestW / rowW, crestW * 0.92 / rowH),
			ZIndex = 1,
		})
	end
	local title = label("Title", row, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale((left + crestW + spacing) / rowW, 0.5),
		Size = UDim2.fromScale(textW / rowW, textH / rowH),
		RichText = true,
		Text = rich,
		ZIndex = 2,
	})
	return title
end

-- ── Transient pool: hit, crit, K.O. and avatar damage numbers ────────────────────────────────────
local function acquire()
	local entry
	for _, candidate in pool do
		if not candidate.busy then
			entry = candidate
			break
		end
	end
	if not entry then
		if #pool >= POOL_LIMIT then
			local oldest = pool[1]
			for _, candidate in pool do
				if candidate.start < oldest.start then
					oldest = candidate
				end
			end
			entry = oldest
		else
			local part = anchorPart("EnemyNumber", Vector3.zero)
			local gui = billboard("EnemyNumber", 1, 1, TRANSIENT_MOB, part, part)
			gui.Enabled = false
			local text = label("Value", gui, { Size = UDim2.fromScale(1, 1), RichText = true })
			entry = { part = part, gui = gui, label = text, start = 0 }
			table.insert(pool, entry)
		end
	end
	entry.busy = true
	return entry
end

-- Every acquisition re-applies the stud size, zero offsets and the role's cutoff.
local function spawnNumber(kind, position, text, w, h, color, maxDistance, life, rise)
	local entry = acquire()
	entry.kind, entry.text = kind, (text:gsub("<[^>]+>", ""))
	entry.start = os.clock()
	entry.calm = Settings.Reduced()
	entry.life, entry.rise, entry.w, entry.h = life, if entry.calm then rise * 0.35 else rise, w, h
	entry.part.Position = position
	entry.gui.Size = UDim2.fromScale(w, h)
	entry.gui.SizeOffset = Vector2.zero
	entry.gui.StudsOffset = Vector3.zero
	entry.gui.StudsOffsetWorldSpace = Vector3.zero
	entry.gui.MaxDistance = maxDistance
	entry.gui.AlwaysOnTop = false
	entry.gui.Adornee = entry.part
	entry.label.Text = text
	entry.label.TextColor3 = color
	entry.label.TextTransparency = 0
	entry.label.TextStrokeTransparency = 0
	entry.gui.Enabled = true
	return entry
end

local function updatePool(clock)
	for _, entry in pool do
		if entry.busy then
			local t = (clock - entry.start) / entry.life
			if t >= 1 then
				entry.busy = false
				entry.gui.Enabled = false
			else
				-- Pop 0.6 → 1.15 → 1 in 0.16 of life, ease upward, fade over the last 40%.
				local pop = if entry.calm then 1 elseif t < 0.08
					then 0.6 + 0.55 * (t / 0.08)
					elseif t < 0.16 then 1.15 - 0.15 * ((t - 0.08) / 0.08)
					else 1
				entry.gui.Size = UDim2.fromScale(entry.w * pop, entry.h * pop)
				entry.gui.StudsOffsetWorldSpace = Vector3.new(0, entry.rise * (1 - (1 - t) ^ 2), 0)
				local fade = math.clamp((t - 0.6) / 0.4, 0, 1)
				entry.label.TextTransparency = fade
				entry.label.TextStrokeTransparency = fade
			end
		end
	end
end

local function cameraRight()
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.RightVector else Vector3.xAxis
end

-- ── Records ──────────────────────────────────────────────────────────────────────────────────────
local function attr(model, name, default)
	local value = model:GetAttribute(name)
	if value == nil then
		return default
	end
	return value
end

local function templateOf(key)
	return key and Roster.Templates[key]
end

local function transientCutoff(record)
	return math.min(if record.guardian then TRANSIENT_GUARDIAN else TRANSIENT_MOB, record.cutoff)
end

local function findAnchor(model)
	local head = model:FindFirstChild("Head")
	local anchor = head and head:FindFirstChild("NameplateAnchor")
	if anchor and anchor:IsA("Attachment") then
		return anchor, false
	end
	-- Fallback while a rig lacks the contract attachment: a local one above the head.
	local host = head or model.PrimaryPart
	if not host or not host:IsA("BasePart") then
		return nil, false
	end
	local fallback = Instance.new("Attachment")
	fallback.Name = "NameplateAnchorLocal"
	local lift = if host == head then host.Size.Y / 2 + 0.35 else attr(model, "EnemyHeight", 5) / 2 + 0.3
	fallback.Position = Vector3.new(0, lift, 0)
	fallback.Parent = host
	return fallback, true
end

local function isDefeated(model)
	local state = model:GetAttribute("EnemyState")
	return model:GetAttribute("EnemyDefeated") == true or state == "KO" or state == "Dead"
end

local hideRespawn
local playBossKO

local function destroyPresentation(record)
	for _, instance in { record.plate, record.notice, record.tally } do
		if instance then
			instance:Destroy()
		end
	end
	record.plate, record.notice, record.tally = nil, nil, nil
	record.track, record.reading, record.titleLabel = nil, nil, nil
end

local function clearTally(record)
	record.tallyCount, record.tallyTotal, record.tallyAt = 0, 0, 0
	if record.tally then
		record.tally.Enabled = false
	end
end

local function bindHealth(record)
	if not record.track then
		return
	end
	local model = record.model
	local maxHp = math.max(tonumber(attr(model, "EnemyMaxHP", 1)) or 1, 1e-9)
	local hp = math.clamp(tonumber(attr(model, "EnemyHP", maxHp)) or 0, 0, maxHp)
	if record.preview then
		hp, maxHp = record.preview.hp, record.preview.maxHp
	end
	local ratio = math.clamp(hp / maxHp, 0, 1)
	record.hp, record.maxHp, record.ratio = hp, maxHp, ratio
	record.track.set(ratio, fillColor(ratio))
	record.reading.Text = readingText(hp, maxHp)
end

local function bindTitle(record)
	local model = record.model
	local name = attr(model, "EnemyDisplayName", record.template and record.template.displayName or model.Name)
	local level = attr(model, "EnemyLevel", nil)
	local levelText = if level ~= nil then ("Lv %s"):format(tostring(level)) else ""
	local nameColor = if record.guardian then GUARDIAN_NAME else NAME_PINK
	local plain = if levelText ~= "" then name .. " " .. levelText else name
	local rich = ('<font color="%s">%s</font>'):format(toHex(nameColor), escape(name))
	if levelText ~= "" then
		rich ..= (' <font color="%s">%s</font>'):format(toHex(LEVEL_GOLD), levelText)
	end
	record.titleText = plain
	local w = record.width
	record.titleLabel = layoutTitle(record.titleRow, w * BOARD_W, w * TITLE_H, plain, rich, record.guardian)
end

local function buildPresentation(record)
	destroyPresentation(record)
	local model, anchor = record.model, record.anchor
	local w = tonumber(attr(model, "EnemyPlateWidth", record.template and record.template.plate.width or 4.6))
	local h = tonumber(attr(model, "EnemyPlateHeight", record.template and record.template.plate.height or 0.7))
	local cutoff = tonumber(attr(model, "EnemyPlateCutoff", record.template and record.template.plate.cutoff or 52))
	record.width, record.height, record.cutoff = w, h, cutoff

	local titleH, gap = w * TITLE_H, w * TITLE_GAP
	local boardH = h + gap + titleH
	record.boardHeight = boardH

	-- EnemyPlate: stud-sized root, bottom edge at the anchor.
	local plate = billboard("EnemyPlate", w * BOARD_W, boardH, cutoff, anchor, anchor)
	plate.SizeOffset = Vector2.new(0, 0.5)
	record.plate = plate

	record.titleRow = frame("TitleRow", plate, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(1, titleH / boardH),
		ZIndex = 2,
	})
	record.track = buildTrack(plate, w, h, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(1 / BOARD_W, h / boardH),
		ZIndex = 1,
	})
	record.reading = label("HealthReading", record.track.frame, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.94, READING_H),
		ZIndex = 3,
	})

	-- Notice: separate stud-sized alert above the title, same cutoff as the plate.
	local notice = billboard("Notice", w * NOTICE_W, w * NOTICE_H, cutoff, anchor, anchor)
	notice.SizeOffset = Vector2.new(0, 0.5 + (boardH + w * NOTICE_GAP) / (w * NOTICE_H))
	notice.Enabled = false
	label("Mark", notice, {
		Size = UDim2.fromScale(1, 1),
		Text = "!",
		-- C2: the reference aggro mark is a red "!"; guardians keep their orange (unverified).
		TextColor3 = if record.guardian then GUARDIAN_NAME else FILL_RED,
	})
	record.notice = notice
	record.noticeShown = false

	-- HitTally: left edge 0.04 W beyond the track's right end, centred on the track.
	local tallyW, tallyH = w * TALLY_W, w * TALLY_H
	local tally = billboard("HitTally", tallyW, tallyH, transientCutoff(record), anchor, anchor)
	tally.SizeOffset = Vector2.new(0.5 + (w / 2 + w * TALLY_GAP) / tallyW, h / (2 * tallyH))
	tally.Enabled = false
	record.tallyCountLabel = label("Count", tally, {
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 0.4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = ICE,
	})
	record.tallyTotalLabel = label("Total", tally, {
		Position = UDim2.fromScale(0, 0.4),
		Size = UDim2.fromScale(1, 0.6),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = BRASS,
	})
	record.tally = tally

	bindTitle(record)
	bindHealth(record)
	clearTally(record)
	local defeated = isDefeated(model)
	record.defeated = defeated
	plate.Enabled = not defeated
end

local function showKO(record)
	local key = lifeKey(record.id, record.generation)
	if koShown[key] then
		return
	end
	koShown[key] = true
	local anchor = record.anchor
	if not anchor or not anchor.Parent then
		return
	end
	local w = record.width
	spawnNumber(
		"KO",
		anchor.WorldPosition + Vector3.new(0, record.height * 0.5, 0),
		"<i>K.O.!</i>", -- F3: red-orange italic, rises and pops for ~1 s
		w * 0.62,
		w * 0.22,
		KO_RED_ORANGE,
		transientCutoff(record),
		1.1,
		w * 0.12
	)
end

local function courtMark(id, model)
	local mark = model and model:GetAttribute("EnemyCourtMark")
	if typeof(mark) == "Vector3" then
		markCache[id] = mark
		return mark
	end
	if markCache[id] then
		return markCache[id]
	end
	local zoneKey = tostring(id):match("^(.-)%.Guardian$")
	local regions = Workspace:FindFirstChild("WorldReview")
	regions = regions and regions:FindFirstChild("Regions")
	local region = regions and zoneKey and regions:FindFirstChild(zoneKey)
	local court = region and region:FindFirstChild("Court")
	local guardianMark = court and court:FindFirstChild("GuardianMark")
	if guardianMark and guardianMark:IsA("BasePart") then
		markCache[id] = guardianMark.Position
		return guardianMark.Position
	end
	return nil
end

-- ── Guardian court respawn plate ─────────────────────────────────────────────────────────────────
local function guardianInfo(id, model)
	local zoneKey = (model and model:GetAttribute("EnemyZone")) or tostring(id):match("^(.-)%.Guardian$")
	local zone = zoneKey and Roster.ZoneByKey[zoneKey]
	local templateKey = (model and model:GetAttribute("EnemyTemplate")) or (zone and zone.guardian.template)
	local template = templateOf(templateKey)
	local info = {
		name = (model and model:GetAttribute("EnemyDisplayName")) or (template and template.displayName) or "Guardian",
		width = (model and model:GetAttribute("EnemyPlateWidth")) or (template and template.plate.width) or 6.3,
		cutoff = (model and model:GetAttribute("EnemyPlateCutoff")) or (template and template.plate.cutoff) or 95,
		height = (model and model:GetAttribute("EnemyHeight")) or (template and template.height) or 8.5,
		duration = (zone and zone.guardian.respawn) or 100,
	}
	return info
end

function hideRespawn(id)
	local plate = respawns[id]
	if plate then
		plate.part:Destroy()
		respawns[id] = nil
	end
end

local function showRespawn(id, generation, respawnAt, model)
	if type(respawnAt) ~= "number" or respawnAt <= now() then
		return
	end
	generation = tonumber(generation) or 0
	local existing = respawns[id]
	if existing and existing.generation == generation and existing.respawnAt == respawnAt then
		return
	end
	local mark = courtMark(id, model)
	if not mark then
		return
	end
	hideRespawn(id)
	local info = guardianInfo(id, model)
	local w = info.width -- progress track = the guardian's plate track width
	local boardW = 1.6 * w -- timer line ≈ 1.6 × track width (phases/10)
	local rowH, timerH, trackH = 0.15 * w, 0.32 * w, 0.075 * w
	local gap1, gap2 = 0.02 * w, 0.03 * w
	local boardH = rowH + gap1 + timerH + gap2 + trackH
	-- The reward chest stands on the court mark, so lift the plate clear of it (AlwaysOnTop stays off).
	local part =
		anchorPart("RespawnAnchor_" .. tostring(id), mark + Vector3.new(0, math.max(6.5, info.height * 0.8), 0))
	local gui = billboard("RespawnPlate", boardW, boardH, info.cutoff, part, part)
	gui.SizeOffset = Vector2.new(0, 0.5)

	local row = frame("TitleRow", gui, { Size = UDim2.fromScale(1, rowH / boardH) })
	local rich = ('<font color="%s">%s</font>'):format(toHex(GUARDIAN_NAME), escape(info.name))
	layoutTitle(row, boardW, rowH, info.name, rich, true)

	local timer = label("Countdown", gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, (rowH + gap1) / boardH),
		Size = UDim2.fromScale(1, timerH / boardH),
		RichText = true,
	})
	local track = buildTrack(gui, w, trackH, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(w / boardW, trackH / boardH),
	})
	respawns[id] = {
		id = id,
		generation = generation,
		respawnAt = respawnAt,
		duration = info.duration,
		part = part,
		gui = gui,
		timer = timer,
		track = track,
		name = info.name,
	}
end

-- Lifecycle sounds follow replicated events, not presentation rebuilds or debug HP previews.
local function nearby(cue, point, guardian, limit, pitch)
	local far = limit or (if guardian then 170 else 110)
	local character = player.Character
	if not character or (character:GetPivot().Position - point).Magnitude > far then
		return
	end
	Sound.Play(cue, {
		origin = point, pitch = pitch, volume = if guardian then 1.25 else 1,
		rollOffMin = if guardian then 16 else 10, rollOffMax = far,
	})
end

local function actorAudio(record, cue, limit, pitch)
	nearby(cue, record.model:GetPivot().Position, record.guardian, limit, pitch)
end

local function healthAudio(record)
	local hp = record.model:GetAttribute("EnemyHP")
	local previous = record.audioHP
	record.audioHP = hp
	if not previous or not hp or hp >= previous or hp <= 0 or record.defeated then return end
	actorAudio(record, "EnemyHurt")
	local maximum = record.model:GetAttribute("EnemyMaxHP")
	if record.guardian and maximum and maximum > 0 and math.ceil(hp * 3 / maximum) < math.ceil(previous * 3 / maximum) then
		actorAudio(record, "GuardianPhase")
	end
end

local function chaseAudio(record, clock)
	local position = record.model:GetPivot().Position
	local last = record.stepPosition
	record.stepPosition = position
	local dt = clock - (record.stepAt or clock)
	record.stepAt = clock
	if not last or dt <= 0 then return end
	local delta = position - last
	local distance = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local speed = distance / dt
	if speed < 1 or speed >= 150 then return end
	-- Use the EnemyAnimator stride and count a footfall for each half cycle.
	local scale = record.stepScale
	local halfStride = 2.1 * scale * (1 + math.max(0, speed / scale - 12) / 18)
	record.stepPhase = (record.stepPhase or 0) + distance / halfStride
	if record.stepPhase >= 1 then
		record.stepPhase %= 1
		nearby("EnemyStep", position, record.guardian, 40)
	end
end

local function updateRespawns(serverNow)
	for id, plate in respawns do
		local remaining = plate.respawnAt - serverNow
		local live = byId[id]
		local respawned = live
			and (
				live.generation > plate.generation
				or (
					live.generation == plate.generation
					and not isDefeated(live.model)
					and live.model:GetAttribute("EnemyRespawnAt") == nil
				)
			)
		if remaining < -3 or respawned then
			hideRespawn(id)
		else
			local seconds = math.max(0, math.ceil(remaining))
			if seconds >= 1 and seconds <= 5 and plate.soundSecond ~= seconds then
				plate.soundSecond = seconds
				nearby("RespawnPlateTick", plate.part.Position, true, 20)
			end
			-- F7: "Respawns in M:SS" in white italic.
			plate.timer.Text = ("<i>Respawns in %d:%02d</i>"):format(seconds // 60, seconds % 60)
			plate.track.set(math.clamp(remaining / plate.duration, 0, 1), GUARDIAN_NAME)
		end
	end
end

-- ── Record lifecycle ─────────────────────────────────────────────────────────────────────────────
local function onDefeated(record)
	if record.defeated then
		return
	end
	record.defeated = true
	if record.plate then
		record.plate.Enabled = false
	end
	if record.notice then
		record.notice.Enabled = false
	end
	record.noticeShown = false
	clearTally(record)
	showKO(record)
end

local function refreshDefeat(record)
	local model = record.model
	if isDefeated(model) then
		onDefeated(record)
		if record.guardian then
			showRespawn(record.id, record.generation, model:GetAttribute("EnemyRespawnAt"), model)
		end
	elseif record.defeated then
		record.defeated = false
		if record.plate then
			record.plate.Enabled = true
		end
		bindHealth(record)
		if record.guardian then
			hideRespawn(record.id)
		end
	end
end

local function rebuild(record)
	local model = record.model
	record.id = model:GetAttribute("EnemyId") or model:GetFullName()
	record.generation = tonumber(model:GetAttribute("EnemyGeneration")) or 0
	record.template = templateOf(model:GetAttribute("EnemyTemplate"))
	record.guardian = model:GetAttribute("EnemyGuardian") == true
		or (record.template and record.template.guardian) == true
	record.preview = nil
	record.audioHP = model:GetAttribute("EnemyHP")
	record.stepPosition, record.stepPhase = nil, 0
	record.stepScale = math.max(0.1, tonumber(model:GetAttribute("EnemyRigScale")) or model:GetScale())
	record.lastStagger = nil
	byId[record.id] = record
	buildPresentation(record)
	if record.guardian then
		courtMark(record.id, model)
		local plate = respawns[record.id]
		if plate and (record.generation > plate.generation or not record.defeated) then
			hideRespawn(record.id)
		end
	end
	refreshDefeat(record)
end

local PLATE_ATTRIBUTES = {
	EnemyPlateWidth = true,
	EnemyPlateHeight = true,
	EnemyPlateCutoff = true,
	EnemyGuardian = true,
	EnemyTemplate = true,
}

local function onAttribute(record, name)
	if not record.plate then
		return
	end
	if name == "EnemyGeneration" or name == "EnemyId" then
		local oldId, life = record.id, record.generation
		rebuild(record)
		if oldId == record.id and record.generation > life and not record.guardian then
			actorAudio(record, "EnemyRespawn")
		end
		if oldId ~= record.id and byId[oldId] == record then
			byId[oldId] = nil
		end
	elseif PLATE_ATTRIBUTES[name] then
		buildPresentation(record)
		refreshDefeat(record)
	elseif name == "EnemyStaggerAt" and record.guardian then
		local at = record.model:GetAttribute(name)
		if at and at - (record.lastStagger or -math.huge) >= 8 then
			record.lastStagger = at
			actorAudio(record, "GuardianStagger")
		end
	elseif name == "EnemyHP" or name == "EnemyMaxHP" then
		if name == "EnemyHP" then
			healthAudio(record)
		end
		record.preview = nil
		bindHealth(record)
	elseif name == "EnemyDisplayName" or name == "EnemyLevel" then
		bindTitle(record)
	elseif name == "EnemyDefeated" or name == "EnemyState" or name == "EnemyRespawnAt" then
		refreshDefeat(record)
	elseif name == "EnemyCourtMark" then
		courtMark(record.id, record.model)
	end
end

local function hideLegacy(model)
	-- The server no longer creates YardHealth; disable any stale copy so only one plate shows.
	for _, d in model:GetDescendants() do
		if d:IsA("BillboardGui") and d.Name == "YardHealth" then
			d.Enabled = false
		end
	end
end

local function removeModel(model)
	local record = records[model]
	if not record then
		return
	end
	records[model] = nil
	for _, connection in record.connections do
		connection:Disconnect()
	end
	destroyPresentation(record)
	if record.ownAnchor and record.anchor then
		record.anchor:Destroy()
	end
	if byId[record.id] == record then
		byId[record.id] = nil
	end
end

local function addModel(model, attempt)
	if records[model] or not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
		return
	end
	local anchor, own = findAnchor(model)
	if not anchor then
		-- Atomic streaming normally delivers the head with the model; retry briefly otherwise.
		attempt = (attempt or 0) + 1
		if attempt <= 10 then
			task.delay(0.5, function()
				if CollectionService:HasTag(model, TAG) then
					addModel(model, attempt)
				end
			end)
		end
		return
	end
	local record = {
		model = model,
		anchor = anchor,
		ownAnchor = own,
		connections = {},
		tallyCount = 0,
		tallyTotal = 0,
		tallyAt = 0,
		hitIndex = 0,
	}
	records[model] = record
	hideLegacy(model)
	rebuild(record)
	table.insert(
		record.connections,
		model.AttributeChanged:Connect(function(name)
			onAttribute(record, name)
		end)
	)
	table.insert(
		record.connections,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				removeModel(model)
			end
		end)
	)
	table.insert(
		record.connections,
		anchor.AncestryChanged:Connect(function()
			if not anchor:IsDescendantOf(Workspace) and records[model] == record then
				-- The rig was rebuilt or its head streamed away: rebuild against the current parts.
				removeModel(model)
				if model:IsDescendantOf(Workspace) and CollectionService:HasTag(model, TAG) then
					addModel(model)
				end
			end
		end)
	)
end

-- ── Per-frame state: notice windows, tally expiry, respawn clocks, transients, flashes ───────────
local function updateNotice(record, serverNow)
	if not record.notice then
		return
	end
	local model = record.model
	local state = model:GetAttribute("EnemyState")
	local stateAt = tonumber(model:GetAttribute("EnemyStateAt")) or 0
	local show = not record.defeated
		and (
			state == "Notice"
			or (record.guardian and state == "Windup" and serverNow - stateAt < GUARDIAN_NOTICE_WINDUP)
		)
	if state == "Chase" and not record.defeated then
		chaseAudio(record, os.clock())
	else
		record.stepPosition = nil
	end
	if show and not record.noticeShown then
		if record.guardian and state == "Notice" and serverNow - stateAt <= Roster.NOTICE_TIME then
			actorAudio(record, "GuardianRoar", nil, 0.8)
		end
		record.noticeAt = os.clock()
	end
	record.noticeShown = show
	record.notice.Enabled = show
	if show then
		local t = os.clock() - record.noticeAt
		local pop = if t < 0.08
			then 0.55 + 0.6 * (t / 0.08)
			elseif t < 0.16 then 1.15 - 0.15 * ((t - 0.08) / 0.08)
			else 1
		local w = record.width
		record.notice.Size = UDim2.fromScale(w * NOTICE_W * pop, w * NOTICE_H * pop)
	end
end

local function updateFlashes(clock)
	for character, entry in flashes do
		local t = (clock - entry.start) / 0.24
		if not entry.highlight.Parent or t >= 1 then
			entry.highlight.Enabled = false
			if not character.Parent then
				entry.highlight:Destroy()
				flashes[character] = nil
			end
		else
			entry.highlight.Enabled = true
			entry.highlight.FillTransparency = 0.4 + 0.6 * t
		end
	end
end

-- Ability overhaul (package 5): plate shake for boss flinch and Stagger, driven by EnemyReaction.
-- Inert unless ReplicatedStorage.AbilityOverhaul is true.
local shakes = {} -- [record] = { amplitude, start, duration }
local function updateShakes(clock)
	for record, shake in shakes do
		local t = (clock - shake.start) / shake.duration
		local plate = record.plate
		if t >= 1 or not plate or not plate.Parent then
			if plate then
				plate.StudsOffsetWorldSpace = Vector3.zero
			end
			shakes[record] = nil
		else
			local a = shake.amplitude * (1 - t) ^ 2
			plate.StudsOffsetWorldSpace = Vector3.new(math.sin(clock * 61) * a, math.sin(clock * 47 + 1.3) * a * 0.6, math.cos(clock * 53) * a)
		end
	end
end

-- Reserve screen space from the bottom upwards. Zoom changes the projected
-- anchor positions, never the dimensions or the set of eligible actors.
local visiblePlates = {}
local function separatePlates()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	table.clear(visiblePlates)
	for _, record in records do
		local plate = record.plate
		if plate and plate.Enabled and not plate.PlayerToHideFrom and record.anchor.Parent then
			local point, visible = camera:WorldToViewportPoint(record.anchor.WorldPosition)
			if visible and plate.AbsoluteSize.Y > 0 then
				record.screenPoint = point
				table.insert(visiblePlates, record)
			end
		end
	end
	table.sort(visiblePlates, function(a, b)
		if a.screenPoint.Y == b.screenPoint.Y then
			return tostring(a.id) < tostring(b.id)
		end
		return a.screenPoint.Y > b.screenPoint.Y
	end)
	for index, record in visiblePlates do
		local point, bounds = record.screenPoint, record.plate.AbsoluteSize
		local bottom = point.Y
		for previous = 1, index - 1 do
			local other = visiblePlates[previous]
			if math.abs(point.X - other.screenPoint.X) < (bounds.X + other.plate.AbsoluteSize.X) / 2 then
				bottom = math.min(bottom, other.top - 3)
			end
		end
		local lift = math.max(0, point.Y - math.max(bounds.Y, bottom))
		record.top = point.Y - lift - bounds.Y
		record.plate.SizeOffset = Vector2.new(0, 0.5 + lift / bounds.Y)
		if record.notice.Enabled then
			local gap = bounds.Y * record.width * NOTICE_GAP / record.boardHeight
			record.notice.SizeOffset = Vector2.new(0, 0.5 + (bounds.Y + gap + lift) / math.max(1, record.notice.AbsoluteSize.Y))
			record.top -= gap + record.notice.AbsoluteSize.Y
		end
		if record.tally.Enabled then
			record.tally.SizeOffset = Vector2.new(record.tally.SizeOffset.X,
				record.height / (2 * record.width * TALLY_H) + lift / math.max(1, record.tally.AbsoluteSize.Y))
		end
	end
end

local function step()
	local clock, serverNow = os.clock(), now()
	if next(shakes) then
		updateShakes(clock)
	end
	for _, record in records do
		updateNotice(record, serverNow)
		if record.tallyCount > 0 and clock - record.tallyAt > TALLY_EXPIRE then
			clearTally(record)
		end
	end
	separatePlates()
	updateRespawns(serverNow)
	updatePool(clock)
	updateFlashes(clock)
end

-- ── Network feeds ────────────────────────────────────────────────────────────────────────────────
-- C1: Combat/HitSpark at the contact point of each confirmed hit on the local player's cast. The
-- contact is the server hit point, else the enemy's torso; it never rises above the plate's anchor
-- (head line), so the spark stays below the HP plate. Guardians get the 0.6x spark.
local function sparkHits(payload)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local clock = os.clock()
	local shown = 0
	for _, target in payload.targets or {} do
		local record = byId[target.enemyId]
		if record and record.generation == target.generation and (tonumber(target.damage) or 0) > 0 and shown < 4 then
			if clock - (record.sparkAt or -math.huge) >= HIT_SPARK_GAP then
				local model = record.model
				local anchor = record.anchor
				local point = target.hitPoint
				if typeof(point) ~= "Vector3" then
					local torso = model:FindFirstChild("Torso")
						or model:FindFirstChild("UpperTorso")
						or model.PrimaryPart
					point = torso and torso.Position
				end
				if typeof(point) == "Vector3" then
					if anchor and anchor.Parent then
						point = Vector3.new(point.X, math.min(point.Y, anchor.WorldPosition.Y - 0.5), point.Z)
					end
					local toward = if root then root.Position - point else Vector3.zAxis
					toward = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
					record.sparkAt = clock
					shown += 1
					VfxPlayer.Play("FB_Combat_HitSpark", CFrame.lookAlong(point, toward), {
						quality = Settings.Quality(),
						scale = if record.guardian then 0.6 else 1,
					})
				end
			end
		end
	end
end

local function onCastResolved(payload)
	if type(payload) ~= "table" or payload.ownerId ~= player.UserId or payload.outcome == "canceled" then
		return
	end
	if payload.hitsAlreadyShown then
		return
	end
	sparkHits(payload)
	for _, target in payload.targets or {} do
		local record = byId[target.enemyId]
		local damage = tonumber(target.damage) or 0
		if record and record.generation == target.generation and damage > 0 and record.plate then
			-- One rising number per accepted hit, over the target.
			local w = record.width
			record.hitIndex += 1
			local anchor = record.anchor
			-- EchowingScore already draws the per-hit number for every observer (52/70 cutoff),
			-- so this owner-only duplicate stays off unless SHOW_OWN_HIT_NUMBERS is set.
			local starter = Starters.ByAction[payload.action]
			if (SHOW_OWN_HIT_NUMBERS or (starter and starter.Id ~= "S02")) and anchor and anchor.Parent then
				local jitter = cameraRight() * HIT_LANES[(record.hitIndex - 1) % 3 + 1] * 0.38 * w
				local stack = (record.hitIndex % 3) * 0.1 * w
				local origin = anchor.WorldPosition + Vector3.new(0, record.boardHeight + 0.1 * w + stack, 0) + jitter
				local scale = if target.crit then 1.4 else 1
				spawnNumber(
					if target.crit then "Crit" else "Hit",
					origin,
					short(damage),
					w * 0.8 * scale,
					w * 0.2 * scale,
					if target.crit then CRIT_ORANGE else HIT_GOLD,
					transientCutoff(record),
					0.8,
					w * 0.3
				)
			end
			-- Tally keyed by (enemy ID, generation); this record only holds the current life.
			if not record.defeated then
				record.tallyCount += 1
				record.tallyTotal += damage
				record.tallyAt = os.clock()
				record.tallyCountLabel.Text = ("×%d"):format(record.tallyCount)
				record.tallyTotalLabel.Text = short(record.tallyTotal)
				record.tally.Enabled = true
			end
			if target.defeated then
				onDefeated(record)
			end
		end
	end
end

local function flashCharacter(character)
	local entry = flashes[character]
	if not entry then
		local highlight = Instance.new("Highlight")
		highlight.Name = "EnemyHitFlash"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = RUST
		highlight.OutlineTransparency = 1
		highlight.FillTransparency = 1
		highlight.Enabled = false
		highlight.Adornee = character
		highlight.Parent = character
		entry = { highlight = highlight }
		flashes[character] = entry
	end
	entry.start = os.clock()
end

local avatarHits = 0
local function onImpact(payload)
	if type(payload) ~= "table" then
		return
	end
	local character = player.Character
	local head = character and (character:FindFirstChild("Head") or character.PrimaryPart)
	if not head then
		return
	end
	for _, hit in payload.hits or {} do
		local damage = tonumber(hit.damage) or 0
		if hit.userId == player.UserId and damage > 0 then
			avatarHits += 1
			local jitter = cameraRight() * HIT_LANES[(avatarHits - 1) % 3 + 1] * 0.92
			local origin = head.Position + Vector3.new(0, 1.3 + (avatarHits % 3) * 0.3, 0) + jitter
			spawnNumber("Avatar", origin, "-" .. short(damage), 3.2, 0.8, RUST_TEXT, AVATAR_DAMAGE_CUTOFF, 0.9, 1.1)
			flashCharacter(character)
		end
	end
end

-- L3: guardian K.O. flash at its feet (Combat/BossKOFlash), scaled to the guardian's height, with
-- a hollow brass ring at the court radius and a parchment shock ring expanding 0.9R -> 1.5R. All of
-- it finishes before the chest drops (~0.6 s). Plays once per life.
local BOSS_KO_CAP = 64
local bossKoShown = {} -- ["id:generation"] = true
local bossKoOrder = {} -- insertion order for FIFO eviction
function playBossKO(payload, model)
	local key = lifeKey(payload.enemyId, payload.generation)
	if bossKoShown[key] then
		return
	end
	bossKoShown[key] = true
	table.insert(bossKoOrder, key)
	if #bossKoOrder > BOSS_KO_CAP then
		bossKoShown[table.remove(bossKoOrder, 1)] = nil
	end
	local mark = if typeof(payload.courtMark) == "Vector3" then payload.courtMark else nil
	if not mark and model then
		mark = model:GetPivot().Position
	end
	if not mark then
		return
	end
	local info = guardianInfo(payload.enemyId, model)
	local scale = math.clamp(info.height / BOSS_KO_SCALE_HEIGHT, 0.7, 1.6)
	local feet = World.GroundPoint(mark + Vector3.new(0, 2, 0), 0)
	VfxPlayer.Play("FB_Combat_BossKOFlash", CFrame.new(feet + Vector3.new(0, 0.1, 0)), {
		quality = Settings.Quality(),
		scale = scale,
	})
	local radius = 6 * scale -- reference ring radius about 6 studs at guardian scale
	local ground = feet + Vector3.new(0, 0.12, 0)
	World.RingShell(
		ground,
		{ r0 = radius * 0.95, r1 = radius, life = 0.4, delay = 0.05, color = BRASS, alpha0 = 0.1, thickness = 0.35 }
	)
	World.RingShell(ground, {
		r0 = radius * 0.9,
		r1 = radius * 1.5,
		life = 0.4,
		delay = 0.15,
		color = PARCHMENT,
		alpha0 = 0.15,
		thickness = 0.25,
	})
end

local function onEnemyDefeated(payload)
	if type(payload) ~= "table" then
		return
	end
	local record = byId[payload.enemyId]
	if record and record.generation == payload.generation then
		if record.audioKO ~= record.generation then
			record.audioKO = record.generation
			actorAudio(record, "EnemyKO")
			if record.guardian then
				-- GuardianDefeat already includes its half-second lead into the jingle.
				actorAudio(record, "GuardianDefeat")
			end
		end
		onDefeated(record)
	end
	if payload.guardian then
		local model = record and record.generation == payload.generation and record.model or nil
		showRespawn(payload.enemyId, payload.generation, payload.respawnAt, model)
		playBossKO(payload, model)
	end
end

-- ── Public API ───────────────────────────────────────────────────────────────────────────────────
function EnemyPlates.Init() end

-- Ability overhaul (package 5): shake one enemy's plate (studs, seconds). No-op unless
-- ReplicatedStorage.AbilityOverhaul is true.
function EnemyPlates.Shake(enemyId, amplitude, duration)
	local record = byId[enemyId]
	if not record or not record.plate then
		return false
	end
	shakes[record] = { amplitude = math.clamp(tonumber(amplitude) or 0.3, 0, 1.5), start = os.clock(), duration = math.max(0.05, tonumber(duration) or 0.4) }
	return true
end

function EnemyPlates.Start()
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, who)
		local anchor = prompt.Parent
		local actors = Workspace:FindFirstChild("EnemyActors")
		if who == player and actors and anchor and anchor:IsA("BasePart") and anchor.Name == "ChallengeAnchor"
			and anchor:IsDescendantOf(actors) and prompt.ActionText == "Challenge" then
			nearby("GuardianChallenge", anchor.Position, true)
		end
	end)
	for _, model in CollectionService:GetTagged(TAG) do
		addModel(model)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(model)
		addModel(model)
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(removeModel)
	RunService.RenderStepped:Connect(step)
	-- Ability overhaul (package 5): EnemyReaction listens to CastVerb itself and stays inert unless
	-- ReplicatedStorage.AbilityOverhaul is true. Optional, so the plates run without it.
	local reactionModule = script.Parent:FindFirstChild("EnemyReaction")
	if reactionModule and reactionModule:IsA("ModuleScript") then
		task.spawn(function()
			local ok, reaction = pcall(require, reactionModule)
			if ok and type(reaction) == "table" and type(reaction.Start) == "function" then
				reaction.Start()
			elseif not ok and isStudio then
				warn("EnemyReaction failed to load:", reaction)
			end
		end)
	end

	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local castFX = net and net:WaitForChild("CastFX", math.huge)
		if castFX then
			castFX.OnClientEvent:Connect(function(kind, payload)
				if kind == "CastResolved" or kind == "CastPulse" then
					onCastResolved(payload)
				end
			end)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EnemyNet", math.huge)
		local enemyFX = net and net:WaitForChild("EnemyFX", math.huge)
		if enemyFX then
			enemyFX.OnClientEvent:Connect(function(kind, payload)
				if kind == "Impact" then
					onImpact(payload)
				elseif kind == "Defeated" then
					onEnemyDefeated(payload)
				end
			end)
		end
	end)
end

local function guiState(gui)
	if not gui then
		return nil
	end
	return {
		name = gui.Name,
		sizeStuds = { gui.Size.X.Scale, gui.Size.Y.Scale },
		sizeOffsetPixels = { gui.Size.X.Offset, gui.Size.Y.Offset },
		maxDistance = gui.MaxDistance,
		alwaysOnTop = gui.AlwaysOnTop,
		enabled = gui.Enabled,
	}
end

-- Studio-only audit seam: every active plate, alert, tally, respawn plate and transient with its
-- stud size, pixel offsets (must be zero), cutoff and text.
function EnemyPlates.DebugState()
	if not isStudio then
		return {}
	end
	local plates = {}
	for _, record in records do
		local plate = guiState(record.plate)
		if plate then
			plate.text = record.titleText
			plate.reading = record.reading and record.reading.Text
			plate.fill = record.ratio
		end
		local tally = guiState(record.tally)
		if tally then
			tally.text = record.tallyCount > 0 and (record.tallyCountLabel.Text .. " " .. record.tallyTotalLabel.Text)
				or ""
		end
		table.insert(plates, {
			id = record.id,
			generation = record.generation,
			guardian = record.guardian,
			defeated = record.defeated,
			trackStuds = { record.width, record.height },
			plate = plate,
			notice = guiState(record.notice),
			tally = tally,
			anchor = record.anchor and record.anchor:GetFullName(),
		})
	end
	local respawnPlates = {}
	for id, plate in respawns do
		local state = guiState(plate.gui)
		state.id = id
		state.generation = plate.generation
		state.text = plate.name .. " " .. plate.timer.Text
		state.position = { plate.part.Position.X, plate.part.Position.Y, plate.part.Position.Z }
		table.insert(respawnPlates, state)
	end
	local transients = {}
	for _, entry in pool do
		if entry.busy then
			local state = guiState(entry.gui)
			state.kind = entry.kind
			state.text = entry.text
			state.baseStuds = { entry.w, entry.h }
			table.insert(transients, state)
		end
	end
	local fixtures = {}
	for _, pair in { { 12, 12 }, { 5, 12 }, { 924, 46500 }, { 1.51e6, 1.52e6 }, { 238e12, 238e12 } } do
		table.insert(fixtures, readingText(pair[1], pair[2]))
	end
	return {
		plates = plates,
		respawn = respawnPlates,
		transients = transients,
		readingFixtures = fixtures,
		pool = #pool,
	}
end

-- Studio-only: show a reading on one live plate (e.g. 5/12) until the next authoritative HP change.
function EnemyPlates.DebugPreview(enemyId, hp, maxHp)
	if not isStudio then
		return false
	end
	local record = byId[enemyId]
	if not record then
		return false
	end
	record.preview = { hp = hp, maxHp = maxHp }
	bindHealth(record)
	return true
end

return EnemyPlates
