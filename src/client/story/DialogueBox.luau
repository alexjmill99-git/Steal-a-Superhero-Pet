--!nonstrict
-- Character dialogue in the lower third, with a name tab and a live portrait. Reusable: one box can
-- speak any number of lines for any speaker.
--
--   local box = Dialogue.new({ name = "Rook", portrait = Guide.Portrait })
--   box:Say("There you are!", { face = "Open", clip = "Talk" })   yields; "tap", "auto" or "closed"
--   box:Close()                                                    slides away and cleans up
--
-- A line types out at reading pace, with a breath at each comma and full stop. The first tap, click or
-- button finishes it and the second moves on. A finished line moves on by itself after AUTO seconds,
-- and options.typed is called the moment its last letter lands. `portrait` receives the ViewportFrame and returns an actor with
-- Express, Speak, Play and Destroy; leave it out for a box without a picture.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)

local Dialogue = {}
Dialogue.__index = Dialogue

local AUTO = 2.4
local LETTER, COMMA, STOP = 1 / 27, 0.14, 0.32 -- seconds
local ACTION = "StoryDialogueNext"
local PRIORITY = 6000 -- above the Director's input hold
local INK = Color3.fromHex("101529")
local RED, SAND = Color3.fromHex("DE3430"), Color3.fromHex("FFF6E2")
local FONT = Enum.Font.FredokaOne

local function make(class, props, parent)
	local item = Instance.new(class)
	for key, value in props do
		item[key] = value
	end
	item.Parent = parent
	return item
end

