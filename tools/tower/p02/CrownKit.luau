-- Crown dial v03, Blender triangle library. Returns noncolliding templates.
local A = game:GetService("AssetService")
local groups = require(script.Parent:WaitForChild("KitArt"))("CrownKit")
local tex = A:CreateEditableImage({ Size = Vector2.new(128, 128) })
-- Without image memory the arch keeps plain limestone.
if tex then
	local pixels = buffer.create(128 * 128 * 4)
	for y = 0, 127 do
		for x = 0, 127 do
			local u = (x + (math.floor(y / 32) % 2) * 32) % 64
			local v = y % 32
			local b = if u == 0 or v == 0
				then -50
				elseif u == 1 or v == 1 then 12
				elseif u == 63 or v == 31 then -15
				else -((x * 13 + y * 47 + x * y * 7) % 9) - ((math.floor(x / 64) + math.floor(y / 32)) % 3) * 3
			local k = 4 * (y * 128 + x)
			for j, c in { 255, 228, 193 } do
				buffer.writeu8(pixels, k + j - 1, math.min(255, c + b))
			end
			buffer.writeu8(pixels, k + 3, 255)
		end
	end
	tex:WritePixelsBuffer(Vector2.zero, tex.Size, pixels)
	for _, group in groups do
		local stone = group:FindFirstChild(group.Name .. "_Limestone")
		if stone then
			stone.TextureContent = Content.fromObject(tex)
			stone.Color = Color3.new(1, 1, 1)
		end
	end
end
return function()
	return groups, { tri = 11728 }
end
