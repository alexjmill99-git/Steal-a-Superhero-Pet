--!strict
local Preferences = {}

Preferences.Defaults = table.freeze({
	SettingMusic = true,
	SettingSoundEffects = true,
	SettingCameraShake = true,
	ReducedEffects = false,
	EffectsQuality = "Auto",
} :: { [string]: any })
Preferences.Qualities = table.freeze({ "Auto", "Low", "Medium", "High" })

function Preferences.Valid(name: any, value: any): boolean
	if typeof(name) ~= "string" or Preferences.Defaults[name] == nil then
		return false
	end
	if name == "EffectsQuality" then
		return typeof(value) == "string" and table.find(Preferences.Qualities, value) ~= nil
	end
	return typeof(value) == "boolean"
end

function Preferences.Copy(saved: any): { [string]: any }
	local result = table.clone(Preferences.Defaults)
	if typeof(saved) == "table" then
		for name in Preferences.Defaults do
			if Preferences.Valid(name, saved[name]) then
				result[name] = saved[name]
			end
		end
	end
	return result
end

return table.freeze(Preferences)
