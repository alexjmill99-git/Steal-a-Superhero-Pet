local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local F = require(script.Parent.HudFixtures)
local PaidShop = require(script.Parent.PaidShop)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local Team = require(game.ReplicatedStorage.Shared.Pets.Team)
local Products = require(game.ReplicatedStorage.Shared.Products)
local DailyRewards = require(game.ReplicatedStorage.Shared.DailyRewards)
local WorldBossPortrait = require(script.Parent.WorldBossPortrait)
local GearCards = require(script.Parent.GearCards)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Art = require(game.ReplicatedStorage.Shared.CosmeticArt)
local Motion = require(script.Parent.UiMotion)
local e, c = React.createElement, K.colors
local MUTED = Color3.fromHex("6B7A8C") -- quoted price the wallet cannot cover yet (still pressable for the shortfall)
local colors = { c.Upgrades, c.Worlds, c.Pets, c.Shop }
local function WorldPane(p)
	local face = React.useRef(nil)
	React.useEffect(function()
		local plate = face.current
		if Motion.reduced() then
			plate.BackgroundColor3 = p.color
			return
		end
		local tween = game:GetService("TweenService"):Create(plate, TweenInfo.new(0.3), { BackgroundColor3 = p.color })
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { p.color })
	local initial = React.useRef(p.color)
	local children = table.clone(p.content)
	children.Round = K.corner(8)
	children.Edge = K.stroke(K.ink, 2)
	return K.frame(p.x, p.y, p.w, p.h, children, {
		ref = face,
		BackgroundColor3 = initial.current,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
end

local function RewardsSpark()
	local phase, setPhase = React.useBinding(0)
	React.useEffect(function()
		if Motion.reduced() then
			setPhase(1)
			return
		end
		local start = os.clock()
		local conn
		conn = game:GetService("RunService").RenderStepped:Connect(function()
			local t = math.min(1, (os.clock() - start) / 0.42)
			setPhase(t)
			if t >= 1 then
				conn:Disconnect()
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, {})
	return e("TextLabel", {
		Text = "✦",
		Font = Enum.Font.GothamBlack,
		TextSize = 42,
		TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromOffset(52, 52),
		BackgroundTransparency = 1,
		TextTransparency = phase,
		ZIndex = 9,
		Rotation = phase:map(function(t)
			return t * 75
		end),
	}, { Scale = e("UIScale", { Scale = phase:map(function(t)
		return 0.2 + t * 1.3
	end) }) })
end

-- I29 / I30 (A 06:47.6–06:50.0): the reward on offer sits on soft rays and coin-flips every
-- couple of seconds, so the thing you can claim is the thing that moves.
local function RewardArt(props)
	local turn, setTurn = React.useState(0)
	React.useEffect(function()
		if not props.live or Motion.reduced() then
			return nil
		end
		local alive = true
		task.spawn(function()
			task.wait(0.6)
			while alive do
				setTurn(function(n)
					return n + 1
				end)
				task.wait(2.4)
			end
		end)
		return function()
			alive = false
		end
	end, { props.live })
	local w, h = props.w, props.h
	local rays = {}
	if props.live then
		for i = 1, 6 do
			rays["Ray" .. i] = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(math.max(w, h) * 1.3, math.max(4, w * 0.08)),
				Rotation = (i - 1) * 30,
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.45,
				BorderSizePixel = 0,
				ZIndex = 3,
			}, {
				Taper = e("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
		end
	end
	local art
	if props.pack then
		local px, py, pw, ph = Motion.packRect(0, 0, w, h)
		art = e(Motion.CoinSpin, {
			x = px,
			y = py,
			w = pw,
			h = ph,
			spin = if turn > 0 then turn else nil,
			turn = 0.35,
			zIndex = 4,
		}, { Wrapper = e(Motion.PackArt, { pack = props.pack, zIndex = 4 }) })
	else
		local side = math.min(w, h)
		art = e(Motion.CoinSpin, {
			x = (w - side) / 2,
			y = (h - side) / 2,
			w = side,
			h = side,
			spin = if turn > 0 then turn else nil,
			turn = 0.35,
			zIndex = 4,
		}, { Icon = K.icon(props.icon or "Rewards", 0, 0, side, side, { Size = UDim2.fromScale(1, 1) }) })
	end
	return K.frame(props.x, props.y, w, h, { Rays = e(React.Fragment, nil, rays), Art = art }, { ZIndex = 3 })
end
local shopRoutes = {
	Shop = true, Wallet = true, ["Luck odds"] = true, ["Starter cache"] = true, ["2× Power"] = true, ["2× Cash"] = true,
	["Gift Power"] = true, ["Gift Cash"] = true, ["+15K Power"] = true, ["+60K Power"] = true, ["+250K Power"] = true,
}
local D = {
	routes = {
		Trails = true,
		Auras = true,
		Potions = true,
		Shop = true,
		["Starter cache"] = true,
		Upgrades = true,
		["Welcome back"] = true,
		Worlds = true,
		Rewards = true,
		Rebirth = true,
		["Rebirth progress"] = true,
		Wallet = true,
	},
}
-- Rendered card art (Unreal capture of the item's Niagara effect on the figure; Shared.CosmeticArt).
local function cardArt(id, x, y, w, h)
	return e("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Image = Art.Card[id] or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
	})
end

-- One claim flow per Free Rewards section: run the Roblox prompt step, then ask the server.
local function useClaim(claimed, action, prompt)
	local busy, setBusy = React.useState(false)
	local hint, setHint = React.useState("")
	local function submit()
		if busy or claimed then return end
		setBusy(true)
		task.spawn(function()
			local blocked = prompt()
			if blocked then
				setHint(blocked)
				return setBusy(false)
			end
			local ok, result = Roles.Request(action)
			setHint(if ok then "" else result.message or "Please try again.")
			setBusy(false)
		end)
	end
	return busy, hint, submit
end

local function joinGroup()
	local GroupService = game:GetService("GroupService")
	local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, DailyRewards.GroupId)
	if not ok then return "Join unavailable. Try again later." end
	if status == Enum.GroupMembershipStatus.JoinRequestPending then
		return "Request pending. Claim after approval."
	end
	if status ~= Enum.GroupMembershipStatus.Joined and status ~= Enum.GroupMembershipStatus.AlreadyMember then
		return "Join our group to claim your pack."
	end
	return nil
end

-- Roblox does not report the opt-in result, so the reward follows the prompt closing
-- (or an account that can no longer be prompted because it already opted in).
local function enableNotifications()
	local Notify = game:GetService("ExperienceNotificationService")
	local okCan, can = pcall(Notify.CanPromptOptInAsync, Notify)
	if not okCan then return "Notifications unavailable. Try again later." end
	if not can then return nil end
	local closed = false
	local conn = Notify.OptInPromptClosed:Connect(function()
		closed = true
	end)
	local okPrompt = pcall(Notify.PromptOptIn, Notify)
	local deadline = os.clock() + 90
	while okPrompt and not closed and os.clock() < deadline do
		task.wait(0.2)
	end
	conn:Disconnect()
	if not okPrompt then return "Notifications unavailable. Try again later." end
	return nil
end

-- Reference Free Rewards (Steal a Superpower!): numbered task lines on the left, the reward in
-- the middle, one Claim per section on the right. Drawn as our textured plate tiles, like the
-- Daily rewards calendar: the reward sits on rays and flips, a ready Claim pulses, and a claim
-- flashes the tile and settles it into the dimmed "claimed" plate with a check.
local CLAIMED_TINT = 0.68
local function RewardSection(p)
	local w, h = p.w, p.h
	local narrow = w < 520
	local text = if narrow then 17 else 22
	local claimW = math.clamp(w * 0.21, 100, 164)
	local prizeW = math.clamp(w * 0.27, 120, 210)
	local body = h - 30 -- the status strip runs along the bottom
	local prizeX = w - claimW - prizeW - 24
	local leftW = prizeX - 18
	local ready = p.live and not p.busy and not p.claimed
	local children = {
		Receipt = e(K.RowFlash, { value = if p.claimed then 1 else 0, color = c.Upgrades, sparks = true }),
		Check = if p.claimed then K.label("✓", w - 30, 2, 25, 24, 20, { TextColor3 = c.Upgrades, ZIndex = 9 }) else nil,
	}
	local rowH = math.min(if narrow then 38 else 46, (body - 16) / #p.lines)
	local top = (body - rowH * #p.lines) / 2
	for i, line in p.lines do
		local y = top + (i - 1) * rowH
		local badge = rowH - 10
		children["Badge" .. i] = K.frame(12, y + 5, badge, badge, {
			Face = K.plate(line.color, math.floor(badge / 2), false),
			Glyph = K.label(line.badge, 0, 0, badge, badge, math.floor(badge * 0.58), { ZIndex = 6 }),
		}, { ZIndex = 4 })
		children["Line" .. i] = K.label(line.text, 22 + badge, y, leftW - badge - 10, rowH, text, {
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end
	local prizeH = body - 14
	local artH = prizeH * 0.66
	children.Prize = M.tile(prizeX, 9, prizeW, prizeH, if p.claimed then c.Deep:Lerp(K.ink, 0.4) else c.Cash:Lerp(K.ink, 0.42), {
		Art = e(RewardArt, { x = 4, y = 3, w = prizeW - 8, h = artH, pack = p.pack, live = not p.claimed }),
		Name = K.label("+1 " .. p.packName, 6, artH + 2, prizeW - 12, prizeH - artH - 6, if narrow then 14 else 17,
			{ TextWrapped = true, TextScaled = true, TextColor3 = c.Sand }),
	})
	local claimLabel = if p.claimed then "Claimed" elseif p.busy then "…" else "Claim"
	local claimY = (body - 54) / 2 + 4
	children.Claim = M.button(claimLabel, w - claimW - 12, claimY, claimW, 54, c.Upgrades,
		if ready then p.onClaim else nil, if narrow then 20 else 24)
	children.Ready = if ready then K.frame(w - claimW - 12, claimY, claimW, 54, { Arrow = e(K.FreeArrow, { radius = 8 }) }, { ZIndex = 8 }) else nil
	children.Status = K.label(p.status, 12, h - 30, w - 24, 24, if narrow then 13 else 15, {
		TextWrapped = true,
		TextColor3 = if p.claimed then c.Upgrades else c.Sand,
	})
	return e(Motion.Pop, { x = p.x, y = p.y, w = w, h = h, index = p.index, hoverScale = 1.01, still = true }, {
		Tile = M.tile(0, 0, w, h, if p.claimed then c.Upgrades:Lerp(K.ink, CLAIMED_TINT) else c.Deep, children),
	})
end

local function freeRewards(p)
	local groupBusy, groupHint, claimGroup = useClaim(p.groupClaimed, "ClaimGroupGift", joinGroup)
	local notifyBusy, notifyHint, claimNotify = useClaim(p.notifyClaimed, "ClaimNotifyGift", enableNotifications)
	local w = p.w - 10
	local gap = 8
	local groupH = math.max(148, math.floor((p.h - gap * 3) * 0.54))
	local notifyH = math.max(122, p.h - gap * 3 - groupH)
	return M.scroll(p.x, p.y, p.w, p.h, groupH + notifyH + gap * 3, {
		Group = e(RewardSection, {
			x = 3, y = gap, w = w, h = groupH, index = 3, live = p.live,
			lines = {
				{ badge = "1", color = c.Rewards, text = "Like the game! 👍" },
				{ badge = "2", color = c.Worlds, text = "Join our group!" },
			},
			pack = DailyRewards.GroupPack, packName = DailyRewards.PackNames[DailyRewards.GroupPack],
			claimed = p.groupClaimed, busy = groupBusy, onClaim = claimGroup,
			status = if p.groupClaimed then "Claimed! Find your pack in Packs."
				elseif groupBusy then "Checking membership…"
				elseif groupHint ~= "" then groupHint else "Like the game, then join our group to claim.",
		}),
		Notify = e(RewardSection, {
			x = 3, y = gap * 2 + groupH, w = w, h = notifyH, index = 4, live = p.live,
			lines = { { badge = "3", color = c.Cash, text = "Enable notifications!" } },
			pack = DailyRewards.NotifyPack, packName = DailyRewards.PackNames[DailyRewards.NotifyPack],
			claimed = p.notifyClaimed, busy = notifyBusy, onClaim = claimNotify,
			status = if p.notifyClaimed then "Claimed! Find your pack in Packs."
				elseif notifyBusy then "Waiting for notifications…"
				elseif notifyHint ~= "" then notifyHint else "Get told when your pets and gifts are ready.",
		}),
	})
end

local function DoubleCashButton(p)
	local market = game:GetService("MarketplaceService")
	local offer = Products.Shop.offlineDouble
	local price, setPrice = React.useState(offer.price)
	local pending, setPending = React.useState(false)
	React.useEffect(function()
		local active = true
		task.spawn(function()
			local ok, info = pcall(market.GetProductInfoAsync, market, offer.id, Enum.InfoType.Product)
			if active and ok and info and info.PriceInRobux then
				setPrice(info.PriceInRobux)
			end
		end)
		local connection = market.PromptProductPurchaseFinished:Connect(function(userId, id, bought)
			if userId == game.Players.LocalPlayer.UserId and id == offer.id and not bought then
				setPending(false)
			end
		end)
		return function()
			active = false
			connection:Disconnect()
		end
	end, {})
	local function double()
		if pending then return end
		setPending(true)
		task.spawn(function()
			local ok = Roles.Buy({ kind = "shop", key = "offlineDouble", payoutId = p.payout.id })
			if not ok then
				setPending(false)
			end
		end)
	end
	return M.button("2× Cash", p.x, p.y, p.w, p.h, c.Shop, if pending then nil else double, 20, {
		layers = {
			Total = K.label("$" .. F.short(p.payout.cash * 2) .. " total", 4, 1, p.w - 8, p.h * 0.53, 21, { TextColor3 = c.Sand }),
			Price = K.label(if pending then "Checking…" else "2× Cash  " .. utf8.char(0xE002) .. " " .. price, 4, p.h * 0.51, p.w - 8, p.h * 0.44, 18),
		},
	})
end

local function destination(p)
	local title = if p.route == "Rebirth progress" then "Rebirth" else p.route
	local s, a = p.state, p.account
	-- Live profile when the HUD is on the live route; review fixtures otherwise.
	local live = p.roleSnapshot ~= nil
	local econ = p.roleSnapshot
		or {
			upgrades = a.upgrades or {},
			capacityRanks = (a.upgrades or {}).carry or 0,
			rebirths = s.rebirth or 0,
			trails = { owned = {} },
			auras = { owned = {} },
		}
	local claiming = React.useRef(false)
	local checking, setChecking = React.useState(false)
	local enteredCapacity = React.useRef(econ.teamCapacity or 1)
	local capacity = econ.teamCapacity or 1
	React.useEffect(function()
		if capacity > enteredCapacity.current then
			setChecking(false)
		end
	end, { capacity })
	React.useEffect(function()
		if not checking then return end
		local timeout = task.delay(15, setChecking, false)
		local connection = game:GetService("MarketplaceService").PromptGamePassPurchaseFinished:Connect(function(player, id)
			if player == game.Players.LocalPlayer and id == checking then
				setChecking(false)
			end
		end)
		return function()
			connection:Disconnect()
			pcall(task.cancel, timeout)
		end
	end, { checking })
	local world, setWorld = React.useState(1)
	local prompt, setPrompt = React.useState(nil)
	local giftFor, setGiftFor = React.useState(nil)
	React.useEffect(function()
		if not giftFor then
			return
		end
		local function update()
			setGiftFor(function(current)
				return if current then table.clone(current) else nil
			end)
		end
		local joined = game.Players.PlayerAdded:Connect(update)
		local left = game.Players.ChildRemoved:Connect(update)
		return function()
			joined:Disconnect()
			left:Disconnect()
		end
	end, { giftFor ~= nil })
	local freeGift, setFreeGift = React.useState(false)
	-- A successful daily claim reveals optional rewards in the same open menu.
	-- No group prompt or second claim is required to finish the tutorial.
	local previousClaims = React.useRef(econ.dailyClaims or 0)
	React.useEffect(function()
		local claims = econ.dailyClaims or 0
		if title == "Rewards" and claims > previousClaims.current then
			setFreeGift(true)
		end
		previousClaims.current = claims
	end, { title, econ.dailyClaims or 0 })
	-- The Free Rewards pedestal in the hub opens Rewards straight onto this tab.
	React.useEffect(function()
		if title == "Rewards" and Roles.TakeTab("Rewards") == "Free" then
			setFreeGift(true)
		end
	end, { title })
	local function back()
		if giftFor then
			setGiftFor(nil)
		elseif prompt then
			setPrompt(nil)
		else
			p.back()
		end
	end
	React.useEffect(function()
		p.backHandler.current = back
		return function()
			p.backHandler.current = nil
		end
	end)
	local w, h = M.bounds(p)
	if not p.compact then
		if title == "Rewards" then
			w, h = math.min(w, p.width * 0.43), p.height * 0.69
		elseif title == "Rebirth" then
			w, h = math.min(w, p.width * 0.47), p.height * 0.64
		elseif title == "Upgrades" then
			w = math.min(w, p.width * 0.50)
		end
	end
	local parts = {}
	local y = (if p.compact then 46 else math.floor(h * 0.137)) + 12
	local x, bw = 14, w - 28
	local bh = h - y - 14
	local function notice(heading, body, label, apply)
		setPrompt({ heading = heading, body = body, label = label, apply = apply })
	end
	-- Robux shortcut: the server quotes the grant and opens the purchase prompt; its result arrives as a
	-- receipt toast and the next profile snapshot.
	local function buy(purchase)
		if not live then
			notice("Preview", "Robux purchases run on the live profile only.", "Back")
			return
		end
		Roles.Checkout(purchase)
	end
	-- Gift: choose another player in this server, then buy the item for them.
	local function gift(kind, key, name)
		if not live then
			notice("Preview", "Gifts run on the live profile only.", "Back")
			return
		end
		setGiftFor({ kind = kind, key = key, name = name })
	end
	-- Server replies arrive as Notice toasts; the panel redraws from the next profile snapshot.
	local function request(action, options)
		if not live then
			notice("Preview", "Purchases run on the live profile only.", "Back")
			return
		end
		task.spawn(Roles.Request, action, nil, nil, nil, options)
	end
	if title == "Welcome back" then
		w, h = math.min(w, 420), math.min(h, 264)
		local payout = econ.offline
		if not payout or (live and (payout.cash or 0) <= 0) then
			return nil
		end
		local minutes = math.floor(payout.elapsed / 60)
		local elapsed = if minutes >= 1440 then string.format("%dd %dh", math.floor(minutes / 1440), math.floor(minutes / 60) % 24)
			elseif minutes >= 60 then string.format("%dh %dm", math.floor(minutes / 60), minutes % 60)
			else math.max(1, minutes) .. " min"
		local top = if p.compact then 56 else math.floor(h * 0.137) + 11
		local buttonH = math.min(60, math.floor(h * 0.25))
		local buttonY = h - buttonH - 14
		local panelH = buttonY - top - 11
		local side = math.min(78, panelH - 34, w * 0.21)
		local totalW = math.min(w - 44, side + 194)
		local left = (w - totalW) / 2
		local center = top + panelH / 2 + 13
		parts.Reward = K.frame(12, top, w - 24, panelH, {
			Corner = K.corner(11),
			Rim = K.stroke(K.ink, 2),
			Shade = e("UIGradient", {
				Color = ColorSequence.new(Color3.fromHex("294F94"), Color3.fromHex("16265C")),
				Rotation = 90,
			}),
		}, { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 1 })
		parts.Away = K.label(if payout.doubled then "Offline cash doubled!" else "Offline earnings  •  " .. elapsed,
			14, top + 3, w - 28, 28, 17, { TextColor3 = Color3.fromHex("C7EBFF") })
		parts.Coin = e(RewardArt, { live = live, icon = "Cash", x = left, y = center - side / 2, w = side, h = side })
		parts.Amount = K.label("+$" .. F.short(payout.cash), left + side + 4, center - 22, totalW - side - 4, 44, 38,
			{ TextColor3 = c.Cash, TextScaled = true })
		local split = live and not payout.doubled
		local width = (w - 38) / 2
		if split then
			parts.Double = e(DoubleCashButton, { key = payout.id, payout = payout, x = w / 2 + 6, y = buttonY, w = width, h = buttonH })
		end
		parts.Collect = M.button("Collect", if split then 13 else w * 0.19, buttonY, if split then width else w * 0.62, buttonH, c.Upgrades, function()
			if claiming.current then return end
			claiming.current = true
			local feedback = script.Parent.Parent.feedback
			require(feedback.Sound).Play("PenPayout")
			local count = if require(feedback.Settings).Reduced() then 1 else 9
			require(feedback.Flights).ToControl(nil, "Wallet", {
				image = K.atlas, offset = Vector2.new(512, 256), rect = Vector2.new(256, 256),
				count = count, duration = 0.46, stagger = 0.034, sound = false,
				onArrive = function(i)
					if i == count then
						require(feedback.Store).Fire("punch", "Cash", payout.cash)
					end
				end,
			})
			p.afterPayout()
		end, 23, { silent = true })
		return M.shell(p, title, w, h, parts, back, "Cash")
	elseif title == "Upgrades" then
		local rows = {}
		local rh = math.max(90, math.floor(math.min(bh * 0.27, bw * 0.23)))
		local slotHeight = if p.freeHealth then 0 else 108
		local slot = capacity + 1
		local earned = slot == 2
		local price, boss = Team.cashOffer(capacity, econ.clears or {})
		local passKey = Team.Passes[slot] and "pass/" .. Team.Passes[slot]
		local offer = passKey and Products.Shop[passKey]
		local cash = math.floor(econ.cash or s.cash)
		local full = capacity >= Team.MaxSlots
		local equip = capacity > 2 and capacity > enteredCapacity.current and (p.collection.teamCount or 0) < capacity
		local short = price and cash < price
		local status = if earned then "Defeat " .. Team.Gates[2].name
			elseif equip then "Slot unlocked! Pick a companion"
			elseif full then "All 5 slots unlocked"
			elseif boss then "Defeat " .. boss
			elseif short then "Earn $" .. (price - cash) .. " more"
			else "Capacity " .. capacity .. " → " .. slot .. "  ·  Permanent"
		local label = if earned then "Worlds" elseif checking then "Checking…" elseif equip then "Equip a pet" elseif full then "Manage"
			elseif offer then "R$ " .. offer.price else "$" .. F.short(price)
		local function purchaseSlot()
			if checking then return end
			if earned then
				p.open("Worlds")
				return
			end
			if full or equip then
				p.open("Pets")
				return
			end
			if boss then
				notice("Slot " .. slot, status .. " to unlock this upgrade.", "Worlds", function()
					p.open("Worlds")
				end)
				return
			end
			if short then
				notice("Slot " .. slot, status, "Back")
				return
			end
			if not live then
				notice("Preview", "Purchases require a live profile.", "Back")
				return
			end
			if offer then
				setChecking(offer.id)
				task.spawn(function()
					local ok, reason = Roles.Buy({ kind = "shop", key = passKey })
					if not ok then
						setChecking(false)
						notice("Slot " .. slot, reason or "Please try again.", "Back")
					end
				end)
			else
				notice("Unlock slot " .. slot .. "?", "Cost  $" .. F.short(price) .. "\nRemaining cash  $" .. F.short(cash - price), "Unlock", function()
					setChecking(true)
					task.defer(function()
						local ok, result = Roles.Request("BuyTeamSlot", slot, econ)
						setChecking(false)
						if not ok then
							notice("Slot " .. slot, result.message or "Please try again.", "Back")
						end
					end)
				end)
			end
		end
		local rw = bw - 10
		local actionW = math.clamp(math.floor(rw * 0.28), 96, 156)
		local left = rw - actionW - 24
		local card = {
			Receipt = e(K.RowFlash, { value = capacity, color = c.Upgrades }),
			Title = K.label(if earned then "Earn pet slot 2" else "Add Another Pet Slot", 6, 4, left, 27, 20),
			State = K.label(status, 6, 70, left, 26, 15, { TextColor3 = c.Sand }),
			Count = K.label((p.collection.teamCount or 0) .. "/" .. capacity .. " equipped", left + 12, 6, actionW, 24, 15),
			[if earned then "ViewGuardians" elseif prompt or checking then "Unlock" elseif equip then "PickSupport"
				elseif price and not boss and not short then "UnlockCashSlot" else "Unlock"] = M.button(label, left + 12, 34, actionW, 56,
				if earned then c.Worlds elseif equip or full then c.Upgrades elseif boss or short then MUTED elseif offer then c.Robux else c.Cash,
				if checking then nil else purchaseSlot, 17),
		}
		local pitch = math.min(42, math.floor(left / 5))
		for i = 1, Team.MaxSlots do
			local occupied = i == 1 and econ.primary
			for _, position in econ.supportSlots or {} do
				if position == i then
					occupied = true
				end
			end
			local size = pitch - 5
			card["Slot" .. i] = K.frame(6 + (left - pitch * 5) / 2 + (i - 1) * pitch, 33, size, 34, {
				Face = K.plate(if i <= capacity then c.Upgrades elseif i > 3 then c.Robux else c.Deep, 7, true),
				Mark = if occupied then K.icon("Pets", 2, 2, size - 4, 30)
					elseif i <= capacity or (i == slot and not earned) then K.label(if i == slot then "+" else tostring(i), 0, 0, size, 34, 20)
					else K.icon("Lock", 4, 4, size - 8, 26),
			}, { ZIndex = 3 })
		end
		if slotHeight > 0 then
			rows.TeamExpansion = M.tile(3, 3, rw, slotHeight - 8, c.Pets, card)
		end
		local palette = { c.Upgrades, c.Health, c.Shop, c.Cash, c.Worlds, c.Pets }
		for i, row in Progression.Upgrades do
			local key = row.key
			local rank = Progression.Rank(econ, key)
			local cost = Progression.UpgradePrice(key, rank)
			local buyW = math.floor(rw * 0.27)
			local buyX = rw - buyW - 8
			local robuxPrice = Progression.UpgradeRobux(key, rank)
			local premium = cost ~= nil and cost > 0 and robuxPrice ~= nil
			local rankPrice = if cost == nil then "Max" elseif cost == 0 then "Free" else "$" .. F.short(cost)
			local function purchase()
				if live then
					request("BuyUpgrade", { item = key, rank = rank })
					return
				end
				if s.cash < cost then
					notice(row.name, "Need $" .. F.short(cost - s.cash) .. " more", "Back")
					return
				end
				p.setAccount(function(old)
					local r = table.clone(old)
					r.upgrades = table.clone(old.upgrades or {})
					r.upgrades[key] = rank + 1
					r.stats = table.clone(old.stats or {})
					r.stats.cash = s.cash - cost
					if key == "health" then
						r.stats.maxHp = math.round(s.maxHp / (1 + rank * 0.1) * (1 + (rank + 1) * 0.1))
						r.stats.hp = math.min(r.stats.maxHp, s.hp + r.stats.maxHp - s.maxHp)
					end
					return r
				end)
			end
			local value = Progression.UpgradeText(key, rank, game.Players.LocalPlayer)
			if cost ~= nil then
				value ..= "  →  " .. Progression.UpgradeText(key, rank + 1, game.Players.LocalPlayer)
			end
			rows[key] = M.tile(3, 3 + slotHeight + (i - 1) * (rh + 8), rw, rh, palette[i], {
				Receipt = e(K.RowFlash, { value = rank, color = c.Upgrades }),
				Suggested = if p.focusStat == key then K.frame(2, 2, rw - 4, rh - 4, {
					Round = K.corner(8),
					Outline = K.stroke(Color3.fromHex("FFED64"), 3),
					Price = K.frame(buyX - 2, 3, buyW, if premium then math.floor(rh / 2) - 8 else rh - 12, {
						Round = K.corner(8),
						Outline = K.stroke(Color3.fromHex("FFED64"), 2),
					}),
				}, { ZIndex = 12, Visible = false }) else nil,
				Art = K.icon(row.icon, 7, 6, rh - 12, rh - 12),
				Name = K.label(row.name, rh, 4, buyX - rh - 4, 26, 20, { TextScaled = buyX - rh < 202 }),
				Value = K.label(value, rh, 31, buyX - rh - 4, 25, 21, { TextColor3 = c.Sand, TextScaled = buyX - rh < 202 }),
				Rank = K.label("Rank " .. rank .. "/" .. row.cap, rh, rh - 29, buyX - rh - 4, 24, 15),
				-- Named for the tutorial spotlight while the row is free (handoff §10).
				[if cost == 0 then "FreeUpgrade" elseif p.focusStat == key then "TipCash" else "Cash"] = M.button(
					rankPrice,
					buyX,
					5,
					buyW,
					if premium then math.floor(rh / 2) - 8 else rh - 12,
					if cost == 0 then c.Cash elseif cost and s.cash >= cost then c.Upgrades else MUTED,
					if cost ~= nil then purchase else nil, nil, { free = cost == 0 }
				),
				Premium = if premium
					then M.button("R$ " .. robuxPrice, buyX, rh / 2 + 2, buyW, rh / 2 - 10, c.Robux, function()
						buy({ kind = "upgrade", key = key })
					end, 14)
					else nil,
			})
		end
		parts.Rows = M.scroll(x, y, bw, bh, slotHeight + #Progression.Upgrades * (rh + 8) + 4, rows)
	elseif title == "Rebirth" then
		local done = econ.rebirths or 0
		local gate = Progression.RebirthLevel(done)
		local ready = s.level >= gate
		local gap = 16
		local col = (bw - gap) / 2
		local rowH = math.clamp((bh - 144) / 2, 34, 60)
		for i, name in { "Current", "After rebirth" } do
			local left = x + (i - 1) * (col + gap)
			parts[name] = K.label(name, left, y, col, 27, 19)
			for j, stat in { "Cash", "Power" } do
				parts[name .. stat] =
					M.tile(left, y + 31 + (j - 1) * (rowH + 6), col, rowH, if j == 1 then c.Upgrades else c.Shop, {
						Icon = K.icon(stat, 5, 3, rowH - 6, rowH - 6),
						Value = K.label(
							string.format("×%g %s", Progression.RebirthMultiplier(done + i - 1), stat),
							rowH - 2,
							0,
							col - rowH,
							rowH,
							18
						),
					})
			end
		end
		local fy = h - 58
		parts.Reset = K.label(
			"Rebirth resets level and Power. Skip keeps both. You keep cash, pets, upgrades and gear.",
			x,
			fy - 77,
			bw,
			35,
			16,
			{ TextWrapped = true }
		)
		parts.Progress = K.track(x, fy - 35, bw, 24, math.min(1, s.level / gate), c.Pets)
		parts.Reading = K.label("Level " .. s.level .. " / " .. gate, x, fy - 36, bw, 26, 16)
		local function confirm()
			if not ready then
				notice("Rebirth", "Reach level " .. gate .. " to rebirth.", "Back")
				return
			end
			notice(
				"Rebirth",
				string.format("Return to level 1 with zero Power for ×%g Cash & Power?", Progression.RebirthMultiplier(done + 1)),
				"Confirm",
				function()
					if live then
						request("Rebirth", { rank = done })
						return
					end
					p.setAccount(function(old)
						local r = table.clone(old)
						r.stats = table.clone(old.stats or {})
						for k, v in
							{
								level = 1,
								xp = 0,
								goal = 100,
								power = 0,
								cargo = 0,
								rebirth = done + 1,
								hp = s.maxHp,
								percent = math.floor(100 / Progression.RebirthLevel(done + 1)),
							}
						do
							r.stats[k] = v
						end
						return r
					end)
				end
			)
		end
		parts.RebirthAction = M.button("Rebirth", x, fy, col, 44, if ready then c.Upgrades else MUTED, confirm)
		local skip = Progression.RebirthSkipPrice(done)
		parts.Skip = M.button("Skip  ·  R$ " .. skip, x + col + gap, fy, col, 44, c.Robux, function()
			buy({ kind = "rebirthSkip" })
		end)
	elseif title == "Trails" or title == "Auras" then
		-- Preserve both checkout rows and the rarity subtitle on short landscape screens.
		if p.compact and h < 270 then
			y = 48
			bh = h - y - 3
		end
		local trail = title == "Trails"
		local list = if trail then Progression.Trails else Progression.Auras
		local slot = (if trail then econ.trails else econ.auras) or { owned = {} }
		local equipped = if trail then Progression.EquippedTrail(econ) else Progression.EquippedAura(econ)
		local owned = 0
		for _ in slot.owned do
			owned += 1
		end
		local summary = if trail then string.format("Walk speed %d", Progression.WalkSpeed(econ))
			else string.format("Power & HP ×%g", Progression.AuraMultiplier(econ))
		if equipped then
			summary ..= "  •  " .. equipped.name .. " equipped"
		end
		local fontSize = if p.compact then 15 else 19
		parts.Summary = K.label(summary, x, y, bw * 0.74, 30, fontSize, {
			TextXAlignment = Enum.TextXAlignment.Left, TextScaled = bw < 520, TextWrapped = true,
		})
		parts.Owned = K.label(
			owned .. " / " .. #list .. " owned",
			x + bw * 0.74,
			y,
			bw * 0.26,
			30,
			fontSize,
			{ TextXAlignment = Enum.TextXAlignment.Right }
		)
		parts.Cards = e(GearCards, {
			list = list, trail = trail, slot = slot, cash = s.cash, muted = MUTED,
			x = x, y = y + 30, w = bw, h = bh - 30,
			request = request, buy = buy, gift = gift,
		})
	elseif title == "Potions" then
		local now = workspace:GetServerTimeNow()
		local potions = econ.potions or { stock = {}, restockAt = {}, items = {}, active = {} }
		local fontSize = if p.compact then 15 else 19
		parts.Summary = K.label(
			"×1.5 for 5 minutes. Each extra tonic adds 5 minutes.",
			x,
			y,
			bw - 108,
			30,
			fontSize,
			{ TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }
		)
		parts.LuckOdds = M.button("Luck odds", x + bw - 103, y - 2, 103, 33, c.Worlds, function()
			p.open("Luck odds")
		end, 15)
		local top = y + 38
		local ch = bh - 38
		local gap = 10
		local cw = math.floor((bw - gap * 2) / 3)
		local cards = {}
		for i, row in Progression.Potions do
			local stock = Progression.PotionStock(potions, row.id, now)
			local held = potions.items[row.id] or 0
			local untilTime = potions.active[row.id] or 0
			local left = math.max(0, math.ceil(untilTime - now))
			local soldOut = stock <= 0
			local wait = math.max(0, math.ceil((potions.restockAt[row.id] or now) - now))
			local buttonH = math.clamp(math.floor(ch * 0.12), 30, 44)
			local compactCard = ch < 260
			local robuxH = buttonH
			local artH = if compactCard then math.min(80, ch - 3 * buttonH - 32)
				else math.min(math.floor(ch * 0.34), ch - 120 - buttonH * 3)
			local artW = if compactCard then math.floor(cw * 0.28) else cw - 12
			local textX = if compactCard then artW + 8 else 4
			local textW = cw - textX - 4
			local stockText = if soldOut
				then string.format(if compactCard then "Restock in %d:%02d" else "Sold out  ·  restocks in %d:%02d", wait // 60, wait % 60)
				else string.format("%d / %d in stock", stock, row.stock)
			local activeText = if left > 0 then string.format("Active  %d:%02d", left // 60, left % 60) else "Not active"
			local cashY = ch - 26 - 3 * buttonH
			local statY = cashY - (if compactCard then 33 else 40)
			local robuxY = cashY + buttonH + 5
			local useY = robuxY + robuxH + 5
			local cardH = ch - 8
			cards[row.id] = M.tile((i - 1) * (cw + gap) + 2, 2, cw, cardH, row.colors[2]:Lerp(K.ink, 0.3), {
				Name = K.label(row.name, textX, 2, textW, 20, if p.compact then 14 else 18),
				Effect = K.label(string.format("×%g %s  ·  5:00", row.multiplier, row.effect), textX, 21, textW, 17, 13, {
					TextColor3 = row.colors[1],
				}),
				Art = cardArt(row.id, 6, if compactCard then (cashY - artH) / 2 else 43, artW, artH),
				Stock = K.label(stockText, textX, statY, textW, 16, 13, { TextColor3 = c.Sand }),
				Active = K.label(activeText, textX, statY + 16, textW, 16, 13),
				Cash = M.button(
					"$" .. F.short(row.price),
					8,
					cashY,
					cw - 16,
					buttonH,
					if not soldOut and s.cash >= row.price then c.Upgrades else MUTED,
					function()
						request("BuyPotion", { item = row.id })
					end,
					if p.compact then 14 else 18
				),
				Robux = M.button("R$ " .. row.robux, 8, robuxY, cw - 22 - buttonH, robuxH, c.Robux, function()
					buy({ kind = "potion", key = row.id })
				end, 14),
				Gift = K.button("Gift" .. row.id, cw - 8 - buttonH, robuxY, buttonH, robuxH, c.Pets, {
					Icon = K.icon("Rewards", 3, 1, buttonH - 6, robuxH - 4),
				}, function()
					gift("potion", row.id, row.name)
				end),
				Use = M.button(
					if held > 0 then "Use  ·  ×" .. held else "None in bag",
					8,
					useY,
					cw - 16,
					buttonH,
					if held > 0 then c.Cash else MUTED,
					if held > 0
						then function()
							request("UsePotion", { item = row.id })
						end
						else nil,
					if p.compact then 13 else 17
				),
			})
		end
		parts.Cards = K.frame(x, top, bw, ch, cards)
	elseif title == "Worlds" then
		local lw = math.floor(bw * 0.24)
		local rw = bw - lw - 12
		local rh = math.min(68, (bh - 28) / 4)
		local icon = math.min(rh - 8, lw * 0.33)
		local labelWidth = lw - icon - 12
		for i = 1, 4 do
			local label = "World " .. i
			local layers = {
				Icon = K.icon(if i == 1 then "Worlds" else "Lock", 5, (rh - icon) / 2, icon, icon),
				Text = K.label(label, icon + 7, 0, labelWidth, rh * 0.62, math.min(21, labelWidth / 4.5)),
				State = K.label(if i == 1 then "Current" else "Locked", icon + 7, rh * 0.52,
					labelWidth, rh * 0.39, math.min(15, labelWidth / 4.8), { TextColor3 = if i == 1 then c.Sand else Color3.fromHex("EDF4FF") }),
			}
			parts["World" .. i] = M.button(label, x, y + (i - 1) * (rh + 7), lw, rh,
				if world == i then colors[i] else colors[i]:Lerp(K.ink, 0.26),
				function() setWorld(i) end, nil, { layers = layers })
		end
		local clears = if live then econ.clears else nil
		if live and not clears then
			-- Older live snapshots publish the same set as a replicated player attribute.
			clears = {}
			for id in string.gmatch(game.Players.LocalPlayer:GetAttribute("ClearedGuardians") or "", "[^,]+") do
				clears[id] = true
			end
		elseif not live then
			clears = if s.mature then { ["W1.Custodian"] = true, ["W1.Marshal"] = true } else {}
		end
		local rec = if world == 1 then WorldBossPortrait(rw, bh, clears) else {
			Title = K.label("World " .. world .. "   ·   Guardians", 8, 5, rw - 16, 31, 21),
			Lock = K.icon("Lock", 8, bh * 0.23, rw - 16, bh * 0.35),
			Count = K.label("Undiscovered", 8, bh * 0.60, rw - 16, 25, 19),
			Status = K.label("This world is not open yet.", 8, bh - 43, rw - 16, 35, 18),
		}
		parts.Record = e(
			WorldPane,
			{ x = x + lw + 12, y = y, w = rw, h = bh, color = colors[world]:Lerp(K.ink, 0.33), content = rec }
		)
		parts.Selected = K.frame(x, y + (world - 1) * (rh + 7), lw, rh, {
			Round = K.corner(8),
			Edge = K.stroke(Color3.new(1, 1, 1), 2),
		}, { ZIndex = 7 })
	elseif title == "Rewards" then
		parts.OpenSpark = e(RewardsSpark)
		local tab = (bw - 10) / 2
		parts.DailyHeading = M.button("Daily rewards", x, y, tab, 36, if freeGift then c.Deep else c.Upgrades, function()
			setFreeGift(false)
		end)
		parts.FreeGift = M.button("Free rewards", x + tab + 10, y, tab, 36, if freeGift then c.Upgrades else c.Deep, function()
			setFreeGift(true)
		end)
		y += 46
		bh -= 46
		local dailyState = if live then econ else a
		local now = math.floor(workspace:GetServerTimeNow())
		local day, nextClaimAt, ready = DailyRewards.Status(dailyState, now)
		local completed = day - 1
		if day == 1 and not ready and (dailyState.dailyClaims or 0) > 0 then
			completed = #DailyRewards.Days
		end
		local remaining = math.max(0, nextClaimAt - now)
		if freeGift then
			parts.GroupGift = e(freeRewards, {
				x = x, y = y, w = bw, h = bh, live = live,
				groupClaimed = econ.groupGiftClaimed, notifyClaimed = econ.notifyGiftClaimed,
			})
		else
			local cols = if p.compact then 2 else 4
			local cw = (bw - 10 - (cols - 1) * 7) / cols
			local ch = if p.compact then 80 else math.floor((bh - 68) / 2)
			local days = {}
			for i, reward in DailyRewards.Days do
				local wide = i == 7
				local dw = if wide then cw * 2 + 7 else cw
				-- I15 / I29: day tiles pop in one after another; each shows its own reward, and the
				-- one you can claim now sits on rays and flips.
				local claimable = i == day and ready
				local claimed = i <= completed
				local locked = not claimable and not claimed
				days["Day" .. i] = e(Motion.Pop, {
					x = 3 + (i - 1) % cols * (cw + 7),
					y = 3 + math.floor((i - 1) / cols) * (ch + 7),
					w = dw,
					h = ch,
					index = 2 + i,
					hoverScale = 1.03,
				}, { Tile = M.tile(
					0,
					0,
					dw,
					ch,
					if claimed then c.Upgrades:Lerp(K.ink, 0.68) elseif claimable then c.Upgrades elseif i == 7 then c.Cash else c.Deep,
					{
						Receipt = e(K.RowFlash, { value = if claimed then 1 else 0, color = c.Upgrades, sparks = true }),
						Check = if claimed then K.label("✓", dw - 30, 1, 25, 24, 20, { TextColor3 = c.Upgrades }) else nil,
						Day = K.label("Day " .. i, 2, 1, dw - 4, 21, 15),
						Art = e(RewardArt, {
							x = dw * 0.2,
							y = 21,
							w = dw * 0.6,
							h = ch - 48,
							pack = reward.pack,
							live = claimable,
						}),
						Lock = if locked then K.icon("Lock", dw - 30, 2, 26, 26, { ZIndex = 6 }) else nil,
						Name = K.label(
							reward.label .. (if DailyRewards.Shards > 0 then " +" .. DailyRewards.Shards .. " shards" else ""),
							2,
							ch - 25,
							dw - 4,
							23,
							12,
							{ TextWrapped = true, TextScaled = dw < 135 }
						),
					}
				) })
			end
			parts.Days = M.scroll(x, y, bw, bh - 54, math.ceil(7 / cols) * (ch + 7) + 4, days)
			parts.ClaimDaily = M.button(
				if ready then "Claim day " .. day else string.format("Day %d in %02d:%02d:%02d", day, remaining // 3600, (remaining // 60) % 60, remaining % 60),
				x + bw * 0.2,
				h - 58,
				bw * 0.6,
				44,
				c.Upgrades,
				if not ready
					then nil
					elseif live then function()
						if claiming.current then
							return
						end
						claiming.current = true
						task.spawn(function()
							Roles.Request("ClaimDaily")
							claiming.current = false
						end)
					end
					else function()
						p.setAccount(function(old)
							local r = table.clone(old)
							DailyRewards.Advance(r, now)
							return r
						end)
						p.setCollection(function(old)
							local r = table.clone(old)
							r.packs = table.clone(old.packs)
							local reward = DailyRewards.Days[day]
							r.packs[reward.pack] = (r.packs[reward.pack] or 0) + reward.quantity
							return r
						end)
					end,
				nil,
				{ appear = 10 }
			)
		end

	end
	if giftFor then
		local others = {}
		for _, other in game.Players:GetPlayers() do
			if other ~= game.Players.LocalPlayer then
				table.insert(others, other)
			end
		end
		table.sort(others, function(left, right)
			return left.DisplayName < right.DisplayName
		end)
		local pw = math.min(380, w - 24)
		local ph = math.min(h - 40, 120 + math.max(1, #others) * 50)
		local rows = {}
		for i, other in others do
			local display = other.DisplayName .. " (@" .. other.Name .. ")"
			rows["Player" .. other.UserId] = M.button(display, 4, (i - 1) * 50 + 2, pw - 40, 44, c.Worlds, function()
				setGiftFor(nil)
				Roles.Checkout({ kind = giftFor.kind, key = giftFor.key, gift = other.UserId })
			end, 15)
		end
		parts.GiftPicker = e("TextButton", {
			Size = UDim2.fromScale(1, 1),
			Text = "",
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.2,
			Selectable = false,
			AutoButtonColor = false,
			ZIndex = 11,
		}, {
			Window = M.tile((w - pw) / 2, (h - ph) / 2, pw, ph, c.Deep, {
				Title = K.label("Gift " .. giftFor.name, 7, 8, pw - 14, 34, 20),
				List = if #others > 0
					then M.scroll(16, 48, pw - 32, ph - 110, #others * 50 + 4, rows)
					else K.label("No other players are in this server.", 12, 48, pw - 24, ph - 110, 17, { TextWrapped = true }),
				Close = M.button("Cancel", 12, ph - 56, pw - 24, 44, c.Health, function()
					setGiftFor(nil)
				end),
			}),
		})
	end
	if prompt then
		local pw = math.min(370, w - 24)
		parts.Confirm = e("TextButton", {
			Size = UDim2.fromScale(1, 1),
			Text = "",
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.2,
			Selectable = false,
			AutoButtonColor = false,
			ZIndex = 10,
		}, {
			Window = M.tile((w - pw) / 2, (h - 172) / 2, pw, 172, c.Deep, {
				Title = K.label(prompt.heading, 7, 9, pw - 14, 38, 21),
				Body = K.label(prompt.body, 10, 50, pw - 20, 54, 17, { TextWrapped = true }),
				Back = if prompt.apply then M.button("Cancel", 12, 114, pw / 2 - 18, 43, c.Health, back) else nil,
				Accept = M.button(
					prompt.label,
					if prompt.apply then pw / 2 + 5 else 12,
					114,
					if prompt.apply then pw / 2 - 18 else pw - 24,
					43,
					c.Upgrades,
					function()
						if prompt.apply then
							prompt.apply()
						end
						setPrompt(nil)
					end,
					nil,
					{ pressCue = if prompt.apply and (live or prompt.label == "Confirm") then "UIConfirm" else nil }
				),
			}),
		})
	end
	return M.shell(
		p,
		title,
		w,
		h,
		parts,
		back,
		if title == "Trails" then "Roll" elseif title == "Auras" then "Power" elseif title == "Potions" then "Health" else nil
	)
end
for route in shopRoutes do
	D.routes[route] = true
end
function D.View(p)
	return e(if shopRoutes[p.route] then PaidShop else destination, p)
end
return D
