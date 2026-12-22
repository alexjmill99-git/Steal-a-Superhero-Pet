--!nonstrict
-- S37 Atlasback: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S37.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the plinth print, the under smoke, the horn dust, the print dust and the shroud. This
-- module places what they cannot:
--   row 7   the vault: six AK.ArchRib (gun, a steel chamfer shell) rise from the wing cases and meet under a keystone
--           at 1.7H. Two ribs (left and right) stand on arrival; one more joins every 3 s of standing still, up to
--           six. Each new rib builds up from its foot over 0.6 s. They flex 2 degrees as the slab presses down.
--           Moving: the vault folds to the two side ribs and everything above rides 0.4H lower
--   row 8   the keystone (steel) seats on the rib sockets
--   row 9   the load: an AK.Paver slab in ink resting on the keystone, its six faces showing CU.StarrySlab (slow
--           drifting stars), bobbing 0.04H over 6 s, pressing down; star motes (core) sift from its underside, 6 /s
--   row 3, 13  the bloom and the light sit under the vault
--   row 4   dust sifts down from the high part of each standing rib, 30 /s shared
--   row 5   a main glow at each standing rib's foot (stress points), brightening with the load
--   row 10  sparkles where the ribs meet the keystone
--   row 11  the sparkle orbit circles under the slab
-- Beat (10 s): the slab sinks 0.2H and the rib feet glow (1 s); six buttresses (AK.ArchRib, 0.8H) snap out one after
-- another from the floor to the rib feet, each taking weight, and the slab lifts back with the ring-out (1.6 s); dust
-- falls from above and the ribs settle as the buttresses fade (1.5 s). Reduced Effects holds the peak with all six
-- buttresses out. Every piece is placed in the pet's frame each frame: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = {}

local TOP = 1.7 -- H: the rib sockets
local LOWER = 0.4 -- H: moving
local SINK = 0.2 -- H: beat anticipation
local BOB = 0.04 -- H
local BOB_PERIOD = 6
local ADD_EVERY = 3
local BUILD = 0.6
local THICK = 0.1 -- H: rib section
local BUTTRESS = 0.8 -- H
-- Build order: the two side ribs first, then the front pair, then the back pair.
local ANGLES = { 0, 180, 60, 240, 120, 300 }
local FOOT = Vector3.new(0.4009, -0.48829, 0)
local SPAN = 0.9009 -- native foot-to-socket, both axes
local FACES = {
	Enum.NormalId.Top,
	Enum.NormalId.Bottom,
	Enum.NormalId.Front,
	Enum.NormalId.Back,
	Enum.NormalId.Left,
	Enum.NormalId.Right,
}

local function surfaceCard(ctx, part, texture)
	local guis = {}
	for _, face in FACES do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Aura09_StarrySlab" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0
		gui.Brightness = 1.2
		gui.MaxDistance = Kit.MAX_DISTANCE
		gui.ResetOnSpawn = false
		gui.Adornee = part
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = texture or ""
		img.ScaleType = Enum.ScaleType.Stretch
		img.Parent = gui
		gui.Parent = ctx.folder
		table.insert(guis, { gui = gui, img = img })
	end
	return guis
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz = cx, cz
	-- Rib feet on the wing cases: an ellipse over the shell's shoulders.
	d.ribs = {}
	local feet, high = {}, {}
	for j, deg in ANGLES do
		local a = math.rad(deg)
		local u = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = Vector3.new(cx + u.X * 0.44 * (hi.X - lo.X), 0.5 * H, cz + u.Z * 0.4 * (hi.Z - lo.Z))
		d.ribs[j] = { u = u, foot = foot }
		feet[j] = Kit.pivotAttachment(ctx, "AuraRibFoot", foot)
		high[j] = Kit.pivotAttachment(ctx, "AuraRibHigh", foot)
		d.ribs[j].footAt, d.ribs[j].highAt = feet[j], high[j]
	end
	ctx.sites[5] = feet
	ctx.sites[4] = high
	d.under = Kit.pivotAttachment(ctx, "AuraUnderVault", Vector3.new(cx, 1.2 * H, cz))
	ctx.sites[3] = { d.under }
	ctx.sites[13] = { d.under }
	d.joints = {
		Kit.pivotAttachment(ctx, "AuraJointL", Vector3.new(cx - 0.12 * H, TOP * H, cz)),
		Kit.pivotAttachment(ctx, "AuraJointR", Vector3.new(cx + 0.12 * H, TOP * H, cz)),
	}
	ctx.sites[10] = d.joints
	d.underSlab = Kit.pivotAttachment(ctx, "AuraUnderSlab", Vector3.new(cx, (TOP + 0.1) * H, cz))
	ctx.sites[11] = { d.underSlab }
	d.slabAt = Kit.pivotAttachment(ctx, "AuraSlab", Vector3.new(cx, (TOP + 0.25) * H, cz))
	d.bornAt = os.clock()
	d.standing = 0
