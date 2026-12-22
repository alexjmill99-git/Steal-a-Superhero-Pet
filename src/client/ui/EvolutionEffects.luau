-- Timelines for a committed receipt. All times below are in presentation seconds.
-- The four flipbooks come from /Game/FeedbackVFX/EvolutionTiers, captured at cell centers.
local RS = game:GetService("ReplicatedStorage")
local React = require(RS.Packages.React)
local Sound = require(script.Parent.Parent.feedback.Sound)
local Pack = require(script.Parent.PackRevealFx)
local Aura = require(RS.Shared.PetAuraArt).Flipbook
local Evolution = require(RS.Shared.Pets.Evolution)
local Cards = require(script.Parent.EvolutionCards)
local e, rgb, offset = React.createElement, Color3.fromHex, UDim2.fromOffset
local center = Vector2.new(0.5, 0.5)
local Effects = {}
-- UE 5.8.4 /Game/FeedbackVFX/EvolutionImpact/Take03/NS_EvoImpact.
-- Frame 2 is contact. The hollow center clears before the pet enters.
local impact = "rbxassetid://109309756473832"
local tiers = {
	[2] = {
		hit = 0.91,
		hold = 0.88,
		tint = rgb("FFB540"),
		size = 1.00,
		fps = 30,
		lead = 6,
		still = 21,
		pages = { "rbxassetid://138240918395426", "rbxassetid://90787205085913" },
	},
	[3] = {
		hit = 1.21,
		hold = 1.22,
		tint = rgb("42E7FF"),
		size = 1.16,
		fps = 24,
		lead = 8,
		still = 16,
		pages = { "rbxassetid://133340422709078", "rbxassetid://84870861544229" },
	},
	[4] = {
		hit = 1.83,
		hold = 1.50,
		tint = rgb("CE83FF"),
		size = 1.28,
		fps = 24,
		lead = 18,
		still = 27,
		pages = { "rbxassetid://107251939426685", "rbxassetid://138161592315981", "rbxassetid://130338948288193" },
	},
	[5] = {
		hit = 2.65,
		hold = 2.18,
		tint = rgb("FFBA4A"),
		size = 1.30,
		fps = 24,
		lead = 12,
		still = 26,
		pages = { "rbxassetid://129944546498422", "rbxassetid://119274682330224", "rbxassetid://135756689920730" },
	},
}
local function unit(t)
	return math.clamp(t, 0, 1)
end
local function out(t)
	return 1 - (1 - unit(t)) ^ 3
end
local function arc(t)
	return math.sin(unit(t) * math.pi)
end
local function window(t, start, fadeIn, stop, fadeOut)
	return unit((t - start) / fadeIn) * unit((stop - t) / fadeOut)
end

-- Give the strongest result the score. Earlier ranks are beats on its card, never
-- extra blocking scenes. Multiple recipients play in parallel without stacking audio.
function Effects.timeline(row)
	local rank = row.toLevel
	local art = tiers[rank]
	local count = #row.steps - 1
	local hit = art.hit + 0.26 * count
	local beats, waves = {}, {}
	local start, slots = 0, 0
	for i, level in row.steps do
		local at = if i > count then hit else i * 0.60
		local copies = Evolution.Cost(level - 1)
		slots = math.max(slots, copies)
		beats[level] = at
		waves[i] = { level = level, start = start, hit = at, lock = if i > count then 0.15 else 0.065, copies = copies }
		start = at
	end
	return {
		rank = rank,
		art = art,
		hit = hit,
		clash = hit - 0.15,
		finish = hit + art.hold,
		beats = beats,
		waves = waves,
		slots = slots,
	}
end

