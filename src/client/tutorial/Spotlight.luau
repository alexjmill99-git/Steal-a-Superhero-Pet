--!nonstrict
-- Tutorial HUD spotlight (tutorial-build-handoff.md §10). A black wash at half strength over the
-- whole viewport, one control left bright in its own rounded shape with a pale rim, and a flat
-- yellow block arrow bobbing beside it. The dim never sinks input.
--
-- The spotlight walks a chain of named controls and lights the furthest one that is on screen and
-- usable, so a menu the player opened by hand or a tab they switched never strands them. When no
-- link is on screen (a renamed control, an unrelated menu) the dim drops within a tenth of a second
-- and the objective text stands alone.
--
-- Public: Spotlight.Set(chain?), Spotlight.SetRoute(route?), Spotlight.Debug().

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Art = require(script.Parent.TutorialArt)

local Spotlight = {}

-- Reference measures in vh (Fresh 02:02.0 and the 03:12.8–03:36.4 sheet).
local ARROW_LONG, ARROW_WIDE = 7.9, 6.9 -- along and across the pointing axis, on HUD buttons
local ARROW_FILL_LONG, ARROW_FILL_WIDE = 0.93, 0.87 -- share of the TargetArrow image
local PANEL_SCALE = 0.6 -- arrows inside panels
local GAP, PANEL_GAP = 6, 2.6 -- tip to control at rest
local BOB, PANEL_BOB = 2.7, 1.1
local BOB_PERIOD = 1.05
local DIM = 0.5
local FADE_IN = 0.6 -- the first time; later targets take RETURN_FADE
local RETURN_FADE = 0.15
local DROP = 0.1 -- on click
local SETTLE = 0.3 -- a panel opened by a guided click stays bright while it pops in
local RIM = 0.28 -- vh; 3 px at 1080p

