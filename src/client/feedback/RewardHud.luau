--!nonstrict
-- L1/L4: presentation only. Loot owns the grant clock. A flight never credits the wallet
-- or banks a carried pack. Reuse one row per lane, with no timers or idle render loop.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local ui = script.Parent.Parent.ui
local Kit = require(ui.HudKit)
local short = require(ui.HudFixtures).short
local Textures = require(ui.PackTextures)
local Aura = require(ui.PackAura)
local Foil = require(ui.DispatchFoil)
local Pop = require(script.Parent.FeedbackVfxSheets).PickupPop
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)
local Sound = require(script.Parent.Sound)

local Hud = {}
local player = Players.LocalPlayer
local rng = Random.new()
local center = Vector2.new(0.5, 0.5)
local offset = UDim2.fromOffset
local ink = Color3.fromHex("161329")
local themes = {
	Cash = { "FFFEE7", "FFE966", "FFAF20" },
	Power = { "FFF6FF", "E7A2FF", "B577FF" },
	Pack = { "FFFFF7", "FFF197", "FFB53B" },
}
local rows = {}
local root, loop
local nextBeat = 0
local SLOTS = { 0, -1, 1 }
-- Alternate the arc heights so a longer stream still reads as individual icons.
local FAN = { 0, -1, 0.7, -0.4, 1, -0.7, 0.4, 0 }
local COMPACT_COUNT = 6
local LAUNCH, STAGGER, TRAVEL, LAND = 0.26, 0.11, 0.48, 0.12

-- Warm both parts of the first pickup without holding up the feedback director.
task.defer(Sound.Preload, { "BankArrival", "Pickup", "PackCarried" }, { Kit.atlas, Pop.id, Pop.layers[1].id })

local function overlay()
	if root and root.Parent and root.Parent.Parent then
		return
	end
	table.clear(rows)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RewardHud"
	gui.DisplayOrder = 7 -- same as FeedbackFlights, above ExpeditionHUD and its counters
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	root = Instance.new("Frame")
	root.Name = "SafeArea"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Interactable = false
	root.Parent = gui
	gui.Parent = player.PlayerGui
end

local function image(parent, name, z)
	local obj = Instance.new("ImageLabel")
	obj.Name = name
	obj.BackgroundTransparency = 1
	obj.AnchorPoint = center
	obj.ZIndex = z
	obj.Parent = parent
	return obj
end

local function makeRow(kind, slot)
	local face = Instance.new("Frame")
	face.Name = kind .. slot
	face.AnchorPoint = center
	face.BackgroundTransparency = 1
	face.Visible = false
	face.ZIndex = 3
	face.Parent = root
	local scale = Instance.new("UIScale")
	scale.Parent = face
	local icon = image(face, "Icon", 2)
	local ring = image(face, "PickupPop", 1)
	ring.Image = Pop.layers[1].id
	ring.ImageRectSize = Vector2.new(256, 256)
	ring.Size = offset(114, 114)
	if kind == "Power" then
		ring.ImageColor3 = Color3.fromHex("DA9BFF")
	end
	local glint = image(face, "Glint", 4)
	glint.Image = Pop.id
	glint.ImageRectSize = ring.ImageRectSize
	glint.Size = offset(100, 100)
	glint.Position = offset(11, -16)
	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 32
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 3
	label.Parent = face
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = ink
	stroke.Parent = label
	local colors = themes[kind]
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex(colors[1])),
		ColorSequenceKeypoint.new(0.55, Color3.fromHex(colors[2])),
		ColorSequenceKeypoint.new(1, Color3.fromHex(colors[3])),
	})
	gradient.Rotation = 90
	gradient.Parent = label
	local drops = {}
	if kind == "Pack" then
		-- Pivot the whole reveal on the wrapper, independent of the caption width.
		icon.Position = UDim2.fromOffset(0, 0)
		local seal = image(icon, "Seal", 3)
		seal.Position = UDim2.fromScale(0.5, Foil.sealHeight / 2)
		seal.Size = UDim2.fromScale(1, Foil.sealHeight)
	else
		local index = Kit.icons[kind]
		icon.Size = offset(52, 52)
		icon.Position = offset(25, 0)
		icon.Image = Kit.atlas
		icon.ImageRectOffset = Vector2.new(index % 4 * 256, math.floor(index / 4) * 256)
		icon.ImageRectSize = Vector2.new(256, 256)
		for i = 1, #FAN do
			local drop = icon:Clone()
			drop.Name = kind .. "Drop" .. i
			drop.Visible = false
			drop.Parent = root
			table.insert(drops, drop)
		end
	end
	ring.Position = icon.Position
	local row = {
		kind = kind,
		slot = slot,
		face = face,
		icon = icon,
		scale = scale,
		ring = ring,
		glint = glint,
		label = label,
		stroke = stroke,
		drops = drops,
	}
	table.insert(rows, row)
	return row
