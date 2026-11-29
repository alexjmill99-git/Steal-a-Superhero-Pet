-- Release-relative landmarks sampled from A 03:07.42–03:10.83.
local Motion = { tear = 0.26, launch = 0.34, deal = 2.45, stagger = 0.19, flip = 0.25, letterDuration = 2.3 }
local Foil = require(script.Parent.DispatchFoil)
local Fx = require(script.Parent.PackRevealFx)
local Ability = require(script.Parent.PetCardAbility)
local offset = UDim2.fromOffset
local function eased(n)
	return 1 - (1 - math.clamp(n, 0, 1)) ^ 3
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

-- A 03:03.5–03:07.2: the free end curls up while the unbroken rim remains
-- pinned. At 03:07.5 the last corner lets go and the curved piece flies away.
function Motion.wrapper(node, hint, elapsed, pull, opening, reduced, x, y, cw, ch, direction)
	local finishTime = Motion.tear * (1 - pull)
	local advance = if opening then math.clamp(elapsed / math.max(finishTime, 0.001), 0, 1) else 0
	local fraction = pull + (1 - pull) * advance * advance * (3 - 2 * advance)
	local sinceSnap = if opening then math.max(0, elapsed - finishTime) else 0
	local fly = math.clamp(sinceSnap / 0.82, 0, 1)
	local exit = math.clamp((sinceSnap - 1.63) / 0.50, 0, 1)
	node.Visible = exit < 1
	hint.Visible = not opening and pull == 0
	if not node.Visible then
		return
	end
	local recoil = if reduced then 0 else math.sin(sinceSnap * 79) * math.exp(-sinceSnap * 17) * cw * 0.023
	local sway = if reduced
		then 0
		else direction * math.sin(fraction * math.pi) * 3.6 + math.sin(elapsed * 2) * (1 - fraction)
	local enter = if opening or reduced or fraction > 0 then 1 else math.clamp((elapsed - 0.12) / 0.85, 0, 1)
	local swell = 1 + 0.19 * math.sin(math.pi * enter) ^ 2
	node.Size = offset(
		cw * swell * (0.06 + 0.94 * math.abs(math.cos((1 - enter) * 1.5 * math.pi))),
		ch * swell * (0.18 + 0.82 * eased(enter))
	)
	node.Position = offset(x + recoil, y - (1 - enter) * ch * 0.30)
	node.Rotation = sway - (1 - enter) * 24
	node.Body.Position = UDim2.fromScale(0, if reduced then 0 else exit ^ 3 * 1.75 - math.sin(exit * math.pi) * 0.20)
	node.Body.Rotation = if reduced then 0 else -direction * exit * 5
	node.Body.ImageTransparency = if reduced then exit else 0
	node.Seal.Visible = fraction < 0.012
	node.Curl.Visible = not node.Seal.Visible and fly < 1
	if node.Curl.Visible then
		Foil.pose(node.Curl, fraction, direction, if reduced then 0 else fly, if reduced then fly else fly ^ 4)
	end
	local tip = if direction < 0 then 1 - fraction else fraction
	node.Flare.Position = UDim2.fromScale(tip, 0.115)
	local hasSeamLight = Fx.seam(node.SeamLight, fraction, direction, reduced)
	node.Flare.BackgroundTransparency = if hasSeamLight
			or reduced
			or fraction < 0.015
			or fraction >= 1
		then 1
		else 1 - (1 - fly) * math.min(0.74, fraction * 4)
	if hint.Visible then
		local cycle = if reduced then 0.5 else (elapsed * 0.62) % 1
		hint.Position = offset(x + (cycle - 0.5) * cw * 0.78, y - ch * 0.43)
	end
end

