-- BodyPlanProfiles: motion profiles for skinned batch pets, one child ModuleScript per species
-- (<ID>.luau, `return { ... }`), written by tools/pet_forge/batch/make_profiles.py from the batch settings
-- files. Do not edit rows by hand; edit tools/pet_forge/batch/settings/<ID>.json and regenerate.
-- One module per species keeps each Source under Studio's 200,000-character limit.
local profiles = {}
for _, child in script:GetChildren() do
	if child:IsA("ModuleScript") then
		profiles[child.Name] = require(child)
	end
end
return profiles