end

-- Resolve the actual mounted React controls. Resize, mobile safe insets and HUD scale
-- all affect the destination. Missing or hidden targets get a local fade instead.
local function controls()
	local gui = player.PlayerGui:FindFirstChild("ExpeditionHUD")
	local safe = gui and gui.Enabled and gui:FindFirstChild("SafeArea")
	local canvas = safe and safe:FindFirstChild("Canvas")
	local group = canvas and canvas:FindFirstChild("Controls")
	return group and group.Visible and group.Interactable and group
end

local function destination(icon)
	if icon and icon.Visible and icon.AbsoluteSize.X > 0 then
		return {
			center = icon.AbsolutePosition + icon.AbsoluteSize / 2 - root.AbsolutePosition,
			size = math.min(icon.AbsoluteSize.X, icon.AbsoluteSize.Y),
		}
	end
end

local function sparkle(row, age, flash)
	local frame = math.floor(age * Pop.fps)
	row.ring.Visible = flash and frame >= 0 and frame < Pop.frames
	row.glint.Visible = row.ring.Visible
	if row.ring.Visible then
		row.ring.ImageRectOffset = Vector2.new(frame % 4 * 256, math.floor(frame / 4) * 256)
		row.glint.ImageRectOffset = row.ring.ImageRectOffset
	end
end

-- Carried pack preview only. The later Banked receipt still owns the inventory badge.
local function animatePack(row, age, pos, unit, target, reduced, flash)
	local fly = target and not reduced
	local t = math.clamp((age - 0.88) / 0.54, 0, 1)
	local u = t * t * (3 - 2 * t)
	local reveal = if reduced then 1 else math.min(age / 0.34, 1)
	local bounce = 1 + (reveal - 1) ^ 2 * (3 * reveal - 1)
	local fade = math.clamp((age - 0.86) / 0.2, 0, 1)
	local height = 168 * bounce
	local tilt = if reduced then 0 else -7 - 21 * (1 - reveal)
	local alpha = fade
	local impact = age - 1.42
	if fly then
		-- Land on the carried wrapper, never the inventory button.
		pos = pos:Lerp(target.center, u) + Vector2.new(18, -54) * (unit * 4 * t * (1 - t))
		height *= 1 - 0.94 * u
		tilt = (tilt + 24 * math.sin(t * math.pi)) * (1 - u)
		alpha = math.clamp(impact / 0.06, 0, 1)
		if impact >= 0 and row.landed == 0 then
			row.landed = 1
			Sound.Play("Pickup", { pitch = 1.08, volume = 1.45 })
		end
	end
	local contact = fly and impact >= -0.04
	row.face.Visible = age < 1.78
	row.face.Position = offset(pos.X, pos.Y)
	row.scale.Scale = unit
	row.icon.Size = offset(height * 2 / 3, height)
	row.icon.Rotation = tilt
	row.icon.ImageTransparency = alpha
	row.icon.Seal.ImageTransparency = alpha
	-- The row is pooled. IsLoaded can still refer to its previous pack
	-- during the frame that the image changes.
	if not row.reserve and not row.icon.Seal.IsLoaded and alpha < 1 then
		row.reserve = Aura.reserve(row.icon.Seal, row.tier)
	elseif row.reserve and (row.icon.Seal.IsLoaded or alpha >= 1) then
		row.reserve:Destroy()
		row.reserve = nil
	end
	row.label.TextTransparency = fade
	row.stroke.Transparency = fade
	row.glint.Position = if contact then offset(0, 0) else offset(-40, -54)
	local diameter = if contact then target.size * 2.3 / unit else 280
	row.ring.Size = offset(diameter, diameter)
	sparkle(row, if contact then impact + 0.04 else age, flash and not reduced)
	if age >= 1.78 then
		row.start = nil
	end
end

