--!strict

-- Durable preferences replicate as player attributes. Device accessibility also applies locally.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Preferences = require(game:GetService("ReplicatedStorage").Shared.PlayerPreferences)

local Settings = {}

local DEFAULTS: { [string]: any } = table.clone(Preferences.Defaults)
DEFAULTS.SettingOthersCosmetics = true
DEFAULTS.ReduceFlashes = false -- unset follows the OS preference in Settings.ReduceFlashes()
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
	local player = Players.LocalPlayer
	if started or not player then
		return
	end
	started = true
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
