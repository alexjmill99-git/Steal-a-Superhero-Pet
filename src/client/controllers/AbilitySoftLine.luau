--!nonstrict
-- AbilitySoftLine: bolts, lines and strokes of energy drawn as Beams (soft-hero retrofit F2, 8 Dec 2026; proven on
-- L01 Stormray M1). It replaces chains of Neon Block parts: a lightning polyline, a cut line, a light rail, a stroke.
--
-- A move keeps its own choreography: the two ends it used to pass to its block polyline go to Line.Pose instead. One
-- leg is one AbilityFlipbookPlayer.Beam on a library strip, so the jag, the flicker between shapes and the dark edge
-- come from the baked strip (Energy/BoltStrip by default: four variants swapped 20 times a second), not from parts.
--
--   local Line = require(controllers.AbilitySoftLine)
--   local set = Line.New({ castId = id, quality = "Full" | "Reduced", speciesId = "L01", floorY = y,
--       library = "Energy", strip = "BoltStrip",          -- omit both for the shared lightning strip
--       colour = Color3 | { emissive = Color3, core = Color3, dark = Color3 },
--       warning = function(pos) return 0..1 end, onError = function(err) end })
--   local bolt = Line.Bolt(set, { width = 9, body = 2.9, forks = 2 })   -- strands, the solid jagged body under them, forks; hidden
--   Line.Pose(bolt, from, to, { alpha = 1, width = 9, body = 2.9, amp = 1.3, grow = 1, bow = 0, taper = 0.7, t = castClock,
--       forkAt = 0.18, forkLen = 0.32, spread = 30 })       -- every frame it shows
--   Line.Hide(bolt)
--   local path = Line.Path(set, 8, { width = 2 })             -- a polyline of 8 legs (a ring, an arc, a crackle line)
--   Line.PosePath(path, points, { alpha = 1, width = 2 })     -- points[1 .. 9]
--   Line.End(set)                                             -- at cast end
--
-- Width. `width` is the strands' strip width in studs, not a line's: BoltStrip is three thin strands wandering across
-- about two thirds of the strip. `body` is the width of the solid ribbon under them (its white middle is half of it) and
-- `amp` how far its joints stray. For a block bolt with glow sleeve g and jitter amp a: body = g, amp = a,
-- width = 1.6 (2a + g). A thin crack or a faint arc can leave the body out.
-- Budget. A leg costs one Beam per pass of the strip (BoltStrip: 3 at Full, 2 at Reduced, where the player drops the
-- core). A cast may hold 40 Beams at Full and 14 at Reduced, so a bolt with two forks is 9 and 6. Body ribbons are
-- this module's own untextured Beams (two per leg) and are not counted. Line.Bolt drops
-- forks at Reduced unless told otherwise, and a refused leg is listed in Line.Stats(set).dropped.
-- Distance. On L01 M1 every Beam drew at the 25 to 45 studs the gate camera stands from the bolt. A move that reaches
-- further has not been checked: film it at its real reach before delivering.

local Workspace = game:GetService("Workspace")

local Line = {}

Line.LIBRARY = "Energy"
Line.STRIP = "BoltStrip"

Line.Defaults = table.freeze({
	width = 5,
	forkWidth = 0.6, -- a fork's width per main width
	taper = 0.7, -- width at the far end per width at the near end
	textureSpeed = 0.5,
	textureTiles = 4, -- strip length per width (the strips are 1:4)
	flicker = 20,
	hold = 0.05, -- seconds a fork keeps its direction
	warnBand = 4,
	solid = 0.5,
	brightness = 4,
	bodyLegs = table.freeze({ Full = 4, Reduced = 3 }), -- jagged legs of a bolt's solid body
	bodyCore = 0.5, -- the white middle's width per body width
	bodySolid = 0.7, -- 1 - LightEmission of the body colour
	bodyBrightness = 3.2,
	bodyTaper = 0.55, -- body width at the far end per width at the near end
	overlap = 0.3, -- each body leg runs past its joints by this many widths, so a bend has no notch
})