local scores = {
	[2] = {
		{ 0, "PackEject", 0.65, 1.22 },
		{ -0.17, "CardFlipCommon", 0.52, 1.28 },
		{ 0, "EvolveBurst", 0.96, 1.16 },
		{ 0.21, "LevelChime", 1.1, 1.2 },
	},
	[3] = {
		{ 0, "PackArrival", 0.50, 1.04 },
		{ -0.92, "PackDrumroll", 0.58, 1.12 },
		{ -0.31, "PortalWhoosh", 0.42, 1.22 },
		{ 0, "LegendaryFlip", 0.78, 1.06 },
		{ 0.18, "LevelPillar", 0.54, 1.12 },
	},
	[4] = {
		{ 0, "GateOpen", 0.47, 1.18 },
		{ -1.38, "BankSeal", 0.65, 0.81 },
		{ -0.90, "FusionConfirm", 0.71, 1.06 },
		{ -0.54, "LegendaryTell", 0.63, 1.2 },
		{ 0, "MythicFlip", 0.76, 0.91 },
		{ 0.22, "EvolveBurst", 0.92, 1.13 },
		{ 0.63, "AuraUnlock", 0.51, 1.22 },
	},
	[5] = {
		{ 0, "ShrineUnlock", 0.74, 0.90 },
		{ -2.15, "FusionConfirm", 0.59, 0.79 },
		{ -1.65, "RebirthReady", 0.83, 0.82 },
		{ -1.13, "PackDrumroll", 0.74, 0.93 },
		{ -0.73, "LegendaryTell", 0.67, 0.91 },
		{ -0.27, "HitStop", 0.47, 0.78 },
		{ 0, "CineFinal", 0.83, 0.93 },
		{ -0.24, "Rebirth", 0.91, 1.05 },
		{ 0.35, "VictorySting", 1.05, 1 },
		{ 0.74, "EvolveBurst", 0.71, 1.15 },
		{ 1.21, "LevelChime", 1.25, 1.33 },
	},
}
local function unlock(plan, i)
	return plan.hit + (if plan.rank == 5 then 0.68 elseif plan.rank == 4 then 0.51 else 0.34) + (i - 1) * 0.29
end
Effects.unlock = unlock
function Effects.play(plan, rows)
	local layers = {}
	local function add(at, cue, volume, pitch)
		table.insert(layers, { at = at, cue = cue, volume = volume, pitch = pitch })
	end
	for i, note in scores[plan.rank] do
		add(if i == 1 then 0 else plan.hit + note[1], note[2], note[3], note[4])
	end
	for rank, at in plan.beats do
		if rank < plan.rank then
			add(at, "StreakTick", 0.78, 0.67 + rank * 0.18)
		end
	end
	for _, wave in plan.waves do
		add(wave.start + 0.04, "CardDeal", 0.46, 1 + 0.055 * wave.level)
		if wave.copies > 1 then
			add(wave.hit - 0.33, "PackToss", 0.52, 1.35 - 0.075 * wave.level)
		end
	end
	add(plan.clash, "PaletteEarthImpactTail", if plan.rank >= 4 then 1.0 else 0.73, 1.38 - 0.094 * plan.rank)
	local hasMove = false
	for _, row in rows do
		if #row.moves > 0 then
			hasMove = true
		end
	end
	if hasMove then
		add(unlock(plan, 1), "MoveUnlock", 0.95, if plan.rank == 5 then 1.15 else 1)
	end
	return Sound.PlayLayers(layers)
end
function Effects.warm(images)
	table.insert(images, impact)
	for _, art in tiers do
		for _, id in art.pages do
			table.insert(images, id)
		end
	end
	for _, id in { Aura.Sparkle, Aura.RingThin, Aura.GlassGlint, Aura.Confetti } do
		table.insert(images, id)
	end
	local cues = { "MoveUnlock", "StreakTick", "CardDeal", "PackToss", "PaletteEarthImpactTail" }
	for _, score in scores do
		for _, note in score do
			table.insert(cues, note[2])
		end
	end
	Sound.Preload(cues, images)
end

