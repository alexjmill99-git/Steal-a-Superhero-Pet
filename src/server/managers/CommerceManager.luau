--!strict
-- Robux shortcuts and gifts: prompts, receipts and the gift inbox.
--
-- A client asks for a purchase through CommerceNet.Request with { kind, key?, gift? }. The server quotes
-- the grant against the recipient's live profile, picks the developer product for the current price band
-- (Shared.Products), persists any gift recipient on the buyer's profile and prompts the purchase.
-- ProcessReceipt grants once per PurchaseId through PetRoleManager.ApplyPurchase and only then reports
-- PurchaseGranted. A gift whose recipient has left goes to their inbox and lands on their next join.
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PolicyService = game:GetService("PolicyService")
local HttpService = game:GetService("HttpService")
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Products = require(ReplicatedStorage.Shared.Products)
local Roles = require(script.Parent.PetRoleManager)
local Feedback = require(script.Parent.FeedbackReceipts)

local Commerce = {}

type Grant = { kind: string, key: string?, luck: number?, amount: number?, serverEffect: any? }
type GiftEntry = { id: string, grant: Grant, from: string }

local GIFTABLE = { trail = true, aura = true, potion = true }
local KINDS = { shop = true, lift = true, upgrade = true, trail = true, aura = true, potion = true, rebirthSkip = true }
local PROMPT_GAP = 1 -- proposal: one prompt per second per player
local READY_WAIT = 10 -- seconds a receipt waits for the buyer's profile before retrying later

local specs: { [number]: Grant } = {}
local lastPrompt: { [Player]: number } = {}
local drained: { [Player]: boolean } = {}
local inboxStore: DataStore? = nil
local memoryInbox: { [string]: { GiftEntry } } = {}
local requestRemote: RemoteFunction

-- Server-only records. No purchase, player, token or dynamic request text enters dimensions.
local pending, stages, busy = {}, {}, {}
local analyticsErrors = 0
local function stage(player, offer, result)
	local label = offer .. "/" .. result
	stages[label] = (stages[label] or 0) + 1
	if player and not RunService:IsStudio() then
		local keys = Enum.AnalyticsCustomFieldKeys
		local ok = pcall(function()
			game:GetService("AnalyticsService"):LogCustomEvent(player, "OfferStage", 1, {
				[keys.CustomField01.Name] = "p2-" .. tostring(game.PlaceVersion),
				[keys.CustomField02.Name] = offer,
				[keys.CustomField03.Name] = result,
			})
		end)
		if not ok then
			analyticsErrors += 1
		end
	end
end

local function offerName(kind, key)
	if kind == "shop" and Products.Shop[key] then return key end
	return if KINDS[kind] then kind else "Unknown"
end

function Commerce.Health()
	local reasons, count, oldest = {}, 0, 0
	for _, row in pending do
		reasons[row.reason] = (reasons[row.reason] or 0) + 1
		count += 1
		oldest = math.max(oldest, os.clock() - row.first)
	end
	return { pending = count, oldestSeconds = oldest, reasons = reasons, stages = table.clone(stages), analyticsErrors = analyticsErrors }
end

local function index(kind: string, key: string?, id: any)
	if type(id) == "number" and id > 0 then
		specs[id] = { kind = kind, key = key }
	end
end

local function buildIndex()
	for key, offer in Products.Shop do
		if not offer.gamePass then
			index("shop", key, offer.id)
		end
	end
	for _, id in Products.Lift do
		index("lift", nil, id)
	end
	for key, bands in Products.Upgrade do
		for _, id in bands do
			index("upgrade", key, id)
		end
	end
	for key, id in Products.Trail do
		index("trail", key, id)
	end
	for key, id in Products.Aura do
		index("aura", key, id)
	end
	for key, id in Products.Potion do
		index("potion", key, id)
	end
	for _, id in Products.RebirthSkip do
		index("rebirthSkip", nil, id)
	end
end