end

local function shell(ctx, item, name, colour)
	local entry = ctx.mesh("AK.ArchRib")
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh(name, entry.outlineMeshId, function(o)
		if not (item.instance and item.instance.Parent) then
			o:Destroy()
			return
		end
		o.Name = "Aura07_RibChamfer"
		o.Color = colour
		o.Material = Enum.Material.SmoothPlastic
		o.Transparency = 1
		o.Anchored, o.Massless = true, true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Parent = ctx.folder
		item.shell = o
	end)
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local P = ctx.palette
	-- Row 7: the six vault ribs.
	d.ribItems = ctx.items(7)
	for j, item in d.ribItems do
		Kit.absolute(ctx, item)
		item.state.k, item.state.a = 1, 0
		item.rib = d.ribs[j]
		item.grow = 0
		shell(ctx, item, "ArchRibOutline", P.steel)
	end
	-- Row 8: the keystone.
	d.key = ctx.items(8)[1]
	if d.key then
		Kit.absolute(ctx, d.key)
	end
	-- Row 9: the slab and its starry faces.
	d.slab = ctx.items(9)[1]
	if d.slab then
		Kit.absolute(ctx, d.slab)
	end
	d.faces = nil
	d.starTex = ctx.texture("CU.StarrySlab")
	local motes, op = ctx.emitter(9, "FB.Sparkle", d.slabAt)
	motes.Name = "Aura09_SlabStars"
	motes.Texture = ctx.texture("FB.Sparkle")
	motes.Color = ColorSequence.new(P.core)
	motes.EmissionDirection = Enum.NormalId.Bottom
	motes.Speed = NumberRange.new(0.15 * H, 0.3 * H)
	motes.Acceleration = Vector3.new(0, -0.2 * H, 0)
	motes.Size = NumberSequence.new(0.05 * H)
	motes.SpreadAngle = Vector2.new(25, 25)
	d.motes = ctx.register(
		9,
		"emitter",
		motes,
		{ rate = 6, opacity = op, mover = "MV.Lock", state = ctx.state(ctx.layers[9], 1, 1) }
	)
	-- Rows 4, 5: one emitter per rib, shown only while its rib stands.
	d.dust = ctx.items(4)
	d.glows = ctx.items(5)
	for _, item in d.dust do
		item.baseOpacity = item.opacity
	end
	for _, item in d.glows do
		item.baseOpacity = item.opacity
	end
	-- Row 12: the print dust bursts on the beat (its steady rate stays).
	d.printDust = ctx.items(12)[1]
	-- Beat: six buttresses, built on demand.
	d.buttresses = {}
	local entry = ctx.mesh("AK.ArchRib")
	if entry then
		for j = 1, 6 do
			ctx.withMesh("ArchRib", entry.meshId, function(m)
				m.Name = "Aura07_Buttress"
				m.Color = P.gun
				m.Material = Enum.Material.SmoothPlastic
				m.Transparency = 1
				m.Anchored = true
				m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
				m.Massless = true
				m.Parent = ctx.folder
				d.buttresses[j] = m
			end)
		end
	end
	d.buttressAt = {}
end

