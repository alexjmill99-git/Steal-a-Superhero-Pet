-- Server footprint placement and queries for migrated casts. The footprint is resolved once at
-- acceptance and published in CastAccepted.abilityKit, so the drawn front and this query share one shape on
-- the first damaging frame (law 10). Every eligible enemy whose query hull overlaps it is hit: no cap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Tokens = require(ReplicatedStorage.Shared.Pets.FootprintTokens)
local Targeting = require(ReplicatedStorage.Shared.BatTargeting)
local Geometry = require(script.Parent.Parent.BatCombatGeometry)

local Footprints = {}
local UP = Vector3.yAxis

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Lanes stop at the first wall along their centreline at the slab lift, as the legacy lanes do.
local function clip(fp, params)
	if fp.kind == "multi" then
		for _, part in fp.parts do
			clip(part, params)
		end
	elseif fp.kind == "lane" then
		local start = fp.origin + UP * Tokens.SLAB_LIFT
		local wall = Workspace:Raycast(start, fp.direction * fp.length, params)
		if wall then
			fp.clippedFrom = fp.length
			fp.length = math.max(0.5, wall.Distance)
		end
	end
	return fp
end

-- Extend only caster-local reach before clipping. Paths and target splashes
-- already use the extended aim point. Never widen lanes or change the kit.
local function extend(fp, spec, extra)
	if fp.kind == "multi" then
		for i, part in fp.parts do
			extend(part, spec.parts[i], extra)
		end
	elseif not spec.anchor or spec.anchor == "caster" then
		if fp.kind == "lane" then
			fp.length += extra
		elseif fp.kind == "fan" or fp.kind == "disc" then
			fp.radius += extra
		elseif fp.kind == "ring" then
			fp.outer += extra
		end
	end
end

function Footprints.Place(spec, anchors, direction, route, params, reachBonus)
	local fp = Tokens.Place(spec, anchors, direction, route)
	if reachBonus and reachBonus > 0 then
		extend(fp, spec, reachBonus)
	end
	return clip(fp, params)
end

-- The floor point a target-anchored shape lands on. With a target in reach it is the target's hull
-- centre; a blind cast unfolds `blind` studs ahead. The point is pulled back to any wall between the
-- caster and it, so a disc never lands behind cover.
function Footprints.AimPoint(casterFloor, direction, target, reach, blind, params)
	local desired
	if target then
		local offset = flat(target.hull.Position - casterFloor)
		desired = if offset.Magnitude <= reach then casterFloor + offset else casterFloor + offset.Unit * reach
	else
		desired = casterFloor + direction * blind
	end
	local start = casterFloor + UP * Tokens.SLAB_LIFT
	local span = flat(desired - casterFloor)
	if span.Magnitude > 0.05 then
		local wall = Workspace:Raycast(start, span, params)
		if wall then
			desired = casterFloor + span.Unit * math.max(0, wall.Distance - 0.5)
		end
	end
	return Geometry.Floor(desired + UP * 3, params)
end

-- Enemies hit by one placed footprint part, nearest first. Line of sight runs from the footprint's
-- nearest spine point at the slab lift to the hull's nearest point or centre.
function Footprints.Query(fp, candidates, params)
	local hits = {}
	for _, enemy in candidates do
		local hull = enemy.hull
		if Tokens.OverlapsBox(fp, hull.CFrame, hull.Size) then
			local source = Tokens.SourceFor(fp, hull.Position)
			local nearest = Targeting.NearestPoint(hull.CFrame, hull.Size, source)
			if Geometry.Visible(source, nearest, params) or Geometry.Visible(source, hull.Position, params) then
				table.insert(hits, { enemy = enemy, point = nearest, distance = flat(nearest - fp.origin).Magnitude })
			end
		end
	end
	table.sort(hits, function(a, b)
		if math.abs(a.distance - b.distance) < 1e-6 then
			return a.enemy.id < b.enemy.id
		end
		return a.distance < b.distance
	end)
	return hits
end

-- Horizontal unit direction a Push sends this enemy: along the lane or route, radially elsewhere.
function Footprints.PushDirection(fp, position)
	if fp.kind == "lane" then
		return fp.direction
	elseif fp.kind == "path" then
		local points = fp.points
		local best, bestDir = math.huge, fp.direction
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local ab = flat(b - a)
			if ab.Magnitude > 1e-4 then
				local t = math.clamp(flat(position - a):Dot(ab) / ab:Dot(ab), 0, 1)
				local d = flat(position - (a + (b - a) * t)).Magnitude
				if d < best then
					best, bestDir = d, ab.Unit
				end
			end
		end
		return bestDir
	end
	local radial = flat(position - fp.origin)
	return if radial.Magnitude > 0.05 then radial.Unit else fp.direction
end

-- The point a Pull draws enemies toward: the shape's centre (the vertex for a fan, the near end for a lane).
function Footprints.PullPoint(fp)
	if fp.kind == "path" then
		return fp.points[#fp.points]
	end
	return fp.origin
end

return Footprints
