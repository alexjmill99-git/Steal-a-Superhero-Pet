-- Owner-approved pack opening v2 (29 Nov 2026). The beats still follow A 03:00–03:16, but the deal
-- is deliberately shorter than the reference (cards are in hand about 1.7 s after the snap, was 3.1 s),
-- nothing stops dead, and the reveal scales with rarity. Times are seconds after the hit-stop.
local Motion = {
	tear = 0.26, -- a tap finishes the remaining peel in this long
	hitStop = 0.05, -- the frame holds this long when the last corner lets go
	launch = 0.08, -- first card leaves the mouth
	launchGap = 0.07,
	rise = 0.40,
	deal = 0.78, -- first card leaves the fan for its column
	stagger = 0.084,
	landing = 0.33,
	settle = 0.46,
	drop = 0.52, -- the empty wrapper starts to fall
	letterDuration = 2.3,
	encoreDuration = 2.95,
	newStamp = 0.12,
}
local Native = require(game.ReplicatedStorage.Shared.Pets.NativePetRig)
local Foil = require(script.Parent.DispatchFoil)
local Fx = require(script.Parent.PackRevealFx)
local Ability = require(script.Parent.PetCardAbility)
local offset = UDim2.fromOffset
local function eased(n)
	return 1 - (1 - math.clamp(n, 0, 1)) ^ 3
end
local function smooth(n)
	n = math.clamp(n, 0, 1)
	return n * n * (3 - 2 * n)
end
local function back(n, overshoot)
	n = math.clamp(n, 0, 1) - 1
	return 1 + n * n * ((overshoot + 1) * n + overshoot)
end
Motion.smooth, Motion.back, Motion.eased = smooth, back, eased

-- Reveal weight: 1 quick (Common, Uncommon), 2 Rare and Epic, 3 Legendary and above.
local tiers = { Common = 1, Uncommon = 1, Rare = 2, Epic = 2 }
-- On a charged card, wind back once before turning edge-on. The face, lettering,
-- voice and pet all start on the same release, including after a slow frame.
local plans = {
	Common = { lead = 0.08, turn = 0.36, pop = 0.085 },
	Rare = { lead = 0.14, close = 0.21, hold = 0.10, open = 0.20, pop = 0.11 },
	Epic = { lead = 0.39, close = 0.22, hold = 0.20, open = 0.19, pop = 0.13, rock = 0.33 },
	Legendary = { lead = 0.65, close = 0.27, hold = 0.34, open = 0.19, pop = 0.16, rock = 0.55 },
}
local function planFor(rarity)
	return plans[rarity] or (if rarity == "Uncommon" then plans.Common else plans.Legendary)
end
function Motion.tier(rarity)
	return tiers[rarity] or 3
end
function Motion.faceAt(rarity)
	local plan = planFor(rarity)
	return if plan.hold then plan.lead + plan.close + plan.hold else plan.lead + plan.turn * 0.5
end
function Motion.flipEnd(rarity)
	local plan = planFor(rarity)
	return if plan.hold then Motion.faceAt(rarity) + plan.open else plan.lead + plan.turn
end
function Motion.edgeAt(rarity)
	local plan = planFor(rarity)
	return if plan.hold then plan.lead + plan.close else nil
end
-- Widen the intervals toward the final landing. Sound and ghost poses use the same clock.
function Motion.slide(column)
	local n = column - 1
	return Motion.deal + Motion.stagger * n + 0.008 * n * (n - 1)
end

-- Seconds after the hit-stop until `count` dealt cards have settled.
function Motion.dealt(count)
	return Motion.slide(math.max(1, count)) + Motion.settle + 0.2
end

local function sheen(container, strength, progress)
	local artwork = container:FindFirstChild("Artwork")
	local light = artwork and artwork:FindFirstChild("Sheen")
	if light then
		light.BackgroundTransparency = 1 - strength
		if strength > 0 then
			light.Spectrum.Offset = Vector2.new(-0.8 + 1.6 * progress, 0)
		end
	end
end
Motion.sheen = sheen