function Motion.card(node, elapsed, dealTime, reduced, x, y, target, cw, ch, column, firstX, hovered, hasNiagara, level)
	local launch = if dealTime then math.clamp((dealTime - Motion.launch - (column - 1) * 0.095) / 0.69, 0, 1) else 1
	local slide = if dealTime then eased((dealTime - 2.12) / 0.25) else 1
	local steps = column - 1
	local dealt = steps
	if dealTime then
		dealt = 0
		for i = 1, steps do
			dealt += eased((dealTime - Motion.deal - (i - 1) * Motion.stagger) / 0.29)
		end
	end
	local peel = if elapsed then math.clamp(elapsed / Motion.flip, 0, 1) else 0
	local impact = if elapsed then math.max(0, elapsed - Motion.flip * 0.5) else 0
	local pulse = elapsed ~= nil and elapsed >= Motion.flip * 0.5 and impact < 0.46
	local pop = if pulse and not reduced then math.sin(impact * 22) * math.exp(-impact * 9) * 0.105 else 0
	local arc = math.sin(launch * math.pi)
	local cy = if reduced then y else y - ch * ((1 - launch) * 0.54 + arc * 0.55)
	local lift = if reduced then 0 else hovered
	local scale = (if reduced then 1 else 0.35 + eased(launch) * 0.65) + pop + lift * 0.045
	local face = peel >= 0.5
	local width = if reduced then 1 else math.max(0.014, math.abs(math.cos(peel * math.pi)))
	node.Visible = launch > 0
	local kick = if pulse and not reduced then ch * 0.018 * math.exp(-impact * 16) * math.sin(impact * 91) else 0
	local stride = if steps > 0 then (target - firstX) / steps else 0
	node.Position =
		offset(if reduced then target else x + (firstX - x) * slide + dealt * stride + kick, cy - lift * ch * 0.033)
	node.Size = offset(cw * scale * width, ch * scale)
	node.Rotation = if reduced then 0 else (if column % 2 == 0 then 12 else -15) * (1 - launch) + pop * 15 - lift * 2.5
	node.Front.Visible = face
	node.Back.Visible = not face
	if face then
		local glint = math.clamp(impact / 0.49, 0, 1)
		sheen(node.Front.Face, if reduced then 0 else 0.27 * math.sin(glint * math.pi), glint)
		Ability.pose(node.Front.Face:FindFirstChild("Ability"), level, impact, reduced)
	else
		local dealShine = if reduced then 0 else math.sin(launch * math.pi) * 0.58
		sheen(node.Back, math.max(dealShine, lift * 0.30), if lift > 0 then 0.3 + lift * 0.38 else launch)
	end
	if reduced and elapsed and peel < 1 then
		node.Veil.Visible = true
		node.Veil.BackgroundTransparency = 1 - math.sin(peel * math.pi) * 0.68
	else
		node.Veil.Visible = false
	end
	local burst = node.Burst
	burst.Visible = pulse and not reduced and not hasNiagara
	if burst.Visible then
		local t = impact / 0.46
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

-- A 03:12.75–03:15.75. Letters travel from the face to a shared reading
-- position above the row, linger, then drop away one by one.
function Motion.letters(node, rarity, elapsed, reduced, x, y, target, ch)
	local age = if elapsed then elapsed - Motion.flip / 2 else -1
	node.Visible = age >= 0 and age < Motion.letterDuration
	if not node.Visible then
		return
	end
	local count = #rarity + 1
	for i = 1, count do
		local glyph = node["Letter" .. i]
		local t = age - (i - 1) * (if reduced then 0 else 0.036)
		local travel = if reduced then 1 else eased(t / 0.46)
		local drop = math.clamp((t - 1.55) / 0.49, 0, 1)
		local spread = (i - (count + 1) / 2) * ch * 0.096
		glyph.Visible = t >= 0 and drop < 1
		glyph.Position = offset(
			target + (x + spread - target) * travel,
			y - ch * (0.62 * travel + 0.32 * math.sin(math.pi * travel)) + (if reduced then 0 else ch * drop ^ 2)
		)
		glyph.Rotation = if reduced then 0 else (1 - travel) * -40 + drop * (i % 3 - 1) * 80
		glyph.TextTransparency = drop
		glyph.Ink.Transparency = drop
	end
end

return Motion
