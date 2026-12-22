--!nonstrict
-- L16 Foilwing: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L16.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 4   four FB.Bolt forks, one per wing root, stepping round in order (left fore, right fore, right hind, left
--           hind), one root every 0.35 s. Each fork sits a little out along its wing and is turned on screen to
--           point outward along that wing (the bake runs left to right)
--   row 1   the scorch print flashes with each fork; row 8, the light, pulses with them
--   row 5   CU.ThinFilm between the fore and hind wing on each side, held still and laid along the wings, played
--           white (baked in its three band colours)
--   row 6   the spark bead runs a figure eight round the four wing hinges in 2.4 s
--   row 7   the static sits on the abdomen tip
-- Tier II has no beat. The shroud rows (9, 10) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local REF_H = 5.194
local STEP = 0.35
-- Wing tips on the reference rig (pivot space, right side; the left mirrors), from the skin's vertices.
local FORE_TIP = Vector3.new(4.9, 4.2, 2.4)
local HIND_TIP = Vector3.new(4.9, 2.6, 2.7)
local OUT = 0.32 -- each fork's centre sits this far out along its wing

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local k = ctx.H / REF_H
	d.k = k
	d.roots = {}
	-- Stepping order round the body.
	for _, spec in { { "WingL", -1, FORE_TIP }, { "WingR", 1, FORE_TIP }, { "HindWingR", 1, HIND_TIP }, { "HindWingL", -1, HIND_TIP } } do
		local b = bone(ctx, spec[1])
		if b then
			local rest = Kit.rest(ctx, b)
			local tip = Vector3.new(spec[2] * spec[3].X, spec[3].Y, spec[3].Z) * k
			local wing = tip - rest
			local at = Kit.boneAttachment(ctx, b, "AuraFork", wing * OUT)
			table.insert(d.roots, { at = at, wing = wing, side = spec[2], bone = b })
		end
	end
	if #d.roots > 0 then
		local sites = {}
		for _, r in d.roots do
			table.insert(sites, r.at)
		end
		ctx.sites[4] = sites
	end
	-- Row 5: between fore and hind wing on each side, a third of the way out.
	local films = {}
	d.films = {}
	for _, pair in { { "WingL", "HindWingL", -1 }, { "WingR", "HindWingR", 1 } } do
		local a, b = bone(ctx, pair[1]), bone(ctx, pair[2])
		if a and b then
			local mid = (Kit.rest(ctx, a) + Kit.rest(ctx, b)) * 0.5
			local tip = (Vector3.new(pair[3] * FORE_TIP.X, FORE_TIP.Y, FORE_TIP.Z) + Vector3.new(pair[3] * HIND_TIP.X, HIND_TIP.Y, HIND_TIP.Z)) * 0.5 * k
			local at = Kit.boneAttachment(ctx, a, "AuraFilm", mid + (tip - mid) * 0.38 - Kit.rest(ctx, a))
			table.insert(films, at)
			table.insert(d.films, { at = at, wing = tip - mid })
		end
	end
	if #films > 0 then
		ctx.sites[5] = films
	end
	-- Row 7: the abdomen tip.
	local tipBone = bone(ctx, "AbdomenTip")
	if tipBone then
		ctx.sites[7] = { ctx.attachment(tipBone, "AuraStatic", Vector3.zero) }
	end
	-- Row 6: the figure-eight centre, between the four hinges (a bone, so the mover can ride under it).
	local body = bone(ctx, "Body")
	if body and #d.roots == 4 then
		local c = Vector3.zero
		for _, r in d.roots do
			c += Kit.rest(ctx, r.bone)
		end
		c /= 4
		ctx.sites[6] = { body }
		d.eightOffset = c - Kit.rest(ctx, body)
	end
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 4: the forks, driven here.
	d.forks = {}
	for i, item in ctx.items(4) do
		item.rate = 0
		item.mover = "MV.Lock"
		item.root = d.roots[(i - 1) % math.max(1, #d.roots) + 1]
		item.instance.Rotation = NumberRange.new(0)
		item.instance.RotSpeed = NumberRange.new(0)
		table.insert(d.forks, item)
	end
	-- Row 5: the films, baked in colour.
	for i, item in ctx.items(5) do
		local e = item.instance
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.Speed = NumberRange.new(0)
		e.Acceleration = Vector3.zero
		e.LightEmission = 0.6
		e.RotSpeed = NumberRange.new(0)
		item.film = d.films[(i - 1) % math.max(1, #d.films) + 1]
	end
	d.filmItems = ctx.items(5)
	-- Row 6: the bead's figure eight spans the hinges.
	if not ctx.movers["L16.Eight"] then
		local eight = ctx.movers["MV.Figure8"]
		ctx.movers["L16.Eight"] = function(s, t)
			local cf = eight(s, t)
			return CFrame.new(cf.Position + (s.centre or Vector3.zero)), 1, 1
		end
	end
	for _, item in ctx.items(6) do
		if d.eightOffset and item.state then
			item.state.radius = 1.05 * d.k
			item.state.centre = d.eightOffset
			item.mover = "L16.Eight"
		end
	end
	d.bead = ctx.items(6)
	d.ground = ctx.items(1)
	d.light = ctx.items(8)
end

-- Screen angle (degrees, clockwise) of a world direction at a world point; nil without a camera.
local function screenAngle(point, dir)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local a = cam:WorldToViewportPoint(point)
	local b = cam:WorldToViewportPoint(point + dir)
	local dx, dy = b.X - a.X, b.Y - a.Y
	if dx * dx + dy * dy < 1e-4 then
		return nil
	end
	return math.deg(math.atan2(dy, dx))
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local pivot = Kit.frame(ctx)
	-- Row 4: one root per step, in order.
	if not d.nextFork then
		d.nextFork, d.forkIndex = now + 0.2, 0
	end
	local flash = 0
	if now >= d.nextFork then
		d.nextFork = now + STEP
		d.forkIndex = d.forkIndex % math.max(1, #d.forks) + 1
		d.lastFork = now
		local item = d.forks[d.forkIndex]
		if item and item.instance and item.instance.Parent and f.visible ~= false and not f.penHeld then
			local root = item.root
			if root then
				local angle = screenAngle(root.at.WorldPosition, pivot:VectorToWorldSpace(root.wing))
				if angle then
					item.instance.Rotation = NumberRange.new(angle)
				end
			end
			Kit.emit(ctx, item.instance, 1)
		end
	end
	if d.lastFork then
		flash = math.max(0, 1 - (now - d.lastFork) / 0.25)
	end
	-- Rows 1 and 8: flash and pulse with the forks.
	for _, item in d.ground do
		item.beatBright = 1 + 0.35 * flash
	end
	for _, item in d.light do
		item.beatBright = 0.75 + 0.6 * flash
	end
	-- Row 5: lay each film along its wings on screen.
	for _, item in d.filmItems do
		local film = item.film
		if film and item.instance then
			local angle = screenAngle(film.at.WorldPosition, pivot:VectorToWorldSpace(film.wing))
			if angle then
				local want = math.floor(angle + 0.5)
				if item.filmAngle ~= want then
					item.filmAngle = want
					item.instance.Rotation = NumberRange.new(want)
				end
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