-- A 03:03.5–03:07.2: the free end curls up while the unbroken rim remains pinned. The wrapper
-- leans and stretches toward the pull, trembles through the last half, and on release squashes,
-- stretches and falls away while the cards rise behind it.
-- `pull` is the smoothed pull, `velocity` its rate per second and `clock` free-running seconds.
function Motion.wrapper(node, hint, elapsed, pull, opening, reduced, x, y, cw, ch, direction, velocity, clock)
	local finishTime = Motion.tear * (1 - pull)
	local advance = if opening then math.clamp(elapsed / math.max(finishTime, 0.001), 0, 1) else 0
	local fraction = pull + (1 - pull) * advance * advance * (3 - 2 * advance)
	local sinceSnap = if opening then elapsed - finishTime else -1
	local snapped = sinceSnap >= 0
	local tau = math.max(0, sinceSnap - Motion.hitStop)
	local fly = math.clamp(tau / 0.7, 0, 1)
	local drop = math.clamp((tau - Motion.drop) / 0.5, 0, 1)
	node.Visible = drop < 1
	hint.Visible = not opening and pull == 0
	if hint.Visible then
		local cycle = if reduced then 0.5 else (elapsed * 0.62) % 1
		hint.Position = offset(x + (smooth(cycle) - 0.5) * cw * 0.8, y - ch * 0.43)
		hint.ImageTransparency = if reduced then 0 else 1 - math.sin(cycle * math.pi) ^ 0.5
	end
	if not node.Visible then
		return
	end
	local enter = if opening or reduced or fraction > 0 then 1 else eased((elapsed - 0.12) / 0.85)
	local land = elapsed - 0.97
	local squash = if reduced or opening or land <= 0 then 0 else math.exp(-land * 8) * math.sin(land * 21) * 0.075
	-- Tension holds until the snap, then lets go over a few frames.
	local held = if reduced then 0 elseif snapped then math.exp(-tau * 16) else 1
	local swell = 1 + 0.16 * math.sin(math.pi * enter) ^ 2
	local sx = swell * (0.06 + 0.94 * math.abs(math.cos((1 - enter) * 1.5 * math.pi))) * (1 + squash)
	local sy = swell * (0.18 + 0.82 * enter) * (1 - squash)
	sx *= 1 + 0.065 * fraction ^ 2 * held
	sy *= 1 - 0.046 * fraction ^ 2 * held
	local idle = if reduced then 0 else 1 - fraction
	local px = x + direction * cw * 0.03 * fraction * held + math.clamp(velocity, -3, 3) * cw * 0.016 * held
	local py = y - (1 - enter) * ch * 0.30 + math.sin(clock * 1.9) * ch * 0.008 * idle * enter + ch * 0.5 * squash
	local rotation = -(1 - enter) * 24 + math.sin(clock * 1.3) * 0.9 * idle + direction * 4.6 * smooth(fraction) * held
	if fraction > 0.5 and not snapped and not reduced then
		local strain = (fraction - 0.5) * 2
		px += math.sin(clock * 188) * cw * 0.0056 * strain
		py += math.cos(clock * 163) * ch * 0.0025 * strain
	end
	if snapped and not reduced then
		local wave = math.sin(tau * 20) * math.exp(-tau * 6)
		sx *= 1 + 0.075 * wave
		sy *= 1 - 0.11 * wave
		py += ch * (0.078 * wave)
		py += ch * (1.62 * drop ^ 2.2 - 0.05 * math.sin(drop * math.pi))
		rotation -= direction * (6 * wave + 14 * drop ^ 1.5)
	end
	node.Size = offset(cw * sx, ch * sy)
	node.Position = offset(px, py)
	node.Rotation = rotation
	node.Body.ImageTransparency = if reduced then drop else 0
	node.Shadow.Visible = not reduced
	-- The flat seal hands over to the first curl poses without a swap.
	local finish = node:FindFirstChild("Finish")
	if finish then finish.Visible = fraction < 0.04 and not snapped end
	node.Seal.Visible = fraction < 0.04
	node.Seal.ImageTransparency = math.clamp(fraction / 0.04, 0, 1)
	if fraction > 0 and fly < 1 then
		Foil.pose(node, fraction, direction, if reduced then 0 else fly, if reduced then fly else fly ^ 3)
	else
		Foil.hide(node, fly >= 1)
	end
	for i, lag in { 0.025, 0.05 } do
		local at = fly - lag
		Foil.ghost(node["Ghost" .. i], direction, if reduced or fly >= 1 then 0 else math.max(0, at), 1 - (0.36 - 0.14 * i) * (1 - fly ^ 3))
	end
	Fx.seam(node.SeamLight, if snapped then 1 else fraction, direction, reduced)
	Fx.tear(node.Leak, node.Sparks, fraction, direction, velocity, clock, if snapped then tau else nil, reduced)
	-- A sheen crosses the sealed pack when it lands, then every 2.6 s while it waits.
	local sweep = if pull == 0 and not opening and not reduced then ((elapsed - 1.02) % 2.6) / 0.55 else 1
	local light = node.Sheen
	light.BackgroundTransparency = if sweep < 1 and elapsed > 1.02 then 1 - 0.5 * math.sin(sweep * math.pi) else 1
	light.Spectrum.Offset = Vector2.new(-0.8 + 1.6 * sweep, 0)
	node.Flash.BackgroundTransparency = if snapped and sinceSnap < Motion.hitStop and not reduced then 0.62 else 1
