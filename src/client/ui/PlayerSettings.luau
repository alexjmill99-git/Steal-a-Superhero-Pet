local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local Preferences = require(ReplicatedStorage.Shared.PlayerPreferences)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local c = K.colors

local rows = {
	{ "SettingMusic", "Music", "Play background music.", c.Pets },
	{ "SettingSoundEffects", "Sound effects", "Hear actions and rewards.", c.Worlds },
	{ "SettingCameraShake", "Camera shake", "Move the camera on impact.", c.Shop },
	{ "ReducedEffects", "Reduced effects", "Soften motion and flashes.", c.Teal },
	{ "EffectsQuality", "Effects quality", "Set the detail of visual effects.", c.Rewards },
}

local function nextValue(name, current)
	if name == "EffectsQuality" then
		local qualities = Preferences.Qualities
		local index = table.find(qualities, current) or 1
		return qualities[index % #qualities + 1]
	end
	return not current
end

return function(p)
	local values, setValues = React.useState(Settings.Snapshot)
	local message, setMessage = React.useState("")
	local mounted = React.useRef(true)
	local pending = React.useRef(false)
	local codeBox = React.useRef(nil)
	React.useEffect(function()
		mounted.current = true
		Settings.Start()
		local connection = Settings.Changed:Connect(function()
			setValues(Settings.Snapshot())
		end)
		setValues(Settings.Snapshot())
		return function()
			connection:Disconnect()
			mounted.current = false
		end
	end, {})

	local function update(name)
		if pending.current then
			return
		end
		if not Roles.Snapshot().ready then
			setMessage("Your settings are loading.")
			return
		end
		local player = Players.LocalPlayer
		local previous = Settings.Get(name)
		local value = nextValue(name, previous)
		pending.current = true
		setMessage("")
		player:SetAttribute(name, value)
		task.spawn(function()
			local saved, result = Roles.Request("SetPreference", nil, nil, nil, { preference = name, value = value })
			if saved then
				if name == "EffectsQuality" then
					Sound.Play("UISlider")
				else
					Sound.Play("UIToggle", { pitch = if value then 1 else 0.85 })
				end
			else
				local official = result.snapshot and result.snapshot.preferences
				player:SetAttribute(name, if official then official[name] else previous)
				if mounted.current then
					setMessage(result.message or "Couldn’t save your settings.")
				end
			end
			pending.current = false
		end)
	end

	local w = math.min(540, p.width - 26)
	local h = math.min(520, p.height - (if p.compact then 54 else 32))
	local header = if p.compact then 46 else math.floor(h * 0.137)
	local rowH = if p.compact then 61 else 65
	local rowW = w - 34
	local controlW = if w < 405 then 80 else 108
	local labelW = rowW - controlW - 32
	local align = { TextXAlignment = Enum.TextXAlignment.Left }
	local children = {}
	for index, row in rows do
		local name, title, detail, color = table.unpack(row)
		local value = values[name]
		local caption = if name == "EffectsQuality" then value elseif value then "On" else "Off"
		local buttonColor = if name == "EffectsQuality" then c.Worlds elseif value then c.Upgrades else c.Health
		if name == "ReducedEffects" and values.ReducedMotionEnabled then
			detail = "Device motion reduction is active."
		end
		children[name] = M.tile(3, 3 + (index - 1) * rowH, rowW, rowH - 7, color:Lerp(K.ink, 0.13), {
			Title = K.label(title, 11, 4, labelW, 25, if w < 405 then 17 else 21, align),
			Detail = K.label(detail, 11, 27, labelW, rowH - 37, if w < 405 then 12 else 14, {
				TextXAlignment = Enum.TextXAlignment.Left,
				TextWrapped = true,
				TextColor3 = c.Sand,
			}),
			Control = M.button(caption, rowW - controlW - 9, (rowH - 7 - 44) / 2, controlW, 44, buttonColor, function()
				update(name)
			end, 18, { order = index, silent = true }),
		})
	end
	local function redeem()
		if pending.current or not codeBox.current then return end
		local value = codeBox.current.Text
		if not value:find("%S") then
			setMessage("Enter a creator code first.")
			return
		end
		pending.current = true
		setMessage("Checking code…")
		task.spawn(function()
			local saved, result = Roles.Request("RedeemCreator", nil, nil, nil, { value = value })
			pending.current = false
			if mounted.current then
				if saved and codeBox.current then codeBox.current.Text = "" end
				setMessage(result.message or "Try again in a moment.")
			end
		end)
	end
	children.Creator = M.tile(3, 3 + #rows * rowH, rowW, rowH - 7, c.Teal:Lerp(K.ink, 0.13), {
		Code = React.createElement("TextBox", {
			ref = codeBox, Text = "", PlaceholderText = "Creator code",
			ClearTextOnFocus = false, Font = Enum.Font.GothamBold, TextSize = 16,
			TextColor3 = Color3.new(1, 1, 1), PlaceholderColor3 = c.Sand,
			BackgroundColor3 = K.ink, BorderSizePixel = 0, ClipsDescendants = true,
			Position = UDim2.fromOffset(9, (rowH - 51) / 2), Size = UDim2.fromOffset(labelW, 44),
			[React.Event.FocusLost] = function(_, enter) if enter then redeem() end end,
		}, { Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 7) }) }),
		Redeem = M.button("Redeem", rowW - controlW - 9, (rowH - 51) / 2, controlW, 44,
			c.Upgrades, redeem, 16, { order = #rows + 1 }),
	})
	local canvas = (#rows + 1) * rowH + 4
	if RunService:IsStudio() then
		children.Fixtures = M.button("HUD review", 3, canvas + 4, rowW, 42, c.Deep, function()
			p.open("HUD review")
		end, 15, { order = #rows + 2 })
		canvas += 50
	end
	local statusH = if message == "" then 0 else 28
	return M.shell(p, "Settings", w, h, {
		Rows = M.scroll(12, header + 8, w - 24, h - header - 17 - statusH, canvas, children),
		Status = if statusH > 0 then K.label(message, 12, h - statusH - 4, w - 24, statusH, 14) else nil,
	}, p.back, "Settings")
end
