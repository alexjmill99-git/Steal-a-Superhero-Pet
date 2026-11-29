-- Native S04–S13 model and lineup builder. Run the returned function in Studio Edit.
return function(faceIds)
	local HttpService = game:GetService("HttpService")
	local AssetService = game:GetService("AssetService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local names = require(ReplicatedStorage.Shared.Pets.Names)
	local localModels = Instance.new("Folder")
	localModels.Name = "NextTenPetBuild"
	local old = ServerStorage:FindFirstChild(localModels.Name)
	if old then
		old:Destroy()
	end
	localModels.Parent = ServerStorage

	local art = {}
	local measures = {}
	local api = { folder = localModels, art = art, measures = measures }
	local facing = CFrame.Angles(0, 0, math.pi / 2)
	local anchoredRootSize = Vector3.new(0.18, 0.18, 0.18)

	local function v3(value)
		return Vector3.new(value[1], value[2], value[3])
	end

	local function frame(position, rotation)
		local cf = CFrame.new(v3(position))
		if rotation then
			cf *= CFrame.Angles(math.rad(rotation[1]), math.rad(rotation[2]), math.rad(rotation[3]))
		end
		return cf
	end

	local function part(name, parent, cf, size, color, opts)
		local shape = opts.shape or "Block"
		local className = if shape == "Wedge" then "WedgePart" elseif shape == "CornerWedge" then "CornerWedgePart" else "Part"
		local p = Instance.new(className)
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = Enum.Material[opts.material or "SmoothPlastic"]
		p.Transparency = opts.transparency or 0
		p.CastShadow = p.Transparency < 1
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		if p:IsA("Part") then
			p.Shape = Enum.PartType[shape]
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
		end
		p.Parent = parent
		return p
	end

	local function attach(name, p, origin)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = p.CFrame:ToObjectSpace(origin)
		a.Parent = p
		return a
	end

	local function stud(name, parent, cf, diameter, height, color)
		return part(name, parent, cf * facing, Vector3.new(height, diameter, diameter), color, { shape = "Cylinder" })
	end

	local function topStuds(parent, cf, size, color, name)
		local nx = math.clamp(math.floor(size.X / 0.58), 1, 6)
		local nz = math.clamp(math.floor(size.Z / 0.58), 1, 7)
		local dx, dz = size.X / nx, size.Z / nz
		local diameter = math.clamp(math.min(dx, dz) * 0.55, 0.095, 0.43)
		local height = math.clamp(diameter * 0.23, 0.04, 0.105)
		local colorOnTop = color:Lerp(Color3.new(1, 1, 1), 0.09)
		for x = 1, nx do
			for z = 1, nz do
				local offset = Vector3.new((x - 0.5) * dx - size.X / 2, size.Y / 2 + height / 2 - 0.008,
					(z - 0.5) * dz - size.Z / 2)
				stud(name .. "Stud", parent, cf * CFrame.new(offset), diameter, height, colorOnTop)
			end
		end
	end

	local function pointInPolygon(points, x, y)
		local inside = false
		local last = #points - 1
		for first = 1, #points, 2 do
			local x1, y1 = points[first], points[first + 1]
			local x2, y2 = points[last], points[last + 1]
			if (y1 > y) ~= (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1 then
				inside = not inside
			end
			last = first
		end
		return inside
	end

	local function facePreview(layers)
		local size = 160
		local pixels = buffer.create(size * size * 4)
		for _, layer in ipairs(layers) do
			local kind = layer[1]
			local x, y, w, h = layer[2], layer[3], layer[4], layer[5]
			local ink = Color3.fromHex(layer[#layer])
			local rgba = math.round(ink.R * 255) + math.round(ink.G * 255) * 256 + math.round(ink.B * 255) * 65536 + 4278190080
			local points
			if kind == "poly" then
				points = layer[2]
				local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
				for i = 1, #points, 2 do
					minX, maxX = math.min(minX, points[i]), math.max(maxX, points[i])
					minY, maxY = math.min(minY, points[i + 1]), math.max(maxY, points[i + 1])
				end
				x, y, w, h = minX, minY, maxX - minX, maxY - minY
			end
			local radius = if kind == "round" then math.min(layer[6], w / 2, h / 2) else 0
			for py = math.max(0, math.floor(y * size / 1000)), math.min(size - 1, math.ceil((y + h) * size / 1000)) do
				for px = math.max(0, math.floor(x * size / 1000)), math.min(size - 1, math.ceil((x + w) * size / 1000)) do
					local u, v = (px + 0.5) * 1000 / size, (py + 0.5) * 1000 / size
					local hit = u >= x and u < x + w and v >= y and v < y + h
					if hit and points then
						hit = pointInPolygon(points, u, v)
					elseif hit and kind == "ellipse" then
						hit = ((u - x) / w * 2 - 1)^2 + ((v - y) / h * 2 - 1)^2 <= 1
					elseif hit and radius > 0 then
						local rx = u - math.clamp(u, x + radius, x + w - radius)
						local ry = v - math.clamp(v, y + radius, y + h - radius)
						hit = rx * rx + ry * ry <= radius * radius
					end
					if hit then
						buffer.writeu32(pixels, (py * size + px) * 4, rgba)
					end
				end
			end
		end
		local dim = Vector2.new(size, size)
		local img = assert(AssetService:CreateEditableImage({ Size = dim }), "Studio face preview image budget exhausted")
		img:WritePixelsBuffer(Vector2.zero, dim, pixels)
		return img
	end

	local function parentGroup(name)
		if string.find(name, "Ear") or string.find(name, "Crest") or string.find(name, "Cheek") or string.find(name, "Beak") then
			return "Head"
		end
		return "Body"
	end

	function api.pet(id, build)
		local displayName = assert(names[id], id .. " is missing a display name")
		local model = Instance.new("Model")
		model.Name = id .. " " .. displayName
		model:SetAttribute("SpeciesId", id)
		model:SetAttribute("DisplayName", displayName)
		local invisible = { transparency = 1 }
		local root = part("Root", model, CFrame.identity, anchoredRootSize, Color3.new(), invisible)
		model.PrimaryPart = root
		local groups, scenery, sockets = {}, {}, {}
		local joints = Instance.new("Folder")
		joints.Name = "Articulation"
		joints.Parent = model
		local geometry = Instance.new("Folder")
		geometry.Name = "BlockArt"
		geometry.Parent = model

		local function getGroup(name, cf)
			local found = groups[name]
			if not found then
				local folder = Instance.new("Folder")
				folder.Name = name
				folder.Parent = geometry
				found = { visual = folder, pivot = part(name, joints, cf, anchoredRootSize, Color3.new(), invisible) }
				groups[name] = found
			end
			return found
		end

		local g = {}
		local function block(name, pos, size, hex, opts, brick)
			opts = opts or {}
			local cf, dims, color = frame(pos, opts.rotation), v3(size), Color3.fromHex(hex)
			local visual = getGroup(opts.group or "Body", cf).visual
			local main = part(name, visual, cf, dims, color, opts)
			local flat = opts.shape == nil or opts.shape == "Block"
			if brick and flat and dims.X >= 0.36 and dims.Y >= 0.24 and dims.Z >= 0.36 then
				local lip = math.min(0.10, dims.Y * 0.16)
				local shoulder = math.min(0.12, dims.X * 0.14, dims.Z * 0.14)
				main.Size = Vector3.new(dims.X, dims.Y - lip, dims.Z)
				main.CFrame = cf * CFrame.new(0, -lip / 2, 0)
				part(name .. " Edge", visual, cf * CFrame.new(0, (dims.Y - lip) / 2, 0),
					Vector3.new(dims.X - shoulder, lip, dims.Z - shoulder), color:Lerp(Color3.new(1, 1, 1), 0.045), opts)
			end
			if flat and (opts.studs == true or (brick and opts.studs ~= false)) then
				topStuds(visual, cf, dims, color, name)
			end
			table.insert(scenery, main)
			return main
		end

		function g.block(name, pos, size, hex, opts)
			return block(name, pos, size, hex, opts, false)
		end

		function g.brick(name, pos, size, hex, opts)
			return block(name, pos, size, hex, opts, true)
		end

		function g.stud(name, pos, diameter, height, hex, opts)
			opts = opts or {}
			local cf = frame(pos, opts.rotation)
			return stud(name, getGroup(opts.group or "Body", cf).visual, cf, diameter, height, Color3.fromHex(hex))
		end

		function g.face(name, pos, size, layers, opts)
			opts = opts or {}
			local cf = frame(pos, opts.rotation)
			local carrier = part(name, getGroup(opts.group or "Head", cf).visual, cf,
				Vector3.new(size[1], size[2], 0.018), Color3.new(), invisible)
			local decal = Instance.new("Decal")
			decal.Name = id .. " Painted Face"
			decal.Face = Enum.NormalId.Front
		local assetId = faceIds and faceIds[id]
		if assetId then
			decal.Texture = "rbxassetid://" .. tostring(assetId)
		else
			decal.ColorMapContent = Content.fromObject(facePreview(layers))
		end
			decal.Parent = carrier
			art[id] = { name = displayName, layers = layers }
			return carrier
		end

		function g.socket(name, pos, opts)
			table.insert(sockets, { name = name, cf = frame(pos, opts and opts.rotation), group = opts and opts.group })
		end

		build(g)
		assert(art[id], id .. " is missing its painted face")
		local _, size = model:GetBoundingBox()
		local ground = math.huge
		local top = -math.huge
		for _, p in ipairs(scenery) do
			local cf = p.CFrame
			local extent = math.abs(cf.RightVector.Y) * p.Size.X / 2 + math.abs(cf.UpVector.Y) * p.Size.Y / 2
				+ math.abs(cf.LookVector.Y) * p.Size.Z / 2
			ground = math.min(ground, cf.Position.Y - extent)
			top = math.max(top, cf.Position.Y + extent)
		end
		for name, group in pairs(groups) do
			local parent = name ~= "Body" and groups[parentGroup(name)] or nil
			local parentPivot = if parent then parent.pivot else root
			local motor = Instance.new("Motor6D")
			motor.Name = name .. "Joint"
			motor.Part0 = parentPivot
			motor.Part1 = group.pivot
			motor.C0 = parentPivot.CFrame:ToObjectSpace(group.pivot.CFrame)
			motor.Parent = group.pivot
			for _, blockPart in ipairs(group.visual:GetChildren()) do
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = group.pivot, blockPart
				weld.Parent = blockPart
				blockPart.Anchored = false
			end
			group.pivot.Anchored = false
		end
		local have = {}
		for _, socket in ipairs(sockets) do
			local group = groups[socket.group]
			attach(socket.name, if group then group.pivot else root, socket.cf)
			have[socket.name] = true
		end
		assert(have.CastOrigin, id .. " is missing its CastOrigin")
		attach("GroundFX", root, CFrame.new(0, ground, 0))
		attach("Label", root, CFrame.new(0, top + 0.42, 0))
		if not have.PortraitAim then
			local group = groups.Head
			attach("PortraitAim", if group then group.pivot else root, if group then group.pivot.CFrame else CFrame.new(0, top / 2, 0))
		end
		model:SetAttribute("GroundOffset", ground)
		model.Parent = localModels
		measures[id] = { width = size.X, height = size.Y, depth = size.Z, ground = ground, parts = #model:GetDescendants() }
		task.wait()
	end

	function api.faceSources()
		return HttpService:JSONEncode(art)
	end

	return api
end
