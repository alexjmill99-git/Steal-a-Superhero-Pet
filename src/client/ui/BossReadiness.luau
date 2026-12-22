local R = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local React = require(R.Packages.React)
local P = require(R.Shared.Progression)
local Catalog = require(R.Shared.Pets.PackCatalog)
local Roster = require(R.Shared.Enemies.Roster)
local Art = require(R.Shared.GearCardArt)
local Targets = require(R.Shared.BossReadiness)
local K = require(script.Parent.HudKit)
local player = game.Players.LocalPlayer
local e, rgb = React.createElement, Color3.fromHex
local Boss = {}

function Boss.useVisit(live)
	local visit, set = React.useState(false)
	React.useEffect(function()
		if not live then
			return
		end
		local function read()
			set(player:GetAttribute("BossVisit") or false)
		end
		local signal = player:GetAttributeChangedSignal("BossVisit"):Connect(read)
		read()
		return function()
			signal:Disconnect()
		end
	end, { live })
	React.useLayoutEffect(function()
		if not live or not visit then
			return
		end
		-- Consume held movement through the whole menu stack, including on touch.
		Run:BindToRenderStep("BossVisit", Enum.RenderPriority.Input.Value + 1, function()
			player:Move(Vector3.zero)
		end)
		return function()
			Run:UnbindFromRenderStep("BossVisit")
		end
	end, { live, visit })
	return live and visit
end

local function rows(s, goal)
	local aura = P.Auras[goal.aura]
	local hp, crit = P.Rank(s, "health"), P.Rank(s, "crit")
	local pet = s.primary and s.roster[s.primary]
	local mult = if pet then Catalog.Coefficient(s.primary, pet.level) else 0
	local power = player:GetAttribute("BatPower") or s.power or 0
	local function row(label, color, icon, current, target, ready, destination, stat)
		return {
			label = label,
			color = color,
			icon = icon,
			current = current,
			target = target,
			ready = ready,
			destination = destination,
			stat = stat,
		}
	end
	return {
		row(
			"Aura",
			K.colors.Auras,
			aura and aura.id or "A01",
			("%g×"):format(P.AuraMultiplier(s)),
			("%g×"):format(aura and aura.multiplier or 1),
			P.AuraMultiplier(s) >= (aura and aura.multiplier or 1),
			"Auras"
		),
		row("Power", K.colors.Power, "Power", Roster.Short(power), Roster.Short(goal.power), power >= goal.power, "BossPowerTips"),
		row(
			"Max health",
			K.colors.Health,
			"Health",
			"Rank " .. hp,
			"Rank " .. goal.health,
			hp >= goal.health,
			"Upgrades",
			"health"
		),
		row(
			"Critical chance",
			K.colors.Cash,
			"Jab",
			P.UpgradeText("crit", crit),
			P.UpgradeText("crit", goal.crit),
			crit >= goal.crit,
			"Upgrades",
			"crit"
		),
		row(
			"Primary pet",
			K.colors.Worlds,
			"Pets",
			if pet then ("%g× DMG"):format(mult) else "None",
			("%g× DMG"):format(goal.pet),
			mult >= goal.pet,
			"Pets"
		),
	}
end

local function mark(ok, y, size)
	local function bar(x, offset, length, rotation)
		return K.frame(
			x * size,
			offset * size,
			length * size,
			size * 0.14,
			{ Round = K.corner(3), Edge = K.stroke(K.ink, 1.5) },
			{ BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), Rotation = rotation, ZIndex = 4 }
		)
	end
	return K.frame(594 - size / 2, y - size / 2, size, size, {
		Base = K.plate(if ok then K.colors.Upgrades else K.colors.Health, 7, false),
		A = if ok then bar(0.13, 0.49, 0.36, 45) else bar(0.16, 0.43, 0.68, 45),
		B = if ok then bar(0.27, 0.42, 0.63, -47) else bar(0.16, 0.43, 0.68, -45),
	}, { ZIndex = 3 })
end

