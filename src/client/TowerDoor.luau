-- P03. This proximity prompt lets HudApp keep navigation and
-- BatCombatController keep the combat keys while the player passes a portal.
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Prompts = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local Floors = require(game:GetService("ReplicatedStorage").Shared.FloorProgression)
local Packages = game:GetService("ReplicatedStorage"):WaitForChild("Packages")
local React = require(Packages.React)
local ReactRoblox = require(Packages.ReactRoblox)
local K = require(script.Parent.ui.HudKit)
local e = React.createElement
local rgb = Color3.fromHex

local shortcuts = {
	Primary = { Enum.KeyCode.G, Enum.KeyCode.ButtonX },
	Replay = { Enum.KeyCode.H, Enum.KeyCode.ButtonY },
}

local function choices(state)
	if state.action == "Enrage" or (state.action == "Steal" and state.seconds) then
		return nil
	end
	if state.action == "Continue" and state.ready == false then
		return if state.floor == 0 and state.checkpoint > 1 then "Start" else nil
	end
	return state.action, if state.floor == 0 and state.checkpoint > 1 then "Start" else nil
end

local function hint(binding, h)
	local pad = Input.PreferredInput == Enum.PreferredInput.Gamepad
	local touch = Input.PreferredInput == Enum.PreferredInput.Touch
	local key = shortcuts[binding][if pad then 2 else 1]
	local image = if pad then Input:GetImageForKeyCode(key) else ""
	if image ~= "" then
		return e("ImageLabel", {
			Position = UDim2.fromOffset(8, h / 2 - 16),
			Size = UDim2.fromOffset(32, 32),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Image = image,
		})
	end
	local label = if touch then "Tap" elseif pad then K.padLabel(key.Name) else Input:GetStringForKeyCode(key)
	return K.frame(7, h / 2 - 14, 36, 28, {
		Round = K.corner(6),
		Key = K.label(if label == "" then key.Name else label, 2, 3, 32, 22, 16, {
			TextScaled = true,
		}),
	}, { BackgroundTransparency = 0.1, BackgroundColor3 = K.ink, ZIndex = 4 })
end

local function route(action, state)
	if action == "Surrender" then
		return "Surrender", "Lose all carried packs", rgb("D5233D")
	elseif action == "Steal" then
		return "Steal pack", if state.full then "Better packs replace lower ones" else "Fight to keep it", rgb("FFA72C")
	elseif action == "Home" then
		return "Home", "Bank carried packs", K.colors.Worlds
	elseif action == "Previous" then
		return "Down · Floor " .. (state.floor - 1), "Packs stay at risk", rgb("FFA72C")
	elseif action == "Guardian" then
		return "Guardian · Floor " .. (state.floor + 1), "Farming is optional", rgb("19D890")
	elseif action == "Start" then
		return "Start from Floor 1", "Calibration Yard (Mobs)", K.colors.Deep
	elseif state.floor == 0 then
		return "Continue · Floor " .. state.checkpoint, state.title, rgb("19D890")
	end
	return "Continue · Floor " .. (state.floor + 1), "Packs stay at risk", rgb("19D890")
end

local function prompt(state, bounds, activate)
	if state.action == "Enrage" then
		local urgent = state.seconds <= 10
		local text = if state.seconds == 0 then "ENRAGED" else "Enrage in " .. state.seconds .. "s"
		local small = bounds.Y < 550 or bounds.X < 710
		local w = if small then 110 else 138
		return K.frame(0, 0, w, 25, {
			Round = K.corner(7),
			Timer = K.label(text, 4, 1, w - 8, 23, if small then 14 else 16, {
				TextColor3 = if urgent then Color3.new(1, 1, 1) else K.colors.Cash,
			}),
		}, {
			AnchorPoint = Vector2.new(1, 0),
			Position = if small then UDim2.new(0.795, 0, 0, 122) else UDim2.new(1, -22, 0.1, 0),
			BackgroundColor3 = if urgent then rgb("BE2337") else K.ink,
			BackgroundTransparency = 0.08,
		})
	end
	local primary, secondary = choices(state)
	local door = state.floor == 0
	local closed = not primary or primary == "Start"
	local small = bounds.Y < 550 or bounds.X < 710
	local width = math.floor(math.min(if small then 198 else 238, bounds.X - 24))
	local h = if small then 44 else 46
	local y = 0
	local layers = {}
	local function button(action, binding)
		local title, detail, color = route(action, state)
		local inset = 44
		local full = action == "Steal" and state.full
		if full then
			title = "Steal pack · Bag full"
		end
		local textW = width - inset - 6
		layers[action] = e(K.Button, {
			x = 0,
			y = y,
			w = width,
			h = h,
			color = color,
			order = if binding == "Primary" then 1 else 2,
			activate = function()
				activate(action, state)
			end,
			layers = {
				Key = hint(binding, h),
				Title = K.label(title, inset, 1, textW, h * 0.54, if small then 15 else 18, {
					TextScaled = full == true,
					TextWrapped = false,
				}),
				Detail = K.label(detail, inset, h * 0.52, textW, h * 0.42, if small then 12 else 14, {
					TextScaled = full == true,
					TextWrapped = false,
				}),
			},
		})
		y += h + 8
	end
	if closed then
		local floor = if door then state.checkpoint else state.floor + 1
		local cooldown = state.action == "Steal"
		local label = if cooldown
			then "Guardian resting"
			elseif door then "Floor " .. floor .. " · " .. state.title
			else "Floor " .. floor
		layers.Closed = K.frame(0, y, width, 41, {
			Round = K.corner(7),
			Lock = K.icon("Lock", 8, 6, 29, 29),
			Destination = K.label(label, 38, 1, width - 42, 20, if small then 14 else 17),
			Reason = K.label(
				if cooldown
					then ("Ready in %ds"):format(state.seconds)
					elseif door then "Saved · Continue locked"
					else "Closed",
				38,
				20,
				width - 42,
				18,
				13,
				{ TextColor3 = K.colors.Cash }
			),
		}, { BackgroundTransparency = 0.04, BackgroundColor3 = K.ink })
		y += 47
	end
	if primary then
		button(primary, "Primary")
	end
	if secondary then
		button(secondary, "Replay")
	end
	if state.message then
		layers.Note = K.frame(0, y, width, 24, {
			Round = K.corner(6),
			Text = K.label(state.message, 5, 0, width - 10, 24, if small then 12 else 14, {
				TextColor3 = K.colors.Cash,
			}),
		}, { BackgroundTransparency = 0.09, BackgroundColor3 = K.ink })
		y += 24
	else
		y -= if primary then 8 else 6
	end
	return K.frame(0, 0, width, y, layers, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		SelectionGroup = true,
	})
