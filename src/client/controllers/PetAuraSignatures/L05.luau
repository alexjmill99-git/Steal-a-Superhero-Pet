--!nonstrict
-- L05 Duskfang: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L05.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the echo ripple fires on the throat bell's clock, one ripple every 1.8 s (x1.3 for a large pet)
--   row 2   dark mist falls from the middle of each wing membrane
--   row 4   main mist falls from four points on the membranes (inner and outer on each wing)
--   row 5   six slow drips, one at each of the three finger-ray tips on each wing, falling straight down
--   row 6   three bats on their own orbits round the body (1.0R / 1.15R / 1.3R, 4 / 5 / 6.5 s, tilted 10 / 25 /
--           40 degrees), facing along their path, wings flapping by scaling X, a main shell on the wing edges
--   row 7   the drain: orange motes appear on a 1.5R sphere and slow as they come home to the chest
-- Tier II has no beat. The shroud rows (9, 10) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local BELL = 1.8 -- seconds between throat-bell echoes, before the large-pet slow-down
local FLAP = 0.32 -- seconds per wingbeat
local ORBITS = {
	{ radius = 1.0, period = 4, tilt = 10 },
	{ radius = 1.15, period = 5, tilt = 25 },
	{ radius = 1.3, period = 6.5, tilt = 40 },
}

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function carrier(ctx, name: string, centre: Vector3, size: Vector3)
	local skin = ctx.model.PrimaryPart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = false
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.CFrame = ctx.model:GetPivot() * CFrame.new(centre)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = p, skin
	weld.Parent = p
	p.Parent = ctx.folder
	return p
end

