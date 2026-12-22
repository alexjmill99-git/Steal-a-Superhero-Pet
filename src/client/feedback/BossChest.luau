-- The tower guardian's chest (production/ftue-fixes-plan.md, B4). It exists only on the winner's client.
-- The packs are already saved when the first receipt arrives, so nothing here can lose or grant one.
--
--   BossChest.Build(index, frame, palette)   closed chest for a court; Yard owns when it is built
--     chest.Rest(won, parent)                show it open at rest after a win, or put it away
--     chest.Destroy()
--   BossChest.Ready(receipt)                 last hit landed: true when this chest will present the award
--   BossChest.Opened(receipt, done)          server opened it: the packs leap out; done() once they are in
--
-- The player attribute PacksShown is local. While it is set the pack counter shows it instead of
-- CarriedPacks, so the count climbs as each pack arrives.
local Collection = game:GetService("CollectionService")
local Content = game:GetService("ContentProvider")
local Gui = game:GetService("GuiService")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Storage = game:GetService("ReplicatedStorage")

local Shared = Storage:WaitForChild("Shared")
local Art = require(Shared:WaitForChild("Vfx"):WaitForChild("BossChestArt"))
local Catalog = require(Shared.Pets.PackCatalog)
local Contract = require(Shared.Net.FeedbackContract)
local Settings = require(script.Parent:WaitForChild("Settings"))
local Sound = require(script.Parent:WaitForChild("Sound"))

local player = Players.LocalPlayer
local V, CF = Vector3.new, CFrame.new
local STEP = "BossChest"
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("FFCB45")

-- Studs, from the model's base. The kit's attributes hold each mesh's centre. Its front faces +Z.
local HINGE, CLASP
local TURN = CFrame.Angles(0, math.pi, 0)
local MOUTH = V(0, 5.6, 0)
local REACH = 9.4 -- radius the closed chest needs clear of the fallen guardian
local OPEN = math.rad(104)

-- Seconds. slam and rattle count from the last hit, everything after open from the server's opening.
local FIRST = {
	slam = 0.5, rattle = 0.7, beats = 3, open = 1.2, lid = 0.34,
	leap = 0.1, spread = 0.8, flight = 0.44, fan = 0.9, turn = 0.18, away = 0.2, apart = 0.08, done = 1.4,
}
local REPEAT = {
	slam = 0.25, rattle = 0.34, beats = 1, open = 0.6, lid = 0.2,
	leap = 0.04, spread = 0.28, flight = 0.24, fan = 0.36, turn = 0.1, away = 0.16, apart = 0.05, done = 0.7,
}

Sound.Register("ChestPackNote", { bus = "UI", volume = 0.34, minGap = 0.03 })
Sound.Register("ChestPackCatch", { bus = "UI", volume = 0.42, minGap = 0.02 })

local BossChest = {}
local current -- the chest standing in this court
local show -- the running presentation
local kit

local function templates()
	if not kit then
		kit = Storage:WaitForChild("BossChestKit")
		HINGE, CLASP = kit:GetAttribute("Hinge"), kit:GetAttribute("Clasp")
	end
	return kit
end

local function clone(name, color, material, parent)
	local part = templates()[name]:Clone()
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.Parent = parent
	return part
end

-- ── Light sheets ───────────────────────────────────────────────────────────────────────────────

local stage
local function room()
	if not stage or not stage.Parent then
		stage = Instance.new("Folder")
		stage.Name = "BossChestShow"
		stage.Parent = workspace
	end
	return stage
end

local function socket(position)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = V(0.1, 0.1, 0.1)
	part.CFrame = CF(position)
	part.Parent = room()
	return part
end

