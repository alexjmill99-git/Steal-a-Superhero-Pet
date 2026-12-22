-- P09 Seal scoped Edit installer. The floor service reads these attachment names at startup.
-- Use the current approved Yard collision hull and its attachment orientations.
local rooms = workspace.Tower.Interiors
local origins = { SealSpire = 6900 }
local additions = {}
for key, x in origins do
	for _, kind in { "Mob", "Court" } do
		local name = key .. kind
		assert(not rooms:FindFirstChild(name), name .. " already installed")
		local boss = kind == "Court"
		local m = rooms[kind]:Clone()
		m.Name = name
		m:SetAttribute("Zone", key)
		m:SetAttribute("Revision", "P09-7")
		m:PivotTo(CFrame.new(x, 0, if boss then 300 else 0))
		local f = m.Floor
		assert(f.Size == (if boss then Vector3.new(120, 2, 108) else Vector3.new(184, 2, 210)), name)
		assert(f.Anchored and f.CanCollide and f.Arrival and f.Home, name)
		assert((f.Position - Vector3.new(x, -1, if boss then 300 else 0)).Magnitude < 0.01, name)
		if boss then
			f.Continue:Destroy() -- No summit destination or action anchor.
		end
		f.Color = Color3.fromHex("E2D6CB")
		-- Retain edge collision and stop invisible guides entering the scene.
		for _, p in m:GetChildren() do
			if p.Name == "Edge" then
				-- The end caps own the corners. FloorInlay fits inside this rim.
				assert(not p.CanCollide and not p.CanTouch and not p.CanQuery, name .. " interactive edge")
				local side = math.abs(p.Position.X - f.Position.X) > 1
				p.Size = Vector3.new(if side then f.Size.Z - 2 else f.Size.X, p.Size.Y, p.Size.Z)
			elseif p.Name == "LayoutDot" or p.Name:match("Pad$") or p.Name:match("Post$") then
				p:Destroy()
			end
		end
		table.insert(additions, m)
	end
end
for _, m in additions do
	m.Parent = rooms
end