local controllers = script.Parent
local Flip = nil
do
	local flipModule = controllers and controllers:FindFirstChild("AbilityFlipbookPlayer")
	if flipModule and flipModule:IsA("ModuleScript") then
		local ok, result = pcall(require, flipModule)
		Flip = if ok then result else nil
	end
end

function Line.Ready(): boolean
	return Flip ~= nil and Flip.Beam ~= nil
end

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

function Line.New(opts)
	opts = opts or {}
	local cfg = {}
	for k, v in Line.Defaults do
		cfg[k] = v
	end
	for k, v in opts.settings or {} do
		cfg[k] = v
	end
	return {
		castId = opts.castId,
		quality = if opts.quality == "Reduced" then "Reduced" else "Full",
		speciesId = opts.speciesId,
		floorY = opts.floorY,
		library = opts.library or Line.LIBRARY,
		strip = opts.strip or Line.STRIP,
		colour = opts.colour,
		warning = opts.warning,
		onError = opts.onError,
		cfg = cfg,
		legs = {},
		seed = hash((tonumber(opts.seed) or 0) + os.clock() % 97) * 1000,
		stats = { legs = 0, beams = 0, refused = 0, dropped = {} },
	}
end

local function anchorOf(set)
	local anchor = set.anchor
	if not anchor or not anchor.Parent then
		anchor = Instance.new("Part")
		anchor.Name = "AbilitySoftLineAnchors"
		anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
		anchor.Transparency, anchor.CastShadow = 1, false
		anchor.Size = Vector3.one * 0.2
		anchor.CFrame = CFrame.identity
		anchor.Parent = Workspace
		set.anchor = anchor
	end
	return anchor
end

