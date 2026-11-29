--!strict
-- One geometry definition for enemy ground warnings and server containment.
-- Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md
--
-- A move's `parts` list holds one entry per painted shape:
--   kind    "lane" | "disc" | "ring"
--   anchor  "caster" (locked floor origin at the caster's feet) or "target" (target ground point at lock)
--   width, length        lane width and forward reach (studs)
--   start                lane section start along the aim (default 0), so a section spans start..start+length
--   radius               disc radius
--   inner, outer         ring radii; only the band inner..outer hits
--   side, forward        lateral (+ right of aim) and forward offsets of the shape's anchor point
--   beat                 seconds after the cast's first impact (default 0)
-- `Resolve` turns a move plus the lock snapshot into world footprints; `Contains` tests one.

local Shapes = {}

Shapes.VERTICAL_TOLERANCE = 5 -- studs, build/phases/11 cast contract item 2

export type Part = {
	kind: string,
	anchor: string?,
	width: number?,
	length: number?,
	start: number?,
	radius: number?,
	inner: number?,
	outer: number?,
	side: number?,
	forward: number?,
	beat: number?,
}

export type Footprint = {
	kind: string,
	index: number,
	origin: Vector3, -- lane: start of the section on the floor; disc/ring: centre
	direction: Vector3, -- horizontal unit aim
	width: number?,
	length: number?,
	radius: number?,
	inner: number?,
	outer: number?,
	beat: number,
}

local function horizontal(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Shapes.Right(direction: Vector3): Vector3
	-- Right-hand perpendicular of a horizontal aim (Roblox +X when aiming −Z).
	return Vector3.new(-direction.Z, 0, direction.X)
end

-- casterFloor: locked floor point under the caster. targetFloor: locked target ground point.
function Shapes.Resolve(parts: { Part }, casterFloor: Vector3, targetFloor: Vector3, direction: Vector3): { Footprint }
	local aim = horizontal(direction)
	aim = if aim.Magnitude > 1e-4 then aim.Unit else Vector3.new(0, 0, -1)
	local right = Shapes.Right(aim)
	local out = {}
	for index, part in parts do
		local base = if part.anchor == "target" then targetFloor else casterFloor
		local origin = base + right * (part.side or 0) + aim * (part.forward or 0)
		if part.kind == "lane" then
			origin += aim * (part.start or 0)
		end
		table.insert(out, {
			kind = part.kind,
			index = index,
			origin = origin,
			direction = aim,
			width = part.width,
			length = part.length,
			radius = part.radius,
			inner = part.inner,
			outer = part.outer,
			beat = part.beat or 0,
		})
	end
	return out
end

function Shapes.Contains(footprint: Footprint, position: Vector3): boolean
	local offset = position - footprint.origin
	if math.abs(offset.Y) > Shapes.VERTICAL_TOLERANCE then
		return false
	end
	local flat = horizontal(offset)
	if footprint.kind == "disc" then
		return flat.Magnitude <= (footprint.radius or 0)
	elseif footprint.kind == "ring" then
		local d = flat.Magnitude
		return d >= (footprint.inner or 0) and d <= (footprint.outer or 0)
	end
	local along = flat:Dot(footprint.direction)
	local sideways = flat:Dot(Shapes.Right(footprint.direction))
	return along >= 0 and along <= (footprint.length or 0) and math.abs(sideways) <= (footprint.width or 0) * 0.5
end

-- Farthest horizontal reach of the whole compound shape from the caster floor point,
-- used to keep the footprint on usable floor before committing.
function Shapes.Samples(footprint: Footprint): { Vector3 }
	local points = {}
	local o, d = footprint.origin, footprint.direction
	local r = Shapes.Right(d)
	if footprint.kind == "lane" then
		local w, l = (footprint.width or 0) * 0.5, footprint.length or 0
		for _, t in { 0, 0.5, 1 } do
			table.insert(points, o + d * (l * t) + r * w)
			table.insert(points, o + d * (l * t) - r * w)
		end
	else
		local radius = footprint.outer or footprint.radius or 0
		table.insert(points, o)
		for i = 0, 7 do
			local a = i * math.pi / 4
			table.insert(points, o + (d * math.cos(a) + r * math.sin(a)) * radius)
		end
	end
	return points
end

-- Beats in order with their footprints, for the scheduler and the client.
function Shapes.Beats(footprints: { Footprint }): { number }
	local seen, beats = {}, {}
	for _, f in footprints do
		if not seen[f.beat] then
			seen[f.beat] = true
			table.insert(beats, f.beat)
		end
	end
	table.sort(beats)
	return beats
end

return Shapes
