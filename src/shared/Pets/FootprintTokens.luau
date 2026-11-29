--!strict
-- Footprint tokens for migrated pet abilities. Pure math shared by the combat server and the client
-- effect stack, so the drawn front and the damage query describe the same ground (law 10).
-- Design: reference-analysis/build/production/pet-ability-overhaul.md ("Footprint tokens").
-- Seam: reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md.
--
-- A kit row names a spec:
--   { token = "D-M", scale = 1.1?, anchor = "caster" | "target" | "moveEnd", forward = 0?, side = 0?,
--     inner = n?, outer = n? (RING, stated radii), width = n? (PATH, swept along the caster's route),
--     parts = { spec, ... } (MULTI; each part may carry its own anchor and `at`, seconds after contact) }
-- Place() turns it into a world footprint whose fields are plain numbers and Vector3s, so it replicates:
--   { token, kind, scale, origin, direction, width?, length?, radius?, angle?, inner?, outer?,
--     points? (PATH route), parts? (MULTI), at? }
-- Lane: origin is the near end of the centreline, `length` runs along `direction`.
-- Fan: origin is the vertex, `angle` is the full opening in degrees. Disc and ring: origin is the centre.

local Tokens = {}

Tokens.SCALE_LIMIT = 0.15 -- design: a move may scale a token by up to ±15%
-- Vertical hit slab, studs, measured from the footprint floor point. derived: legacy pet combat accepts a
-- hull within 6 studs of a contact 1.5 studs above the floor (PetCombatManager areaHits/stepLane).
Tokens.SLAB_LIFT = 1.5
Tokens.SLAB_HALF = 6

export type Spec = {
	token: string,
	scale: number?,
	anchor: string?,
	forward: number?,
	side: number?,
	inner: number?,
	outer: number?,
	width: number?,
	parts: { Spec }?,
	at: number?,
	turn: number?, -- degrees off the cast aim, toward the caster's right
	sweep: { duration: number?, passes: number? }?, -- a travelling front
}

export type Footprint = {
	token: string,
	kind: string,
	scale: number,
	origin: Vector3,
	direction: Vector3,
	width: number?,
	length: number?,
	radius: number?,
	angle: number?,
	inner: number?,
	outer: number?,
	points: { Vector3 }?,
	parts: { Footprint }?,
	at: number?,
	clippedFrom: number?,
	sweep: { duration: number, passes: number }?,
}

-- Design table. Lane width × length, fan opening and radius, disc radius, all in studs.
local DEFS = {
	["L-S"] = { kind = "lane", width = 16, length = 50 },
	["L-M"] = { kind = "lane", width = 20, length = 70 },
	["L-L"] = { kind = "lane", width = 26, length = 95 },
	["L-XL"] = { kind = "lane", width = 34, length = 130 },
	["F-S"] = { kind = "fan", angle = 120, radius = 24 },
	["F-M"] = { kind = "fan", angle = 140, radius = 32 },
	["F-L"] = { kind = "fan", angle = 160, radius = 42 },
	["D-S"] = { kind = "disc", radius = 16 },
	["D-M"] = { kind = "disc", radius = 22 },
	["D-L"] = { kind = "disc", radius = 30 },
	["D-XL"] = { kind = "disc", radius = 40 },
	RING = { kind = "ring" }, -- radii stated by the move
	MULTI = { kind = "multi" }, -- several stated shapes
	PATH = { kind = "path", width = 16 }, -- proposal: default sweep width when a move states none
}
Tokens.Defs = table.freeze(DEFS)
Tokens.Order = table.freeze({ "L-S", "L-M", "L-L", "L-XL", "F-S", "F-M", "F-L", "D-S", "D-M", "D-L", "D-XL", "RING", "MULTI", "PATH" })

local UP = Vector3.yAxis

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v: Vector3, fallback: Vector3?): Vector3
	local f = flat(v)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	local g = flat(fallback or -Vector3.zAxis)
	return if g.Magnitude > 1e-4 then g.Unit else -Vector3.zAxis
end

function Tokens.Right(direction: Vector3): Vector3
	-- Right-hand perpendicular of a horizontal aim (Roblox +X when aiming −Z), as in Enemies.Shapes.
	return Vector3.new(-direction.Z, 0, direction.X)
end

function Tokens.ClampScale(scale: number?): number
	return math.clamp(scale or 1, 1 - Tokens.SCALE_LIMIT, 1 + Tokens.SCALE_LIMIT)
