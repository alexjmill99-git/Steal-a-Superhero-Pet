--!strict

-- Settings hooks (build/phases/15a §9). Reads LocalPlayer attributes; the Settings panel is
-- outside this phase and Studio sets the attributes directly. EffectsQuality and ReducedEffects
-- are the names PetCard and EnemyCastFx already read.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Settings = {}

local DEFAULTS: { [string]: any } = {
	SettingMusic = true,
	SettingSoundEffects = true,
	SettingCameraShake = true,
	SettingOthersCosmetics = true,
	EffectsQuality = "Auto", -- "Low" | "Medium" | "High" | "Auto"
	ReducedEffects = false,
	ReduceFlashes = false, -- unset follows the OS reduced-motion flag; read it through Settings.ReduceFlashes()
}
local QUALITY = { Low = 1, Medium = 2, High = 3, Auto = 3 }

local changed = Instance.new("BindableEvent")
-- Fires (name: string) when a setting attribute or the OS reduced-motion preference changes.
Settings.Changed = changed.Event

local started = false

local function reducedMotion(): boolean
	local ok, value = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and value == true
end

-- Attribute value, or its default when unset or the wrong type.
function Settings.Get(name: string): any
	local default = DEFAULTS[name]
	local player = Players.LocalPlayer
	local value = player and player:GetAttribute(name)
	if value == nil or (default ~= nil and typeof(value) ~= typeof(default)) then
		return default
	end
	return value
end

function Settings.Reduced(): boolean
	return Settings.Get("ReducedEffects") == true or reducedMotion()
end

-- Reduce flashes (pet ability overhaul): impact frames and exposure changes become a mild vignette
-- pulse and camera shake halves. An explicit ReduceFlashes attribute wins; unset, it follows the
-- OS reduced-motion flag. ReducedEffects keeps its meaning.
function Settings.ReduceFlashes(): boolean
	local player = Players.LocalPlayer
	local value = player and player:GetAttribute("ReduceFlashes")
	if typeof(value) == "boolean" then
		return value
	end
	return reducedMotion()
end

-- VfxPlayer quality: 1 (silhouette and terminal layers), 2 (half counts), 3 (full).
function Settings.Quality(): number
	if Settings.Reduced() then
		return 1
	end
	return QUALITY[Settings.Get("EffectsQuality")] or 3
end

function Settings.Snapshot(): { [string]: any }
	local result = {}
	for name in DEFAULTS do
		result[name] = Settings.Get(name)
	end
	result.ReducedMotionEnabled = reducedMotion()
	result.ReduceFlashes = Settings.ReduceFlashes()
	result.Quality = Settings.Quality()
	return result
end

function Settings.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	player.AttributeChanged:Connect(function(name)
		if DEFAULTS[name] ~= nil then
			changed:Fire(name)
		end
	end)
	pcall(function()
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			changed:Fire("ReducedMotionEnabled")
		end)
	end)
end

return Settings
