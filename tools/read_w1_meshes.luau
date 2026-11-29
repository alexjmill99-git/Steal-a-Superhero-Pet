-- Run in Studio edit mode. Replace the marker with a JSON object mapping
-- asset names to the Model IDs from world/art/cloud-ids.json.
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local InsertService = game:GetService("InsertService")
assert(RunService:IsStudio() and not RunService:IsRunning(), "Run in Studio edit mode")

local inputs = HttpService:JSONDecode([==[__W1_MODEL_IDS__]==])
local records, failures = {}, {}

local function components(vector)
	return { vector.X, vector.Y, vector.Z }
end

local function readableSize(mesh, property)
	local ok, result = pcall(function()
		return mesh[property]
	end)
	return if ok and typeof(result) == "Vector3" then components(result) else nil
end

local function inspect(imported, modelId)
	local mesh
	for _, item in imported:GetDescendants() do
		assert(not item:IsA("LuaSourceContainer"), "Unexpected executable content in artwork")
		if item:IsA("BasePart") then
			assert(item:IsA("MeshPart") and not mesh, "Expected one authored MeshPart")
			mesh = item
		end
	end
	assert(mesh, "The uploaded package has no MeshPart")
	local id = mesh.MeshId:match("^rbxassetid://(%d+)$") or mesh.MeshId:match("[?&]id=(%d+)")
	assert(id, "The imported MeshPart has no numeric mesh asset ID")
	local rootPivot = imported:GetPivot()
	local relative = rootPivot:ToObjectSpace(mesh.CFrame)
	return {
		modelId = modelId,
		meshId = id,
		textureId = mesh.TextureID,
		size = components(mesh.Size),
		meshSize = readableSize(mesh, "MeshSize"),
		initialSize = readableSize(mesh, "InitialSize"),
		frame = { mesh.CFrame:GetComponents() },
		rootPivot = { rootPivot:GetComponents() },
		relativeFrame = { relative:GetComponents() },
		pivotOffset = { mesh.PivotOffset:GetComponents() },
		doubleSided = mesh.DoubleSided,
	}
end

for name, modelId in inputs do
	local imported
	local ok, result = pcall(function()
		assert(typeof(modelId) == "string" and modelId:match("^%d+$"), "Expected a decimal Model ID string")
		imported = InsertService:LoadAsset(tonumber(modelId))
		return inspect(imported, modelId)
	end)
	if imported then
		imported:Destroy()
	end
	if ok then
		records[name] = result
	else
		failures[name] = tostring(result)
	end
end

return HttpService:JSONEncode({ records = records, failures = failures })