end

function Tokens.Get(token: string)
	return DEFS[token]
end

function Tokens.IsToken(token: any): boolean
	return type(token) == "string" and DEFS[token] ~= nil
end

-- Farthest horizontal reach of a spec from its anchor, for targeting and validation.
function Tokens.Reach(spec: Spec): number
	local def = DEFS[spec.token]
	assert(def, "unknown footprint token " .. tostring(spec.token))
	local s = Tokens.ClampScale(spec.scale)
	local offset = Vector2.new(spec.forward or 0, spec.side or 0).Magnitude
	if def.kind == "lane" then
		return offset + (def.length :: number) * s
	elseif def.kind == "fan" or def.kind == "disc" then
		return offset + (def.radius :: number) * s
	elseif def.kind == "ring" then
		return offset + (spec.outer or 0) * s
	elseif def.kind == "multi" then
		local best = 0
		for _, part in spec.parts or {} do
			best = math.max(best, Tokens.Reach(part))
		end
		return offset + best
	end
	return offset + ((spec.width or def.width :: number) * s) * 0.5
end

-- Horizontal aim turned by `degrees` toward the caster's right (negative turns left).
function Tokens.Turn(direction: Vector3, degrees: number?): Vector3
	local aim = unitFlat(direction)
	if not degrees or degrees == 0 then
		return aim
	end
	local a = math.rad(degrees)
	return (aim * math.cos(a) + Tokens.Right(aim) * math.sin(a)).Unit
end

