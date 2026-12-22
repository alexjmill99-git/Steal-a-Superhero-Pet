--!nonstrict
-- S44 Zenith: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S44.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 4   the cape: three AK.Ribbon bands from the top of the back between the wings, streaming back 1.0R and
--           hanging a little, with a slow rigid sway (nothing lags: each band is posed from the body every frame).
--           The middle band takes deep, the outer two main, so the folds read
--   row 6   the wingtips (the wrists' outer edge; this rig's only "Tip" bone is the beak)
--   rows 7 and 10  the breast
--   row 8   CU.QuadEmblem, the diamond emblem on the chest, drawn as a camera-facing card stepped by the beat
--           clock: the first three quadrants fill through the quiet part of the cycle (about one every 2 s), the
--           fourth fills in the anticipation, the centre star lights at the peak and the emblem empties in the
--           decay. As each fills: eyes glint second, a frost puff leaves the bill, a gold flex ring, a lift of 0.05H
--   row 9   two AK.HaloArc arcs revolving round the body's vertical at 0.8H, 12 s a turn, tilted opposite ways
-- and runs the 8 s beat: the fourth quadrant fills (0.4 s); the loon lifts 0.3H, the cape snaps straight, BT.RingOut
-- and BT.Flash (framework steps) with one FB.Streak straight up (1 s); it settles and the emblem empties (1.2 s).
-- The lift moves the rig's Root bone (a client-side visual offset; the follower itself is not moved).
-- Reduced Effects holds the peak pose: full emblem, straight cape, the loon held up; no streak.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [8] = true } -- the emblem is a card, built here

