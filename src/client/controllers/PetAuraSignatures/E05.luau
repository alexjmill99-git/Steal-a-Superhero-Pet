--!nonstrict
-- E05 Nullcrow: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E05.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.StaticGrain in main crawls over the GP.Shadow pool (half the row's rate each)
--   row 2   six AK.ClawHook shadow talons round the pool's rim reach up 0.25H and sink back, staggered
--   row 6   the two wing wrists (the rig has no wingtip bones)
--   row 7   under the breast
--   row 8   CU.ShadowCrow, the crow's own perched silhouette on a camera-facing card 0.3R behind it at dark 60%,
--           mirrored with the pet's facing and rigid with it; hidden while a cast or warning quiets the aura
--   row 9   three hooked scratch marks stand upright in the air behind, appearing, hanging 1.2 s and fading
--   row 10  the two pale eye lights
-- The beat (8 s): the smoke thickens to twice its rate and the eye lights dim (0.7 s); BT.Dim to 10%, only eyes
-- show, six pairs of them in the smoke (0.6 s); three scratches rip across with a second edge and the smoke thins
-- (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local CROW_BAKE = 2.0
local SOURCE_FACES_RIGHT = true -- the profile render's beak points to the right of the image
local TALONS = 6

Sig.skip = { [2] = true, [8] = true }

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function at(ctx, b, name, p: Vector3)
	if b then
		return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b))
	end
	return Kit.pivotAttachment(ctx, name, p)
end

