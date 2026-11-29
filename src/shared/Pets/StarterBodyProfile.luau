-- Rest measurements and presentation offsets from the authored BlockArt rigs.
-- All distances are in studs along model X (width), Y (up), or Z (length).
-- BodyRadius encloses the furthest BlockArt corner in the pivot's horizontal plane.
-- S04–S13 use the full oversize model at its authored scale. CastOrigin is the
-- unposed safety origin from next_pet_model_data_a/b; clients read the posed socket.
local AtlasBodyRecipes = require(script.Parent.AtlasBodyRecipes)

local function native(barHeight, shadowWidth, shadowLength, groundLift, bodyRadius, origin, flying)
	return table.freeze({
		Scale = 1, BarHeight = barHeight, ShadowWidth = shadowWidth, ShadowLength = shadowLength,
		GroundLift = groundLift, BodyRadius = bodyRadius, CastOrigin = origin, Flying = flying,
	})
end

local profiles = {
	S01 = table.freeze({
		-- Kit-7 continuous skin, 7.14 studs long and 5.70 tall (28 Nov 2026).
		Scale = 1.70, BarHeight = 6.30, ShadowWidth = 3.60, ShadowLength = 6.00, GroundLift = 0.03,
		CastOrigin = Vector3.new(-1.247, 4.353, 0.510), BodyRadius = 4.35,
	}),
	S02 = table.freeze({
		-- Kit-7 continuous skin, 5.8-stud wingspan and 4.30 tall (28 Nov 2026).
		Scale = 1.36, BarHeight = 4.95, ShadowWidth = 2.49, ShadowLength = 1.96, GroundLift = 0,
		CastOrigin = Vector3.new(0, 2.262, -1.160), BodyRadius = 3.05, Flying = true,
	}),
	S03 = table.freeze({
		Scale = 2.85, BarHeight = 9.85, ShadowWidth = 4.96, ShadowLength = 6.23, GroundLift = 0.03,
		CastOrigin = Vector3.new(0, 8.835, -2.394), BodyRadius = 4.66,
	}),
	S04 = native(7.05, 2.95, 3.73, 0, 3.10, Vector3.new(1.63, 0.31, 1.48)),
	S05 = native(6.15, 3.30, 5.00, 0, 4.25, Vector3.new(0, 5.34, 2.59)),
	S06 = native(6.90, 3.20, 4.65, 0, 4.25, Vector3.new(0, 5.80, -1.06)),
	S07 = native(3.13, 5.28, 6.45, -0.065, 6.25, Vector3.new(2.81, 0.76, -2.37)),
	S08 = native(3.82, 4.60, 5.05, 0, 4.40, Vector3.new(1.37, 0.65, -2.25)),
	S09 = native(6.65, 3.05, 6.70, 0, 5.42, Vector3.new(0, 3.91, -3.38)),
	S10 = native(6.35, 3.81, 4.86, 0, 4.48, Vector3.new(0, 3.57, -1.05)),
	S11 = native(4.49, 4.75, 4.44, 0, 4.37, Vector3.new(0, 2.49, -2.55)),
	S12 = native(4.22, 5.40, 6.78, 0, 5.54, Vector3.new(0, 1.76, -2.69)),
	S13 = native(7.87, 3.20, 4.11, 0.04, 3.43, Vector3.new(0, 5.07, -2.60)),
}

-- The offline art recipe and live renderer share the same oversize measurements.
-- Proposal: shadows follow the central mass, with clearance above the tallest brick.
for species, recipe in AtlasBodyRecipes do
	if not profiles[species] then
		profiles[species] = native(
			recipe.height + 0.46,
			recipe.width * 0.82,
			recipe.length * 0.76,
			recipe.groundLift or 0,
			recipe.bodyRadius or Vector2.new(recipe.width, recipe.length).Magnitude * 0.5,
			recipe.castOrigin,
			recipe.flying
		)
	end
end

return table.freeze(profiles)