end

-- Where a dealt card is `tau` seconds after the hit-stop: it rises out of the mouth into a fan
-- behind the wrapper, hangs, then travels to its column with a small overshoot.
function Motion.dealPose(tau, column, count, x, y, target, cw, ch)
	local spread = column - (count + 1) / 2
	local from = Motion.launch + (column - 1) * Motion.launchGap
	local rise = math.clamp((tau - from) / Motion.rise, 0, 1)
	local up = eased(rise)
	local arc = math.sin(math.pi * rise)
	local startY = y - ch * 0.05
	local cx = x + spread * cw * (0.43 * up + 0.06 * arc)
	local cy = startY + (y - ch * 0.375 - startY) * up + math.sin((tau - from) * 5) * ch * 0.0095 * up
	cy += ch * (0.036 * spread ^ 2 * up - 0.063 * arc)
	local scale, rotation = 0.62 + 0.18 * up, spread * (12 * up + 4 * arc)
	local leave = Motion.slide(column)
	local k = math.clamp((tau - leave) / Motion.settle, 0, 1)
	if k > 0 then
		local reach, settle = back(k, 1.9), eased(k)
		cx += (target - cx) * reach
		cy += (y - cy) * reach
		scale += (1 - scale) * settle
		rotation *= 1 - reach
		local landed = tau - leave - Motion.landing
		if landed > 0 then
			scale *= 1 + 0.065 * math.sin(landed * 26) * math.exp(-landed * 11)
		end
	end
	return cx, cy, scale, rotation, tau >= from, tau >= leave
end

