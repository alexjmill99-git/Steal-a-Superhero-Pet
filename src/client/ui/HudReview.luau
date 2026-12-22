local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local F = require(script.Parent.HudFixtures)
local G = require(script.Parent.HudGroups)
local RunService = game:GetService("RunService")
local PlayerSettings = require(script.Parent.PlayerSettings)
local c = K.colors
local e = React.createElement

-- A route handoff displays its HUD context until the full U1 destination is mounted.
local function summary(route)
	local values = {
		["Starter cache"] = { "Rewards", "Starter cache", "One-time pack offer" },
	}
	if values[route] then
		return table.unpack(values[route])
	end
	local gift = string.find(route, "Gift", 1, true)
	local icon = if string.find(route, "Cash", 1, true) then "Cash" else "Power"
	return if gift then "Rewards" else icon,
		route,
		if gift then "Gift preview  ·  " .. icon .. " multiplier" else "Offer preview"
end

return function(p)
	if p.route == "Settings" then
		return e(PlayerSettings, p)
	elseif p.route == "HUD review" and not RunService:IsStudio() then
		return nil
	end
	local w = math.min(350, p.width - 24)
	local h = if p.route == "HUD review"
		then 290
		elseif p.route == "Boosts" or p.route == "Menu" then 240
		else 166
	local inside = {
		Case = K.plate(c.Deep, 12, false),
		Title = K.label(p.route, 16, 8, w - 78, 36, 25, { TextXAlignment = Enum.TextXAlignment.Left }),
		Close = K.button("Close", w - 55, 9, 44, 38, c.Health, { Text = K.label("×", 0, -1, 44, 36, 27) }, p.back),
	}
	local function item(name, x, y, width, icon, color, action, caption)
		inside[name] = K.button(name, x, y, width, 43, color, {
			Art = K.icon(icon, 3, 2, 39, 39),
			Label = K.label(caption or name, 41, 0, width - 43, 43, 15, { TextWrapped = true }),
		}, action)
	end
	if p.route == "HUD review" and RunService:IsStudio() then
		inside.Section = K.label(
			"HUD review",
			16,
			58,
			w - 32,
			22,
			16,
			{ TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = c.Sand }
		)
		local bw = (w - 40) / 2
		for i, name in F.order do
			inside[name] = K.button(
				name,
				16 + (i - 1) % 2 * (bw + 8),
				84 + math.floor((i - 1) / 2) * 36,
				bw,
				29,
				if name == p.fixture then c.Teal else c.Deep,
				{ Title = K.label(name, 0, 0, bw, 29, 15) },
				function()
					p.nextFixture(name)
				end
			)
		end
		item("Live game", 16, 233, bw, "Pets", c.Teal, function()
			p.nextFixture("Live")
		end)
		item("Next objective", 24 + bw, 233, bw, "Worlds", c.Deep, p.nextStep)
	elseif p.route == "Boosts" or p.route == "Menu" then
		local entries = if p.route == "Menu"
			then F.routes
			else { "Starter cache", "2× Power", "2× Cash", "+15K Power", "+60K Power", "+250K Power" }
		local bw = (w - 42) / 2
		local offers = G.offerState()
		local i = 0
		for _, name in entries do
			if (name ~= "Rewards" or p.state.mature) and offers[name] ~= false then
				i += 1
				local icon = if K.icons[name]
					then name
					elseif name == "Starter cache" then "Rewards"
					elseif name == "2× Cash" then "Cash"
					else "Power"
				local route = if name == "2× Power" or name == "2× Cash" then G.boostRoute(icon) else name
				item(
					route,
					16 + (i - 1) % 2 * (bw + 10),
					61 + math.floor((i - 1) / 2) * 56,
					bw,
					icon,
					c[icon] or c.Shop,
					function()
						p.open(route)
					end,
					G.powerLabel(route)
				)
			end
		end
	else
		local icon, title, detail = summary(p.route)
		inside.Art = K.icon(icon, 12, 54, 83, 85)
		inside.Reading =
			K.label(title, 98, 57, w - 110, 42, 18, { TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true })
		inside.Detail = K.label(
			detail,
			98,
			100,
			w - 110,
			43,
			15,
			{ TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, TextColor3 = c.Sand }
		)
		if p.route == "2× Power" or p.route == "2× Cash" then
			local gift = "Gift " .. (if p.route == "2× Cash" then "Cash" else "Power")
			item(gift, 98, 104, w - 115, "Rewards", c.Shop, function()
				p.open(gift)
			end)
			inside.Detail = nil
		end
	end
	return K.frame(0, 0, p.width, p.height, {
		Scrim = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			Active = true,
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.44,
			BorderSizePixel = 0,
		}),
		Dialog = K.frame(
			(p.width - w) / 2,
			(p.height - h) / 2,
			w,
			h,
			inside,
			{ ZIndex = 2, Active = true, SelectionGroup = true }
		),
	}, { ZIndex = 20 })
end
