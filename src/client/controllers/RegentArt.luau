-- Six UE 5.8 Niagara captures share one private atlas. Only allocate on
-- this floor. Dropping the view releases the image and all billboards.
local Art = {}
local Settings = require(script.Parent.Parent.feedback.Settings)
local published = require(script.Parent.EnemyCastFxSheets)
local player = game:GetService("Players").LocalPlayer
local enc, asset = game:GetService("EncodingService"), game:GetService("AssetService")
local sources = { "Belt", "Dial", "Orb", "Wake", "Burst", "Fan" }
local fallback = {
	published.amberCore.crest,
	published.shockRing.impact,
	published.amberCore.crest,
	published.flameSeam.crest,
	published.amberCore.impact,
	published.shockRing.impact,
}
local image, content, dim
local pool = {}
local used, token, working = 0, 0, false
local folder = Instance.new("Folder")
folder.Name = "SunwellArt"
folder.Parent = workspace
local function warm()
	if working then
		return
	end
	working = true
	token += 1
	local id = token
	task.spawn(function()
		for i, delay in { 0, 0.18, 0.4, 0.8, 1.35, 2.3, 4 } do
			if delay > 0 then
				task.wait(delay)
			end
			if id ~= token then
				return
			end
			local px = if i <= 2 then 80 else 48
			local side = px * 4
			local ok, sheet = pcall(asset.CreateEditableImage, asset, { Size = Vector2.new(2 * side, 3 * side) })
			if not ok or not sheet then
				continue
			end
			local success, reason = pcall(function()
				local raw = buffer.create(side * side * 4)
				for n, name in sources do
					local data = require(script.Parent["Regent" .. name])
					local pixels =
						enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
					for y = 0, side - 1 do
						local row = math.floor((y + 0.5) * 320 / side) * 320 + 1024
						for x = 0, side - 1 do
							local j = buffer.readu8(pixels, row + math.floor((x + 0.5) * 320 / side))
							buffer.writeu32(raw, (y * side + x) * 4, buffer.readu32(pixels, 4 * j))
						end
					end
					sheet:WritePixelsBuffer(
						Vector2.new(((n - 1) % 2) * side, math.floor((n - 1) / 2) * side),
						Vector2.new(side, side),
						raw
					)
					task.wait()
					if id ~= token then
						return
					end
				end
			end)
			if id ~= token then
				sheet:Destroy()
				return
			end
			if success then
				image, content, dim = sheet, Content.fromObject(sheet), px
				folder:SetAttribute("Cell", px)
				folder:SetAttribute("Systems", 6)
				return
			end
			sheet:Destroy()
			warn("Sunwell atlas", reason)
		end
		folder:SetAttribute("Systems", 0)
	end)
end
local function visit()
	if player:GetAttribute("TowerFloor") == 6 then
		warm()
		return
	end
	if not working then
		return
	end
	token += 1
	working = false
	for _, item in pool do
		item.gui:Destroy()
		item.pivot:Destroy()
	end
	table.clear(pool)
	if image then
		image:Destroy()
	end
	image, content, dim = nil, nil, nil
	used = 0
	folder:SetAttribute("Systems", nil)
	folder:SetAttribute("Cell", nil)
end
player:GetAttributeChangedSignal("TowerFloor"):Connect(visit)
visit()
local white = Color3.new(1, 1, 1)
local function create()
	local anchor = Instance.new("Attachment")
	anchor.Name = "RegentPivot"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Adornee = anchor
	gui.ClipsDescendants = false
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Name = "Sheet"
	label.Parent = gui
	gui.Parent = folder
	local item = { pivot = anchor, gui = gui, label = label }
	table.insert(pool, item)
	return item
end
local flash = 1
function Art.begin()
	used = 0
	if working then
		flash = if Settings.ReduceFlashes() then 0.65 else 1
	end
end
function Art.finish()
	for i = used + 1, #pool do
		pool[i].gui.Enabled = false
	end
end
function Art.draw(n, pos, w, h, time, alpha, angle, tint)
	if alpha < 0.015 or w < 0.05 or h < 0.05 then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local depth = (pos - camera.CFrame.Position):Dot(camera.CFrame.LookVector)
	local near = math.clamp((depth / math.max(w, h) - 0.21) * 2.25, 0, 1)
	if near < 0.03 then
		return
	end
	if not working then
		warm()
	end
	used += 1
	local item = pool[used] or create()
	local gui, label = item.gui, item.label
	item.pivot.WorldPosition = pos
	gui.Name = sources[n]
	gui.Enabled = true
	gui.Size = UDim2.fromScale(w, h)
	local cell = math.clamp(math.floor(time * 16), 0, 15)
	local px = dim or 256
	local x, y = 0, 0
	if image then
		x, y = (n - 1) % 2 * 4, math.floor((n - 1) / 2) * 4
		if item.bound ~= content then
			label.ImageContent = content
			item.bound = content
		end
	else
		if item.bound ~= fallback[n] then
			label.Image = fallback[n]
			item.bound = fallback[n]
		end
	end
	label.ImageRectSize = Vector2.new(px, px)
	label.ImageRectOffset = Vector2.new((x + cell % 4) * px, (y + math.floor(cell / 4)) * px)
	label.ImageTransparency = 1 - math.clamp(alpha * near * flash, 0, 1)
	label.ImageColor3 = tint or white
	label.Rotation = angle or 0
end
return Art
