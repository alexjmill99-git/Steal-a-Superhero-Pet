-- Tutorial guidance textures (tools/bake_tutorial_art.py, uploaded by tools/upload_tutorial_art.js;
-- receipts in world/art/Tutorial/receipts.json).
return table.freeze({
	-- Beam tile: image-up points toward Attachment0 (the target). Dark feathered strip + one chevron.
	RouteChevron = "rbxassetid://111240855806119",
	-- Block arrow pointing image-down.
	TargetArrow = "rbxassetid://87188351452743",
	ObjectiveCheck = "rbxassetid://137822371808881",
	-- Black outside an inscribed circle, clear inside; 9-sliced into the spotlight's corner fillets.
	SpotlightHole = "rbxassetid://78641443531227",
	Yellow = Color3.fromHex("FFD42A"),
	PaleYellow = Color3.fromHex("FFE98A"),
})