-- One pass of a sheet. The dark pass sits behind the lit one so it holds on snow and sand.
local function light(parent, sheet, size, life, color, options)
	options = options or {}
	for _, dark in if options.plain then { false } else { true, false } do
		local e = Instance.new("ParticleEmitter")
		e.Texture = sheet
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Lifetime = NumberRange.new(life)
		e.Speed = NumberRange.new(0)
		e.Size = NumberSequence.new(size * (if dark then 1.06 else 1))
		e.Color = ColorSequence.new(if dark then color:Lerp(Color3.new(), 0.72) else color)
		e.LightEmission = if dark then 0 else 1
		e.Brightness = if dark then 1 else options.brightness or 2
		e.LightInfluence = 0
		e.Transparency = NumberSequence.new(if dark then 0.35 else options.fade or 0)
		e.ZOffset = (options.z or 0) - (if dark then 0.6 else 0)
		e.Rotation = NumberRange.new(options.turn or 0)
		e.LockedToPart = true
		e.Enabled = false
		if options.flat then
			e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
			e.EmissionDirection = Enum.NormalId.Top
			e.Speed = NumberRange.new(0.01)
		elseif options.upright then
			e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		end
		e.Parent = parent
		e:Emit(1)
		task.delay(life + 0.1, e.Destroy, e)
	end
end

local function burst(position, ...)
	local part = socket(position)
	light(part, ...)
	task.delay(2, part.Destroy, part)
end

-- ── The chest ──────────────────────────────────────────────────────────────────────────────────

-- frame stands on the floor and looks out of the front of the chest.
function BossChest.Build(index, frame, palette)
	local base, metal, lamp = Color3.fromHex(palette[1]), Color3.fromHex(palette[2]), Color3.fromHex(palette[3])
	local model = Instance.new("Model")
	model.Name = "Coffer"
	local chest = { index = index, frame = frame, model = model, lamp = lamp }
	local meshes = templates()
	local seat = frame * TURN
	local pieces = {}
	local function add(name, color, material, lid, at)
		local part = clone(name, color, material, model)
		part.CastShadow = not name:find("Glow")
		table.insert(pieces, { part = part, size = part.Size, offset = meshes[name]:GetAttribute("Centre") + (at or Vector3.zero), lid = lid })
		return part
	end
	add("Body", base, Enum.Material.SmoothPlastic).Reflectance = 0.06
	add("Lid", base, Enum.Material.SmoothPlastic, true).Reflectance = 0.06
	add("Trim", metal, Enum.Material.Metal).Reflectance = 0.1
	add("LidTrim", metal, Enum.Material.Metal, true).Reflectance = 0.1
	add("Emblem" .. index, metal:Lerp(WHITE, 0.15), Enum.Material.Metal, true, CLASP).Reflectance = 0.1
	add("Hoard", GOLD, Enum.Material.Metal).Reflectance = 0.16
	local seams = { add("Glow", lamp, Enum.Material.Neon), add("LidGlow", lamp, Enum.Material.Neon, true) }
	-- Light that escapes through the crack while it is still shut
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Material = Enum.Material.Neon
	core.Color = lamp:Lerp(WHITE, 0.5)
	core.Size = V(11, 0.7, 6.4)
	core.Anchored = true
	core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = false, false, false, false
	core.Parent = model
	table.insert(pieces, { part = core, size = core.Size, offset = V(0, 5.25, 0) })
	local glow = Instance.new("PointLight")
	glow.Color = lamp
	glow.Range = 26
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = core

	local moving, frames = {}, {}
	for i, piece in pieces do
		moving[i] = piece.part
	end
	local width, height = 1, 1
	-- grow and tall stretch it from the ground up. Every offset is axis aligned, so that stays exact.
	function chest.Pose(move, grow, tall, angle)
		local at = seat * move
		local stretch = V(grow, tall, grow)
		local hinge = at * CF(HINGE * stretch) * CFrame.Angles(-angle, 0, 0)
		for i, piece in pieces do
			frames[i] = if piece.lid then hinge * CF((piece.offset - HINGE) * stretch) else at * CF(piece.offset * stretch)
		end
		workspace:BulkMoveTo(moving, frames, Enum.BulkMoveMode.FireCFrameChanged)
		if grow ~= width or tall ~= height then
			width, height = grow, tall
			for _, piece in pieces do
				piece.part.Size = piece.size * stretch
			end
		end
	end
	function chest.Light(k) -- 0 resting, 1 white hot
		for _, seam in seams do
			seam.Color = lamp:Lerp(WHITE, 0.75 * k)
		end
		glow.Brightness = 0.4 + 1.8 * k
	end
	function chest.Core(on)
		core.Transparency = if on then 0 else 1
	end
	function chest.Rest(won, parent)
		if show and show.chest == chest then
			if won or not show.isOpen() then
				return
			end
			show.stop()
		end
		model.Parent = if won then parent else nil
		if won then
			chest.Core(false)
			chest.Light(0)
			chest.Pose(CFrame.identity, 1, 1, OPEN)
		end
	end
	function chest.Destroy()
		if show and show.chest == chest then
			show.stop()
		end
		if current == chest then
			current = nil
		end
		model:Destroy()
		chest.specks:Destroy()
	end
	model.WorldPivot = frame
	chest.Core(true)
	chest.Light(0)
	chest.Pose(CFrame.identity, 1, 1, 0)
	current = chest
	-- A sheet's first draw takes longer than its flash lasts, even after a preload. Specks of each one
	-- sit unseen on the chest's spot from the moment the court is built.
	local specks = socket(frame.Position + V(0, 3, 0))
	for _, id in Art do
		local e = Instance.new("ParticleEmitter")
		e.Texture = id
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.Lifetime = NumberRange.new(2)
		e.Rate = 2
		e.Speed = NumberRange.new(0)
		e.Size = NumberSequence.new(0.05)
		e.Transparency = NumberSequence.new(0.97)
		e.Parent = specks
	end
	chest.specks = specks
	local warmed = {}
	for _, tier in Catalog.GuardianAward(index) do
		if not warmed[tier] then
			warmed[tier] = true
			local print = meshes.PackL:Clone()
			print.TextureID = require(script.Parent.Parent.ui.PackTextures).wrapper(tier)
			print.Size *= 0.05
			print.Transparency = 0.97
			print.CastShadow = false
			print.CFrame = specks.CFrame
			print.Parent = specks
		end
	end
	-- Warm this court's prints while the guardian still sleeps
	task.spawn(function()
		local list = {}
		for _, id in Art do
			local e = Instance.new("ParticleEmitter")
			e.Texture = id
			table.insert(list, e)
		end
		local prints = require(script.Parent.Parent.ui.PackTextures)
		for _, tier in Catalog.GuardianAward(index) do
			local v = Instance.new("ImageLabel")
			v.Image = prints.wrapper(tier)
			table.insert(list, v)
		end
		pcall(Content.PreloadAsync, Content, list)
		for _, v in list do
			v:Destroy()
		end
	end)
	return chest