local function productFor(grant: Grant, price: number?): number?
	local kind, key = grant.kind, grant.key
	if kind == "shop" then
		return key and Products.Shop[key] and Products.Shop[key].id
	elseif kind == "lift" then
		return price and Products.Lift[price]
	elseif kind == "upgrade" then
		local bands = key and (Products.Upgrade :: any)[key]
		return bands and price and bands[price]
	elseif kind == "trail" then
		return key and Products.Trail[key]
	elseif kind == "aura" then
		return key and Products.Aura[key]
	elseif kind == "potion" then
		return key and Products.Potion[key]
	elseif kind == "rebirthSkip" then
		return price and Products.RebirthSkip[price]
	end
	return nil
end

local function notice(player: Player, text: string, tone: string)
	Feedback.Emit(player, "Notice", nil, { tone = tone, code = "Purchase", text = text })
end

-- ── Gift inbox ──────────────────────────────────────────────────────────────────────────────────

local function updateInbox(userId: number, transform: ({ GiftEntry }) -> { GiftEntry }): boolean
	local key = tostring(userId)
	if inboxStore then
		local store = inboxStore :: DataStore
		local ok = pcall(function()
			store:UpdateAsync(key, function(old)
				return transform(if type(old) == "table" then old else {})
			end)
		end)
		return ok
	end
	memoryInbox[key] = transform(memoryInbox[key] or {})
	return true
end

local function pushGift(userId: number, entry: GiftEntry): boolean
	return updateInbox(userId, function(list)
		for _, existing in list do
			if existing.id == entry.id then
				return list
			end
		end
		table.insert(list, entry)
		return list
	end)
end

local function readInbox(userId: number): { GiftEntry }?
	local key = tostring(userId)
	if inboxStore then
		local store = inboxStore :: DataStore
		local ok, value = pcall(function()
			return store:GetAsync(key)
		end)
		if not ok then
			return nil
		end
		return if type(value) == "table" then value else {}
	end
	return table.clone(memoryInbox[key] or {})
end

local function drainInbox(player: Player)
	if drained[player] then
		return
	end
	local ledger = Roles.Ledger(player)
	if not ledger or not ledger.ready or player:GetAttribute("BatOwned") ~= true then
		return
	end
	drained[player] = true
	local delivered: { [string]: boolean } = {}
	local inbox = readInbox(player.UserId)
	local retry = inbox == nil
	for _, entry in inbox or {} do
		if type(entry) == "table" and type(entry.id) == "string" and type(entry.grant) == "table" then
			local saved, message = Roles.ApplyPurchase(player, "gift:" .. entry.id, entry.grant, entry.from)
			if saved then
				stage(player, offerName(entry.grant.kind, entry.grant.key), if message == "Already applied" then "CollectionReplay" else "Collected")
				delivered[entry.id] = true
			else
				retry = true
			end
		end
	end
	if next(delivered) then
		local removed = updateInbox(player.UserId, function(list)
			local kept = {}
			for _, entry in list do
				if not delivered[entry.id] then
					table.insert(kept, entry)
				end
			end
			return kept
		end)
		retry = retry or not removed
	end
	if retry then
		task.delay(15, function()
			if player.Parent == Players then
				drained[player] = nil
				drainInbox(player)
			end
		end)
	end
end

-- ── Purchase requests ───────────────────────────────────────────────────────────────────────────

local stockStore: DataStore?
local privateStock = {}
local prompts: { [Player]: any } = {}
local requesting: { [Player]: boolean } = {}
local effects = { damage = "BatDamageMultiplier", luck = "PersonalLuck", boss = "DoubleBossLoot" }
-- Pass pets (owner, 11 Dec 2026): a pass whose benefit is a catalog pet keeps one copy in the owner's collection
-- (PetRoleManager.GrantPassPet; re-granted when the player owns none). The gift pass reaches it through GiftedPass_.
local passPets = {}
for _, item in Products.Shop do
	if item.gamePass and item.benefit and Catalog.Pets[item.benefit] then
		passPets[item.benefit] = true
	end
end

local function syncBenefit(player, benefit)
	local owned = player:GetAttribute("NativePass_" .. benefit) or player:GetAttribute("GiftedPass_" .. benefit)
	player:SetAttribute("OwnsPass_" .. benefit, owned == true)
	if owned and (benefit == "slot4" or benefit == "slot5") then
		task.spawn(Roles.SyncTeamPasses, player)
	end
	if owned and passPets[benefit] then
		task.spawn(Roles.GrantPassPet, player, benefit)
	end
	local attribute = effects[benefit]
	if attribute then
		player:SetAttribute(attribute, if owned then (if benefit == "boss" then true else 2) else nil)
	end
