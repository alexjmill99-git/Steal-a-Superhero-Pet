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
	L05 = native(6.80, 8.12, 2.66, 0, 5.25, Vector3.new(0, 4.17, -2.19), true), -- DuskfangRig 9.9 x 5.9 x 3.5: nameplate clears the ear tips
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
	S05 = native(5.91, 2.76, 4.25, 0, 3.30, Vector3.new(0, 4.791, 1.096)), -- MistcloakRig 3.37 x 5.31 x 5.60 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S06 = native(5.56, 2.40, 3.95, 0, 3.00, Vector3.new(0, 3.849, -1.847)), -- FennechoRig 2.93 x 4.96 x 5.20 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S07 = native(3.13, 5.28, 6.45, -0.065, 6.25, Vector3.new(2.81, 0.76, -2.37)),
	S08 = native(5.09, 3.74, 4.90, 0, 4.10, Vector3.new(1.423, 0.08, -2.252)), -- RivetclawRig 4.56 x 4.49 x 6.45 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S09 = native(6.73, 2.90, 5.98, 0, 4.66, Vector3.new(0, 4.036, -3.524)), -- FrostveilRig 3.53 x 6.13 x 7.87 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S10 = native(5.80, 4.52, 4.17, 0, 4.69, Vector3.new(0, 5.195, 0.148)), -- VoltquillRig 5.52 x 5.20 x 5.49 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S11 = native(4.49, 4.75, 4.44, 0, 4.37, Vector3.new(0, 2.49, -2.55)),
	S12 = native(5.39, 5.29, 6.20, 0, 5.52, Vector3.new(0, 1.7, -3.099)), -- ShellslingRig 6.45 x 4.79 x 8.16 studs (30 Nov): Label socket, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
	S13 = native(7.87, 3.20, 4.11, 0.04, 3.43, Vector3.new(0, 5.07, -2.60)),
	S33 = native(7.70, 4.88, 5.85, 0, 4.44, Vector3.new(0, 3.512, -3.34)), -- CairnshellRig 5.95 x 6.31 x 7.70 studs (1 Dec): owner nameplate 7.7 clears the cairn top and aura rings, shadow 0.82w x 0.76l, corner radius, CastOrigin socket
}

if game:GetService("ReplicatedStorage"):FindFirstChild("WrathjawRig") then
	profiles.S49 = native(6.2200, 5.1398, 6.0010, 0, 5.0407, Vector3.new(0, 2.9230, -4.4130))
end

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

-- L11 Icewire (rebuilt skin, b06-1210 S6): the crescent crown loops reach the Atlas height (5.2) and the flying
-- hover lifts them another ~1.2, so the default BarHeight 5.66 cut through the loops in Play; 6.6 still touched them
-- hovering (fix 10 Dec); 7.0 clears hovering and grounded with the bar about one head above the crown.
do
	local p = table.clone(profiles.L11)
	p.BarHeight = 7.0
	profiles.L11 = table.freeze(p)
end

-- L13 Silverglass (rebuilt skin, b06-1210 S6, 11 Dec): the owl stands 6.2 tall and flies low with the head up, so the
-- default BarHeight 6.66 cut through the crown while it flew in Play; 7.3 clears it flying and grounded.
do
	local p = table.clone(profiles.L13)
	p.BarHeight = 7.3
	profiles.L13 = table.freeze(p)
end

-- L08 Dawnpyre (redo skin, b06-1210 S6, 11 Dec): the gold comb reaches the Atlas height (7.6) and the flutter-flight
-- hover lifts it about 0.9, so the default BarHeight 8.06 cut through the comb in the casts (castsa 6.1 s, 8.1 s);
-- 9.4 clears it hovering and grounded (tested on the Client via PetNameplate StudsOffsetWorldSpace 6.8).
do
	local p = table.clone(profiles.L08)
	p.BarHeight = 9.4
	profiles.L08 = table.freeze(p)
end

return table.freeze(profiles)
