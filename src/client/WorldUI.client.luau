--!nonstrict
-- Floating UI uses fixed pixels. The authored MaxDistance is the character's
-- range, never the camera's. Physical signs retain their original canvas.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local tracked = {}
local ENGINE_LIMIT = 1000000
local PIXELS_PER_UNIT = 20

-- These signs belong to a physical display. Keep the authored stud dimensions
-- so the lettering occupies the same fraction of the storefront at every depth.
local storefrontSigns = {
	TitleBillboard = true,
	SupplyStock = true,
	PackTitleBillboard = true,
	HeadlineBillboard = true,
	OfferTeaserBillboard = true,
}

local function position(part)
	if not part then return nil end
	if part:IsA("Attachment") then return part.WorldPosition end
	if part:IsA("BasePart") then return part.Position end
	if part:IsA("Model") then return part:GetPivot().Position end
	return nil
end

local function register(gui)
	if tracked[gui] then return end
	local billboard = gui:IsA("BillboardGui")
	if billboard then
		-- Niagara sheets and aura sprites are rendered geometry, not UI.
		if not (gui:FindFirstChildWhichIsA("TextLabel", true)
			or gui:FindFirstChildWhichIsA("GuiButton", true)
			or gui.Name:match("Arrow$") or gui.Name == "StarSprite"
			or gui.Name == "ReactionMarkGlyph" or gui.Name == "FeedbackFloater"
			or gui.Name == "PetNameplate" or gui.Name:match("Billboard$")) then return end
	elseif gui:IsA("SurfaceGui") then
		if not (gui:FindFirstAncestor("WorldReview")
			or gui.Name:match("^Plot%d+LiftUpgrade$") or gui:FindFirstChildWhichIsA("TextLabel", true)) then return end
	else
		return
	end
	local range = gui:GetAttribute("BodyRange") or gui.MaxDistance
	if range <= 0 or range >= ENGINE_LIMIT then
		range = 60
	end
	gui:SetAttribute("BodyRange", range)
	gui.MaxDistance = ENGINE_LIMIT
	local actor = billboard and gui:FindFirstAncestorOfClass("Model")
	if actor and actor:GetAttribute("EnemyPlateCutoff") == nil then
		actor = nil
	end
	tracked[gui] = {
		billboard = billboard,
		pet = gui.Name == "PetNameplate",
		number = gui.Name == "ReactionNumber" or gui.Name == "EnemyNumber",
		tallyX = if gui.Name == "HitTally" and billboard then gui.SizeOffset.X else nil,
		respawn = gui.Name == "RespawnPlate",
		fixedPixels = billboard and not storefrontSigns[gui.Name],
		actor = actor,
		range = range,
	}
end

-- Both screen layers use device safe insets. Compare their live bounds
-- with projected labels in screen pixels, without altering size or range.
local function combatBounds(camera)
	if not camera then return nil end
	local toasts = playerGui:FindFirstChild("FeedbackToasts")
	local root = toasts and toasts.Enabled and toasts:FindFirstChild("Root")
	local stack = root and root:FindFirstChild("Canvas")
	local ticket = stack and stack:FindFirstChild("Ticket")
	local showing = ticket and ticket.Visible and ticket.GroupTransparency < 0.95
	local short = camera.ViewportSize.Y <= 600
	if not short and not showing then return nil end
	local objective = playerGui:FindFirstChild("TutorialObjective")
	local holder = objective and objective.Enabled and objective:FindFirstChild("Holder")
	local hud = playerGui:FindFirstChild("ExpeditionHUD")
	local safe = hud and hud:FindFirstChild("SafeArea")
	local canvas = safe and safe:FindFirstChild("Canvas")
	local controls = canvas and canvas:FindFirstChild("Controls")
	local meter = controls and controls:FindFirstChild("Bar")
	local bottom, half = 0, 0
	local function include(frame)
		if frame and frame.Visible then
			bottom = math.max(bottom, frame.AbsolutePosition.Y + frame.AbsoluteSize.Y)
			half = math.max(half, frame.AbsoluteSize.X / 2)
		end
	end
	if short and holder and holder.Visible then
		include(holder)
		include(holder:FindFirstChild("Sub"))
	end
	local boss = short and meter and meter:IsA("CanvasGroup") and meter.Visible
		and (meter:GetAttribute("BossActive") or meter.GroupTransparency < 0.95)
	if boss then
		include(meter)
	end
	-- Keep the actual ticket footprint clear even outside combat. Use the
	-- same screen coordinates as WorldToScreenPoint, including safe insets.
	local base, width = bottom + 5, half + 5
	if showing then
		include(ticket)
	end
	if half > 0 then
		return base, camera.ViewportSize.X / 2, width, boss, bottom + 7, half + 2,
			showing or playerGui:GetAttribute("RecoveryVisible") == true
	end
	return nil
end