function Boss.View(p)
	local zone = Roster.ZoneByKey[p.visit:match("^[^:]+")]
	local boss = zone.guardian
	local goal = Targets[boss.template]
	local small = p.compact or p.height < 620
	local top, step, bottom = if small then 68 else 94, if small then 50 else 65, if small then 56 else 78
	local head = if small then 30 else 42
	local height = top + head + 5 * step + bottom + 22
	local inset = p.menuInset or 0
	local scale = math.min((p.width - 20) / 662, (p.height - inset - 24) / height, 1)
	local face = top - 2
	local left = { TextXAlignment = Enum.TextXAlignment.Left }
	local gold = rgb("FFE287")
	local body = {
		Scale = e("UIScale", { Scale = scale }),
		Round = K.corner(14),
		Rim = K.stroke(K.ink, 3),
		Header = K.frame(0, 0, 662, top, {
			Plate = K.plate(K.colors.Cash, 12, true),
			Portrait = e("ImageLabel", {
				Position = UDim2.fromOffset(16, -4),
				Size = UDim2.fromOffset(face, face),
				Image = "rbxassetid://93761047814807",
				ImageRectSize = Vector2.new(194, 194),
				ImageRectOffset = Vector2.new(
					(zone.index - 1) % 5 * 200 + 3,
					math.floor((zone.index - 1) / 5) * 200 + 3
				),
				Rotation = -5,
				ZIndex = 4,
			}, { Round = K.corner(12), Rim = K.stroke(K.ink, 3) }),
			Name = K.label(
				Roster.Templates[boss.template].displayName,
				face + 33,
				4,
				662 - face - 148,
				top * 0.54,
				34,
				{ TextXAlignment = Enum.TextXAlignment.Left, TextScaled = true }
			),
			Level = K.label(
				"Lv. " .. boss.level,
				548,
				top * 0.15,
				98,
				top * 0.39,
				20,
				{ TextColor3 = gold, BackgroundTransparency = 0, BackgroundColor3 = K.ink }
			),
			Subtitle = K.label(
				"Recommended upgrades",
				face + 33,
				top * 0.56,
				410,
				top * 0.33,
				if small then 18 else 21,
				{ TextColor3 = K.ink, TextXAlignment = Enum.TextXAlignment.Left }
			),
		}, { ZIndex = 3 }),
		Lock = K.icon("Lock", 21, height - bottom * 0.5 - 23, 38, 38),
		Note = K.label("The boss won’t attack until you steal the pack!", 65, height - bottom - 4, 402, bottom, 17, left),
		OK = K.button("OK", 482, height - bottom, 166, bottom - 12, K.colors.Upgrades, {
			Label = K.label("OK!", 0, 0, 166, bottom - 12, 30),
		}, function()
			R.EnemyNet.AcceptBossVisit:FireServer(p.visit)
		end),
	}
	local list = {
		Round = K.corner(10),
		Edge = K.stroke(K.ink, 2),
		Stat = K.label("Stat", 21, 0, 185, head, 18, left),
		You = K.label("You", 251, 0, 148, head, 18),
		Recommended = K.label("Recommended", 399, 0, 169, head, 17, { TextColor3 = gold }),
	}
	for i, row in rows(p.roleSnapshot, goal) do
		local y, h = head + (i - 1) * step, step - 6
		local sz = math.min(h - 4, 46)
		local art = Art[row.icon]
		local icon = if art
			then e("ImageLabel", {
				Position = UDim2.fromOffset(6, (h - sz) / 2),
				Size = UDim2.fromOffset(sz, sz),
				Image = art.image,
				ImageRectSize = Vector2.new(506, 506),
				ImageRectOffset = art.offset,
				BackgroundTransparency = 1,
				ZIndex = 4,
			})
			else K.icon(row.icon, 5, (h - sz) / 2, sz, sz)
		list["Row" .. i] = K.frame(7, y, 624, h, {
			Round = K.corner(8),
			Stat = K.button(row.label, 0, 0, 244, h, row.color, {
				Icon = icon,
				Label = K.label(row.label, sz + 10, 0, 206 - sz, h, 19, left),
				Arrow = K.label("›", 216, 0, 24, h, 30),
			}, function()
				p.openStat(row.destination, row.stat)
			end),
			You = K.label(row.current, 250, 0, 136, h, 21),
			Target = K.label(row.target, 392, 0, 169, h, 21, { TextColor3 = gold }),
			Status = mark(row.ready, h / 2, math.min(39, h - 9)),
		}, { BackgroundColor3 = rgb("314D78"), BackgroundTransparency = 0, ZIndex = 2 })
	end
	body.List = K.frame(
		12,
		top + 8,
		638,
		head + 5 * step + 2,
		list,
		{ BackgroundColor3 = rgb("192D4B"), BackgroundTransparency = 0 }
	)
	return K.frame(0, 0, p.width, p.height, {
		Panel = K.frame(p.width / 2, (p.height + inset) / 2, 662, height, body, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0,
			BackgroundColor3 = K.colors.Shell,
		}),
	}, { Active = true, BackgroundTransparency = 0.48, BackgroundColor3 = K.ink, SelectionGroup = true })
