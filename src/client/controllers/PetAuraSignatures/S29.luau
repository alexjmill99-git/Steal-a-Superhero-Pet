--!nonstrict
-- S29 Whiteout: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S29.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 4   the powder spiral: one turn of 0.5R in 3 s from the paws up to 0.8H, centred under the body
--   rows 5, 10  the four paws (FrontFootL/R, HindPawL/R)
--   row 7   two CU.SnowCopy cards, the lynx sitting, at 1.2R on opposite sides: each forms from falling snow in
--           0.8 s, holds 3 s and blows away in 0.6 s (the bake carries all three); second over a deep shade card
--   row 8   the gold eyes: two offsets from the head, kept in front of the whiteout
-- The beat (8 s): the snowfall thickens to three times its rate (0.8 s); whiteout, FB.MistRise in core at no more
-- than 60% opacity hides all but the eyes (0.8 s); it clears and the two copies have changed places (1 s). The
-- copies re-form under the whiteout, so they come out of it on the swapped sides.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local COPY = 4.4 -- 0.8 form + 3 hold + 0.6 blow, the bake's length
local SOURCE_FACES_RIGHT = true -- the sitting render's muzzle points to the right of the image (checked in Play)
local SNOW_ROWS = { 4, 5, 6, 9, 10 }

Sig.skip = { [7] = true }

local function bone(ctx, name)
	-- Bones only: a rig can also carry art folders with bone names (BlockArt.Head).
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local centre = (lo + hi) * 0.5
	d.centre = centre

	local paws = {}
	for _, name in { "FrontFootL", "FrontFootR", "HindPawL", "HindPawR" } do
		local b = bone(ctx, name)
		if b then
			table.insert(paws, Kit.boneAttachment(ctx, b, "AuraPaw", Vector3.zero))
		end
	end
	if #paws > 0 then
		ctx.sites[5] = paws
		ctx.sites[10] = paws
	end
	ctx.sites[4] = { Kit.pivotAttachment(ctx, "AuraSpiral", Vector3.new(centre.X, lo.Y + 0.4 * ctx.H, centre.Z)) }

	local head = bone(ctx, "Head") or ctx.site("head")[1]
	if head then
		local eyes = {}
		for _, s in { -1, 1 } do
			table.insert(
				eyes,
				Kit.boneAttachment(ctx, head, "AuraEye", Vector3.new(s * 0.08 * ctx.W, 0.05 * ctx.H, -0.12 * ctx.L))
			)
		end
		ctx.sites[8] = eyes
		d.head = head
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	for _, item in ctx.items(4) do
		item.state.span = 0.8 * H
		item.state.turns = 1
	end
	d.snow = {}
	for _, row in SNOW_ROWS do
		for _, item in ctx.items(row) do
			table.insert(d.snow, item)
		end
	end
	-- The eyes stay in front of the whiteout.
	for _, item in ctx.items(8) do
		item.instance.ZOffset = 2.5
	end

	-- Row 7: two copies, each a deep shade card under a second card.
	local colours = ctx.colours(7)
	d.copies = {}
	for k = 1, 2 do
		local at = ctx.attachment(Kit.skin(ctx), "AuraSnowCopy", Vector3.zero)
		local shade = Kit.card(ctx, {
			name = "Aura07_SnowCopyShade",
			texture = ctx.texture("CU.SnowCopy"),
			size = 1.0 * H,
			adornee = at,
			colour = colours[2] or ctx.palette.deep,
			brightness = 1,
		})
		local face = Kit.card(ctx, {
			name = "Aura07_SnowCopy",
			texture = ctx.texture("CU.SnowCopy"),
			size = 1.0 * H,
			adornee = at,
			colour = colours[1] or ctx.palette.second,
			brightness = 1.3,
		})
		-- The shade sits a touch lower and behind, so the copy reads as a frosted volume.
		shade.gui.StudsOffsetWorldSpace = Vector3.new(0, -0.02 * H, 0)
		face.alpha(0)
		shade.alpha(0)
		d.copies[k] = { at = at, face = face, shade = shade, side = if k == 1 then -1 else 1 }
	end
	d.copyAt = os.clock() + 0.3
	d.swapNext = false

	-- The whiteout: core mist on the torso box, at most 60% opaque.
	local mist = ctx.emitter(2, "FB.MistRise", ctx.bodyBox)
	mist.Rate = 0
	mist.Color = ColorSequence.new(ctx.palette.core)
	mist.LightEmission = 0
	mist.Size = NumberSequence.new(math.min(9, 0.7 * H), math.min(9, 0.9 * H))
	mist.Speed = NumberRange.new(0.05 * H, 0.15 * H)
	mist.SpreadAngle = Vector2.new(180, 180)
	mist.Lifetime = NumberRange.new(1.0, 1.4)
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.4),
		NumberSequenceKeypoint.new(0.7, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.ZOffset = 1.5
	d.mist = mist
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage = nil
		for _, item in d.snow do
			item.beatRate = nil
		end
		d.mist.Rate = 0
		return
	end
	if i == 2 and d.stage ~= 2 then
		-- Under the whiteout: the copies swap sides and start re-forming now.
		for _, c in d.copies do
			c.side = -c.side
		end
		d.copyAt = os.clock()
		if not f.quiet then
			Kit.emit(ctx, d.mist, if f.reduced then 6 else 14)
		end
	end
	d.stage = i
	for _, item in d.snow do
		item.beatRate = if i == 1 then 1 + 2 * Kit.smooth(p * 2) elseif i == 2 then 3 * (1 - p) + 1 * p else nil
	end
	d.mist.Rate = if i == 2 and not f.quiet then (if f.reduced then 6 else 14) else 0
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local strength = f.strength

	-- Without beats (a pen hold or a cast), the copies still cycle every 8 s on their own.
	if t - d.copyAt > 8 then
		d.copyAt = t
	end
	local age = t - d.copyAt
	local playing = age >= 0 and age < COPY
	local faceLeft = Kit.facingLeft(ctx)
	local flip = if SOURCE_FACES_RIGHT then faceLeft else not faceLeft
	local frame = math.clamp(age / COPY, 0, 0.999) * 64
	local shown = playing and f.visible
	for _, c in d.copies do
		local side = pivot.RightVector * c.side * 1.2 * ctx.R
		local base = pivot:PointToWorldSpace(Vector3.new(d.centre.X, d.lo.Y, d.centre.Z)) + side
		c.at.WorldPosition = base + UP * 0.5 * ctx.H
		c.face.set(frame, flip)
		c.shade.set(frame, flip)
		c.face.alpha(if shown then strength else 0)
		c.shade.alpha(if shown then 0.8 * strength else 0)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in d.copies or {} do
		c.face.destroy()
		c.shade.destroy()
	end
	table.clear(d)
end

return Sig