local function avoidHud(gui, state, camera, bottom, center, half, notice)
	local offset = if state.pet or state.respawn then Vector2.new(0, 0.5)
		elseif state.tallyX then Vector2.new(state.tallyX, gui.SizeOffset.Y) else Vector2.zero
	if bottom then
		local point = position(gui.Adornee or gui.Parent)
		if point then
			local screen = camera:WorldToScreenPoint(point + gui.StudsOffsetWorldSpace)
			local w, h = gui.Size.X.Offset, gui.Size.Y.Offset
			local top = screen.Y - h * (0.5 + offset.Y)
			local x = screen.X + offset.X * w
			if screen.Z > 0 and h > 0 and w > 0 and top < bottom and math.abs(x - center) < half + w / 2 then
				if state.pet then
					-- A ticket can occupy the whole gap above a close follower.
					-- Keep the health strip beside its head in that case.
					local shift = (bottom - top) / h
					local side = 0
					if notice and shift > 0.55 then
						local left = center * 0.4 + w / 2
						local right = center * 1.6 - w / 2
						if right > left then
							local target = x + (if x < center - 20 then -1 else 1) * w * math.min(0.88, shift - 0.55)
							side = (math.clamp(target, left, right) - x) / w
						end
					end
					offset += Vector2.new(side, -math.min(if notice then 1.95 else 1.25, shift))
				elseif state.respawn then
					-- Keep the timer beside the portal lesson, below Settings.
					local left = math.min(center + half, center * 2 - w - 6)
					local y = math.max(top, if left < center + half then bottom else 0)
					offset += Vector2.new((left + w / 2 - screen.X) / w, (top - y) / h)
				else
					local side = if x < center then -1 else 1
					local lane = math.min(half + w / 2 + 4, center - w / 2 - 6)
					offset = Vector2.new((center + side * lane - screen.X) / w, offset.Y)
				end
			end
		end
	end
	if gui.SizeOffset ~= offset then
		gui.SizeOffset = offset
	end
end

local function added(item)
	if item:IsA("BillboardGui") or item:IsA("SurfaceGui") then
		task.defer(register, item)
	elseif item:IsA("TextLabel") or item:IsA("GuiButton") then
		local gui = item:FindFirstAncestorWhichIsA("BillboardGui")
		if gui and not tracked[gui] then
			register(gui)
		end
	end
end

for _, container in { workspace, playerGui } do
	container.DescendantAdded:Connect(added)
	for _, item in container:GetDescendants() do
		if item:IsA("BillboardGui") or item:IsA("SurfaceGui") then
			register(item)
		end
	end
end

RunService:BindToRenderStep("WorldUIBodyRange", Enum.RenderPriority.Last.Value, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local origin = root and root.Position
	local camera = workspace.CurrentCamera
	local bottom, center, half, boss, petBottom, petHalf, notice = combatBounds(camera)
	for gui, state in tracked do
		if not gui:IsDescendantOf(game) then
			-- Streaming or parking a scene (e.g. ChristmasPlaza) can reuse
			-- the same sign later. Undo only our own distance suppression.
			if state.hidden then
				gui.Enabled = true
			end
			tracked[gui] = nil
			continue
		end
		-- Pools can acquire the same instance for a different role.
		if gui.MaxDistance ~= ENGINE_LIMIT then
			if gui.MaxDistance > 0 and gui.MaxDistance ~= state.range then
				state.range = gui.MaxDistance
				gui:SetAttribute("BodyRange", state.range)
			end
			gui.MaxDistance = ENGINE_LIMIT
		end
		if state.fixedPixels then
			local size = gui.Size
			if size.X.Scale ~= 0 or size.Y.Scale ~= 0 then
				gui.Size = UDim2.fromOffset(math.round(size.X.Scale * PIXELS_PER_UNIT) + size.X.Offset,
					math.round(size.Y.Scale * PIXELS_PER_UNIT) + size.Y.Offset)
			end
			if gui.Enabled and (state.pet or state.number or state.respawn or state.tallyX) then
				avoidHud(gui, state, camera, if state.pet then petBottom else bottom, center, if state.pet then petHalf else half, notice)
			end
			-- Pet roles already gate Enabled using their exact carrier and inspection range.
			if gui.Name == "PetNameplate" or gui.Name == "PenRate" then continue end
		end
		local anchor = state.actor and (state.actor.PrimaryPart or state.actor) or gui.Adornee or gui.Parent
		local point = position(anchor)
		local near = origin ~= nil and point ~= nil and (origin - point).Magnitude <= state.range
		if state.billboard then
			if near and state.respawn and notice then
				near = false
			end
			-- The boss HUD already carries this name and HP. Suppress only
			-- the duplicate when it would draw directly behind that strip.
			if near and boss and gui.Name == "EnemyPlate" and state.actor and state.actor:GetAttribute("EnemyGuardian") then
				local anchorPoint = position(gui.Adornee or gui.Parent)
				if anchorPoint then
					local screen = camera:WorldToScreenPoint(anchorPoint)
					local top = screen.Y - gui.Size.Y.Offset * (0.5 + gui.SizeOffset.Y)
					if screen.Z > 0 and top < bottom and math.abs(screen.X - center) < half + gui.Size.X.Offset / 2 then
						near = false
					end
				end
			end
			-- Keep the controller's Enabled state intact (death, notices, pool reuse).
			if state.near ~= near then
				gui.PlayerToHideFrom = if near then nil else player
				state.near = near
			end
		elseif not near and gui.Enabled then
			gui.Enabled = false
			state.hidden = true
		elseif near and state.hidden then
			gui.Enabled = true
			state.hidden = false
		end
	end
end)