end

local function refreshPass(player, item, restoring: boolean?)
	local ok, owned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, item.id)
	if ok and player.Parent == Players then
		if restoring and owned then
			stage(player, "pass/" .. item.benefit, "Restored")
		end
		player:SetAttribute("NativePass_" .. item.benefit, owned == true)
		syncBenefit(player, item.benefit)
	end
	return ok
end

local function eligibleLuck(player)
	local existing = player:GetAttribute("PaidLuckEligible")
	if existing ~= nil then
		return existing == true
	end
	local ok, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	if ok then
		player:SetAttribute("PaidLuckEligible", policy.ArePaidRandomItemsRestricted == false)
	end
	return ok and policy.ArePaidRandomItemsRestricted == false
end

local function loadEntitlements(player)
	task.spawn(function()
		while player.Parent == Players and player:GetAttribute("PaidLuckEligible") == nil do
			eligibleLuck(player)
			if player:GetAttribute("PaidLuckEligible") == nil then
				task.wait(30)
			end
		end
	end)
	for _, item in Products.Shop do
		if item.gamePass and not item.blocked then
			task.spawn(function()
				local delaySeconds = 3
				while player.Parent == Players and not refreshPass(player, item, true) do
					task.wait(delaySeconds)
					delaySeconds = math.min(delaySeconds * 2, 120)
				end
			end)
		end
	end
end

-- A copy is reserved before checkout and returned only after a known cancellation.
-- A committed token stays in this bounded edition ledger so receipt replay cannot consume a second copy.
local function editionStock(item, token, action)
	local function transform(old)
		local data = old or { left = item.stock, tokens = {} }
		local status = data.tokens[token]
		if action == "reserve" and not status and data.left > 0 then
			data.left -= 1
			data.tokens[token] = "held"
		elseif action == "cancel" and status == "held" then
			data.left += 1
			data.tokens[token] = nil
		elseif action == "commit" and status == "held" then
			data.tokens[token] = "sold"
		end
		return data
	end
	local data
	if stockStore then
		local ok, result = pcall(function()
			if action == "read" then
				return stockStore:GetAsync(item.pet) or { left = item.stock, tokens = {} }
			end
			return stockStore:UpdateAsync(item.pet, transform)
		end)
		if not ok then
			return false
		end
		data = result
	else
		data = transform(privateStock[item.pet])
		privateStock[item.pet] = data
	end
	-- Per-pet stock for every edition (PaidShop reads EditionCopiesLeft_<id>); F01 keeps its featured attributes.
	workspace:SetAttribute("EditionCopiesTotal_" .. item.pet, item.stock)
	workspace:SetAttribute("EditionCopiesLeft_" .. item.pet, data.left)
	if item.pet == "F01" then
		workspace:SetAttribute("FeaturedCopiesTotal", item.stock)
		workspace:SetAttribute("FeaturedCopiesLeft", data.left)
	end
	return action == "read" or action == "cancel" or data.tokens[token] == (if action == "commit" then "sold" else "held")
end

-- One simultaneous checkout for a permanent benefit per recipient across servers.
local function reserveGift(item, intent, action)
	-- Share the recipient's tier reservation between direct and gift prompts.
	-- Retain the original double-boost key for pending legacy gift receipts.
	if not item or not (intent.reserveTier or (item.gift and (item.benefit or item.boost))) then return true end
	local key = "gift:" .. tostring(intent.userId) .. ":" .. (item.benefit or item.boost)
	if item.factor and item.factor > 2 then
		key ..= ":" .. tostring(item.factor)
	end
	local function transform(old)
		if action == "reserve" then return old or intent.token end
		if action == "commit" and old == intent.token then return "sold:" .. intent.token end
		if action == "cancel" and old == intent.token then return false end
		return old or false
	end
	local value
	if stockStore then
		local ok, result = pcall(stockStore.UpdateAsync, stockStore, key, transform)
		if not ok then return false end
		value = result
	else
		value = transform(privateStock[key])
		privateStock[key] = value
	end
	return action == "cancel" or value == (if action == "commit" then "sold:" .. intent.token else intent.token)
