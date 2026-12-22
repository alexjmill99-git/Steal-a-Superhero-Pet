-- Decodes a pen kit once per client: Blender meshes with baked shading, and Niagara flipbooks.
local assets = game:GetService("AssetService")
local codec = game:GetService("EncodingService")

local Kit = {}
local MATERIAL = { Paint = Enum.Material.SmoothPlastic, Pale = Enum.Material.SmoothPlastic, Glass = Enum.Material.SmoothPlastic, Glow = Enum.Material.Neon }
local BUDGET = 0.005
-- The stud tiles tint the baked colours: flat is the value of plain plastic, top of a stud face.
-- Pale paint has its own tile, whose plain plastic is nearly white.
local TILES = {
	Paint = { sheet = "Stud", flat = 1 / 1.4, top = 1.04375 / 1.4 },
	Pale = { sheet = "StudLight", flat = 1 / 1.08, top = 1.035 / 1.08 },
}

local function unpackData(text)
	return codec:DecompressBuffer(codec:Base64Decode(buffer.fromstring(text)), Enum.CompressionAlgorithm.Zstd)
end

local clock = os.clock()
local function breathe()
	if os.clock() - clock > BUDGET then
		task.wait()
		clock = os.clock()
	end
end

-- Every floor's art shares one small editable memory budget. Wait for a turn instead of failing.
local function claim(make, what)
	for _ = 1, 120 do
		local ok, item = pcall(make)
		if ok and item then
			return item
		end
		task.wait(0.25)
	end
	error("No memory for " .. what, 0)
end

-- Row: vertex positions as i16 / 200 studs, then three corners a triangle of
-- u16 vertex, i8 x 3 normal, u8 x 3 colour, i16 x 2 stud position / 256.
-- Finished art becomes static content, which frees the editable copy for the rest of the game.
local function settle(editor, what)
	local ok, result, content = pcall(function()
		return assets:CreateDataModelContentAsync(Content.fromObject(editor))
	end)
	if ok and result == Enum.CreateContentResult.Success then
		editor:Destroy()
		return content
	end
	Kit.Fallback = tostring(result)
	if what == "image" then
		return Content.fromObject(editor), editor
	end
	local fixed = claim(function()
		return assets:CreateEditableMeshAsync(Content.fromObject(editor), { FixedSize = true })
	end, "a fixed mesh")
	editor:Destroy()
	return Content.fromObject(fixed), fixed
end

local function build(raw, count, finish, tile)
	local mesh = claim(function()
		return assets:CreateEditableMesh()
	end, "a mesh")
	local low, high = Vector3.one * 1e4, Vector3.one * -1e4
	local points = table.create(count)
	for i = 0, count - 1 do
		local p = Vector3.new(buffer.readi16(raw, i * 6), buffer.readi16(raw, i * 6 + 2), buffer.readi16(raw, i * 6 + 4)) / 200
		low, high = low:Min(p), high:Max(p)
		points[i + 1] = p
	end
	local middle = (low + high) / 2
	local vertices = table.create(count)
	for i, p in points do
		vertices[i] = mesh:AddVertex(p - middle)
	end
	local normals, colors, charts = {}, {}, {}
	for at = count * 6, buffer.len(raw) - 36, 36 do
		local v, n, c, t = {}, {}, {}, {}
		local gain = 1
		if tile then
			local first = buffer.readu32(raw, at + 8)
			local plain = first == buffer.readu32(raw, at + 20) and first == buffer.readu32(raw, at + 32)
			gain = 1 / (if plain then tile.top else tile.flat)
		end
		for k = 0, 2 do
			local j = at + k * 12
			v[k + 1] = vertices[buffer.readu16(raw, j) + 1]
			local x, y, z = buffer.readi8(raw, j + 2), buffer.readi8(raw, j + 3), buffer.readi8(raw, j + 4)
			local key = (x + 128) * 65536 + (y + 128) * 256 + z + 128
			local id = normals[key]
			if not id then
				id = mesh:AddNormal(Vector3.new(x, y, z).Unit)
				normals[key] = id
			end
			n[k + 1] = id
			local r, g, b = buffer.readu8(raw, j + 5), buffer.readu8(raw, j + 6), buffer.readu8(raw, j + 7)
			r, g, b = math.min(255, r * gain // 1), math.min(255, g * gain // 1), math.min(255, b * gain // 1)
			key = r * 65536 + g * 256 + b
			id = colors[key]
			if not id then
				id = mesh:AddColor(Color3.fromRGB(r, g, b), 1)
				colors[key] = id
			end
			c[k + 1] = id
			if tile then
				key = buffer.readu32(raw, j + 8)
				id = charts[key]
				if not id then
					id = mesh:AddUV(Vector2.new(buffer.readi16(raw, j + 8), buffer.readi16(raw, j + 10)) / 1024)
					charts[key] = id
				end
				t[k + 1] = id
			end
		end
		local face = mesh:AddTriangle(v[1], v[2], v[3])
		mesh:SetFaceNormals(face, n)
		mesh:SetFaceColors(face, c)
		if tile then
			mesh:SetFaceUVs(face, t)
		end
		breathe()
	end
	local content, source = settle(mesh, "mesh")
	local part = assets:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.Name = finish
	part.Material = MATERIAL[finish]
	if tile then
		part.TextureContent = tile.content
	end
	if finish == "Glass" then
		part.Transparency = 0.48
		part.Reflectance = 0.06
	end
	part.Color = Color3.new(1, 1, 1)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = CFrame.new(middle)
	part.PivotOffset = CFrame.new(-middle)
	return part, source
end

local loadedTiles
function Kit.Tiles(folder)
	if not loadedTiles then
		local made = {}
		for finish, tile in TILES do
			made[finish] = { flat = tile.flat, top = tile.top, content = Kit.Sheet(folder:WaitForChild(tile.sheet)).content }
		end
		loadedTiles = made
	end
	return loadedTiles
end

function Kit.Meshes(folder)
	local models, sources = {}, {}
	local tiles = Kit.Tiles(folder.Parent:WaitForChild("Shared"))
	local ok, message = pcall(function()
	for _, module in folder:GetChildren() do
		if module.Name:match("^Mesh%d+$") then
			for _, row in require(module) do
				local key, finish, count, text = table.unpack(row)
				local model = models[key]
				if not model then
					model = Instance.new("Model")
					model.Name = key
					model.WorldPivot = CFrame.identity
					models[key] = model
				end
				local part, source = build(unpackData(text), count, finish, tiles[finish])
				if source then
					table.insert(sources, source)
				end
				part.Parent = model
			end
		end
	end
	end)
	if not ok then
		for _, source in sources do
			source:Destroy()
		end
		error(message, 0)
	end
	return models
end

-- 4 x 4 sheet stored as a 256 colour RGBA palette followed by one index a pixel.
function Kit.Sheet(module)
	local data = unpackData(require(module))
	local side = math.floor(math.sqrt(buffer.len(data) - 1024) + 0.5)
	local pixels = buffer.create(side * side * 4)
	for i = 0, side * side - 1 do
		buffer.writeu32(pixels, i * 4, buffer.readu32(data, buffer.readu8(data, 1024 + i) * 4))
		if i % 4096 == 0 then
			breathe()
		end
	end
	local image = claim(function()
		return assets:CreateEditableImage({ Size = Vector2.new(side, side) })
	end, "an image")
	image:WritePixelsBuffer(Vector2.zero, image.Size, pixels)
	return { content = (settle(image, "image")), cell = side / 4 }
end

return Kit