end

-- ── The fallen guardian ────────────────────────────────────────────────────────────────────────

-- Its presentation rig, which PersonalEnemies keeps on this client only
local function guardian(origin)
	local best, near
	for _, model in Collection:GetTagged("BatEnemy") do
		if model:IsA("Model") and model:GetAttribute("EnemyGuardian") and model:GetAttribute("EnemyDefeated") then
			local away = (model:GetPivot().Position - origin).Magnitude
			if away < 160 and (not near or away < near) then
				best, near = model, away
			end
		end
	end
	return best
end

-- Slide the body straight away from the chest until every visible part is outside its circle.
local function clearance(body, origin, applied, direction)
	local need = 0
	for _, part in body:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 0.98 then
			local p = part.Position - applied - origin
			local f, s = part.CFrame, part.Size / 2
			local x = math.abs(f.RightVector.X) * s.X + math.abs(f.UpVector.X) * s.Y + math.abs(f.LookVector.X) * s.Z
			local z = math.abs(f.RightVector.Z) * s.X + math.abs(f.UpVector.Z) * s.Y + math.abs(f.LookVector.Z) * s.Z
			local radius = REACH + math.sqrt(x * x + z * z)
			local along = p.X * direction.X + p.Z * direction.Z
			local across = p.X * direction.Z - p.Z * direction.X
			if math.abs(across) < radius then
				need = math.max(need, math.sqrt(radius * radius - across * across) - along)
			end
		end
	end
	return math.min(need, 60)
end

-- ── Coins ──────────────────────────────────────────────────────────────────────────────────────