end

local function cancelIntent(player, prompt)
	local intent = Roles.GiftIntent(player, prompt.id)
	if type(intent) ~= "table" or intent.token ~= prompt.token then
		return
	end
	local item = Products.Shop[intent.key]
	if item and item.stock and not editionStock(item, intent.token, "cancel") then
		return
	end
	if reserveGift(item, intent, "cancel") then
		Roles.SetGiftIntent(player, prompt.id, nil, intent.token)
	end
end

local function onRequest(player: Player, request: any)
	if typeof(request) ~= "table" or type(request.kind) ~= "string" or not KINDS[request.kind] then
		return { ok = false, message = "Invalid purchase" }
	end
	local key = request.key
	if key ~= nil and type(key) ~= "string" then
		return { ok = false, message = "Invalid purchase" }
	end
	local now = os.clock()
	if now - (lastPrompt[player] or -math.huge) < PROMPT_GAP then
		return { ok = false, message = "One purchase at a time" }
	end
	lastPrompt[player] = now
	local grant: Grant = { kind = request.kind, key = key }
	local item = if grant.kind == "shop" and key then Products.Shop[key] else nil
	if grant.kind == "shop" and (not item or item.blocked or item.offSale or (item.gift == true) ~= (request.gift ~= nil)) then
		return { ok = false, message = "This offer is unavailable" }
	end
	local recipient = player
	local giftUserId: number? = nil
	if request.gift ~= nil then
		if type(request.gift) ~= "number" or not (GIFTABLE[grant.kind] or (item and item.gift)) then
			return { ok = false, message = "This item can't be gifted" }
		end
		local target = Players:GetPlayerByUserId(request.gift)
		if not target or target == player then
			return { ok = false, message = "Choose another player in this server" }
		end
		recipient, giftUserId = target, target.UserId
	end
	if (item and (item.chance or item.benefit == "luck" or item.benefit == "boss")) or (grant.kind == "potion" and key == "luck") then
		if not eligibleLuck(player) or (recipient ~= player and not eligibleLuck(recipient)) then
			return { ok = false, message = "This paid luck or pack offer is unavailable for this account." }
		end
	end
	if item and item.benefit and not refreshPass(recipient, Products.Shop["pass/" .. item.benefit]) then
		return { ok = false, message = "Roblox could not verify pass ownership. Try again." }
	end
	local ok, message, price = Roles.QuoteGrant(recipient, grant)
	if not ok then
		local text = if giftUserId and message == "Already owned"
			then recipient.DisplayName .. " already owns this"
			else message or "Purchase unavailable"
		return { ok = false, message = text }
	end
	if item and item.freePower then
		local applied = Roles.ApplyPurchase(player, "supply:" .. key, grant)
		return { ok = applied, message = if applied then nil else "Could not save the reward. Try again." }
	end
	local productId = productFor(grant, price)
	if not productId then
		return { ok = false, message = "This Robux purchase isn't on sale" }
	end
	local prompt = { offer = offerName(grant.kind, key), id = productId, token = HttpService:GenerateGUID(false) }
	-- A finished native prompt may precede ProcessReceipt. Persist every developer
	-- product, including repeatable cash and rank offers, until its own receipt
	-- settles or a matching cancellation releases the token. Passes use ownership.
	if not (item and item.gamePass) then
		if grant.kind == "lift" or grant.kind == "upgrade" or grant.kind == "rebirthSkip" then
			-- Cash progression can change the current price while a paid step is in flight.
			for id, spec in specs do
				if spec.kind == grant.kind and (grant.kind ~= "upgrade" or spec.key == key) and Roles.GiftIntent(player, id) then
					return { ok = false, message = "Your previous upgrade is still settling. Try again shortly." }
				end
			end
		elseif item and item.boost and not item.starter and not item.gift then
			local cache = Products.Shop.starter
			if cache and cache.boost == item.boost and Roles.GiftIntent(player, cache.id) then
				return { ok = false, message = "Starter Pack includes this boost. Your receipt is still pending." }
			end
		end
		local amount = if item and item.pct then math.max(item.min, math.floor((recipient:GetAttribute("BatPower") or 0) * item.pct / 100)) else nil
		local luck = Catalog.Luck(recipient)
		if item and item.pack and request.luck ~= luck then
			return { ok = false, message = "The pack odds changed. Review the current odds and try again." }
		end
		if amount and type(request.amount) == "number" and amount < request.amount then
			return { ok = false, message = "Your Power changed. Review the updated offer." }
		end
		local intent = { token = prompt.token, userId = recipient.UserId, key = key, amount = amount, luck = luck }
		if item and item.boost then
			intent.reserveTier = not item.starter or not recipient:GetAttribute("PaidBoost_power")
		end
		if item and item.offlineDouble then
			if type(request.payoutId) ~= "string" then
				return { ok = false, message = "Choose your current offline reward" }
			end
			intent.payoutId = request.payoutId
		end
		if item and item.recovery then
			if type(request.lossId) ~= "string" then
				return { ok = false, message = "Choose a current loss" }
			end
			intent.lossId = request.lossId
		end
		if not Roles.SetGiftIntent(player, productId, intent) then
			if item and item.recovery then
				return { ok = false, message = "Recovery expired or a purchase is still pending" }
			end
			return { ok = false, message = "A previous checkout is still settling. Try again shortly." }
		end
		if not reserveGift(item, intent, "reserve") then
			cancelIntent(player, prompt)
			return { ok = false, message = "This benefit is already owned or reserved for this player." }
		end
		if item and item.stock and not editionStock(item, prompt.token, "reserve") then
			cancelIntent(player, prompt)
			return { ok = false, message = "A copy could not be reserved. Check the edition stock." }
		end
	end
	prompts[player] = prompt
	local method = if item and item.gamePass then MarketplaceService.PromptGamePassPurchase else MarketplaceService.PromptProductPurchase
	local prompted = pcall(method, MarketplaceService, player, productId)
	if not prompted then
		cancelIntent(player, prompt)
		prompts[player] = nil
		return { ok = false, message = "Roblox could not open checkout. Try again." }
	end
	stage(player, prompt.offer, "Prompt")
	return { ok = true, productId = productId }
