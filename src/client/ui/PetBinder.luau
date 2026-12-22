local React = require(game.ReplicatedStorage.Packages.React)
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local C = require(script.Parent.PetCollection)
local PenIncome = require(script.Parent.PenIncome)
local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)
local Team = require(game.ReplicatedStorage.Shared.Pets.Team)
local Tutorial = require(game.ReplicatedStorage.Shared.Tutorial)
local Offers = require(game.ReplicatedStorage.Shared.Products).Shop
local short = require(script.Parent.HudFixtures).short
local B = require(game.ReplicatedStorage.Shared.Pets.Echowing)
local Evolution = require(game.ReplicatedStorage.Shared.Pets.Evolution)
local EvolutionPanel = require(script.Parent.EvolutionPanel)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Card = require(script.Parent.PetCard)
local Reveal = require(script.Parent.PackReveal)
local Motion = require(script.Parent.UiMotion)
local e, c = React.createElement, K.colors
local rgb = Color3.fromHex
local feedback = script.Parent.Parent:FindFirstChild("feedback")
local function optional(name)
	local module = feedback and feedback:FindFirstChild(name)
	if not module then
		return nil
	end
	local loaded, result = pcall(require, module)
	return if loaded then result else nil
end
local Toasts, Settings, Store = optional("Toasts"), optional("Settings"), optional("Store")

-- Compile the optional view one module per frame while browsing packs. No
-- meshes, draws or requests are created here. A fast tap can still open it.
local openingWarm = false
local function warmOpening()
	if openingWarm then
		return nil
	end
	local browsing = true
	task.defer(function()
		for _, name in { "PackOpeningView", "PackOpeningArt", "PackOpeningCards", "PackOpening" } do
			RunService.Heartbeat:Wait()
			if not browsing then
				return
			end
			local module = script.Parent:FindFirstChild(name)
			if not module or not pcall(require, module) then
				return
			end
		end
		openingWarm = true
	end)
	return function()
		browsing = false
	end
end

local function reducedEffects()
	return Settings ~= nil and Settings.Reduced()
end

-- Server replies reach the player as Notice receipts, so the binder keeps no top-centre message of
-- its own. Local fixture-mode messages and failures that never reached the server use the toast lane.
local function toast(tone, text, code)
	if Toasts and text and text ~= "" then
		pcall(Toasts.Push, tone, text, { code = code })
	end
end

-- P6: the prompt dims the panel behind it over 0.2 s while the dialog scales from 70 % to full.
-- Reduced effects show it at full size at once.
local PROMPT_TIME = 0.2
local function PromptLayer(props)
	local reduced = reducedEffects()
	local progress, setProgress = React.useBinding(if reduced then 1 else 0)
	React.useEffect(function()
		if reduced then
			return nil
		end
		local startedAt = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / PROMPT_TIME, 1)
			setProgress(1 - (1 - t) ^ 3)
			if t >= 1 then
				connection:Disconnect()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return e("TextButton", {
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = K.ink,
		BackgroundTransparency = progress:map(function(v)
			return 1 - 0.76 * v
		end),
		ZIndex = 10,
		AutoButtonColor = false,
		Selectable = false,
	}, {
		Dialog = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(props.w / 2, props.h / 2),
			Size = UDim2.fromOffset(props.pw, props.ph),
			BackgroundTransparency = 1,
		}, {
			Scale = e("UIScale", {
				Scale = progress:map(function(v)
					return 0.7 + 0.3 * v
				end),
			}),
			Window = props.window,
		}),
	})
end

-- P9/P10: the evolved tile blinks grey for 0.3 s while its art refills in place. With the
-- EvolveBurst option (Store "banner") a 0.4 s ring swaps the portrait instead.
local function TileBlink(props)
	local burst = props.burst == true and not reducedEffects()
	local durationRef = React.useRef(0.3)
	durationRef.current = if burst then 0.4 else 0.3
	local progress, setProgress = React.useBinding(0)
	React.useEffect(function()
		local startedAt = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / durationRef.current, 1)
			setProgress(t)
			if t >= 1 then
				connection:Disconnect()
				props.done()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return e("Frame", {
		Position = UDim2.fromOffset(props.x, props.y),
		Size = UDim2.fromOffset(props.w, props.h),
		BackgroundColor3 = Color3.fromRGB(120, 124, 132),
		BackgroundTransparency = progress:map(function(t)
			return 1 - 0.62 * math.sin(t * math.pi)
		end),
		BorderSizePixel = 0,
		Interactable = false,
		ZIndex = 20,
	}, {
		Round = K.corner(8),
		Ring = if burst
			then e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = progress:map(function(t)
					local scale = 0.6 + 0.55 * t
					return UDim2.fromScale(scale, scale)
				end),
				BackgroundTransparency = 1,
				ZIndex = 21,
			}, {
				Round = K.corner(8),
				Edge = e("UIStroke", {
					Color = K.colors.Cash,
					Thickness = 3,
					Transparency = progress,
				}),
			})
			else nil,
	})
end
local tabs = { "Packs", "Pets", "Index", "Items" }

local function ClaimScroll(p)
	local node = React.useRef(nil)
	React.useEffect(function()
		local grid = node.current and node.current.Parent
		if not grid or not grid:IsA("ScrollingFrame") then
			return
		end
		local maxY = math.max(0, grid.AbsoluteCanvasSize.Y - grid.AbsoluteWindowSize.Y)
		local position = Vector2.new(0, math.clamp(p.top - 8, 0, maxY))
		if reducedEffects() then
			grid.CanvasPosition = position
			return
		end
		local tween = game:GetService("TweenService"):Create(grid, TweenInfo.new(0.28), { CanvasPosition = position })
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { p.band, p.top })
	return e("Frame", { ref = node, Visible = false, Size = UDim2.fromOffset(0, 0) })
end

local function PackAward(p)
	local t, setT = React.useBinding(0)
	React.useEffect(function()
		local start = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local step = math.min(1, (os.clock() - start) / 1.2)
			setT(step)
			if step == 1 then
				conn:Disconnect()
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, {})
	local children = {
		Text = K.label("+" .. p.count .. (if p.count == 1 then " PACK!" else " PACKS!"), 0, 0, p.w, 23, 16, {
			TextColor3 = c.Cash,
			ZIndex = 12,
			TextTransparency = t:map(function(v)
				return math.max(0, (v - 0.7) / 0.3)
			end),
		}),
	}
	-- Keep the last frame fully transparent, including the text outline.
	if not reducedEffects() then
		for i, x in { 0.14, 0.28, 0.73, 0.90 } do
			children["Spark" .. i] = K.label("✦", 0, 0, 18, 18, 14, {
				Position = t:map(function(v)
					return UDim2.new(x, (x - 0.5) * v * 35 - 9, 0, -v * 15)
				end),
				TextColor3 = c.Cash,
				TextTransparency = t,
				ZIndex = 12,
			})
		end
	end
	return e("CanvasGroup", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, 36),
		BackgroundTransparency = 1,
		ZIndex = 12,
		GroupTransparency = t:map(function(v)
			return math.clamp((v - 0.65) / 0.35, 0, 1)
		end),
	}, children)
end
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local Art = require(game.ReplicatedStorage.Shared.CosmeticArt)
local rarityNames = Catalog.BandNames
local function potionByName(name)
	for _, row in Progression.Potions do
		if row.name == name then
			return row
		end
	end
	return nil
end

local function packName(key)
	local definition = Catalog.Packs[key]
	return if definition then definition.name else key .. " Hero Pack"
end

-- Each strip is 256x512. Inset a couple of texels to keep adjacent skies out of the mip edges.
local islands = {
	"136282985948965", "78155876965195", "110400025121368",
	"126577641141576", "86027468334406", "92524198339616",
}
local niagara = require(script.Parent.PackRevealTextures)
local packTextures = require(script.Parent.PackTextures)
-- Atlas slot, Niagara take, tint, centre on the scene, diameter in tile widths, cycle seconds.
local worlds = {}
local function world(key, slot, take, tint, x, y, size, period)
	worlds[key] = {
		slot = slot, take = niagara[take], tint = rgb(tint),
		at = UDim2.fromScale(x, y), size = size, period = period,
	}
