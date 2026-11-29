local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)

local destinations = {
	[1] = "Plot.TrainingPoint.TrainingDeckHull",
	[2] = "Plot.TrainingPoint.TrainingDeckHull",
	[3] = "Hub.FieldEntrance",
	[4] = "Hub.FieldEntrance",
	-- The static guardian preview figure is gone; the live guardian spawns on this floor mark.
	[5] = "Regions.CalibrationYard.Court.GuardianMark",
	[6] = "Regions.CalibrationYard.Court.PostKOChestPreview.Coffer",
	[7] = "Plot.PlayerArrival",
	[9] = "Plot.PenDispatch.Case",
	[10] = "Plot.TrainingPoint.UpgradeStand.Case",
	[12] = "Hub.VendorCourt.TrailCounter",
	[13] = "Hub.VendorCourt.AuraCounter",
}

-- Tutorial pointer, two modes.
-- World mark: while the destination is on screen in the clear band and within
-- MARK_CUTOFF studs of the camera, a stud-sized BillboardGui (PlayerGui, adorned to the
-- target) sits over the object. It keeps a fixed size in world units, so it shrinks on
-- screen with the object, walls occlude it, and the engine hides it past MaxDistance.
-- HUD arrow: otherwise (off screen, under a HUD lane, or beyond the cutoff) the fixed-size
-- screen-edge arrow points toward the destination. It is HUD navigation, not world UI.
local MARK_CUTOFF = 70 -- 03 world UI table: next world-anchored route marker
local MARK_SIZE = Vector2.new(1.8, 1.7) -- studs
local MARK_LIFT = 3.6 -- studs from the target centre to the arrow tip
-- Taller destinations lift the tip clear of what stands there (Yard Custodian 8.5 + plate).
local LIFT = { [5] = 12 }
-- G3: the down arrow bobs 0.4 studs at 1 Hz; a side arrow beside a HUD control bobs 10 px at 1 Hz.
local BOB_STUDS = 0.4
local BOB_HZ = 1
local SIDE_BOB_PX = 10

-- G2: ground chevron route (fixture tutorial only; the live tutorial does not exist yet, so live
-- parity stays Open). Each chevron is a thin noncolliding plate with a fixed-density SurfaceGui,
-- pooled and marched along the straight line from the avatar to the target. One loop moves a
-- chevron by one spacing in ROUTE_LOOP seconds, so the strip reads as marching toward the target.
local ROUTE_COUNT = 14
local ROUTE_SPACING = 4 -- studs between chevrons
local ROUTE_LOOP = 0.8 -- seconds per marching cycle (0.5-1 s)
local ROUTE_FADE = 14 -- studs before the target over which chevrons fade out
local ROUTE_STOP = 5 -- studs short of the target where the strip ends
local ROUTE_PLATE = Vector3.new(2.4, 0.05, 2.4)
local ROUTE_DENSITY = 50 -- pixels per stud, fixed so the glyph is a physical size

local function routeFolder()
	local folder = Instance.new("Folder")
	folder.Name = "TutorialRoute"
	local chevrons = {}
	for i = 1, ROUTE_COUNT do
		local plate = Instance.new("Part")
		plate.Name = "Chevron" .. i
		plate.Anchored = true
		plate.CanCollide = false
		plate.CanQuery = false
		plate.CanTouch = false
		plate.CastShadow = false
		plate.Transparency = 1
		plate.Size = ROUTE_PLATE
		local face = Instance.new("SurfaceGui")
		face.Face = Enum.NormalId.Top
		face.Adornee = plate
		face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		face.PixelsPerStud = ROUTE_DENSITY
		face.LightInfluence = 0
		face.AlwaysOnTop = false
		face.MaxDistance = MARK_CUTOFF
		face.ResetOnSpawn = false
		face.Parent = plate
		local glyphs = {}
		for _, layer in { { "Outline", 1, K.ink, 1 }, { "Arrow", 0.84, K.colors.Cash, 2 } } do
			local glyph = Instance.new("TextLabel")
			glyph.Name = layer[1]
			glyph.AnchorPoint = Vector2.new(0.5, 0.5)
			glyph.Position = UDim2.fromScale(0.5, 0.5)
			glyph.Size = UDim2.fromScale(layer[2], layer[2])
			glyph.BackgroundTransparency = 1
			glyph.Font = Enum.Font.GothamBlack
			glyph.Text = "▲"
			glyph.TextScaled = true
			glyph.TextColor3 = layer[3]
			glyph.ZIndex = layer[4]
			glyph.Parent = face
			glyphs[layer[1]] = glyph
		end
		plate.Parent = folder
		chevrons[i] = { plate = plate, face = face, glyphs = glyphs }
	end
	folder.Parent = workspace
	return folder, chevrons