end

-- ── Receipts ────────────────────────────────────────────────────────────────────────────────────

local function waitForProfile(player: Player): boolean
	local deadline = os.clock() + READY_WAIT
	while player.Parent == Players and os.clock() < deadline do
		local ledger = Roles.Ledger(player)
		if ledger and ledger.ready then
			return true
		end
		task.wait(0.25)
	end
	return false
end

local function restoreServerLuck(effect)
	if type(effect) == "table" and effect.server == game.JobId then
		workspace:SetAttribute("ServerLuckUntil", math.max(workspace:GetAttribute("ServerLuckUntil") or 0, effect.expires))
	end
end

local function settle(receipt)
	local spec = specs[receipt.ProductId]
	local buyer = Players:GetPlayerByUserId(receipt.PlayerId)
	if not spec then return false, "UnknownProduct" end
	if not buyer then return false, "BuyerAbsent" end
	if not waitForProfile(buyer) then return false, "ProfileUnavailable" end
	local purchaseId = tostring(receipt.PurchaseId)
	local previous = Roles.HasReceipt(buyer, purchaseId)
	if previous then
		restoreServerLuck(previous)
		return true, "Replay"
	end
	local grant: Grant = { kind = spec.kind, key = spec.key }
	local item = if spec.kind == "shop" and spec.key then Products.Shop[spec.key] else nil
	local intent = Roles.GiftIntent(buyer, receipt.ProductId)
	local giftTo = if type(intent) == "table" then intent.userId else intent
	if type(intent) == "table" then
		grant.amount, grant.luck = intent.amount, intent.luck
	end
	if item and item.gift and (not giftTo or giftTo == buyer.UserId) then
		return false, "MissingRecipient"
	end
	if item and (item.gift or (type(intent) == "table" and intent.reserveTier))
		and (type(intent) ~= "table" or not reserveGift(item, intent, "commit")) then
		return false, "GiftReservation"
	end
	if item and item.stock and (type(intent) ~= "table" or not editionStock(item, intent.token, "commit")) then
		return false, "StockCommit"
	end
	if item and item.serverLuck then
		grant.serverEffect = {server = game.JobId, expires = math.max(workspace:GetServerTimeNow(), workspace:GetAttribute("ServerLuckUntil") or 0) + item.serverLuck}
	end
	if type(giftTo) == "number" and giftTo ~= buyer.UserId and (GIFTABLE[spec.kind] or (item and item.gift)) then
		local target = Players:GetPlayerByUserId(giftTo)
		local delivered = false
		local offer = offerName(spec.kind, spec.key)
		if target then
			local applied, message = Roles.ApplyPurchase(target, "gift:" .. purchaseId, grant, buyer.DisplayName)
			delivered = applied
			if applied then
				stage(target, offer, if message == "Already applied" then "CollectionReplay" else "Collected")
			end
		end
		if not delivered then
			delivered = pushGift(giftTo, { id = purchaseId, grant = grant, from = buyer.DisplayName })
			if delivered then
				stage(buyer, offer, "InboxConfirmed")
			end
			if delivered and target and target.Parent == Players then
				drained[target] = nil
				task.defer(drainInbox, target)
			end
		end
		if delivered and not Roles.CloseGift(buyer, purchaseId, receipt.ProductId) then return false, "BuyerSettlement" end
		if delivered then
			Feedback.Emit(buyer, "PurchaseGranted", "gift-sent:" .. purchaseId, {
				text = "Gift sent to " .. (if target then target.DisplayName else "your friend"),
			})
			return true, "GiftSettled"
		end
		return false, "GiftDelivery"
	end
	local saved = Roles.ApplyPurchase(buyer, purchaseId, grant, nil, receipt.ProductId)
	if saved then
		restoreServerLuck(Roles.HasReceipt(buyer, purchaseId))
	end
	return saved, if saved then "Committed" else "GrantUnconfirmed"
