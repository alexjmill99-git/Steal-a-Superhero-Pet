--!nonstrict
-- P09 Bulwark Span · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("BulwarkKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"BulwarkSpan": [["Span",0,0,0,1],["Vault",0,52,78,1],["Span",90,0,0,1],["Vault",90,52,78,1],["Span",180,0,0,1],["Vault",180,52,78,1],["Span",270,0,0,1],["Vault",270,52,78,1],["Corner",0,8,79,1],["Corner",90,8,79,1],["Corner",180,8,79,1],["Corner",270,8,79,1]]
}]==])

local ornaments = { Rib = true, Bay = true, Window = true, Keep = true, Merlon = true }

function kit.install(tower, root)
	local exterior = tower:WaitForChild("Exterior")
	for zone, layout in layouts do
		local original = exterior:WaitForChild(zone)
		local name = zone .. "Facade"
		if root:FindFirstChild(name) then
			continue
		end
		local wall = Instance.new("Model")
		wall.Name = name
		local pivot = original:GetPivot()
		wall.WorldPivot = pivot
		for _, entry in layout do
			local key, yaw, y, radius, scale = table.unpack(entry)
			local m = kit[key]:Clone()
			if scale ~= 1 then
				m:ScaleTo(scale)
			end
			m:PivotTo(pivot * CFrame.Angles(0, math.rad(yaw + 180), 0) * CFrame.new(0, y, radius))
			m.Parent = wall
		end
		local hidden = {}
		local function hide(p)
			if p:IsA("BasePart") and ornaments[p.Name] and hidden[p] == nil then
				hidden[p] = p.LocalTransparencyModifier
				p.LocalTransparencyModifier = 1
			end
		end
		local connection = original.ChildAdded:Connect(hide)
		for _, p in original:GetChildren() do
			hide(p)
		end
		wall.Destroying:Connect(function()
			connection:Disconnect()
			for p, value in hidden do
				if p.Parent and p.LocalTransparencyModifier == 1 then
					p.LocalTransparencyModifier = value
				end
			end
		end)
		wall.Parent = root
	end
end

return function()
	return kit
end
