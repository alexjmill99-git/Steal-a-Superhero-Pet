--!strict
-- Baked Niagara art for portal travel. Unreal Engine 5.8.4, /Game/FeedbackVFX/PortalTravel/<Take>/NS_*.
-- Source, settings and packing: tools/niagara/portal_travel. All art is grey and takes the
-- destination's colour. Swirl, Streaks and Iris repeat with every doubling of their radius, so growing
-- one from 1x to 2x loops without a seam.
return {
	take = "Take02",
	Swirl = "rbxassetid://116306215313561",
	Streaks = "rbxassetid://127011254462274",
	Core = "rbxassetid://74821740313478",
	Rim = "rbxassetid://133207262572175", -- lit lip at radius 0.72 of the half width
	Iris = "rbxassetid://134938152172368", -- the same wall with a doorway of radius 0.2
	Inrush = { id = "rbxassetid://81072762864527", frames = 16, length = 0.4 },
	Landing = { id = "rbxassetid://86530401572589", frames = 16, length = 0.55 },
	EDGE = 0.92, -- opaque radius of Swirl and Iris
	DOOR = 0.2,
	LIP = 0.72,
	CELL = 256,
}