-- The rib's world CFrame and size: foot at `foot` (pivot space), socket at the axis at height `top`.
local function ribPlace(pivot, rib, cx, cz, top, grow, flex, thick)
	local foot = rib.foot
	local reach = Vector3.new(foot.X - cx, 0, foot.Z - cz).Magnitude - 1.3 * thick -- the socket meets the keystone's side
	local rise = math.max(0.1, top - foot.Y)
	local kx, ky = math.max(0.05, reach * grow) / SPAN, math.max(0.05, rise * grow) / SPAN
	local X = pivot:VectorToWorldSpace(rib.u)
	local Y = pivot.UpVector
	local base = CFrame.fromMatrix(pivot:PointToWorldSpace(foot), X, Y) * CFrame.Angles(0, 0, math.rad(flex))
	local centre = base * CFrame.new(-FOOT.X * kx, -FOOT.Y * ky, 0)
	return centre, Vector3.new(kx, 0.97658 * ky, thick), kx, ky
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.dusted = nil, nil, nil
		for _, item in d.glows or {} do
			item.beatBright = nil
		end
		return
	end
	d.stage, d.p = i, p
	if i == 1 then
		for _, item in d.glows do
			item.beatBright = 1 + 2 * p
		end
	elseif i == 2 then
		for _, item in d.glows do
			item.beatBright = 3 - p
		end
	elseif i == 3 then
		for _, item in d.glows do
			item.beatBright = nil
		end
		if not d.dusted and not f.quiet then
			d.dusted = true
			for _, item in d.dust do
				if item.instance and item.opacity > 0 then
					Kit.emit(ctx, item.instance, if f.reduced then 2 else 5)
				end
			end
			if d.printDust and d.printDust.instance then
				Kit.emit(ctx, d.printDust.instance, if f.reduced then 3 else 8)
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.ribItems then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local H, R = ctx.H, ctx.R
	local pivot = ctx.model:GetPivot()
	local P = ctx.palette
	-- How many ribs stand: two on arrival (built one at a time), one more every 3 s still, two while moving.
	local age = now - (d.started or now)
	d.started = d.started or now
	if f.moving then
		d.stillSince = nil
	else
		d.stillSince = d.stillSince or now
	end
	local want
	if f.moving then
		want = 2
	else
		want = math.min(6, 2 + math.floor((now - d.stillSince) / ADD_EVERY))
	end
	-- The moving fold and the slab's lowered ride ease over 0.5 s.
	d.lowK = d.lowK or 0
	d.lowK += ((if f.moving then 1 else 0) - d.lowK) * math.min(1, dt * 6)
	-- Load: the beat sinks then lifts the slab; the bob presses down.
	local sink = 0
	if d.stage == 1 then
		sink = SINK * Kit.smooth(d.p)
	elseif d.stage == 2 then
		-- The slab lifts back as the last buttresses land.
		sink = if f.reduced then 0 else SINK * (1 - Kit.smooth(math.max(0, ((d.p or 0) - 0.6) / 0.4)))
	end
	local bob = (0.5 - 0.5 * math.cos(now * math.pi * 2 / BOB_PERIOD)) * BOB -- 0..BOB, down is positive
	local press = bob / BOB
	local top = (TOP - LOWER * d.lowK - sink - bob) * H
	-- Row 7: ribs.
	local standing = 0
	for j, item in d.ribItems do
		local inst = item.instance
		local rib = item.rib
		local wantIt = j <= want
		-- Entrance: the first two build one after another.
		if age < 0.4 + (j - 1) * BUILD and j <= 2 then
			wantIt = false
		end
		item.grow = math.clamp(item.grow + (if wantIt then 1 else -1.6) * dt / BUILD, 0, 1)
		local g = Kit.smooth(item.grow)
		if g > 0.02 then
			standing += 1
		end
		local flex = -2 * (press + (if d.stage == 1 then d.p else 0)) * 0.5
		local cf, size, kx, ky = ribPlace(pivot, rib, d.cx, d.cz, top, g, flex, THICK * H)
		if inst then
			if not item.styled then
				item.styled = true
				inst.Color = P.gun
				inst.Material = Enum.Material.SmoothPlastic
			end
			if (inst.Size - size).Magnitude > 0.01 then
				inst.Size = size
			end
			item.state.place = cf
			item.state.a = if g > 0.02 then math.min(1, g * 3) else 0
			if item.shell then
				local entry = ctx.mesh("AK.ArchRib")
				local kz = THICK * H / 0.1982
				local ks = Vector3.new(kx, ky, kz)
				local want = entry.outlineNativeSize * ks
				if (item.shell.Size - want).Magnitude > 0.01 then
					item.shell.Size = want
				end
				item.shell.CFrame = cf * CFrame.new(entry.outlineOffset * ks)
				item.shell.Transparency = if item.state.a > 0 and f.visible ~= false
					then 1 - 0.85 * item.state.a * (f.strength or 1)
					else 1
			end
		end
		-- Rows 4 and 5 follow their rib.
		local footW = pivot:PointToWorldSpace(rib.foot)
		rib.footAt.WorldPosition = footW
		rib.highAt.WorldPosition = cf * Vector3.new(-0.25 * kx, 0.25 * ky, 0)
		local glow, dust = d.glows[j], d.dust[j]
		if glow then
			glow.opacity = glow.baseOpacity * g * (0.7 + 0.3 * press)
		end
		if dust then
			dust.opacity = dust.baseOpacity * g
		end
	end
	-- Row 8: the keystone seats on the sockets.
	local axis = Vector3.new(d.cx, top, d.cz)
	local keyH = 0.25 * H
	if d.key and d.key.instance then
		if not d.key.styled then
			d.key.styled = true
			d.key.instance.Color = P.steel
			d.key.instance.Material = Enum.Material.Slate
		end
		-- Keystone pivot is its bottom centre (native y -0.4 of 0.8): centre sits 0.5 of its height up.
		d.key.state.place = pivot * CFrame.new(axis + Vector3.new(0, keyH * 0.5 - 0.02 * H, 0))
		d.key.state.a = if standing >= 2 then 1 else 0
	end
	-- Row 9: the slab rests on the keystone.
	local slabY = top + keyH - 0.02 * H
	if d.slab and d.slab.instance then
		local inst = d.slab.instance
		if not d.slab.styled then
			d.slab.styled = true
			inst.Color = P.ink
			inst.Material = Enum.Material.SmoothPlastic
			d.faces = surfaceCard(ctx, inst, d.starTex)
		end
		local thick = inst.Size.Y
		d.slab.state.place = pivot * CFrame.new(Vector3.new(d.cx, slabY + thick * 0.5, d.cz))
		d.slab.state.a = if standing >= 2 then 1 else 0
		if d.faces then
			local frame = math.floor((now % 8) / 8 * 64)
			local o, s = Kit.cellRect(frame)
			local shown = standing >= 2 and f.visible ~= false
			local alpha = math.clamp(1 - (f.strength or 1), 0, 1)
			for _, face in d.faces do
				face.gui.Enabled = shown
				face.img.ImageRectOffset, face.img.ImageRectSize = o, s
				face.img.ImageTransparency = alpha
			end
		end
		d.slabAt.WorldPosition = pivot:PointToWorldSpace(Vector3.new(d.cx, slabY - 0.02 * H, d.cz))
	end
	d.motes.opacity = if standing >= 2 then 1 else 0
	-- Rows 3, 10, 11, 13 ride the vault.
	d.under.WorldPosition = pivot:PointToWorldSpace(Vector3.new(d.cx, top - 0.5 * H, d.cz))
	d.joints[1].WorldPosition = pivot:PointToWorldSpace(axis + Vector3.new(-0.12 * H, 0.05 * H, 0))
	d.joints[2].WorldPosition = pivot:PointToWorldSpace(axis + Vector3.new(0.12 * H, 0.05 * H, 0))
	d.underSlab.WorldPosition = pivot:PointToWorldSpace(Vector3.new(d.cx, slabY - 0.15 * H, d.cz))
	-- Beat: buttresses from the floor to the rib feet, snapping out one after another.
	for j, m in d.buttresses do
		local rib = d.ribs[j]
		local show = 0
		if d.stage == 2 then
			local t = if f.reduced then 1 else math.clamp(((d.p or 0) * 6 - (j - 1)) / 0.6, 0, 1)
			show = t
		elseif d.stage == 3 then
			show = 1 - Kit.smooth(d.p or 0)
		end
		if show > 0.01 and m.Parent and f.visible ~= false then
			-- The buttress foot stands on the floor outboard; its socket meets the rib foot.
			local out = 0.55 * BUTTRESS * H
			local footP = Vector3.new(rib.foot.X + rib.u.X * out, 0, rib.foot.Z + rib.u.Z * out)
			local rise = rib.foot.Y
			local g = Kit.smooth(math.min(1, show * 1.4))
			local kx, ky = out * g / SPAN, rise * g / SPAN
			m.Size = Vector3.new(kx, 0.97658 * ky, THICK * H * 0.8)
			local X = pivot:VectorToWorldSpace(-rib.u) -- curves inward toward the body
			local base = CFrame.fromMatrix(pivot:PointToWorldSpace(footP), X, pivot.UpVector)
			m.CFrame = base * CFrame.new(-FOOT.X * kx, -FOOT.Y * ky, 0)
			m.Transparency = 1 - math.min(1, show * 2) * (f.strength or 1)
		elseif m.Parent then
			m.Transparency = 1
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, face in d.faces or {} do
		face.gui:Destroy()
	end
	for _, item in d.ribItems or {} do
		if item.shell then
			item.shell:Destroy()
		end
	end
	table.clear(d)
end

return Sig