-- One Beam leg (hidden until posed). o: width, library, strip, colour, textureSpeed, segments, flicker.
local function newLeg(set, o)
	if not Line.Ready() or set.ended then
		return nil
	end
	local cfg = set.cfg
	local anchor = anchorOf(set)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = anchor, anchor
	local width = o.width or cfg.width
	local ok, h = pcall(Flip.Beam, o.library or set.library, o.strip or set.strip, a0, a1, {
		width = width, textureSpeed = o.textureSpeed or cfg.textureSpeed, textureLength = width * cfg.textureTiles,
		color = o.colour or set.colour, segments = o.segments or 1, flicker = o.flicker or cfg.flicker,
		castId = set.castId, quality = set.quality, speciesId = set.speciesId,
	})
	if not ok or not h or #h.beams == 0 then
		a0:Destroy()
		a1:Destroy()
		if not ok and set.onError then
			set.onError(h)
		elseif ok then
			set.stats.refused += 1
			table.insert(set.stats.dropped, table.concat(h and h.dropped or { "gated" }, ","))
			if h then
				pcall(Flip.Stop, h)
			end
		end
		return nil
	end
	local leg = { set = set, a0 = a0, a1 = a1, h = h, width = width, ratio = {}, shown = true }
	-- solid 0..1: how opaque the strip's colour is. The player makes Beams fully additive, which washes out over a lit
	-- floor or sky; a Neon block bolt was opaque. brightness multiplies the colour (the player's default is 1.6).
	local solid = o.solid or cfg.solid
	local brightness = o.brightness or cfg.brightness
	for _, beam in h.beams do
		leg.ratio[beam] = beam.Width0 / width
		beam.Enabled = false
		if beam.LightEmission > 0 then
			beam.LightEmission = 1 - solid
			beam.Brightness = brightness
		end
	end
	if #h.dropped > 0 then
		table.insert(set.stats.dropped, table.concat(h.dropped, ","))
	end
	leg.shown = false
	table.insert(set.legs, leg)
	set.stats.legs += 1
	set.stats.beams += #h.beams
	return leg
end

-- ── The solid body: untextured Beam ribbons ────────────────────────────────────────────────────────────────
-- A strip alone is thin strands with soft alpha: beside the opaque Neon block bolt it replaced it read as wire (L01
-- M1, rounds 1 to 4). The body is the bolt's weight: a jagged run of solid ribbons in the bolt colour with a white
-- middle, re-formed 20 times a second, with the strip's strands and dark edge playing over it. A ribbon is a Beam with
-- no texture; it faces the camera, so it is never seen edge-on the way a block is.
local ribbonPool = {}
local function newRibbon(set, colour: Color3, emission: number, brightness: number, z: number)
	local anchor = anchorOf(set)
	local beam = table.remove(ribbonPool) or Instance.new("Beam")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = anchor, anchor
	beam.Name = "AbilitySoftLineBody"
	beam.Texture = ""
	beam.Color = ColorSequence.new(colour)
	beam.LightEmission, beam.LightInfluence, beam.Brightness = emission, 0, brightness
	beam.FaceCamera, beam.Segments, beam.CurveSize0, beam.CurveSize1 = true, 1, 0, 0
	beam.ZOffset = z
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Enabled = false
	beam.Parent = anchor
	local r = { beam = beam, a0 = a0, a1 = a1 }
	set.ribbons = set.ribbons or {}
	table.insert(set.ribbons, r)
	return r
end

local function poseRibbon(r, from: Vector3, to: Vector3, alpha: number, w0: number, w1: number)
	r.a0.WorldPosition, r.a1.WorldPosition = from, to
	r.beam.Width0, r.beam.Width1 = w0, w1
	r.beam.Transparency = NumberSequence.new(1 - math.clamp(alpha, 0, 1))
	r.beam.Enabled = true
end

-- A body of n jagged legs. colour = { emissive, core } or a Color3.
local function newBody(set, n: number, colour)
	local cfg = set.cfg
	local main = if typeof(colour) == "Color3" then colour else (colour and colour.emissive) or Color3.new(1, 1, 1)
	local core = if typeof(colour) == "table" and colour.core then colour.core else Color3.new(1, 1, 1)
	local body = { n = n, glow = {}, core = {}, pts = {} }
	for i = 1, n do
		body.glow[i] = newRibbon(set, main, 1 - cfg.bodySolid, cfg.bodyBrightness, 0)
		body.core[i] = newRibbon(set, core, 0.9, cfg.bodyBrightness * 1.4, 0.05)
	end
	return body
end

local function hideBody(body)
	if body and body.shown then
		body.shown = false
		for i = 1, body.n do
			body.glow[i].beam.Enabled = false
			body.core[i].beam.Enabled = false
		end
	end
end

-- from -> to, drawn up to `grow`; amp = how far the joints stray from the chord; bow lifts the middle.
local function poseBody(set, body, from: Vector3, to: Vector3, alpha: number, width: number, amp: number, seed: number, grow: number, bow: number?)
	local cfg = set.cfg
	local d = to - from
	local len = d.Magnitude
	if alpha <= 0.003 or len < 0.05 then
		hideBody(body)
		return
	end
	if set.warning and set.floorY and math.min(from.Y, to.Y) < set.floorY + cfg.warnBand then
		alpha *= set.warning(if from.Y < to.Y then from else to)
		if alpha <= 0.003 then
			hideBody(body)
			return
		end
	end
	local dir = d / len
	local s1 = dir:Cross(Vector3.yAxis)
	s1 = if s1.Magnitude > 1e-3 then s1.Unit else dir:Cross(Vector3.xAxis).Unit
	local s2 = dir:Cross(s1).Unit
	local n = body.n
	local pts = body.pts
	for i = 0, n do
		local u = i / n
		local p = from + d * u
		if bow and bow ~= 0 then
			p += Vector3.yAxis * bow * 4 * u * (1 - u)
		end
		if i > 0 and i < n then
			local k = amp * math.sin(u * math.pi) ^ 0.5
			p += s1 * (hash(seed + i * 1.7) - 0.5) * 2 * k + s2 * (hash(seed + i * 3.1 + 0.4) - 0.5) * 2 * k
		end
		pts[i + 1] = p
	end
	body.shown = true
	for i = 1, n do
		local u0, u1 = (i - 1) / n, i / n
		local g, c = body.glow[i], body.core[i]
		if u0 >= grow then
			g.beam.Enabled, c.beam.Enabled = false, false
		else
			local pa, pb = pts[i], pts[i + 1]
			if u1 > grow then
				pb = pa:Lerp(pb, (grow - u0) / (u1 - u0))
				u1 = grow
			end
			local w0 = width * (1 - (1 - cfg.bodyTaper) * u0)
			local w1 = width * (1 - (1 - cfg.bodyTaper) * u1)
			local leg = pb - pa
			local past = if leg.Magnitude > 1e-3 then leg.Unit * (width * cfg.overlap) else Vector3.zero
			poseRibbon(g, pa - past, pb + past, alpha, w0, w1)
			poseRibbon(c, pa - past, pb + past, alpha, w0 * cfg.bodyCore, w1 * cfg.bodyCore)
		end
	end
end

local function hideLeg(leg)
	if leg and leg.shown then
		leg.shown = false
		for _, beam in leg.h.beams do
			beam.Enabled = false
		end
	end
end

-- from/to in world space; width0/width1 the strip width at each end; bow lifts the middle (studs above the chord).
local function poseLeg(leg, from: Vector3, to: Vector3, alpha: number, width0: number, width1: number, bow: number?, kink: number?, seed: number?)
	if not leg then
		return
	end
	local set = leg.set
	if set.warning and set.floorY and math.min(from.Y, to.Y) < set.floorY + set.cfg.warnBand then
		alpha *= set.warning(if from.Y < to.Y then from else to)
	end
	if alpha <= 0.003 or (to - from).Magnitude < 0.05 then
		hideLeg(leg)
		return
	end
	local curve, curve1 = 0, nil
	if kink and kink > 0.01 then
		-- a kinked leg: the two control points are pushed to opposite sides of the chord (an S), about a random axis
		-- across it, so one Beam has a lightning silhouette. The caller reshuffles `seed` 20 times a second.
		local d = to - from
		local len = d.Magnitude
		local main = d / len
		local side = main:Cross(Vector3.yAxis)
		side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
		local s = seed or 0
		local axis = (CFrame.fromAxisAngle(main, hash(s + 0.7) * math.pi * 2):VectorToWorldSpace(side) + main * (0.9 + 0.8 * hash(s + 4.1))).Unit
		local axis1 = (CFrame.fromAxisAngle(main, hash(s + 2.9) * math.pi * 2):VectorToWorldSpace(side) + main * (0.9 + 0.8 * hash(s + 6.3))).Unit
		local up = axis:Cross(main)
		up = if up.Magnitude > 1e-3 then up.Unit else Vector3.zAxis
		local up1 = axis1:Cross(main)
		up1 = if up1.Magnitude > 1e-3 then up1.Unit else Vector3.zAxis
		leg.a0.WorldCFrame = CFrame.fromMatrix(from, axis, up)
		leg.a1.WorldCFrame = CFrame.fromMatrix(to, axis1, up1)
		curve = kink * (0.7 + 0.6 * hash(s + 1.3))
		curve1 = -kink * (0.7 + 0.6 * hash(s + 5.5))
		leg.bowed = true
	elseif bow and math.abs(bow) > 0.01 then
		-- a cubic through from and to whose two control points are raised by k peaks 0.75 k above the chord
		curve = bow / 0.75
		local d = to - from
		local side = d:Cross(Vector3.yAxis)
		side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
		leg.a0.WorldCFrame = CFrame.fromMatrix(from, Vector3.yAxis, side)
		leg.a1.WorldCFrame = CFrame.fromMatrix(to, Vector3.yAxis, side)
		leg.bowed = true
	else
		if leg.bowed then
			leg.bowed = false
			leg.a0.WorldCFrame = CFrame.new(from)
			leg.a1.WorldCFrame = CFrame.new(to)
		end
		leg.a0.WorldPosition = from
		leg.a1.WorldPosition = to
	end
	-- soft ends: a Beam stops dead at its attachments, which drew a bolt as a ribbon with a square top (L01 M1, round 3)
	local tr = 1 - math.clamp(alpha, 0, 1)
	local fade = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.08, tr),
		NumberSequenceKeypoint.new(0.9, tr), NumberSequenceKeypoint.new(1, 1) })
	local length = if width0 ~= leg.lengthFor then width0 * set.cfg.textureTiles else nil
	leg.lengthFor = width0
	for _, beam in leg.h.beams do
		local r = leg.ratio[beam] or 1
		beam.Width0 = width0 * r
		beam.Width1 = width1 * r
		beam.CurveSize0 = curve
		beam.CurveSize1 = curve1 or -curve
		beam.Transparency = fade
		if length then
			beam.TextureLength = length
		end
		beam.Segments = if curve ~= 0 then 12 else 1
		beam.Enabled = true
	end
	leg.shown = true