-- `elapsed` is seconds since the card was clicked; `dealTime` seconds after the hit-stop while the
-- deal runs. `lift` (0–1) is the sprung hover, `tilt` (-0.5–0.5) leans the card to the pointer.
function Motion.card(node, ghosts, elapsed, dealTime, reduced, x, y, target, cw, ch, column, count, lift, tilt, hasNiagara, draw, clock)
	local rarity = draw.rarity
	local tier = Motion.tier(rarity)
	local plan = planFor(rarity)
	local cx, cy, scale, rotation, shown, front = target, y, 1, 0, true, true
	if dealTime and not reduced then
		cx, cy, scale, rotation, shown, front = Motion.dealPose(dealTime, column, count, x, y, target, cw, ch)
		for i, ghost in ghosts do
			local gx, gy, gs, gr, visible = Motion.dealPose(dealTime - i / 90, column, count, x, y, target, cw, ch)
			ghost.Visible = visible and math.abs(gx - cx) + math.abs(gy - cy) > 5
			if ghost.Visible then
				ghost.Position, ghost.Size, ghost.Rotation = offset(gx, gy), offset(cw * gs, ch * gs), gr
				ghost.ZIndex = if front then 4 else 2
			end
		end
	else
		for _, ghost in ghosts do
			ghost.Visible = false
		end
	end
	node.Visible = shown
	-- Cards rise behind the wrapper; it falls away to show them.
	node.ZIndex = if not front then 2 elseif elapsed and tier == 3 then 7 elseif elapsed and rarity == "Epic" then 5 else 4
	local glow, slit, width, face = 0, 0, 1, false
	local pulse = 0.78 + 0.22 * math.sin(clock * (3 + tier * 2.4))
	local strength = if tier == 1 then 0.38 elseif tier == 2 then 0.72 else 1
	if not dealTime and not reduced and not elapsed then
		cy += math.sin(clock * 1.8 + column * 1.1) * ch * 0.007
	end
	local impact = if elapsed then elapsed - Motion.faceAt(rarity) else -1
	if lift > 0 and not reduced then
		cy -= lift * ch * 0.035
		scale *= 1 + 0.05 * lift
		rotation += tilt * 7 * lift
		if tier == 3 and not elapsed then
			cx += math.sin(clock * 61) * ch * 0.002 * lift
			cy += math.cos(clock * 53) * ch * 0.0017 * lift
		end
	end
	glow = lift * strength * pulse
	if elapsed and reduced then
		face = impact >= 0
		glow = if face then strength * math.exp(-impact * 4) else strength
	elseif elapsed and plan.hold then
		if elapsed < plan.lead then
			local charge = elapsed / plan.lead
			local wind = math.sin(math.pi * smooth(charge))
			local rock = (plan.rock or 0) * wind
			local raised = smooth(charge)
			scale *= 1 + 0.10 * raised + 0.08 * rock
			width = 1 - rock
			cy -= ch * (0.055 * raised + 0.045 * rock) * (1 - lift)
			rotation -= 11 * rock
			cx += math.sin(clock * 87) * ch * 0.005 * charge ^ 2
			glow = strength * (0.4 + 1.3 * raised + 1.4 * rock)
		else
			local turn = elapsed - plan.lead
			local peel = if turn < plan.close
				then 0.5 * smooth(turn / plan.close)
				elseif turn < plan.close + plan.hold then 0.5
				else 0.5 + 0.5 * eased((turn - plan.close - plan.hold) / plan.open)
			face = impact >= 0
			width = math.max(0.02, math.abs(math.cos(peel * math.pi)))
			local after = math.max(0, impact)
			local settle = smooth(after / 0.5)
			-- Keep the edge high through the pause, drive the face down as it opens.
			cy += ch * 0.054 * math.sin(math.pi * math.min(1, after / 0.32))
			scale *= 1.10 + (if face then plan.pop * math.exp(-after * 9) * math.cos(after * 20) else 0) - 0.10 * settle
			cy -= ch * 0.055 * (1 - settle)
			glow = strength * (if face then 1.2 * math.exp(-after * 2.5) + 0.35 * (1 - smooth((after - 1.6) / 0.8)) else 1.8)
			local held = smooth((turn - plan.close) / plan.hold)
			slit = if face then 0 else smooth((turn / plan.close - 0.45) / 0.55) * (0.5 + 0.5 * held)
			if not face then
				scale *= 1 - 0.055 * held
				cy -= ch * 0.018 * held
			end
		end
	elseif elapsed then
		if elapsed < plan.lead then
			local dip = smooth(elapsed / plan.lead)
			scale *= 1 - 0.04 * dip
			cy += ch * 0.012 * dip
			glow = math.max(glow, strength * dip)
		else
			local turn = elapsed - plan.lead
			local peel = smooth(turn / plan.turn)
			cy += ch * (0.012 * (1 - peel) - 0.038 * math.sin(peel * math.pi))
			face = peel >= 0.5
			width = math.max(0.02, math.abs(math.cos(peel * math.pi)))
			local after = math.max(0, impact)
			scale *= 0.96 + 0.04 * math.clamp(turn / (plan.turn * 0.5), 0, 1)
				+ (if face then plan.pop * math.exp(-after * 10) * math.cos(after * 22) else 0)
			glow = if face then strength * (1.3 * math.exp(-after * 4) + (if tier == 2 then 0.25 else 0)) else strength * 1.3
			slit = if tier == 2 and not face then 0.6 else 0
		end
	end
	node.Position = offset(cx, cy)
	node.Size = offset(cw * scale * width, ch * scale)
	node.Rotation = rotation
	node.Front.Visible = face
	node.Back.Visible = not face
	-- The shadow slides out from under a lifted card.
	local height = math.max(0, scale - 1) * 6 + lift * 0.4
	node.Shadow.Visible = width > 0.3 and not dealTime
	node.Shadow.Position = UDim2.new(0.5, cw * (0.018 + 0.03 * height), 0.5, ch * (0.028 + 0.05 * height))
	local rim = node.Glow
	rim.Visible = glow > 0.01
	if rim.Visible then
		rim.Near.Edge.Transparency = 1 - math.min(1, glow) * 0.9
		rim.Mid.Edge.Transparency = 1 - math.min(1, glow) * 0.5
		rim.Far.Edge.Transparency = 1 - math.min(1.6, glow) * 0.22
	end
	node.Slit.Visible = slit > 0
	if slit > 0 then
		node.Slit.Size = offset(ch * 0.05 * slit, ch * scale * (1.2 + 0.5 * slit))
		node.Slit.BackgroundTransparency = 1 - slit
	end
	if face then
		local glint = math.clamp(impact / 0.49, 0, 1)
		sheen(node.Front.Face, if reduced then 0 else 0.27 * math.sin(glint * math.pi), glint)
		Ability.pose(node.Front.Face:FindFirstChild("Ability"), draw.level, impact, reduced)
		local badge = node.Front.Face:FindFirstChild("New")
		if badge then
			-- The NEW badge stamps down just after the face lands.
			local since = impact - Motion.newStamp
			local stamp = if reduced or since <= 0 then 1 else 1 + 0.9 * math.exp(-since * 14) * math.cos(since * 9)
			badge.Visible = since > 0 or reduced
			badge.Size = UDim2.fromScale(0.24 * stamp, 0.075 * stamp)
		end
	else
		sheen(node.Back, if reduced then 0 else lift * 0.30, 0.3 + lift * 0.38)
	end
	if reduced and elapsed and impact < 0.12 and impact > -0.12 then
		node.Veil.Visible = true
		node.Veil.BackgroundTransparency = 0.32 + 0.68 * math.abs(impact) / 0.12
	else
		node.Veil.Visible = false
	end
	local burst = node.Burst
	local pulseTime = impact
	burst.Visible = face and pulseTime < 0.46 and not reduced and not hasNiagara
	if burst.Visible then
		local t = pulseTime / 0.46
		local diameter = ch * (0.72 + 0.68 * eased(t))
		burst.Size = offset(diameter, diameter)
		burst.Ring.Edge.Transparency = t
		local halo = burst:FindFirstChild("Halo")
		if halo then
			halo.Rotation = t * 27
			halo.Size = UDim2.fromScale(1.9 * (1 - t ^ 3), 1.9 * (1 - t ^ 3))
		end
		for _, spark in burst:GetChildren() do
			if spark:IsA("ImageLabel") then
				spark.ImageTransparency = t * t
			end
		end
	end
