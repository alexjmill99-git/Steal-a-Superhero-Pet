local Workspace = game:GetService("Workspace")

local StarterBlockArt = {}

function StarterBlockArt.Bind(model)
	local art = model:FindFirstChild("BlockArt")
	if not art then
		return nil
	end

	local bones = {}
	for _, descendant in model.PrimaryPart:GetDescendants() do
		if descendant:IsA("Bone") then
			bones[descendant.Name] = descendant
		end
	end

	local state = { groups = {}, parts = {}, frames = {}, decals = {}, fade = 0 }
	for _, folder in art:GetChildren() do
		local bone = assert(bones[folder.Name], "Missing starter art joint " .. folder.Name)
		local rest = bone.WorldCFrame
		local group = {
			bone = bone,
			first = #state.parts + 1,
			offsets = {},
		}
		for _, part in folder:GetChildren() do
			table.insert(state.parts, part)
			table.insert(state.frames, part.CFrame)
			table.insert(group.offsets, rest:ToObjectSpace(part.CFrame))
			local decal = part:FindFirstChildWhichIsA("Decal")
			if decal then
				table.insert(state.decals, decal)
			end
		end
		table.insert(state.groups, group)
	end
	return state
end

function StarterBlockArt.Pose(state, fade)
	if not state then
		return
	end

	for _, group in state.groups do
		local joint = group.bone.TransformedWorldCFrame
		for index, offset in group.offsets do
			state.frames[group.first + index - 1] = joint * offset
		end
	end
	Workspace:BulkMoveTo(state.parts, state.frames, Enum.BulkMoveMode.FireCFrameChanged)
	if state.fade ~= fade then
		state.fade = fade
		for _, part in state.parts do
			part.LocalTransparencyModifier = fade
		end
		for _, decal in state.decals do
			decal.Transparency = fade
		end
	end
end

return StarterBlockArt
