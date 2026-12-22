--!strict
-- Tower art placed in ReplicatedStorage.TowerKits. Its meshes are uploaded assets, so building a
-- floor only clones models. Rebuild the folder with tools/tower/uploads/Install.luau.
-- Clone a returned model before moving it. The template stays at its own origin.
local storage = game:GetService("ReplicatedStorage")

return function(name: string): { [string]: Model }
	local folder = storage:WaitForChild("TowerKits"):WaitForChild(name)
	-- Tower clients start before the whole place has replicated.
	while #folder:GetDescendants() < folder:GetAttribute("Items") do
		folder.DescendantAdded:Wait()
	end
	local kit = {}
	for _, model in folder:GetChildren() do
		kit[model.Name] = model :: Model
	end
	return kit
end