local QUIET = 5.4 -- s of the 8 s cycle outside the beat (8 - 0.4 - 1.0 - 1.2)
local CAPE_DROOP, CAPE_SWAY = 28, 7 -- degrees below level at rest; sway amplitude
local LIFT_FILL, LIFT_PEAK = 0.05, 0.3 -- H
local ARC_TILT = 12

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local body, head = bone(ctx, "Body"), bone(ctx, "Head")
	d.root = bone(ctx, "Root")
	d.body, d.head = body, head
	if body then
		-- The breast: ahead of and above the body bone, below the neck.
		local chest = Kit.boneAttachment(ctx, body, "AuraChest", Vector3.new(0, 0.12 * H, -0.2 * L))
		ctx.sites[7] = { chest }
		ctx.sites[10] = { chest }
		d.chest = chest
		-- The emblem lies on the breast like a badge, just proud of its surface.
		d.emblemAt = Kit.boneAttachment(ctx, body, "AuraEmblem", Vector3.new(0, 0.12 * H, -0.385 * L))
		-- The cape's roots: the top of the back between the wings, three side by side.
		d.capeRoots = {}
		for i, x in { -0.09, 0, 0.09 } do
			d.capeRoots[i] = Kit.boneAttachment(ctx, body, "AuraCape", Vector3.new(x * W, 0.15 * H, -0.02 * L))
		end
		ctx.sites[4] = d.capeRoots
	end
	-- Row 6: the wingtips, at the wrists pushed out to the wing's edge.
	local tips = {}
	for _, s in { "L", "R" } do
		local w = bone(ctx, "Wrist" .. s)
		if w then
			local side = if s == "L" then -1 else 1
			table.insert(tips, Kit.boneAttachment(ctx, w, "AuraWingtip", Vector3.new(side * 0.06 * W, 0, 0.04 * L)))
		end
	end
	if #tips > 0 then
		ctx.sites[6] = tips
	end
	-- Row 9: the arcs revolve about the pet's vertical; the row's own 0.8H lift raises them from the pivot.
	d.haloAt = Kit.pivotAttachment(ctx, "AuraHalo", Vector3.zero)
	ctx.sites[9] = { d.haloAt }
	-- The eyes and the bill, for the fill effects.
	if head then
		d.eyes = {}
		for _, s in { -1, 1 } do
			table.insert(d.eyes, Kit.boneAttachment(ctx, head, "AuraEye", Vector3.new(s * 0.05 * W, 0.08 * H, -0.08 * L)))
		end
	end
	local beak = bone(ctx, "BeakTip")
	d.bill = if beak then Kit.boneAttachment(ctx, beak, "AuraBill", Vector3.zero) else nil
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 8: the emblem card (baked in its own colours).
	if d.emblemAt then
		local row = ctx.layers[8]
		local size = row.size and ctx.length(row.size.value, row.size.unit) or 0.5 * H
		-- A two-sided plate facing forward off the breast (a camera-facing card would sit inside the body and be
		-- hidden from the follower's usual side and rear views).
		d.emblem = Kit.card(ctx, {
			name = "Aura08_QuadEmblem",
			texture = ctx.texture("CU.QuadEmblem"),
			size = size,
			surface = true,
			brightness = 1.3,
		})
		d.emblem.alpha(0)
	end
	d.cycleStart = os.clock()

	-- Fill effects: an eye glint (second), a bill puff (frost), a gold flex ring at the chest.
	d.glints = {}
	for _, eye in d.eyes or {} do
		local e = ctx.emitter(8, "FB.Sparkle", eye)
		e.Rate = 0
		e.Color = ColorSequence.new(ctx.palette.second)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.12 * H), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(0.4, 0.5)
		e.Speed = NumberRange.new(0)
		e.ZOffset = 1.5
		table.insert(d.glints, e)
	end
	if d.bill then
		local e = ctx.emitter(8, "FB.MistRise", d.bill)
		e.Rate = 0
		e.Color = ColorSequence.new(ctx.palette.frost)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08 * H), NumberSequenceKeypoint.new(1, 0.22 * H) })
		e.Lifetime = NumberRange.new(0.6, 0.8)
		e.EmissionDirection = Enum.NormalId.Front
		e.Speed = NumberRange.new(0.15 * H, 0.25 * H)
		e.SpreadAngle = Vector2.new(15, 15)
		d.puff = e
	end
	if d.chest then
		local e = ctx.emitter(8, "FB.RingThin", d.chest)
		e.Rate = 0
		e.Color = ColorSequence.new(ctx.palette.gold)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1 * H), NumberSequenceKeypoint.new(1, 0.45 * H) })
		e.Lifetime = NumberRange.new(0.45, 0.5)
		e.Speed = NumberRange.new(0)
		e.ZOffset = 1
		d.flex = e
		-- The peak's streak, straight up from the chest.
		local s = ctx.emitter(8, "FB.Streak", d.chest)
		s.Rate = 0
		s.Color = ColorSequence.new(ctx.palette.core, ctx.palette.main)
		s.Orientation = Enum.ParticleOrientation.VelocityParallel
		s.EmissionDirection = Enum.NormalId.Top
		s.SpreadAngle = Vector2.zero
		s.Speed = NumberRange.new(2.5 * H)
		s.Acceleration = Vector3.zero
		s.Drag = 2
		s.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25 * H), NumberSequenceKeypoint.new(1, 0.08 * H) })
		s.Lifetime = NumberRange.new(0.5, 0.55)
		d.streak = s
	end

	-- Row 4: the cape bands, posed by their own mover from each root.
	local len = (ctx.layers[4].size and ctx.length(ctx.layers[4].size.value, ctx.layers[4].size.unit)) or R
	d.cape = {}
	for i, item in ctx.items(4) do
		item.state.band = i
		item.mover = "S44.Cape"
		d.cape[i] = item
	end
	d.straight = 0
	ctx.movers["S44.Cape"] = function(s, t)
		local i = s.band or 1
		local droop = CAPE_DROOP * (1 - d.straight) + 2 * d.straight
		local sway = CAPE_SWAY * (1 - d.straight) * math.sin(t * 1.3 + i * 1.7)
		local roll = (i - 2) * 14 * (1 - 0.6 * d.straight)
		-- The ribbon's length is +Y from its start: turn +Y to point back (+Z) and down by the droop.
		local aim = CFrame.Angles(math.rad(90 + droop), math.rad(sway), 0) * CFrame.Angles(0, math.rad(roll), 0)
		return aim * CFrame.new(0, len * 0.5, 0), 1, 1
	end

	-- Row 9: the arcs revolve round their circle's centre (HaloArc's centre sits 0.338 of its size off its bounds).
	local hrow = ctx.layers[9]
	local hsize = (hrow.size and ctx.length(hrow.size.value, hrow.size.unit)) or 0.9 * R
	local period = (hrow.numbers.seconds and hrow.numbers.seconds[1]) or 12
	local entry = ctx.mesh("AK.HaloArc")
	local off = entry and entry.anchors and entry.anchors.centre or Vector3.new(0.013, 0, 0.338)
	for i, item in ctx.items(9) do
		item.state.arc = i
		item.mover = "S44.Halo"
	end
	ctx.movers["S44.Halo"] = function(s, t)
		local i = s.arc or 1
		local yaw = t * math.pi * 2 / period + (i - 1) * math.pi
		local tilt = if i == 1 then ARC_TILT else -ARC_TILT
		return CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(tilt), 0, 0) * CFrame.new(-off * hsize), 1, 1
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		if d.stage then
			d.cycleStart = os.clock()
		end
		d.stage, d.p, d.streaked = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