end

local function processReceipt(receipt)
	local id = tostring(receipt.PurchaseId)
	local spec = specs[receipt.ProductId]
	local offer = if spec then offerName(spec.kind, spec.key) else "Unknown"
	-- Serialize competing callbacks for this receipt and additive server luck.
	local lock = if offer == "server" then "luck" else "receipt:" .. id
	while busy[lock] do
		task.wait()
	end
	busy[lock] = true
	local started = os.clock()
	local ok, saved, reason = pcall(settle, receipt)
	busy[lock] = nil
	if not ok then
		saved, reason = false, "Exception"
	end
	local prior = pending[id]
	if saved then
		-- Only the first durable confirmation after an uncertain write in this
		-- process counts as recovery. Later callbacks remain ordinary replays.
		if reason == "Replay" and prior and prior.recovery then
			reason = prior.recovery
		end
		pending[id] = nil
	else
		local row = prior or { first = started, attempts = 0 }
		if reason == "GrantUnconfirmed" then
			row.recovery = "RecoveredCommit"
		elseif reason == "BuyerSettlement" then
			row.recovery = "RecoveredGiftSettlement"
		end
		if row.reason ~= reason then
			warn("[Commerce] Pending", offer, reason)
		end
		row.reason = reason
		row.attempts += 1
		pending[id] = row
	end
	stage(Players:GetPlayerByUserId(receipt.PlayerId), offer, reason)
	return if saved then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
end

function Commerce.Init()
	buildIndex()
	if not RunService:IsStudio() or workspace:GetAttribute("EchowingPersistInStudio") == true then
		stockStore = DataStoreService:GetDataStore("SuperheroPetEditionStock_v1")
		inboxStore = DataStoreService:GetDataStore("SuperheroPetGifts_v1")
	end
	local folder = ReplicatedStorage:FindFirstChild("CommerceNet")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CommerceNet"
		folder.Parent = ReplicatedStorage
	end
	local remote = folder:FindFirstChild("Request")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "Request"
		remote.Parent = folder
	end
	requestRemote = remote :: RemoteFunction
	local views = Instance.new("RemoteEvent")
	views.Name = "VisibleOffers"
	local windows = {}
	views.OnServerEvent:Connect(function(player, keys)
		if type(keys) ~= "table" or #keys > 32 then return end
		local now = os.clock()
		local window = windows[player]
		if window and now < window.nextAt then return end
		window = window or { seen = {} }
		window.nextAt = now + 0.4
		windows[player] = window
		for i = 1, #keys do
			local entry = keys[i]
			if type(entry) ~= "table" then continue end
			local key = entry.key
			local item = if type(key) == "string" then Products.Shop[key] else nil
			if not item or not item.id or item.offSale or item.blocked or window.seen[key] then continue end
			local target = player
			if item.gift then
				if type(entry.recipient) ~= "number" or entry.recipient % 1 ~= 0 then continue end
				target = Players:GetPlayerByUserId(entry.recipient)
				if not target or target == player then continue end
			end
			if item.stock and (workspace:GetAttribute("EditionCopiesLeft_" .. item.pet) or 0) <= 0 then continue end
			if (item.chance or item.benefit == "luck" or item.benefit == "boss") and (player:GetAttribute("PaidLuckEligible") ~= true or target:GetAttribute("PaidLuckEligible") ~= true) then continue end
			if Roles.QuoteGrant(target, {kind = "shop", key = key}) then
				window.seen[key] = true
				stage(player, key, "EligibleView")
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		windows[player] = nil
	end)
	views.Parent = folder
