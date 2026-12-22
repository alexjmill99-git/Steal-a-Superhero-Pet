--!nonstrict
-- S28 Inkwake: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S28.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the pool, the glow, the ink, the orbit wisp, the light and the shroud. This module:
--   row 2      the Under smoke pools low under the mantle, between the arms, clear of the eyes
--   rows 2, 7  lock both SOFT smoke rows rigidly to the octopus (S20's method: one travelling body per field), so
--              the smoke under the mantle and the back figure ride with it at a run and leave nothing behind
--   row 5      ink drips from the eight arm tips (ArmTip1-4 L/R)
--   row 6      ink before the arms, on the floor ahead of the front pair
--   row 7      the back figure: the smoke mass stands 0.5R behind the mantle, and three CU.InkCurtain cards hang
--              across it as one dark curtain with dripping hem and opening holes, looping its 64 frames
--   row 8      three MK.Tentacle rise from the pool rim and sink again, each 2 s, out of step
--   row 10     sucker sparkles along the middle of the four front arms
-- The 8 s beat: BT.Gather pulls the body ink and wisp to the siphon (0.7 s) while the curtain draws in; BT.RingOut
-- in dark and main, and eight tentacles stand round the pool at 0.4H (0.8 s); they sink and the curtain re-forms
-- (1.5 s). Reduced Effects keeps the curtain and the standing tentacles.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local CURTAIN_FPS = 16 -- 64 frames over the bake's 4 s loop
local RISE = 2 -- seconds per tentacle rise and sink

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

local function lockSoft(item, cell)
	local field = item.field
	if not field then
		return
	end
	field.cfg.rideCell = cell
	field.cfg.rideFill = 6
	local rider = { look = Vector3.zAxis, parts = {} }
	field.bodies[rider] = true
	for _, tok in item.lobes or {} do
		tok.body = rider
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz, d.lo, d.hi = cx, cz, lo, hi
	-- Row 5: the arm tips.
	local tips = {}
	for k = 1, 4 do
		for _, s in { "L", "R" } do
			local b = bone(ctx, ("ArmTip%d%s"):format(k, s))
			if b then
				table.insert(tips, Kit.boneAttachment(ctx, b, "AuraArmTip", Vector3.zero))
			end
		end
	end
	if #tips > 0 then
		ctx.sites[5] = tips
	end
	-- Row 2: the smoke pools under the mantle, low between the arms, so it never covers the eyes.
	ctx.sites[2] = { Kit.pivotAttachment(ctx, "AuraUnderMantle", Vector3.new(cx, 0.08 * H, cz + 0.1 * R)) }
	-- Row 6: on the floor ahead of the front arms.
	ctx.sites[6] = { Kit.pivotAttachment(ctx, "AuraArmsFront", Vector3.new(cx, 0.06 * H, lo.Z - 0.05 * R)) }
	-- Row 7: 0.5R behind the mantle, at mantle height.
	local mantle = bone(ctx, "MantleTop")
	local my = if mantle then Kit.rest(ctx, mantle).Y * 0.75 else 0.6 * H
	d.backAt = Vector3.new(cx, my, hi.Z + 0.5 * R)
	d.back = Kit.pivotAttachment(ctx, "AuraBackFigure", d.backAt)
	ctx.sites[7] = { d.back }
	-- Row 8: three points on the pool rim, behind and to the sides (clear of the face).
	local rim = {}
	for k, deg in { 130, 180, 230 } do
		local a = math.rad(deg - 90)
		local p = Vector3.new(math.cos(a), 0, -math.sin(a)) * 0.95 * R
		rim[k] = ctx.attachment(ctx.ground, "AuraPoolRim", p)
	end
	ctx.sites[8] = rim
	-- Row 10: the middle of the four front arms.
	local suckers = {}
	for k = 1, 2 do
		for _, s in { "L", "R" } do
			local b = bone(ctx, ("Arm%d%s"):format(k, s))
			local tip = bone(ctx, ("ArmTip%d%s"):format(k, s))
			if b and tip then
				local mid = (Kit.rest(ctx, b) + Kit.rest(ctx, tip)) * 0.5
				table.insert(suckers, Kit.boneAttachment(ctx, b, "AuraSuckers", mid - Kit.rest(ctx, b)))
			end
		end
	end
	if #suckers > 0 then
		ctx.sites[10] = suckers
	end
	local siphon = bone(ctx, "Siphon")
	d.siphon = siphon
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	for _, item in ctx.items(2) do
		lockSoft(item, { 4, 7 })
	end
	for _, item in ctx.items(7) do
		lockSoft(item, { 4, 8 })
	end
	-- Row 7: the curtain cards, side by side across the pet, facing forward and back.
	local row = ctx.layers[7]
	local size = math.min(9, 0.55 * H)
	d.curtainSize = size
	d.curtains = {}
	for k = -1, 1 do
		local c = Kit.card(ctx, {
			name = "Aura07_InkCurtain",
			texture = ctx.texture("CU.InkCurtain"),
			size = size,
			surface = true,
			colour = Color3.new(1, 1, 1),
			brightness = 1,
		})
		c.plate.Name = "Aura07_InkCurtainPlate"
		table.insert(d.curtains, { card = c, x = k * size * 0.92, start = (k + 1) * 21 })
	end
	-- Row 8: rising tentacles.
	d.tentacles = ctx.items(8)
	for k, item in d.tentacles do
		Kit.absolute(ctx, item)
		item.offset = (k - 1) / #d.tentacles * RISE * 1.5
	end
	d.tentacleEntry = ctx.mesh("MK.Tentacle")
	-- Beat: eight standing tentacles.
	d.standing = {}
	local entry = d.tentacleEntry
	if entry then
		for k = 1, 8 do
			ctx.withMesh("Tentacle", entry.meshId, function(m)
				m.Name = "AuraBeatTentacle"
				m.Color = ctx.palette.dark or ctx.palette.main
				m.Material = Enum.Material.SmoothPlastic
				m.Transparency = 1
				m.Anchored = true
				m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
				m.Massless = true
				m.Parent = ctx.folder
				d.standing[k] = m
			end)
		end
	end
	d.ring = ctx.ground:FindFirstChild("AuraRingOut", true)
	if d.ring then
		d.ring.Color = ColorSequence.new(ctx.palette.dark or ctx.palette.main, ctx.palette.main)
	end
	-- Gather targets: the body ink and the orbit wisp pull toward the siphon.
	d.gather = {}
	for _, idx in { 4, 9 } do
		for _, item in ctx.items(idx) do
			table.insert(d.gather, item)
		end
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, 0
		return
	end
	d.stage, d.p = i, p
end

local function placeTentacle(entry, frame, length)
	-- The mesh's base anchor at frame; MeshPart CFrame is the box centre.
	local size = entry.nativeSize * length
	return size, frame * CFrame.new(-entry.pivot * length)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.curtains then
		return
	end
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local shown = if f.visible then f.strength else 0
	local pivot = ctx.model:GetPivot()
	-- Row 7: curtain cards. They draw in toward the mantle during the gather and re-form in the decay.
	local draw = 0
	if d.stage == 1 then
		draw = Kit.smooth(d.p)
	elseif d.stage == 2 then
		draw = 1
	elseif d.stage == 3 then
		draw = 1 - Kit.smooth(d.p)
	end
	if f.reduced then
		draw *= 0.3
	end
	local frame = math.floor(now * CURTAIN_FPS)
	for _, c in d.curtains do
		local at = d.backAt + Vector3.new(c.x * (1 - 0.6 * draw), 0, -0.35 * R * draw)
		local cf = pivot * CFrame.new(at) * CFrame.Angles(0, math.pi / 2, 0)
		c.card.set(c.start + frame)
		c.card.place(cf)
		c.card.resize(d.curtainSize * (1 - 0.4 * draw))
		c.card.alpha(0.95 * shown * (1 - 0.5 * draw))
	end
	-- Row 8: three tentacles rise and sink in turn.
	local entry = d.tentacleEntry
	if entry then
		local full = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
		for _, item in d.tentacles do
			if item.instance then
				local site = item.site
				local u = ((now + item.offset) % (RISE * 1.5)) / RISE
				local grow = if u < 1 then math.sin(u * math.pi) else 0
				local len = math.max(0.02, full * grow)
				local base = site.WorldCFrame * CFrame.Angles(0, math.rad(40) * (item.offset % 1.7), 0)
				local _, centre = placeTentacle(entry, base, len)
				item.state.place = centre
				item.state.k = len / full
				item.state.a = if grow > 0.02 then 1 else 0
				item.instance.Material = Enum.Material.SmoothPlastic
			end
		end
		-- Beat: eight tentacles stand round the pool at 0.4H.
		local stand = 0
		if d.stage == 2 then
			stand = if f.reduced then 1 else Kit.smooth(math.min(1, d.p * 1.6))
		elseif d.stage == 3 then
			stand = 1 - Kit.smooth(d.p)
		end
		for k, m in d.standing do
			if stand > 0.02 then
				local a = (k - 0.5) / 8 * math.pi * 2
				local p = Vector3.new(math.cos(a), 0, math.sin(a)) * 0.95 * R
				local base = ctx.ground.CFrame * CFrame.new(p) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, math.rad(8))
				local len = 0.4 * H * stand
				local size, centre = placeTentacle(entry, base, len)
				m.Size = size
				m.CFrame = centre
				m.Transparency = 1 - 0.95 * shown
			else
				m.Transparency = 1
			end
		end
	end
	-- Gather to the siphon.
	if d.siphon and d.stage == 1 then
		for _, item in d.gather do
			if item.kind == "emitter" then
				local host = item.instance.Parent
				local from = if host:IsA("Attachment") then host.WorldPosition else host.Position
				local to = d.siphon.WorldPosition - from
				item.instance.Acceleration = if to.Magnitude > 0.01 then to.Unit * R * 2 * d.p else Vector3.zero
			end
		end
	elseif d.gathered then
		for _, item in d.gather do
			if item.kind == "emitter" then
				item.instance.Acceleration = Vector3.zero
			end
		end
	end
	d.gathered = d.stage == 1
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in d.curtains or {} do
		c.card.destroy()
	end
	table.clear(d)
end

return Sig
