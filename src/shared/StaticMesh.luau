--!strict
-- Turns finished editable meshes into parts with static content and frees the editable copies.
-- Every living editable mesh counts against a small per-client budget. Art that never changes
-- shape again should not hold any of it, so pack opening, rewards and attacks can still allocate.
local AssetService = game:GetService("AssetService")
local StaticMesh = {}

-- Consumes `editor`. If static content is refused, the part keeps a fixed-size editable mesh.
function StaticMesh.Part(editor: EditableMesh, options: { [string]: any }?): MeshPart
	-- An editor reserves far more budget than its geometry needs. Hold only the compact copy
	-- while the conversion yields, so a whole kit can convert at once.
	local shrunk, compact = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromObject(editor), { FixedSize = true })
	end)
	local mesh = editor
	if shrunk and compact then
		editor:Destroy()
		mesh = compact
	end
	local made, result, content = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
	end)
	if made and result == Enum.CreateContentResult.Success then
		mesh:Destroy()
		return AssetService:CreateMeshPartAsync(content, options)
	end
	if mesh == editor then
		editor:Destroy()
		error("Editable mesh budget exhausted")
	end
	return AssetService:CreateMeshPartAsync(Content.fromObject(mesh), options)
end

-- Builds every row together, since each conversion waits on the engine. Returns errors by row.
function StaticMesh.Each<T>(rows: { T }, build: (T) -> ()): { [number]: any }
	local failed = {}
	local left = #rows
	for i, row in rows do
		task.spawn(function()
			local ok, problem = pcall(build, row)
			if not ok then
				failed[i] = problem
			end
			left -= 1
		end)
	end
	while left > 0 do
		task.wait()
	end
	return failed
end

return StaticMesh
