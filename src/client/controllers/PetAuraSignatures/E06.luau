--!nonstrict
-- E06 Cindermimic: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E06.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.NestedFrames plays over its own 2 s bake
--   row 6   low on the chest
--   row 7   three CU.OutlineCopy cards (the macaque's own profile outline, rendered in private Play) fixed 0.3R,
--           0.6R and 0.9R behind, rigid with the pet. Each repeats the pose 0.3 s, 0.6 s and 0.9 s late: the card
--           replays the body's bob and lean (the Body bone's offset from rest) from that long ago
--   row 8   CU.SquareGrin pops in the fire above the back every 4 s
-- The beat (8 s): horizontal tear bars glitch across the aura (0.7 s); the copies and the pet appear to swap
-- places with BT.Flash: the copies slide through the body to stand in front (0.4 s); the bars clear and the copies
-- drift back into line (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local COPY_BAKE = 1.6
local SOURCE_FACES_RIGHT = true
local LAGS = { 0.3, 0.6, 0.9 }
local BEHIND = { 0.3, 0.6, 0.9 }
local GRIN_EVERY = 4
local BARS = 3

Sig.skip = { [7] = true }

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

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L = ctx.H, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local body = bone(ctx, "Body")
	d.body = body
	d.bodyRest = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.45 * H, 0)
	ctx.sites[6] = { at(ctx, bone(ctx, "Chest") or body, "AuraChestLow", Vector3.new(0, 0.32 * H, lo.Z + 0.2 * L)) }
	d.centre = (lo + hi) * 0.5
	d.copyAt = {}
	for i = 1, 3 do
		d.copyAt[i] = Kit.pivotAttachment(ctx, "AuraOutlineCopy", d.centre + Vector3.new(0, 0, BEHIND[i] * ctx.R))
	end
	d.grinAt = Kit.pivotAttachment(ctx, "AuraGrin", Vector3.new(0, hi.Y + 0.05 * H, d.centre.Z))
	ctx.sites[8] = { d.grinAt }
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette
	for _, item in ctx.items(1) do
		item.instance.Lifetime = NumberRange.new(2.0)
	end
	-- Row 7: the three outline cards.
	local colours, opacity = ctx.colours(7)
	d.copyOpacity = opacity
	d.cards = {}
	for i = 1, 3 do
		local card = Kit.card(ctx, {
			name = "Aura07_OutlineCopy",
			texture = ctx.texture("CU.OutlineCopy"),
			size = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit),
			adornee = d.copyAt[i],
			colour = colours[1],
			brightness = 1.3,
		})
		card.gui.LightInfluence = 0
		card.alpha(0)
		d.cards[i] = card
	end
	d.history = {}
	d.born = os.clock()
	-- Row 8: the grin pops from here.
	d.grin = ctx.items(8)
	for _, item in d.grin do
		item.mover = nil
		item.rate = 0
		local e = item.instance
		e.Lifetime = NumberRange.new(0.6)
		e.Rotation = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.Size = NumberSequence.new(math.min(9, ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)))
		e.LightEmission = 1
	end
	d.nextGrin = os.clock() + 1
	-- The beat's tear bars.
	d.bars = {}
	for k = 1, BARS do
		local p = Instance.new("Part")
		p.Name = "AuraBeatTearBar"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = if k == 2 then pal.core else pal.main
		p.Transparency = 1
		p.Size = Vector3.new(1.2 * ctx.W, 0.025 * H, 0.5 * ctx.L) -- a thin strip through the body: a bar from the side, not a slab from above
		p.Parent = ctx.folder
		d.bars[k] = p
	end
	local light = ctx.items(10)[1]
	if light then
		light.brightness = 0.6
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, nil
		return
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local shown = f.visible and not f.penHeld

	-- The body's pose offset now, kept for 1 s so each copy can replay it late.
	local offset = if d.body then pivot:PointToObjectSpace(d.body.WorldPosition) - d.bodyRest else Vector3.zero
	table.insert(d.history, { t = t, o = offset })
	while #d.history > 2 and d.history[1].t < t - 1.1 do
		table.remove(d.history, 1)
	end
	local function past(lag)
		local want = t - lag
		local best = d.history[1]
		for _, h in d.history do
			if h.t <= want then
				best = h
			else
				break
			end
		end
		return best.o
	end

	-- Row 7: the copies behind; in the swap they slide through to stand in front, then drift back into line.
	local swap = 0
	if stage == 2 then
		swap = Kit.smooth(p)
	elseif stage == 3 then
		swap = 1 - Kit.smooth(math.clamp(p / 0.8, 0, 1))
	end
	if f.reduced and stage == 2 then
		swap = 1
	end
	local faceLeft = Kit.facingLeft(ctx)
	local fadeIn = Kit.smooth((t - d.born - 0.4) / 0.6)
	for i, card in d.cards do
		local behind = BEHIND[i] * R
		local z = behind + (-(behind + 0.35 * R * i) - behind) * swap
		local o = past(LAGS[i])
		d.copyAt[i].WorldPosition = pivot:PointToWorldSpace(d.centre + Vector3.new(o.X, o.Y, z + o.Z))
		local a = d.copyOpacity * f.strength * fadeIn * (1 - 0.22 * (i - 1))
		card.alpha(if shown and not f.quiet then a else 0)
		card.set((((t - LAGS[i]) % COPY_BAKE) / COPY_BAKE) * 64, if SOURCE_FACES_RIGHT then faceLeft else not faceLeft)
	end

	-- Row 8: the grin every 4 s.
	if shown and not f.quiet and t >= d.nextGrin then
		d.nextGrin = t + GRIN_EVERY
		for _, item in d.grin do
			if item.instance and item.instance.Parent then
				Kit.emit(ctx, item.instance, 1)
			end
		end
	end

	-- The tear bars open in the first step and clear in the last.
	local barAlpha = 0
	if stage == 1 then
		barAlpha = Kit.smooth(math.clamp(p / 0.3, 0, 1))
	elseif stage == 2 then
		barAlpha = 1
	elseif stage == 3 then
		barAlpha = 1 - Kit.smooth(math.clamp(p / 0.5, 0, 1))
	end
	for k, bar in d.bars do
		-- Each bar holds its band and glitches sideways in small steps (no bar jumps across the aura: a sweep
		-- that wrapped top to bottom read as a 6-stud jump in Play).
		local tick = math.floor(t * 10 + k * 3)
		local jx = (((tick * 7919 + k * 104729) % 1000) / 1000 - 0.5) * 0.2 * ctx.W
		local jy = (((tick * 6007 + k * 7307) % 1000) / 1000 - 0.5) * 0.04 * H
		local y = (k - 0.5) / BARS * 1.1 * H + 0.1 * H + jy
		bar.CFrame = pivot * CFrame.new(jx, y, d.centre.Z)
		bar.Transparency = if shown and barAlpha > 0 then 1 - 0.5 * barAlpha * f.strength else 1
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, card in d.cards or {} do
		card.destroy()
	end
	table.clear(d)
end

return Sig