local function fountain(origin, floor, count)
	local coins = {}
	for i = 1, count do
		local a = i * 2.39996
		local out = 6 + 9 * math.random()
		local part = clone("Coin", GOLD, Enum.Material.Metal, room())
		part.Reflectance = 0.14
		part.CastShadow = false
		coins[i] = {
			part = part,
			born = 0.22 * (i - 1) / count,
			velocity = V(math.cos(a) * out, 34 + 16 * math.random(), math.sin(a) * out - 3),
			spin = CFrame.Angles(6 * math.random(), 6 * math.random(), 0),
			rate = 9 + 8 * math.random(),
			size = part.Size * (0.75 + 0.35 * math.random()),
		}
		part.Size = V(0.05, 0.05, 0.05)
	end
	local G = 92
	return function(t)
		local live = false
		for _, c in coins do
			local age = t - c.born
			if age < 0 then
				live = true
				continue
			end
			local drop = origin.Y - floor - 0.5
			local land = (c.velocity.Y + math.sqrt(c.velocity.Y ^ 2 + 2 * G * drop)) / G
			local after = age - land
			local p
			if after < 0 then
				p = origin + c.velocity * age - V(0, G / 2 * age * age, 0)
			else -- one short bounce, then it settles and shrinks away
				local hop = math.min(after / 0.3, 1)
				p = origin + V(c.velocity.X, 0, c.velocity.Z) * (land + 0.3 * hop * 0.5)
				p = V(p.X, floor + 0.5 + 6 * hop * (1 - hop), p.Z)
			end
			local shrink = 1 - math.clamp((after - 0.45) / 0.3, 0, 1)
			if shrink <= 0 then
				c.part.Transparency = 1
				continue
			end
			live = true
			c.part.Size = c.size * math.min(age / 0.08, 1) * shrink
			c.part.CFrame = CF(p) * c.spin * CFrame.Angles(c.rate * math.min(age, land + 0.3), 0, 0)
		end
		return not live
	end, function()
		for _, c in coins do
			c.part:Destroy()
		end
	end
end

-- ── Packs ──────────────────────────────────────────────────────────────────────────────────────

local function rarity(tier)
	for name, key in Catalog.ClaimPacks do
		if key == tier then
			return Contract.RarityColors[name]
		end
	end
	-- Later tiers carry on up the ladder
	local order = table.find(Catalog.PackOrder, tier) or 1
	return Contract.RarityColors[if order >= 9 then "Secret" elseif order >= 7 then "Mythic" else "Common"]
end

local function makePack(tier)
	local prints = require(script.Parent.Parent.ui.PackTextures)
	local image, offset = prints.wrapper(tier)
	local color = rarity(tier) or WHITE
	local body = clone(if offset.X > 500 then "PackR" else "PackL", WHITE, Enum.Material.SmoothPlastic, room())
	body.TextureID = image
	body.CastShadow = false
	local seal = clone("PackSeal", color:Lerp(WHITE, 0.35), Enum.Material.Metal, room())
	seal.Reflectance = 0.12
	seal.CastShadow = false
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = body, body
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.Color = ColorSequence.new(color:Lerp(WHITE, 0.4), color)
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Lifetime = 0.24
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = body
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 9
	glow.Brightness = 0.5
	glow.Parent = body
	local low, high = kit.PackL:GetAttribute("Centre"), kit.PackSeal:GetAttribute("Centre")
	local size, top = body.Size, seal.Size
	local pack = { tier = tier, color = color, body = body, trail = trail, size = 0 }
	function pack.Pose(frame, scale)
		pack.frame, pack.size = frame, scale
		body.Size, seal.Size = size * scale, top * scale
		body.CFrame, seal.CFrame = frame * CF(low * scale), frame * CF(high * scale)
		a.Position, b.Position = V(0, 0.5 * scale, 0), V(0, -0.5 * scale, 0)
	end
	function pack.Destroy()
		body:Destroy()
		seal:Destroy()
	end
	pack.Pose(CF(0, -500, 0), 0.05)
	return pack
end

-- Where the counter is on screen, as a point a few studs in front of the camera
local function counter(camera, depth)
	local view = camera.ViewportSize
	local at = Vector2.new(view.X * 0.1, view.Y * 0.4)
	local box = Collection:GetTagged("PackCounter")[1]
	if box and box:IsDescendantOf(player) and box.AbsoluteSize.X > 0 then
		at = box.AbsolutePosition + box.AbsoluteSize * Vector2.new(0.14, 0.5) + Gui:GetGuiInset()
	end
	local ray = camera:ViewportPointToRay(at.X, at.Y)
	return ray.Origin + ray.Direction * depth
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- ── The presentation ───────────────────────────────────────────────────────────────────────────