end

local TowerDoor = {}

-- Use the interaction point at the base, independent of the moving pack
-- and the different heights of each arch.
local function targetPosition(state)
	local entrance = state.floor == 0
	local zone = Floors.Zone(if entrance then 1 else state.floor)
	local room = if state.floor == zone.mobFloor then zone.mobRoom else zone.courtRoom
	-- The entrance arch is offset from its travel socket. Project the
	-- visible base first, falling back to the socket while art streams in.
	local art = workspace:FindFirstChild(zone.key .. "Art")
	local parent = if entrance then art else art and art:FindFirstChild(room)
	local portal = parent and parent:FindFirstChild(if entrance then "Entrance" else state.action)
	if portal and portal:IsA("Model") then
		return portal:GetPivot().Position
	end
	if entrance then
		local travel = game.ReplicatedStorage:FindFirstChild("TowerTravel")
		return travel and travel:GetAttribute("Entrance")
	end
	local tower = workspace:FindFirstChild("Tower")
	local rooms = tower and tower:FindFirstChild("Interiors")
	local model = rooms and rooms:FindFirstChild(room)
	local slab = model and model:FindFirstChild("Floor")
	local socket = slab and slab:FindFirstChild(if state.action == "Steal" then "Pedestal" else state.action)
	return socket and socket.WorldPosition
end

TowerDoor.Target = targetPosition

