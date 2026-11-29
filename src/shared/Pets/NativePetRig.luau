-- The staged models use rigid Studio joints. Present them on the client pose clock so
-- a cast sees the socket on the same pose that is drawn, including moving companions.
local NativePetRig = {}

function NativePetRig.Bind(model)
	local root = model.PrimaryPart
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not root or not articulation or not art then
		return nil
	end
	local state = {
		root = root,
		groups = {},
		motion = {},
		parts = { root },
		frames = { root.CFrame },
		decals = {},
		fade = 0,
	}
	local modelRotation = model:GetPivot().Rotation
	local byPart = {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(pivot.Name)
		if motor and motor.Part0 and motor.Part1 == pivot and pieces then
			pivot.Anchored = true
			motor.Enabled = false
			byPart[pivot] = {
				name = pivot.Name,
				pivot = pivot,
				parent = motor.Part0,
				offset = motor.Part0.CFrame:ToObjectSpace(pivot.CFrame),
				basis = modelRotation:ToObjectSpace(pivot.CFrame.Rotation),
				pieces = pieces,
			}
		end
	end

	local function append(group)
		if group.index then
			return
		end
		assert(not group.visiting, "Native pet articulation must be a tree")
		group.visiting = true
		local parent = byPart[group.parent]
		if parent then
			append(parent)
		end
		group.parent = parent
		group.index = #state.parts + 1
		table.insert(state.parts, group.pivot)
		table.insert(state.frames, group.pivot.CFrame)
		group.offsets = {}
		for _, part in group.pieces:GetChildren() do
			if part:IsA("BasePart") then
				part.Anchored = true
				table.insert(state.parts, part)
				table.insert(state.frames, part.CFrame)
				table.insert(group.offsets, group.pivot.CFrame:ToObjectSpace(part.CFrame))
				for _, layer in part:GetChildren() do
					if layer:IsA("Decal") then
						table.insert(state.decals, layer)
					end
				end
			end
		end
		table.insert(state.groups, group)
	end
	for _, group in byPart do
		append(group)
	end
	return state
end

function NativePetRig.Pose(state, rootFrame, fade, worldRoot)
	local frames = state.frames
	frames[1] = rootFrame
	for _, group in state.groups do
		local parentFrame = if group.parent then frames[group.parent.index] else rootFrame
		local frame = parentFrame * group.offset
		local motion = state.motion[group.name]
		if motion then
			frame *= group.basis:Inverse() * motion * group.basis
		end
		frames[group.index] = frame
		for index, offset in group.offsets do
			frames[group.index + index] = frame * offset
		end
	end
	local world = worldRoot or workspace
	world:BulkMoveTo(state.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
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

return NativePetRig
