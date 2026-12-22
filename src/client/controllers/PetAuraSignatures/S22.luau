--!nonstrict
-- S22 Clocktide: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S22.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 2   the two AK.Hand lie flat on the dial and sweep about its hub in 8 s, the second 0.5 s behind the
--           first; main and accent
--   row 6   the wing-cover shimmer: two points on top of the abdomen
--   row 7   CU.EchoCopy, the cricket's profile silhouette on a camera-facing card at 35% accent. It drifts 0.3R
--           ahead over 2 s, snaps back, drifts 0.3R behind over 2 s and snaps back; it mirrors with the pet's facing
--   row 8   the thin ring rides the floor under the echo
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local HAND = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Vfx.MeshKit).Get("Hand")
local SWEEP = 8
local LAG = 0.5
local ECHO_CYCLE = 4
local ECHO_BAKE = 1.6 -- seconds for the 64 cells of CU.EchoCopy
local SOURCE_FACES_RIGHT = true -- the profile render's muzzle points to the right of the image (checked in Play)

Sig.skip = { [7] = true }

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local cx = (lo.X + hi.X) * 0.5
	local length = hi.Z - lo.Z
	ctx.sites[6] = {
		Kit.pivotAttachment(
			ctx,
			"AuraWingCover",
			Vector3.new(cx - 0.15 * ctx.W, hi.Y - 0.08 * ctx.H, lo.Z + 0.6 * length)
		),
		Kit.pivotAttachment(
			ctx,
			"AuraWingCover",
			Vector3.new(cx + 0.15 * ctx.W, hi.Y - 0.08 * ctx.H, lo.Z + 0.6 * length)
		),
	}
	d.echoAt = Kit.pivotAttachment(ctx, "AuraEcho", (lo + hi) * 0.5)
	d.ringAt = ctx.attachment(ctx.ground, "AuraEchoRing", Vector3.zero)
	ctx.sites[8] = { d.ringAt }
end

function Sig.build(ctx)
	local d = ctx.data
	d.hands = {}
	for i, item in ctx.items(2) do
		Kit.absolute(ctx, item)
		d.hands[i] = item
	end

	-- Row 7: the echo card.
	local colours, opacity = ctx.colours(7)
	d.echoOpacity = opacity
	d.echo = Kit.card(ctx, {
		name = "Aura07_EchoCopy",
		texture = ctx.texture("CU.EchoCopy"),
		size = ctx.length(1.0, "H"),
		adornee = d.echoAt,
		colour = colours[1],
		brightness = 1.2,
	})
	d.echo.gui.LightInfluence = 0
	d.echo.alpha(0)
	d.born = os.clock()
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local R = ctx.R
	local strength = f.strength

	-- Row 2: the hands, flat on the dial. The hand runs along its +Y from the hub (pivot); turned -90 degrees about
	-- X it lies along the carrier's -Z, then sweeps clockwise seen from above.
	local g = ctx.ground.CFrame
	for i, item in d.hands do
		local a = -((t - (i - 1) * LAG) / SWEEP) * math.pi * 2
		local length = item.size.Y
		local hub = g * CFrame.new(0, 0.03 + i * 0.01, 0) * CFrame.Angles(0, a, 0) * CFrame.Angles(-math.rad(90), 0, 0)
		item.state.place = hub * CFrame.new(-HAND.pivot * (length / HAND.nativeSize.Y))
		item.state.k = 1
		item.state.a = 1
		if i == 2 and item.instance and not d.handColoured then
			d.handColoured = true
			item.instance.Color = ctx.palette.accent
			item.instance.Material = Enum.Material.Neon
		end
	end

	-- Row 7: the echo, its drift and its facing. Orbit is dropped in Reduced Effects; it stays off in a pen hold.
	local q = (t % ECHO_CYCLE) / ECHO_CYCLE
	local drift
	if q < 0.45 then
		drift = Kit.smooth(q / 0.45) * 0.3 * R
	elseif q < 0.5 then
		drift = 0.3 * R * (1 - (q - 0.45) / 0.05)
	elseif q < 0.95 then
		drift = -Kit.smooth((q - 0.5) / 0.45) * 0.3 * R
	else
		drift = -0.3 * R * (1 - (q - 0.95) / 0.05)
	end
	local centre = (d.lo + d.hi) * 0.5
	d.echoAt.WorldPosition = pivot:PointToWorldSpace(centre + Vector3.new(0, 0, -drift))
	local shown = f.visible and not f.reduced and not f.penHeld
	local fadeIn = Kit.smooth((t - d.born - 0.4) / 0.6)
	d.echo.alpha(if shown then d.echoOpacity * strength * fadeIn else 0)
	local faceLeft = Kit.facingLeft(ctx)
	d.echo.set(((t % ECHO_BAKE) / ECHO_BAKE) * 64, if SOURCE_FACES_RIGHT then faceLeft else not faceLeft)
	local under = pivot:PointToWorldSpace(Vector3.new(centre.X, d.lo.Y, centre.Z - drift))
	d.ringAt.WorldPosition = Vector3.new(under.X, ctx.ground.Position.Y, under.Z)
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.echo then
		d.echo.destroy()
	end
	table.clear(d)
end

return Sig