local function placeOne(spec: Spec, anchors: { [string]: Vector3 }, direction: Vector3, route: { Vector3 }?): Footprint
	local def = DEFS[spec.token]
	assert(def, "unknown footprint token " .. tostring(spec.token))
	local s = Tokens.ClampScale(spec.scale)
	-- `turn` rotates this shape (or one MULTI part) off the cast aim: CLONES and SPIN strike from several angles.
	local aim = Tokens.Turn(direction, spec.turn)
	local right = Tokens.Right(aim)
	local base = anchors[spec.anchor or "caster"] or anchors.caster
	assert(base, "footprint anchor " .. tostring(spec.anchor) .. " is not available")
	local origin = base + aim * (spec.forward or 0) + right * (spec.side or 0)
	local fp: Footprint = { token = spec.token, kind = def.kind, scale = s, origin = origin, direction = aim, at = spec.at }
	if def.kind == "lane" then
		fp.width = (def.width :: number) * s
		fp.length = (def.length :: number) * s
	elseif def.kind == "fan" then
		fp.angle = def.angle -- the opening is the token's identity; scale changes reach only
		fp.radius = (def.radius :: number) * s
	elseif def.kind == "disc" then
		fp.radius = (def.radius :: number) * s
	elseif def.kind == "ring" then
		assert(spec.inner and spec.outer and spec.outer > spec.inner, "RING needs stated inner < outer radii")
		fp.inner = (spec.inner :: number) * s
		fp.outer = (spec.outer :: number) * s
	elseif def.kind == "path" then
		assert(route and #route >= 2, "PATH needs the caster's validated route")
		fp.width = (spec.width or def.width :: number) * s
		local points = table.create(#route)
		for i, point in route do
			points[i] = point
		end
		fp.points = points
		fp.origin = points[1]
		fp.direction = unitFlat(points[#points] - points[1], aim)
	elseif def.kind == "multi" then
		assert(spec.parts and #spec.parts > 0, "MULTI needs stated parts")
		local parts = {}
		for i, part in spec.parts :: { Spec } do
			assert(part.token ~= "MULTI", "MULTI parts cannot nest")
			local placed = placeOne(part, anchors, aim, route)
			placed.at = part.at or 0
			parts[i] = placed
		end
		fp.parts = parts
	end
	-- A travelling front (WAVE, WALL, FISSURE, RETURN): the shape is the whole area the front covers, and the
	-- server hits each enemy when the front reaches it. duration = seconds per pass; passes = 2 runs back.
	local sweep = spec.sweep
	if sweep and def.kind ~= "multi" then
		fp.sweep = { duration = math.max(0.05, sweep.duration or 0.5), passes = math.clamp(sweep.passes or 1, 1, 2) }
	end
	return fp
end

-- Length of a sweep's run from start to end, in studs (lane and path along their spine, radial shapes outward).
function Tokens.SweepLength(fp: Footprint): number
	if fp.kind == "lane" then
		return fp.length :: number
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local length = 0
		for i = 1, #points - 1 do
			length += flat(points[i + 1] - points[i]).Magnitude
		end
		return length
	elseif fp.kind == "ring" then
		return fp.outer :: number
	end
	return (fp.radius or 0) :: number
end

-- anchors: { caster = floor point, target = floor point?, moveEnd = floor point? }. route: PATH points.
function Tokens.Place(spec: Spec, anchors: { [string]: Vector3 }, direction: Vector3, route: { Vector3 }?): Footprint
	return placeOne(spec, anchors, direction, route)
end

-- Horizontal distance from p to segment ab (all flattened).
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): (number, Vector3)
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-8 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	local closest = a + (b - a) * t
	return flat(p - closest).Magnitude, closest
end

function Tokens.SlabContains(fp: Footprint, y: number, halfHeight: number?): boolean
	local centre = fp.origin.Y + Tokens.SLAB_LIFT
	return math.abs(y - centre) <= Tokens.SLAB_HALF + (halfHeight or 0)
end

-- Point test, horizontally, with an optional pad (studs) that grows the shape on every side.
function Tokens.Contains(fp: Footprint, point: Vector3, pad: number?): boolean
	local margin = pad or 0
	if fp.kind == "multi" then
		for _, part in fp.parts or {} do
			if Tokens.Contains(part, point, margin) then
				return true
			end
		end
		return false
	end
	if not Tokens.SlabContains(fp, point.Y) then
		return false
	end
	local offset = flat(point - fp.origin)
	if fp.kind == "lane" then
		local along = offset:Dot(fp.direction)
		local across = offset:Dot(Tokens.Right(fp.direction))
		return along >= -margin and along <= (fp.length :: number) + margin and math.abs(across) <= (fp.width :: number) * 0.5 + margin
	elseif fp.kind == "disc" then
		return offset.Magnitude <= (fp.radius :: number) + margin
	elseif fp.kind == "ring" then
		local d = offset.Magnitude
		return d >= (fp.inner :: number) - margin and d <= (fp.outer :: number) + margin
	elseif fp.kind == "fan" then
		local d = offset.Magnitude
		if d > (fp.radius :: number) + margin then
			return false
		end
		if d <= margin + 1e-6 then
			return true
		end
		local half = math.rad((fp.angle :: number) * 0.5)
		local cosine = offset.Unit:Dot(fp.direction)
		if cosine >= math.cos(half) - 1e-6 then
			return true
		end
		if margin <= 0 then
			return false
		end
		-- Inside the pad band beside either straight edge.
		local right = Tokens.Right(fp.direction)
		for _, sign in { 1, -1 } do
			local edge = fp.direction * math.cos(half) + right * (math.sin(half) * sign)
			local tip = fp.origin + edge * (fp.radius :: number)
			if segmentDistance(point, fp.origin, tip) <= margin then
				return true
			end
		end
		return false
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local half = (fp.width :: number) * 0.5 + margin
		for i = 1, #points - 1 do
			if segmentDistance(point, points[i], points[i + 1]) <= half then
				return true
			end
		end
		return false
	end
	return false
end

-- ── Hull overlap ───────────────────────────────────────────────────────────────────────────────
-- An enemy counts when any part of its query hull's ground projection overlaps the footprint. The hull
-- is reduced to a horizontal rectangle: centre, two unit axes and half-extents along them.

type Rect = { c: Vector3, u: Vector3, v: Vector3, eu: number, ev: number }

local function extent(cframe: CFrame, size: Vector3, axis: Vector3): number
	local half = size * 0.5
	return math.abs(cframe.RightVector:Dot(axis)) * half.X
		+ math.abs(cframe.UpVector:Dot(axis)) * half.Y
		+ math.abs(cframe.LookVector:Dot(axis)) * half.Z
end

local function hullRect(cframe: CFrame, size: Vector3): Rect
	local u = unitFlat(cframe.RightVector, Vector3.xAxis)
	local v = Tokens.Right(u)
	return { c = flat(cframe.Position), u = u, v = v, eu = extent(cframe, size, u), ev = extent(cframe, size, v) }
end

local function rectCorners(r: Rect): { Vector3 }
	return {
		r.c + r.u * r.eu + r.v * r.ev,
		r.c - r.u * r.eu + r.v * r.ev,
		r.c - r.u * r.eu - r.v * r.ev,
		r.c + r.u * r.eu - r.v * r.ev,
	}
end

local function rectNearest(r: Rect, p: Vector3): Vector3
	local d = flat(p) - r.c
	return r.c + r.u * math.clamp(d:Dot(r.u), -r.eu, r.eu) + r.v * math.clamp(d:Dot(r.v), -r.ev, r.ev)
end

-- Separating-axis test between two horizontal rectangles.
local function rectsOverlap(a: Rect, b: Rect): boolean
	local delta = b.c - a.c
	for _, axis in { a.u, a.v, b.u, b.v } do
		local ra = math.abs(a.u:Dot(axis)) * a.eu + math.abs(a.v:Dot(axis)) * a.ev
		local rb = math.abs(b.u:Dot(axis)) * b.eu + math.abs(b.v:Dot(axis)) * b.ev
		if math.abs(delta:Dot(axis)) > ra + rb + 1e-6 then
			return false
		end
	end
	return true
end

local function segmentRect(a: Vector3, b: Vector3, width: number): Rect?
	local span = flat(b - a)
	if span.Magnitude < 1e-5 then
		return nil
	end
	local u = span.Unit
	return { c = flat(a) + span * 0.5, u = u, v = Tokens.Right(u), eu = span.Magnitude * 0.5, ev = width * 0.5 }
end

local function discOverlap(r: Rect, centre: Vector3, radius: number): boolean
	return (rectNearest(r, centre) - flat(centre)).Magnitude <= radius + 1e-6
end

local function fanOverlap(r: Rect, fp: Footprint): boolean
	local vertex = flat(fp.origin)
	local radius = fp.radius :: number
	local nearest = rectNearest(r, vertex)
	local toNearest = nearest - vertex
	if toNearest.Magnitude > radius + 1e-6 then
		return false
	end
	local cosHalf = math.cos(math.rad((fp.angle :: number) * 0.5))
	local function inside(p: Vector3): boolean
		local o = p - vertex
		local d = o.Magnitude
		return d <= radius + 1e-6 and (d < 1e-6 or o.Unit:Dot(fp.direction) >= cosHalf - 1e-6)
	end
	-- Vertex inside the hull, the nearest hull point inside the opening, or any hull corner inside.
	if toNearest.Magnitude < 1e-6 or inside(nearest) then
		return true
	end
	for _, corner in rectCorners(r) do
		if inside(corner) then
			return true
		end
	end
	-- Either straight edge crossing the hull.
	local right = Tokens.Right(fp.direction)
	local half = math.rad((fp.angle :: number) * 0.5)
	for _, sign in { 1, -1 } do
		local edge = fp.direction * math.cos(half) + right * (math.sin(half) * sign)
		local seg = segmentRect(vertex, vertex + edge * radius, 0)
		if seg and rectsOverlap(seg, r) then
			return true
		end
	end
	-- The arc crossing a hull edge with every corner outside the radius.
	local far = 0
	for _, corner in rectCorners(r) do
		far = math.max(far, (corner - vertex).Magnitude)
	end
	if far >= radius then
		local mid = vertex + fp.direction * radius
		if inside(rectNearest(r, mid)) then
			return true
		end
	end
	return false
end

-- Hull overlap test. Returns true when the hull's ground projection touches the footprint and its
-- vertical span meets the hit slab.
function Tokens.OverlapsBox(fp: Footprint, cframe: CFrame, size: Vector3): boolean
	if fp.kind == "multi" then
		for _, part in fp.parts or {} do
			if Tokens.OverlapsBox(part, cframe, size) then
				return true
			end
		end
		return false
	end
	if not Tokens.SlabContains(fp, cframe.Position.Y, extent(cframe, size, UP)) then
		return false
	end
	local r = hullRect(cframe, size)
	if fp.kind == "disc" then
		return discOverlap(r, fp.origin, fp.radius :: number)
	elseif fp.kind == "ring" then
		local centre = flat(fp.origin)
		if not discOverlap(r, centre, fp.outer :: number) then
			return false
		end
		local far = 0
		for _, corner in rectCorners(r) do
			far = math.max(far, (corner - centre).Magnitude)
		end
		return far >= (fp.inner :: number) - 1e-6
	elseif fp.kind == "lane" then
		local lane = segmentRect(fp.origin, fp.origin + fp.direction * (fp.length :: number), fp.width :: number)
		return lane ~= nil and rectsOverlap(lane, r)
	elseif fp.kind == "fan" then
		return fanOverlap(r, fp)
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local width = fp.width :: number
		for i = 1, #points do
			if discOverlap(r, points[i], width * 0.5) then
				return true
			end
			if i < #points then
				local seg = segmentRect(points[i], points[i + 1], width)
				if seg and rectsOverlap(seg, r) then
					return true
				end
			end
		end
		return false
	end
	return false
end

-- How far along a sweep's run (studs from its start) the front first touches this hull. Pass 2 of a
-- two-pass sweep runs back from the far end. Lanes and paths sweep along their spine; discs, fans and
-- rings sweep outward from their origin (pass 2 inward from the rim).
function Tokens.Arrival(fp: Footprint, cframe: CFrame, size: Vector3, pass: number?): number
	local r = hullRect(cframe, size)
	local back = pass == 2
	if fp.kind == "lane" then
		local along = (r.c - flat(fp.origin)):Dot(fp.direction)
		local e = math.abs(r.u:Dot(fp.direction)) * r.eu + math.abs(r.v:Dot(fp.direction)) * r.ev
		local length = fp.length :: number
		return if back then math.max(0, length - (along + e)) else math.max(0, along - e)
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local walked, best, bestArc = 0, math.huge, 0
		for i = 1, #points - 1 do
			local d, closest = segmentDistance(r.c, points[i], points[i + 1])
			if d < best then
				best = d
				bestArc = walked + flat(closest - points[i]).Magnitude
			end
			walked += flat(points[i + 1] - points[i]).Magnitude
		end
		local e = math.max(r.eu, r.ev)
		return if back then math.max(0, walked - bestArc - e) else math.max(0, bestArc - e)
	end
	local centre = flat(fp.origin)
	if back then
		local far = 0
		for _, corner in rectCorners(r) do
			far = math.max(far, (corner - centre).Magnitude)
		end
		return math.max(0, Tokens.SweepLength(fp) - far)
	end
	return (rectNearest(r, centre) - centre).Magnitude
end

-- The footprint's nearest spine point to a position, at the slab lift: a line-of-sight source.
function Tokens.SourceFor(fp: Footprint, position: Vector3): Vector3
	local lift = UP * Tokens.SLAB_LIFT
	if fp.kind == "lane" then
		local _, closest = segmentDistance(position, fp.origin, fp.origin + fp.direction * (fp.length :: number))
		return Vector3.new(closest.X, fp.origin.Y, closest.Z) + lift
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local best, bestPoint = math.huge, points[1]
		for i = 1, #points - 1 do
			local d, closest = segmentDistance(position, points[i], points[i + 1])
			if d < best then
				best, bestPoint = d, closest
			end
		end
		return bestPoint + lift
	end
	return fp.origin + lift
end

-- Ground area in square studs (MULTI sums its parts; overlap between parts is counted twice).
function Tokens.Area(fp: Footprint): number
	if fp.kind == "lane" then
		return (fp.width :: number) * (fp.length :: number)
	elseif fp.kind == "disc" then
		return math.pi * (fp.radius :: number) ^ 2
	elseif fp.kind == "ring" then
		return math.pi * ((fp.outer :: number) ^ 2 - (fp.inner :: number) ^ 2)
	elseif fp.kind == "fan" then
		return math.pi * (fp.radius :: number) ^ 2 * (fp.angle :: number) / 360
	elseif fp.kind == "path" then
		local points = fp.points :: { Vector3 }
		local length = 0
		for i = 1, #points - 1 do
			length += flat(points[i + 1] - points[i]).Magnitude
		end
		return length * (fp.width :: number) + math.pi * ((fp.width :: number) * 0.5) ^ 2
	elseif fp.kind == "multi" then
		local total = 0
		for _, part in fp.parts or {} do
			total += Tokens.Area(part)
		end
		return total
	end
	return 0
end

-- Plain-table copy with every Vector3 kept, for remotes and logs.
function Tokens.Describe(fp: Footprint): { [string]: any }
	local out: { [string]: any } = {}
	for key, value in fp :: any do
		if key == "parts" then
			local parts = {}
			for i, part in value do
				parts[i] = Tokens.Describe(part)
			end
			out.parts = parts
		elseif key == "points" then
			out.points = table.clone(value)
		else
			out[key] = value
		end
	end
	return out
end

return table.freeze(Tokens)