end

function Commerce.Start()
	local limiter = require(script.Parent.RequestLimiter)
	requestRemote.OnServerInvoke = function(player, request)
		if not limiter.Allow(player, "Commerce") then
			return { ok = false, message = "" }
		end
		if requesting[player] or prompts[player] then
			return { ok = false, message = "Close the current checkout first" }
		end
		local offer = if type(request) == "table" and type(request.kind) == "string" and (request.key == nil or type(request.key) == "string")
			then offerName(request.kind, request.key) else "Unknown"
		if offer ~= "Unknown" and not (Products.Shop[offer] and Products.Shop[offer].freePower) then
			stage(player, offer, "Select")
		end
		requesting[player] = true
		local ok, result = pcall(onRequest, player, request)
		requesting[player] = nil
		if not ok then
			warn("Checkout failed", offer)
			result = { ok = false, message = "Store temporarily unavailable. Try again." }
		end
		if not result.ok then
			stage(player, offer, "Error")
			notice(player, result.message or "Purchase unavailable", "error")
		end
		return result
	end
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, id, purchased)
		local player = Players:GetPlayerByUserId(userId)
		local prompt = player and prompts[player]
		if player and prompt and prompt.id == id then
			if not purchased then
				stage(player, prompt.offer, "Dismiss")
				cancelIntent(player, prompt)
			end
			prompts[player] = nil
		end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		local prompt = prompts[player]
		if prompt and prompt.id == id then
			stage(player, prompt.offer, if purchased then "PassPurchased" else "Dismiss")
			prompts[player] = nil
		end
		for _, item in Products.Shop do
			if purchased and item.gamePass and not item.blocked and item.id == id then
				player:SetAttribute("NativePass_" .. item.benefit, true)
				syncBenefit(player, item.benefit)
				if item.benefit ~= "slot4" and item.benefit ~= "slot5" then
					Feedback.Emit(player, "PurchaseGranted", "pass-grant:" .. id, { text = item.name .. " unlocked" })
				end
			end
		end
	end)
	Players.PlayerAdded:Connect(loadEntitlements)
	for _, player in Players:GetPlayers() do
		task.spawn(loadEntitlements, player)
	end
	task.spawn(function()
		while true do
			for _, item in Products.Shop do
				if item.stock and item.pet and not item.gift and not item.blocked then
					editionStock(item, "", "read")
				end
			end
			task.wait(60)
		end
	end)
	Roles.ProfileChanged:Connect(function(player)
		if player:GetAttribute("OwnsPass_slot4") or player:GetAttribute("OwnsPass_slot5") then
			task.spawn(Roles.SyncTeamPasses, player)
		end
		for benefit in effects do
			syncBenefit(player, benefit)
		end
		for benefit in passPets do
			syncBenefit(player, benefit)
		end
		if not drained[player] then
			task.spawn(drainInbox, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
		prompts[player] = nil
		requesting[player] = nil
		drained[player] = nil
	end)
end

-- Studio fixture: push a gift into a user's inbox without a receipt.
function Commerce.StudioGift(userId: number, entry: GiftEntry): boolean
	return RunService:IsStudio() and pushGift(userId, entry)
end

return Commerce