local function begin(chest, receipt, now)
	if show then
		show.stop()
	end
	local plan = if receipt.first then FIRST else REPEAT
	local reduced = Settings.Reduced()
	local calm = reduced or Settings.ReduceFlashes()
	local frame, model = chest.frame, chest.model
	local origin = frame.Position
	local best = #(receipt.wrappers or {})
	-- In a full bag a better pack takes a kept one's place, so the count holds
	local after = receipt.carried or best
	local before = math.max(0, after - best + #(receipt.replaced or {}))
	local self = { chest = chest, receipt = receipt, born = now }
	local body, applied, push, direction
	local landed, beats, opened = false, 0, nil
	local coins, dropCoins, packs, arrived
	local kick, kicked = 0, 0
	local done
	player:SetAttribute("PacksShown", before)

	local function finish()
		player:SetAttribute("PacksShown", nil)
		local call = done
		done = nil
		if call then
			call()
		end
	end
	function self.stop()
		if show ~= self then
			return
		end
		show = nil
		Run:UnbindFromRenderStep(STEP)
		if dropCoins then
			dropCoins()
		end
		for _, pack in packs or {} do
			pack.Destroy()
		end
		if body and body.Parent then
			body:SetAttribute("FallClear", nil)
		end
		finish()
		if opened and model.Parent then
			chest.Rest(true, model.Parent)
		end
	end
	function self.isOpen()
		return opened ~= nil
	end
	local function shake(amount)
		if not calm then
			kick, kicked = amount, os.clock()
		end
	end

	function self.open(received, call)
		if opened then
			return
		end
		opened, done = os.clock(), call
		self.receipt = received
		chest.Core(false)
		local mouth = frame * MOUTH
		Sound.Play("ChestIgnition", { origin = mouth })
		Sound.Play("ChestReveal", { origin = mouth })
		burst(mouth, Art.Blast, if calm then 9 else 17, 0.65, chest.lamp, { brightness = if calm then 1.2 else 3, z = 2 })
		local tall = if calm then 15 else 24
		burst(origin + V(0, tall + 2.6, 0), Art.Column, tall, if receipt.first then 1.25 else 0.8, chest.lamp,
			{ brightness = if calm then 1 else 2.4, upright = true, fade = if calm then 0.3 else 0 })
		burst(origin + V(0, 0.25, 0), Art.Slam, 15, 0.6, chest.lamp, { flat = true })
		shake(0.75)
		coins, dropCoins = fountain(mouth, origin.Y, if reduced then 8 elseif receipt.first then 30 else 18)
		-- Best last
		local tiers = table.clone(received.wrappers or {})
		table.sort(tiers, function(x, y)
			return (table.find(Catalog.PackOrder, x) or 0) < (table.find(Catalog.PackOrder, y) or 0)
		end)
		packs, arrived = {}, 0
		for i, tier in tiers do
			packs[i] = makePack(tier)
		end
	end

	local function flyPacks(t, camera, dt)
		local count = #packs
		local view = camera.CFrame
		local portrait = math.min(1, camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y) / 1.5)
		local first = plan.done - plan.away - (count - 1) * plan.apart
		local fan = math.min(plan.fan, first - plan.turn)
		for i, pack in packs do
			if pack.gone then
				continue
			end
			local start = plan.leap + (i - 1) * plan.spread / count
			local age = t - start
			if age < 0 then
				continue
			end
			local star = i == count
			local side = i - (count + 1) / 2
			local gap = math.min(1, 3.4 / count)
			if not pack.out then
				pack.out = true
				local pitch = 2 ^ (((i - 1) * (if count > 4 then 2 else 4)) / 12)
				Sound.Play("ChestPackNote", { pitch = pitch, volume = if star then 1.35 else 1 })
				burst(frame * MOUTH, Art.Glint, if star then 8 else 5, 0.5, pack.color, { z = 3, brightness = if calm then 1.2 else 3 })
				chest.Light(if calm then 0.3 else 1)
			end
			-- Out of the chest, spinning up to a place in the air above it
			local right = V(view.RightVector.X, 0, view.RightVector.Z)
			right = if right.Magnitude > 0.05 then right.Unit else frame.RightVector
			local toward = V(view.Position.X - origin.X, 0, view.Position.Z - origin.Z)
			toward = if toward.Magnitude > 1 then toward.Unit else frame.LookVector
			local u = math.clamp(age / plan.flight, 0, 1)
			local rise = 1 - (1 - u) ^ 2.4
			local from = frame * V(0, 4.6, 0)
			local hover = origin + V(0, (if star then 13.4 else 11.8) + 0.3 * math.sin(t * 6 + i), 0) + right * side * 5 * gap + toward * 4
			local air = from:Lerp(hover, rise) + V(0, (if reduced then 0 else 4.5) * 4 * u * (1 - u), 0)
			local spin = if reduced then 0 else (1 - rise) * math.pi * 3
			local face = CFrame.lookAt(air, air + V(view.Position.X - air.X, 0, view.Position.Z - air.Z) + V(0, 0, 1e-3))
			local scale = (if star then 4.6 else 3.7) * smooth(math.min(age / 0.16, 1))
			local pose = face * CFrame.Angles(0, spin, math.rad(-7 * side * gap))
			-- Fan them before the player, whichever way the camera looks
			local g = smooth((t - fan) / plan.turn)
			if g > 0 then
				-- On a phone the award message sits just under the middle
				local lift = if camera.ViewportSize.Y < 500 then 0.7 else -0.5
				local near = view * CF(side * 2.35 * gap * portrait, lift - 0.16 * side * side * gap, -9)
					* CFrame.Angles(0, math.pi, math.rad(6 * side * gap))
				pose = pose:Lerp(near, g)
				scale += ((if star then 2.35 else 2) * portrait - scale) * g
			end
			-- And away into the counter
			local leave = first + (i - 1) * plan.apart
			local k = math.clamp((t - leave) / plan.away, 0, 1)
			if k > 0 then
				local ease = k * k
				local goal = counter(camera, 6)
				local here = pose.Position:Lerp(goal, ease) + view.UpVector * 1.1 * k * (1 - k)
				pose = CF(here) * pose.Rotation * CFrame.Angles(0, 0, if reduced then 0 else -1.2 * ease)
				scale *= 1 - 0.82 * ease
			end
			if k >= 1 then
				pack.gone = true
				pack.Destroy()
				arrived += 1
				player:SetAttribute("PacksShown", math.min(after, before + arrived))
				Sound.Play("ChestPackCatch", { pitch = 1 + 0.12 * (arrived - 1) })
			else
				pack.Pose(pose, scale)
				pack.trail.Enabled = not reduced and g < 0.5
			end
			if not pack.shown and u >= 0.8 then
				pack.shown = true
				-- It stays in the air; carried to the fan it would hide the prints
				burst(hover, Art.Glint, if star then 6.5 else 4.5, 0.5, pack.color:Lerp(WHITE, 0.2), { z = -1, plain = true, brightness = if calm then 1 else 2.4 })
			end
		end
	end

	local function step(dt)
		local clock = os.clock()
		local t = clock - self.born
		local camera = workspace.CurrentCamera
		if not model.Parent and landed then
			self.stop()
			return
		end
		-- The guardian is clear of the spot before the chest is down
		body = body or guardian(origin)
		if body and t < 2.2 then
			if not direction then
				local d = body:GetPivot().Position - origin
				d = V(d.X, 0, d.Z)
				direction = if d.Magnitude > 2 then d.Unit else -frame.LookVector
				applied, push = Vector3.zero, 0
			end
			push = math.max(push, clearance(body, origin, applied, direction))
			local k = 1 - (1 - math.clamp(t / (plan.slam - 0.04), 0, 1)) ^ 2
			applied = direction * push * k + V(0, if reduced then 0 else math.min(push, 14) * 0.7 * k * (1 - k), 0)
			body:SetAttribute("FallClear", applied)
		end
		if not opened then
			local fall = math.clamp((t - plan.slam + 0.22) / 0.22, 0, 1)
			if fall <= 0 then
				model.Parent = nil
				return
			end
			if not model.Parent then
				model.Parent = self.parent
				chest.Core(true)
			end
			local lift = (if reduced then 6 else 30) * (1 - fall * fall)
			local grow, tall, angle, hot = 1, 1, 0, 0
			local since = t - plan.slam
			if since >= 0 then
				if not landed then
					landed = true
					Sound.Play("ChestDrop", { origin = origin })
					burst(origin + V(0, 0.25, 0), Art.Slam, if calm then 13 else 18, 0.6, chest.lamp:Lerp(WHITE, 0.35), { flat = true })
					shake(1.1)
				end
				local squash = if reduced then 0 else math.exp(-9 * since) * math.cos(24 * since)
				grow, tall = 1 + 0.13 * squash, 1 - 0.2 * squash
			end
			local r = (t - plan.rattle) / (plan.open - plan.rattle)
			if r >= 0 then
				-- Three beats, each larger. If the opening is late it keeps the last one going.
				local beat = r * plan.beats
				local n = math.min(math.floor(beat), plan.beats - 1)
				local pulse = math.sin(math.pi * (beat % 1))
				local power = (n + 1) / plan.beats
				if beats <= n then
					beats = n + 1
					Sound.Play("ChestRattle", { origin = origin, pitch = 0.92 + 0.12 * n })
				end
				hot = pulse * (0.45 + 0.55 * power)
				angle = math.rad(9) * pulse * power
				if not reduced then
					grow += 0.07 * pulse * power
					tall += 0.09 * pulse * power
				end
			end
			local wobble = if r >= 0 and not reduced then math.sin(t * 58) * 0.035 * hot else 0
			chest.Light(if calm then hot * 0.4 else hot)
			chest.Pose(CF(0, lift, 0) * CFrame.Angles(0, wobble * 0.5, wobble), grow, tall, angle)
		else
			local s = clock - opened
			local u = math.clamp(s / plan.lid, 0, 1)
			local over = if reduced then 0 else math.rad(13) * math.exp(-7 * math.max(0, s - plan.lid)) * math.cos(17 * (s - plan.lid)) * (if u >= 1 then 1 else 0)
			local pop = if reduced then 0 else math.exp(-8 * s) * math.sin(22 * s)
			chest.Light(if calm then 0.15 else math.exp(-3.2 * s))
			chest.Pose(CFrame.identity, 1 - 0.05 * pop, 1 + 0.12 * pop, (OPEN + (if reduced then 0 else math.rad(13))) * (1 - (1 - u) ^ 3) + over - (if u >= 1 and not reduced then math.rad(13) else 0) * smooth((s - plan.lid) / 0.2))
			if coins and coins(s) then
				dropCoins()
				coins, dropCoins = nil, nil
			end
			if camera then
				flyPacks(s, camera, dt)
			end
			if done and arrived >= #packs and s >= plan.done - 0.05 then
				finish()
			end
			if s > plan.done + 0.4 and not coins and arrived >= #packs then
				self.stop()
				return
			end
		end
		if kick > 0 and camera and camera.CameraType ~= Enum.CameraType.Scriptable then
			local age = clock - kicked
			local a = kick * math.exp(-11 * age)
			if a < 0.01 then
				kick = 0
			else
				camera.CFrame *= CF(0.35 * a * math.sin(61 * age), -a * math.cos(46 * age), 0)
			end
		end
	end
	show = self
	Run:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 2, step)
	return self
end

local function mine(receipt)
	return current ~= nil and receipt.zoneKey ~= nil and typeof(receipt.origin) == "Vector3"
		and (receipt.origin - current.frame.Position).Magnitude < 40
end

function BossChest.Ready(receipt)
	if not mine(receipt) then
		return false
	end
	local self = begin(current, receipt, os.clock())
	self.parent = current.court or workspace
	return true
end

function BossChest.Opened(receipt, done)
	if not mine(receipt) then
		return false
	end
	if not show or show.receipt.rewardId ~= receipt.rewardId then
		-- The first receipt was missed. Open the chest where it stands.
		local self = begin(current, receipt, os.clock() - 1.2)
		self.parent = current.court or workspace
	end
	show.chest.model.Parent = show.parent
	show.open(receipt, done)
	return true
end

return BossChest
