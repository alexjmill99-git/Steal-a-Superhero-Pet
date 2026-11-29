-- Read the mesh asset IDs out of the uploaded VFX mesh kit models.
-- Run in Studio Edit mode with execute_luau after replacing the marker with the output of
--   node tools/vfx_mesh_kit/upload_kit.js --ids
-- Save the returned JSON as world/art/VfxMeshKit/mesh-ids.json, then run make_manifest.py.
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local InsertService = game:GetService("InsertService")
assert(RunService:IsStudio() and not RunService:IsRunning(), "Run in Studio edit mode")

local inputs = HttpService:JSONDecode([==[__KIT_MODEL_IDS__]==])
local records, failures = {}, {}

local function v3(v: Vector3)
	return { math.round(v.X * 1e5) / 1e5, math.round(v.Y * 1e5) / 1e5, math.round(v.Z * 1e5) / 1e5 }
end

local function numeric(meshId: string)
	return meshId:match("^rbxassetid://(%d+)$") or meshId:match("[?&]id=(%d+)")
end

for name, modelId in inputs do
	local imported
	local ok, err = pcall(function()
		imported = InsertService:LoadAsset(tonumber(modelId))
		local parts = {}
		for _, item in imported:GetDescendants() do
			assert(not item:IsA("LuaSourceContainer"), "Unexpected executable content")
			if item:IsA("MeshPart") then
				parts[item.Name] = item
			end
		end
		local energy, outline = parts[name], parts[name .. "Outline"]
		assert(energy and outline, "Expected " .. name .. " and " .. name .. "Outline MeshParts")
		local rel = energy.CFrame:ToObjectSpace(outline.CFrame)
		records[name] = {
			modelId = modelId,
			meshId = numeric(energy.MeshId),
			outlineMeshId = numeric(outline.MeshId),
			size = v3(energy.Size),
			outlineSize = v3(outline.Size),
			outlineOffsetStuds = v3(rel.Position),
		}
	end)
	if imported then
		imported:Destroy()
	end
	if not ok then
		failures[name] = tostring(err)
	end
	task.wait()
end

return HttpService:JSONEncode({ records = records, failures = failures })