end

-- A 03:12.75–03:15.75. The caption travels from the card to the space above the row,
-- holds, then fades. `age` is seconds since the face showed.
function Motion.captionDuration(rarity)
	return if Motion.tier(rarity) == 3 then Motion.encoreDuration + 0.32 else Motion.letterDuration
end

local function fadeText(node, alpha)
	for _, stamp in { node.Print, node.Depth } do
		stamp.TextTransparency = alpha
		stamp.Ink.Transparency = alpha
	end
end

function Motion.letters(node, rarity, age, reduced, x, y, target, ch)
	age = age or -1
	local duration = Motion.captionDuration(rarity)
	node.Visible = age >= 0 and age < duration
	if not node.Visible then return end
	local heavy = Motion.tier(rarity) == 3
	local travel = if reduced then 1 else eased(age / (if heavy then 0.32 else 0.27))
	local drop = smooth((age - duration + 0.66) / 0.35)
	local height = if heavy then y * 0.19 else y - ch * 0.66
	node.Position = offset(target + (x - target) * travel, y + (height - y) * travel)
	local punch = if reduced then 0 else math.max(0, age - 0.12)
	local bounce = math.sin(punch * 22) * math.exp(-punch * 8)
	node.Punch.Scale = (0.36 + 0.64 * travel + 0.29 * bounce) * (if heavy then 1 else 0.84)
	node.Rotation = if reduced then 0 else -3 - 14 * (1 - travel) + 3 * bounce
	fadeText(node, drop)