end
world("Apprentice", 1, "FoilFlecks", "FF8931", 0.48, 0.72, 1.12, 2.1)
world("Relay", 2, "RareSparks", "50EFFF", 0.47, 0.67, 1.3, 1.7)
world("Field", 3, "CommonSparks", "DCFF72", 0.48, 0.65, 1.22, 3.3)
world("Orbit", 4, "SnapRing", "FF4EAC", 0.5, 0.74, 1.06, 2.9)
world("Warden", 5, "TearSparks", "FFA652", 0.5, 0.44, 1.45, 2.6)
world("Horizon", 6, "FoilFlecks", "BEF6FF", 0.5, 0.15, 1.26, 3.7)
world("Meridian", 7, "SnapRing", "53FFF9", 0.48, 0.7, 0.96, 2.2)
world("Zenith", 8, "FoilFlash", "FFE99C", 0.53, 0.06, 1.18, 4.1)
world("Nightwatch", 9, "RareLight", "80ABFF", 0.56, 0.08, 0.78, 4.6)
world("Crown", 10, "LegendarySparks", "FFD152", 0.5, 0.16, 1.24, 3.2)
world("Three Tempests", 11, "LegendaryCharge", "68FFAB", 0.5, 0.1, 1.1, 1.9)
world("Bell Tower Court", 12, "SnapRing", "FFAF67", 0.86, 0.13, 0.56, 2)
world("Polar Soundings", 13, "RareSparks", "82DCFF", 0.23, 0.52, 1.05, 3.6)
world("Sunfoil Guild", 14, "LegendaryLight", "FFDC63", 0.5, 0.06, 1.32, 3.9)
world("Weatherfront", 15, "FoilFlash", "BBDCFF", 0.35, 0.12, 1.52, 2.7)
world("Tideglass", 16, "CommonSparks", "FFB6E7", 0.7, 0.76, 0.96, 2.4)
world("Canopy Signal", 17, "SnapRing", "94FF53", 0.72, 0.055, 0.66, 1.8)
world("Night Sky", 18, "LegendarySparks", "DEABFF", 0.52, 0.07, 1.1, 4.3)
world("Crown Vault", 19, "FoilFlecks", "FFF263", 0.18, 0.71, 0.85, 2.8)
world("Mystery", 20, "LegendaryAura", "F389FF", 0.5, 0.1, 0.93, 2.5)
world("Yard", 21, "CommonLight", "FFFA98", 0.38, 0.04, 1.25, 4.5)
world("Guardian", 22, "LegendaryTell", "E7AAFF", 0.5, 0.105, 1.08, 3.1)

local function Island(p)
	local scene = p.scene
	local ref = React.useRef(nil)
	-- Disconnect in the same commit that removes the pack tile. A passive effect
	-- can leave Heartbeat running for one frame after its card has been unparented.
	React.useLayoutEffect(function()
		local sprite = ref.current
		if not sprite then return end
		local scroll = sprite:FindFirstAncestorWhichIsA("ScrollingFrame")
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 1 / 24 then return end
			elapsed = 0
			local clip = sprite.Parent
			if not clip or sprite ~= ref.current then return end
			if scroll then
				local top = clip.AbsolutePosition.Y - scroll.AbsolutePosition.Y
				if top > scroll.AbsoluteSize.Y or top < -clip.AbsoluteSize.Y then return end
			end
			local phase = (os.clock() / scene.period + scene.slot * 0.38197) % 1
			local frame = if reducedEffects() then 4 else math.floor(phase * 16)
			sprite.ImageRectOffset = Vector2.new(frame % 4 * 256, math.floor(frame / 4) * 256)
		end)
		return function()
			connection:Disconnect()
		end
	end, { scene })
	local slot = scene.slot - 1
	local corner = math.floor(p.w * 0.105)
	local ink = rgb("0D1A36")
	-- The island and cover are on separate atlases. Keep a cropped print and
	-- native colour wash behind the scene, including during texture eviction.
	-- Neither layer participates in input or waits on another image to load.
	local printImage, printOffset = packTextures.wrapper(p.pack)
	return e("Frame", {
		Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(p.w - 4, p.h - 4),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 1,
	}, {
		Round = K.corner(corner),
		Edge = K.stroke(if p.hover then scene.tint else rgb("06152F"), 2),
		Wash = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, ink:Lerp(scene.tint, 0.24)),
				ColorSequenceKeypoint.new(0.38, scene.tint:Lerp(ink, 0.32)),
				ColorSequenceKeypoint.new(0.69, ink:Lerp(scene.tint, 0.12)),
				ColorSequenceKeypoint.new(0.8, scene.tint:Lerp(ink, 0.15)),
				ColorSequenceKeypoint.new(1, ink),
			}),
		}),
		Print = e("ImageLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = printImage,
			ImageRectOffset = printOffset + Vector2.new(138, 174), ImageRectSize = Vector2.new(228, 396),
			ImageTransparency = 0.38, ZIndex = 1,
		}, { Round = K.corner(corner) }),
		Scenery = e("ImageLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
			Image = "rbxassetid://" .. islands[math.floor(slot / 4) + 1],
			ImageRectOffset = Vector2.new(slot % 4 * 256 + 3, 1), ImageRectSize = Vector2.new(250, 510),
			ZIndex = 2,
		}, { Round = K.corner(corner) }),
		Clip = e("Frame", {
			BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 3,
		}, {
			Ambient = e("ImageLabel", {
				ZIndex = 3,
				ref = ref, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = scene.at, Size = UDim2.fromOffset(p.w * scene.size, p.w * scene.size),
				Image = scene.take, ImageColor3 = scene.tint, ImageRectSize = Vector2.new(256, 256),
				ImageTransparency = if p.hover then 0.05 else 0.28,
			}),
		}),
	})
end

local function packDisplay(name, count, w, h, state)
	local scene = worlds[name] or worlds.Mystery
	local footer = math.clamp(math.floor(w * 0.19), 27, 46)
	local stage = h - footer
	local _, _, pw, ph = Motion.packRect(0, 0, w * 0.76, stage * 0.61)
	local x, base = (w - pw) / 2, stage * 0.735
	return {
		Island = e(Island, { pack = name, scene = scene, w = w, h = stage, hover = state.hover }),
		Shadow = K.frame(x, base - 4, pw, 9, { Round = K.corner(8) },
			{ BackgroundColor3 = rgb("070917"), BackgroundTransparency = 0.42, ZIndex = 2 }),
		Art = e(Motion.CoinSpin, {
			x = x, y = base - ph, w = pw, h = ph, active = state.hover, grow = 1.09,
			spin = if state.pressed then "click" else nil,
			turn = if state.pressed then 0.22 else 0.4, zIndex = 4,
		}, { Wrapper = e(Motion.PackArt, { pack = name, zIndex = 4 }) }),
		Count = K.label("Qty " .. count, 0, base - ph * 0.35, w - 8, ph * 0.18,
			math.clamp(math.floor(pw * 0.18), 16, 32), { TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 8 }),
		Text = K.label(string.gsub(packName(name), " Hero Pack$", " Pack"), 1, stage, w - 2, footer,
			math.clamp(math.floor(w * 0.105), 12, 24), { TextWrapped = true }),
	}
end

local function oddsText(chance)
	return (string.format("%.4f", chance * 100):gsub("0+$", ""):gsub("%.$", "")) .. "%"
end


local function TabFade(p)
	local alpha, setAlpha = React.useBinding(if reducedEffects() then 0 else 0.65)
	React.useEffect(function()
		if reducedEffects() then
			setAlpha(0)
			return nil
		end
		local started = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - started) / 0.16, 1)
			setAlpha(0.65 * (1 - t))
			if t >= 1 then
				conn:Disconnect()
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, { p.tab })
	return e("CanvasGroup", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = p.visible ~= false,
		GroupTransparency = alpha,
		ref = p.innerRef,
	}, p.children)
end

local abilityIcons = require(script.Parent.PetAbilityIcons).BySpecies

local function MoveStrip(props)
	local focus, setFocus = React.useState(nil)
	local icons = abilityIcons[props.id]
	local moves = Starters.Moves(props.id)
	local pitch = math.min(46, props.w / #Evolution.Unlocks)
	local size = pitch - 2
	local device = props.device or game:GetService("UserInputService").PreferredInput
	local touch = device == Enum.PreferredInput.Touch
	local mouse = device == Enum.PreferredInput.KeyboardAndMouse
	local items = {}
	for slot, required in Evolution.Unlocks do
		local icon = icons[slot]
		local locked = props.level < required
		local glyph = if device == Enum.PreferredInput.Gamepad then K.moveGlyph(slot) else nil
		local function inspect()
			setFocus(slot)
		end
		local function leave()
			setFocus(function(current)
				return if current == slot then nil else current
			end)
		end
		items["Move" .. slot] = e("ImageButton", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.fromOffset(props.w / 2 + (slot - 3) * pitch - size / 2, 1),
			Image = icon.image,
			ImageRectOffset = icon.offset,
			ImageRectSize = icon.rectSize,
			ImageColor3 = if locked then rgb("797EAA") else rgb("FFFFFF"),
			[React.Event.Activated] = function()
				setFocus(if touch and focus == slot then nil else slot)
			end,
			[React.Event.MouseEnter] = if mouse then inspect else nil,
			[React.Event.MouseLeave] = if mouse then leave else nil,
			[React.Event.SelectionGained] = inspect,
			[React.Event.SelectionLost] = leave,
		}, {
			Level = if locked then K.label("Lv " .. required, 0, size * 0.32, size, size * 0.53, 15) else nil,
			Glyph = if glyph and not locked then e("ImageLabel", {
				Image = glyph, Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(0.5, 0.5),
				BackgroundTransparency = 1,
			}) else nil,
			Key = if not touch and not locked and not glyph
				then K.label(K.moveLabel(slot, device), 0, size * 0.55, size, size * 0.45, 15) else nil,
		})
	end
	if focus then
		local name = moves[focus].name
		local level = Evolution.Unlocks[focus]
		if props.level < level then
			name ..= " · Lv " .. level
		elseif not touch then
			name = K.moveLabel(focus, device) .. " · " .. name
		end
		-- Temporarily use the income line. A tooltip above the row would cover the
		-- card's level or render behind its artwork with sibling Z ordering.
		items.Name = K.frame(0, 46, props.w, 21, {
			Round = K.corner(6),
			Label = K.label(name, 2, 0, props.w - 4, 21, 16, { TextScaled = true }),
		}, { BackgroundTransparency = 0, BackgroundColor3 = rgb("19274B"), ZIndex = 6 })
	end
	return K.frame(props.x, props.y, props.w, 46, items, { ZIndex = 7 })
