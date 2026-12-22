-- Daily awards, pen earnings, idle evolution hints and completed checkouts.
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local client = script.Parent.Parent
local Roles = require(client.controllers.PetRoleController)
local PetController = require(client.controllers.PetController)
local VfxPlayer = require(client.controllers.VfxPlayer)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Echowing = require(ReplicatedStorage.Shared.Pets.Echowing)
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local PackTextures = require(client.ui.PackTextures)
local Flights = require(script.Parent.Flights)
local Sound = require(script.Parent.Sound)
local Settings = require(script.Parent.Settings)
local Sheets = require(script.Parent.FeedbackVfxSheets)
local Toasts = require(script.Parent.Toasts)

local Activity = {}
local started = false
local lastPuff = -math.huge
local nextSlot = 1
local hinted = {}
local counts = { pen = 0, hints = 0, packs = 0, purchases = 0, rings = 0 }

local function penTick()
	local camera = workspace.CurrentCamera
	local view = Roles.Snapshot()
	if not camera or not view.ready or view.rate <= 0 or os.clock() - lastPuff < 1 then
		return
	end
	for step = 0, Echowing.PlaceCount - 1 do
		local slot = (nextSlot - 1 + step) % Echowing.PlaceCount + 1
		if view.places[tostring(slot)] then
			local pad = PetController.PenSlotCFrame(slot)
			if pad and (pad.Position - camera.CFrame.Position).Magnitude <= 32 then
				local played = VfxPlayer.Play("FB_Loot_PenTick", pad, { quality = Settings.Quality() })
				if played then
					counts.pen += 1
				end
				lastPuff = os.clock()
				nextSlot = slot % Echowing.PlaceCount + 1
				return
			end
		end
	end
end

local function idleHint()
	local view = Roles.Snapshot()
	local pet = view.primary and Starters.ById[view.primary]
	local row = pet and view.roster[view.primary]
	local zone = player:GetAttribute("BatCombatZone")
	if not row or not Tutorial.Done(view.tutorial or 0) or (zone and zone ~= "Practice")
		or player:GetAttribute("LessonOffer") or player:GetAttribute("LessonGuide")
		or player.PlayerGui:GetAttribute("ProgressGoalGuiding")
		or player:GetAttribute("BatTraining") or hinted[view.primary] == row.level then
		return
	end
	local hud = player.PlayerGui:FindFirstChild("ExpeditionHUD")
	local overlay = hud and hud:FindFirstChild("Overlay", true)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not overlay or overlay:FindFirstChildWhichIsA("GuiObject") or not humanoid or humanoid.Health <= 0
		or humanoid.MoveDirection.Magnitude > 0.1 then
		return
	end
	for _, move in Starters.Moves(view.primary) do
		if move.level > row.level then
			local remaining = move.level - row.level
			Toasts.Push("hint", move.name, {
				key = "nextPetMove", hold = 4, icon = "Pets",
				detail = ("%s unlocks this in %d level%s"):format(pet.Name, remaining, if remaining == 1 then "" else "s"),
			})
			hinted[view.primary] = row.level
			counts.hints += 1
			return
		end
	end
end

-- The native marketplace owns the background dim. A settled purchase uses the
-- 16-frame, straight-alpha ring from Niagara's NS_PickupPopGround (take 02).
local function completionRing()
	if Settings.Reduced() or Settings.ReduceFlashes() then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PurchaseCompletion"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 7
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	local ring = Instance.new("ImageLabel")
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.SizeConstraint = Enum.SizeConstraint.RelativeYY
	ring.Size = UDim2.fromScale(0.32, 0.32)
	ring.Image = Sheets.PickupPop.layers[1].id
	ring.ImageRectSize = Vector2.new(256, 256)
	ring.Parent = gui
	gui.Parent = player.PlayerGui
	counts.rings += 1
	local start = os.clock()
	repeat
		local cell = math.min(15, math.floor((os.clock() - start) * 40))
		ring.ImageRectOffset = Vector2.new((cell % 4) * 256, math.floor(cell / 4) * 256)
		RunService.RenderStepped:Wait()
	until os.clock() - start >= 0.4 or Settings.Reduced() or Settings.ReduceFlashes()
	gui:Destroy()
end

function Activity.Present(receipt)
	if receipt.kind == "ShardChange" then
		local labels = { Calendar = "Daily", FirstPacks = "First packs", Guardian = "Guardian",
			Region = "First clear", DailyWins = "3 wins", Recycle = "Recycle", Substitution = "Evolution" }
		local items = {}
		for key, value in receipt.changes do
			table.insert(items, ("%s %+d"):format(labels[key] or key, value))
		end
		table.sort(items)
		task.delay(if receipt.changes.FirstPacks then 3 else 0, function()
			-- A receipt can stay open for inspection. Let its owner dismiss it
			-- before showing the first-pack bonus over the collection.
			if receipt.changes.FirstPacks then
				while Roles.Snapshot().openReceipt do
					Roles.Changed:Wait()
				end
				local wallet = Roles.Snapshot().evolution
				if wallet and wallet.balance ~= receipt.balance then
					return
				end
			end
			Toasts.Push("info", receipt.balance .. " shards", { key = receipt.id, hold = 4, detail = table.concat(items, " · "), icon = "Power" })
		end)
	elseif receipt.kind == "PurchaseGranted" then
		counts.purchases += 1
		Sound.Play(if string.sub(receipt.id, 1, 10) == "gift-sent:" then "UIGiftSent" else "UIPurchase")
		Toasts.Push("milestone", receipt.text, {
			code = "PurchaseGranted", key = receipt.id, icon = "Rewards", hold = 3.6, sound = false,
			detail = "Thank you for supporting the game!",
		})
		completionRing()
	elseif receipt.kind == "HubPacksGranted" and receipt.count > 0 then
		local image, offset, rect = PackTextures.wrapper(receipt.tier)
		Flights.ToControl(nil, "Pets", {
			count = receipt.count,
			image = image,
			offset = offset,
			rect = rect,
			total = receipt.count,
			label = function(n)
				return if n == 1 then "+1 PACK!" else ("+%d PACKS!"):format(n)
			end,
		})
		counts.packs += receipt.count
	end
end

function Activity.Start()
	if started then
		return
	end
	started = true
	ProximityPromptService.PromptShown:Connect(function(prompt)
		local source = prompt.Parent
		if source and source:IsA("Attachment") then
			Sound.Play("UIPrompt", { origin = source.WorldPosition })
		elseif source and source:IsA("PVInstance") then
			Sound.Play("UIPrompt", { origin = source:GetPivot().Position })
		end
	end)
	local previous = player:GetAttribute("BatCash")
	player:GetAttributeChangedSignal("BatCash"):Connect(function()
		local now = player:GetAttribute("BatCash")
		if previous and now and now > previous then
			penTick()
		end
		previous = now
	end)
	task.spawn(function()
		while player.Parent do
			task.wait(5)
			idleHint()
		end
	end)
end

function Activity.DebugState()
	return table.clone(counts)
end

return Activity