end

-- Marches the pooled chevrons from `from` toward `to` (feet level). Returns nothing.
local function updateRoute(chevrons, from, to, footY, now)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local length = flat.Magnitude
	local usable = length - ROUTE_STOP
	local phase = (now % ROUTE_LOOP) / ROUTE_LOOP
	if usable < ROUTE_SPACING then
		for _, c in chevrons do
			c.face.Enabled = false
		end
		return
	end
	local dir = flat.Unit
	local right = dir:Cross(Vector3.yAxis)
	for i, c in chevrons do
		local along = ((i - 1) + phase) * ROUTE_SPACING + 2
		if along > usable then
			c.face.Enabled = false
		else
			c.face.Enabled = true
			local point = from + dir * along
			c.plate.CFrame = CFrame.fromMatrix(Vector3.new(point.X, footY + 0.12, point.Z), right, Vector3.yAxis)
			-- Top-face UI "up" is the plate's -Z; fromMatrix puts -Z along `dir`.
			local toTarget = length - along
			local alpha = math.clamp(toTarget / ROUTE_FADE, 0, 1)
			-- Chevrons also fade in over the first one at the avatar's feet.
			alpha *= math.clamp(along / (ROUTE_SPACING * 1.5), 0, 1)
			local t = 1 - alpha
			c.glyphs.Arrow.TextTransparency = t
			c.glyphs.Outline.TextTransparency = t
		end
	end
end

-- G3: side arrow beside a HUD control (FREE, Equip Best...). Fixed-size screen element that
-- bobs 10 px at 1 Hz. `control` is the GuiObject to point at.
local function sideArrow()
	local sg = Instance.new("ScreenGui")
	sg.Name = "TutorialSideArrow"
	sg.DisplayOrder = 7
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.Enabled = false
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Arrow"
	glyph.AnchorPoint = Vector2.new(1, 0.5)
	glyph.Size = UDim2.fromOffset(34, 32)
	glyph.BackgroundTransparency = 1
	glyph.Font = Enum.Font.GothamBlack
	glyph.Text = "▶"
	glyph.TextSize = 28
	glyph.TextColor3 = K.colors.Cash
	local stroke = Instance.new("UIStroke")
	stroke.Color = K.ink
	stroke.Thickness = 2
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = glyph
	glyph.Parent = sg
	sg.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return sg, glyph
end

local function worldMark()
	local gui = Instance.new("BillboardGui")
	gui.Name = "TutorialWorldMark"
	gui.Size = UDim2.fromScale(MARK_SIZE.X, MARK_SIZE.Y)
	gui.StudsOffsetWorldSpace = Vector3.new(0, MARK_LIFT + MARK_SIZE.Y / 2, 0)
	gui.MaxDistance = MARK_CUTOFF
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Enabled = false
	-- Outline is a second, slightly larger glyph so it scales with the mark.
	for _, layer in { { "Outline", 1.16, K.ink, 1 }, { "Arrow", 1, K.colors.Cash, 2 } } do
		local glyph = Instance.new("TextLabel")
		glyph.Name = layer[1]
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.Position = UDim2.fromScale(0.5, 0.5)
		glyph.Size = UDim2.fromScale(layer[2], layer[2])
		glyph.BackgroundTransparency = 1
		glyph.Font = Enum.Font.GothamBlack
		glyph.Text = "▼"
		glyph.TextScaled = true
		glyph.TextColor3 = layer[3]
		glyph.ZIndex = layer[4]
		glyph.Parent = gui
	end
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

local function resolve(path)
	local world = workspace:FindFirstChild("WorldReview")
	local plot = Players.LocalPlayer:GetAttribute("PlotNumber")
	local target = world
	for name in path:gmatch("[^.]+") do
		if name == "Plot" then
			local hub = world and world:FindFirstChild("Hub")
			local plots = hub and hub:FindFirstChild("Plots")
			target = plots and plot and plots:FindFirstChild(string.format("Plot%02d", plot))
		else
			target = target and target:FindFirstChild(name)
		end
	end
	if target and target:IsA("Model") then
		return target:FindFirstChildWhichIsA("MeshPart", true) or target:FindFirstChildWhichIsA("BasePart", true)
	end
	return target