end

-- A bolt: a main leg and `forks` branches. o: width (strip width in studs), forks, colour, strip, library.
-- At Reduced the forks are dropped unless o.reducedForks says how many to keep.
function Line.Bolt(set, o)
	o = o or {}
	local forks = o.forks or 0
	if set.quality == "Reduced" then
		forks = math.min(forks, o.reducedForks or 0)
	end
	set.count = (set.count or 0) + 1
	local bolt = { set = set, width = o.width or set.cfg.width, main = nil, forks = {}, seed = set.seed + set.count * 17.3 }
	-- The body is made first so the strands draw over it. o.body = its width in studs (0 or nil: strands only).
	if o.body and o.body > 0 then
		bolt.bodyWidth = o.body
		bolt.body = newBody(set, o.bodyLegs or set.cfg.bodyLegs[set.quality], o.colour or set.colour)
		bolt.forkBody = {}
	end
	bolt.main = newLeg(set, o)
	local forkOpts = { width = bolt.width * set.cfg.forkWidth, colour = o.colour, strip = o.strip, library = o.library }
	for f = 1, forks do
		bolt.forks[f] = newLeg(set, forkOpts) or false
		if bolt.body then
			bolt.forkBody[f] = newBody(set, 2, o.colour or set.colour)
		end
	end
	return bolt
