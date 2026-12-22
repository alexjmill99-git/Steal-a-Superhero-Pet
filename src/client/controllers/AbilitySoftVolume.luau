--!nonstrict
-- AbilitySoftVolume: the shared smoke body of a soft hero (design "Hard and soft heroes", owner rule 3 Dec 2026).
-- Lifted from L04 Ashbell's pilot (soft-hero retrofit F1, 8 Dec 2026); the pilot's numbers are the defaults.
--
-- A move keeps its own choreography. Wherever it used to place a smoke, ash, cloud, fog, dust or steam lobe (a Ball
-- part), it now places a lobe token, and this module turns each token into an emission point: a churning flipbook
-- sprite is born there every 0.3 s and lives about 1.15 s, so two to three overlap at each point and the mass keeps
-- its shape, size and motion. Hot lobes emit the glow sheet instead. A body that travels faster than about 20 studs/s
-- passes a Body: its lobes then only measure it, and one locked volume per colour fills those bounds and rides along.
-- The move still adds its own dark core mesh (a kit mesh in the smoke's dark tone, 40-50% of the width).
--
--   local Soft = require(controllers.AbilitySoftVolume)
--   local field = Soft.New({ castId = id, quality = "Full" | "Reduced", speciesId = "S11", floorY = y,
--       library = "Fogglass", smoke = "FogRoll", hot = "FogGlow",   -- omit all three for the neutral shared sheets
--       hotTint = Color3, warning = function(pos) return 0..1 end,   -- law 11: opacity inside a live enemy warning
--       onError = function(err) end, settings = { fill = 8, ... } }) -- any key of Soft.Defaults
--   local tok = Soft.Lobe(field, colour)                -- a smoke emission point, in the colour wanted on screen
--   local ember = Soft.Lobe(field, colour, true)        -- a hot point (the glow sheet, tinted hotTint)
--   local body = Soft.Body(forwardUnit)                 -- a travelling body; pass it as Lobe's 4th argument
--   Soft.Lobe(field, colour, false, nil, style, key)    -- a lobe of one of several separate bodies (see below)
--   Soft.Reserve(field, colour, r)                      -- at cast set-up: claim the emitter before the cast's bursts do
--   Soft.Place(tok, position, radius, alpha)            -- every frame the lobe is shown (alpha 0..1)
--   Soft.Flush(field, t)                                -- once per frame after the layers, t = the cast clock
--   Soft.End(field)                                     -- at cast end; live sprites play out
--
-- A style (Lobe's 5th argument) changes one group of lobes: { name = "column", fill = 6, life = 1.4, rise = 0.12,
-- gap = 0.22, sheet = "DustColumn", library = "Impact", pass = "dark", tint = 1.2, spin = 15, first = 2, jitter = 0.3 }.
-- Each distinct style name is its own emitter, so use few: Reduced Effects allows 8 emitters per cast.
--
-- How births are placed. The engine puts emitted particles where the emitter's holder stands when the frame is
-- simulated, so every lobe that shares an emitter is born somewhere inside the bounds of all that emitter's live lobes.
-- For one body (a bank, a billow, a flood) that is the wanted look. For several separate bodies of the same colour
-- and size (eight columns, a row of plumes) pass a style and a group key as Lobe's 6th argument, one key per body:
-- the emitter then serves one group per frame, in turn, inside that group's own bounds. Up to about 12 groups keep
-- the default birth rate at 60 frames per second.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Soft = {}

Soft.LIBRARY = "Soft" -- AbilityLibrary.Soft = Shared.Vfx.SoftSheetsNiagara, registered below
Soft.SMOKE = "SmokeRoll"
Soft.HOT = "EmberFold"

-- The L04 pilot's numbers.
Soft.Defaults = table.freeze({
	cells = table.freeze({ Full = table.freeze({ 16, 28, 48, 84 }), Reduced = table.freeze({ 24, 60 }) }), -- size classes, studs per sprite cell
	life = 1.15, -- seconds per smoke sprite (the 0.9 s roll played a little slower)
	gap = 0.3, -- seconds between births at one lobe: two to three sprites overlap there
	fill = 8, -- cell width per lobe radius: one sprite is a cluster of puffs about half its cell wide (4 drew dots)
	tint = 1.55, -- the baked smoke is mid grey, so a lobe colour is lifted to land on that colour on screen
	first = 3, -- sprites at a lobe's first birth
	jitter = 0.3, -- birth scatter, in lobe radii
	birth = 0.45, -- a lobe under this opacity stops emitting (which also keeps smoke out of live enemy warnings)
	minRadius = 0.3,
	warnBand = 4, -- a lobe whose foot is within this many studs of the floor takes the warning opacity
	spin = 25, -- degrees/s, either way
	rise = 0.07, -- upward drift, in cells per second
	reserve = table.freeze({ Full = 36, Reduced = 16 }), -- sprites expected alive per emitter
	hotLife = 0.7,
	hotGap = 0.36,
	hotFill = 5, -- hot cell per lobe radius, clamped to hotCell
	hotCell = table.freeze({ 8, 36 }),
	hotBrightness = 2.4,
	rideFill = 9, -- a travelling body's cell per lobe radius, clamped to rideCell
	rideCell = table.freeze({ 18, 60 }),
	rideHotFill = 4,
	rideRise = 0.04,
	rideReserve = 60,
	rideHotReserve = 30,
	rideAlive = 2.2, -- sprites kept alive per riding lobe
	rideHotAlive = 1.6,
	rideSpread = 0.45, -- a riding lobe widens its body's bounds by this many radii
	rideFirst = 0.8, -- share of the body's sprites emitted at once when it first shows
	retry = 0.2, -- seconds before a refused emitter (cast budget full) is asked for again
})

local PARK = CFrame.new(0, -4096, 0)

local controllers = script.Parent
local Flip = nil
local Library = nil
do
	local flipModule = controllers and controllers:FindFirstChild("AbilityFlipbookPlayer")
	if flipModule and flipModule:IsA("ModuleScript") then
		local ok, result = pcall(require, flipModule)
		Flip = if ok then result else nil
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local vfx = shared and shared:FindFirstChild("Vfx")
	local libModule = vfx and vfx:FindFirstChild("AbilityLibrary")
	local sheets = vfx and vfx:FindFirstChild("SoftSheetsNiagara")
	if libModule and libModule:IsA("ModuleScript") then
		local ok, lib = pcall(require, libModule)
		if ok and type(lib) == "table" then
			Library = lib
			if sheets and sheets:IsA("ModuleScript") then
				local ok2, entries = pcall(require, sheets)
				if ok2 and type(entries) == "table" and next(entries) ~= nil then
					lib[Soft.LIBRARY] = lib[Soft.LIBRARY] or entries
				end
			end
		end
	end
end

-- True when the player has the volume calls and the neutral sheets are registered.
function Soft.Ready(): boolean
	return Flip ~= nil and Flip.Volume ~= nil and Flip.VolumePuff ~= nil and Library ~= nil
end

local function hash2(a, b)
	return (math.sin((a * 7.31 + b * 3.17) * 12.9898 + 78.233) * 43758.5453) % 1
end

local function lifted(colour: Color3, k: number): Color3
	return Color3.new(math.min(1, colour.R * k), math.min(1, colour.G * k), math.min(1, colour.B * k))
end

function Soft.New(opts)
	opts = opts or {}
	local cfg = {}
	for k, v in Soft.Defaults do
		cfg[k] = v
	end
	for k, v in opts.settings or {} do
		cfg[k] = v
	end
	local library = opts.library or Soft.LIBRARY
	return {
		castId = opts.castId,
		quality = if opts.quality == "Reduced" then "Reduced" else "Full",
		speciesId = opts.speciesId,
		floorY = opts.floorY,
		library = library,
		smoke = opts.smoke or (if opts.library then nil else Soft.SMOKE),
		hot = opts.hot or (if opts.library then nil else Soft.HOT),
		hotTint = opts.hotTint or Color3.fromRGB(255, 92, 36),
		warning = opts.warning,
		onError = opts.onError,
		cfg = cfg,
		handles = {},
		tokens = {},
		bodies = {},
		frame = 0,
		t = 0,
		stats = { puffs = 0, volumes = 0, refused = 0, dropped = {} },
	}
end

-- One emitter (a puff-fed or locked volume), made on first use. A refusal (the cast's emitter or particle budget is
-- full) is retried after cfg.retry seconds, so a volume asked for in the frame the cast's bursts fire still arrives.
local function volume(field, key, library, effect, cell, life, tint, pass, extra)
	local slot = field.handles[key]
	if slot then
		return slot
	end
	if slot == false and field.t < (field.retryAt and field.retryAt[key] or 0) then
		return nil
	end
	slot = false
	local lib = Library and Library[library]
	if Flip and Flip.Volume and Flip.VolumePuff and effect and lib and lib[effect] and lib[effect][pass] then
		local cfg = field.cfg
		local opts = {
			at = PARK, box = Vector3.one, size = cell, rate = 0, reserve = cfg.reserve[field.quality] or 36, lifetime = life,
			color = { [pass] = tint }, passes = { pass }, spin = cfg.spin, rise = cell * cfg.rise, hero = pass == "dark",
			castId = field.castId, quality = field.quality, speciesId = field.speciesId,
		}
		local front = nil
		for k, v in extra or {} do
			if k == "front" then
				front = v
			else
				opts[k] = v
			end
		end
		local ok, h = pcall(Flip.Volume, library, effect, opts)
		if ok and h and front then
			-- drawn this many studs nearer the camera (depth only): a flame leads its own smoke instead of hiding in it
			for _, emitter in h.emitters do
				emitter.ZOffset += front
			end
		end
		if ok and h and #h.emitters > 0 then
			slot = { h = h, cell = cell, key = key }
			field.stats.volumes += 1
		elseif ok and h then
			field.stats.refused += 1
			table.insert(field.stats.dropped, key .. " " .. table.concat(h.dropped or {}, ","))
			pcall(Flip.Stop, h) -- frees the empty holder
		elseif not ok and field.onError then
			field.onError(h)
		end
	end
	if slot == false then
		field.retryAt = field.retryAt or {}
		field.retryAt[key] = field.t + field.cfg.retry
	end
	field.handles[key] = slot
	return slot or nil
end

local function styleOf(field, style, name, fallback)
	if style and style[name] ~= nil then
		return style[name]
	end
	return fallback
end

local function smokeSlot(field, colour, r, style)
	local cfg = field.cfg
	local want = r * styleOf(field, style, "fill", cfg.fill)
	local cells = styleOf(field, style, "cells", cfg.cells[field.quality] or cfg.cells.Full)
	local cell = if style and style.cell then style.cell else cells[1]
	for _, c in if style and style.cell then {} else cells do
		if math.abs(math.log(c / want)) < math.abs(math.log(cell / want)) then
			cell = c
		end
	end
	local tint = lifted(colour, styleOf(field, style, "tint", cfg.tint))
	-- Reduced has 8 emitters per cast: one smoke volume per size class, in the first colour asked for
	local key = if field.quality == "Reduced" then tostring(cell) else cell .. ":" .. colour:ToHex()
	local extra = nil
	if style then
		key = (style.name or "style") .. ":" .. key
		extra = { spin = style.spin, rise = if style.rise then cell * style.rise else nil, alpha = style.alpha, drag = style.drag,
			reserve = style.reserve, sizeCurve = style.sizeCurve }
	end
	return volume(field, key, styleOf(field, style, "library", field.library), styleOf(field, style, "sheet", field.smoke), cell,
		styleOf(field, style, "life", cfg.life), tint, styleOf(field, style, "pass", "dark"), extra)
end

-- Hot lobes share one emitter, sized by the first hot lobe placed. A hot lobe with a style gets that style's own
-- emitter and size, so a small ember (a wart, a vent throat) does not set the size of a bank's glow folds.
local function hotSlot(field, r, style)
	local cfg = field.cfg
	if style then
		style.hotCellNow = style.hotCellNow or {}
		local cell = style.cell or style.hotCellNow[field]
			or math.clamp(r * styleOf(field, style, "fill", cfg.hotFill), cfg.hotCell[1], cfg.hotCell[2])
		style.hotCellNow[field] = cell
		-- a flame style (Soft.Flame, Soft.Column) leads the body: it rises, counts toward hero height and has its own budget
		return volume(field, "hot:" .. (style.name or "style"), styleOf(field, style, "library", field.library),
			styleOf(field, style, "sheet", field.hot), cell, styleOf(field, style, "life", cfg.hotLife), style.colour or field.hotTint,
			"emissive", { brightness = style.brightness or cfg.hotBrightness, rise = cell * (style.rise or 0), hero = style.hero == true,
				reserve = style.reserve, spin = style.spin, sizeCurve = style.sizeCurve, alpha = style.alpha, front = style.front })
	end
	field.hotCellNow = field.hotCellNow or math.clamp(r * cfg.hotFill, cfg.hotCell[1], cfg.hotCell[2])
	return volume(field, "hot", field.library, field.hot, field.hotCellNow, cfg.hotLife, field.hotTint, "emissive",
		{ brightness = cfg.hotBrightness, rise = 0 })
end

-- A travelling body: smoke born at fixed points is left behind as a smear, so its lobes only measure the body. Per
-- colour, one locked volume fills the lobes' bounds in the body's own frame and its smoke rides with it.
local function ridePart(field, body, tok, r)
	local cfg = field.cfg
	local key = if tok.hot then "hot" else tok.colour:ToHex()
	local part = body.parts[key]
	if part == nil or (part == false and field.t >= (body.retryAt or 0)) then
		local slot
		if tok.hot then
			slot = volume(field, "ride:hot", field.library, field.hot, math.clamp(r * cfg.rideHotFill, cfg.hotCell[1], cfg.hotCell[2]),
				cfg.hotLife, field.hotTint, "emissive", { brightness = cfg.hotBrightness, rise = 0, locked = true, reserve = cfg.rideHotReserve })
		else
			local cell = math.clamp(r * cfg.rideFill, cfg.rideCell[1], cfg.rideCell[2])
			slot = volume(field, "ride:" .. key, field.library, field.smoke, cell, cfg.life, lifted(tok.colour, cfg.tint), "dark",
				{ locked = true, reserve = cfg.rideReserve, rise = cell * cfg.rideRise })
		end
		part = if slot then { slot = slot, n = 0 } else false
		body.parts[key] = part
		if slot then
			slot.ride = true
		else
			body.retryAt = field.t + cfg.retry
		end
	end
	return part or nil
end

-- A travelling body for Lobe's 4th argument. look = its forward unit vector (the box is aligned to it).
function Soft.Body(look: Vector3)
	return { look = look, parts = {} }
end

-- A lobe token. Moves may keep treating it as their old part: setting .Transparency on it is harmless.
function Soft.Lobe(field, colour: Color3, hot: boolean?, body, style, group)
	local tok = { field = field, colour = colour, hot = hot == true, body = body, style = style, group = group, next = -math.huge,
		n = #field.tokens + 1, Transparency = 1 }
	table.insert(field.tokens, tok)
	if body then
		body.parts = body.parts or {}
		field.bodies[body] = true
	end
	return tok
end

-- Claim the smoke emitter for a lobe of this colour and radius now, at cast set-up, before the cast's bursts spend
-- the budget. Reduced Effects allows 8 emitters per cast and a chained burst takes 4: without this, a volume first
-- asked for in the frame the bursts fire is refused (L04 M1 at Reduced, the pilot's open item).
function Soft.Reserve(field, colour: Color3, r: number, style, hot: boolean?)
	if hot then
		return hotSlot(field, r, style) ~= nil
	end
	return smokeSlot(field, colour, r, style) ~= nil
end

function Soft.Place(tok, pos: Vector3, r: number, alpha: number)
	if tok and alpha > 0.003 then
		tok.pos, tok.r, tok.alpha, tok.fresh = pos, r, alpha, true
	end
end

-- Once per frame, after the layers have placed their lobes: births that are due, then each volume's holder is left on
-- the bounds of its live lobe centres (the gate reads that box as the soft hero's extent).
function Soft.Flush(field, t: number)
	if not field or field.ended or not Flip then
		return
	end
	local cfg = field.cfg
	field.frame += 1
	field.t = t
	local frame = field.frame
	for _, tok in field.tokens do
		if tok.fresh then
			tok.fresh = false
			local pos, r, alpha = tok.pos, tok.r, tok.alpha
			if field.warning and field.floorY and pos.Y - r < field.floorY + cfg.warnBand then
				alpha *= field.warning(pos)
			end
			local live = alpha > cfg.birth and r > cfg.minRadius
			if tok.body then
				local body = tok.body
				local part = if live then ridePart(field, body, tok, r) else nil
				if part then
					body.inv = body.inv or CFrame.lookAlong(Vector3.zero, body.look):Inverse()
					local lp = body.inv * pos
					local half = Vector3.one * (r * cfg.rideSpread)
					if part.stamp ~= frame then
						part.stamp, part.lo, part.hi, part.n = frame, lp - half, lp + half, 1
					else
						part.lo, part.hi, part.n = part.lo:Min(lp - half), part.hi:Max(lp + half), part.n + 1
					end
				end
			elseif live then
				local slot = if tok.hot then hotSlot(field, r, tok.style) else smokeSlot(field, tok.colour, r, tok.style)
				local group = tok.style and tok.group
				if slot and group ~= nil then
					-- a grouped lobe only reports itself; its group is served below, one group per emitter per frame
					slot.groups = slot.groups or {}
					local g = slot.groups[group]
					if not g then
						g = { due = {} }
						slot.groups[group] = g
						slot.order = slot.order or {}
						table.insert(slot.order, g)
					end
					local pad = Vector3.one * (r * styleOf(field, tok.style, "jitter", cfg.jitter))
					if g.stamp ~= frame then
						g.stamp, g.lo, g.hi = frame, pos - pad, pos + pad
						table.clear(g.due)
					else
						g.lo, g.hi = g.lo:Min(pos - pad), g.hi:Max(pos + pad)
					end
					if t >= tok.next then
						table.insert(g.due, tok)
					end
					slot.stamp = frame
				elseif slot then
					if t >= tok.next then
						local style = tok.style
						local gap = styleOf(field, style, "gap", if tok.hot then cfg.hotGap else cfg.gap)
						tok.next = t + gap * (0.75 + 0.5 * hash2(tok.n, math.floor(t * 7)))
						local n = if tok.born then 1 else styleOf(field, style, "first", if tok.hot then 1 else cfg.first)
						Flip.VolumePuff(slot.h, pos, r * styleOf(field, style, "jitter", cfg.jitter), n)
						tok.born = true
						field.stats.puffs += 1
					end
					if slot.stamp ~= frame then
						slot.stamp, slot.lo, slot.hi = frame, pos, pos
					else
						slot.lo, slot.hi = slot.lo:Min(pos), slot.hi:Max(pos)
					end
				end
			end
		end
	end
	for _, slot in field.handles do
		if slot and slot.order then
			-- Grouped lobes. The engine places emitted particles where the holder stands when the frame is simulated, not
			-- where it stood at the Emit call, so one emitter can feed one box per frame. Each frame the next group with
			-- births due gets the holder: its box is the bounds of its own lobes and its due lobes are born inside it.
			if slot.stamp == frame then
				local n = #slot.order
				for step = 1, n do
					local i = ((slot.turn or 0) + step - 1) % n + 1
					local g = slot.order[i]
					if g.stamp == frame and #g.due > 0 then
						slot.turn = i
						local count = 0
						for _, tok in g.due do
							local style = tok.style
							local gap = styleOf(field, style, "gap", if tok.hot then cfg.hotGap else cfg.gap)
							tok.next = t + gap * (0.75 + 0.5 * hash2(tok.n, math.floor(t * 7)))
							count += if tok.born then 1 else styleOf(field, style, "first", if tok.hot then 1 else cfg.first)
							tok.born = true
						end
						table.clear(g.due)
						Flip.VolumeSet(slot.h, (g.lo + g.hi) / 2, g.hi - g.lo)
						Flip.VolumeEmit(slot.h, count)
						field.stats.puffs += count
						break
					end
				end
			else
				Flip.VolumeSet(slot.h, PARK, Vector3.one)
			end
		elseif slot and not slot.ride then
			if slot.stamp == frame then
				Flip.VolumeSet(slot.h, (slot.lo + slot.hi) / 2, slot.hi - slot.lo)
			else
				Flip.VolumeSet(slot.h, PARK, Vector3.one)
			end
		end
	end
	for body in field.bodies do
		for key, part in body.parts do
			if part then
				if part.stamp == frame then
					local hot = key == "hot"
					local mid = body.inv:Inverse() * ((part.lo + part.hi) / 2)
					local alive = part.n * (if hot then cfg.rideHotAlive else cfg.rideAlive)
					Flip.VolumeSet(part.slot.h, CFrame.lookAlong(mid, body.look), part.hi - part.lo, alive / (if hot then cfg.hotLife else cfg.life))
					if not part.filled then
						part.filled = true
						Flip.VolumeEmit(part.slot.h, math.ceil(alive * cfg.rideFirst)) -- instant out: the body appears whole
					end
				else
					Flip.VolumeSet(part.slot.h, nil, nil, 0) -- the body is gone: its smoke plays out where it stands
				end
			end
		end
	end
end

-- ── Fire and hot gas (soft-hero retrofit F2, 8 Dec 2026; proven on S58 Dronecrown E) ────────────────────────────
-- Fire is the same volume with the emissive sheet leading and the dark sheet behind it: flame lobes are born first and
-- low, in larger, faster, rising sprites that count toward hero height; the smoke lobes fill the same points a beat
-- later and outlast the flame. Pass the pet's own fire bake as the field's library/smoke/hot, or omit them for the
-- neutral sheets (Soft/EmberFold leading Soft/SmokeRoll).
Soft.FlameDefaults = table.freeze({
	life = 0.6, -- seconds per flame sprite
	gap = 0.1, -- seconds between births at one point (doubled at Reduced)
	rise = 0.12, -- upward drift, in cells per second
	first = 2,
	jitter = 0.25,
	brightness = 2.4,
	fill = 5.2, -- flame cell per lobe radius when the style gives no cell
	reserve = table.freeze({ Full = 24, Reduced = 10 }),
})

-- A flame style for Soft.Flame: Soft.FlameStyle(field, "column", { cell = 26, colour = FIRE, ... }). One emitter per name.
function Soft.FlameStyle(field, name: string, o)
	o = o or {}
	local d = Soft.FlameDefaults
	local reduced = field.quality == "Reduced"
	return { name = name, cell = o.cell, fill = o.fill or d.fill, life = o.life or d.life, gap = (o.gap or d.gap) * (if reduced then 2 else 1),
		rise = o.rise or d.rise, first = o.first or d.first, jitter = o.jitter or d.jitter, brightness = o.brightness or d.brightness,
		reserve = o.reserve or d.reserve[field.quality], colour = o.colour, hero = o.hero ~= false, sheet = o.sheet, library = o.library,
		spin = o.spin, front = o.front }
end

-- A flame emission point (the leading emissive sheet). style from Soft.FlameStyle; group as for Lobe.
function Soft.Flame(field, style, group)
	return Soft.Lobe(field, style.colour or field.hotTint, true, nil, style, group)
end

-- A fire-and-smoke column: emission points from 10% to 96% of its height, widening toward the crown, each a smoke
-- lobe and (in the lower 70%) a flame lobe. Every column is its own group, so a line of columns stays separate.
--   local col = Soft.Column(field, { base = Vector3, height = 22, width = 10, seed = w, smoke = Color3, fire = Color3?,
--       cell = 38, flameCell = 26, core = kitMeshHandle?, points = 5?, flameBelow = 0.7?, flameSpread = 1.1? })
--   local top = Soft.ColumnStep(col, grow, alpha, hot, coreK)   -- each frame, before Soft.Flush
-- grow 0..1 raises the column (points above the top wait); alpha fades it (births stop under 0.45); hot 0..1 is the
-- flame (it burns while hot > 0.3); coreK 0..1 shows the dark core, a kit mesh the move acquires (PillarColumn in the
-- smoke's dark tone), which the column sizes to half its width and height. fire = nil makes a plain smoke column.
function Soft.Column(field, o)
	local cfg = field.cfg
	local reduced = field.quality == "Reduced"
	local n = o.points or (if reduced then 3 else 5)
	local seed = o.seed or 1
	field.columns = field.columns or {}
	local cell, flameCell = o.cell or 38, o.flameCell or 26
	local skey = cell .. "/" .. flameCell
	local styles = field.columns[skey]
	if not styles then
		styles = {
			-- smoke births spread to about half the lobe radius: with each column born in its own box (groups) the bank
			-- was narrower than the old smeared one at 0.3 (S58 E, round 5: cover 0.15 against 0.18)
			smoke = { name = "column" .. cell, cell = cell, gap = cfg.gap * (if reduced then 1.6 else 1), reserve = if reduced then 16 else 40,
				jitter = o.spread or 0.6 },
			-- the flame is born through a box about as wide as the smoke reads (spread, in lobe radii), so it shows at the
			-- column's edges and in front of the smoke instead of stacking on the centreline behind it (S58 E, round 1)
			flame = Soft.FlameStyle(field, "column" .. flameCell, { cell = flameCell, colour = o.fire, jitter = o.flameSpread or 1.1, first = 3,
				front = o.flameFront or cell * 0.4 }), -- in front of its own and the neighbouring columns' smoke (S58 E, round 3)
		}
		field.columns[skey] = styles
		Soft.Reserve(field, o.smoke, 1, styles.smoke)
		if o.fire then
			Soft.Reserve(field, o.fire, 1, styles.flame, true)
		end
	end
	field.columnCount = (field.columnCount or 0) + 1
	local group = o.key or ("column" .. field.columnCount)
	local col = { field = field, base = o.base, h = o.height, w = o.width, pts = {}, core = o.core, flameBelow = o.flameBelow or 0.7 }
	for i = 1, n do
		local u = if n > 1 then (i - 1) / (n - 1) else 0.5
		local a = seed * 1.9 + i * 2.39996
		local p = { y = 0.1 + 0.86 * u, r = o.width * (0.4 + 0.32 * u), off = Vector3.new(math.cos(a), 0, math.sin(a)) * o.width * 0.16 }
		p.smoke = Soft.Lobe(field, o.smoke, false, nil, styles.smoke, group)
		if o.fire and p.y < col.flameBelow then
			p.flame = Soft.Lobe(field, o.fire, true, nil, styles.flame, group)
			-- One emitter may emit 400 particles in any second (100 on mobile). Seven columns with flame to 85% of their
			-- height asked for more and the last column got none (S58 E, round 2), so the gap stretches to stay under 300.
			styles.flameTokens = (styles.flameTokens or 0) + 1
			styles.flame.gap = math.max(styles.flame.gap, styles.flameTokens / 300)
		end
		col.pts[i] = p
	end
	return col
end

function Soft.ColumnStep(col, grow: number, alpha: number, hot: number?, coreK: number?): number
	local top = 0
	local birth = col.field.cfg.birth
	for _, p in col.pts do
		if p.y <= grow + 0.02 then
			local pos = col.base + p.off + Vector3.yAxis * (p.y * col.h)
			Soft.Place(p.smoke, pos, p.r, alpha)
			if p.flame and (hot or 0) > 0.3 then
				Soft.Place(p.flame, pos, p.r, alpha)
			end
			if alpha > birth then
				top = math.max(top, p.y * col.h + p.r * 0.5)
			end
		end
	end
	local core = col.core
	if core then
		local k = coreK or 0
		if k > 0.003 then
			core:SetSize(Vector3.new(col.w * 0.5, math.max(0.4, col.h * 0.5 * k), col.w * 0.5))
			core:PivotTo(CFrame.new(col.base))
			core:SetTransparency(1 - math.min(1, k * 1.2) * math.min(1, alpha * 1.3))
		else
			core:SetTransparency(1)
		end
	end
	return top
end

-- ── Liquid, ink and foam (soft-hero retrofit F2, 8 Dec 2026; proven on S28 Inkwake E and M1) ───────────────────
-- A sheet, curtain or fall of liquid is one locked box volume that pours: upright sprites born through the box and
-- falling, riding the box as the move moves it. A thrown blob is a glossy kit mesh core that sheds a dense dark trail.
--
--   local pour = Soft.Pour(field, { sheet = "InkCurtain", library = LIB?, colour = Color3, tint = 1?, glow = Color3?,
--       cell = 20, life = 1.0, fall = 6, reserve = 120, straight = true?, locked = true?, hero = true? })
--   Soft.PourSet(pour, cframe, boxSize, rate)   -- each frame: where the sheet stands and how many sprites a second
--   Soft.PourFill(pour, n)                      -- once, when it first shows: the sheet appears whole
--   Soft.PourEnd(pour)                          -- stop pouring; Soft.End(field) does it too
-- colour is the dark pass tint as given times tint (default 1: pass the tint the bake was reviewed with). glow adds the
-- bake's emissive pass. pour.holder is the box part, for a move that scales its rate by its own warning probe.
function Soft.Pour(field, o)
	local lib = Library and Library[o.library or field.library]
	local sheet = o.sheet or field.smoke
	if not (Flip and Flip.Volume and lib and sheet and lib[sheet]) then
		return nil
	end
	local reduced = field.quality == "Reduced"
	local fall = o.fall or 0
	local passes = { "dark" }
	if o.glow and lib[sheet].emissive then
		table.insert(passes, "emissive")
	end
	local ok, h = pcall(Flip.Volume, o.library or field.library, sheet, {
		at = PARK, box = Vector3.one, size = o.cell, rate = 0, lifetime = o.life or 1, reserve = o.reserve or (if reduced then 50 else 120),
		color = { dark = lifted(o.colour, o.tint or 1), emissive = o.glow }, passes = passes, spin = if o.straight == false then nil else 0,
		rise = math.abs(fall), locked = o.locked ~= false, hero = o.hero ~= false, brightness = o.brightness,
		castId = field.castId, quality = field.quality, speciesId = field.speciesId,
	})
	if not ok then
		if field.onError then
			field.onError(h)
		end
		return nil
	end
	if not h or #h.emitters == 0 then
		field.stats.refused += 1
		table.insert(field.stats.dropped, "pour " .. table.concat(h and h.dropped or {}, ","))
		if h then
			pcall(Flip.Stop, h)
		end
		return nil
	end
	for _, emitter in h.emitters do
		if fall > 0 then
			emitter.EmissionDirection = Enum.NormalId.Bottom -- the player only takes an upward drift
		end
		if o.straight ~= false then
			emitter.Rotation = NumberRange.new(-6, 6) -- pouring streaks stay upright
			emitter.RotSpeed = NumberRange.new(0, 0)
		end
	end
	local pour = { h = h, holder = h.holder, field = field }
	field.pours = field.pours or {}
	table.insert(field.pours, pour)
	field.stats.volumes += 1
	return pour
end

function Soft.PourSet(pour, at: (Vector3 | CFrame)?, box: Vector3?, rate: number?)
	if pour and not pour.ended then
		Flip.VolumeSet(pour.h, at, box, rate)
	end
end

function Soft.PourFill(pour, n: number)
	if pour and not pour.ended then
		Flip.VolumeEmit(pour.h, n)
	end
end

function Soft.PourPark(pour)
	if pour and not pour.ended then
		Flip.VolumeSet(pour.h, PARK, Vector3.one, 0)
	end
end

function Soft.PourEnd(pour)
	if pour and not pour.ended then
		pour.ended = true
		pcall(Flip.VolumeEnd, pour.h)
	end
end

-- A thrown blob of liquid (ink, slime, cream): a kit mesh core the move acquires (SphereShell in the liquid's colour,
-- glossy) with a dense dark sprite born at it every few frames, so it sheds a trail of drops as it flies, and an
-- optional glint (the glow sheet in the pet's bright colour).
--   local glob = Soft.Glob(field, { colour = Color3, size = 2.6, core = kitMeshHandle?, shine = neonKitMeshHandle?, glint = Color3?,
--       sheet = nil, library = nil })           -- sheet defaults to the neutral Soft/SmokeRoll
--   Soft.GlobPlace(glob, position, size, alpha) -- each frame it flies;  Soft.GlobHide(glob) when it has landed
Soft.GlobDefaults = table.freeze({
	cells = table.freeze({ 6, 9, 13, 18 }), -- studs per trail sprite, picked nearest to fill x the blob's size
	fill = 3.4,
	life = 0.42,
	gap = 0.045, -- seconds between trail births (doubled at Reduced)
	jitter = 0.35,
	core = 0.86, -- core mesh diameter per blob size
	glintFill = 2.6,
})

function Soft.Glob(field, o)
	local d = Soft.GlobDefaults
	local reduced = field.quality == "Reduced"
	local want = (o.size or 2.5) * d.fill
	local cell = d.cells[1]
	for _, c in d.cells do
		if math.abs(math.log(c / want)) < math.abs(math.log(cell / want)) then
			cell = c
		end
	end
	field.globs = field.globs or {}
	local key = cell .. ":" .. (o.sheet or "")
	local styles = field.globs[key]
	if not styles then
		local neutral = o.sheet == nil
		styles = {
			trail = { name = "glob" .. cell, cell = cell, sheet = o.sheet or Soft.SMOKE, library = o.library or (if neutral then Soft.LIBRARY else nil),
				life = d.life, gap = d.gap * (if reduced then 2 else 1), rise = 0, spin = 60, jitter = d.jitter, first = 2, tint = o.tint,
				reserve = if reduced then 12 else 30 },
			glint = { name = "glint" .. cell, cell = math.max(3, (o.size or 2.5) * d.glintFill), sheet = Soft.HOT, library = Soft.LIBRARY, life = 0.3,
				gap = 0.08 * (if reduced then 2 else 1), rise = 0, jitter = 0.2, first = 1, brightness = 2.2, colour = o.glint, hero = false,
				reserve = if reduced then 6 else 12, front = (o.size or 2.5) * 0.8 }, -- in front of the opaque core, or the core hides it
		}
		field.globs[key] = styles
		Soft.Reserve(field, o.colour, 1, styles.trail)
	end
	return {
		field = field,
		core = o.core,
		shine = o.shine,
		body = Soft.Lobe(field, o.colour, false, nil, styles.trail),
		glint = if o.glint and not reduced then Soft.Lobe(field, o.glint, true, nil, styles.glint) else nil,
	}
end

function Soft.GlobPlace(glob, pos: Vector3, size: number, alpha: number?)
	local a = alpha or 1
	Soft.Place(glob.body, pos, size * 0.5, a)
	if glob.glint then
		Soft.Place(glob.glint, pos, size * 0.5, a)
	end
	local core = glob.core
	if core then
		core:SetSize(Vector3.one * size * Soft.GlobDefaults.core)
		core:PivotTo(CFrame.new(pos))
		core:SetTransparency(1 - a)
	end
	-- the highlight: a small Neon kit mesh on the camera side of the core. The sprite glint alone is dim for its first
	-- tenth of a second, so a blob in flight read as a flat black disc without it (S28 M1, round 2).
	local shine = glob.shine
	if shine then
		local camera = workspace.CurrentCamera
		local to = if camera then camera.CFrame.Position - pos else Vector3.zAxis
		to = if to.Magnitude > 1e-3 then to.Unit else Vector3.zAxis
		shine:SetSize(Vector3.one * size * 0.34)
		shine:PivotTo(CFrame.new(pos + Vector3.yAxis * size * 0.26 + to * size * 0.3))
		shine:SetTransparency(1 - a)
	end
end

function Soft.GlobHide(glob)
	for _, h in { glob and glob.core, glob and glob.shine } do
		h:SetTransparency(1)
		h:PivotTo(PARK)
	end
end

-- Stop every emitter of the field. Live sprites play out; standing volumes are parked first so the gate's extent
-- box does not linger.
function Soft.End(field)
	if not field or field.ended then
		return
	end
	field.ended = true
	for _, pour in field.pours or {} do
		Soft.PourEnd(pour)
	end
	if Flip and Flip.VolumeEnd then
		for _, slot in field.handles do
			if slot then
				if not slot.ride then
					pcall(Flip.VolumeSet, slot.h, PARK, Vector3.one)
				end
				pcall(Flip.VolumeEnd, slot.h)
			end
		end
	end
	table.clear(field.tokens)
end

-- Studio: what a field made (volumes, puffs, refused emitters with the player's reason).
function Soft.Stats(field)
	return field and field.stats or nil
end

return Soft