local function outline(parent, thickness, border)
	return make("UIStroke", {
		Color = INK,
		Thickness = thickness,
		LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = if border then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

local function hintText()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		return "Tap  ›"
	elseif input == Enum.PreferredInput.Gamepad then
		local label = UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA)
		return (if label == "ButtonCross" or label == "Cross" then "X" else "A") .. "  ›"
	end
	return "Click  ›"
end

function Dialogue.new(options)
	options = options or {}
	local self = setmetatable({ connections = {}, speaker = options.name or "" }, Dialogue)
	local gui = make("ScreenGui", {
		Name = "StoryDialogue",
		DisplayOrder = 6001,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ResetOnSpawn = false,
	})
	self.gui = gui

	-- The whole screen advances the line. Modal releases a locked mouse for the click.
	local catcher = make("TextButton", {
		Name = "Next",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		Selectable = false,
	}, gui)

	local group = make("CanvasGroup", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
	}, gui)
	local panel = make("Frame", { Name = "Panel", BackgroundColor3 = SAND, BorderSizePixel = 0 }, group)
	local panelCorner = make("UICorner", {}, panel)
	local panelStroke = outline(panel, 4, true)
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(246, 226, 196)),
	}, panel)

	local text = make("TextLabel", {
		Name = "Line",
		BackgroundTransparency = 1,
		Font = FONT,
		TextColor3 = INK,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
		ZIndex = 3,
	}, group)

	local tab =
		make("Frame", { Name = "Name", BackgroundColor3 = RED, BorderSizePixel = 0, Rotation = -2, ZIndex = 5 }, group)
	local tabCorner = make("UICorner", {}, tab)
	local tabStroke = outline(tab, 3, true)
	local tabText = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = FONT,
		TextColor3 = Color3.new(1, 1, 1),
		Text = self.speaker,
		ZIndex = 6,
	}, tab)
	local tabTextStroke = outline(tabText, 2)

	local hint = make("Frame", {
		Name = "Hint",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundColor3 = Color3.fromHex("55D578"),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
	}, group)
	local hintCorner = make("UICorner", {}, hint)
	local hintStroke = outline(hint, 3, true)
	local hintLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = FONT,
		TextColor3 = Color3.new(1, 1, 1),
		Text = hintText(),
		ZIndex = 6,
	}, hint)
	local hintTextStroke = outline(hintLabel, 2)

	local card, cardCorner, cardStroke, picture
	if options.portrait then
		card = make(
			"Frame",
			{ Name = "Portrait", BackgroundColor3 = Color3.fromHex("FFB347"), BorderSizePixel = 0, ZIndex = 4 },
			group
		)
		cardCorner = make("UICorner", {}, card)
		cardStroke = outline(card, 4, true)
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 236, 178), Color3.fromRGB(255, 146, 92)),
		}, card)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		picture = make("ViewportFrame", {
			Name = "Live",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 5,
		}, card)
		make("UICorner", { CornerRadius = UDim.new(0.16, 0) }, picture)
		-- A portrait that cannot load leaves an empty card; the words still play.
		local ok, actor = pcall(options.portrait, picture)
		if ok then
			self.actor = actor
		else
			warn("[Dialogue] portrait: " .. tostring(actor))
		end
	end
	self.group, self.text, self.hint = group, text, hint

	local function layout()
		local size = gui.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local s = math.clamp(math.min(size.X / 1280, size.Y / 720), 0.62, 1.7)
		local width = math.min(size.X - 24, 900 * s)
		local face = if card then math.min(176 * s, width * 0.3) else 0
		local pad, lift = 22 * s, 26 * s
		local left = if card then face + pad * 1.5 else pad * 1.2
		local textSize = math.round(math.max(34 * s, 19))
		local textWidth = width - left - pad
		local body = 128 * s
		if text.Text ~= "" then
			local params = Instance.new("GetTextBoundsParams")
			params.Text, params.Font, params.Size, params.Width = text.Text, Font.fromEnum(FONT), textSize, textWidth
			local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
			-- Room for the lines, the name tab above them and the hint below.
			body = math.max(body, (if ok then bounds.Y else textSize * 3) + 58 * s)
		end
		local height = math.max(body, face - lift)
		local margin = 8 * s -- keeps strokes and the pop inside the canvas
		group.Size = UDim2.fromOffset(width + margin * 2, height + lift + margin * 2)
		self.rest = UDim2.new(0.5, 0, 1, -math.round(18 * s))
		if not self.moving then
			group.Position = self.rest
		end
		panel.Position = UDim2.fromOffset(margin, margin + lift)
		panel.Size = UDim2.fromOffset(width, height)
		panelCorner.CornerRadius = UDim.new(0, 24 * s)
		panelStroke.Thickness = math.max(2.5, 4 * s)
		text.Position = UDim2.fromOffset(margin + left, margin + lift + 14 * s)
		text.Size = UDim2.fromOffset(textWidth, height - 30 * s)
		text.TextSize = textSize
		if card then
			card.Size = UDim2.fromOffset(face, face)
			card.Position = UDim2.fromOffset(margin + pad * 0.6, margin + lift + height - face - 12 * s)
			cardCorner.CornerRadius = UDim.new(0.16, 0)
			cardStroke.Thickness = math.max(2.5, 4 * s)
		end
		tabText.TextSize = math.round(math.max(26 * s, 16))
		tab.Size = UDim2.fromOffset(math.max(96 * s, #self.speaker * 17 * s + 40 * s), 40 * s)
		tab.Position = UDim2.fromOffset(margin + left - 6 * s, margin + lift - 24 * s)
		tabCorner.CornerRadius = UDim.new(0.34, 0)
		tabStroke.Thickness, tabTextStroke.Thickness = math.max(2, 3 * s), math.max(1.2, 2 * s)
		hint.Size = UDim2.fromOffset(math.max(98 * s, 70), math.max(34 * s, 24))
		self.hintRest = UDim2.fromOffset(margin + width - 14 * s, margin + lift + height + 4 * s)
		hint.Position = self.hintRest
		hintCorner.CornerRadius = UDim.new(0.5, 0)
		hintLabel.TextSize = math.round(math.max(20 * s, 14))
		hintStroke.Thickness, hintTextStroke.Thickness = math.max(2, 3 * s), math.max(1.2, 1.6 * s)
	end
	self.layout = layout
	table.insert(self.connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	table.insert(
		self.connections,
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			hintLabel.Text = hintText()
		end)
	)
	table.insert(
		self.connections,
		catcher.Activated:Connect(function()
			self:Next()
		end)
	)
	ContextActionService:BindActionAtPriority(ACTION, function(_, state)
		if state == Enum.UserInputState.Begin and not GuiService.MenuIsOpen then
			self:Next()
		end
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, Enum.KeyCode.ButtonA, Enum.KeyCode.Space, Enum.KeyCode.Return)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	layout()
	return self
end

function Dialogue:Next()
	if self.typing then
		self.typing = false
	elseif self.waiting then
		self.waiting = false
		self.reason = "tap"
	end
end

function Dialogue:_show()
	if self.shown then
		return
	end
	self.shown = true
	local group = self.group
	if Settings.Reduced() then
		group.Position = self.rest
		TweenService:Create(group, TweenInfo.new(0.15), { GroupTransparency = 0 }):Play()
		return
	end
	self.moving = true
	group.Position = self.rest + UDim2.fromOffset(0, 60)
	TweenService:Create(group, TweenInfo.new(0.16), { GroupTransparency = 0 }):Play()
	local slide = TweenService:Create(
		group,
		TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = self.rest }
	)
	slide.Completed:Once(function()
		self.moving = false
		group.Position = self.rest
	end)
	slide:Play()
end

-- When each letter appears, in seconds from the start of the line.
local function pace(line)
	local times, at = {}, 0
	for first, last in utf8.graphemes(line) do
		at += LETTER
		table.insert(times, at)
		local letter = line:sub(first, last)
		if last < #line and letter:match("^[.!?]$") then
			at += STOP
		elseif last < #line and letter:match("^[,;:]$") then
			at += COMMA
		end
	end
	return times
end

function Dialogue:Say(line, options)
	if self.closed then
		return "closed"
	end
	options = options or {}
	local text, hint, actor = self.text, self.hint, self.actor
	hint.Visible = false
	text.MaxVisibleGraphemes = 0
	text.Text = line
	self.layout()
	if self.closed then
		return "closed"
	end
	self:_show()
	Sound.Play("UIDialog")
	if actor then
		actor:Express(options.face or "Smile")
		actor:Play(options.clip or "Talk")
		actor:Speak(true)
	end
	local times, letters = pace(line), 0
	local started = os.clock()
	self.typing = true
	while self.typing and not self.closed and letters < #times do
		local elapsed = os.clock() - started
		while letters < #times and times[letters + 1] <= elapsed do
			letters += 1
		end
		text.MaxVisibleGraphemes = letters
		task.wait()
	end
	self.typing = false
	if self.closed then
		return "closed"
	end
	text.MaxVisibleGraphemes = -1
	self.waiting, self.reason = true, "auto"
	hint.Visible = true
	if actor then
		actor:Speak(false)
	end
	if options.typed then
		options.typed()
	end
	local finished, bounce = os.clock(), not Settings.Reduced()
	while self.waiting and not self.closed do
		local now = os.clock()
		if bounce then
			hint.Position = self.hintRest + UDim2.fromOffset(0, -math.abs(math.sin((now - finished) * 3.4)) * 5)
		end
		if now - finished >= (options.hold or AUTO) then
			break
		end
		task.wait()
	end
	self.waiting = false
	if self.closed then
		return "closed"
	end
	hint.Visible = false
	return self.reason
end

-- Removes the box at once; safe to call at any time and more than once.
function Dialogue:Destroy()
	if self.gone then
		return
	end
	self.gone, self.closed = true, true
	self.typing, self.waiting = false, false
	ContextActionService:UnbindAction(ACTION)
	for _, connection in self.connections do
		connection:Disconnect()
	end
	if self.actor then
		self.actor:Destroy()
	end
	self.gui:Destroy()
end

function Dialogue:Close()
	if self.closed then
		return
	end
	self.closed = true
	if self.shown then
		local goal = { GroupTransparency = 1 }
		if not Settings.Reduced() then
			goal.Position = self.group.Position + UDim2.fromOffset(0, 50)
		end
		TweenService:Create(self.group, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), goal)
			:Play()
		task.wait(0.17)
	end
	self:Destroy()
end

return Dialogue
