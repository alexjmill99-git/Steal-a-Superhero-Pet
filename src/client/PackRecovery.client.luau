-- A 11:36–11:41. Owner state lives on Player so respawn never restarts the clock.
local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local selection = game:GetService("GuiService")
local playerGui = player:WaitForChild("PlayerGui")
local storage = game:GetService("ReplicatedStorage")
local React = require(storage.Packages.React)
local ReactRoblox = require(storage.Packages.ReactRoblox)
local K = require(script.Parent.ui.HudKit)
local textures = require(script.Parent.ui.PackTextures)
local roles = require(script.Parent.controllers.PetRoleController)
local shop = require(storage.Shared.Products).Shop
local http = game:GetService("HttpService")
local e = React.createElement
local rgb = Color3.fromHex
local gui = Instance.new("ScreenGui")
gui.Name = "PackRecovery"
gui.ResetOnSpawn = false
gui.DisplayOrder = 90
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui
local root = ReactRoblox.createRoot(gui)
local current
local previousFocus

-- Do not preselect a paid offer. Keep directional input and the HUD's
-- bumper convention inside this ScreenGui across character respawns.
local function focus(delta)
	if not current or selection.MenuIsOpen or input:GetFocusedTextBox()
		or input.PreferredInput ~= Enum.PreferredInput.Gamepad then return end
	local selected = selection.SelectedObject
	if delta == 0 and selected and selected:IsDescendantOf(gui) and selected.Selectable and selected.Visible then
		return
	end
	local options = {}
	local index
	for _, name in { "Accept", "Decline", "Buy", "Close" } do
		local button = gui:FindFirstChild(name, true)
		if button and button:IsA("GuiButton") and button.Visible and button.Selectable
			and button.AbsoluteSize.X > 0 and button.AbsoluteSize.Y > 0 then
			table.insert(options, button)
			if selection.SelectedObject == button then
				index = #options
			end
		end
	end
	if #options < 2 then return end
	local target = if index then options[1 + (index - 1 + delta) % #options]
		else gui:FindFirstChild(if current.free then "Accept" else "Decline", true)
	if target and selection.SelectedObject ~= target then
		selection.SelectedObject = target
	end
end

local function close(offer)
	if current ~= offer then return end
	current = nil
	local selected = selection.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		selection.SelectedObject = nil
	end
	root:render(nil)
	playerGui:SetAttribute("RecoveryVisible", nil)
	local restore = previousFocus
	previousFocus = nil
	if restore and restore:IsDescendantOf(playerGui) and restore.Visible and restore.Selectable
		and input.PreferredInput == Enum.PreferredInput.Gamepad and not selection.MenuIsOpen then
		selection.SelectedObject = restore
	end
end

local function panel(p)
	local offer = p.offer
	local free = offer.free == true
	local extra = if free then 54 else 0
	local remaining, setRemaining = React.useState(offer.expires - workspace:GetServerTimeNow())
	local busy, setBusy = React.useState(false)
	local status, setStatus = React.useState("")
	React.useEffect(function()
		local tickConnection = game:GetService("RunService").Heartbeat:Connect(function()
			if current ~= offer then return end
			local left = offer.expires - workspace:GetServerTimeNow()
			if left <= 0 then
				p.close()
			else
				setRemaining(left)
				focus(0)
			end
		end)
		return function()
			tickConnection:Disconnect()
		end
	end, {})
	local function act(key)
		return function()
			if busy or current ~= offer or workspace:GetServerTimeNow() >= offer.expires then return end
			setBusy(true)
			task.spawn(function()
				local ok, message
				if free and key == "recovery" then
					local result
					ok, result = roles.Request("RecoverPacks", nil, nil, nil, { item = offer.id })
					message = result.message
					if ok then
						p.close()
						return
					end
				else
					ok, message = roles.Buy({kind = "shop", key = key, lossId = offer.id})
				end
				if current ~= offer then return end
				setBusy(false)
				setStatus(if ok then "" else message or "Checkout unavailable")
			end)
		end
	end
	local function decline()
		if current ~= offer or (free and busy) then return end
		p.close()
		task.spawn(roles.Request, "DeclineRecovery", nil, nil, nil, { item = offer.id })
	end
	React.useEffect(function()
		local connection = input.InputBegan:Connect(function(key)
			if current ~= offer or selection.MenuIsOpen or input:GetFocusedTextBox() then return end
			local code = key.KeyCode
			if code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.Backspace then
				decline()
			elseif code == Enum.KeyCode.ButtonL1 or code == Enum.KeyCode.ButtonR1 then
				focus(if code == Enum.KeyCode.ButtonL1 then -1 else 1)
			elseif code == Enum.KeyCode.ButtonL2 then
				focus(0)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { busy, offer })
	local function button(name, text, x, y, w, h, action, positive)
		return K.button(name, x, y, w, h, if positive then K.colors.Robux else rgb("F34A64"), {
			Title = K.label(text, 0, 0, w, h, 23),
		}, action, 10)
	end
	local cards = {}
	local count = math.min(3, #offer.tiers)
	for i = 1, count do
		local offset = i - (count + 1) / 2
		local image, origin, size = textures.previousWrapper(offer.tiers[i])
		cards[i] = e("ImageLabel", {
			BackgroundTransparency = 1, Image = image, ImageRectOffset = origin, ImageRectSize = size,
			Position = UDim2.fromOffset(39 + offset * 26, 65 + extra / 2 + math.abs(offset) * 9),
			Size = UDim2.fromOffset(72, 106), Rotation = offset * 14, ZIndex = 4 - math.floor(math.abs(offset)),
		})
	end
	local owns = player:GetAttribute("OwnsPass_damage") or (player:GetAttribute("BatDamageMultiplier") or 1) > 1
	return e("Frame", {
		Size = UDim2.fromScale(1, 1), Active = true, BackgroundTransparency = 1,
		SelectionGroup = true,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
	}, { Dialog = e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.15),
		Size = UDim2.fromOffset(448, 190 + extra), BackgroundColor3 = rgb("222747"), BorderSizePixel = 0,
	}, {
		Scale = e("UIScale", {Scale = math.min(p.size.X / 470, p.size.Y / 650, 1.3)}),
		Round = K.corner(18), Edge = K.stroke(rgb("101529"), 3),
		Header = K.frame(0, 0, 448, 55, {
			Round = K.corner(15),
			Wash = e("UIGradient", {Color = ColorSequence.new(rgb("16BBDD"), rgb("6055E9"))}),
			Title = K.label(if free then "ONE FREE RECOVERY" else "GET YOUR PACKS BACK?", 6, 0, 386, 55, 27),
			Close = button("Close", "×", 394, 5, 46, 45, decline),
		}, {BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1,1,1)}),
		Packs = K.frame(0, 0, 150, 190 + extra, cards),
		Count = K.label("×" .. #offer.tiers, 86, 133 + extra / 2, 62, 48, 32, {TextColor3 = rgb("FFDB56")}),
		Warning = free and K.label("Death or surrender costs\nyour unbanked packs.", 150, 61, 290, 52, 20),
		Bar = K.track(157, 71 + extra, 275, 35, remaining / shop.recovery.seconds, rgb("51E49D")),
		Seconds = K.label(tostring(math.ceil(remaining)), 157, 70 + extra, 275, 36, 26),
		Accept = button("Recover", if busy then "…" elseif free then "Recover" else " " .. shop.recovery.price, 157, 119 + extra, 135, 55, act("recovery"), true),
		Decline = button("Decline", if not free then "No" elseif #offer.tiers == 1 then "Lose it" else "Lose all", 303, 119 + extra, 129, 55, decline),
		Damage = not owns and K.frame(69, 199 + extra, 310, 58, {
			Round = K.corner(13), Edge = K.stroke(rgb("101529"), 3),
			Title = K.label("2× Damage", 3, 0, 177, 58, 24),
			Buy = button("Damage", " " .. shop["pass/damage"].price, 182, 6, 121, 46, act("pass/damage"), true),
		}, {BackgroundTransparency = 0, BackgroundColor3 = rgb("302C53")}),
		Status = K.label(status, 0, 261 + extra, 448, 44, 16, {TextWrapped = true}),
	}) })
end

local function render()
	if current then
		local offer = current
		root:render(e(panel, {key = offer.id, offer = offer, size = gui.AbsoluteSize, close = function()
			close(offer)
		end}))
	else
		root:render(nil)
	end
end

local function refresh()
	local data = player:GetAttribute("PackRecovery")
	local offer = data and http:JSONDecode(data)
	if current then
		close(current)
	end
	if not offer or offer.expires <= workspace:GetServerTimeNow() then return end
	previousFocus = selection.SelectedObject
	current = offer
	playerGui:SetAttribute("RecoveryVisible", true)
	render()
end
player:GetAttributeChangedSignal("PackRecovery"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)
refresh()