end

local function progress(row)
	if row.level >= Evolution.MaxLevel then
		return "Max"
	end
	return ("%d/%d"):format(math.min(Evolution.Spares(row), Evolution.Cost(row.level)), Evolution.Cost(row.level))
end

local function card(id, row, primary, selected, x, y, w, h, onClick, index, unlock, discovered)
	local pet = C.species[id]
	local role
	if row and not index then
		role = if primary == id then "Primary" elseif row.support then "Support " .. row.support elseif row.pen then "Pen" else nil
		if role == "Pen" and row.slot then
			role = string.format("%02d", row.slot)
		end
	end
	return Card.compact({
		id = id,
		x = x,
		y = y,
		w = w,
		h = h,
		level = row and row.level,
		title = if row or discovered then pet.name else "???",
		left = if index then pet.rarity elseif row then "Lv " .. row.level else nil,
		copies = if row and not index then row.count else nil,
		damage = if row or discovered then C.power(id, row and row.level or 1) else nil,
		progress = if row and not index and Catalog.Rules.presentation then progress(row) else nil,
		role = role,
		teamSlot = if index or not row then nil elseif primary == id then 1 else row.support,
		locked = row == nil and not discovered,
		indexFoil = index,
		selected = selected,
		onClick = onClick,
		unlock = unlock,
	})
end

local function abilityUnlocks(before, after, key)
	local old, new = before[key], after[key]
	local moves = new and Starters.Moves(new.species)
	local unlocked = {}
	if old and moves then
		for _, move in moves do
			if old.level < move.level and new.level >= move.level then
				unlocked[key] = { started = os.clock(), move = move }
			end
		end
	end
	return unlocked
end

-- Match the server's one-time tutorial recommendation. Later uses rank normally.
local function recommendedTeam(data, keepStarter)
	local team = C.bestTeam(data)
	if keepStarter then
		local index = table.find(team, keepStarter)
		if index then
			table.remove(team, index)
		end
		table.insert(team, 1, keepStarter)
		if #team > data.teamCapacity then
			table.remove(team)
		end
	end
	return team
end