end

-- Rise through the card, turn into the camera, then fold back to the printed face.
function Motion.encore(stage, actor, age, sourceX, x, y, h, color, reduced, dt)
	local arrive = eased(age / 0.78)
	local retreat = smooth((age - (Motion.encoreDuration - 0.57)) / 0.57)
	local lift = arrive * (1 - retreat)
	local arc = math.sin(math.pi * math.clamp(age / 0.92, 0, 1))
	local strength = smooth(age / 0.13) * (1 - retreat)
	local position = offset(sourceX + (x - sourceX) * lift, y - h * (0.025 * arc + 0.072 * lift))
	stage.Visible = true
	stage.Shade.BackgroundTransparency = 1 - strength * (if reduced then 0.32 else 0.7)
	stage.Pet.ImageTransparency = 1 - strength
	local title = smooth((age - 0.50) / 0.25) * (1 - retreat)
	fadeText(stage.Title, 1 - title)
	stage.Title.Punch.Scale = if reduced then 1 else 0.8 + 0.2 * back(title, 2)
	if reduced then
		position = offset(x, y - h * 0.072)
	end
	local theme = actor.theme
	local blend = smooth((age - 0.16) / 0.55)
	stage.Corona.Position = position
	stage.Corona.ImageColor3 = color:Lerp(theme.second, blend)
	Fx.corona(stage.Corona, age, strength, reduced)
	stage.Halo.ImageColor3 = color:Lerp(theme.main, blend)
	stage.Halo.ImageTransparency = 1 - 0.8 * strength
	stage.Halo.Size = offset(h * 1.5, h * 1.18)
	stage.Pet.Position, stage.Halo.Position = position, position
	stage.Rays.Position, stage.Stars.Position = position, position
	stage.Rays.ImageColor3, stage.Stars.ImageColor3 = color, color
	Fx.card(stage.Rays, stage.Stars, "Legendary", age - 0.14, reduced)
	local yaw = if reduced then 0.55 else -1.2 + 1.48 * arrive + 0.52 * smooth(age / 2.45) + retreat
	local distance = if reduced then 3.1 else 2.67 + 5 * (1 - lift) - 0.35 * arc + 0.27 * smooth((age - 0.54) / 0.42)
	-- Leave room above taller rigs for horns under the rarity caption.
	distance += 0.28 * smooth((actor.aim.Y / actor.extent - 0.34) / 0.15)
	local aim = actor.aim
	local ray = Vector3.new(math.sin(yaw), 0.21 + (if reduced then 0 else arc * 0.12), -math.cos(yaw))
	actor.camera.CFrame = CFrame.lookAt(aim + ray.Unit * actor.extent * distance, aim)
	if actor.rig and not reduced then
		local motion = actor.rig.motion
		local reach = math.sin(age * 5) * math.exp(-age * 1.5)
		motion.Body = CFrame.Angles(0.16 * reach, 0, 0)
		motion.Head = CFrame.Angles(-0.3 * reach, 0.16 * math.sin(age * 2.8), 0)
		motion.Tail = CFrame.Angles(0, 0.45 * math.sin(age * 3.6), 0)
		for _, side in { "L", "R" } do
			motion["Fore" .. side] = CFrame.Angles(0.65 * reach, 0, 0)
			motion["Hind" .. side] = CFrame.Angles(-0.36 * reach, 0, 0)
			motion["Wing" .. side] = CFrame.Angles(0, 0, (if side == "L" then 1 else -1) * 0.48 * math.sin(age * 6))
		end
		Native.Pose(actor.rig, CFrame.identity, 0, actor.world)
	end
	Fx.showTheme(stage, actor, age, dt, h, strength, reduced)
end

return Motion