local gui, probe, shades, hole, rimFrame, rimStroke, rimCorner, arrow
local connection
local chain = nil
local route = nil
local current = nil -- { control, side, panel, since }
local candidate, candidateSince = nil, 0
local alpha = 0
local shownOnce = false
local settleUntil = 0
local missingSince = nil
local clickConnection = nil
local lastRect = nil

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "TutorialSpotlight"
	gui.DisplayOrder = 6 -- over the HUD (5), under the objective panel (8)
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ClipToDeviceSafeArea = false
	gui.ResetOnSpawn = false
	gui.Enabled = false
	probe = Instance.new("Frame")
	probe.Name = "Origin"
	probe.Size = UDim2.fromOffset(0, 0)
	probe.BackgroundTransparency = 1
	probe.Parent = gui
	shades = {}
	for _, name in { "Above", "Below", "Left", "Right" } do
		local shade = Instance.new("Frame")
		shade.Name = name
		shade.BackgroundColor3 = Color3.new(0, 0, 0)
		shade.BorderSizePixel = 0
		shade.Active = false
		shade.Parent = gui
		shades[name] = shade
	end
	hole = Instance.new("ImageLabel")
	hole.Name = "Corners"
	hole.BackgroundTransparency = 1
	hole.Image = Art.SpotlightHole
	hole.ScaleType = Enum.ScaleType.Slice
	hole.SliceCenter = Rect.new(64, 64, 64, 64)
	hole.Active = false
	hole.Parent = gui
	rimFrame = Instance.new("Frame")
	rimFrame.Name = "Rim"
	rimFrame.BackgroundTransparency = 1
	rimFrame.Active = false
	rimFrame.Parent = gui
	rimCorner = Instance.new("UICorner")
	rimCorner.Parent = rimFrame
	rimStroke = Instance.new("UIStroke")
	rimStroke.Color = Art.PaleYellow
	rimStroke.Parent = rimFrame
	arrow = Instance.new("ImageLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Image = Art.TargetArrow
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Active = false
	arrow.ZIndex = 3
	arrow.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Usable: on screen, visible and interactable all the way up to its ScreenGui.
local function usable(control: GuiObject): boolean
	if control.AbsoluteSize.X <= 0 or control.AbsoluteSize.Y <= 0 then
		return false
	end
	if control:IsA("GuiButton") and not control.Active then
		return false
	end
	local node: Instance? = control
	while node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") and (not node.Visible or not node.Interactable) then
			return false
		end
		if node:IsA("ScrollingFrame") then
			local center = control.AbsolutePosition + control.AbsoluteSize / 2 - node.AbsolutePosition
			if center.X < 0 or center.Y < 0 or center.X > node.AbsoluteSize.X or center.Y > node.AbsoluteSize.Y then
				return false
			end
		end
		node = node.Parent
	end
	return node ~= nil and node.Enabled
end

local function find(name: string, hud: Instance, overlayOnly: boolean): GuiObject?
	local wanted = name
	local overlay = hud:FindFirstChild("Overlay", true)
	local best = nil
	for _, object in (if overlayOnly and overlay then overlay else hud):GetDescendants() do
		if object.Name == wanted and object:IsA("GuiButton") and usable(object) then
			local inOverlay = overlay ~= nil and object:IsDescendantOf(overlay)
			if overlayOnly then
				return object
			elseif not inOverlay then
				-- The nav button carries the "Art" layer; binder tabs of the same name do not.
				if object:FindFirstChild("Art", true) then
					return object
				end
				best = best or object
			end
		end
	end
	return best
end

-- The furthest link of the chain that can be pressed right now.
function Spotlight.ResolveTarget(hud: Instance?, activeRoute: string?, links)
	if not hud or not links then
		return nil
	end
	-- Never point through a nested decision or shade its choices. The pack tutorial
	-- has a step inside its own prompt, so only targets inside that prompt qualify.
	local overlay = activeRoute and hud:FindFirstChild("Overlay", true)
	local dialog = overlay and overlay:FindFirstChild("Dialog", true)
	local scope = hud
	if dialog then
		for _, name in { "Confirm", "GiftPicker", "Prompt", "Editions", "Gift" } do
			local layer = dialog:FindFirstChild(name)
			if layer and layer:IsA("GuiObject") and layer.Visible
				and (layer:IsA("Frame") or (layer:IsA("GuiButton") and not layer.Selectable)) then
				if activeRoute == "Pets" and name == "Prompt" and layer:FindFirstChild("OpenOne", true) then
					scope = layer
				else
					return nil
				end
			end
		end
	end
	for i = #links, 1, -1 do
		local link = links[i]
		-- With a menu open only its own controls count; the HUD buttons under it are inert.
		local control = find(link.control, scope, activeRoute ~= nil)
		if control then
			return control, link, activeRoute ~= nil
		end
	end
	return nil
end

local function pick()
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("ExpeditionHUD")
	return Spotlight.ResolveTarget(hud, route, chain)
end

-- Controller navigation and the arrow share the same live, modal-aware chain.
Spotlight.CurrentTarget = pick

local function cornerOf(control: GuiObject): number
	local c = control:FindFirstChildWhichIsA("UICorner", true)
	if not c then
		return 8
	end
	-- HUD corners are offsets under the HUD's UIScale; AbsoluteSize is already in pixels.
	local perUnit = if control.Size.X.Offset > 0 then control.AbsoluteSize.X / control.Size.X.Offset else 1
	return c.CornerRadius.Offset * perUnit
		+ c.CornerRadius.Scale * math.min(control.AbsoluteSize.X, control.AbsoluteSize.Y)
end

local function hide()
	if gui then
		gui.Enabled = false
	end
	alpha = 0
end

local function watch(control)
	if clickConnection then
		clickConnection:Disconnect()
		clickConnection = nil
	end
	if control and control:IsA("GuiButton") then
		clickConnection = control.Activated:Connect(function()
			-- The dim drops on the click; whatever the click opened stays bright while it settles.
			settleUntil = os.clock() + SETTLE
			current = nil
			candidate = nil
			alpha = 0
			if gui then
				gui.Enabled = false
			end
		end)
	end
end

local function step(dt)
	local now = os.clock()
	if not chain then
		hide()
		return
	end
	local control, link, inPanel = pick()
	if not control then
		current = nil
		watch(nil)
		missingSince = missingSince or now
		-- No link on screen: the dim drops fast instead of waiting on a control that may never come.
		alpha = math.max(0, alpha - dt / DROP)
		if alpha <= 0 then
			hide()
		end
		return
	end
	missingSince = nil
	if not current or current.control ~= control then
		-- A new target must hold still for SETTLE before the dim returns.
		if candidate ~= control then
			candidate, candidateSince = control, now
		end
		alpha = math.max(0, alpha - dt / DROP)
		local wait = if shownOnce then SETTLE else 0
		if now - candidateSince < wait or now < settleUntil then
			if alpha <= 0 and gui then
				gui.Enabled = false
			end
			return
		end
		current = { control = control, side = link.side, panel = inPanel, since = now }
		candidate = nil
		watch(control)
	end
	current.side = link.side
	local fade = if shownOnce then RETURN_FADE else FADE_IN
	alpha = math.min(1, alpha + dt / fade)
	if alpha >= 1 then
		shownOnce = true
	end

	local camera = workspace.CurrentCamera
	local unit = (if camera then camera.ViewportSize.Y else 720) / 100
	local origin = probe.AbsolutePosition
	local pos = control.AbsolutePosition - origin
	local size = control.AbsoluteSize
	local x0, y0, x1, y1 = math.floor(pos.X), math.floor(pos.Y), math.ceil(pos.X + size.X), math.ceil(pos.Y + size.Y)
	lastRect = { x0, y0, x1 - x0, y1 - y0 }
	local far = 8000
	local shade = if route == "Rewards" and control.Name == "Close" then 1 else 1 - (1 - DIM) * alpha
	shades.Above.Position, shades.Above.Size = UDim2.fromOffset(-far, -far), UDim2.fromOffset(far * 3, far + y0)
	shades.Below.Position, shades.Below.Size = UDim2.fromOffset(-far, y1), UDim2.fromOffset(far * 3, far)
	shades.Left.Position, shades.Left.Size = UDim2.fromOffset(-far, y0), UDim2.fromOffset(far + x0, y1 - y0)
	shades.Right.Position, shades.Right.Size = UDim2.fromOffset(x1, y0), UDim2.fromOffset(far, y1 - y0)
	for _, part in shades do
		part.BackgroundTransparency = shade
	end
	local radius = math.clamp(cornerOf(control), 0, math.min(x1 - x0, y1 - y0) / 2)
	hole.Position, hole.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
	hole.SliceScale = math.max(radius, 0.01) / 64
	hole.ImageTransparency = shade
	hole.Visible = radius >= 1
	rimFrame.Position, rimFrame.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
	rimCorner.CornerRadius = UDim.new(0, radius)
	rimStroke.Thickness = math.max(2, RIM * unit)
	rimStroke.Transparency = 1 - alpha

	-- Arrow: beside the control, bobbing along its pointing axis.
	local scale = if current.panel then PANEL_SCALE else 1
	local long = ARROW_LONG * scale * unit
	local wide = ARROW_WIDE * scale * unit
	local gap = (if current.panel then PANEL_GAP else GAP) * unit
	local bob = (if current.panel then PANEL_BOB else BOB) * unit * math.sin((now - current.since) * math.pi * 2 / BOB_PERIOD)
	if control.Name == "Upgrades" and not current.panel then
		long = math.min(long, x0 * 0.65)
		wide = long * ARROW_WIDE / ARROW_LONG
		gap, bob = long * 0.22, bob * 0.16
	end
	local reach = gap + bob + long / 2
	local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
	local side = current.side
	-- Free gear has its stat immediately above the action. Point inside
	-- the left part of the button, leaving both the stat and title clear.
	if control.Name == "FreeTrail" or control.Name == "FreeAura" then
		side = "left"
		long = math.min(long, (x1 - x0) * 0.17, (y1 - y0) * 0.7)
		wide = long * ARROW_WIDE / ARROW_LONG
		reach = -((x1 - x0) * 0.16 + bob * 0.3)
	end
	local viewport = gui.AbsoluteSize
	local needed = reach + long / 2
	if side == "bottom" and y1 + needed > viewport.Y then
		side = "top"
	elseif side == "top" and y0 < needed then
		side = "bottom"
	elseif side == "right" and x1 + needed > viewport.X then
		side = "left"
	elseif side == "left" and x0 < needed then
		side = "right"
	end
	local ax, ay, rotation
	if side == "right" then
		ax, ay, rotation = x1 + reach, cy, 90
	elseif side == "left" then
		ax, ay, rotation = x0 - reach, cy, -90
	elseif side == "bottom" then
		ax, ay, rotation = cx, y1 + reach, 180
	else
		ax, ay, rotation = cx, y0 - reach, 0
	end
	arrow.Size = UDim2.fromOffset(math.round(wide / ARROW_FILL_WIDE), math.round(long / ARROW_FILL_LONG))
	arrow.Position = UDim2.fromOffset(math.round(ax), math.round(ay))
	arrow.Rotation = rotation
	arrow.ImageTransparency = 1 - alpha
	gui.Enabled = true
end

function Spotlight.Set(nextChain)
	if chain == nextChain then
		return
	end
	chain = nextChain
	current, candidate, missingSince = nil, nil, nil
	watch(nil)
	if chain then
		if not gui then
			build()
		end
		if not connection then
			connection = RunService.RenderStepped:Connect(step)
		end
	else
		if connection then
			connection:Disconnect()
			connection = nil
		end
		hide()
	end
end

function Spotlight.SetRoute(nextRoute)
	if route ~= nextRoute then
		route = nextRoute
		current = nil
	end
end

function Spotlight.Debug()
	return {
		active = chain ~= nil,
		control = current and current.control.Name,
		side = current and current.side,
		panel = current and current.panel,
		alpha = alpha,
		shown = gui ~= nil and gui.Enabled,
		rect = lastRect,
		missingFor = missingSince and os.clock() - missingSince,
		period = BOB_PERIOD,
		arrow = arrow and { arrow.AbsolutePosition.X, arrow.AbsolutePosition.Y, arrow.AbsoluteSize.X, arrow.AbsoluteSize.Y },
	}
end

return Spotlight