end

return function(p)
	local ref = React.useRef(nil)
	React.useEffect(function()
		local label = ref.current
		local path = destinations[p.step]
		if not label or not path then
			return
		end
		local target
		local nextSearch = 0
		local lift = LIFT[p.step] or MARK_LIFT
		local mark = worldMark()
		mark.StudsOffsetWorldSpace = Vector3.new(0, lift + MARK_SIZE.Y / 2, 0)
		local routeRoot, chevrons = routeFolder()
		local side, sideGlyph = sideArrow()
		local conn = RunService.RenderStepped:Connect(function()
			if (not target or not target:IsDescendantOf(workspace)) and os.clock() >= nextSearch then
				target = resolve(path)
				nextSearch = os.clock() + 0.5
			end
			local now = os.clock()
			mark.StudsOffsetWorldSpace =
				Vector3.new(0, lift + MARK_SIZE.Y / 2 + BOB_STUDS * math.sin(now * math.pi * 2 * BOB_HZ), 0)
			-- G3 side arrow: only when the step names a HUD control (p.control, a GuiObject).
			local control = p.control
			if control and control.Parent and control.AbsoluteSize.X > 0 then
				local ppx = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 720, 0.67, 2.8)
				local bob = SIDE_BOB_PX * ppx * (0.5 + 0.5 * math.sin(now * math.pi * 2 * BOB_HZ))
				local inset = GuiService:GetGuiInset()
				side.Enabled = true
				sideGlyph.Position = UDim2.fromOffset(
					control.AbsolutePosition.X - 6 * ppx - bob,
					control.AbsolutePosition.Y + inset.Y + control.AbsoluteSize.Y / 2
				)
			else
				side.Enabled = false
			end
			-- G2 ground route from the avatar's feet to the target.
			local character = Players.LocalPlayer.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if target and target.Parent and hrp and humanoid then
				local footY = hrp.Position.Y - hrp.Size.Y / 2 - humanoid.HipHeight
				updateRoute(chevrons, hrp.Position, target.Position, footY, now)
			else
				for _, c in chevrons do
					c.face.Enabled = false
				end
			end
			local camera = workspace.CurrentCamera
			if not (target and target.Parent and camera) then
				label.Visible = false
				mark.Enabled = false
				return
			end
			local point = target.Position + Vector3.new(0, lift, 0)
			local vp = camera.ViewportSize
			local screen, onScreen = camera:WorldToViewportPoint(point)
			local x, y = screen.X / vp.X, screen.Y / vp.Y
			local inBand = onScreen and y < 0.75 and y > 0.17 and x > 0.04 and x < 0.96
			local centre = point + Vector3.new(0, MARK_SIZE.Y / 2, 0)
			local near = (camera.CFrame.Position - centre).Magnitude <= MARK_CUTOFF
			if inBand and near then
				if mark.Adornee ~= target then
					mark.Adornee = target
				end
				mark.Enabled = true
				label.Visible = false
				return
			end
			mark.Enabled = false
			local angle = 0
			do
				local dir = camera.CFrame:PointToObjectSpace(point)
				local flat = Vector2.new(dir.X, -dir.Y)
				if dir.Z > 0 then
					flat = Vector2.new(dir.X, math.abs(dir.Z))
				end
				if flat.Magnitude < 0.001 then
					flat = Vector2.yAxis
				end
				flat = flat.Unit
				local extent =
					math.min(0.46 / math.max(math.abs(flat.X), 0.001), 0.21 / math.max(math.abs(flat.Y), 0.001))
				x, y = 0.5 + flat.X * extent, 0.49 + flat.Y * extent
				angle = math.deg(math.atan2(flat.Y, flat.X)) - 90
			end
			label.Position = UDim2.fromScale(x, y)
			label.Rotation = angle
			label.Visible = true
		end)
		return function()
			conn:Disconnect()
			mark:Destroy()
			routeRoot:Destroy()
			side:Destroy()
		end
	end, { p.step })
	return K.label(
		"▼",
		0,
		0,
		34,
		32,
		26,
		{ ref = ref, Visible = false, AnchorPoint = Vector2.new(0.5, 1), TextColor3 = K.colors.Cash }
	)
end
