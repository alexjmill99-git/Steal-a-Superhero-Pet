-- Local, camera-relative card stock. Each print turns in world space while
-- the blurred gameplay camera and the screen-space pet stay in place.
local React = require(game.ReplicatedStorage.Packages.React)
local View = require(script.Parent.PackOpeningView)
local Holo = require(script.Parent.PetHolo)
local Cards = {}
local rgb = Color3.fromHex
local full = UDim2.fromScale(1, 1)

-- Mount the shared blind cover just once per row, including its atlas fallback.
function Cards.reverse()
	return React.createElement("Frame", {
		Size = UDim2.fromOffset(504, 756),
		Visible = false,
		BackgroundTransparency = 1,
	}, { Art = Holo.back() })
end

local function surface(body, normal, w, h)
	local gui = View.surface(body, normal, w, h)
	-- The pack's physical print stays in the sharp near plane of the lens.
	gui.Brightness = 2.05
	gui.Active = false
	gui.Name = normal.Name
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

local function finish(gui)
	local film = View.make("Frame", gui, {
		Size = full,
		BackgroundColor3 = rgb("FFF8D8"),
		BorderSizePixel = 0,
		ZIndex = 30,
	})
	View.make("UICorner", film, { CornerRadius = UDim.new(0, 32) })
	View.make("UIStroke", film, { Thickness = 6, Color = rgb("FFF1B6"), Transparency = 0.22 })
	return View.make("UIGradient", film, {
		Rotation = 29,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.33, 1),
			NumberSequenceKeypoint.new(0.49, 0.75),
			NumberSequenceKeypoint.new(0.52, 0.58),
			NumberSequenceKeypoint.new(0.54, 0.86),
			NumberSequenceKeypoint.new(0.72, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
end

local function template(hero)
	local body = View.part(nil, Vector3.one, "FFCD75")
	body.Transparency = 1
	local front = surface(body, Enum.NormalId.Front, 504, 756)
	local print = assert(hero.Portrait:FindFirstChild("Print", true)):Clone()
	print.Scale.Scale = 1
	print.Parent = front
	finish(front)
	local back = surface(body, Enum.NormalId.Back, 504, 756)
	local art = hero.Reverse.Art:Clone()
	for _, node in art:GetDescendants() do
		if node:IsA("UICorner") then
			node.CornerRadius = UDim.new(0, 32)
		end
	end
	art.Parent = back
	finish(back)
	for _, normal in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local edge = surface(body, normal, 16, 756)
		local plate = View.make("Frame", edge, {
			Size = UDim2.fromScale(1, 0.928),
			Position = UDim2.fromScale(0, 0.036),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		})
		View.make("UIGradient", plate, {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb("FFF9EB")),
				ColorSequenceKeypoint.new(0.42, rgb("FFC365")),
				ColorSequenceKeypoint.new(0.72, rgb("7B4F36")),
				ColorSequenceKeypoint.new(1, rgb("FFDF96")),
			}),
		})
	end
	return body
end

function Cards.new(hero, slots)
	local folder = Instance.new("Folder")
	folder.Name = "EvolutionCards"
	folder:SetAttribute("Species", hero.Parent.Name)
	local deck = { folder = folder, hero = hero, prints = {} }
	local original = template(hero)
	for i = 0, slots do
		local body = if i == 0 then original else original:Clone()
		body.Name = if i == 0 then "Owned" else "Copy" .. i
		deck[i] = body
		deck.prints[i] = body.Front.Print:FindFirstChild("Artwork", true)
	end
	folder.Parent = workspace
	return deck
end

-- The pack can release its last image reference just as we take over. Deal
-- on the gilt edge while Roblox streams the new SurfaceGui textures. Bound
-- the wait so even an unavailable image cannot hold up a star or a reward.
function Cards.arrive(deck, time)
	local art = deck.prints[0]
	if not deck.opened and (time >= 0.17 or not art or art.IsLoaded) then
		deck.opened = math.min(time, 0.17)
	end
	deck.open = if deck.opened then math.clamp((time - deck.opened) / 0.12, 0, 1) else 0
end

function Cards.pose(deck, index, x, y, height, depth, roll, pitch, yaw)
	local body = deck[index]
	if not height or height < 2 then
		body.Parent = nil
		return
	end
	local hero, camera = deck.hero, workspace.CurrentCamera
	local pixels = hero.AbsoluteSize.Y / hero.Size.Y.Offset
	local point = hero.AbsolutePosition + Vector2.new(x, y) * pixels
	local ray = camera:ScreenPointToRay(point.X, point.Y).Direction
	local view = camera.CFrame
	local distance = 2.3
	local center = view.Position + ray * (distance * (1 - depth) / ray:Dot(view.LookVector))
	local size = height * pixels / camera.ViewportSize.Y * distance * 2 * math.tan(math.rad(camera.FieldOfView) / 2)
	-- A cloned print has no React watcher to lift the binder atlas when
	-- its full-resolution illustration becomes available.
	local art = deck.prints[index]
	if art and art.IsLoaded then
		local atlas = art:FindFirstChild("Fallback")
		if atlas then
			atlas:Destroy()
		end
		deck.prints[index] = nil
	end
	if deck.open < 1 then
		local edge = if index % 2 == 0 then 1.53 else -1.53
		yaw = edge + (yaw - edge) * (deck.open * deck.open * (3 - 2 * deck.open))
	end
	body.Size = Vector3.new(size * 2 / 3, size, math.max(0.01, size * 0.021))
	body.CFrame = CFrame.lookAt(center, view.Position, view.UpVector)
		* CFrame.Angles(0, 0, math.rad(roll))
		* CFrame.Angles(pitch, yaw, 0)
	local front = body.CFrame.LookVector:Dot(-ray) > 0
	body.Front.Enabled = front
	body.Back.Enabled = not front
	local sweep = if front then body.Front else body.Back
	sweep.Frame.UIGradient.Offset = Vector2.new(math.sin(yaw) * 0.89 + pitch, 0)
	body.Parent = deck.folder
end

function Cards.destroy(deck)
	for i = 0, #deck do
		deck[i]:Destroy()
	end
	deck.folder:Destroy()
end

return Cards