end

local function dumbbell()
	local function part(x, y, w, h, color)
		return K.frame(x, y, w, h, { Round = K.corner(4), Edge = K.stroke(K.ink, 2) }, {
			BackgroundTransparency = 0,
			BackgroundColor3 = rgb(color),
			ZIndex = 4,
		})
	end
	return K.frame(0, 0, 64, 64, {
		Bar = part(1, 28, 62, 9, "E1F5FF"),
		Left = part(10, 11, 12, 42, "429DFF"),
		Right = part(42, 11, 12, 42, "429DFF"),
		CapL = part(3, 18, 8, 28, "90EBFF"),
		CapR = part(53, 18, 8, 28, "90EBFF"),
	}, { Rotation = -30 })
end

-- A child of the current visit. Back pops only this page, keeping the boss paused.
function Boss.PowerTips(p)
	local zone = p.visit and Roster.ZoneByKey[p.visit:match("^[^:]+")]
	local streak = player:GetAttribute("StreakSeconds") or P.StreakSeconds(0)
	local inset = p.menuInset or 0
	local scale = math.min((p.width - 20) / 620, (p.height - inset - 20) / 414, 1)
	local function tip(y, icon, title, text, optional)
		return K.frame(12, y, 596, 82, {
			Round = K.corner(10),
			Art = K.frame(10, 9, 64, 64, { Icon = icon }),
			Title = K.label(title, 88, 7, 494, 33, 23, {
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if optional then rgb("C9D9EF") else rgb("FFE287"),
			}),
			Detail = K.label(text, 88, 40, 494, 32, 18, { TextXAlignment = Enum.TextXAlignment.Left }),
		}, { BackgroundTransparency = 0, BackgroundColor3 = rgb(if optional then "314D78" else "192D4B") })
	end
	local panel = {
		Scale = e("UIScale", { Scale = scale }),
		Round = K.corner(14),
		Rim = K.stroke(K.ink, 3),
		Header = K.frame(0, 0, 620, 62, {
			Plate = K.plate(K.colors.Power, 12, true),
			Icon = K.icon("Power", 117, 2, 58, 58),
			Title = K.label("How to gain Power", 176, 0, 334, 62, 32),
		}),
		Fight = tip(
			72,
			K.icon("Jab", 0, 0, 64, 64),
			"Fight monsters in " .. (if zone then zone.title else "this area"),
			("Beat the next one within %gs for bonus Power."):format(streak)
		),
		Lift = tip(162, dumbbell(), "Lift weights at your base", "Upgrade your lifting station for more Power per lift."),
		Boost = tip(
			252,
			K.icon("Shop", 4, 4, 56, 56),
			"Optional Robux boost",
			"Find Power multipliers on the right of your screen.",
			true
		),
		Back = K.button("Back", 175, 346, 270, 56, K.colors.Upgrades, {
			Label = K.label("Back to boss", 0, 0, 270, 56, 25),
		}, p.back),
	}
	return K.frame(0, 0, p.width, p.height, {
		Panel = K.frame(p.width / 2, (p.height + inset) / 2, 620, 414, panel, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0,
			BackgroundColor3 = K.colors.Shell,
		}),
	}, { Active = true, BackgroundTransparency = 0.48, BackgroundColor3 = K.ink, SelectionGroup = true })
end

return Boss