function TowerDoor.Mount(activate)
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "TowerDoor"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 8
	gui.Parent = playerGui
	-- React clears its mount container on first render. Keep the bindings
	-- beside that container so the first proximity update cannot remove them.
	local mount = Instance.new("Frame")
	mount.BackgroundTransparency = 1
	mount.Size = UDim2.fromScale(1, 1)
	mount.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = mount
	local host = Instance.new("Frame")
	host.BackgroundTransparency = 1
	host.Size = UDim2.fromScale(1, 1)
	host.Parent = mount
	local root = ReactRoblox.createRoot(host)
	-- Keep the countdown in its existing screen lane while the surrender
	-- button tracks the arch. Both share this GUI's insets and scale.
	local clockHost = Instance.new("Frame")
	clockHost.Name = "EnrageClock"
	clockHost.BackgroundTransparency = 1
	clockHost.Size = UDim2.fromScale(1, 1)
	clockHost.Parent = mount
	local clockRoot = ReactRoblox.createRoot(clockHost)
	local context = Instance.new("InputContext")
	context.Name = "TowerTravel"
	context.Enabled = false
	context.Parent = gui
	local current
	local moveGroup
	local function follow()
		if not current or not gui.Enabled or current.action == "Enrage" then
			return
		end
		local camera = workspace.CurrentCamera
		local panel = host:FindFirstChildWhichIsA("Frame")
		local target = targetPosition(current)
		if not camera or not panel or not target then
			host.Position = UDim2.new()
			return
		end
		local point = camera:WorldToViewportPoint(target + Vector3.yAxis)
		local size = gui.AbsoluteSize
		local center = size / 2
		local margin = (panel.AbsoluteSize / 2 + Vector2.new(4, 4)):Min(center)
		-- Track the object inside the usable part of the screen.
		local anchor = if point.Z > 0 then Vector2.new(point.X, point.Y) else center
		local y = math.clamp(anchor.Y, size.Y * 0.53, size.Y * 0.68)
		local pixel = Vector2.new(anchor.X, y)
		-- Never pan a destructive action over movement or combat controls.
		-- Compact layouts also need to clear the countdown at y = 122..147.
		if current.action == "Surrender" then
			local compact = size.Y < 550 or size.X < 710
			local lane = if compact then math.max(174, size.Y * 0.56) else size.Y * 0.53
			pixel = Vector2.new(center.X, lane)
		elseif current.floor == 0 then
			-- Keep both entrance actions between navigation and combat. The
			-- touch cluster follows Jump, so use its live edge even after a
			-- keyboard or pad takes over. Desktop moves sit below this band.
			local right = size.X * 0.75
			if not moveGroup or not moveGroup:IsDescendantOf(playerGui) then
				local hud = playerGui:FindFirstChild("ExpeditionHUD")
				local controls = hud and hud:FindFirstChild("Controls", true)
				local bottom = controls and controls:FindFirstChild("Bottom")
				moveGroup = bottom and bottom:FindFirstChild("Moves")
			end
			if moveGroup then
				for _, move in moveGroup:GetChildren() do
					if move:IsA("GuiButton") and move.Visible and move.AbsoluteSize.X > 0 then
						local edge = move.AbsolutePosition - gui.AbsolutePosition
						if edge.Y < center.Y + margin.Y + 8 then
							right = math.min(right, edge.X)
						end
					end
				end
			end
			local hi = right - margin.X - 4
			local lo = math.min(size.X * 0.25 + margin.X, hi)
			pixel = Vector2.new(math.clamp(anchor.X, lo, hi), center.Y)
		end
		local offset = (pixel:Max(margin):Min(size - margin) - center) / scale.Scale
		host.Position = UDim2.fromOffset(math.round(offset.X), math.round(offset.Y))
	end
	local function available()
		local selected = GuiService.SelectedObject
		return current
			and Prompts.Enabled
			and not playerGui:GetAttribute("RecoveryVisible")
			and not GuiService.MenuIsOpen
			and not Input:GetFocusedTextBox()
			and (not selected or selected:IsDescendantOf(gui))
	end
	local function dispatch(action, shown)
		if not action or not available() or shown.visit ~= current.visit or shown.attempt ~= current.attempt then
			return
		end
		local primary, secondary = choices(current)
		if action == primary or action == secondary then
			activate(action, shown)
		end
	end
	-- Direct actions avoid taking GuiService selection away from the HUD or
	-- consuming jump/A. Touch and pointer activation use the same dispatch.
	for name, keys in shortcuts do
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		for _, code in keys do
			local binding = Instance.new("InputBinding")
			binding.Name = code.Name
			binding.KeyCode = code
			binding.Parent = action
		end
		action.Pressed:Connect(function()
			if not current then
				return
			end
			local primary, secondary = choices(current)
			dispatch(if name == "Primary" then primary else secondary, current)
		end)
		action.Parent = context
	end
	local function refresh()
		local bounds = gui.AbsoluteSize
		scale.Scale = math.clamp(bounds.Y / 780, 1, 1.5)
		mount.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
		bounds /= scale.Scale
		local visible = current ~= nil
			and Prompts.Enabled
			and not playerGui:GetAttribute("RecoveryVisible")
			and bounds.X > 24
			and bounds.Y > 0
		local focus = GuiService.SelectedObject
		if not visible and focus and focus:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
		context.Enabled = visible and current.action ~= "Enrage"
		gui.Enabled = visible
		if not visible or current.action == "Enrage" then
			host.Position = UDim2.new()
		end
		local timer = visible and (current.action == "Enrage" or current.action == "Surrender") and current.seconds
		clockRoot:render(if timer then prompt({ action = "Enrage", seconds = timer }, bounds, dispatch) else nil)
		root:render(if context.Enabled then prompt(current, bounds, dispatch) else nil)
	end
	local connections = {
		RunService.PreRender:Connect(follow),
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh),
		Prompts:GetPropertyChangedSignal("Enabled"):Connect(refresh),
		playerGui:GetAttributeChangedSignal("RecoveryVisible"):Connect(refresh),
		Input:GetPropertyChangedSignal("PreferredInput"):Connect(refresh),
	}
	local function update(state)
		if state == current then
			return
		end
		if
			state
			and current
			and state.action == current.action
			and state.visit == current.visit
			and state.attempt == current.attempt
			and state.seconds == current.seconds
			and state.full == current.full
			and state.floor == current.floor
			and state.checkpoint == current.checkpoint
			and state.title == current.title
			and state.ready == current.ready
			and state.message == current.message
		then
			return
		end
		current = state
		refresh()
	end
	local function cleanup()
		for _, c in connections do
			c:Disconnect()
		end
		update(nil)
		clockRoot:unmount()
		root:unmount()
		gui:Destroy()
	end
	return update, cleanup
end

return TowerDoor