local function animate(row, now, pos, unit, target, reduced, flash)
	local age = now - row.start
	local count = if reduced or not target then 0 elseif unit < 0.7 then COMPACT_COUNT else #FAN
	local lastLaunch = LAUNCH + (count - 1) * STAGGER
	local hold = math.max(0.76, lastLaunch)
	local fade = math.clamp((age - hold) / 0.21, 0, 1)
	local face = row.face
	face.Visible = age >= 0 and fade < 1
	if age < 0 then
		return
	end
	if not row.started then
		row.started = true
		if Flags.Get("PickupSounds") then
			Sound.Play("BankArrival", { pitch = if row.kind == "Power" then 1.08 else 0.94, volume = 0.74 })
		end
	end
	local rise = math.min(1, age / 0.28)
	local settle = (1 - rise) ^ 3
	local kick = if reduced then 0 else math.exp(-11 * age) * math.sin(26 * age - 1) * 0.88
	local scale = unit * (1 + kick) * (if reduced then 1 else 1 - 0.38 * fade ^ 2)
	local lift = if row.slot == 0 then 32 else 12
	local y = if reduced then 0 else (lift * settle - 10 * age - 16 * fade ^ 2) * unit
	face.Position = offset(pos.X, pos.Y + y)
	row.scale.Scale = scale
	row.icon.Rotation = if reduced then 0 else row.tilt * (settle * 3.5 + 0.48 - kick)
	row.label.TextTransparency = fade
	row.stroke.Transparency = fade
	row.icon.ImageTransparency = fade
	sparkle(row, age, flash)

	-- Fly over the controls and settle on the live icon. The overlay supplies the
	-- landing pulse without changing the React-owned icon or its hit area.
	local from = pos + Vector2.new((25 - row.width / 2) * unit, -5 * unit)
	for i, drop in row.drops do
		local elapsed = age - LAUNCH - (i - 1) * STAGGER
		drop.Visible = i <= count and elapsed >= 0 and elapsed < TRAVEL + LAND
		if drop.Visible then
			local t = math.min(elapsed / TRAVEL, 1)
			local u = t * t * (3 - 2 * t)
			local arc = 4 * t * (1 - t) ^ 2
			local sideways = if row.kind == "Cash" then -28 else 58
			local spread = FAN[i]
			local p = from:Lerp(target.center, u)
				+ Vector2.new(sideways + spread * 34, -76 - spread * 30) * (arc * unit)
			if row.kind == "Power" then
				-- Bow below the avatar before converging on the level bar's left badge.
				p += Vector2.new(0, (target.center.Y - from.Y) * 0.8 * u * (1 - u))
			end
			local contact = math.max(0, (elapsed - TRAVEL) / LAND)
			local merge = math.max(0, (t - 0.78) / 0.22) ^ 2
			local size = unit * (19 + 15 * math.sin(math.pi * t)) * (1 - merge)
				+ target.size * merge * (1 + 0.14 * math.sin(math.pi * contact))
			drop.Position = offset(p.X, p.Y)
			drop.Size = offset(size, size)
			drop.Rotation = (row.tilt + spread * 90 * t) * (1 - u)
		end
		if i <= count and elapsed >= TRAVEL and i > row.landed then
			row.landed = i
			-- Pickup supplies the mute flag, pitch climb and shared minimum gap.
			-- Coin and bolt contacts on the same beat sound once.
			Sound.Play("Pickup", { pitch = 0.66, volume = 1.05 })
		end
	end
	if age >= math.max(hold + 0.21, lastLaunch + TRAVEL + LAND) then
		row.start = nil
	end
end