return function(p)
	local data = p.collection
	local live = p.roleSnapshot ~= nil
	local penMultiplier = if live then p.roleSnapshot.penCashMultiplier or 1 else 1 + (data.bonus or 0) / 100
	local starter = Starters.Get(live and p.roleSnapshot.species)
	local tab, setTab = React.useState(p.binderTab.current)
	local picking, setPicking = React.useState(live and p.enterFromUpgrades and data.primary ~= nil and data.teamCount < data.teamCapacity)
	local function eligibleSupport(id)
		local row = data.pets[id]
		return row and id ~= data.primary and not row.support and Starters.ById[row.species] ~= nil
	end
	local selected, selectPet = React.useState(function()
		if picking then
			for _, id in C.ownedOrder(data) do
				if eligibleSupport(id) then
					return id
				end
			end
		end
		return data.primary or (live and Catalog.ViewKey(starter.Id)) or "Bat"
	end)
	local detail, setDetail = React.useState(false)
	local prompt, setPrompt = React.useState(if live and p.firstBank then "LivePack" else "")
	local preview, setPreview = React.useState(nil)
	local recommended, recommend = React.useState(nil)
	local showEvolution = live and Catalog.Rules.presentation
	local wallet = data.evolution
	local tutorialPacks = live and p.roleSnapshot.tutorialPacks
	local tutorialEpic = live and p.roleSnapshot.tutorialEpic
	local keepStarter = live and p.roleSnapshot.keepStarter
	local pinned = keepStarter or (tutorialPacks and tutorialPacks.starter)
	local lessonPet = tutorialPacks and Catalog.Pets[tutorialPacks.starter]
	local pack, setPack = React.useState("Apprentice")
	local blinks, setBlinks = React.useState({}) -- [tile key] = { at, burst }; one entry per evolved tile
	local unlocks, setUnlocks = React.useState({})
	local waiting, setWaiting = React.useState(false)
	local packReceipt, setPackReceipt = React.useState("")
	local packDraws, setPackDraws = React.useState(nil)
	local evolutions, setEvolutions = React.useState(nil)
	local receiptOnly, setReceiptOnly = React.useState(false)
	local receiptId = React.useRef(nil)
	local acknowledged = React.useRef(nil)
	local nextReceiptId = React.useRef(nil)
	local pendingReceipt = live and p.roleSnapshot.openReceipt
	-- Counts packs opened back to back from the receipt; each one remounts the reveal.
	local revealRun, setRevealRun = React.useState(0)
	local tutorialReceipt = React.useRef(false)
	local sending = React.useRef(false)
	local lastTeamTap = React.useRef(nil)
	local award, setAward = React.useState({ run = 0, count = 0 })
	React.useEffect(Card.preloadUnlocks, {})
	React.useEffect(function()
		if tab == "Packs" then
			return warmOpening()
		end
		return nil
	end, { tab })
	React.useEffect(function()
		if not Store then
			return nil
		end
		-- The committed snapshot updates the card in place. Only an explicit Studio
		-- preview of the optional burst adds an overlay.
		local banner = Store.On("banner", function(info)
			if type(info) == "table" and info.kind == "EvolveBurst" then
				local evolved = Catalog.Pets[info.species]
				setBlinks(function(old)
					local key = evolved and Catalog.ViewKey(evolved.id)
					if key then
						local nextBlinks = table.clone(old)
						nextBlinks[key] = { at = os.clock(), burst = true }
						return nextBlinks
					end
					return old
				end)
			end
		end)
		return function()
			banner.Disconnect()
		end
	end, {})
	local quantity, setQuantity = React.useState(if lessonPet then 3 else 1)
	local gridRef = React.useRef(nil)
	local teamSlots = {}
	for id, row in data.pets do
		local slot = if id == data.primary then 1 else row.support
		if slot then
			teamSlots[slot] = id
		end
	end
	local teamKey = ""
	for slot = 1, data.teamCapacity or 1 do
		teamKey ..= "|" .. (teamSlots[slot] or "")
	end
	React.useLayoutEffect(function()
		local grid = gridRef.current and gridRef.current:FindFirstChild("Grid")
		if tab == "Pets" and grid and grid:IsA("ScrollingFrame") then
			grid.CanvasPosition = Vector2.zero
		end
	end, { tab, teamKey })
	local revealBack = React.useRef(nil)
	local function back()
		if sending.current then
			return
		end
		if prompt == "Reveal" then
			if revealBack.current then
				revealBack.current()
			end
		elseif prompt ~= "" then
			setPrompt("")
		elseif detail then
			setDetail(false)
			if GuiService.SelectedObject and gridRef.current then
				task.defer(function()
					local tile = gridRef.current and gridRef.current:FindFirstChild(selected, true)
					-- Grid tiles sit inside a Motion.Pop frame of the same name.
					if tile and not tile:IsA("GuiButton") then
						tile = tile:FindFirstChildWhichIsA("GuiButton", true)
					end
					if tile and tile:IsA("GuiButton") then
						GuiService.SelectedObject = tile
					end
				end)
			end
		else
			p.back()
		end
	end
	React.useEffect(function()
		p.backHandler.current = back
		return function()
			p.backHandler.current = nil
		end
	end)
	local w, h = M.bounds(p)
	local head = if p.compact then 46 else math.floor(h * 0.137)
	local tabsY = head + 8
	local tabH = if p.compact then 44 else math.floor(h * 0.103)
	local y = tabsY + tabH + 12
	local pad = if p.compact then 12 else math.floor(w * 0.028)
	local width = w - 2 * pad
	local bodyH = h - y - 12
	local footer = if p.compact then 46 else math.max(42, p.minAction or 0)
	local gridW = if p.compact then width else math.floor(w * 0.62)
	local sideW = width - gridW - 14
	local tileW, tileH = Card.fit(math.floor((gridW - 36) / 4), if p.compact then bodyH - footer - 18 else bodyH)
	local parts = {}
	local function setPage(name)
		setPicking(false)
		setTab(name)
		p.binderTab.current = name
		if name == "Pets" and not data.pets[selected] then
			selectPet(data.primary or (live and Catalog.ViewKey(starter.Id)) or "Bat")
		end
		setDetail(false)
		setPrompt("")
	end
	local function inspect(id)
		selectPet(id)
		setDetail(p.compact)
	end
	parts.Tabs = M.tabs(tabs, tab, pad, tabsY, width, tabH, { c.Upgrades, c.Worlds, c.Cash, c.Pets }, setPage)
	local row = data.pets[selected]
	local pet = C.species[selected]
	local function apply(f)
		p.setCollection(f)
	end
	local function request(action, onSuccess, slot, options, snapshot)
		if sending.current then
			return
		end
		-- A fast reply can turn Equip into Unequip between two taps. Keep the
		-- opposite action from firing on the second tap of the same control.
		if action == "Equip" or action == "Unequip" or action == "AddSupport" then
			local primary = action == "Equip" or (action == "Unequip" and data.primary == selected)
			local last, now = lastTeamTap.current, os.clock()
			if last and last.id == selected and last.primary == primary and now - last.at < 0.42 then
				return
			end
			lastTeamTap.current = { id = selected, primary = primary, at = now }
		end
		sending.current = true
		setWaiting(true)
		local ok, result = Roles.Request(action, slot, snapshot or p.roleSnapshot, row and row.species, options)
		sending.current = false
		setWaiting(false)
		if ok and onSuccess then
			onSuccess(result.message, result)
		elseif not ok and result.snapshot and (action == "EvolveShards" or action == "Recycle" or action == "EquipBest") then
			setPrompt("")
		elseif not ok and result.snapshot == nil then
			-- Never reached the server, so there is no Notice receipt for it.
			toast("error", result.message, action)
		end
	end
	local usable = not waiting and (not live or p.roleSnapshot.ready)
	-- The server's committed draws as reveal cards, or nil when any reward is unknown here.
	local function revealDraws(result, wrapper)
		local draws = {}
		if wrapper == "Mystery" then
			-- Mystery commits wrappers instead of pets. Its receipt is the ordered
			-- list of catalog names from openPack. Preserve the text receipt if
			-- the server returns any other format rather than guessing a tier.
			if type(result.message) ~= "string" then
				return nil
			end
			local byName = {}
			for key in Catalog.Mystery do
				byName[Catalog.Packs[key].name] = key
			end
			for _, name in string.split(result.message, ", ") do
				local tier = byName[name]
				if not tier then
					return nil
				end
				table.insert(draws, { wrapper = tier })
			end
			return if #draws > 0 then draws else nil
		end
		for _, reward in result.packDraws or {} do
			if Catalog.Pets[reward.species] then
				local id = Catalog.ViewKey(reward.species)
				table.insert(draws, { id = id, rarity = C.species[id].rarity, level = reward.level, new = reward.new })
			end
		end
		return if #draws > 0 and #draws == #(result.packDraws or {}) then draws else nil
	end
	-- A lost reply can deliver the committed cards through a later snapshot.
	-- Resume presentation only. Never submit a second open for that receipt.
	React.useEffect(function()
		if not pendingReceipt or waiting or sending.current or prompt == "Reveal"
			or prompt == "PackGranted" or pendingReceipt.id == acknowledged.current then
			return
		end
		receiptId.current = pendingReceipt.id
		tutorialReceipt.current = pendingReceipt.tutorial == true
		local changes = pendingReceipt.evolutions
		local draws = revealDraws(pendingReceipt, pendingReceipt.pack)
		setPack(pendingReceipt.pack)
		if not draws then
			-- An older client can still collect a saved receipt for a newer species.
			setPackReceipt(("%d cards saved to your collection"):format(#(pendingReceipt.packDraws or {})))
			setPrompt("PackGranted")
			return
		end
		setQuantity(math.max(1, #(pendingReceipt.lotIds or {})))
		setPackDraws(draws)
		setEvolutions(changes)
		setReceiptOnly(changes ~= nil and #changes > 0)
		setPrompt("Reveal")
	end, { pendingReceipt and pendingReceipt.id or false, waiting, prompt })

	local function acknowledge()
		local id = receiptId.current
		if not id then
			return Roles.Snapshot()
		end
		local confirmed
		request("AckOpen", function(_, result)
			confirmed = result.snapshot
			acknowledged.current = id
		end, nil, { receiptId = id }, Roles.Snapshot())
		-- An unconfirmed ack leaves the saved receipt available to resume.
		receiptId.current = nil
		return confirmed
	end

	local function changeRole()
		if live then
			request(if data.primary == selected then "Unequip" else "Equip")
			return
		end
		if row.pen then
			toast("info", pet.name .. " left the pen to join you", "Equip")
		end
		apply(function(old)
			return C.equip(old, if old.primary == selected then nil else selected)
		end)
	end
	local function advance(which, intent, quote, amount)
		request(intent, function(_, result)
			if result.replayed or not result.outcomes then
				setPrompt("")
				return
			end
			local after = Roles.Collection(result.snapshot).pets
			setUnlocks(abilityUnlocks(data.pets, after, which))
			if after[which].level > data.pets[which].level then
				setBlinks(function(old)
					local merged = table.clone(old)
					merged[which] = { at = os.clock(), burst = true }
					return merged
				end)
			end
			setPrompt("Success")
		end, nil, { quote = quote, quantity = amount })
	end
	local function review(intent, amount)
		if sending.current then
			return
		end
		sending.current = true
		setWaiting(true)
		local ok, result = Roles.Request("EvolutionQuote", nil, p.roleSnapshot, row and row.species, {
			intent = intent,
			quantity = amount,
		})
		sending.current = false
		setWaiting(false)
		if result.preview then
			setPreview({ quote = result.preview, intent = intent, amount = amount })
			setPrompt("Review")
		elseif not ok then
			setPrompt("")
			if not result.snapshot then
				toast("error", result.message, intent)
			end
		end
	end
	local function presentDetail()
		local mobile = p.compact
		local dw = if mobile then width else sideW
		local dh = bodyH
		local artSpace = if mobile then math.floor(dw * 0.38) else dw - 14
		local index = tab == "Index"
		local bh = if mobile then 44 else math.max(32, p.minAction or 0)
		local actions = if index then 74 elseif mobile then 47 else 2 * bh + (if live then 24 else 20)
		local artW, artH = Card.fit(artSpace, if mobile then dh - 10 else dh - actions - (if index then 104 else 96))
		local right = if mobile then artSpace + 12 else 7
		local infoW = if mobile then dw - right - 8 else dw - 14
		local compactTeamDetail = mobile and live and not index and row
		local textX = if compactTeamDetail then 0 else right
		local textW = if compactTeamDetail then infoW - 5 else infoW
		local isPrimary = data.primary == selected
		local known = row ~= nil or (data.discovered and data.discovered[selected])
		local rigged = pet and Starters.ById[pet.id] ~= nil
		local showSupport = live and rigged and not isPrimary and data.primary ~= nil
		local policy = pet and Catalog.Policies[pet.id]
		local maxed = row and row.level == B.MaxLevel
		local spares = if row then Evolution.Spares(row) else 0
		local deficit = if row then Evolution.Cost(row.level) - spares else 0
		local price = if not maxed and deficit > 0 and policy then deficit * policy.price else nil
		local canRecycle = maxed and spares > 0 and policy and policy.refund > 0
		local info = {
			Art = Card.compact({
				id = selected,
				x = if mobile then 6 + (artSpace - artW) / 2 else (dw - artW) / 2,
				y = 5,
				w = artW,
				h = artH,
				level = row and row.level,
				animateAbility = true,
				locked = not known,
				indexFoil = index,
				title = if known then pet.name else "Undiscovered",
				left = if row then "Lv " .. row.level else nil,
				copies = if row and not index then row.count else nil,
				damage = if known then C.power(selected, row and row.level or 1) else nil,
				unlock = if not index then unlocks[selected] else nil,
			}),
		}
		local infoY = if mobile then 4 else artH + 9
		local moveH = if live then 46 else 38
		local band = pet.rarity
		if known then
			-- Inspecting a move is independent of whether evolution is for sale.
			local moves = if live and row and rigged then Starters.Moves(row.species) else nil
			local icons = if moves then abilityIcons[row.species] else nil
			if moves and icons and #moves == #Evolution.Unlocks and #icons == #moves then
				info.Moves = e(MoveStrip, {
					key = row.species, id = row.species, level = row.level, x = textX, y = infoY, w = textW,
					device = p.device,
				})
			else
				local lines = {}
				if moves and moves[1] then
					for i = 1, math.min(3, #moves) do
						table.insert(lines, moves[i].name)
					end
				else
					lines = pet.moves
				end
				info.Moves = K.label(table.concat(lines, "\n"), textX, infoY, textW, moveH,
					if live then 14 elseif mobile then 15 else 18, { TextWrapped = true })
			end
			info.Stats = K.label(
				string.format(
					"$%s/s   ·   %g× DMG",
					PenIncome.format(C.rate(selected, row and row.level or 1) * penMultiplier),
					C.power(selected, row and row.level or 1)
				),
				textX,
				infoY + moveH,
				textW,
				21,
				16,
				{ TextColor3 = c.Cash, TextScaled = true }
			)
		end
		local badge = if live
				and row
				and not index
			then if data.primary == selected
				then "Primary"
				elseif row.support then "Support · Slot " .. row.support
				elseif row.pen then string.format("Pen %02d", row.slot)
				else "Available"
			else band
		info.Rarity = K.label(badge, textX, infoY + moveH + 20, textW, 20, 14, { TextColor3 = rgb(C.rims[band]) })
		if index then
			local lines, eligible = {}, {}
			for _, source in Catalog.Sources[pet.id] do
				eligible[source.key] = true
				local definition = Catalog.Packs[source.key]
				table.insert(lines, definition.name .. " · " .. oddsText(Catalog.Chance(definition, source.outcome, data.luck or 1)))
			end
			for _, chest in Catalog.Chests do
				for _, key in Catalog.GuardianAward(chest.zone) do
					if eligible[key] then
						table.insert(lines, chest.boss .. " · Z" .. chest.zone)
						break
					end
				end
			end
			if #lines == 0 then
				table.insert(lines, "Featured direct grant · 100%")
			end
			local text = {}
			for i, line in lines do
				text[i] = K.label(line, 0, (i - 1) * 20, infoW - 10, 20, 13, { TextXAlignment = Enum.TextXAlignment.Left })
			end
			local sourceY = math.min(dh - 66, infoY + moveH + 42)
			local sourceH = math.max(54, dh - sourceY - 6)
			info.Source = M.scroll(right, sourceY, infoW, sourceH, #lines * 20 + 4, text)
		elseif row then
			local bw = if mobile then (if live then (infoW - 7) / 2 else (infoW - 14) / 3) else (infoW - 7) / 2
			local ay = if mobile then dh - bh - 5 - (if showSupport then bh + 4 else 0) else dh - 2 * (bh + 7)
			if compactTeamDetail then
				info.Description = M.scroll(right, 0, infoW, math.max(0, ay - 2), infoY + moveH + 42, {
					Moves = info.Moves,
					Stats = info.Stats,
					Role = info.Rarity,
				})
				info.Moves, info.Stats, info.Rarity = nil, nil, nil
			end
			info.Shards = M.button(
				if live and not showEvolution then "Paused"
					elseif canRecycle then "Recycle"
					elseif maxed then "Max level"
					elseif live and price then "◆ " .. price .. " shards"
					else "Auto evolve",
				right,
				ay,
				bw,
				bh,
				if price and wallet and price <= wallet.balance then c.Pets else c.Worlds,
				if usable and showEvolution and (price or canRecycle)
					then function()
						review(if canRecycle then "Recycle" else "EvolveShards", if canRecycle then 1 else nil)
					end
					else nil,
				14
			)
			info.Level = if live
				then nil
				else M.button(
					"+1 level",
					right + bw + 7,
					ay,
					bw,
					bh,
					c.Pets,
					if row.level < 5
						then function()
							setPrompt("Level")
						end
						else nil,
					14
				)
			info.Equip = M.button(
				if live and not rigged then "Collection only" elseif pinned then (if isPrimary then "Starter" else "Locked") elseif isPrimary then "Unequip" elseif live then "Make primary" else "Equip",
				if mobile then right + (bw + 7) * (if live then 1 else 2) elseif live then right + bw + 7 else right,
				if mobile or live then ay else dh - bh - 7,
				if mobile or live then bw else infoW,
				bh,
				if isPrimary then c.Health else c.Upgrades,
				if usable and not pinned and (not live or rigged) then changeRole else nil,
				15
			)
			if picking then
				info.Equip = nil
				info.Shards = nil
				info.Help = K.label("Choose a support pet", right, ay, infoW, bh, 16, { TextColor3 = c.Sand })
			end
			if showSupport then
				local hasSpace = data.teamCount < data.teamCapacity
				info[if picking and eligibleSupport(selected) and hasSpace then "AddCompanion" else "Support"] = M.button(
					if row.support then "Remove support" elseif hasSpace then "Add support" else "Team full",
					right,
					if mobile then ay + bh + 5 else dh - bh - 7,
					infoW,
					bh,
					if row.support then c.Health else c.Pets,
					if usable and (row.support or hasSpace)
						then function()
							request(if row.support then "Unequip" else "AddSupport", function()
								setPicking(false)
								setDetail(false)
							end)
						end
						else nil,
					15
				)
			end
		end
		return M.tile(if mobile then pad else pad + gridW + 14, y, dw, dh, c.Deep, info)
	end
	if tab == "Pets" or tab == "Index" then
		local index = tab == "Index"
		local filterH = math.max(33, p.minAction or 0)
		local summaryH = if index then math.max(28, p.minAction or 0) + 4 elseif showEvolution and not picking then filterH + 7 else 0
		local browse = {}
		if showEvolution and not index and not picking and wallet then
			local walletW = math.min(196, gridW * 0.43)
			browse.Auto = K.label("Spare copies evolve pets automatically", 2, 1, gridW - walletW - 14,
				filterH, 15, { TextWrapped = true, TextColor3 = c.Sand })
			browse.Shards = M.button(
				"◆  " .. short(wallet.balance) .. " shards    +",
				gridW - walletW - 6,
				1,
				walletW,
				filterH,
				c.Pets,
				function()
					setPrompt("Shards")
				end,
				15
			)
		end
		local cards = {}
		local pos = 4
		if index then
			local readyBands = {}
			local function claim(bands)
				if sending.current then
					return
				end
				sending.current = true
				local count = 0
				if live then
					setWaiting(true)
					for _, name in bands do
						local ok, result = Roles.Request("ClaimIndex", nil, nil, nil, {
							band = name,
							indexClaimAll = #bands > 1,
						})
						if not ok then
							if not result.snapshot then
								toast("error", result.message, "ClaimIndex")
							end
							break
						end
						if Catalog.ClaimPacks[name] then
							count += 1
						end
					end
					setWaiting(false)
				else
					apply(function(old)
						local result = table.clone(old)
						result.claimed = table.clone(old.claimed)
						result.packs = table.clone(old.packs)
						for _, name in bands do
							if result.claimed[name] then
								continue
							end
							result.claimed[name] = true
							result.bonus += Catalog.Bonuses[name]
							local packKey = Catalog.ClaimPacks[name]
							if packKey then
								result.packs[packKey] = (result.packs[packKey] or 0) + 1
							end
						end
						return result
					end)
					for _, name in bands do
						if Catalog.ClaimPacks[name] then
							count += 1
						end
					end
				end
				if count > 0 then
					setAward(function(prev)
						return { run = prev.run + 1, count = count }
					end)
				end
				sending.current = false
			end
			local bandH = math.max(30, p.minAction or 0)
			local bandStep = bandH + (if p.compact then 4 else 10)
			local columnW = (gridW - 10) / 4
			local cardW, cardH = tileW, tileH
			if p.compact then
				-- Show the rarity caption in the first row. Short viewports can scroll
				-- the remaining cards while keeping a usable portrait touch target.
				cardW, cardH = Card.fit(columnW - 7, math.max(76, bodyH - summaryH - bandStep - 10))
			end
			local cascade = 0
			for i, band in C.bands do
				local n = 0
				for _, id in band do
					if (data.discovered or data.pets)[id] then
						n += 1
					end
				end
				local name = rarityNames[i]
				local rarityColor = rgb(C.rims[name])
				local hue, saturation = rarityColor:ToHSV()
				local bandColor = if name == "Common" then rgb("AEC6DF") else Color3.fromHSV(hue, math.min(1, saturation + 0.40), 0.94)
				local bonus = Catalog.Bonuses[name]
				local ready = bonus ~= nil and n == #band and not data.claimed[name]
				if ready then
					if #readyBands == 0 then
						cards.ScrollToClaim = e(ClaimScroll, { band = name, top = pos })
					end
					table.insert(readyBands, name)
				end
				cards[name] = M.button(
					name
						.. "   "
						.. n
						.. "/" .. #band
						.. (if ready then "    Claim +" .. bonus .. "%" elseif data.claimed[name] then "    ✓" elseif bonus then "    +" .. bonus .. "%" else ""),
					3,
					pos,
					gridW - 10,
					bandH,
					bandColor,
					if ready
						then function()
							claim({ name })
						end
						else nil,
					16,
					{
						free = ready,
						appear = 2 + cascade,
						disabledColor = bandColor:Lerp(K.ink, 0.13),
						layers = {
							Text = K.label(
								name
									.. "   "
									.. n
									.. "/" .. #band
									.. (if ready then "   ·   Claim +" .. bonus .. "%" elseif data.claimed[name] then "   ·   ✓" elseif bonus then "   ·   +" .. bonus .. "%" else ""),
								20,
								0,
								gridW - 56,
								bandH,
								15,
								{ TextXAlignment = Enum.TextXAlignment.Left }
							),
						},
					}
				)
				cards[name .. "RarityEdge"] = K.frame(10, pos + (bandH - 18) / 2, 5, 18, { Round = K.corner(2) },
					{ BackgroundColor3 = rarityColor, BackgroundTransparency = 0, ZIndex = 5 })
				pos += bandStep
				for j, id in band do
					local col = (j - 1) % 4
					cards[id] = e(Motion.Pop, {
						x = if p.compact then 5 + (col + 0.5) * columnW - cardW / 2 else 5 + col * (tileW + 7),
						y = pos + math.floor((j - 1) / 4) * (cardH + 13),
						w = cardW,
						h = cardH,
						index = 2 + cascade,
					}, {
						Card = card(
							id,
							data.pets[id],
							data.primary,
							id == selected,
							0,
							0,
							cardW,
							cardH,
							function()
								inspect(id)
							end,
							true, nil, (data.discovered or data.pets)[id] ~= nil
						),
					})
					cascade += 1
				end
				pos += math.ceil(#band / 4) * (cardH + 13)
			end
			local found = 0
			for _ in data.discovered or data.pets do
				found += 1
			end
			local summaryW = gridW - (if #readyBands > 0 then 112 else 10)
			browse.Bonus = K.label("+" .. data.bonus .. "% Cash & Power   ·   " .. found .. "/" .. #Catalog.Order .. " found",
				5, 0, summaryW, 28, if summaryW < 330 then 13 else 16,
				{ TextColor3 = c.Cash, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true })
			if #readyBands > 0 then
				browse.ClaimAll = M.button("Claim All", gridW - 102, 0, 96, summaryH - 4, c.Cash, function()
					claim(readyBands)
				end, 14, { appear = 6 })
			end
			if award.count > 0 then
				parts.PackAward = e(
					PackAward,
					{ key = award.run, count = award.count, x = pad, y = tabsY - 10, w = width / #tabs }
				)
			end
		else
			local n = 0
			for _, id in C.ownedOrder(data) do
				if data.pets[id] and (not picking or eligibleSupport(id)) then
					-- I6 / I13: tiles pop in left to right after tabs, grow under the pointer, squash when picked.
					cards[id] = e(Motion.Pop, {
						x = 5 + (n % 4) * (tileW + 7),
						y = 5 + math.floor(n / 4) * (tileH + 12),
						w = tileW,
						h = tileH,
						index = 2 + n,
					}, {
						[if picking and n == 0 then "SuggestedCompanion" else "Card"] = card(
							id,
							data.pets[id],
							data.primary,
							id == selected,
							0,
							0,
							tileW,
							tileH,
							function()
								inspect(id)
							end,
							false,
							if id ~= selected or (p.compact and not detail) then unlocks[id] else nil
						),
					})
					local blink = blinks[id]
					if blink then
						cards["Blink" .. id] = e(TileBlink, {
							key = tostring(blink.at),
							x = 5 + (n % 4) * (tileW + 7),
							y = 5 + math.floor(n / 4) * (tileH + 12),
							w = tileW,
							h = tileH,
							burst = blink.burst,
							done = function()
								setBlinks(function(old)
									if old[id] == nil or old[id].at ~= blink.at then
										return old
									end
									local nextBlinks = table.clone(old)
									nextBlinks[id] = nil
									return nextBlinks
								end)
							end,
						})
					end
					n += 1
				end
			end
			if picking and n == 0 then
				cards.Empty = K.label("No spare pets. Open a pack or move a pet out of the pen.", 10, 4, gridW - 28, 48, 16, { TextWrapped = true })
			end
			pos = math.max(56, 8 + math.ceil(n / 4) * (tileH + 12))
		end
		local showGrid = not p.compact or not detail
		browse.Grid = M.scroll(0, summaryH, gridW, if index then bodyH - summaryH else bodyH - footer - summaryH - 8, pos, cards)
		parts.Browse = e(TabFade, {
			key = "Browse_" .. tab,
			tab = tab,
			x = pad,
			y = y,
			w = gridW,
			h = bodyH,
			visible = showGrid,
			innerRef = gridRef,
		}, browse)
		if (not p.compact or detail) and (not picking or eligibleSupport(selected)) then
			parts.Inspector = presentDetail()
		end
		if picking and showGrid then
			parts.AllPets = M.button("Show all pets", pad, h - footer - 10, gridW, footer, c.Pets, function()
				setPicking(false)
			end)
		elseif showGrid and not index then
			local bw = math.floor((gridW - 8) / 2)
			local fy = h - footer - 10
			local best = if keepStarter then Catalog.ViewKey(keepStarter) else C.best(data)
			parts.EquipBest = M.button(
				"Equip Best",
				pad,
				fy,
				bw,
				footer,
				c.Upgrades,
				if usable and best and not tutorialPacks
					then function()
						if live then
							recommend(best)
							setPrompt("Best")
							return
						end
						if best and data.pets[best].pen then
							toast("info", C.species[best].name .. " left the pen to join you", "EquipBest")
						end
						apply(function(old)
							return C.equip(old, C.best(old))
						end)
					end
					else nil,
				nil,
				{ appear = 7 }
			)
			local teamText = if live
				then string.format("Team %d/%d", data.teamCount, data.teamCapacity)
				else "Primary " .. (if data.primary then "1" else "0") .. "/1"
			local income = if live and p.roleSnapshot.rate ~= nil then p.roleSnapshot.rate else C.income(data)
			local summary = teamText .. "\nPen +$" .. PenIncome.format(income) .. "/s"
			parts.Totals = if live
				then M.button(
					summary,
					pad + bw + 8,
					fy,
					gridW - bw - 8,
					footer,
					c.Worlds,
					if usable
						then function()
							setPrompt("Team")
						end
						else nil,
					15,
					{ appear = 8 }
				)
				else K.label(
					summary,
					pad + bw + 8,
					fy,
					gridW - bw - 8,
					footer,
					15,
					{ TextWrapped = true }
				)
		end
	else
		local packs = tab == "Packs"
		local entries = if packs then data.packs else data.items
		local i = 0
		local owned = 0
		if packs then
			for _, key in C.packOrder do
				if (entries[key] or 0) > 0 then
					owned += 1
				end
			end
		end
		local columns = if packs then math.min(math.max(owned, 1), math.clamp(math.floor(width / (if p.compact then 135 else 185)), 2, 4))
			else math.max(2, math.floor(width / 155))
		local tw = math.floor((width - 12 - (columns - 1) * 8) / columns)
		if packs then
			tw = math.min(tw, 270, math.max(108, math.floor((bodyH - 8) / 1.86)))
		end
		local th = if packs then math.min(bodyH - 8, math.floor(tw * 1.96)) else math.min(205, bodyH - 8)
		local inset = if packs and owned <= columns then math.max(0, math.floor((bodyH - th - 8) / 2)) else 0
		local tileFooter = 30
		local oddsSize = math.clamp(math.floor(tw * 0.21), 32, 40)
		local tiles = {}
		local itemNames = { "Power tonic" }
		if live then
			itemNames = {}
			for _, potion in Progression.Potions do
				table.insert(itemNames, potion.name)
			end
		end
		for _, name in (if packs then C.packOrder else itemNames) do
			if (entries[name] or 0) > 0 then
				local xTile, yTile = (i % columns) * (tw + 8), math.floor(i / columns) * (th + 8)
				if packs then
					local inRow = math.min(columns, owned - (i - i % columns))
					xTile += math.floor((width - inRow * (tw + 8) + 8) / 2)
				end
				yTile += inset
				local layers = if packs then function(state)
					local art = packDisplay(name, entries[name], tw, th, state)
					if name == "Apprentice" and (lessonPet or tutorialEpic) then
						local note = if lessonPet then "3× " .. lessonPet.name else "1 Epic guaranteed"
						art.Guarantee = K.label(note, 4, th * 0.65, tw - 8, th * 0.09, 16,
							{ TextScaled = true, TextColor3 = c.Sand, ZIndex = 9 })
					end
					return art
				end else {
					Art = if live and potionByName(name)
						then e("ImageLabel", {
							Position = UDim2.fromOffset(4, 6),
							Size = UDim2.fromOffset(tw - 8, th - 40),
							BackgroundTransparency = 1,
							Image = Art.Card[potionByName(name).id] or "",
							ScaleType = Enum.ScaleType.Fit,
							ZIndex = 4,
						})
						else K.icon("Power", 4, 14, tw - 8, th - 48),
					Text = K.label(
						name,
						3,
						th - tileFooter + 2,
						tw - 32,
						tileFooter - 4,
						13,
						{ TextWrapped = true }
					),
					Count = K.label(
						"Qty " .. entries[name],
						6,
						th - tileFooter,
						tw - 12,
						tileFooter - 4,
						18,
						{ TextXAlignment = Enum.TextXAlignment.Right }
					),
				}
				-- The first pack tile is named for the tutorial spotlight (handoff §10).
				tiles[if packs and (if lessonPet or tutorialEpic then name == "Apprentice" else i == 0) then "PackTile" else name] = e(K.Button, {
					name = name,
					x = xTile,
					y = yTile,
					w = tw,
					h = th,
					plain = packs,
					color = c.Pets,
					-- I13: tiles pop in left to right after tabs; packs keep the tile still and move the art.
					appear = 2 + i,
					hoverScale = if packs then 1 else nil,
					pressScale = if packs then 0.97 else nil,
					layers = layers,
					activate = if usable
						then function()
							setPack(name)
							setQuantity(if name == "Apprentice" and lessonPet then 3 else 1)
							setPrompt(if live and packs then "LivePack" elseif packs then "Pack" else "Item")
						end
						else nil,
				})
				if packs then
					tiles[name .. "Odds"] = K.frame(xTile + tw * 0.84 - oddsSize / 2, yTile + math.floor(th * 0.15 - oddsSize / 2), oddsSize, oddsSize, {
						Button = e(K.Button, {
							x = 0, y = 0, w = oddsSize, h = oddsSize, color = c.Worlds, plain = true,
							appear = 2 + i,
							layers = {
								Disc = K.frame(3, 3, oddsSize - 6, oddsSize - 6, {
									Round = K.corner(oddsSize),
									Edge = K.stroke(rgb("101C37"), 2),
									Shine = e("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb("87F6FF"), rgb("258CFF")) }),
								}, { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1) }),
								Mark = K.label("?", 0, 0, oddsSize, oddsSize, math.floor(oddsSize * 0.57)),
							},
							activate = function()
								setPack(name)
								setPrompt("Odds")
							end,
						}),
					}, { ZIndex = 9 })
				end
				i += 1
			end
		end
		if packs and i > 0 then
			parts.PackBackdrop = K.frame(0, y - 5, w, bodyH + 16, { Round = K.corner(8) }, {
				BackgroundColor3 = rgb("102B55"), BackgroundTransparency = 0.08, ZIndex = 0,
			})
		end
		parts.Shelf = e(TabFade, {
			key = "Shelf_" .. tab,
			tab = tab,
			x = pad,
			y = y,
			w = width,
			h = bodyH,
		}, {
			Scroll = M.scroll(0, 0, width, bodyH, math.ceil(i / columns) * (th + 8), tiles),
		})
		if i == 0 then
			parts.Empty = K.label(
				if packs then "No packs yet"
					else "Your expedition items appear here.",
				pad,
				y,
				width,
				bodyH - 48,
				21,
				{ TextWrapped = true }
			)
			if packs then
				parts.Shop = M.button("Buy packs", (w - 152) / 2, h - 61, 152, 44, c.Shop, function()
					p.open("Shop")
				end)
			end
		end
	end
	if prompt == "Reveal" then
		return e(Reveal, {
			key = "Reveal" .. revealRun,
			returnPanel = M.shell(p, "Pets", w, h, parts, back),
			width = p.width,
			height = p.height,
			compact = p.compact,
			collection = data,
			setCollection = p.setCollection,
			pack = pack,
			quantity = quantity,
			draws = packDraws,
			evolutions = evolutions,
			receiptOnly = receiptOnly,
			backHandler = revealBack,
			-- A single live pack can chain into the next one of its kind from the receipt.
			quick = revealRun > 0,
			remaining = if not tutorialReceipt.current and live and packDraws and quantity == 1 then data.packs[pack] or 0 else 0,
			onNext = if live
				then function(done)
					-- Acknowledge only the collected batch. If the next reply arrives
					-- after the view closes, its receipt stays available on reopen.
					local fresh = acknowledge()
					local draws, changes
					if fresh then
						request("OpenPack", function(_, result)
							draws = revealDraws(result, pack)
							changes = result.evolutions
							local receipt = result.snapshot.openReceipt
							nextReceiptId.current = receipt and receipt.id
						end, nil, { pack = pack, quantity = 1 }, fresh)
					end
					done(draws, changes)
				end
				else nil,
			restart = function(draws, changes)
				receiptId.current = nextReceiptId.current
				nextReceiptId.current = nil
				setPackDraws(draws)
				setEvolutions(changes)
				setRevealRun(revealRun + 1)
			end,
			dismiss = function()
				if receiptId.current and not sending.current then
					task.spawn(acknowledge)
				end
				if tutorialReceipt.current then
					tutorialReceipt.current = false
					setPage("Pets")
				end
				setPackDraws(nil)
				setReceiptOnly(false)
				setEvolutions(nil)
				setRevealRun(0)
				setPrompt("")
			end,
		})
	end
	if prompt == "Team" then
		local pw = math.min(w - 28, 390)
		local ph = math.min(h - 12, 300)
		local listH = ph - 103
		local occupants = { [1] = data.primary }
		for key, owned in data.pets do
			if owned.support then
				occupants[owned.support] = key
			end
		end
		local slots = {}
		for slot = 1, Team.MaxSlots do
			local occupant = occupants[slot]
			local price = Team.SlotPrices[slot]
			local unlocked = slot <= data.teamCapacity
			local nextSlot = slot == data.teamCapacity + 1
			local sku = Team.Passes[slot] and "pass/" .. Team.Passes[slot]
			local offer = sku and Offers[sku]
			local role = if slot == 1 then "Primary" else "Support " .. slot
			local text = if unlocked
				then role .. " · " .. (if occupant then C.species[occupant].name else "Empty")
				elseif slot == 2 then role .. " · Defeat " .. Team.Gates[2].name
				elseif not nextSlot then role .. " · Locked"
				elseif offer then role .. " · R$ " .. offer.price
				else role .. " · $" .. short(price) .. " · Upgrades"
			slots[role] = M.button(
				text,
				0,
				(slot - 1) * 41,
				pw - 28,
				37,
				if unlocked then c.Pets elseif offer then c.Robux else c.Cash,
				if usable and nextSlot and slot > 2 and (not offer or (live and not offer.blocked and not offer.offSale))
					then function()
						if offer then
							Roles.Checkout({ kind = "shop", key = sku })
						else
							p.open("Upgrades")
						end
					end
					else nil,
				16
			)
		end
		parts.Prompt = e(PromptLayer, {
			w = w,
			h = h,
			pw = pw,
			ph = ph,
			window = M.tile(0, 0, pw, ph, c.Deep, {
				Title = K.label("Pet team · " .. data.teamCount .. "/" .. data.teamCapacity, 12, 4, pw - 24, 28, 21),
				Cash = K.label(
					"Cash $" .. short(p.roleSnapshot.cash),
					12,
					31,
					pw - 24,
					20,
					16,
					{ TextColor3 = c.Cash }
				),
				Slots = M.scroll(12, 52, pw - 24, listH, Team.MaxSlots * 41, slots),
				Close = M.button("Close", 12, ph - 46, pw - 24, 39, c.Worlds, if not waiting then back else nil),
			}),
		})
	elseif prompt == "Shards" and wallet then
		local pw, ph = math.min(430, w-24), math.min(350, h-12)
		parts.Prompt = e(PromptLayer, {w=w, h=h, pw=pw, ph=ph, window=e(EvolutionPanel, {
			key="Wallet", w=pw, h=ph, wallet=wallet, walletOnly=true, close=back,
		})})
	elseif (prompt == "Review" or prompt == "Success") and preview then
		local done = prompt == "Success"
		local touch = game:GetService("UserInputService").TouchEnabled
		local pw, ph = math.min(if touch then 702 else 635, w - 12), math.min(if touch then 421 else 377, h - 10)
		local q = preview.quote.rows[1]
		local key = Catalog.ViewKey(q.species)
		local current = data.primary and data.pets[data.primary]
		local better = done
			and not pinned
			and q.action ~= "Recycle"
			and C.best(data) == key
			and data.primary ~= key
			and (
				not current
				or (Starters.Score(q.species, q.nextLevel) or 0)
					> (Starters.Score(current.species, current.level) or 0)
			)
		parts.Prompt = e(
			PromptLayer,
			{
				w = w,
				h = h,
				pw = pw,
				ph = ph,
				window = e(EvolutionPanel, {
					key = prompt .. tostring(preview.amount or 0),
					pen = data.pets[key] and data.pets[key].pen,
					multiplier = p.roleSnapshot.penCashMultiplier or 1,
					earn = function()
						setPrompt("Shards")
					end,
					w = pw,
					h = ph,
					done = done,
					preview = preview.quote,
					wallet = wallet,
					reduced = reducedEffects(),
					waiting = waiting,
					enabled = usable and Catalog.Rules.operations,
					close = back,
					quantity = function(amount)
						review("Recycle", amount)
					end,
					equip = if better
						then function()
							recommend(key)
							setPrompt("Best")
						end
						else nil,
					confirm = function()
						advance(key, preview.intent, preview.quote.key, preview.amount)
					end,
				}),
			}
		)
	elseif prompt == "Odds" then
		local pw, ph = math.min(w - 28, 430), math.min(h - 20, 420)
		local lines = {}
		local function line(label)
			local index = #lines
			table.insert(lines, K.label(label, 4, index * 26, pw - 42, 25, 15))
		end
		local definition = Catalog.Packs[pack]
		if definition then
			if pack == "Apprentice" and lessonPet then
				line("Pack 1 · 3× " .. lessonPet.name .. " (100%)")
				line("Packs 2 and 3 · odds per draw")
			elseif pack == "Apprentice" and tutorialEpic then
				line("First draw · guaranteed Epic")
				line("Remaining draws")
			end
			for _, outcome in definition.odds do
				line(Catalog.Pets[outcome.id].name .. "   " .. oddsText(Catalog.Chance(definition, outcome, data.luck or 1)))
			end
		elseif pack == "Mystery" then
			for _, key in Catalog.PackOrder do
				if Catalog.Mystery[key] then
					line(packName(key) .. "   " .. Catalog.Mystery[key] .. "%")
				end
			end
		else
			for _, id in Starters.Order do
				line(Catalog.Pets[id].name .. "   " .. oddsText(1 / #Starters.Order))
			end
		end
		parts.Prompt = e(PromptLayer, { w = w, h = h, pw = pw, ph = ph, window = M.tile(0, 0, pw, ph, c.Deep, {
			Title = K.label(packName(pack), 8, 4, pw - 16, 31, 20),
			Unit = K.label(if pack == "Mystery" then "Chance per wrapper" else "Chance per draw", 8, 34, pw - 16, 22, 15),
			List = M.scroll(10, 62, pw - 20, ph - 122, #lines * 26, lines),
			Close = M.button("Back", 12, ph - 48, pw - 24, 38, c.Worlds, back),
		}) })
	elseif prompt ~= "" then
		local pw = math.min(w - 28, 390)
		local lesson = prompt == "LivePack" and pack == "Apprentice" and lessonPet
		local ph = if not lesson and (prompt == "Pack" or prompt == "LivePack") and (data.packs[pack] or 0) > 1 then 209 else 162
		local message, action, label, openBatch
		if prompt == "Best" and recommended and data.pets[recommended] then
			local team = recommendedTeam(data, keepStarter)
			local loss, names = 0, {}
			for slot, id in team do
				local member = data.pets[Catalog.ViewKey(id)]
				if member.pen then
					loss += Catalog.Rate(id, member.level)
				end
				if slot > 1 then
					table.insert(names, Catalog.Pets[id].name)
				end
			end
			local cost = if loss > 0 then "Pen −$" .. PenIncome.format(loss * penMultiplier) .. "/s"
				else "No pen income lost"
			message = if keepStarter then C.species[recommended].name .. " stays primary"
				else "Primary · " .. C.species[recommended].name
			if #names > 0 then
				message ..= "\nSupport · " .. table.concat(names, ", ")
			end
			message ..= "\n" .. cost
			label = "Equip Best"
			usable = usable and team[1] == data.pets[recommended].species
			action = if usable
				then function()
					request("EquipBest", function()
						selectPet(recommended)
						setPrompt("")
					end, nil, { best = table.concat(team, ",") })
				end
				else nil
		elseif prompt == "LivePack" then
			local guaranteed = pack == "Apprentice" and tutorialEpic
			local amount = if lesson then 3 else quantity
			message = if lesson then "3 Apprentice Packs\n3× " .. lesson.name .. " + 6 draws"
				else packName(pack) .. "\n" .. (if guaranteed then "First pack · 1 Epic guaranteed" else (data.packs[pack] or 0) .. " owned")
			label = if waiting then "Opening…" else "Open " .. amount
			openBatch = function(count)
				local firstOpening = p.roleSnapshot.tutorial == Tutorial.Index.Open
				setQuantity(count)
				request("OpenPack", function(messageText, result)
					local receipt = result.snapshot.openReceipt
					receiptId.current = receipt and receipt.id
					tutorialReceipt.current = (receipt and receipt.tutorial == true) or guaranteed == true
						or (firstOpening and not p.roleSnapshot.guaranteedPack)
					local draws = revealDraws(result, pack)
					if draws then
						setPackDraws(draws)
						setEvolutions(result.evolutions)
						setPrompt("Reveal")
					else
						setPackReceipt(messageText)
						setPrompt("PackGranted")
					end
				end, nil, { pack = pack, quantity = count })
			end
			action = if usable then function()
				openBatch(amount)
			end else nil
		elseif prompt == "PackGranted" then
			message = packReceipt
			label = "Done"
			action = function()
				if receiptId.current then
					task.spawn(acknowledge)
				end
				setPrompt("")
			end
		elseif prompt == "Pack" then
			message = packName(pack) .. "\n" .. data.packs[pack] .. " owned"
			label = "Open " .. quantity
			action = function()
				setPrompt("Reveal")
			end
		elseif prompt == "Item" and live and potionByName(pack) then
			local potion = potionByName(pack)
			message = string.format(
				"%s\n×%g %s for five minutes  ·  %d in bag",
				potion.name,
				potion.multiplier,
				potion.effect,
				data.items[pack] or 0
			)
			label = "Use tonic"
			action = function()
				setPrompt("")
				task.spawn(Roles.Request, "UsePotion", nil, nil, nil, { item = potion.id })
			end
		elseif prompt == "Item" then
			message = "Power tonic\n×1.5 Power for five minutes"
			label = "Use tonic"
			action = function()
				apply(function(old)
					local r = table.clone(old)
					r.items = table.clone(old.items)
					r.items["Power tonic"] -= 1
					r.powerUntil = math.max(
						os.clock(),
						old.powerUntil or (if p.fixture == "High Power" then os.clock() + 300 else 0)
					) + 300
					return r
				end)
				setPrompt("")
			end
		else
			message = "One evolution level\nPurchase preview"
			label = "Back"
			action = function()
				setPrompt("")
			end
		end
		parts.Prompt = e(PromptLayer, {
			w = w,
			h = h,
			pw = pw,
			ph = ph,
			window = M.tile(0, 0, pw, ph, c.Deep, {
				PackArt = if prompt == "Pack" or prompt == "LivePack" then e(Motion.CoinSpin, {
					x = 18, y = 8, w = 56, h = 83, active = false, spin = pack, zIndex = 4,
				}, { Print = e(Motion.PackArt, { pack = pack, zIndex = 4 }) }) else nil,
				Text = K.label(message, if prompt == "Pack" or prompt == "LivePack" then 83 else 12, 10,
					if prompt == "Pack" or prompt == "LivePack" then pw - 95 else pw - 24, 85, 19, { TextWrapped = true }),
				Batch = if openBatch and ph > 162 then M.button("Open " .. math.min(10, data.packs[pack]), 12, 91,
					(pw - 32) / 2, 42, c.Upgrades, if usable then function() openBatch(math.min(10, data.packs[pack])) end else nil) else nil,
				Quantity = if ph > 162
					then M.button("Qty " .. quantity, if openBatch then pw / 2 + 4 else 12, 91, if openBatch then (pw - 32) / 2 else pw - 24, 42, c.Worlds, function()
						setQuantity(quantity % math.max(1, math.min(10, data.packs[pack] or 0)) + 1)
					end)
					else nil,
				Back = M.button("Close", 12, ph - 59, (pw - 32) / 2, 44, c.Health, if not waiting then back else nil),
				[if prompt == "LivePack" or prompt == "Pack" then "OpenOne" else "Accept"] = M.button(
					label,
					pw / 2 + 4,
					ph - 59,
					(pw - 32) / 2,
					44,
					c.Upgrades,
					action
				),
			}),
		})
	end
	return M.shell(p, "Pets", w, h, parts, back)
end