local function meshItem(ctx, rowIndex, partId, sizeStuds, opacity, colour, material)
	local entry = ctx.mesh(partId)
	if not entry then
		return nil
	end
	local item = ctx.register(rowIndex, "mesh", nil, {
		site = ctx.bodyBox,
		size = entry.nativeSize * sizeStuds,
		opacity = opacity or 1,
		mover = "MV.Lock",
		state = {},
	})
	Kit.absolute(ctx, item)
	ctx.withMesh(partId:match("^%u+%.(.+)$"), entry.meshId, function(m)
		m.Name = ("Aura%02d_%s"):format(rowIndex, (partId:gsub("%.", "")))
		m.Size = item.size
		m.Color = colour
		m.Material = material or Enum.Material.SmoothPlastic
		m.Transparency = 1
		m.Anchored = true
		m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
		m.Massless = true
		m.Parent = ctx.folder
		item.instance = m
	end)
	return item
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L, R = ctx.H, ctx.W, ctx.L, ctx.R
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.66 * H, -0.1 * L)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.4 * H, 0)
	local wrists = {}
	for _, name in { "WristL", "WristR" } do
		local bn = bone(ctx, name)
		if bn then
			table.insert(wrists, Kit.boneAttachment(ctx, bn, "AuraWingTip", Vector3.zero))
		end
	end
	if #wrists > 0 then
		ctx.sites[6] = wrists
	end
	ctx.sites[7] = { at(ctx, body, "AuraUnderBreast", Vector3.new(0, b.Y - 0.12 * H, lo.Z + 0.25 * L)) }
	-- Row 8: the perched copy's centre, 0.3R behind the body.
	local centre = (lo + hi) * 0.5
	d.crowRest = Vector3.new(centre.X, centre.Y, centre.Z + 0.3 * R)
	d.crowAt = Kit.pivotAttachment(ctx, "AuraShadowCrow", d.crowRest)
	-- Row 9: scratches in the air behind, standing upright (the crescent's plane turned to face the side).
	ctx.sites[9] = { Kit.pivotAttachment(ctx, "AuraScratches", Vector3.new(0, 0.62 * H, hi.Z + 0.1 * L), CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(0, math.rad(90), 0)) }
	-- Row 10: the eyes, either side of the head above the beak root.
	local eyes = {}
	for _, s in { -1, 1 } do
		table.insert(eyes, at(ctx, head, "AuraEye", h + Vector3.new(s * 0.06 * W, 0.04 * H, -0.08 * L)))
	end
	ctx.sites[10] = eyes
	d.eyeRest = h
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: the grain over the pool.
	local point = ctx.ground:FindFirstChild("AuraGroundPoint")
	local grain, opacity = ctx.emitter(1, "CU.StaticGrain", point)
	grain.Name = "Aura01_StaticGrain"
	grain.Color = ColorSequence.new(pal.main)
	grain.Lifetime = NumberRange.new(1.6)
	grain.ZOffset = 0.05
	local total = ctx.layers[1].rate or 2
	for _, item in ctx.items(1) do
		item.rate = total * 0.5
	end
	ctx.register(1, "emitter", grain, { rate = total * 0.5 + 0.4, opacity = opacity })
	grain:Emit(1)

	-- Row 2: the talons.
	d.talons = {}
	local tsize = ctx.length(ctx.layers[2].size.value, ctx.layers[2].size.unit)
	for k = 1, TALONS do
		local item = meshItem(ctx, 2, "AK.ClawHook", tsize, 1, pal.dark)
		if item then
			item.k = k
			table.insert(d.talons, item)
		end
	end

	-- Row 8: the shadow crow card.
	local colours, cop = ctx.colours(8)
	d.crowOpacity = cop
	d.crow = Kit.card(ctx, {
		name = "Aura08_ShadowCrow",
		texture = ctx.texture("CU.ShadowCrow"),
		size = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit),
		adornee = d.crowAt,
		colour = colours[1],
		brightness = 1,
	})
	d.crow.gui.LightInfluence = 0
	d.crow.alpha(0)
	d.born = os.clock()

	-- Under smoke and the eye glows, kept for the beat.
	d.under = ctx.items(3)
	d.eyes = ctx.items(10)
	-- The beat's extra eye pairs in the smoke.
	d.ghostEyes = {}
	for k = 1, 5 do
		local a = (k - 1) / 5 * math.pi * 2 + 0.4
		local p = Vector3.new(math.cos(a) * 0.55 * R, (0.35 + 0.35 * ((k * 0.618) % 1)) * H, math.sin(a) * 0.45 * R)
		local pair = {}
		for _, s in { -1, 1 } do
			local att = Kit.pivotAttachment(ctx, "AuraGhostEye", p + Vector3.new(s * 0.05 * H, 0, 0))
			local e = ctx.emitter(10, "FB.Glow", att)
			e.Name = "AuraBeatGhostEye"
			e.Rate = 0
			e.Lifetime = NumberRange.new(0.6)
			e.Size = NumberSequence.new(0.04 * H)
			e.Color = ColorSequence.new(pal.core)
			e.LightEmission = 1
			table.insert(pair, e)
		end
		d.ghostEyes[k] = pair
	end
	d.scratches = ctx.items(9)
	-- The slate smoke behind (row 3) and off the wings (row 5) at full opacity merged with the black plumage into
	-- one dark mass in the pack shot. Both drop to 60% and the behind smoke fades in and thins over life, so the crow's outline reads
	-- against its own smoke (decision in the AB13 fix round 1, before/after stills). Row 5 keeps a flat
	-- transparency curve, since it is the body row the framework's warning yield is read from.
	for row, o in { [3] = 0.6, [5] = 0.6 } do
		for _, item in ctx.items(row) do
			item.opacity = o
			if row == 3 then
				item.instance:SetAttribute("AuraFade", true)
			end
		end
	end
	local light = ctx.items(12)[1]
	if light then
		light.brightness = 0.3
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.ghosted = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.ghosted then
		d.ghosted = true
		if not f.penHeld then
			for _, pair in d.ghostEyes do
				for _, e in pair do
					Kit.emit(ctx, e, 1)
				end
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local shown = f.visible and not f.penHeld

	-- Row 2: talons reach up and sink back round the rim, staggered.
	-- On the floor point, but turned with the pet's own frame: the ground carrier's yaw can differ from the pivot's
	-- through a sharp turn, which swung the rim talons 2.7 studs in one frame (fix round 1).
	local look = Kit.frame(ctx).LookVector * Vector3.new(1, 0, 1)
	local gp = ctx.ground.Position
	local g = if look.Magnitude > 1e-3 then CFrame.lookAt(gp, gp + look.Unit) else ctx.ground.CFrame
	for _, item in d.talons do
		local k = item.k
		local a = (k - 1) / TALONS * math.pi * 2 + 0.3
		local q = ((t / 3 + k / TALONS) % 1)
		local reach = math.max(0, math.sin(q * math.pi * 2)) -- up half the cycle, gone the other half
		local pos = Vector3.new(math.cos(a) * 0.85 * R, -0.1 * H + reach * 0.12 * H, math.sin(a) * 0.85 * R)
		-- The hook's curl faces the centre of the pool.
		item.state.place = g * CFrame.new(pos) * CFrame.Angles(0, -a + math.pi * 0.5, 0)
		item.state.k = math.max(0.05, reach)
		item.state.a = if shown and reach > 0.02 then 1 else 0
	end

	-- Row 8: the perched copy.
	local quiet = f.quiet or not shown
	local fadeIn = Kit.smooth((t - d.born - 0.4) / 0.6)
	local dim = if stage == 2 then 0.1 else 1
	d.crow.alpha(if quiet then 0 else d.crowOpacity * f.strength * fadeIn * dim)
	local faceLeft = Kit.facingLeft(ctx)
	d.crow.set(((t % CROW_BAKE) / CROW_BAKE) * 64, if SOURCE_FACES_RIGHT then faceLeft else not faceLeft)

	-- The beat: smoke doubles and eyes dim; BT.Dim to 10% with the eyes left; scratches rip with the smoke thinning.
	for _, item in d.under do
		item.beatRate = if stage == 1 then 2 elseif stage == 3 then 0.5 + 0.5 * p else nil
	end
	for _, item in d.eyes do
		item.beatBright = if stage == 1 then 1 - 0.6 * p elseif stage == 2 then 1.3 else nil
	end
	if stage == 2 then
		for _, row in { 4, 5, 12, 13, 14 } do
			for _, item in ctx.items(row) do
				item.beatBright = 0.1
				if item.kind == "emitter" then
					item.beatRate = 0.1
				end
			end
		end
	end
	for _, item in d.scratches do
		if stage == 3 then
			item.beatSize = 1 + 0.6 * Kit.smooth(math.clamp(p / 0.3, 0, 1))
			item.beatAlpha = 1
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.crow then
		d.crow.destroy()
	end
	table.clear(d)
end

return Sig