local function step()
	local now = os.clock()
	local group = controls()
	root.Visible = not not group -- never draw over an open menu
	local nav = group and group:FindFirstChild("Nav")
	local wallet = nav and nav.Visible and nav:FindFirstChild("Wallet")
	local tracker = group and group:FindFirstChild("PackTracker")
	local bottom = group and group:FindFirstChild("Bottom")
	local progress = bottom and bottom.Visible and bottom:FindFirstChild("Progress")
	local targets = {
		Cash = destination(wallet and wallet:FindFirstChild("Icon", true)),
		Power = destination(progress and progress.Visible and progress:FindFirstChild("Badge")),
		Pack = destination(tracker and tracker.Visible and tracker:FindFirstChild("Wrapper")),
	}
	local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
	local unit = math.clamp(math.min(h / 810, w / 1340), 0.48, 1.55)
	local offers = group and group:FindFirstChild("Offers")
	local left = if wallet then wallet.AbsolutePosition.X + wallet.AbsoluteSize.X - root.AbsolutePosition.X else 0
	local right = if offers then offers.AbsolutePosition.X - root.AbsolutePosition.X - 38 * unit else w
	local reduced = Settings.Reduced()
	local flash = not reduced and not Settings.ReduceFlashes()
	local active = false
	for _, row in rows do
		if row.start then
			active = true
			if row.kind == "Pack" then
				local x = math.max(left + 81 * unit, w / 2 - math.min(w * 0.246, h * 0.49))
				animatePack(row, now - row.start, Vector2.new(x, h * 0.68), unit, targets.Pack, reduced, flash)
				continue
			end
			local side = if row.kind == "Power" then 1 else -1
			local dx = math.min(w * 0.191, h * 0.39) + row.dx * unit
			-- Leave room for the elastic peak as well as the resting text.
			local half = row.width * unit * 0.65 + 5
			local x = math.clamp(w / 2 + side * dx, math.min(left + half, w / 2), math.max(right - half, w / 2))
			local y = h * 0.48 + (row.slot * 76 + row.dy) * unit
			animate(row, now, Vector2.new(x, y), unit, targets[row.kind], reduced, flash)
		end
	end
	if not active then
		loop:Disconnect()
		loop = nil
	end
end

local function show(kind, amount, tier, now, beat)
	local pack = kind == "Pack"
	local chosen, newest
	local count = 0
	for _, row in rows do
		if row.kind == kind then
			count += 1
			if not row.start then
				chosen = row
				break
			elseif not newest or row.start > newest.start then
				newest = row
			end
		end
	end
	if not chosen and count < (if pack then 1 else #SLOTS) then
		chosen = makeRow(kind, if pack then 2 else SLOTS[count + 1])
	end
	-- At capacity, roll excess into the latest still-readable amount instead of
	-- evicting an earlier kill or backing up a queue after combat ends.
	local row = chosen or newest
	if not chosen then
		amount += row.amount
		beat = math.max(now, row.start)
	else
		row.dx = rng:NextNumber(-33, 33)
		row.dy = rng:NextNumber(-6, 6)
		row.tilt = rng:NextNumber(-14, 14)
	end
	row.amount = amount
	row.start = beat
	row.started = false
	row.landed = 0
	if pack then
		local id, origin, rect = Textures.wrapper(tier)
		row.icon.Image = id
		row.icon.ImageRectOffset = origin
		row.icon.ImageRectSize = rect
		local seal = row.icon.Seal
		row.tier = tier
		seal.Image = Aura.seal(tier)
		if row.reserve then
			row.reserve:Destroy()
			row.reserve = nil
		end
	end
	local text = (if kind == "Cash" then "+$" else "+") .. short(amount)
	if pack then
		text ..= if amount == 1 then " Pack" else " Packs"
	end
	row.label.Text = text
	local width = TextService:GetTextSize(text, 32, Enum.Font.GothamBlack, Vector2.new(1000, 100)).X + 5
	row.width = width + 55
	row.face.Size = offset(if pack then 0 else row.width, 0)
	row.label.Position = offset(if pack then 76 else 55, 0)
	row.label.Size = offset(width, 42)
	loop = loop or RunService.RenderStepped:Connect(step)
end

function Hud.Gain(cash, power)
	cash = math.max(0, math.floor(tonumber(cash) or 0))
	power = math.max(0, math.floor(tonumber(power) or 0))
	if cash + power == 0 then
		return
	end
	overlay()
	local now = os.clock()
	local beat = math.clamp(nextBeat, now, now + 0.34)
	nextBeat = beat + 0.17
	if cash > 0 then
		show("Cash", cash, nil, now, beat)
	end
	if power > 0 then
		-- Start one beat behind cash so the final bolt gets its own ding.
		show("Power", power, nil, now, beat + (if cash > 0 then STAGGER else 0))
	end
end

function Hud.Pack(tier)
	overlay()
	local now = os.clock()
	show("Pack", 1, tier, now, now)
end

function Hud.DebugState()
	local result = { cash = 0, power = 0, packs = 0, alive = false }
	for _, row in rows do
		if row.start then
			local key = if row.kind == "Pack" then "packs" else string.lower(row.kind)
			result[key] += row.amount
			result.alive = true
		end
	end
	return result
end

return Hud