end

-- The Root bone's visual lift, kept separate from whatever the Animator writes.
local function setLift(d, studs)
	local root = d.root
	if not root then
		return
	end
	local current = root.Transform
	local base = if d.liftWritten and current == d.liftWritten then d.liftBase else current
	d.liftBase = base
	local out = base + Vector3.new(0, studs, 0)
	root.Transform = out
	d.liftWritten = out
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	if f.reduced and stage then
		stage, p = 2, 0.5
	end

	-- The emblem's clock: frame 0..63 of the 8 s bake (T = frame / 64).
	local T, emblemAlpha, lift, straight = 0, 1, 0, 0
	if stage == 1 then
		T, lift = 0.75 + 0.15 * p, LIFT_FILL * Kit.smooth(p)
	elseif stage == 2 then
		T = 0.9 + 0.1 * p
		lift = LIFT_FILL + (LIFT_PEAK - LIFT_FILL) * Kit.smooth(math.min(1, p * 2.5))
		straight = Kit.smooth(math.min(1, p * 4))
		if not d.streaked and d.streak and not f.reduced and p > 0.05 then
			d.streaked = true
			Kit.emit(ctx, d.streak, 1)
		end
	elseif stage == 3 then
		T = 0.999
		emblemAlpha = 1 - Kit.smooth(p)
		lift = LIFT_PEAK * (1 - Kit.smooth(p))
		straight = 1 - Kit.smooth(math.min(1, p * 1.5))
	else
		T = 0.75 * math.clamp((os.clock() - (d.cycleStart or 0)) / QUIET, 0, 1)
	end
	if f.reduced and d.stage then
		T, emblemAlpha, lift, straight = 0.999, 1, LIFT_PEAK, 1
	end
	d.straight = straight
	setLift(d, lift)

	if d.emblem then
		-- Plate +X faces forward; the breast slopes back 15 degrees.
		local at = d.emblemAt.WorldCFrame
		local fwd = (at.Rotation * CFrame.Angles(math.rad(15), 0, 0)).LookVector
		local up = (at.Rotation * CFrame.Angles(math.rad(15), 0, 0)).UpVector
		d.emblem.place(CFrame.fromMatrix(at.Position, fwd, up))
		d.emblem.set(math.clamp(math.floor(T * 64), 0, 63))
		d.emblem.alpha(emblemAlpha * f.strength)
	end
	-- One fill effect as each quadrant starts filling.
	local q = math.floor(T * 4 + 0.15) -- 0..4 quadrants begun
	if q ~= d.quad then
		local was = d.quad
		d.quad = q
		if was and q > was and not f.reduced then
			if q == 1 then
				for _, e in d.glints do
					Kit.emit(ctx, e, 1)
				end
			elseif q == 2 and d.puff then
				Kit.emit(ctx, d.puff, 4)
			elseif q == 3 and d.flex then
				Kit.emit(ctx, d.flex, 1)
			end
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.root and d.liftWritten and d.root.Transform == d.liftWritten then
		d.root.Transform = d.liftBase or CFrame.identity
	end
	if d.emblem then
		d.emblem.destroy()
	end
	table.clear(d)
end

return Sig