end

function Line.Hide(bolt)
	if bolt then
		hideLeg(bolt.main)
		hideBody(bolt.body)
		for _, b in bolt.forkBody or {} do
			hideBody(b)
		end
		for _, leg in bolt.forks do
			if leg then
				hideLeg(leg)
			end
		end
	end
end

-- o.alpha 0..1, o.width (strip width), o.grow 0..1 (how much of the main leg is drawn from `from`; a fork shows once
-- the head has passed it), o.bow (studs the middle is lifted), o.taper (far-end width per near-end width), o.t (cast
-- clock, for the forks' reshuffle), o.forkAt (fraction along the main leg), o.forkLen (fraction of its length),
-- o.spread (degrees), o.body and o.amp (the solid body's width and jitter), o.kink (studs: the strands bend into an S
-- that reshuffles every o.hold seconds). Returns the far end drawn.
function Line.Pose(bolt, from: Vector3, to: Vector3, o)
	if not bolt then
		return to
	end
	o = o or {}
	local cfg = bolt.set.cfg
	local alpha = o.alpha or 1
	if alpha <= 0.003 then
		Line.Hide(bolt)
		return to
	end
	local grow = math.clamp(o.grow or 1, 0, 1)
	local width = o.width or bolt.width
	local taper = o.taper or cfg.taper
	local head = from:Lerp(to, grow)
	local shape = bolt.seed + math.floor((o.t or 0) / (o.hold or cfg.hold)) * 13.7
	if bolt.body then
		poseBody(bolt.set, bolt.body, from, to, alpha, o.body or bolt.bodyWidth, o.amp or math.max(0.6, (to - from).Magnitude * 0.07), shape,
			grow, o.bow)
	end
	poseLeg(bolt.main, from, head, alpha, width, width * (1 - (1 - taper) * grow), o.bow, o.kink, shape)
	if #bolt.forks == 0 then
		return head
	end
	local d = to - from
	local len = d.Magnitude
	local main = if len > 1e-3 then d / len else Vector3.yAxis
	local side = main:Cross(Vector3.yAxis)
	if side.Magnitude < 1e-3 then
		side = main:Cross(Vector3.xAxis)
	end
	side = side.Unit
	local slot = math.floor((o.t or 0) / (o.hold or cfg.hold))
	local seed = bolt.seed + slot * 13.7
	local fAt, fLen, spread = o.forkAt or 0.45, (o.forkLen or 0.35) * len, math.rad(o.spread or 38)
	for f, leg in bolt.forks do
		if leg then
			local at = math.clamp(fAt + (f - 1) * 0.18 + (hash(seed + f * 7.7) - 0.5) * 0.12, 0.1, 0.9)
			if grow >= at + 0.05 then
				local start = from + d * at
				local sgn = if (f + slot) % 2 == 0 then 1 else -1
				local twist = CFrame.fromAxisAngle(main, (hash(seed + f * 2.3) - 0.5) * 1.6)
				local out = (main * math.cos(spread) + twist:VectorToWorldSpace(side) * sgn * math.sin(spread)).Unit
				local w = width * cfg.forkWidth
				local tip = start + out * fLen * (0.75 + 0.5 * hash(seed + f * 5.1))
				poseLeg(leg, start, tip, alpha, w, w * 0.5)
				if bolt.forkBody and bolt.forkBody[f] then
					poseBody(bolt.set, bolt.forkBody[f], start, tip, alpha, (o.body or bolt.bodyWidth) * 0.5, (o.amp or 1) * 0.6, seed + f * 31, 1)
				end
			else
				hideLeg(leg)
				if bolt.forkBody then
					hideBody(bolt.forkBody[f])
				end
			end
		end
	end
	return head
end

-- A polyline of `legs` straight legs (a ring, an arc, a crackle line along the floor). o: width, colour, strip, library.
function Line.Path(set, legs: number, o)
	o = o or {}
	local path = { set = set, width = o.width or set.cfg.width, legs = {} }
	for i = 1, legs do
		path.legs[i] = newLeg(set, o) or false
	end
	return path
end

-- points[1 .. #legs + 1]; o.alpha, o.width, o.shown (how many legs to draw from the first, default all).
function Line.PosePath(path, points: { Vector3 }, o)
	if not path then
		return
	end
	o = o or {}
	local alpha = o.alpha or 1
	local width = o.width or path.width
	local shown = o.shown or #path.legs
	for i, leg in path.legs do
		if leg then
			if alpha > 0.003 and i <= shown and points[i + 1] then
				poseLeg(leg, points[i], points[i + 1], alpha, width, width)
			else
				hideLeg(leg)
			end
		end
	end
end

function Line.HidePath(path)
	if path then
		for _, leg in path.legs do
			if leg then
				hideLeg(leg)
			end
		end
	end
end

function Line.End(set)
	if not set or set.ended then
		return
	end
	set.ended = true
	for _, leg in set.legs do
		if Flip then
			pcall(Flip.Stop, leg.h)
		end
		leg.a0:Destroy()
		leg.a1:Destroy()
	end
	table.clear(set.legs)
	for _, r in set.ribbons or {} do
		r.beam.Enabled = false
		r.beam.Attachment0, r.beam.Attachment1 = nil, nil
		r.beam.Parent = nil
		r.a0:Destroy()
		r.a1:Destroy()
		if #ribbonPool < 80 then
			table.insert(ribbonPool, r.beam)
		else
			r.beam:Destroy()
		end
	end
	set.ribbons = nil
	if set.anchor then
		set.anchor:Destroy()
		set.anchor = nil
	end
end

function Line.Stats(set)
	return set and set.stats or nil
end

return Line