local function sprite(id, z, tint, cell)
	return e(
		"ImageLabel",
		{
			BackgroundTransparency = 1,
			AnchorPoint = center,
			Visible = false,
			Image = id,
			ImageColor3 = tint,
			ImageRectSize = Vector2.new(cell, cell),
			ZIndex = z,
		},
		if cell == 256
			then {
				-- Keep the footprint and name readable under the lower edge of the shockwave.
				Fade = e("UIGradient", {
					Rotation = 90,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.67, 0),
						NumberSequenceKeypoint.new(0.75, 0.48),
						NumberSequenceKeypoint.new(0.84, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}
			else nil
	)
end
-- The shared shock fronts stay below the pets. The brief collision and
-- individual travelling highlights sit in front of their own print.
function Effects.build(layers, nodes, row)
	local rank = row.toLevel
	local tint = tiers[rank].tint
	nodes.Clash = sprite(impact, 6, nil, 256)
	for _, level in row.steps do
		for page, id in tiers[level].pages do
			layers["Take" .. level .. "_" .. page] = sprite(id, 5, nil, 256)
		end
	end
	if rank >= 3 then
		for i = 1, 3 do
			layers["Front" .. i] = Pack.snapSprite(0, 0, 1)
		end
	end
	if rank >= 4 then
		for i = 1, 2 do
			layers["Orbit" .. i] = sprite(Aura.RingThin, 4, tint, 128)
		end
	end
	local count = if rank == 5 then 24 else 10
	for i = 1, count do
		local sheet = if rank == 4 then Aura.GlassGlint elseif rank == 5 and i > 12 then Aura.Confetti else Aura.Sparkle
		nodes["Glint" .. i] = sprite(sheet, 6, if i % 2 == 0 then tint else nil, 128)
	end
end

local function position(node, x, y, w, h, angle, strength)
	node.Visible = strength > 0.01
	if node.Visible then
		node.Position = offset(x, y)
		node.Size = offset(w, h)
		node.Rotation = angle
		node.ImageTransparency = 1 - unit(strength)
	end
end
local function motif(node, x, y, w, h, angle, strength, phase)
	position(node, x, y, w, h, angle, strength)
	if node.Visible then
		local index = math.floor((phase % 1) * 64)
		node.ImageRectOffset = Vector2.new(index % 8 * 128, math.floor(index / 8) * 128)
	end
end
local function take(lights, level, x, y, size, frame, alpha)
	local selected = math.floor(frame / 16) + 1
	local cell = math.floor(frame) % 16
	for page in tiers[level].pages do
		local node = lights["Take" .. level .. "_" .. page]
		local relative = frame - (page - 1) * 16
		if selected == page and alpha > 0 then
			position(node, x, y, size, size, 0, alpha)
			node.ImageRectOffset = Vector2.new(cell % 4 * 256, math.floor(cell / 4) * 256)
		elseif selected < page and relative >= -9 and alpha > 0 then
			-- PreloadAsync alone doesn't make an invisible label render-ready.
			-- Prime the correct mip before release, then overlap each seam by two
			-- cells. A slow renderer can still show the departing crest on a swap.
			local opacity = if page > 1 then unit((relative + 2) / 2) * alpha else 0
			position(node, x, y, size, size, 0, math.max(0.015, opacity))
			node.ImageRectOffset = Vector2.zero
		elseif relative >= 16 and relative < 18 and page < #tiers[level].pages then
			position(node, x, y, size, size, 0, (18 - relative) * 0.5 * alpha)
			node.ImageRectOffset = Vector2.new(768, 768)
		else
			node.Visible = false
		end
	end
end

-- The card falls onto its edge, rebounds, or is drawn inward according to its final rank.
local function printPose(plan, time, side)
	local rank = plan.rank
	local t = time - plan.hit
	local ease = out(time / 0.39)
	local size, tilt, dy = 1, 0, 0
	if rank == 2 then
		dy = -0.063 * arc(time / 0.59) + 0.034 * arc((time - 0.48) / 0.23)
		tilt = -22 * (1 - ease) + 12 * arc(time / 0.61)
		size = 1 + 0.12 * arc(time / 0.52)
	elseif rank == 3 then
		dy = 0.075 * arc((t + 0.57) / 0.57)
		tilt = -28 * (1 - ease) + 9 * arc((t + 1.04) / 0.65)
		size = 1.08 - 0.29 * arc((t + 0.69) / 0.85)
	elseif rank == 4 then
		local a, b = arc((t + 1.48) / 0.52), arc((t + 0.96) / 0.49)
		tilt = 32 * (1 - ease) - 19 * a + 22 * b - 12 * unit((t + 0.52) / 0.4)
		dy = -0.047 * a + 0.032 * b
		size = 1 + 0.17 * (a + b) - 0.19 * unit((t + 0.55) / 0.4)
	else
		local lift = unit((t + 2.28) / 1.65)
		dy = 0.055 * (1 - ease) - 0.077 * lift + 0.082 * out((t + 0.55) / 0.36)
		size = 1.02 + 0.18 * lift - 0.58 * out((t + 0.61) / 0.51)
		tilt = 36 * (1 - ease) - 10 * math.sin(lift * math.pi) + 5 * arc((t + 0.63) / 0.35)
	end
	local snap = unit((t + 0.18) / 0.18)
	return math.max(0.015, (0.18 + 0.82 * ease) * size * (1 - snap ^ 3)), tilt * side, dy
end

-- The owned card stays in the shot. Every other face is one spendable copy
-- charged by this step. A jump reuses the same slots for the next orbit.
local turns = { [2] = 0.44, [3] = 0.70, [4] = 1.01, [5] = 1.42 }
local function copyOrbit(wave, time, side, w, h)
	local duration = wave.hit - wave.start
	local age = time - wave.start
	local gather = out(age / math.min(0.37, duration * 0.36))
	local lock = wave.lock
	local spin = unit(age / (duration - lock))
	local close = unit(1 - (wave.hit - time - lock) / math.min(0.47, duration * 0.39))
	local radius = (1 + 0.19 * (1 - gather)) * (1 - close ^ 2)
	local speed = math.min(turns[wave.level], duration * 0.72)
	local angle = side * math.pi * 2 * speed * (0.18 * spin + 0.54 * spin ^ 2 + 0.28 * spin ^ 5)
	local rx = math.min(0.41 * h, 0.338 * w)
	local ry = math.min(0.202 * h, w * 0.29)
	if wave.level == 2 then
		rx *= 0.66
		ry *= 0.66
	elseif wave.level == 4 then
		radius *= 1 - 0.15 * math.sin(spin * math.pi * 2) ^ 2
	end
	return angle, rx * radius, ry * radius, gather, close
end

local function fuse(item, time)
	local plan, side, hero = item.plan, item.side, item.box.Hero
	Cards.arrive(item.deck, time)
	local wave
	for _, step in plan.waves do
		if time < step.hit then
			wave = step
			break
		end
	end
	local w, h = hero.Size.X.Offset, hero.Size.Y.Offset
	local x, y = w / 2, h * 0.367
	local scale, tilt, shift = printPose(plan, time, side)
	local angle, rx, ry, gather, close = copyOrbit(wave, time, side, w, h)
	local pair = wave.copies == 1
	local fit = math.min(1, w / h * 1.08)
	local spread = 1 - close ^ 2
	local bank = side * (14 + 19 * close)
	local size = if pair then 0.84 else 0.59
	local duration = wave.hit - wave.start
	local spin = unit((time - wave.start) / (duration - wave.lock))
	local function flip(index)
		-- A staggered half-turn, a readable view of the paw, then the face
		-- returns just as the cards stack up. Keep short jump beats compact.
		local start = if duration < 0.8 then 0.08 else 0.12 + 0.28 * ((index * 0.618034) % 1)
		local u = unit((spin - start) / (0.94 - start))
		return math.pi
			* (0.5 - 0.5 * math.cos(math.pi * unit(u / 0.42)) + 0.5 - 0.5 * math.cos(math.pi * unit((u - 0.56) / 0.44)))
	end
	-- Bank the near faces past the owned card, then turn every print into
	-- the same upright stack just before the existing release flash.
	for i = 1, plan.slots do
		if i <= wave.copies and close < 1 then
			local a = angle + (i - 1) * (2 * math.pi / wave.copies)
			local depth = math.sin(a)
			local yaw = side * flip(i) + 0.47 * math.cos(a) * spread
			local roll = (bank * math.cos(a) + side * 54 * (1 - gather)) * spread
			Cards.pose(
				item.deck,
				i,
				x + rx * math.cos(a),
				y + ry * depth + shift * h * 0.35,
				h * 0.44 * fit * size * gather * (1 - 0.25 * close ^ 2),
				0.19 * depth * spread - i * 0.013 * close ^ 2,
				roll,
				0.26 * depth * spread,
				yaw
			)
			-- Bring the existing tier highlights along the trailing corners.
			local glint = hero["Glint" .. i]
			local behind = a - side * (0.38 + 0.34 * spin)
			local d = h * fit * (0.074 + 0.034 * spin)
			glint.ZIndex = 2
			motif(
				glint,
				x + rx * math.cos(behind),
				y + ry * math.sin(behind),
				d,
				d,
				math.deg(a),
				gather * spread,
				time + i * 0.19
			)
		else
			Cards.pose(item.deck, i)
		end
	end
	local push = if pair then -rx * math.cos(angle) else 0
	local lift = if pair then -ry * math.sin(angle) else 0
	local recoil = arc((time - wave.hit + wave.lock + 0.19) / 0.19)
	local core = if pair then 0.84 else 0.77
	local focus = 1 - (1 - core * fit) * spread
	local mainYaw = if pair then -side * flip(0) else -0.42 * math.sin(angle)
	Cards.pose(
		item.deck,
		0,
		x + push,
		y + lift + shift * h * (1 - 0.62 * spread),
		h * 0.44 * math.min(scale * focus + 0.27 * recoil, 1.15, fit * 1.42),
		if pair then -0.18 * math.sin(angle) * spread else 0,
		tilt - (if pair then bank * math.cos(angle) * spread else 0),
		-0.16 * spread,
		mainYaw
	)
end

-- Camera path through the actual posed rig. Scale is compensated for projected body width.
function Effects.camera(rank, t)
	if rank == 2 then
		return out(t / 0.23) + 0.12 * arc(t / 0.41), 0.37 * (1 - out(t / 0.5)), 0.09, 0.056 * arc(t / 0.55), 0
	elseif rank == 3 then
		return out(t / 0.4) + 0.18 * arc((t - 0.12) / 0.51),
			1.35 * (1 - out(t / 0.85)),
			0.36 * (1 - out(t / 0.48)),
			0.073 * arc(t / 0.69),
			0
	elseif rank == 4 then
		return out(t / 0.35) + 0.12 * arc(t / 0.47) + 0.09 * arc((t - 0.43) / 0.52),
			-2.14 * (1 - out(t / 1.28)),
			0.43 * (1 - out(t / 0.68)),
			0.063 * arc(t / 0.76),
			-0.15 * (1 - out(t / 0.84))
	end
	local rise = out(t / 1.08)
	return 0.62 * out(t / 0.27) + 0.38 * out((t - 0.25) / 0.6) + 0.12 * arc((t - 0.32) / 0.93),
		2.68 * (1 - rise) ^ 0.54,
		-0.30 * (1 - rise),
		0.059 * arc((t - 0.13) / 1.28),
		0.17 * (1 - rise)
end

local function accents(hero, rank, x, y, r, t, clock)
	local count = if rank == 5 then 24 else 10
	for i = 1, count do
		local node = hero["Glint" .. i]
		node.ZIndex = 6
		local seed = i * 0.618034 % 1
		local sign = if i % 2 == 0 then 1 else -1
		local dx, dy, size, alpha, angle = 0, 0, 0, 0, 0
		if rank == 2 then
			-- A shower of little parabolic arcs after the card bounces.
			local u = unit((t + 0.08 - seed * 0.21) / 0.78)
			dx = sign * (0.12 + 0.33 * seed) * out(u)
			dy = 0.08 - 1.36 * u * (1 - u) + seed * u * 0.39
			size = 0.094 + 0.053 * seed
			alpha = arc(u) ^ 0.53
			angle = u * 117 * sign
		elseif rank == 3 then
			-- Compress into a horizontal seam, then sprint down the two flanks.
			local u = unit((t + 1.02 - 0.20 * seed) / 0.78)
			dx = sign * (0.46 - 0.36 * u ^ 2 + 0.43 * out(t / 0.62))
			dy = (seed - 0.5) * (0.72 - 0.68 * u + 0.69 * out(t / 0.61))
			alpha = window(t, -1.02, 0.24, 0.79, 0.43)
			size = 0.14 * (0.52 + seed)
			angle = 45
		elseif rank == 4 or i <= 12 then
			local phase = i * math.pi * 2 / (if rank == 4 then 10 else 12)
				+ clock * 2.7
				+ unit((t + 0.9) / 0.87) ^ 2 * 2.6
			local spin = if rank == 4 then sign * 0.58 else 0
			local radius = 0.36 - 0.24 * unit((t + 0.55) / 0.50) ^ 2 + out(t / 0.52) * 0.41
			local a = math.cos(phase) * radius
			local b = math.sin(phase) * radius * (if rank == 4 then 0.35 else 0.86)
			dx = a * math.cos(spin) - b * math.sin(spin)
			dy = a * math.sin(spin) + b * math.cos(spin)
			angle = math.deg(phase)
			size = 0.14 + 0.056 * math.sin(phase)
			alpha = window(t, if rank == 4 then -1.53 else -2.27, 0.39, 0.67, 0.45)
			node.ZIndex = if t < 0 and math.sin(phase) > 0 then 6 else 2
		else
			-- Streamers arc out from the wings, then fall beyond the name.
			local u = unit((t - 0.22 - 0.39 * seed) / 1.79)
			dx = sign * (0.17 + 0.23 * seed + 0.13 * math.sin(u * math.pi))
			dy = 0.68 * u - 0.39
			alpha = arc(u) ^ 0.52
			angle = sign * (140 * u + 90 * seed)
			size = 0.16 + 0.085 * seed
		end
		motif(node, x + r * dx, y + r * dy, r * size, r * size, angle, alpha, seed + clock * 0.62)
	end
end

function Effects.draw(item, time, still)
	local plan, lights, hero = item.plan, item.lights, item.box.Hero
	local t, rank, art = time - plan.hit, plan.rank, plan.art
	local h, w = hero.Size.Y.Offset, hero.Size.X.Offset
	local x, y = w / 2, h * 0.367
	local r = math.min(h, w * 0.95)
	local pulse = if still then 0 else arc(t / 0.46)
	local ramp = unit(time / plan.hit)
	local charged = if t < 0 then ramp else 0
	local depth = if rank == 5 then arc((t + 2.5) / 2.5) elseif rank == 4 then arc((t + 1.6) / 1.6) else 0
	local bright = if item.deck then 0.035 + 0.064 * ramp elseif t < 0 then 0.52 else 0.22 * unit(1 - t / 1.3) + pulse
	lights.Halo.ImageTransparency = 1 - unit(bright)
	lights.Pool.ImageTransparency = if t < 0 then 1 else 0.22 - 0.18 * pulse
	local release = if still then nil else t
	Pack.heavy(
		lights.Charge,
		lights.Aura,
		lights.Tell,
		if t < 0 then time else nil,
		if t < 0 then t else nil,
		depth * 0.8,
		time,
		still
	)
	if t < 0 then
		lights.Charge.ImageColor3 = art.tint:Lerp(Color3.new(1, 1, 1), 0.42)
		if item.deck then
			lights.Charge.ImageTransparency = math.max(lights.Charge.ImageTransparency, 0.81)
			lights.Aura.ImageTransparency = math.max(lights.Aura.ImageTransparency, 0.78)
		end
	end
	local impactFrame = math.floor((time - plan.clash) * 30 + 2)
	local flash = hero.Clash
	-- Prime the full-size sheet on the draw list while the cards are moving.
	-- The first two live frames are the converging streaks, before contact.
	flash.Visible = not still and impactFrame >= -10 and impactFrame < 16
	if flash.Visible then
		local size = math.min(h * (0.98 + rank * 0.078), w * 1.31)
		local cell = math.max(impactFrame, 0)
		flash.ImageRectOffset = Vector2.new(cell % 4 * 256, math.floor(cell / 4) * 256)
		position(flash, x, y, size, size, 0, if impactFrame < 0 then 0.012 else 1)
	end
	local snap = if rank <= 3 or still then nil elseif rank == 4 then t - 0.16 else t
	Pack.snap(lights.Ring, snap, still)
	lights.Ring.ImageTransparency = 0.55
	Pack.card(
		lights.Light,
		lights.Sparks,
		"Legendary",
		if release and release >= -0.15 and rank ~= 3 then release else nil,
		still
	)
	lights.Light.ImageTransparency = math.max(lights.Light.ImageTransparency, 0.34)
	for level, at in plan.beats do
		local page = tiers[level]
		if level == rank then
			local frame = if still then page.still else t * page.fps + page.lead
			local size = if item.solo then h * page.size else math.min(h * page.size, w * 1.07)
			-- SurfaceGui cards are behind the screen effects. Don't hide their
			-- last inward sweep under the imploding disk.
			local alpha = if still then 0.58 elseif item.deck then 0.29 else 1
			-- Slow only the unfurling feathers. Keep release and spark decay at full speed.
			if rank == 5 and not still and t > 0.34 then
				frame -= math.min((t - 0.34) * 0.5, 0.54) * page.fps
			end
			take(lights, level, x, if rank == 5 then h * 0.393 else y, size, frame, alpha)
		else
			local age = time - at
			local frame = page.lead + age * page.fps * 1.85
			take(lights, level, x, y, r * 0.94, frame, if still then 0 else 0.86 * window(age, -0.15, 0.14, 0.41, 0.19))
		end
	end
	if rank >= 3 then
		for i = 1, 3 do
			local node = lights["Front" .. i]
			local age = if rank == 3
				then t - (i - 1) * 0.18
				elseif rank == 4 then t + ({ 1.30, 0.79, 0 })[i]
				else t + ({ 1.68, 0.94, -0.42 })[i]
			local span = r * (0.70 + i * 0.32)
			local lift = if rank == 3 then 0 else r * (if rank == 4 then 0.17 else 0.21)
			node.ImageColor3 = art.tint:Lerp(Color3.new(1, 1, 1), 0.27)
			node.Size = offset(span, span * (if rank == 3 then 1 else 0.24))
			node.Position = offset(x, y + lift)
			Pack.snap(node, if still then nil else age * 0.84, still)
		end
	end
	if rank >= 4 then
		for i = 1, 2 do
			local sign = if i == 1 then 1 else -1
			local width = r * (0.94 - 0.44 * charged + 0.22 * arc((t + 1.43) / 0.59) + 0.6 * out(t / 0.48))
			local angle = if rank == 4 then sign * (34 + 16 * math.cos(time * 3.5)) else 0
			local height = if rank == 4 then 0.33 else 0.24 + 0.33 * unit((t + 1.6) / 1.45)
			local shift = if rank == 4 then 0 else sign * r * 0.20 * (1 - unit((t + 2.2) / 1.95))
			motif(
				lights["Orbit" .. i],
				x,
				y + shift,
				width,
				width * height,
				angle,
				if still then 0 else window(t, -2.41, 0.74, 0.46, 0.29),
				time * 0.52 + 0.5 * i
			)
		end
	end
	if still then
		for i = 1, if rank == 5 then 24 else 10 do
			hero["Glint" .. i].Visible = false
		end
	else
		accents(hero, rank, x, y, r, t, time)
		if item.deck then
			fuse(item, time)
		end
	end
end

-- Lift the earned stars off their rail to become the orbit surrounding the print.
-- Each intermediate rank still gets a discrete landing when a single grant skips tiers.
function Effects.stars(item, time, still)
	local hero, row, plan = item.box.Hero, item.row, item.plan
	local level = row.fromLevel
	for _, step in row.steps do
		if time >= plan.beats[step] then
			level = step
		end
	end
	local t = time - plan.hit
	local h, w = hero.Size.Y.Offset, hero.Size.X.Offset
	local r = math.min(w * 0.93, h)
	for i = 1, row.toLevel do
		local star = hero.Crown["Rank" .. i]
		star.Visible = i <= level
		if star.Visible then
			local index = i - (level + 1) / 2
			local dx = index * star.Size.X.Offset * 0.9
			local dy = h * (0.624 + 0.004 * index * index)
			local age = time - (plan.beats[i] or -10)
			local pulse = if still then 0 else arc(age / 0.36)
			local orbit = if plan.rank == 5 and i < 5 and not still then window(t, -0.62, 0.45, 0.04, 0.44) else 0
			local a = i * math.pi / 2 + time * 2.28
			dx += (r * 0.30 * math.cos(a) - dx) * orbit
			dy += (h * 0.343 + r * 0.246 * math.sin(a) - dy) * orbit
			local wave = if plan.rank == 5 and not still then arc((t - 0.51 - i * 0.102) / 0.36) else 0
			local clearance = if t < 0 then 0.14 * unit(-t / 0.40) else 0
			star.Position = offset(w / 2 + dx, dy + h * (clearance - wave * 0.022))
			star.Zoom.Scale = 1 + 0.91 * pulse + 0.42 * wave + 0.28 * orbit
			star.Rotation = -26 * pulse + orbit * math.deg(a)
		end
	end
end

-- Keep luminance changes local to the existing world lens. Never cover the game.
function Effects.direct(plan, root, time, still, lens)
	local rank = plan.rank
	local t = time - plan.hit
	local energy = if still then 0 else arc(t / (if rank == 5 then 1.65 else 0.74))
	if lens then
		local dip = if still then 0 else window(t, -plan.hit, plan.hit * 0.79, 0.17, 0.28)
		lens.Brightness = -0.13 - (rank - 1) * 0.057 * dip
		lens.Saturation = -0.35 * dip
	end
	local rays = root.Rays
	rays.Visible = not still and rank >= 4 and energy > 0.01
	if rays.Visible then
		rays.Rotation = time * 7 + 22 * out(t / 0.6)
		for _, ray in rays:GetChildren() do
			ray.ImageTransparency = 1 - 0.40 * energy
			ray.ImageColor3 = plan.art.tint
		end
	end
	local title = root.Title
	local age = t - (if rank == 5 then 0.54 else 0.24)
	title.Visible = age >= 0
	title.Zoom.Scale = if still then 1 else out(age / 0.32) + 0.16 * arc(age / 0.46)
end
return Effects