-- An attachment on a bone at a pivot-space point (so it follows the wing as it flaps).
local function at(ctx, b, name, p: Vector3)
	return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b))
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W = ctx.H, ctx.W
	local lo, hi = Kit.bounds(ctx)
	d.centre = (lo + hi) * 0.5
	local half = W * 0.5
	local inner, outer, centre, tips = {}, {}, {}, {}
	for _, s in { "L", "R" } do
		local side = if s == "L" then -1 else 1
		local wing, wrist = bone(ctx, "Wing" .. s), bone(ctx, "Wrist" .. s)
		if wing and wrist then
			local w0, w1 = Kit.rest(ctx, wing), Kit.rest(ctx, wrist)
			-- The membrane hangs below the arm: inner panel between shoulder and wrist, outer panel past the wrist.
			table.insert(centre, at(ctx, wing, "AuraMembrane", Vector3.new((w0.X + w1.X) * 0.5, w1.Y - 0.12 * H, w1.Z * 0.6)))
			table.insert(inner, at(ctx, wing, "AuraMembraneIn", Vector3.new(w0.X + (w1.X - w0.X) * 0.45, w1.Y - 0.16 * H, w1.Z * 0.5)))
			table.insert(outer, at(ctx, wrist, "AuraMembraneOut", Vector3.new(side * half * 0.78, w1.Y - 0.14 * H, w1.Z + 0.05)))
			-- Three finger-ray tips on the trailing edge: near the tip, mid edge, and the inner edge.
			for k, spec in { { 0.97, 0.02 }, { 0.82, -0.2 }, { 0.62, -0.32 } } do
				table.insert(tips, at(ctx, wrist, "AuraFingerTip" .. k, Vector3.new(side * half * spec[1], w1.Y + spec[2] * H, w1.Z + 0.1)))
			end
		end
	end
	if #centre > 0 then
		ctx.sites[2] = centre
		ctx.sites[4] = { inner[1], outer[1], inner[2] or inner[1], outer[2] or outer[1] }
		ctx.sites[5] = tips
	end
	-- Row 7: a sphere of 1.5R round the chest; motes spawn on its surface.
	local body = bone(ctx, "Body")
	local chest = if body then Kit.rest(ctx, body) + Vector3.new(0, 0.12 * H, -0.08 * ctx.L) else d.centre
	d.chest = chest
	local r = 1.5 * ctx.R
	d.sphere = carrier(ctx, "AuraCarrierDrain", chest, Vector3.one * (2 * r))
	ctx.sites[7] = { d.sphere }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	d.slow = if math.max(ctx.L, ctx.W) > 9 then 1.3 else 1

	-- Row 1: no steady rate; one ripple per bell echo.
	d.ripples = {}
	for _, item in ctx.items(1) do
		item.rate = 0
		table.insert(d.ripples, item)
	end
	d.nextBell = nil

	-- Row 5: slow drips, straight down.
	for _, item in ctx.items(5) do
		local e = item.instance
		e.Speed = NumberRange.new(0.02 * H, 0.05 * H)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.new(0, -0.18 * H, 0)
		e.Rotation = NumberRange.new(0)
		e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	end

	-- Row 6: the three bats fly their own orbits.
	d.bats = {}
	for i, item in ctx.items(6) do
		local o = ORBITS[i] or ORBITS[#ORBITS]
		local state = Kit.absolute(ctx, item)
		table.insert(d.bats, {
			item = item,
			state = state,
			radius = o.radius * R,
			period = o.period * d.slow,
			tilt = math.rad(o.tilt),
			phase = (i - 1) * 2.1,
		})
	end
	d.batEntry = ctx.mesh("MK.Bat")
	-- The bats keep under the sheet's height cap themselves (the framework caps the part, not its edge shell).
	local entry = require(game:GetService("ReplicatedStorage").Shared.Pets.PetAuraCatalog).get(ctx.id)
	d.cap = (entry and entry.heightCapH or 1.25) * H - 0.12 * H

	-- Row 7: motes spawn on the sphere and slow as they come home (MV.Stall).
	for _, item in ctx.items(7) do
		local e = item.instance
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		e.Speed = NumberRange.new(1.45 * R)
		e.Drag = 1
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.zero
		e.LightEmission = 1
	end
end

-- The bat's main-colour wing-edge shell, once its mesh has loaded.
local function dressBat(ctx, bat)
	local part = bat.item.instance
	bat.dressed = true
	local entry = ctx.data.batEntry
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh("BatOutline", entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = "Aura06_BatEdges"
		o.Color = ctx.palette.main
		o.Material = Enum.Material.Neon
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Massless = true
		o.Parent = ctx.folder
		bat.edges = o
	end)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pivot = ctx.model:GetPivot()

	-- Row 1: the throat bell rings every 1.8 s; each ring sends one echo ripple across the floor.
	local every = BELL * (d.slow or 1)
	if not d.nextBell then
		d.nextBell = now + every * 0.5
	end
	if now >= d.nextBell then
		d.nextBell = now + every
		if f.visible ~= false and not f.penHeld then
			for _, item in d.ripples or {} do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end

	-- Row 6: the bats.
	local entry = d.batEntry
	local centre = pivot:PointToWorldSpace(d.centre)
	for _, bat in d.bats or {} do
		local part = bat.item.instance
		if part and not bat.dressed then
			dressBat(ctx, bat)
		end
		local a = bat.phase + now * math.pi * 2 / bat.period
		local tilt = CFrame.Angles(bat.tilt, 0, 0)
		local frame = pivot.Rotation * tilt
		local offset = Vector3.new(math.cos(a), 0, math.sin(a)) * bat.radius
		local ahead = Vector3.new(-math.sin(a), 0, math.cos(a))
		local pos = centre + frame:VectorToWorldSpace(offset)
		local floorY = f.groundY or pivot.Position.Y
		if pos.Y > floorY + d.cap then
			pos = Vector3.new(pos.X, floorY + d.cap, pos.Z)
		end
		local look = frame:VectorToWorldSpace(ahead)
		local up = frame:VectorToWorldSpace(Vector3.yAxis)
		bat.state.place = CFrame.lookAt(pos, pos + look, up)
		bat.state.k, bat.state.a = 1, 1
		if part and entry then
			-- Wingbeat: the span closes to 40% and opens again.
			local beat = 0.4 + 0.6 * math.abs(math.cos((now + bat.phase) * math.pi / FLAP))
			local base = entry.nativeSize * (0.16 * H)
			part.Size = Vector3.new(base.X * beat, base.Y, base.Z)
			if bat.edges and entry.outlineNativeSize then
				local ob = entry.outlineNativeSize * (0.16 * H)
				bat.edges.Size = Vector3.new(ob.X * beat, ob.Y, ob.Z)
				bat.edges.CFrame = bat.state.place * CFrame.new((entry.outlineOffset or Vector3.zero) * (0.16 * H))
				bat.edges.Transparency = if part.Transparency > 0.25 then 1 else part.Transparency
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
